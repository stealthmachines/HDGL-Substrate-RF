#!/bin/sh
# build.sh: build/ember.bin, and what it is sent as: build/rfos-ember.zip
cd "$(dirname "$0")/.." || exit 1
P=phyllotaxis
python3 ember/shake.py ember/ember.asm $P/strands/hdgl_audio_dma.asm $P/strands/hdgl_delta.asm \
  $P/strands/rf_wf.asm $P/strands/rf_ladder_modem.asm > ember/parts.inc &&
nasm -f bin -w-all -I $P/basin/ -I ember/ ember/ember.asm -o build/ember.bin &&
python3 - <<'P'
import zipfile, zlib
d = open('build/ember.bin', 'rb').read(); d += bytes(-len(d) % 512)
z = zipfile.ZipInfo('rfos.img'); z.compress_type = zipfile.ZIP_DEFLATED
with zipfile.ZipFile('build/rfos-ember.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as f: f.writestr(z, d, compresslevel=9)
print('ember: %d bytes on the stick, %d as a .zip' % (len(d), len(open('build/rfos-ember.zip', 'rb').read())))
P
python3 - <<'P'
import base64, gzip, zlib
d = open('build/ember.bin', 'rb').read(); d += bytes(-len(d) % 512)
s = open('tools/burn/burn.in.cmd', 'rb').read() + base64.b64encode(gzip.compress(d, 9, mtime=0)) + b'\n'
open('build/burn.cmd', 'wb').write(s)
c = zlib.compressobj(9, zlib.DEFLATED, -15); z = c.compress(s) + c.flush(); open('build/burn.z', 'wb').write(z)
print('burn.cmd: %d bytes, %d by sound' % (len(s), len(z)))
P
