# HDGL-Substrate-RF — built with nasm + ld only (gcc only for the hosted
# conscious_os_port self-test). `make` → build/hdgl_substrate_rf.img
NASM ?= nasm
# one manifold: phyllotaxis/omega.asm (the glyph Ω) over four modules
PH   := phyllotaxis
INC  := -I $(PH)/ -I $(PH)/core/ -I $(PH)/basin/ -I $(PH)/strands/ -I $(PH)/manifold/ -I $(PH)/manifold/dialects/
SRC  := $(wildcard $(PH)/*.asm $(PH)/*/*.asm $(PH)/manifold/dialects/*.asm)
SRC  := $(filter-out $(PH)/strands/wormhole.asm $(PH)/strands/lend.asm $(PH)/strands/card.asm $(PH)/strands/keep.asm $(PH)/strands/carry.asm,$(SRC)) $(wildcard $(PH)/*/*.inc)
B    := build
SUB_LBA     := 256
SUB_SECTORS := 448
SQL_LBA     := 2048
INNER_LBA   := 1024
INNER_SECTORS := 128
WORLD_LBA   := 1152
WORLD_SECTORS := 64
WORM_LBA    := 1392
WORM_SECTORS := 64
LEND_LBA    := 1248
LEND_SECTORS := 64
IMG_SECTORS := 81920

# a target whose recipe failed (a size check) is not kept: the next make redoes it
.DELETE_ON_ERROR:

all: $(B)/hdgl_substrate_rf.img $(B)/substrate_standalone $(B)/substrate_linked

$(B):
	mkdir -p $(B)

# ── layers 0-6 payload (flat 64-bit, ORG 0x60000) ─────────────────────
$(B)/substrate.bin: $(PH)/omega.asm $(SRC) | $(B)
	$(NASM) -f bin -w-other -DHDGL_METAL $(if $(NO_OVERLORD),-DNO_OVERLORD -DSTRAND_MASK=0x37,-DSTRAND_MASK=0x3F) $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(SUB_SECTORS) / 32 * 32 * 512 )); \
	  echo "  payload $$sz bytes (room $$max: the loader reads whole 32-sector runs)"; test $$sz -le $$max
	@echo "[map all $(B)/substrate.map]" > $(B)/map.inc
	@$(NASM) -f bin -w-other -DHDGL_METAL $(if $(NO_OVERLORD),-DNO_OVERLORD -DSTRAND_MASK=0x37,-DSTRAND_MASK=0x3F) -P$(B)/map.inc $(INC) $< -o $(B)/substrate.chk
	@top=$$(awk '$$NF==".bss"{print $$3}' $(B)/substrate.map); \
	  echo "  low memory used to 0x$$top (must stay below the firmware's EBDA: 0x9C000)"; \
	  test $$(printf %d 0x$$top) -le $$(printf %d 0x9C000)

# ── our OS inside the TempleOS face (flat 64-bit, ORG 0x21100000, LBA 1024):
#    TempleOS runs it with Call(0x21100000); output at 0x21001000
$(B)/inner.bin: $(PH)/omega.asm $(SRC) | $(B)
	$(NASM) -f bin -w-other -DHDGL_INNER -DSTRAND_MASK=0x40 $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(INNER_SECTORS) * 512 )); \
	  echo "  inner OS $$sz bytes (room $$max)"; test $$sz -le $$max

# ── the world's Ark (his Monolith VI as data, from tools/world/gen_world_ark.py):
#    read at `world` from WORLD_LBA into 0x0E400000 (world.asm WORLD_LBA/SEC)
$(B)/world.bin: $(PH)/manifold/world_ark.asm | $(B)
	$(NASM) -f bin $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(WORLD_SECTORS) * 512 )); \
	  echo "  world $$sz bytes (room $$max)"; test $$sz -le $$max

# ── rfOS online by itself (`wormhole`): a module read to 0x0E700000 on first
#    use; it calls the payload at the addresses of this same build
$(B)/wormhole.bin: $(PH)/strands/wormhole.asm $(B)/substrate.bin tools/module_syms.awk | $(B)
	mkdir -p $(B)/worm && awk -f tools/module_syms.awk $< $(B)/substrate.map > $(B)/worm/payload_syms.inc
	@echo "[map symbols $(B)/worm/wormhole.map]" > $(B)/worm/map.inc
	$(NASM) -f bin -I $(B)/worm/ $(INC) $(WORMFLAGS) -P$(B)/worm/map.inc $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(WORM_SECTORS) * 512 )); echo "  wormhole $$sz bytes (room $$max)"; test $$sz -le $$max

# ── a real network adapter lent to a Linux face (`wifi`), a module as above
$(B)/lend.bin: $(PH)/strands/lend.asm $(B)/substrate.bin tools/module_syms.awk | $(B)
	mkdir -p $(B)/lend && awk -f tools/module_syms.awk $< $(B)/substrate.map > $(B)/lend/payload_syms.inc
	$(NASM) -f bin -I $(B)/lend/ $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(LEND_SECTORS) * 512 )); echo "  lend $$sz bytes (room $$max)"; test $$sz -le $$max

# a strand of Omega in the display card's own memory (`card`), a module as above
CARD_LBA    := 1312
CARD_SECTORS := 16
$(B)/card.bin: $(PH)/strands/card.asm $(B)/substrate.bin tools/module_syms.awk | $(B)
	mkdir -p $(B)/card && awk -f tools/module_syms.awk $< $(B)/substrate.map > $(B)/card/payload_syms.inc
	$(NASM) -f bin -I $(B)/card/ $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(CARD_SECTORS) * 512 )); echo "  card $$sz bytes (room $$max)"; test $$sz -le $$max

# the face saves and checkpoints (manifold/face_snap.asm, face_ckpt.asm), a module as above
CARRY_LBA   := 1360
CARRY_SECTORS := 32
$(B)/carry.bin: $(PH)/strands/carry.asm $(B)/wormhole.bin $(B)/substrate.bin tools/module_syms.awk | $(B)
	mkdir -p $(B)/carry && cat $(B)/substrate.map $(B)/worm/wormhole.map > $(B)/carry/all.map && awk -f tools/module_syms.awk $< $(B)/carry/all.map > $(B)/carry/payload_syms.inc
	$(NASM) -f bin -I $(B)/carry/ $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(CARRY_SECTORS) * 512 )); echo "  carry $$sz bytes (room $$max)"; test $$sz -le $$max

KEEP_LBA    := 1328
KEEP_SECTORS := 32
$(B)/keep.bin: $(PH)/strands/keep.asm $(PH)/manifold/face_snap.asm $(PH)/manifold/face_ckpt.asm $(B)/substrate.bin tools/module_syms.awk | $(B)
	mkdir -p $(B)/keep && cat $(PH)/strands/keep.asm $(PH)/manifold/face_snap.asm $(PH)/manifold/face_ckpt.asm > $(B)/keep/all.asm && awk -f tools/module_syms.awk $(B)/keep/all.asm $(B)/substrate.map > $(B)/keep/payload_syms.inc
	$(NASM) -f bin -I $(B)/keep/ $(INC) $< -o $@
	@sz=$$(stat -c %s $@); max=$$(( $(KEEP_SECTORS) * 512 )); echo "  keep $$sz bytes (room $$max)"; test $$sz -le $$max

# ── hosted proofs (no libc: ld only) ─────────────────────────────────────
$(B)/substrate_standalone: $(PH)/omega.asm $(PH)/core/hdgl.asm | $(B)
	$(NASM) -f elf64 $(INC) $< -o $(B)/standalone.o
	ld $(B)/standalone.o -o $@

$(B)/substrate_linked: $(B)/substrate.bin | $(B)
	$(NASM) -f elf64 -DHDGL_LINKED $(INC) $(PH)/omega.asm -o $(B)/linked.o
	ld $(B)/linked.o -o $@

# ── HDGL-SQL store module (HDGL-SQL v0.6 asm, metal build, LBA 2048) ─────
$(B)/hdgl_store.bin: $(PH)/strands/store/hdgl_store.asm $(PH)/strands/store/hdgl_sql.asm | $(B)
	$(NASM) -f bin -D HZ_METAL -I $(PH)/strands/store/ $< -o $@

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
#       | LBA1392..1455 wormhole (online, the ark's terminal; 1216..1247 left empty)
#       | LBA1248.. lend (`wifi`) | LBA1312.. card (`card`) | LBA524288.. its Linux face (tools/adapter-pack)
#       | LBA2048.. HDGL-SQL module
#       | LBA4096..77831 HDGL-SQL strands + signs.hdgl | 40 MB total
$(B)/hdgl_substrate_rf.img: $(B)/mbr.bin $(B)/stage2.bin $(B)/runtime64.bin $(B)/substrate.bin $(B)/hdgl_store.bin $(B)/BOOTX64.EFI $(B)/inner.bin $(B)/world.bin $(B)/wormhole.bin $(B)/lend.bin $(B)/card.bin $(B)/keep.bin $(B)/carry.bin glyphs/hdgl_firmware.hdgl
	dd if=/dev/zero bs=512 count=$(IMG_SECTORS) of=$@ 2>/dev/null
	dd if=$(B)/mbr.bin       bs=512 seek=0  conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/stage2.bin    bs=512 seek=1  conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/runtime64.bin bs=512 seek=2  conv=notrunc of=$@ 2>/dev/null
	dd if=glyphs/hdgl_firmware.hdgl bs=512 seek=66 conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/substrate.bin bs=512 seek=$(SUB_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/inner.bin     bs=512 seek=$(INNER_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/world.bin     bs=512 seek=$(WORLD_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/wormhole.bin  bs=512 seek=$(WORM_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/lend.bin      bs=512 seek=$(LEND_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/card.bin      bs=512 seek=$(CARD_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/keep.bin      bs=512 seek=$(KEEP_LBA) conv=notrunc of=$@ 2>/dev/null
	dd if=$(B)/carry.bin     bs=512 seek=$(CARRY_LBA) conv=notrunc of=$@ 2>/dev/null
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
$(B)/isofp: tests/isofp.asm $(PH)/strands/hdgl_delta.asm $(PH)/core/emerge.asm | $(B)
	$(NASM) -f elf64 -I $(PH)/strands/ -I $(PH)/core/ tests/isofp.asm -o $(B)/isofp.o
	ld $(B)/isofp.o -o $@

identity: $(B)/hdgl_substrate_rf.img $(B)/isofp
	@$(B)/isofp $(B)/hdgl_substrate_rf.img $(if $(ISO),$(ISO),/dev/null)
.PHONY: identity

# ── the whole manifold checked in one run
gates: all $(B)/isofp
	@sh tests/gate_suite.sh
.PHONY: gates

# ── rfOS as the machine's own firmware (gate fw0): a 1 MiB ROM for the reset
#    vector, no BIOS under it. QEMU only for now:  make rom  then
#    qemu-system-x86_64 -bios build/rfos.rom -m 1024 -serial stdio -display none
#    Never written to any board's flash chip without Josef's go.
FW_PAYLOAD := $(shell echo $$(( $(SUB_SECTORS) / 32 * 32 * 512 )))
$(B)/runtime64_fw.bin: boot/runtime64.asm Makefile | $(B)
	$(NASM) -f bin -DRFOS_FIRMWARE -DSUB_LBA=$(SUB_LBA) -DSUB_SECTORS=$(SUB_SECTORS) $< -o $@
$(B)/fw_font.inc: release/TempleOS-V5.03.ISO.zip tools/fw/font_from_iso.py | $(B)
	python3 -I tools/fw/font_from_iso.py $< $@
$(B)/rfos_rom_top.bin: boot/rfos_rom.asm $(B)/fw_font.inc Makefile | $(B)
	$(NASM) -f bin -I $(B)/ -DFW_PAYLOAD=$(FW_PAYLOAD) $< -o $@
$(B)/rfos.rom: $(B)/runtime64_fw.bin $(B)/substrate.bin $(B)/rfos_rom_top.bin tools/fw/pack_rom.py
	python3 -I tools/fw/pack_rom.py $@ $(B)/runtime64_fw.bin $(B)/substrate.bin $(B)/rfos_rom_top.bin $(FW_PAYLOAD)
rom: $(B)/rfos.rom
# fw1, the UEFI door: rfos.rom whole inside one EFI program, written by hand
# (boot/rfos_uefi.asm, no library). On a FAT stick or partition as
# EFI\BOOT\BOOTX64.EFI, any UEFI firmware starts it; it takes the machine's
# memory map and framebuffer, leaves UEFI and enters rfOS as the ROM does.
# Its runtime and payload are built with -DRFOS_UEFI (the framebuffer screen,
# boot/fb_screen.asm); rfos.rom and the BIOS build never carry those bytes.
$(B)/runtime64_uefi.bin: boot/runtime64.asm boot/fb_screen.asm Makefile | $(B)
	$(NASM) -f bin -DRFOS_FIRMWARE -DRFOS_UEFI -DSUB_LBA=$(SUB_LBA) -DSUB_SECTORS=$(SUB_SECTORS) $< -o $@
$(B)/substrate_uefi.bin: $(PH)/omega.asm $(SRC) | $(B)
	$(NASM) -f bin -w-other -DHDGL_METAL -DRFOS_UEFI $(if $(NO_OVERLORD),-DNO_OVERLORD -DSTRAND_MASK=0x37,-DSTRAND_MASK=0x3F) $(INC) $< -o $@
	@sz=$$(stat -c %s $@); echo "  UEFI payload $$sz bytes (room $(FW_PAYLOAD))"; test $$sz -le $(FW_PAYLOAD)
	@echo "[map symbols $(B)/substrate_uefi.map]" > $(B)/map_uefi.inc
	@$(NASM) -f bin -w-other -DHDGL_METAL -DRFOS_UEFI $(if $(NO_OVERLORD),-DNO_OVERLORD -DSTRAND_MASK=0x37,-DSTRAND_MASK=0x3F) -P$(B)/map_uefi.inc $(INC) $< -o $(B)/substrate_uefi.chk
	@echo "[map symbols $(B)/substrate_bios.map]" > $(B)/map_bios.inc
	@$(NASM) -f bin -w-other -DHDGL_METAL $(if $(NO_OVERLORD),-DNO_OVERLORD -DSTRAND_MASK=0x37,-DSTRAND_MASK=0x3F) -P$(B)/map_bios.inc $(INC) $< -o $(B)/substrate_bios.chk
	@python3 -I tools/fw/same_syms.py $(B)/substrate_bios.map $(B)/substrate_uefi.map
$(B)/rfos_uefi.rom: $(B)/runtime64_uefi.bin $(B)/substrate_uefi.bin $(B)/rfos_rom_top.bin tools/fw/pack_rom.py
	python3 -I tools/fw/pack_rom.py $@ $(B)/runtime64_uefi.bin $(B)/substrate_uefi.bin $(B)/rfos_rom_top.bin $(FW_PAYLOAD)
$(B)/RFOSX64.EFI: boot/rfos_uefi.asm $(B)/rfos_uefi.rom $(B)/fw_font.inc Makefile | $(B)
	$(NASM) -f bin -I $(B)/ -DFW_PAYLOAD=$(FW_PAYLOAD) $< -o $@
uefi: $(B)/RFOSX64.EFI
# Analog QEMU 2.0 as one rider (ROM + run.cmd/run.sh + README): drop-iso puts it on the stick
$(B)/analog-qemu.zip: $(B)/rfos.rom tools/fw/make_rider.py
	python3 -I tools/fw/make_rider.py $@ $(B)/rfos.rom
rider: $(B)/analog-qemu.zip
# the same rider in the stick library (release/fw/analog-qemu.rider + its SHA-256 line):
# Burn-Stick's list then offers it as one more numbered item. Run after any ROM change.
rider-library: $(B)/analog-qemu.zip
	python3 -I tools/fw/make_rider.py $(B)/analog-qemu.zip $(B)/rfos.rom release/LIBRARY.txt
gatefw: all rom
	sh tests/gatefw.sh
.PHONY: rom rider rider-library gatefw
