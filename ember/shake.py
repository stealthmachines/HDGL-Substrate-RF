#!/usr/bin/env python3
"""shake.py: only the pieces of rfOS that the ember touches.

    python3 shake.py main.asm source.asm... > parts.inc

Cuts each source at its outer labels, starts from every name main.asm mentions,
and keeps what those pieces mention in turn. Nothing is rewritten: the ember runs
the same lines as rfOS.
"""
import re, sys
main = open(sys.argv[1]).read()
def strip(l):                                    # the comment goes, a quoted ; stays
    return re.match(r'''(?:[^;'"]|'[^'\n]*'|"[^"\n]*")*''', l)[0]
word = re.compile(r'(?<![\w.])[A-Za-z_]\w*')
mine = set(re.findall(r'(?m)^([A-Za-z_]\w*):', main))
blocks, equs = {}, {}
for name in sys.argv[2:]:
    sect, cur, prev, skip = 'text', None, None, []
    for l in open(name):
        s = strip(l).rstrip()
        t = s.strip()
        if t.startswith('%'):                    # conditions: the metal build, no hatch
            k = t.split()
            if k[0] in ('%ifdef', '%ifndef'):
                on = k[1] in ('HDGL_METAL', 'NO_OVERLORD')
                skip.append(on != (k[0] == '%ifdef'))
            elif k[0] == '%elifdef': skip[-1] = True
            elif k[0] == '%else': skip[-1] = not skip[-1]
            elif k[0] == '%endif': skip.pop()
            elif k[0] != '%include': sys.exit('%s: %s' % (name, t))
            continue
        if any(skip) or not t: continue
        m = re.match(r'section\s+\.(\w+)', t)
        if m: sect, cur, prev = m[1], None, None; continue
        m = re.match(r'(\w+)\s+equ\s+(.*)', t)
        if m: equs[m[1]] = m[2]; continue
        m = re.match(r'([A-Za-z_]\w*):', s)
        if m:
            cur = m[1]
            blocks[cur] = [sect, [], None]
            if prev: blocks[prev][2] = cur
            prev = cur
        if cur: blocks[cur][1].append(s)
        elif not t.startswith('align'): sys.exit('%s: outside a label: %s' % (name, t))
def falls(b):
    if b[0] != 'text': return False
    last = re.sub(r'^\.?\w+:\s*', '', b[1][-1].strip()) or 'nop'
    return not re.match(r'(jmp|ret|times|d[bwdq]|align)\b', last)
keep, todo = [], set(word.findall('\n'.join(strip(l) for l in main.split('\n')))) - mine
done, used = set(), []
while todo:
    w = todo.pop()
    if w in done or w in mine: continue
    done.add(w)
    if w in equs: todo |= set(word.findall(equs[w])); used.append(w)
    if w in blocks:
        b = blocks[w]
        todo |= set(word.findall('\n'.join(b[1])))
        if falls(b) and b[2]: todo.add(b[2])
print('; made by shake.py from rfOS\'s own sources: do not edit')
for w in equs:
    if w in done: print('%s equ %s' % (w, equs[w]))
for sect in ('text', 'data', 'bss'):
    print('section .' + sect)
    for w, b in blocks.items():
        if w in done and w not in mine and (b[0] == sect or sect == 'data' and b[0] not in ('text', 'bss')):
            if sect == 'bss': print('alignb 8')
            print('\n'.join(b[1]))
