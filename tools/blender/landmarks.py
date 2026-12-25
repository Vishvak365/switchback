"""Places to find along the roads. Metres, front towards -y. Wheels and sails are separate models that turn round y."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from props import *; import props
for n in 'rock grass petal stone plaster wood roof glass white red steel brand2 brand black vermilion copper sail2 ice'.split(): NAMES.setdefault(n, len(NAMES))
COL = dict(vermilion=(.62, .09, .02), copper=(.20, .42, .34), sail2=(.80, .74, .60), ice=(.75, .82, .88), black=(.03, .03, .03))
_M = props.M
def M(n): return bpy.data.materials.get(n) or (material(n, COL[n], .6) if n in COL else _M(n))
def slab(P, lo, hi, mat, tile=1.):
    """A box whose large faces are divided, so that shading baked into corners stays in the corners."""
    lo, hi = np.array(lo, float), np.array(hi, float); c = lambda *k: np.array([hi[i] if k[i] else lo[i] for i in range(3)])
    for a, b, d, u, v in (((0,0,0),(1,0,0),(0,0,1),0,2), ((1,1,0),(0,1,0),(1,1,1),0,2), ((0,1,0),(0,0,0),(0,1,1),1,2), ((1,0,0),(1,1,0),(1,0,1),1,2), ((0,0,1),(1,0,1),(0,1,1),0,1), ((0,1,0),(1,1,0),(0,0,0),0,1)):
        o, e, f = c(*a), c(*b) - c(*a), c(*d) - c(*a); q = lambda l: [0, 1] if l < 1.8 else [0, .25 / l] + list(np.linspace(0, 1, max(int(l / 1.4), 1) + 1)[1:-1]) + [1 - .25 / l, 1]; U, V = q(np.linalg.norm(e)), q(np.linalg.norm(f))
        for i in range(len(U) - 1):
            for j in range(len(V) - 1): p = [o + e * U[i + x] + f * V[j + y] for x, y in ((0, 0), (1, 0), (1, 1), (0, 1))]; P.add(p, [(0, 1, 2, 3)], [(w[u] / tile, w[v] / tile) for w in p], mat, 'frame')
Z = (0, 0, 1); TAU = 2 * math.pi
def lathe(P, prof, mat, seg=48, c=(0, 0, 0), caps=(True, True), uvs=(1, 1)): P.lathe(prof, c, mat, 'frame', seg=seg, axis=Z, caps=caps, uvs=uvs)
def post(P, a, b, r, mat='wood', seg=8): P.tube([a, b], r, mat, 'frame', seg=seg, up=(0, 1, 0) if abs(a[0] - b[0]) > abs(a[1] - b[1]) else (1, 0, 0))
def gable(P, w, d0, d1, z, rise, over, mat, wall, t=.18):
    """Two roof planes along y and the triangles of wall under them."""
    k = rise / w; X = w + over
    for s in (-1, 1):
        for q, fl, m in ((t, 0, mat), (0, 1, mat)):
            v = [(0, d0, z + rise + q), (s * X, d0, z + rise - X * k + q), (s * X, d1, z + rise - X * k + q), (0, d1, z + rise + q)]; L = math.hypot(X, X * k); uv = [(0, 0), (0, L / 2), ((d1 - d0) / 2, L / 2), ((d1 - d0) / 2, 0)]
            if (s < 0) != bool(fl): v, uv = v[::-1], uv[::-1]
            quad(P, v, m, uv)
        for y, e in ((d0, 1), (d1, -1)): P.add([(0, y, z + rise), (0, y, z + rise + t), (s * X, y, z + rise - X * k + t), (s * X, y, z + rise - X * k)], [(3, 2, 1, 0) if s * e > 0 else (0, 1, 2, 3)], [(0, 0), (0, .1), (1, .1), (1, 0)], mat, 'frame')
    for y, e in ((d0 + over, 1), (d1 - over, -1)): P.add([(-w, y, z), (w, y, z), (0, y, z + rise)], [(0, 1, 2) if e > 0 else (2, 1, 0)], [(-w / 3, z / 3), (w / 3, z / 3), (0, (z + rise) / 3)], wall, 'frame')
def win(P, x, y, z, w=.5, h=.8, frame='white', face='y', s=-1):
    if face == 'y': slab(P, (x - w - .1, min(y, y + s * .06), z - h - .1), (x + w + .1, max(y, y + s * .06), z + h + .1), frame); slab(P, (x - w, min(y, y + s * .09), z - h), (x + w, max(y, y + s * .09), z + h), 'glass'); slab(P, (x - .03, min(y, y + s * .12), z - h), (x + .03, max(y, y + s * .12), z + h), frame); slab(P, (x - w, min(y, y + s * .12), z - .03), (x + w, max(y, y + s * .12), z + .03), frame)
    else: slab(P, (min(x, x + s * .06), y - w - .1, z - h - .1), (max(x, x + s * .06), y + w + .1, z + h + .1), frame); slab(P, (min(x, x + s * .09), y - w, z - h), (max(x, x + s * .09), y + w, z + h), 'glass'); slab(P, (min(x, x + s * .12), y - .03, z - h), (max(x, x + s * .12), y + .03, z + h), frame)
def rail(P, r, z, n=20, mat='white', h=1.0):
    for q in (.5, 1.0): a = np.linspace(0, TAU, 41)[:-1]; P.tube([(r * math.cos(t), r * math.sin(t), z + h * q) for t in a], .025, mat, 'frame', seg=6, up=Z, close=True)
    for t in np.linspace(0, TAU, n, endpoint=False): post(P, (r * math.cos(t), r * math.sin(t), z), (r * math.cos(t), r * math.sin(t), z + h), .022, mat, 5)
def lighthouse():
    P = Parts(); lathe(P, [(-2, 4.4), (.5, 4.3), (.6, 3.6)], 'stone', caps=(True, True), uvs=(12, 2)); r = lambda z: 2.7 - z * .066; zs = np.linspace(.5, 17, 6)
    for i in range(5): lathe(P, [(zs[i] + (zs[i + 1] - zs[i]) * t, r(zs[i] + (zs[i + 1] - zs[i]) * t)) for t in (0, .5, 1)], 'red' if i % 2 else 'white', caps=(False, False), uvs=(6, 2))
    lathe(P, [(16.6, 1.6), (17.0, 2.35), (17.25, 2.35), (17.25, .5)], 'black'); rail(P, 2.25, 17.25); lathe(P, [(17.25, 1.15), (18.0, 1.15)], 'white'); lathe(P, [(18.0, 1.08), (19.9, 1.08)], 'glass', caps=(False, False)); lathe(P, [(18.1, .32), (18.4, .45), (19.3, .45), (19.7, .30)], 'petal', 16)
    for t in np.linspace(0, TAU, 10, endpoint=False): post(P, (1.1 * math.cos(t), 1.1 * math.sin(t), 18), (1.1 * math.cos(t), 1.1 * math.sin(t), 19.9), .035, 'black', 5)
    lathe(P, [(19.9, 1.4), (20.05, 1.4), (20.5, 1.0), (20.95, .45), (21.2, .16), (21.35, .20), (21.5, .10), (22.4, .02)], 'red')
    for z in (4, 8.5, 13): win(P, 0, -r(z) + .06, z, .28, .5, 'white')
    slab(P, (-.6, -2.9, .5), (.6, -2.3, 2.9), 'wood'); slab(P, (4.2, -3.0, -1.5), (10.4, 2.2, .3), 'stone', 2); slab(P, (4.3, -2.9, .3), (10.3, 2.1, 3.1), 'white')
    Q = Parts(); gable(Q, 2.5, -3.5, 3.5, 3.1, 2.1, .5, 'red', 'white')
    for i in range(len(Q.v)): Q.v[i] = np.stack([Q.v[i][:, 1] + 7.3, -Q.v[i][:, 0] - .4, Q.v[i][:, 2]], 1)
    b = 0; inv = {k: n for n, k in Q.mats.items()}; F = 0; U = 0
    for v in Q.v:
        fs = [f for f in Q.f if b <= f[0] < b + len(v)]; k = Q.f.index(fs[0]); uv = Q.uv[sum(len(x) for x in Q.f[:k]):][:sum(len(x) for x in fs)]; P.add(v, [[i - b for i in f] for f in fs], uv, inv[Q.mat[k]], 'frame'); b += len(v)
    for x in (5.6, 9.0): win(P, x, -2.9, 1.8, .45, .6, 'wood')
    slab(P, (6.9, -2.98, .3), (7.8, -2.88, 2.4), 'wood'); slab(P, (8.2, -.3, 3.6), (8.9, .4, 6.0), 'stone', 1); return P
def windmill():
    P = Parts(); r = lambda z: 3.5 - z * .135; lathe(P, [(-2, 3.9), (.8, 3.75), (.85, r(.85))], 'stone', 40, uvs=(12, 2)); lathe(P, [(z, r(z)) for z in np.linspace(.8, 9.8, 8)], 'plaster', 40, caps=(False, False), uvs=(8, 4)); lathe(P, [(4.0, r(4) + 1.2), (4.18, r(4) + 1.2)], 'wood', 24); rail(P, r(4) + 1.1, 4.18, 16, 'wood', .9)
    for t in np.linspace(0, TAU, 12, endpoint=False): post(P, (r(2.6) * math.cos(t), r(2.6) * math.sin(t), 2.6), ((r(4) + 1.1) * math.cos(t), (r(4) + 1.1) * math.sin(t), 4.05), .06)
    lathe(P, [(9.7, 2.45), (9.9, 2.6), (10.1, 2.55), (10.9, 2.35), (11.7, 1.75), (12.3, .95), (12.6, .1)], 'roof', 32, uvs=(6, 3)); post(P, (0, 1.5, 10.7), (0, -3.15, 10.9), .22, 'wood', 10); lathe(P, [(12.5, .06), (13.4, .02)], 'black', 8)
    for z, s in ((2.2, -1), (6.4, -1), (6.4, 1)): win(P, 0, s * (r(z) - .06), z, .4, .55, 'white', 'y', s)
    slab(P, (1.3, -3.55, .3), (2.4, -2.6, 2.6), 'wood'); return P
def millsails():
    P = Parts(); lathe2 = lambda prof, m: P.lathe(prof, (0, 0, 0), m, 'frame', seg=14, axis=(0, 1, 0), caps=(True, True)); lathe2([(-.35, .15), (-.3, .32), (.15, .32), (.2, .2)], 'black')
    for k in range(4):
        a = k * TAU / 4; c, s = math.cos(a), math.sin(a); R = lambda x, y, z: (x * c - z * s, y, x * s + z * c); P.tube([R(0, 0, .1), R(0, 0, 7.2)], [(.11, .09), (.06, .05)], 'wood', 'frame', seg=6)
        for x in (.12, .72, 1.32): P.tube([R(x, -.02, 1.3), R(x, -.02 - .10 * x, 7.1)], .025, 'white', 'frame', seg=4)
        for z in np.linspace(1.3, 7.1, 16): P.tube([R(-.25, 0, z), R(1.35, -.12, z)], .02, 'white', 'frame', seg=4)
        q = [R(.1, .02, 1.3), R(1.34, -.10, 1.3), R(1.34, -.10, 7.1), R(.1, .02, 7.1)]; quad(P, q, 'sail2', [(0, 0), (1, 0), (1, 4), (0, 4)])
    return P
def ruin():
    rng = random.Random(4); P = Parts(); W = 3.2; top = lambda x, y: 9.0 + 2.2 * math.sin(x * .9 + 1) + 1.6 * math.cos(y * 1.3) - (5.4 if x > .4 and y < -.2 else 0) - (1.5 if x > 1.5 else 0)
    def wall(ax, s, t0, t1, H, T=.8):
        z = -1.5; row = 0
        while z < 12:
            h = rng.uniform(.42, .58); u = t0 - rng.uniform(0, .6)
            while u < t1:
                l = rng.uniform(.7, 1.35); a, b = max(u, t0), min(u + l, t1); u += l
                if b - a < .1: continue
                m = (a + b) / 2; x, y = (m, s) if ax else (s, m)
                if z + h > H(x, y) + rng.uniform(-.35, .35): continue
                if ax and s < 0 and abs(m) < .75 and z < 2.6 and z > -.4: continue
                if abs(m - .2) < .3 and 5 < z < 6.6: continue
                j = rng.uniform(-.05, .05); g = .012; lo, hi = ((a + g, s - T / 2 + j, z + g), (b - g, s + T / 2 + j, z + h - g)) if ax else ((s - T / 2 + j, a + g, z + g), (s + T / 2 + j, b - g, z + h - g)); slab(P, lo, hi, 'stone', 2)
            z += h; row += 1
    for s in (-1, 1): wall(1, s * W, -W - .4, W + .4, top); wall(0, s * W, -W + .4, W - .4, top)
    low = lambda x, y: 1.7 + 1.3 * math.sin(x * .7 + y * .5) - max(0, abs(y) - 7) * .3; wall(0, -8.5, -8, 3, low, .7); wall(1, -8, -8.5, -4, low, .7); wall(0, 7.8, -3, 7, low, .7)
    for _ in range(46): a, r = rng.uniform(0, TAU), rng.uniform(4.2, 9.5); s = rng.uniform(.18, .48); P.box((r * math.cos(a), r * math.sin(a), s * .4), (s, s * .8, s * .6), 'stone', 'frame', R=Matrix.Rotation(rng.uniform(0, 3), 3, (rng.random(), rng.random(), 1)), bevel=.15)
    return P
def chapel():
    P = Parts(); slab(P, (-3.0, -5.2, -1.6), (3.0, 5.2, .4), 'stone', 2); slab(P, (-2.8, -5, .4), (2.8, 5, 4.0), 'white'); gable(P, 2.8, -5.5, 5.5, 4.0, 3.2, .5, 'roof', 'white'); slab(P, (-1.35, -7.4, -1.6), (1.35, -4.7, .4), 'stone', 2); slab(P, (-1.25, -7.3, .4), (1.25, -4.8, 8.4), 'white'); slab(P, (-1.45, -7.5, 8.4), (1.45, -4.6, 8.65), 'stone', 1)
    P.grid([[(sx * r, -6.05 + sy * r, z) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for z, r in ((8.65, 1.62), (9.4, 1.15), (11.4, .62), (14.4, .06))], 'copper', 'frame', caps=(True, True), uvs=(4, 4)); post(P, (0, -6.05, 14.3), (0, -6.05, 15.7), .045, 'black'); post(P, (-.38, -6.05, 15.2), (.38, -6.05, 15.2), .045, 'black')
    for s in (-1, 1):
        for y in (-3.2, -.4, 2.4): win(P, s * 2.8, y, 2.4, .38, 1.0, 'stone', 'x', s)
        win(P, s * 1.25, -6.05, 7.1, .42, .7, 'stone', 'x', s)
    win(P, 0, -7.3, 7.1, .42, .7, 'stone'); slab(P, (-.7, -7.40, .4), (.7, -7.28, 2.9), 'wood'); slab(P, (-1.0, -8.3, -.6), (1.0, -7.3, .38), 'stone', 1)
    for x, y in ((4.6, -3), (5.4, 1), (4.8, 3.6), (-4.9, -1.5), (-5.2, 2.6)): slab(P, (x - .3, y - .08, -.5), (x + .3, y + .08, .85), 'stone', 1)
    return P
def torii():
    P = Parts(); X = 5.4
    for s in (-1, 1): P.lathe([(-1.0, .62), (.7, .60)], (s * (X + .10), 0, 0), 'black', 'frame', seg=28, axis=(0, 0, 1), caps=(True, True)); P.tube([(s * (X + .1), 0, .6), (s * (X - .22), 0, 8.0)], [(.46, .46), (.40, .40)], 'vermilion', 'frame', seg=28, up=(0, 1, 0)); slab(P, (s * X - .16 - s * .05, -.62, 6.15), (s * X + .16 - s * .05, .62, 6.45), 'vermilion')
    slab(P, (-X - 1.0, -.24, 6.05), (X + 1.0, .24, 6.62), 'vermilion'); slab(P, (-.42, -.34, 6.62), (.42, .34, 7.98), 'black'); slab(P, (-.34, -.38, 6.72), (.34, .38, 7.88), 'brand')
    for z0, h, ov, m, d in ((7.95, .46, .9, 'vermilion', .42), (8.41, .42, 1.6, 'vermilion', .52), (8.83, .20, 1.9, 'black', .66)):
        L = X + ov; P.grid([[(x, y, z0 + z + .55 * (abs(x) / L) ** 3) for y, z in ((-d, 0), (d, 0), (d, h), (-d, h))] for x in np.linspace(-L, L, 25)], m, 'frame', caps=(True, True))
    return P
def pagoda():
    P = Parts(); slab(P, (-5.2, -5.2, -1.5), (5.2, 5.2, .7), 'stone', 2); slab(P, (-1.2, -6.4, -1), (1.2, -5.2, .35), 'stone', 1); z = .7
    for k in range(5):
        w = 3.1 - k * .34; h = 2.5 - k * .18; slab(P, (-w, -w, z), (w, w, z + h), 'white')
        for s in (-1, 1):
            for t in np.linspace(-w, w, 5): slab(P, (t - .12, s * w - .13, z), (t + .12, s * w + .13, z + h), 'vermilion'); slab(P, (s * w - .13, t - .12, z), (s * w + .13, t + .12, z + h), 'vermilion')
            slab(P, (-w * .42, min(s * w, s * (w + .10)), z + .1), (w * .42, max(s * w, s * (w + .10)), z + h * .82), 'wood'); slab(P, (min(s * w, s * (w + .10)), -w * .42, z + .1), (max(s * w, s * (w + .10)), w * .42, z + h * .82), 'wood')
        z += h; R = w + 1.75; rows = []
        for t in np.linspace(0, 1, 9):  # Square roof with lifted corners.
            r = R + (w * .62 - R) * t; zz = z - .15 + 1.25 * t ** 1.55; ring = []
            for q in range(4):
                for u in np.linspace(-1, 1, 12, endpoint=False): c = abs(u) ** 4 * .55 * (1 - t) ** 2; x, y = r * u, -r; a = q * math.pi / 2; ring.append((x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), zz + c))
            rows.append(ring)
        P.grid(rows, 'roof', 'frame', uvs=(24, 3)); P.grid([[(x, y, zz - .16) for x, y, zz in rows[0]], [(x * .5, y * .5, z - .05) for x, y, _ in rows[0]]], 'vermilion', 'frame', flip=True); P.grid([[(x, y, zz - .16) for x, y, zz in rows[0]], rows[0]], 'black', 'frame'); z += .95
        if k < 4: slab(P, (-w * .85, -w * .85, z - .25), (w * .85, w * .85, z + .10), 'vermilion')
    lathe(P, [(z - .2, 1.2), (z + .25, .5), (z + .5, .32)], 'copper', 20)
    for i in range(7): lathe(P, [(z + .8 + i * .42, .42 - i * .03), (z + .88 + i * .42, .42 - i * .03)], 'copper', 20)
    lathe(P, [(z, .07), (z + 4.6, .03)], 'copper', 8); return P
def cross():
    rng = random.Random(8); P = Parts()
    for i in range(170): t = rng.random() ** .7; r = 1.75 * (1 - t) + .1; a = rng.uniform(0, TAU); s = rng.uniform(.16, .36) * (1.15 - t * .5); P.box((r * math.cos(a), r * math.sin(a), t * 1.75 - .1), (s, s * .8, s * .55), 'stone', 'frame', R=Matrix.Rotation(rng.uniform(0, 3), 3, (rng.random() - .5, rng.random() - .5, 1)), bevel=.3)
    slab(P, (-.14, -.14, 0), (.14, .14, 6.2), 'wood', 1); slab(P, (-1.55, -.12, 4.55), (1.55, .12, 4.83), 'wood', 1); slab(P, (-.20, -.17, 4.45), (.20, .17, 4.93), 'black')
    for s in (-1, 1): post(P, (s * 1.35, 0, 4.6), (s * 2.6, 0, -.3), .012, 'black', 4)
    return P
def lookout():
    P = Parts(); B, T, H = 2.7, 1.75, 9.6; f = lambda z: B + (T - B) * z / H
    for sx in (-1, 1):
        for sy in (-1, 1): post(P, (sx * f(-1), sy * f(-1), -1), (sx * T, sy * T, H), .15, 'wood', 8)
    zs = [.4, 3.4, 6.5, 9.4]
    for a, b in zip(zs, zs[1:]):
        for s in (-1, 1): post(P, (-f(a), s * f(a), a), (f(b), s * f(b), b), .07); post(P, (f(a), s * f(a), a), (-f(b), s * f(b), b), .07); post(P, (s * f(a), -f(a), a), (s * f(b), f(b), b), .07); post(P, (s * f(a), f(a), a), (s * f(b), -f(b), b), .07); post(P, (-f(b), s * f(b), b), (f(b), s * f(b), b), .09); post(P, (s * f(b), -f(b), b), (s * f(b), f(b), b), .09)
    slab(P, (-3.1, -3.1, H), (3.1, 3.1, H + .16), 'wood', 1.6); C = 2.05; slab(P, (-C, -C, H + .16), (C, C, H + 1.25), 'wood', 1.6); slab(P, (-C + .05, -C + .05, H + 1.25), (C - .05, C - .05, H + 2.35), 'glass'); slab(P, (-C, -C, H + 2.35), (C, C, H + 2.6), 'wood', 1.6)
    for s in (-1, 1):
        for t in np.linspace(-C, C, 5): slab(P, (t - .05, s * C - .05, H + 1.2), (t + .05, s * C + .05, H + 2.4), 'wood'); slab(P, (s * C - .05, t - .05, H + 1.2), (s * C + .05, t + .05, H + 2.4), 'wood')
        for q in (.55, 1.05): post(P, (-3.0, s * 3.0, H + q), (3.0, s * 3.0, H + q), .035); post(P, (s * 3.0, -3.0, H + q), (s * 3.0, 3.0, H + q), .035)
        for t in np.linspace(-3, 3, 7): post(P, (t, s * 3.0, H), (t, s * 3.0, H + 1.1), .035); post(P, (s * 3.0, t, H), (s * 3.0, t, H + 1.1), .035)
    P.grid([[(sx * r, sy * r, z) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for z, r in ((H + 2.55, 2.9), (H + 2.70, 2.9), (H + 4.1, .08))], 'roof', 'frame', caps=(True, True), uvs=(8, 3)); lathe(P, [(H + 4.0, .03), (H + 5.6, .015)], 'steel', 6)
    for i in range(26): z = i * H / 26; post(P, (-.35, -f(z) - .35 + z * .02, z), (.35, -f(z) - .35 + z * .02, z), .03, 'wood', 5)
    for s in (-1, 1): post(P, (s * .35, -f(0) - .35, -.3), (s * .35, -f(H) - .16, H + .9), .04, 'wood', 6)
    return P
def balloon():
    P = Parts(); a = np.linspace(-1.25, math.pi / 2, 26); R = 8.2; prof = [(9.5 + R * (1.05 * math.sin(t) + .15), R * math.cos(t) * (1 if t > -.4 else 1 - .22 * ((-.4 - t) / .85) ** 1.2)) for t in a]; S = 96; g = S // 12
    for k in range(12):
        m = ('red', 'brand', 'white')[k % 3]; t = np.linspace(k * TAU / 12, (k + 1) * TAU / 12, g + 1); P.grid([[(r * (1 + .018 * math.sin((i / g) * math.pi)) * math.cos(q), r * (1 + .018 * math.sin((i / g) * math.pi)) * math.sin(q), z) for i, q in enumerate(t)] for z, r in prof], m, 'frame', close_u=False)
    z0, r0 = prof[0]; lathe(P, [(z0 - 1.0, r0 * .82), (z0, r0)], 'black', 48, caps=(False, False))
    for sx in (-1, 1):
        for sy in (-1, 1): post(P, (sx * .62, sy * .62, 1.1), (sx * r0 * .57, sy * r0 * .57, z0 - 1.0), .02, 'black', 4)
    slab(P, (-.75, -.75, 0), (.75, .75, 1.15), 'wood', .8); slab(P, (-.80, -.80, 1.10), (.80, .80, 1.22), 'black'); lathe(P, [(1.5, .10), (2.1, .16)], 'steel', 10, c=(0, 0, .4))
    for x in (-.25, .3): P.box((x, 0, 1.45), (.17, .13, .36), 'brand2' if x < 0 else 'vermilion', 'frame', bevel=.4); P.box((x, 0, 1.93), (.11, .11, .13), 'sail2', 'frame', bevel=.6)
    return P
def boat():
    P = Parts(); L = 3.9; n = 25; secs = []
    for i in range(n):
        u = i / (n - 1) * 2 - 1; w = 1.18 * (1 - max(u, 0) ** 2.6) * (1 - .22 * max(-u, 0) ** 2) + .02; k = -.62 + .55 * max(u, 0) ** 3; top = .62 + .30 * u * u * (1 if u > 0 else .4); secs.append([(w * math.sin(t) * (1 if abs(math.sin(t)) < .98 else 1), u * L, k + (top - k) * (1 - math.cos(t)) ** .75) for t in np.linspace(-math.pi / 2, math.pi / 2, 17)])
    P.grid(secs, 'white', 'frame', close_u=False, uvs=(1, 4)); P.grid([[(x * .93, y * .98, z + .03) for x, y, z in s] for s in secs], 'wood', 'frame', close_u=False, flip=True, uvs=(2, 5)); P.grid([[s[0], s[-1]] for s in secs][2:9], 'wood', 'frame', close_u=False)
    for q in (0, -1): P.tube([s[q] for s in secs], .055, 'red', 'frame', seg=8)
    for y in (-1.6, .1): slab(P, (-1.08, y - .16, .28), (1.08, y + .16, .34), 'wood')
    post(P, (0, .9, -.3), (0, .9, 8.6), .065, 'wood', 10); post(P, (0, .85, 1.35), (0, -3.5, 1.45), .05, 'wood', 8); m = []
    for t in np.linspace(0, 1, 14): h = 1.5 + 6.6 * t; c = 4.2 * (1 - t) ** .85; m.append([(.55 * math.sin(u * math.pi) * (1 - t * .6), .83 - c * u, h + (.25 * u if t < .02 else 0)) for u in np.linspace(0, 1, 10)])
    j = [[(.42 * math.sin(u * math.pi) * (1 - t * .5), .98 + 2.65 * (1 - t) * u, 1.0 + 6.2 * t) for u in np.linspace(0, 1, 8)] for t in np.linspace(0, 1, 12)]
    for g, mm in ((m, 'red'), (j, 'sail2')): P.grid(g, mm, 'frame', close_u=False)
    return P
def rockarch():
    """Weathered stone bridging a road 8 m wide."""
    pts = spline([(-13.5, 0, -4), (-11.2, .5, 3), (-9.2, 0, 8.8), (-4.8, -.5, 12.4), (1, .2, 13.2), (6.2, .4, 11.6), (9.8, 0, 7.6), (11.4, -.4, 2.4), (13.2, 0, -4)], 70); P = Parts(); P.tube(pts, [(4.6 - 2.9 * math.sin(i / 69 * math.pi) ** .8 + .35 * math.sin(i * .7), 4.2 - 1.8 * math.sin(i / 69 * math.pi) ** .8) for i in range(70)], 'rock', 'frame', seg=64, up=(0, 1, 0)); o = P.object('a', {'rock': M('rock')}); active(o)
    m = o.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = .22; bpy.ops.object.modifier_apply(modifier='r'); v = coords(o.data).astype(float); no = np.zeros(len(v) * 3, np.float32); o.data.vertices.foreach_get('normal', no); no = no.reshape(-1, 3); d = np.zeros(len(v))
    for i, p in enumerate(v): q = Vector(p); bed = noise.noise(Vector((p[0] * .06, p[1] * .06, p[2] * 1.05))) + .5 * noise.noise(Vector((p[0] * .1, 7, p[2] * 2.7))); d[i] = noise.fractal(q * .22, .9, 2.1, 5) * .85 + bed * .75 - abs(noise.noise(q * .55 + Vector((3, 1, 2)))) * .5
    v += no * d[:, None]; inside = (np.abs(v[:, 0]) < 5.2) & (v[:, 2] < 6.0); v[inside, 0] = np.sign(v[inside, 0]) * 5.2; set_coords(o.data, v)
    if not o.data.uv_layers: o.data.uv_layers.new(name='UVMap')
    o.data.materials.clear(); o.data.materials.append(M('rock')); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50)); [bpy.ops.object.modifier_apply(modifier=m.name) for m in list(o.modifiers)]; return o
def stones():
    os_ = []; rng = random.Random(12)
    for k in range(12):
        c = k == 11; o = rock(40 + k, .62 if not c else .9, .36 if not c else .5, rng.uniform(1.5, 2.3) if not c else 2.9); a = k * TAU / 11; o.data.transform(Matrix.Translation((0, 0, -.35))); m = o.modifiers.new('d', 'DECIMATE'); m.ratio = .22; active(o); bpy.ops.object.modifier_apply(modifier='d'); o.data.transform(Matrix.Rotation(a + math.pi / 2 + rng.uniform(-.25, .25), 4, 'Z') @ Matrix.Rotation(rng.uniform(-.09, .09), 4, 'X')); o.data.transform(Matrix.Translation((6.4 * math.cos(a), 6.4 * math.sin(a), 0) if not c else (9.6, -3.2, 0))); os_.append(o)
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in os_]; bpy.context.view_layer.objects.active = os_[0]; bpy.ops.object.join(); return os_[0]
def windpump():
    P = Parts(); H = 9.4; f = lambda z: 1.35 - 1.2 * z / H
    for sx in (-1, 1):
        for sy in (-1, 1): post(P, (sx * f(-.8), sy * f(-.8), -.8), (sx * f(H), sy * f(H), H), .045, 'steel', 6)
    zs = np.linspace(.2, H - .5, 6)
    for a, b in zip(zs, zs[1:]):
        for s in (-1, 1): post(P, (-f(a), s * f(a), a), (f(b), s * f(b), b), .022, 'steel', 5); post(P, (s * f(a), -f(a), a), (s * f(b), f(b), b), .022, 'steel', 5); post(P, (-f(b), s * f(b), b), (f(b), s * f(b), b), .028, 'steel', 5); post(P, (s * f(b), -f(b), b), (s * f(b), f(b), b), .028, 'steel', 5)
    P.box((0, 0, H + .15), (.16, .32, .18), 'steel', 'frame'); post(P, (0, -.55, H + .2), (0, 2.6, H + .3), .035, 'steel', 6); P.add([(0, 1.5, H + .3), (0, 2.9, H - .25), (0, 2.9, H + .95), (.01, 1.5, H + .3), (.01, 2.9, H - .25), (.01, 2.9, H + .95)], [(0, 1, 2), (5, 4, 3)], [(0, 0)] * 6, 'red', 'frame'); lathe(P, [(-.4, 1.9), (1.3, 1.9), (1.3, 1.82), (1.1, 1.82)], 'steel', 40, c=(3.6, .4, 0)); lathe(P, [(1.12, .01), (1.13, 1.82)], 'glass', 40, c=(3.6, .4, 0), caps=(False, False)); post(P, (.2, 0, .4), (2.0, .3, 1.3), .04, 'steel', 6); return P
def pumpwheel():
    P = Parts(); P.lathe([(-.1, .10), (.1, .10)], (0, 0, 0), 'steel', 'frame', seg=10, axis=(0, 1, 0), caps=(True, True))
    for r in (.62, 1.45): P.tube([(r * math.cos(t), 0, r * math.sin(t)) for t in np.linspace(0, TAU, 40, endpoint=False)], .018, 'steel', 'frame', seg=5, up=(0, 1, 0), close=True)
    for k in range(18):
        a = k * TAU / 18; c, s = math.cos(a), math.sin(a); R = lambda x, y, z: (x * c - z * s, y, x * s + z * c); q = [R(-.07, .05, .55), R(.07, -.05, .55), R(.19, -.13, 1.75), R(-.19, .13, 1.75)]; quad(P, q, 'white' if k % 6 else 'red', [(0, 0)] * 4)
    return P
def barn():
    P = Parts(); W, D, H = 4.6, 7.2, 4.2; slab(P, (-W - .1, -D - .1, -1.6), (W + .1, D + .1, .35), 'stone', 2); slab(P, (-W, -D, .35), (W, D, H), 'red'); pr = [(-W - .5, H - .55), (-W * .62, H + 2.5), (0, H + 4.1), (W * .62, H + 2.5), (W + .5, H - .55)]
    for off, fl in ((.16, 0), (0, 1)): P.grid([[(x, y, z + off) for x, z in pr] for y in (-D - .6, D + .6)], 'steel', 'frame', close_u=False, uvs=(4, 6), flip=not fl)
    for s in (-1, 1): y = s * D; q = [(-W, y, H - .2), (W, y, H - .2), (W * .62, y, H + 2.42), (0, y, H + 4.0), (-W * .62, y, H + 2.42)]; P.add(q if s < 0 else q[::-1], [(0, 1, 2, 3, 4)], [(0, 0)] * 5, 'red', 'frame'); [P.tube([(a[0], s * (D + .62), a[1] + .08), (b[0], s * (D + .62), b[1] + .08)], .10, 'white', 'frame', seg=4) for a, b in zip(pr, pr[1:])]
    for s in (-1, 1): x = s * 1.0; slab(P, (x - .95, -D - .08, .35), (x + .95, -D, 3.4), 'red'); [slab(P, (x - .95 + a, -D - .13, .4 + b), (x - .95 + c, -D - .07, .4 + d), 'white') for a, b, c, d in ((0, 0, .12, 3), (1.78, 0, 1.9, 3), (0, 0, 1.9, .12), (0, 1.44, 1.9, 1.56), (0, 2.88, 1.9, 3))]
    slab(P, (-.8, -D - .1, H + 1.0), (.8, -D, H + 2.5), 'white'); slab(P, (-.65, -D - .13, H + 1.12), (.65, -D - .09, H + 2.38), 'wood')
    for s in (-1, 1):
        for y in (-4.6, -1.6, 1.6, 4.6): win(P, s * W, y, 2.3, .4, .5, 'white', 'x', s)
    for x in (-W, W):
        for y in (-D, D): slab(P, (x - .09, y - .09, .35), (x + .09, y + .09, H), 'white')
    lathe(P, [(-1.5, 1.9), (9.5, 1.9)], 'steel', 40, c=(W + 2.6, 3.4, 0), uvs=(16, 8)); lathe(P, [(9.5, 1.95), (10.2, 1.7), (10.9, 1.1), (11.25, .2)], 'white', 40, c=(W + 2.6, 3.4, 0)); [lathe(P, [(z, 1.93), (z + .08, 1.93)], 'steel', 40, c=(W + 2.6, 3.4, 0)) for z in np.arange(1, 9.4, 1.2)]; return P
def observatory():
    P = Parts(); lathe(P, [(-1.8, 5.0), (.4, 5.0), (.4, 4.6)], 'stone', 48, uvs=(14, 2)); lathe(P, [(.4, 4.4), (5.0, 4.4)], 'white', 48, caps=(False, False)); lathe(P, [(5.0, 4.4), (5.0, 4.75), (5.25, 4.75), (5.25, 4.4)], 'steel', 48); rail(P, 4.65, 5.25, 28, 'steel', .8); a = np.linspace(0, math.pi / 2, 14); R = 4.2; G = 64; t = np.linspace(0, TAU, G + 1); half = 5
    ang = [q for q in t if not (abs(((q - TAU * .75 + math.pi) % TAU) - math.pi) < .20)]; ang = sorted(ang, key=lambda q: (q - TAU * .75 + .2) % TAU); P.grid([[(R * math.cos(b) * math.cos(q), R * math.cos(b) * math.sin(q), 5.3 + R * math.sin(b) * 1.02) for q in ang] for b in a], 'ice', 'frame', close_u=False)
    P.grid([[(R * .97 * math.cos(b) * math.cos(q), R * .97 * math.cos(b) * math.sin(q), 5.3 + R * .97 * math.sin(b)) for q in t] for b in a], 'black', 'frame', close_u=False)
    for s in (-1, 1): P.tube([(s * .82, -math.sqrt(max(R * R - .82 ** 2, 0)) * math.cos(b) * 1.01, 5.3 + R * math.sin(b) * 1.04) for b in a], .11, 'steel', 'frame', seg=6)
    P.tube([(0, .2, 7.2), (0, -3.0, 9.1)], [(.55, .55), (.62, .62)], 'white', 'frame', seg=24); P.tube([(0, -3.0, 9.1), (0, -3.35, 9.31)], [(.66, .66), (.66, .66)], 'steel', 'frame', seg=24); slab(P, (-1.0, -5.0, .4), (1.0, -4.2, 3.0), 'white'); slab(P, (-.55, -5.06, .4), (.55, -4.98, 2.6), 'wood'); slab(P, (4.0, -2.2, -1.6), (10.0, 2.2, .4), 'stone', 2); slab(P, (4.1, -2.1, .4), (9.9, 2.1, 3.4), 'white'); slab(P, (3.9, -2.3, 3.4), (10.1, 2.3, 3.6), 'steel')
    for x in (6.0, 8.2): win(P, x, -2.1, 2.0, .6, .6, 'steel')
    return P
def turbine():
    P = Parts(); lathe(P, [(-2, 3.2), (.25, 3.1), (.3, 2.1)], 'stone', 32, uvs=(8, 1)); lathe(P, [(.2, 1.9), (20, 1.6), (40, 1.3), (58, 1.05)], 'white', 40); P.tube([(0, -2.2, 59.2), (0, -1.4, 59.2), (0, 3.8, 59.3), (0, 5.4, 59.3)], [(1.0, 1.0), (1.45, 1.4), (1.5, 1.5), (1.1, 1.1)], 'white', 'frame', seg=24, up=(1, 0, 0), power=3); slab(P, (-.5, -2.05, .5), (.5, -1.7, 2.6), 'steel'); return P
def turbineblades():
    P = Parts(); P.lathe([(-1.6, .05), (-1.3, .6), (-.6, 1.05), (.6, 1.1)], (0, 0, 0), 'white', 'frame', seg=28, axis=(0, 1, 0), caps=(True, True))
    for k in range(3):
        a = k * TAU / 3; c, s = math.cos(a), math.sin(a); rows = []
        for t in np.linspace(0, 1, 22):
            z = .6 + 27 * t; ch = .55 + 1.5 * math.exp(-((t - .18) / .20) ** 2) + 1.0 * (1 - t) ** .8 * (t > .1) + .06; th = .5 * (1 - t) ** 1.4 + .05; tw = .45 * (1 - t) ** 2; row = []
            for q in np.linspace(0, TAU, 18, endpoint=False): x = ch * .5 * (math.cos(q) - .35 * min(t * 6, 1)); y = th * .5 * math.sin(q) * (1 + .5 * math.cos(q)); x, y = x * math.cos(tw) - y * math.sin(tw), x * math.sin(tw) + y * math.cos(tw) - 1.2 * t * t; row.append((x * c - z * s, y, x * s + z * c))
            rows.append(row)
        P.grid(rows, 'white', 'frame', caps=(False, True))
    return P
ALL = dict(lighthouse=(1, .4), windmill=(1, .4), millsails=(1, .5), ruin=(1, .45), chapel=(1, .5), stones=(1, .25), torii=(1, .4), pagoda=(1, .4), cross=(1, .3), lookout=(1, .5), balloon=(1, .3), boat=(1, .4), rockarch=(.35, .05), windpump=(1, .5), pumpwheel=(1, .5), barn=(1, .5), observatory=(1, .35), turbine=(1, .4), turbineblades=(1, .4))
if __name__ == '__main__':
    want = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else list(ALL); clear(); c = studio(samples=24, res=(1500, 700)); hub = dict(millsails=('windmill', (0, -3.2, 10.9)), pumpwheel=('windpump', (0, -.6, 9.6)), turbineblades=('turbine', (0, -3.0, 59.2))); X0 = 0; at = {}; show = []
    for n in want:
        r = globals()[n](); o = r if not isinstance(r, Parts) else r.object('p', {m: M(m) for m in r.mats}); finish(n, [o], ALL[n]); w = max(o.dimensions[0], 6); print('MODEL', n, [round(q, 1) for q in o.dimensions], len(o.data.polygons)); k = .22 if n.startswith('turbine') else 1; o.scale = (k,) * 3
        if n in hub and hub[n][0] in at: p = at[hub[n][0]]; q = hub[n][1]; o.location = (p[0] + q[0] * k, p[1] + q[1] * k, q[2] * k); continue
        i = len(at); row = i // 6; o.location = ((i % 6) * 21 - 52, row * 26, 0); at[n] = o.location.copy()
    for o in bpy.data.objects: o.hide_render = False
    g = bpy.data.meshes.new('g'); g.from_pydata([(-300, -300, 0), (300, -300, 0), (300, 300, 0), (-300, 300, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.10, .12, .05), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g)); shot(c, (0, -92, 42), (0, 16, 5), 'landmarks', 42)
