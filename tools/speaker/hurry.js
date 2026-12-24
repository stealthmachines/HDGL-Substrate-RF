// hurry.js: rfOS's waterfall carrier (phyllotaxis/strands/rf_wf.asm), sending
// side, for a browser. 84 tones at once, 14.4 kbit/s, over an audio cable.
// The ember (ember/ember.asm) is what listens.
const Hurry = (() => {
  const M = (1n << 64n) - 1n, P = (1n << 61n) - 1n, text = s => new TextEncoder().encode(s);
  const join = (...a) => Uint8Array.from(a.flatMap(x => [...x]));
  const le = (n, k) => Uint8Array.from({ length: k }, (_, i) => Number(BigInt(n) >> BigInt(8 * i) & 255n));
  function phimix(key, data, out) {            // strands/hdgl_delta.asm: zh_phimix
    let a = 1n, b = 0n, c = 3n;
    const step = () => { [a, b] = [a + b & M, a]; }, air = () => { c = (c * c + P - 2n) % P; };
    const absorb = d => {
      for (let i = 0; i < d.length; i += 4) {
        let w = 1n; for (let j = 0; j < 4 && i + j < d.length; j++) w += BigInt(d[i + j]) << BigInt(8 * j);
        a = a + w & M; step(); c = ((a & P) + (b & P) + c) % P; air(); step();
      }
    };
    absorb(le(key.length, 8)); absorb(key); absorb(data); absorb(le(data.length, 8));
    const r = new Uint8Array(out);
    for (let i = 0; i < out; i += 7) { step(); c = ((a & P) + c) % P; air(); r.set(le(c, 7).subarray(0, out - i), i); }
    return r;
  }
  const key = phimix(phimix(le(0x3053, 16), text('zchg-rf-link'), 32), text('hdgl-atom-select v1\x01'), 32);
  const HAM = [0, 7, 0x19, 0x1E, 0x2A, 0x2D, 0x33, 0x34, 0x4B, 0x4C, 0x52, 0x55, 0x61, 0x66, 0x78, 0x7F], TURN = [32, 96, 224, 160];
  const cos = Float64Array.from({ length: 256 }, (_, i) => Math.cos(i * Math.PI / 128)), keys = [];
  function frame(bytes) {                       // → 48 kHz samples, -1 to 1
    const n = Math.ceil(bytes.length / 12) + 2, x = new Float32Array(n * 320), run = new Uint8Array(84);
    for (let s = 0; s < n; s++) {
      if (s > 1) {
        const two = new Uint8Array(84);
        for (let w = 0; w < 24; w++) {
          const h = HAM[(bytes[(s - 2) * 12 + (w >> 1)] || 0) >> 4 * (w & 1) & 15];
          for (let i = 0; i < 7; i++) if (h >> i & 1) { const p = i * 24 + w; two[p >> 1] |= 1 << (p & 1); }
        }
        for (let b = 0; b < 84; b++) run[b] += TURN[two[b]];
      }
      const k = keys[s] = keys[s] || phimix(key, join(text('WF'), le(s, 4)), 84);
      for (let i = 0; i < 256; i++) {
        let v = 0; for (let b = 0; b < 84; b++) v += cos[(b + 4) * i + run[b] + k[b] & 255];
        x[s * 320 + 64 + i] = v *= 700 / 32768; if (i > 191) x[s * 320 + i - 192] = v;
      }
    }
    return x;
  }
  // piece i of n: 256 bytes for half-sector `where` of the stick
  const piece = (i, n, where, d) => {
    const f = join([90, 82, 0], le(264, 2), le(i, 8), le(n, 4), le(where, 4), d);
    return frame(join(f, phimix(key, f, 8)));
  };
  // core: runs of [first sector (4), sectors (4), their bytes]. Last sectors first,
  // so that the ember on the stick is written over last.
  function pieces(core) {
    const v = new DataView(core.buffer, core.byteOffset), out = [];
    for (let o = 0; o < core.length;) {
      const at = v.getUint32(o, true), n = v.getUint32(o + 4, true); o += 8;
      for (let i = 0; i < n * 512; i += 256) out.push([at * 2 + i / 256, core.subarray(o + i, o + i + 256)]);
      o += n * 512;
    }
    out.sort((p, q) => (q[0] >> 1) - (p[0] >> 1) || p[0] - q[0]);
    return out.map(([w, d], i) => () => piece(i, out.length, w, d));
  }
  return { pieces };
})();
