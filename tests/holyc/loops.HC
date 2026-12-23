I64 i, s = 0;
for (i = 1; i <= 10; i++) s += i * i;
Print("sum of squares 1..10 = %d, i = %d\n", s, i);
if (s > 300) "big\n"; else "small\n";
I64 n = 0;
while (n < 3) if (n == 1) { "one\n"; n++; } else n++;
Print("n=%d 100%%\n", n);
for (i = 0; i < 3; i++) for (n = 0; n < 2; n++) Print("(%d,%d) ", i, n);
"\n";
