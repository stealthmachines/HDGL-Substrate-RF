// fib_768_bench.HC: Josef's 768-bit climb past 2^500 (his 07:36 message),
// five Float4096 checkpoints. His "ladder += 180" stood for 180 FIRE steps;
// in rfOS += adds, so the steps are written Fire(ladder, 180). His seed
// (a, b) = (1, 1) is 1 after two FIRE steps: checkpoint 0 is his step 2.
U0 Main() {
    I64 ladder = 1;
    Fire(ladder, 2);         // (1, 1): F_2 phi + F_1
    Export(ladder);          // checkpoint 0
    Fire(ladder, 180);       // step 182, about 2^125
    Export(ladder);          // checkpoint 1
    Fire(ladder, 180);       // step 362, about 2^250
    Export(ladder);          // checkpoint 2
    Fire(ladder, 180);       // step 542, about 2^375
    Export(ladder);          // checkpoint 3
    Fire(ladder, 185);       // step 727, about 2^503
    Export(ladder);          // checkpoint 4
    Print("%d\n", ladder);
}
Main;
