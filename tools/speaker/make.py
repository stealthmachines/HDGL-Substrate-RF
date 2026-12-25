#!/usr/bin/env python3
"""make.py: mother.html (the broadcaster) and TRANSCRIPT.txt (what a person reads
aloud), from ark.html, ear.js, ark.js, save.js and the built image. Run ember/build.sh first.

The steps, each making the next:
    ark.html   typed by ear: hears one tone a letter and types it into itself
    ear.js     hears eleven tones at once, each with its place and a check
    ark.js     the ark page: chat both ways, and blocks to run or save
    save.js    saves burn.cmd, the small rfOS (ember) with its stick writer
    ember      hears the whole rfOS over a cable, writes it over itself, starts it

ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
"""
import base64, json, os, re, zlib
from core import core
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.join(here, '..', '..', 'build')
rd = lambda f: open(os.path.join(here, f)).read().strip().replace('\n', '')
b64 = lambda b: base64.b64encode(b).decode()
line, ear = rd('ark.html'), rd('ear.js')
assert len(rd('ark.js')) + 46 < 2 * 768 and len(rd('save.js')) < 2 * 250
assert 1025 + os.path.getsize(os.path.join(root, "burn.z")) / 2 < 8000
c = zlib.compressobj(9, zlib.DEFLATED, -15)
data = {'ear': ear, 'ark': rd('ark.js'), 'save': rd('save.js'),
        'burn': b64(open(os.path.join(root, 'burn.z'), 'rb').read()),
        'core': b64(c.compress(core(os.path.join(root, 'hdgl_substrate_rf.img'))) + c.flush())}
page = open(os.path.join(here, 'mother.in.html')).read()
for k, v in (('TONES', open(os.path.join(here, 'tones.js')).read().replace('</', '<\\/')), ('HURRY', open(os.path.join(here, 'hurry.js')).read()),
             ('DATA', json.dumps(data).replace('</', '<\\/'))): page = page.replace('/*%s*/' % k, v)
open(os.path.join(here, 'mother.html'), 'w').write(page)

SAY = {'<': 'shift comma', '>': 'shift period', '(': 'shift 9', ')': 'shift 0', '{': 'shift open bracket',
       '}': 'shift close bracket', ':': 'shift semicolon', '&': 'shift 7', '|': 'shift backslash', '=': 'equals',
       "'": 'apostrophe', '.': 'period', ',': 'comma', ';': 'semicolon', '-': 'minus', ' ': 'space'}
TIMES = {2: 'twice', 3: 'three times'}
items = [m[0] for m in re.finditer(r'[A-Za-z]+|\d+|([^\w])\1*', line)]
assert ''.join(items) == line
def say(t):
    if t[0].isdigit(): return ', '.join(t)
    if t[0].isalpha():
        w = re.findall(r'[A-Z]?[a-z]+|[A-Z]', t)
        return ' '.join(('capital ' + x.lower()) if x[0].isupper() else x for x in w) + ('' if len(w) == 1 else '   (one word)')
    return SAY[t[0]] + (', ' + TIMES[len(t)] if len(t) > 1 else '')
things = len(items)
out = ['''THE ARK, BY EAR                                    for one reader, US keyboard

You have a computer and no internet. Type one line, and it will hear the rest.
Open Notepad, or any plain text editor. Do not press Enter. Type a space only when
I say space. "Shift 9" means hold shift and press 9. "Capital" makes the next
letter a capital. Everything else is small.
''']
for i, t in enumerate(items, 1):
    out.append('%3d.  %-26s %s' % (i, t if t != ' ' else '(space)', say(t)))
out.append('''
That is all: %d things, %d key presses.
Save it. Choose "All files", and name it  ark.html   (ark, period, h, t, m, l).
Open it with Chrome or Edge, and allow the microphone. Now hold it near the sound.
The page fills with letters, then clears, then says ark. After that you can type to
us, and we to you.

The line, whole, for checking:

%s
''' % (things, len(line), line))
open(os.path.join(here, 'TRANSCRIPT.txt'), 'w').write('\n'.join(out))
print('mother.html %d KB; the line: %d things, %d key presses' % (len(page) // 1024, things, len(line)))
