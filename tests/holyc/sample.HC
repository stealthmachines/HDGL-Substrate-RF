// Josef's sample, and more
U0 Main()
{
  I64 count = 0;
  count = 2;
  if (count > 0) {
    count += 1;
  }
  while (count < 8) {
    count += 1;
  }
  Print("%d\n", count);
  I64 f = 1, g;
  I64 x = 1;
  Fire(x, 10);
  Print("%d\n", x);
  Water(x, 10);
  Print("%d\n", x);
  I64 big = 123456789012;
  big = big * 3 - count;
  Print("%d\n", big);
  I64 i = 0;
  I64 s = 0;
  while (i < 10) { s += i; i++; }
  if (s == 45) { "sum ok\n"; } else { "sum wrong\n"; }
}
Main;
