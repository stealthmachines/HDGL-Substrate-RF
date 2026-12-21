# HDGL-Substrate-RF — built with nasm + ld only (gcc only for the hosted
# conscious_os_port self-test). `make` → build/hdgl_substrate_rf.img
NASM ?= nasm
INC  := -I layer0_ring/ -I layer1_precision/ -I layer2_field/ -I layer3_lattice/ -I layer4_flash/ \
        -I layer5_genome/ -I layer6_face/ -I layer6_face/dialects/ -I layer7_audio_dma/ -I layer7_usb/ -I layer7_storage/ -I layer8_rf_modem/ -I layer9_overlord/ -I phyllotaxis/
SRC  := $(wildcard layer*/*.asm layer6_face/dialects/*.asm phyllotaxis/*.asm)
B    := build
SUB_LBA     := 256
SUB_SECTORS := 224
SQL_LBA     := 2048
INNER_LBA   := 1024
INNER_SECTORS := 128
IMG_SECTORS := 81920

all: $(B)/hdgl_substrate_rf.img $(B)/substrate_standalone $(B)/substrate_linked

$(B):
	mkdir -p $(B)

# ── layers 0-6 payload (flat 64-bit, ORG 0x60000) ─────────────────────
$(B)/substrate.bin: layer3_lattice/substrate.asm $(SRC) | $(B)
	$(NASM) -f bin -w-other -DHDGL_METAL $(if $(NO_OVERLORD),-DNO_OVERLORD) $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(SUB_SECTORS) * 512 )); \
	  echo "  payload $$sz bytes (room $$max)"; test $$sz -le $$max

# ── our OS inside the TempleOS face (flat 64-bit, ORG 0x21100000, LBA 1024):
#    TempleOS runs it with Call(0x21100000); output at 0x21001000
$(B)/inner.bin: layer3_lattice/substrate.asm $(SRC) | $(B)
	$(NASM) -f bin -w-other -DHDGL_INNER $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(INNER_SECTORS) * 512 )); \
	  echo "  inner OS $$sz bytes (room $$max)"; test $$sz -le $$max

# ── hosted proofs (no libc: ld only) ─────────────────────────────────────
$(B)/substrate_standalone: layer3_lattice/substrate.asm layer0_ring/hdgl.asm | $(B)
	$(NASM) -f elf64 $(INC) $< -o $(B)/standalone.o
	ld $(B)/standalone.o -o $@

$(B)/substrate_linked: $(B)/substrate.bin | $(B)
	$(NASM) -f elf64 -DHDGL_LINKED $(INC) layer3_lattice/substrate.asm -o $(B)/linked.o
	ld $(B)/linked.o -o $@

# ── HDGL-SQL store module (HDGL-SQL v0.6 asm, metal build, LBA 2048) ─────
$(B)/hdgl_store.bin: store/hdgl_store.asm store/hdgl_sql.asm | $(B)
	$(NASM) -f bin -D HZ_METAL -I store/ $< -o $@

# ── boot chain ────────────────────────────────────────────────────────────
$(B)/mbr.bin: boot/mbr.asm | $(B)
	$(NASM) -f bin $< -o $@
$(B)/stage2.bin: boot/stage2.asm | $(B)
	$(NASM) -f bin $< -o $@ -l $(B)/stage2.lst
	@grep -q '000001D7 80 *\.drive' $(B)/stage2.lst || { echo "stage2 .drive moved: update STAGE2_DRIVE in boot/runtime64.asm"; exit 1; }
$(B)/runtime64.bin: boot/runtime64.asm Makefile | $(B)
	$(NASM) -f bin -DSUB_LBA=$(SUB_LBA) -DSUB_SECTORS=$(SUB_SECTORS) $< -o $@
$(B)/BOOTX64.EFI: boot/hdgl_uefi_stub.asm | $(B)
	$(NASM) -f bin $< -o $@

# disk: LBA0 MBR | LBA1 stage2 | LBA2-65 runtime | LBA66.. firmware glyphs
#       | LBA256.. substrate payload | LBA1024.. inner OS (runs inside TempleOS)
#       | LBA2048.. HDGL-SQL module
#       | LBA4096..77831 HDGL-SQL strands + signs.hdgl | 40 MB total
$(B)/hdgl_substrate_rf.img: $(B)/mbr.bin $(B)/stage2.bin $(B)/runtime64.bin $(B)/substrate.bin $(B)/hdgl_store.bin $(B)/BOOTX64.EFI $(B)/inner.bin glyphs/hdgl_firmware.hdgl
	dd if=/dev/zero bs=512 count=$(IMG_SECTORS) of=$@ 2>/dev/null
	dd if=$(B)/mbr.bin       bs=512 seek=0  conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/stage2.bin    bs=512 seek=1  conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/runtime64.bin bs=512 seek=2  conv=notrunc of=$@ 2>/dev/null
	dd if=glyphs/hdgl_firmware.hdgl bs=512 seek=66 conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/substrate.bin bs=512 seek=$(SUB_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/inner.bin     bs=512 seek=$(INNER_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/hdgl_store.bin bs=512 seek=$(SQL_LBA) conv=notrunc of=$@ 2>/dev/null
	@echo "  image: $@"

# ── gates ─────────────────────────────────────────────────────────────────
gate1: all
	sh tests/gate1.sh

gate2: all
	sh tests/gate2.sh

gate3: all
	sh tests/gate3.sh

gate4: all
	sh tests/gate4.sh

gate5: all
	sh tests/gate5.sh

qemu: $(B)/hdgl_substrate_rf.img
	qemu-system-x86_64 -drive file=$<,format=raw,if=ide -m 128M -serial stdio -display none -no-reboot

.PHONY: all gate1 gate2 gate3 gate4 gate5 qemu

# ── Sigma_Omega: the volume's one string, from the build (ISO=path adds the
#    TempleOS volume as it sits at LBA 81920..115807; the OS prints the same)
$(B)/isofp: tests/isofp.asm layer8_rf_modem/hdgl_delta.asm phyllotaxis/core.asm | $(B)
	$(NASM) -f elf64 -I layer8_rf_modem/ -I phyllotaxis/ tests/isofp.asm -o $(B)/isofp.o
	ld $(B)/isofp.o -o $@

identity: $(B)/hdgl_substrate_rf.img $(B)/isofp
	@$(B)/isofp $(B)/hdgl_substrate_rf.img $(if $(ISO),$(ISO),/dev/null)
.PHONY: identity
