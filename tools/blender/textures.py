"""Packs all textures as ASTC with mips: .sbt = 'SBT1', then width, height, layers, mips, block, sRGB flag, then data layer by layer, mip by mip.
Usage: textures.py scratch_dir astcenc out_dir"""
import sys, os, struct, subprocess, tempfile, numpy as np
from PIL import Image
S, ENC, OUT = sys.argv[1:4]; os.makedirs(OUT, exist_ok=True); tmp = tempfile.mkdtemp(dir=S); lin = lambda a: np.where(a <= .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4); srgb = lambda a: np.where(a <= .0031308, a * 12.92, 1.055 * np.maximum(a, 1e-9) ** (1 / 2.4) - .055)
def load(p, size=None, mode='RGB'):
    i = Image.open(p).convert(mode); i = i.resize((size, size), Image.LANCZOS) if size and i.width != size else i; return np.asarray(i).astype(np.float32) / 255
def mips(a, is_srgb, coverage=None, normal=False):
    x = np.concatenate([lin(a[..., :3]), a[..., 3:]], -1) if is_srgb else a; out = [a]; cov = (a[..., 3] > coverage).mean() if coverage else 0
    while x.shape[0] > 4:
        x = (x[::2, ::2] + x[1::2, ::2] + x[::2, 1::2] + x[1::2, 1::2]) / 4; y = np.concatenate([srgb(x[..., :3]), x[..., 3:]], -1) if is_srgb else x.copy()
        if coverage:  # Keep the same share of leaf at every size, so far trees do not go bald.
            lo, hi = .5, 8.
            for _ in range(18): m = (lo + hi) / 2; lo, hi = (m, hi) if (x[..., 3] * m > coverage).mean() < cov else (lo, m)
            y[..., 3] = np.clip(x[..., 3] * lo, 0, 1)
        out.append(y)
    return out
def pack(name, layers, block, is_srgb, coverage=None, quality='-medium'):
    if ONLY and name not in ONLY: return
    data, w = b'', layers[0].shape[0]; n = 0
    for a in layers:
        ms = mips(a, is_srgb, coverage); n = len(ms)
        for m in ms:
            p, q = tmp + '/a.png', tmp + '/a.astc'; Image.fromarray((np.clip(m, 0, 1) * 255).round().astype(np.uint8), 'RGBA').save(p); r = subprocess.run([ENC, '-cs' if is_srgb else '-cl', p, q, f'{block}x{block}', quality, '-silent'], capture_output=True, text=True); assert r.returncode == 0, r.stderr; data += open(q, 'rb').read()[16:]
    open(f'{OUT}/{name}.sbt', 'wb').write(b'SBT1' + struct.pack('<6I', w, w, len(layers), n, block, int(is_srgb)) + data); print(name, w, len(layers), 'layers', round(len(data) / 1e6, 1), 'MB')
one = lambda a, v=1.: np.concatenate([a, np.full(a.shape[:2] + (1,), v, np.float32)], -1)
def planks(size=1024, n=8, seed=4):
    """Weathered larch boards, drawn from scratch: grain, knots, gaps and nails. Boards run along v. Tiles."""
    r = np.random.default_rng(seed); y, x = np.mgrid[0:size, 0:size] / size; h = np.zeros((size, size)); col = np.zeros((size, size, 3)); f = lambda yy, xx, s, k: sum(np.cos(2 * np.pi * (a * yy + b * xx) + c) * g for a, b, c, g in k) * s
    for i in range(n):
        m = (x * n).astype(int) == i; u = x * n - i; w = 2 * np.pi * y; o = r.uniform(0, 6.28, 6); wob = .06 * np.sin(w + o[0]) + .035 * np.sin(2 * w + o[1]) + .02 * np.sin(5 * w + o[2]); ky, ku = r.uniform(.1, .9), r.uniform(.25, .75); d = np.hypot((np.abs((y - ky + .5) % 1 - .5)) * 7, (u - ku) * 1.6); knot = np.exp(-(d / .22) ** 2); rings = np.sin((u + wob + .16 * np.exp(-(d / .5) ** 2) * np.sign(u - ku)) * 62 + o[3]) * .5 + .5; fine = np.sin((u + wob * 1.1) * 240 + 3 * np.sin(3 * w + o[4])) * .5 + .5; t = r.uniform(.75, 1.15); base = np.array([.33, .185, .095]) * t; c = base * (1 - .32 * rings[..., None] ** 3 - .14 * fine[..., None]) * (1 - .65 * knot[..., None]) + np.array([.05, .055, .06]) * r.uniform(0, .5); e = np.minimum(u, 1 - u); gap = np.clip(e / .035, 0, 1); col[m] = (c * (.12 + .88 * gap[..., None] ** .6))[m]; h[m] = (gap ** .5 * 1.0 - .10 * rings ** 3 - .05 * fine - .12 * knot)[m]
    gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 1.6, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 1.6; l = np.sqrt(gx ** 2 + gy ** 2 + 1); return srgb(np.clip(col, 0, 1)), np.stack([-gx / l * .5 + .5, gy / l * .5 + .5, np.full_like(h, .74), np.clip(h * .8, 0, 1)], -1)
ONLY = sys.argv[4:]
LAYERS = ['leafy_grass', 'aerial_grass_rock', 'forrest_ground_01', 'rock_face', 'cliff_side', 'gravel_floor', 'snow_02', 'rocks_ground_06', 'asphalt_02', 'pine_bark', 'plastered_wall', 'stone_wall', 'roof_tiles', 'concrete_wall_008', '@planks']
D, N = [], []
for l in LAYERS:
    if l == '@planks': c, n = planks(); D.append(one(c.astype(np.float32))); N.append(n.astype(np.float32)); continue
    c = load(f'{S}/tex/{l}_diff.jpg', 1024); n = load(f'{S}/tex/{l}_nor_gl.jpg', 1024); r = load(f'{S}/tex/{l}_rough.jpg', 1024, 'L'); g = lin(c).mean(-1); lo, hi = np.percentile(g, (2, 98)); D.append(one(c)); N.append(np.stack([n[..., 0], n[..., 1], r, np.clip((g - lo) / (hi - lo), 0, 1)], -1))
pack('ground_color', D, 6, True); pack('ground_detail', N, 6, False)
for b in 'mf': pack(f'rider_{b}_color', [one(load(f'{S}/baked/rider_{b}_color.png'))], 5, True); pack(f'rider_{b}_mask', [one(load(f'{S}/baked/rider_{b}_mask.png'))], 6, False); pack(f'rider_{b}_normal', [one(load(f'{S}/baked/rider_{b}_normal.png'))], 5, False)
for b in 'mf': pack(f'head_{b}_color', [one(load(f'{S}/baked/head_{b}_color.png'))], 5, True); pack(f'head_{b}_normal', [one(load(f'{S}/baked/head_{b}_normal.png'))], 5, False)
pack('foliage_color', [load(f'{S}/baked/foliage_color.png', mode='RGBA')], 5, True, coverage=.42); pack('foliage_normal', [one(load(f'{S}/baked/foliage_normal.png'))], 6, False)
def spread(a):
    """Leaf colour carried outwards into the empty parts, so that no dark rim shows where a leaf ends."""
    c, w = a[..., :3] * a[..., 3:], a[..., 3:].copy(); lv = [(c, w)]
    while lv[-1][0].shape[0] > 2: c, w = lv[-1]; f = lambda x: (x[::2, ::2] + x[1::2, ::2] + x[::2, 1::2] + x[1::2, 1::2]) / 4; lv.append((f(c), f(w)))
    o = lv[-1][0] / np.maximum(lv[-1][1], 1e-4)
    for c, w in lv[-2::-1]: o = np.repeat(np.repeat(o, 2, 0), 2, 1); k = np.clip(w * 8, 0, 1); o = np.where(w > 1e-3, c / np.maximum(w, 1e-3), o) * k + o * (1 - k)
    return np.dstack([o, a[..., 3]])
for s in ('spring', 'summer', 'autumn', 'winter'):  # The park's leaves through the year (park_leaves.py).
    if os.path.exists(f'{S}/baked/leaves_{s}_color_raw.png'):
        a = np.asarray(Image.open(f'{S}/baked/leaves_{s}_color_raw.png').convert('RGBA'), np.float32) / 255; a[..., :3] = srgb(a[..., :3]); n = np.asarray(Image.open(f'{S}/baked/leaves_{s}_normal_raw.png').convert('RGBA').resize((1024, 1024), Image.BOX), np.float32) / 255; m = spread(n); m[..., 3] = 1
        pack(f'park_leaves_{s}_color', [spread(a)], 6, True, coverage=.42); pack(f'park_leaves_{s}_normal', [m], 6, False)
if os.path.isdir(f'{S}/cp/rbx/a'):  # People in the park (park_people.py): the clothes, then face and hair side by side, for each of them.
    import glob; names = 'Sports_Male_04 Sports_Female_02 Male_Adult_10 Male_Adult_18 Male_Adult_05 Male_Adult_09 Male_Adult_17 Female_Adult_05 Female_Adult_07 Female_Adult_08 Female_Adult_13 Business_Male_01'.split(); L = []
    if not ONLY or 'people_color' in ONLY:
        for n in names:
            g = lambda k: (glob.glob(f'{S}/cp/rbx/a/{n}/*_{k}_color.tga') or [None])[0]; pic = lambda k, w: np.asarray(Image.open(g(k)).convert('RGBA').resize((w, 1024), Image.LANCZOS), np.float32) / 255
            b = pic('body', 1024).copy(); b[..., 3] = 1; h = np.zeros((1024, 1024, 4), np.float32); h[:, :512] = pic('head', 512); h[:, :512, 3] = 1
            if g('opacity'): h[:, 512:] = spread(pic('opacity', 512)[:, :, :].repeat(2, 1))[:, ::2]
            L += [b, h]
        import json; g = open(f'{S}/cp/horse/72506539.glb', 'rb').read(); n = struct.unpack('<I', g[12:16])[0]; j = json.loads(g[20:20 + n]); v = j['bufferViews'][j['images'][0]['bufferView']]; o = 28 + n + v.get('byteOffset', 0); import io; c = np.asarray(Image.open(io.BytesIO(g[o:o + v['byteLength']])).convert('RGBA'), np.float32) / 255; c = c.copy(); c[..., 3] = 1; L.append(c)  # The carriage horse's coat (Draft Horse by BlueMesh).
        pack('people_color', L, 8, True, coverage=.4)
