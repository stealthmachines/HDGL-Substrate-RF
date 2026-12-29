/* mkesp: the stick's UEFI door, a FAT16 volume holding EFI\BOOT\BOOTX64.EFI
   (our own small writer, no library). The volume is 65536 sectors (32 MB) at
   LBA 131072 of the stick, MBR entry 2, type 0xEF; only its head is written
   (boot sector, the two FATs, the root, the directories and the file): the
   clusters past the file are free in the FATs, so what is under them on the
   stick does not matter.
     cc -O2 -o mkesp mkesp.c; ./mkesp BOOTX64.EFI esp.img
   (c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define TOTAL   65536u            /* sectors */
#define HIDDEN  131072u           /* where it starts on the stick */
#define SPC     4u                /* 2 KB clusters: 16 K of them, a FAT16 */
#define RSV     4u
#define ROOTN   512u
#define FATSZ   65u               /* ceil((16384 + 2) * 2 / 512) */
static unsigned char *v; static unsigned long vlen;
static void w16(unsigned char *p, unsigned x) { p[0] = x; p[1] = x >> 8; }
static void w32(unsigned char *p, unsigned long x) { w16(p, x & 0xFFFF); w16(p + 2, x >> 16); }
static unsigned char *sec(unsigned long s) { return v + s * 512; }
static const unsigned long ROOT0 = RSV + 2 * FATSZ, DATA0 = RSV + 2 * FATSZ + ROOTN * 32 / 512;
static unsigned char *clu(unsigned c) { return sec(DATA0 + (c - 2) * SPC); }
static void fat(unsigned c, unsigned x) { w16(sec(RSV) + c * 2, x); w16(sec(RSV + FATSZ) + c * 2, x); }
static void ent(unsigned char *e, const char *n11, unsigned char attr, unsigned c, unsigned long size)
{
    memcpy(e, n11, 11); e[11] = attr;
    w16(e + 22, 0); w16(e + 24, (2026 - 1980) << 9 | 12 << 5 | 29);   /* 2026-12-29 */
    w16(e + 26, c); w32(e + 28, size);
}
int main(int argc, char **argv)
{
    if (argc < 3) { fprintf(stderr, "mkesp BOOTX64.EFI esp.img\n"); return 1; }
    FILE *f = fopen(argv[1], "rb"); if (!f) return 1;
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    unsigned fc = (unsigned)((n + SPC * 512 - 1) / (SPC * 512));        /* the file's clusters */
    unsigned long used = DATA0 + (2 + fc) * SPC;                          /* 2 dirs + the file */
    vlen = used * 512; v = calloc(vlen, 1); if (!v) return 1;
    unsigned char *b = sec(0);                                            /* the boot sector */
    b[0] = 0xEB; b[1] = 0x3C; b[2] = 0x90; memcpy(b + 3, "RFOS    ", 8);
    w16(b + 11, 512); b[13] = SPC; w16(b + 14, RSV); b[16] = 2; w16(b + 17, ROOTN);
    w16(b + 19, 0); b[21] = 0xF8; w16(b + 22, FATSZ); w16(b + 24, 63); w16(b + 26, 255);
    w32(b + 28, HIDDEN); w32(b + 32, TOTAL); b[36] = 0x80; b[38] = 0x29;
    w32(b + 39, 0x52464F53); memcpy(b + 43, "RFOS UEFI  ", 11); memcpy(b + 54, "FAT16   ", 8);
    b[62] = 0xF4; b[63] = 0xEB; b[64] = 0xFD;                            /* not bootable this way: hlt */
    b[510] = 0x55; b[511] = 0xAA;
    fat(0, 0xFFF8); fat(1, 0xFFFF);
    fat(2, 0xFFFF); fat(3, 0xFFFF);                                       /* EFI, EFI\BOOT */
    for (unsigned i = 0; i < fc; i++) fat(4 + i, i + 1 < fc ? 5 + i : 0xFFFF);
    unsigned char *r = sec(ROOT0);
    ent(r, "RFOS UEFI  ", 0x08, 0, 0);                                     /* the volume's label */
    ent(r + 32, "EFI        ", 0x10, 2, 0);
    unsigned char *d = clu(2);
    ent(d, ".          ", 0x10, 2, 0); ent(d + 32, "..         ", 0x10, 0, 0);
    ent(d + 64, "BOOT       ", 0x10, 3, 0);
    d = clu(3);
    ent(d, ".          ", 0x10, 3, 0); ent(d + 32, "..         ", 0x10, 2, 0);
    ent(d + 64, "BOOTX64 EFI", 0x20, 4, (unsigned long)n);
    if (fread(clu(4), 1, n, f) != (size_t)n) return 1;
    fclose(f);
    FILE *o = fopen(argv[2], "wb"); if (!o || fwrite(v, 1, vlen, o) != vlen) return 1; fclose(o);
    fprintf(stderr, "%s: FAT16, %u sectors from LBA %u, head %lu bytes, file %ld bytes\n", argv[2], TOTAL, HIDDEN, vlen, n);
    return 0;
}
