#!/usr/bin/env python3
"""make-broadcast.py: an ark terminal a person builds by ear.

A voice dictates one line (ark.html) into any text editor; that page then hears
the rest (ark.js) as tones, checks it and becomes the terminal.

    python3 make-broadcast.py            writes mother.html, the broadcaster for
                                         any computer with a browser and a speaker
    python3 make-broadcast.py -w         also broadcast.wav (needs espeak-ng), to
                                         play from anything: a phone, a radio

The tones are rfOS's octave ladder with one rung lit at a time, S2 to S6: 750,
1500, 3000, 6000, 12000 Hz. Only a change of tone means anything, so nobody keeps
time: the step up (1 to 4, round and round) is two bits, four steps a letter, 40
ms a tone. A tone held 0.4 s ends a part: its number, up to 60 letters, and one
letter that makes the sum v = v*31 + letter (mod 256) come out 0. A part that
doesn't is dropped and caught on the next round.

ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
"""
import array, json, math, os, re, subprocess, sys, tempfile, wave
here = os.path.dirname(os.path.abspath(__file__))
seed = open(os.path.join(here, 'ark.html')).read().strip()
ark = open(os.path.join(here, 'ark.js')).read()
PART, STEP, HOLD = 60, .04, .4

NATO = dict(zip('abcdefghijklmnopqrstuvwxyz', '''alpha bravo charlie delta echo foxtrot golf hotel
    india juliett kilo lima mike november oscar papa quebec romeo sierra tango uniform victor
    whiskey x-ray yankee zulu'''.split()))
SAID = {'<': 'less than', '>': 'greater than', '=': 'equals', '(': 'open round', ')': 'close round',
        '{': 'open curly', '}': 'close curly', '[': 'open square', ']': 'close square', ';': 'semicolon',
        ':': 'colon', '.': 'dot', ',': 'comma', '"': 'double quote', '!': 'exclamation mark',
        '/': 'slash', '|': 'upright bar', '&': 'ampersand', '%': 'percent', '*': 'star', '+': 'plus',
        '-': 'minus', ' ': 'space'}

def spoken(s):
    """the line in pieces a person can type: [(letters, words)]"""
    out = []
    for piece in re.findall(r'[^;{}]+[;{}]*|[;{}]+', s):
        w = []
        for t in re.findall(r'[A-Za-z]+|\d|.', piece):
            if t.isdigit(): w.append(t)
            elif not t.isalpha(): w.append(SAID[t])
            elif len(t) == 1: w.append(('capital ' if t.isupper() else '') + NATO[t.lower()])
            else:
                for p in re.findall(r'[A-Z]?[a-z]+|[A-Z]', t):
                    if len(p) == 1: w.append('capital ' + NATO[p.lower()])
                    elif p in ('async', 'eval', 'eof'): w.append('spelled ' + ' '.join(NATO[c] for c in p))
                    else: w.append(('capital ' if p[0].isupper() else '') + 'word ' + p.lower())
        out.append((piece, ', '.join(w)))
    return out

BEFORE = ['This is the ark. With your ears and a keyboard you can build a terminal to it. '
          'You need a computer with a web browser and a microphone. No internet.',
          'Open a plain text editor. On Windows that is Notepad.',
          'You will type one long line. Never press Enter. Put a space only when I say space.',
          'When I say a word like alpha or november, type only its first letter, small. '
          'When I say, word, type that whole word, small. '
          'When I say capital, only the first letter after it is a capital.',
          'Here is the line.']
AFTER = ['That is all of it. It is %d letters long. Notepad shows the count at the bottom.' % len(seed),
         'Save it. Choose, all files, and name it, ark dot h t m l.',
         'Open that file. It shows one word, click. Click it, and allow the microphone.',
         'Hold the microphone near this speaker. The title of the page counts up to %d. '
         'If it stops short, wait for the next round. Now the tones.' % math.ceil(len(ark) / PART)]

def tones(data):
    p, out = 0, [(0, HOLD)]
    for i in range(0, len(data), PART):
        v, part = 0, bytes([i // PART]) + data[i:i + PART]
        for y in list(part) + [None]:
            if y is None: y = -v * 31 & 255
            v = v * 31 + y & 255
            for h in (6, 4, 2, 0):
                p = (p + 1 + (y >> h & 3)) % 5
                out.append((p, STEP))
        out.append((p, HOLD))
    return out

assert ark.isascii() and len(re.search(r'length==(\d+)', ark)[1]) and int(re.search(r'length==(\d+)', ark)[1]) == len(ark)
assert ''.join(a for a, _ in spoken(seed)) == seed

page = open(os.path.join(here, 'mother.in.html')).read()
data = {'seed': seed, 'ark': ark, 'before': BEFORE, 'line': spoken(seed), 'after': AFTER, 'tones': tones(ark.encode())}
open(os.path.join(here, 'mother.html'), 'w').write(page.replace('/*DATA*/', json.dumps(data).replace('</', '<\\/')))
print('mother.html: the line has %d letters, the tones last %d s a round' % (len(seed), sum(t for _, t in data['tones'])))

if '-w' in sys.argv:
    R, pcm = 48000, array.array('h')
    def rest(s): pcm.extend([0] * int(R * s))
    def voice(text, speed):
        f = tempfile.mktemp('.wav')
        subprocess.run(['espeak-ng', '-v', 'en-us', '-s', str(speed), '-w', f, text], check=True)
        w = wave.open(f); r = w.getframerate(); d = array.array('h', w.readframes(w.getnframes())); w.close(); os.remove(f)
        for i in range(int(len(d) * R / r)):
            j, k = divmod(i * r, R)
            pcm.append(int(d[j] + (d[min(j + 1, len(d) - 1)] - d[j]) * k / R))
    for t in BEFORE: voice(t, 150); rest(.8)
    for a, t in data['line']: voice(t, 145); rest(.6 + .08 * len(a))
    for t in AFTER: voice(t, 150); rest(1.2)
    rest(20)
    ph = 0.
    for _ in range(2):
        for p, t in data['tones']:
            for _ in range(int(R * t)):
                ph += 2 * math.pi * (750 << p) / R
                pcm.append(int(14000 * math.sin(ph)))
        rest(1)
    w = wave.open(os.path.join(here, 'broadcast.wav'), 'w'); w.setparams((1, 2, R, 0, 'NONE', '')); w.writeframes(pcm.tobytes()); w.close()
    print('broadcast.wav: %d s' % (len(pcm) / R))
