"""Pushes edge colours out under transparent pixels, so mip levels do not get dark fringes. Usage: dilate.py raw.png out.png [linear]"""
import sys, numpy as np
from PIL import Image
a = np.asarray(Image.open(sys.argv[1]).convert('RGBA')).astype(np.float32) / 255; rgb, al = a[..., :3], a[..., 3:]
lv = [(rgb * al, al)]
while min(lv[-1][0].shape[:2]) > 1:
    f = lambda x: (x[::2, ::2] + x[1::2, ::2] + x[::2, 1::2] + x[1::2, 1::2]) / 4; lv.append((f(lv[-1][0]), f(lv[-1][1])))
c = lv[-1][0] / np.maximum(lv[-1][1], 1e-5)
for p, w in reversed(lv[:-1]): u = c.repeat(2, 0).repeat(2, 1)[:p.shape[0], :p.shape[1]]; k = np.clip(w * 4, 0, 1); c = p / np.maximum(w, 1e-5) * k + u * (1 - k)
if len(sys.argv) < 4: c = np.clip(c, 0, 1) ** (1 / 2.2)
Image.fromarray((np.clip(np.concatenate([c, al], 2), 0, 1) * 255).round().astype(np.uint8)).save(sys.argv[2])
