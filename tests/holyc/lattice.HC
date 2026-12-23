/* Fibonacci on the lattice: phi^n = F(n) phi + F(n-1) */
I64 k, y = 1, a = -7;
I64 b = a * a * a;
b <<= 100; b >>= 98;
Print("(-7)^3 * 4 = %d\n", b);
for (k = 1; k <= 90; k += 10) {
  
  Fire(y, 10);
  Print("phi^%d = %d\n", k + 9, y);
}
y = 1; Fire(y, 300); Water(y, 299);
Print("phi^300 / phi^299 = %d\n", y);
I64 z = 5 - a * (2 + a) - 0x10;
if (z != -46) "wrong\n"; else Print("z = %d\n", z);
I64 w = 1 << 40;
w -= 1000000;
Print("%d %d\n", w, -w);
