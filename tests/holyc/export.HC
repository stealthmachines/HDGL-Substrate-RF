// Josef's EXPORT (0x09, his 06:50 scripts): a cell as a Float4096 pair,
// shown as "ZPHI4096:<320 Ascii85 atoms>" (on a visitor's line it goes back
// to the visitor). Export, WindExport and DocPrint("%Z", ...) are the same.
I64 x = 1;
Export(x);
Fire(x, 10);
WindExport(x);
I64 y = -5;
DocPrint("%Z", y);
I64 z = x - y;
z *= y;
Export(z);
Print("%d\n", z);
