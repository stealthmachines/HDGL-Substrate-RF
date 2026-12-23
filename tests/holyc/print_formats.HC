// TempleOS's Print formats (Kernel/StrPrint.HC), the integer codes, and
// T:/Demo/Print.HC's integer lines.
I64 x = 123456789, y = -42, z = 0xDEADBEEF, w = 12345;
"%10h?d\n", x;
"%10h?d\n", w;
"%10h3d\n", x;
"%10h3d\n", w;
"%10,h3d\n", x;
"%10,h3d\n", w;
"%h25c\n", 'x';
"%h*c\n", 25, 'y';
'zzzz\n';
'\n';
"fmt [%d] [%8d] [%-8d] [%08d] [%u]\n", y, y, y, y, y;
"fmt [%,d] [%012,d] [%,u]\n", x, x, x;
"fmt [%x] [%X] [%,X] [%016X] [%b] [%,b] [%12b]\n", z, z, z, z, w, w, w;
"fmt [%4td] [%5tx] [%c] [%C] [%-4c|] [%4c|] [%h3c] [%h?c]\n", x, z, 'ab', 'ab', 'q', 'q', 'k', 'k';
"fmt [%h?d] [%h?d] [%h?d] [%h6d] [%h-3d] [%12.3h3d] [%h?d]\n", 0, 7, 999999, x, w, x, -x;
"fmt [%h9d] [%h-6d] [%.2h?d] [%.7,h?d]\n", x, w, x, x;
I64 big = 1;
big <<= 62;
"fmt [%d] [%h?d] [%x] [%u]\n", big, big, big, -1;
Print("%d and %%d\n", x);
