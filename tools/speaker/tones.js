// tones.js: the audio QR code, as samples (-1 to 1) at R a second.
//
// Part 1 is for ark.html: a letter is one tone, 4 FFT bins (of 2048) a letter,
// so letter c sounds at (4c + 1.5) x rate / 2048 Hz. The page types what it hears
// into itself; <script>..</script> runs. rate is the listener's own: 48000 or 44100.
//
// Part 2 is for ear.js: 11 tones at once, each one of 16 steps of 3 bins. Together
// they are one number, place and two letters inside a check:
//     ((salt x 2^28 + place x 65536 + two letters) x 3497 + 1
// Each says where it belongs, so a lost one is simply caught the next time round.
const Tones = {
  letters(text, T, rate, R) {
    const N = R * T | 0, x = new Float32Array(N * text.length);
    let ph = 0;                                 // no rest between them: in a rest it would type noise
    [...text].forEach((c, i) => {
      const w = 2 * Math.PI * (4 * c.charCodeAt() + 1.5) * rate / 2048 / R;
      for (let j = 0; j < N; j++) x[i * N + j] = .25 * Math.min(1, j / 99, (N - j) / 99) * Math.sin(ph += w);
    });
    return x;
  },
  chords(list, T, rate, R, round = 0) {
    const N = R * T | 0, x = new Float32Array(N * list.length);
    list.forEach(([p, v], i) => {
      let n = ((i * 7 + round * 5) % 16 * 2 ** 28 + p * 65536 + v) * 3497 + 1;
      for (let g = 512; g >= 32; g -= 48, n = Math.floor(n / 16)) {
        const w = 2 * Math.PI * (g + n % 16 * 3 + 1) * rate / 2048 / R;
        for (let j = 0; j < N; j++) x[i * N + j] += .05 * Math.min(1, j / 200, (N - j) / 200) * Math.cos(w * j + g * g);
      }
    });
    return x;
  },
  // letters (bytes) as [place, two letters]..., from place b on
  places(b, s) { const w = []; for (let i = 0; i < s.length; i += 2) w.push([b + i / 2, s.charCodeAt(i) * 256 + (s.charCodeAt(i + 1) || 0)]); return w; },
  // with its length in front, as ark.js reads it
  block(b, s) { return [[b, s.length], ...this.places(b + 1, s)]; },
  // a page's code that runs only once all of it is there
  program(js) {
    const N = Math.ceil((js.length + 45) / 2);
    return this.places(0, ('if(L.slice(0,' + N + ').join("").length==' + 2 * N + '){' + js + '}//').padEnd(2 * N));
  },
};
