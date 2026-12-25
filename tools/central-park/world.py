"""Trees, lamps, benches, water and paths, then everything packed into one file for the app. Usage: world.py data_dir astcenc repo_dir"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import json, math, struct, base64, subprocess, tempfile, pickle, numpy as np, mapbox_earcut as ear
from geo import *
from shapely.geometry import Polygon, Point, LineString
from shapely import contains_xy
from scipy.spatial import cKDTree
from scipy.ndimage import map_coordinates
from PIL import Image
D, ENC, ROOT = sys.argv[1:4]; os.chdir(D); rng = np.random.default_rng(11); G = {k: v for k, v in np.load('ground.npz').items()}; X0, X1, Z0, Z1 = [int(v) for v in G['box']]; H = G['H']; R = np.load('road.npz'); rx, rz, ry, rw = R['x'], R['z'], R['y'], R['w']; N = len(rx); road = cKDTree(np.stack([rx, rz], 1)); park = Polygon(json.load(open('parkpoly.json'))).buffer(0)
CG = np.load('coarse.npz')['H']
def at(a, x, z): return map_coordinates(a, [np.atleast_1d(z) - Z0 - .5, np.atleast_1d(x) - X0 - .5], order=1, mode='nearest')
def height(x, z):
    x, z = np.atleast_1d(x), np.atleast_1d(z); i = (x > X0 + 2) & (x < X1 - 2) & (z > Z0 + 2) & (z < Z1 - 2); return np.where(i, at(H, x, z), map_coordinates(CG, [(z + 4800) / 10, (x + 4800) / 10], order=1, mode='nearest'))
tx = np.roll(rx, -3) - np.roll(rx, 3); tz = np.roll(rz, -3) - np.roll(rz, 3); tl = np.hypot(tx, tz); tx, tz = tx / tl, tz / tl  # Right of travel is (-tz, tx).
OSM = json.load(open('park.json'))['elements']; NODES = json.load(open('nodes.json'))['elements']; line = lambda e: np.stack(xz([q['lon'] for q in e['geometry']], [q['lat'] for q in e['geometry']]), 1); node = lambda f: np.array([xz(e['lon'], e['lat']) for e in NODES if f(e.get('tags', {}))], float).reshape(-1, 2); inpark = lambda a: a[contains_xy(park, a[:, 0], a[:, 1])]
# The panther of Cat Hill crouches on a ledge of the outcrop, level under its paws and steep towards the drive.
cat = np.array([xz(e['lon'], e['lat']) for e in NODES if e.get('tags', {}).get('name') == 'Still Hunt'][0], float).ravel(); d, i = road.query(cat); v = (cat - [rx[i], rz[i]]) / d; cat = np.array([rx[i], rz[i]]) + v * max(d, rw[i] / 2 + 6.4); f = -v * .5 - np.array([tx[i], tz[i]]) * .87; cat_yaw = math.atan2(-f[0], -f[1])
gz, gx = np.mgrid[0:H.shape[0], 0:H.shape[1]]; gx, gz = gx + X0 + .5 - cat[0], gz + Z0 + .5 - cat[1]; r = np.hypot(gx, gz) + .35 * np.sin(3 * np.arctan2(gz, gx) + 1); off = -(gx * v[0] + gz * v[1]); k = np.clip((4.6 - r) / 1.2, 0, 1); H = H * (1 - k) + k * np.maximum(height(*cat)[0] + .35, H - .6); G['H'] = H
# Trees. 0 elm, 1 oak and maple, 2 plane, 3 cherry, 4 pine.
KIND = {}; [KIND.update({g: k for g in s.split()}) for k, s in ((0, 'Ulmus Zelkova Celtis Styphnolobium Gleditsia Robinia Gymnocladus'), (1, 'Quercus Acer Tilia Fraxinus Fagus Carpinus Castanea Aesculus Juglans Carya Nyssa Betula Catalpa Liriodendron Magnolia'), (2, 'Platanus Liquidambar Ginkgo Metasequoia Taxodium Populus Salix'), (3, 'Prunus Malus Pyrus Crataegus Amelanchier Cornus Cercis Syringa Koelreuteria'), (4, 'Pinus Picea Abies Tsuga Cedrus Juniperus Thuja Taxus Ilex'))]
T = np.load('trees.npz'); x, z, h, ever = T['x'], T['z'], T['h'], T['ever']; n = len(x); sp = rng.choice(5, n, p=[.30, .52, .18, 0, 0])
known = [(xz(e['lon'], e['lat']), KIND.get((e['tags'].get('genus') or e['tags'].get('species') or '?').split(' ')[0], 4 if e['tags'].get('leaf_type') == 'needleleaved' or e['tags'].get('leaf_cycle') == 'evergreen' else None)) for e in NODES if e.get('tags', {}).get('natural') == 'tree']; known = [(p, k) for p, k in known if k is not None]; K = np.array([p for p, _ in known], float); kk = np.array([k for _, k in known])
low = h < 9; sp[low & (rng.random(n) < .42)] = 3; shore = at(G['water'], x, z); res = np.hypot(x - 284, z + 406) < 480; sp[res & (h < 12.5) & (shore > .02)] = 3; e_ = ever < np.quantile(ever, .05); sp[e_ & (h > 6) & (h < 24)] = 4; mall = (np.abs((x + 255) * .87 + (z - 1060) * .49) < 45) & (np.abs(-(x + 255) * .49 + (z - 1060) * .87) < 210); sp[mall & (h > 9)] = 0
if len(K): d, i = cKDTree(K).query(np.stack([x, z], 1)); m = d < 5; sp[m] = kk[i[m]]; print('species known for', len(K), 'mapped trees, matched', m.sum())
C = json.load(open('citytrees.json')); c = np.array([(a[0], a[1], a[3]) for a in C if a[4] != 'Stump'], float); g = np.array([KIND.get(a[2].split(' ')[0], 1) for a in C if a[4] != 'Stump']); keep = (c[:, 0] > X0 + 30) & (c[:, 0] < X1 - 30) & (c[:, 1] > Z0 + 30) & (c[:, 1] < Z1 - 30) & ~contains_xy(park.buffer(3), c[:, 0], c[:, 1]) & (road.query(c[:, :2])[0] > 12); c, g = c[keep], g[keep]
x, z, sp = np.r_[x, c[:, 0]], np.r_[z, c[:, 1]], np.r_[sp, g]; h = np.r_[h, np.clip(4.5 + c[:, 2] * .52, 4, 21) * rng.uniform(.85, 1.1, len(c))]
TALL = np.array([28.6, 23.4, 24.9, 8.5, 19.4]); h = np.where(sp == 3, np.minimum(h, 10), h); sc = np.clip(h / TALL[sp], .11, 1.27); y = height(x, z) - .12; trees = np.zeros(len(x), np.dtype([('p', '<f4', 3), ('d', '<u4')])); trees['p'] = np.stack([x, y, z], 1); trees['d'] = sp | rng.integers(0, 256, len(x)) << 3 | np.round((sc - .10) / 1.18 * 255).astype(int) << 11 | rng.integers(0, 256, len(x)) << 19; print('trees', len(x), np.bincount(sp))
# Side roads and paths meet the drive here: no kerb there, and nothing standing in the way.
def side(sd, o): return at(G['pave'], rx - tz * sd * (rw / 2 + o), rz + tx * sd * (rw / 2 + o))
op = np.stack([np.minimum(side(-1, 1.6), side(-1, 3.0)), np.minimum(side(1, 1.6), side(1, 3.0))], 1); open_ = np.clip((op - .52) / .10, 0, 1)
for _ in range(2): open_ = (np.roll(open_, 1, 0) + open_ * 2 + np.roll(open_, -1, 0)) / 4
cr = node(lambda t: t.get('highway') == 'crossing'); d, i = road.query(cr); cross = sorted({int(k) for k, q in zip(i, d) if q < 4.5}); cross = [k for j, k in enumerate(cross) if j == 0 or k - cross[j - 1] > 9]; print('crosswalks', len(cross))
things = []; put = lambda k, x, z, yaw, y=None, s=1.: things.append((k, float(x), float(height(x, z)[0]) if y is None else float(y), float(z), float(yaw), float(s)))
near_cross = lambda k, r: any(min(abs(k - c), N - abs(k - c)) < r for c in cross); taken = []
def free(x, z, r): return all((x - a) ** 2 + (z - b) ** 2 > r * r for a, b in taken[-6000:])
# Lamp posts: the mapped ones, then the drive at its real spacing, then the paths.
lamps = [tuple(a) for a in inpark(node(lambda t: t.get('highway') == 'street_lamp')) if road.query(a)[0] > rw.mean() / 2 + .6]; taken += lamps; k = 0; sd = 1
while k < N:
    for dk in range(0, 18, 3):
        q = (k + dk) % N; j = 0 if sd < 0 else 1
        if open_[q, j] < .1 and not near_cross(q, 5): px, pz = rx[q] - tz[q] * sd * (rw[q] / 2 + 1.25), rz[q] + tx[q] * sd * (rw[q] / 2 + 1.25); (free(px, pz, 14) and (lamps.append((px, pz)), taken.append((px, pz)))); break
    k += 30; sd = -sd
paths = []
for e in OSM:
    t = e.get('tags', {})
    if e['type'] == 'way' and t.get('highway') in ('footway', 'pedestrian', 'path') and t.get('area') != 'yes' and 'geometry' in e and t.get('tunnel') in (None, 'no') and t.get('footway') != 'crossing' and not str(t.get('layer', '0')).startswith('-') and t.get('indoor') != 'yes':
        a = line(e)
        if contains_xy(park, *a.mean(0)): paths.append((a, t))
def along(a, step):
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(a, axis=0).T))]); q = np.arange(step / 2, s[-1], step); p = np.stack([np.interp(q, s, a[:, 0]), np.interp(q, s, a[:, 1])], 1); q2 = np.minimum(q + .5, s[-1]); r = np.stack([np.interp(q2, s, a[:, 0]), np.interp(q2, s, a[:, 1])], 1) - p; l = np.maximum(np.hypot(*r.T), 1e-6); return p, r / l[:, None]
wet = lambda x, z: at(G['water'], x, z)[0] > .47; hard = lambda x, z: at(G['pave'], x, z)[0] > .53
for a, t in paths:
    p, r = along(a, 36.)
    for q, u in zip(p, r):
        sd = 1 if rng.random() < .5 else -1; w = q + np.array([-u[1], u[0]]) * sd * 2.6; dd, i = road.query(w)
        if dd > rw[i] / 2 + 3 and not wet(*w) and not hard(*w) and free(*w, 19): lamps.append(tuple(w)); taken.append(tuple(w))
for a in lamps: put(0, *a, rng.uniform(0, 6.28))
print('lamps', len(lamps))
# Benches: mapped ones face the nearest path; long rows beside the paths close to the drive.
segs = np.concatenate([along(a, 2.)[0] for a, _ in paths]); st = cKDTree(segs); nb = 0; bt = []
def bench(w, face):
    global nb
    dd, i = road.query(w)
    if dd < rw[i] / 2 + 1.6 or wet(*w) or hard(*w): return
    if bt and min((w[0] - a) ** 2 + (w[1] - b) ** 2 for a, b in bt[-40:]) < 1.9 ** 2: return
    put(1, *w, math.atan2(-face[0], -face[1])); bt.append(tuple(w)); nb += 1
for w in inpark(node(lambda t: t.get('amenity') == 'bench')): d, i = st.query(w); f = segs[i] - w; f = f / max(np.hypot(*f), 1e-3); bench(segs[i] - f * max(d, 2.35), f)
for a, t in paths:
    p, r = along(a, 2.05); m = np.array([road.query(q)[0] for q in p]) if len(p) else np.zeros(0); i = 0
    while i < len(p):
        if m[i] < 85 and rng.random() < .030:
            sd = 1 if rng.random() < .5 else -1; row = int(rng.integers(3, 9))
            for j in range(i, min(i + row, len(p))): v = np.array([-r[j][1], r[j][0]]) * sd; bench(p[j] + v * 2.35, -v)
            i += row
        i += 1
for k in range(0, N, 7):  # And some that watch the drive.
    if rng.random() < .05:
        sd = 1 if rng.random() < .5 else -1; j = 0 if sd < 0 else 1
        for m in range(int(rng.integers(2, 6))):
            q = (k + int(m * 2.05)) % N; v = np.array([-tz[q], tx[q]]) * sd
            if open_[q, j] < .05 and not near_cross(q, 6): bench(np.array([rx[q], rz[q]]) + v * (rw[q] / 2 + 2.2), -v)
print('benches', nb)
# Signals and signs at the crosswalks, bins, fountains.
yaw = lambda q: math.atan2(-tx[q], -tz[q])  # Faces the rider who comes.
for c in cross:
    q = (c - 4) % N
    for sd in (1, -1): put(2, rx[q] - tz[q] * sd * (rw[q] / 2 + .55), rz[q] + tx[q] * sd * (rw[q] / 2 + .55), yaw(q), s=sd)
    q = (c - 9) % N; put(3, rx[q] - tz[q] * (rw[q] / 2 + 1.7), rz[q] + tx[q] * (rw[q] / 2 + 1.7), rng.uniform(0, 6))
    q = (c + 7) % N; put(3, rx[q] + tz[q] * (rw[q] / 2 + 1.7), rz[q] - tx[q] * (rw[q] / 2 + 1.7), rng.uniform(0, 6))
for w in inpark(node(lambda t: t.get('amenity') in ('waste_basket', 'recycling'))): put(3, *w, 0)
for w in inpark(node(lambda t: t.get('amenity') == 'drinking_water')): (not wet(*w) and road.query(w)[0] > 7) and put(4, *w, rng.uniform(0, 6))
for q in range(400, N, 1150): put(5, rx[q] - tz[q] * (rw[q] / 2 + .8), rz[q] + tx[q] * (rw[q] / 2 + .8), yaw(q))
# Low iron railings between path and lawn along the drive.
k = 0
while k < N:
    L = int(rng.integers(18, 70)); sd = 1 if rng.random() < .5 else -1; j = 0 if sd < 0 else 1
    if rng.random() < .16:
        for m in np.arange(0, L, 2.4):
            q = int(k + m) % N; w = np.array([rx[q] - tz[q] * sd * (rw[q] / 2 + 1.9), rz[q] + tx[q] * sd * (rw[q] / 2 + 1.9)])
            if open_[q, j] < .05 and not near_cross(q, 5) and not hard(*w) and all((w[0] - a) ** 2 + (w[1] - b) ** 2 > 4 for a, b in bt): put(6, *w, math.atan2(-tx[q], -tz[q]))
    k += L
# The Needle, turned as it stands, and the panther on its ledge, looking over the drive.
w = [line(e) for e in OSM if e.get('tags', {}).get('name') == "Cleopatra's Needle"][0][:-1]; c = w.mean(0); u = max((w[i] - w[i - 1] for i in range(len(w))), key=lambda v: np.hypot(*v)); put(7, *c, math.atan2(-u[0], -u[1]))
put(8, *cat, cat_yaw)
def clear(c, r):
    global trees, sc; m = np.hypot(trees['p'][:, 0] - c[0], trees['p'][:, 2] - c[1]) > r; trees, sc = trees[m], sc[m]
clear(things[-1][1::2][:2], 3.2); clear(things[-2][1::2][:2], 7.); print('landmarks', things[-2:], 'panther', d, rw[i])
# Nothing stands on the drive itself, wherever it was mapped.
near, i = road.query(np.array([(q[1], q[3]) for q in things])); bad = near < rw[i] / 2 + .35; print('taken off the road', [things[k][0] for k in np.nonzero(bad)[0]]); things = [q for q, b in zip(things, bad) if not b]
near, i = road.query(np.stack([trees['p'][:, 0], trees['p'][:, 2]], 1)); bad = near < rw[i] / 2 + .3 + sc * .45; print('trees taken off the road', bad.sum()); trees = trees[~bad]
T_ = np.array(things, np.float32); print('things', len(T_), np.bincount(T_[:, 0].astype(int)))
# Where people walk, and the carriages' circuit: the lower drive and back along Terrace Drive.
def smooth(a, step, r=2):
    p, _ = along(a, step)
    for _ in range(r): p[1:-1] = (p[:-2] + 2 * p[1:-1] + p[2:]) / 4
    return p
walks = []
for a, t in paths:
    if len(a) < 2 or np.hypot(*np.diff(a, axis=0).T).sum() < 45: continue
    p = smooth(a, 3.); d = road.query(p)[0]
    if d.min() < 60 and (d < 110).mean() > .5 and not any(wet(*q) for q in p[::4]) and (d < 6).sum() == 0: walks.append(np.stack([p[:, 0], height(*p.T), p[:, 1]], 1))
print('walks', len(walks))
from collections import defaultdict
ter = [line(e) for e in OSM if e['type'] == 'way' and e.get('tags', {}).get('name') == 'Terrace Drive' and e['tags'].get('highway') not in ('footway',)]; pts = []; [pts.append(a) for a in ter]
import itertools
nodes_ = np.concatenate(ter); ks = [tuple(np.round(a[i], 1)) for a in ter for i in (0, -1)]; adj = defaultdict(list)
for a in ter: adj[tuple(np.round(a[0], 1))].append((tuple(np.round(a[-1], 1)), a)); adj[tuple(np.round(a[-1], 1))].append((tuple(np.round(a[0], 1)), a[::-1]))
d, i = road.query(np.array(list(adj))); ends = sorted([(q, k, int(j)) for q, k, j in zip(d, adj, i) if q < 12]); print('terrace ends', ends); east = max(ends, key=lambda e: e[1][0]); west = min(ends, key=lambda e: e[1][0])
import heapq
Q, done, best = [(0, east[1], None, None)], {}, None
while Q:
    c0, k, pr, a = heapq.heappop(Q)
    if k in done: continue
    done[k] = (pr, a)
    for k2, b in adj[k]: k2 not in done and heapq.heappush(Q, (c0 + float(np.hypot(*np.diff(b, axis=0).T).sum()), k2, k, b))
k, ch = west[1], []
while done[k][0] is not None: ch.append(done[k][1]); k = done[k][0]
back = np.concatenate(ch[::-1]); a0, b0 = west[2], east[2]; idx = np.arange(a0, b0 if b0 > a0 else b0 + N) % N; low = np.stack([rx[idx] - tz[idx] * (rw[idx] / 2 - 1.75), rz[idx] + tx[idx] * (rw[idx] / 2 - 1.75)], 1); lp = np.concatenate([low[8:-8], back, low[8:9]]); lp = smooth(lp, 2., 40); print('carriage circuit', len(lp) * 2, 'm, drive', a0, '->', b0); yl = height(*lp.T); dd, i = road.query(lp); yl = np.where(dd < rw[i] / 2, ry[i] - dd * .015, yl)
for _ in range(6): yl = (np.roll(yl, 1) + 2 * yl + np.roll(yl, -1)) / 4
circuit = np.stack([lp[:, 0], yl, lp[:, 1]], 1)
# Water.
wv, wi, nv = [], [], 0
for q, lv in pickle.load(open('water.pkl', 'rb')):
    q = q.buffer(.6).simplify(.15); rs = [np.array(r.coords)[:-1] for r in [q.exterior, *q.interiors]]; v = np.concatenate(rs); t = ear.triangulate_float64(v, np.cumsum([len(r) for r in rs]).astype(np.uint32)); wv.append(np.stack([v[:, 0], np.full(len(v), lv), v[:, 1]], 1)); wi.append(t + nv); nv += len(v)
wv, wi = np.concatenate(wv).astype(np.float32), np.concatenate(wi).astype(np.uint32)
# The file: a header that says where everything is.
city = np.load('city.npz'); kerb = np.stack([rw / 2, open_[:, 0], open_[:, 1], R['bridge'].astype(float)], 1).astype(np.float32); q16 = lambda a: np.clip(np.round((a + 5) * 800), 0, 65535).astype('<u2'); H = H - np.clip((G['water'] - .47) * 12 * .4, 0, 1.6); f2 = q16((H[::2, ::2] + H[1::2, ::2] + H[::2, 1::2] + H[1::2, 1::2]) / 4)
roofs = np.load('roofs.npy'); cn = np.clip(G['canopy'], 0, 36); cn = np.where(G['park'] > .4, cn, 0)[:cn.shape[0] // 4 * 4, :cn.shape[1] // 4 * 4].reshape(cn.shape[0] // 4, 4, cn.shape[1] // 4, 4); cn = np.round((cn.max((1, 3)) * .4 + cn.mean((1, 3)) * .6) * 7).astype(np.uint8); ch = dict(canopy=cn, ground=f2, far=q16(CG), trees=trees, blocks=city['v'], blockIndex=city['i'].astype('<u4'), kerb=kerb, things=T_, water=wv, waterIndex=wi, circuit=circuit.astype(np.float32), walks=np.concatenate(walks).astype(np.float32), roofs=np.round(np.clip(roofs, 0, 600) * 100).astype('<u2')); head, blob, o = {}, [], 0
import zlib
for k, a in ch.items():
    b = a.tobytes(); c = zlib.compress(b, 9)[2:-4]; head[k] = dict(at=o, size=len(c), full=len(b)); blob.append(c); o += len(c)
meta = dict(chunks=head, box=[X0, Z0, X1, Z1], groundSize=[f2.shape[1], f2.shape[0]], farSize=961, farHalf=4805, roofSize=960, roofCell=6, canopySize=[cn.shape[1], cn.shape[0]], canopyCell=4, roadPoints=N, walkLengths=[len(w) for w in walks], crossings=cross, thingKinds=['lamp', 'bench', 'signal', 'bin', 'fountain', 'limit', 'rail', 'obelisk', 'panther']); hb = json.dumps(meta).encode(); os.makedirs(ROOT + '/Assets/worlds', exist_ok=True); open(ROOT + '/Assets/worlds/central-park.world', 'wb').write(b'SBW1' + struct.pack('<I', len(hb)) + hb + b''.join(blob)); print('world file', round(o / 1e6, 1), 'MB', {k: round(v['size'] / 1e6, 2) for k, v in head.items()})
# The road itself, for the app's own code: every two metres, whole centimetres.
i2 = np.linspace(0, N, N // 2 + 1)[:-1]; per = lambda a: np.interp(i2, np.arange(N + 1), np.r_[a, a[0]]); P = np.round(np.stack([per(rx), per(ry), per(rz)], 1) * 100).astype(np.int64); dl = np.diff(P, axis=0, prepend=np.zeros((1, 3), np.int64)).astype('<i4'); first = P[0]; dl = dl[1:].astype('<i2'); b = base64.b64encode(zlib.compress(dl.tobytes(), 9)[2:-4]).decode(); W = 150
open(ROOT + '/Kit/Sources/RideCore/CentralParkRoad.swift', 'w').write('// Written by tools/central-park/world.py from the laser survey and the surveyed kerbs. Do not edit.\n/// The drives of Central Park, every two metres, in whole centimetres: x east, y up, z south of 40.7823 N, 73.9654 W. The first point, then the steps between points, packed.\nenum CentralParkRoad {\n    static let first: (Int, Int, Int) = (%d, %d, %d), count = %d\n    static let steps = """\n' % (*first, len(P)) + '\n'.join('    ' + b[j:j + W] + '\\' for j in range(0, len(b), W)) + '\n\n    """\n}\n'); print('road', len(P), 'points', len(b), 'characters')
def tex(name, a):
    tmp = tempfile.mkdtemp(dir=D); h, w = a.shape[:2]; data = b''; n = 0; im = Image.fromarray((np.clip(a, 0, 1) * 255).round().astype(np.uint8), 'RGBA'); ch = im.split(); W_, H_ = w, h
    while True:
        m = Image.merge('RGBA', [c.resize((W_, H_), Image.BOX) for c in ch]) if n else im; m.save(tmp + '/a.png'); r = subprocess.run([ENC, '-cl', tmp + '/a.png', tmp + '/a.astc', '6x6', '-medium', '-silent'], capture_output=True, text=True); assert r.returncode == 0, r.stderr; data += open(tmp + '/a.astc', 'rb').read()[16:]; n += 1
        if min(W_, H_) <= 16: break
        W_, H_ = max(W_ // 2, 1), max(H_ // 2, 1)
    open(f'{ROOT}/Assets/textures/{name}.sbt', 'wb').write(b'SBT1' + struct.pack('<6I', w, h, 1, n, 6, 0) + data); print(name, w, h, n, 'sizes', round(len(data) / 1e6, 1), 'MB')
if '--no-textures' not in sys.argv: tex('park_cover', np.dstack([G['pave'], G['dirt'], G['water'], G['wood']])); half = lambda a: (a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) / 4; tex('park_land', np.dstack([half(G[k]) for k in ('park', 'lawn', 'rock', 'beds')]))
