"""Packs the picture art.py made for the app. Usage: pack.py ART.png ASTCENC OUT.sbt"""
import sys, os, struct, subprocess, tempfile
from PIL import Image
src, enc, out = sys.argv[1:4]; im = Image.open(src).convert('RGB'); w = im.width; data = b''; n = 0
with tempfile.TemporaryDirectory() as d:
    while w >> n >= 8: im.resize((w >> n, w >> n), Image.BOX).save(d + '/a.png'); subprocess.run([enc, '-cs', d + '/a.png', d + '/a.astc', '5x5', '-medium', '-silent'], check=True); data += open(d + '/a.astc', 'rb').read()[16:]; n += 1
open(out, 'wb').write(b'SBT1' + struct.pack('<6I', w, w, 1, n, 5, 1) + data); print(n, 'sizes', round(len(data) / 1e6, 1), 'MB')
