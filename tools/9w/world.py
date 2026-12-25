"""Packs each stretch of the 9W road into one file for the app. Usage: world.py data_dir astcenc repo_dir [--no-textures] [stretch ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
DATA, ENC, ROOT = sys.argv[1:4]; REST = sys.argv[4:]; sys.argv = [sys.argv[0], DATA]
import json, math, struct, subprocess, tempfile, pickle, zlib, numpy as np, mapbox_earcut as ear
from town import *
NODES = [(((e['lon'] - LO0) * MX, -(e['lat'] - LA0) * MY), e.get('tags', {})) for b in ('nj', 'ny') for e in json.load(open(f'nodes_{b}.json'))['elements']]; node = lambda f: np.array([p for p, t in NODES if f(t)], float).reshape(-1, 2)
CARS = ['suv_white', 'suv_black', 'suv_grey', 'suv_red', 'sedan_silver', 'sedan_black', 'sedan_blue', 'sedan_white', 'pickup_grey', 'pickup_white', 'van_white']; KINDS = ['road_pole', 'road_mast', 'road_light', 'road_shield', 'road_limit', 'road_hydrant', 'road_mailbox', 'bench', 'bin'] + ['road_' + c for c in CARS]; RIDE = cKDTree(np.stack([np.load('ride.npz')[k] for k in 'xz'], 1)); KI = {k: i for i, k in enumerate(KINDS)}
TALL = np.array([28.6, 23.4, 24.9, 8.5, 19.4]); q16 = lambda a: np.clip(np.round((a + 10) * 200), 0, 65535).astype('<u2')
def tex(name, a):
    tmp = tempfile.mkdtemp(dir='.'); h, w = a.shape[:2]; data = b''; n = 0; ch = Image.fromarray((np.clip(a, 0, 1) * 255).round().astype(np.uint8), 'RGBA').split(); W_, H_ = w, h
    while True:
        m = Image.merge('RGBA', [c.resize((W_, H_), Image.BOX) for c in ch]) if n else Image.merge('RGBA', ch); m.save(tmp + '/a.png'); r = subprocess.run([ENC, '-cl', tmp + '/a.png', tmp + '/a.astc', '8x8', '-thorough', '-silent', *(['-cw', '3', '4', '1', '.3'] if 'cover' in name else [])], capture_output=True, text=True); assert r.returncode == 0, r.stderr; data += open(tmp + '/a.astc', 'rb').read()[16:]; n += 1
        if min(W_, H_) <= 16: break
        W_, H_ = max(W_ // 2, 1), max(H_ // 2, 1)
    open(f'{ROOT}/Assets/textures/{name}.sbt', 'wb').write(b'SBT1' + struct.pack('<6I', w, h, 1, n, 8, 0) + data); print('  ', name, w, h, round(len(data) / 1e6, 1), 'MB')
crossing, signals = node(lambda t: t.get('highway') == 'crossing'), node(lambda t: t.get('highway') == 'traffic_signals'); lots = [(Polygon(line(e)).buffer(0), e['tags']) for e in COVER.values() if e['tags'].get('amenity') == 'parking' and len(e['geometry']) > 3 and 'building' not in e['tags']]; drives = [line(e) for e in WAYS.values() if e['tags'].get('service') == 'driveway']
foot = [line(e) for e in WAYS.values() if e['tags']['highway'] in ('footway', 'path', 'pedestrian', 'cycleway') and e['tags'].get('footway') != 'crossing' and e['tags'].get('bridge') in (None, 'no') and e['tags'].get('area') != 'yes']; near = lambda p: road.query(p)[0]; S9 = {'Sylvan Avenue', 'Palisades Boulevard', 'Route 9W', 'Highland Avenue'}; lanes = np.round(R['lanes']).astype(int)
class Dice:
    """The same tree gets the same dice in both stretches that hold it."""
    def __init__(s, x, z): s.k, s.n = np.round(x * 2).astype(np.int64) * 73856093 ^ np.round(z * 2).astype(np.int64) * 19349663, 0
    def random(s, m=0): s.n += 1; k = s.k ^ s.n * 83492791; k = (k ^ k >> 13) * 1274126177 & 0x7fffffff; return ((k ^ k >> 16) & 0xffffff) / 0x1000000
    def uniform(s, lo, hi, m=0): return lo + (hi - lo) * s.random()
    def integers(s, lo, hi, m=0): return (s.random() * hi).astype(int)
    def choice(s, n, m, p): return np.searchsorted(np.cumsum(p)[:-1], s.random(), side='right')
one = lambda *k: np.random.default_rng([int(abs(v)) for v in k]); grid = lambda lo, hi, step, o=0: range(lo + (o - lo) % step, hi, step)
for K in ([int(v) for v in REST if v.isdigit()] or range(STRETCHES)):
    G = {k: v for k, v in np.load(f'g{K}.npz').items()}; T = np.load(f't{K}.npz'); X0, X1, Z0, Z1 = [int(v) for v in G['box']]; H = G['H']; a, b = [int(v) for v in G['span']]; O = T['origin']; n = b - a + 1; at = lambda A, x, z: map_coordinates(A, [np.atleast_1d(z) - Z0 - .5, np.atleast_1d(x) - X0 - .5], order=1, mode='nearest')
    def hat(x, z): x, z = np.atleast_1d(x), np.atleast_1d(z); i = (x > X0 + 2) & (x < X1 - 2) & (z > Z0 + 2) & (z < Z1 - 2); return np.where(i, at(H, x, z), dem(x, z))
    inbox = lambda p, m=4: (p[:, 0] > X0 + m) & (p[:, 0] < X1 - m) & (p[:, 1] > Z0 + m) & (p[:, 1] < Z1 - m)
    # Kerbs and what is painted on the road: 1 two lanes with shoulders, 2 a town street, 3 to 6 that many lanes, 0 nothing.
    i = np.arange(a, b + 1); side = lambda sd, o: at(G['pave'], *(L2[i] + RT[i] * sd * (rw[i] / 2 + o)[:, None]).T); op = np.stack([np.minimum(side(sd, 1.2), side(sd, 2.4)) for sd in (-1, 1)], 1); op = np.clip((op - .52) / .10, 0, 1); op[rs[i] != 0] = 1
    for _ in range(2): op = (np.vstack([op[:1], op[:-1]]) + 2 * op + np.vstack([op[1:], op[-1:]])) / 4
    code = np.where(rs[i] == 2, np.where(R['names'][i] == 'River Road', 2, 0), np.where(lanes[i] >= 3, np.minimum(lanes[i], 5), np.where(rs[i] == 1, 1, 2))); kerb = np.stack([rw[i] / 2, op[:, 0], op[:, 1], code], 1).astype(np.float32)
    d, k = road.query(crossing); cr = sorted({int(q) for q, e in zip(k, d) if e < 5 and a + 6 < q < b - 6}); cr = [q for j, q in enumerate(cr) if j == 0 or q - cr[j - 1] > 7]
    # Trees.
    x, z, h = G['tx'], G['tz'], G['th']; m = len(x); rng = Dice(x, z); sp = rng.choice(5, m, p=[.22, .62, .11, 0, .05]); ev = G['ever']; sp[(ev < .03) & (h > 6) & (h < 24) & (rng.random(m) < .5)] = 4; low = h < 8; home = at(G['lawn'], x, z) > .55; sp[low & (rng.random(m) < np.where(home, .55, .22))] = 3; h = np.where(sp == 3, np.minimum(h, 10), h); sc = np.clip(h * rng.uniform(.95, 1.05, m) / TALL[sp], .11, 1.27)
    trees = np.zeros(m, np.dtype([('p', '<f4', 3), ('d', '<u4')])); trees['p'] = np.stack([x - O[0], hat(x, z) - .12, z - O[1]], 1); trees['d'] = sp | rng.integers(0, 256, m) << 3 | np.round((sc - .10) / 1.18 * 255).astype(int) << 11 | rng.integers(0, 256, m) << 19
    things = []; put = lambda kind, p, yaw, y=None: things.append((KI[kind], p[0] - O[0], float(hat(*p)[0]) if y is None else y, p[1] - O[1], yaw, 1.)); face = lambda q, sd: math.atan2(sd * TN[q, 0], sd * TN[q, 1]); taken = []
    def clear(p, r, pv=.53): return at(G['pave'], *p)[0] < pv and all((p[0] - u) ** 2 + (p[1] - v) ** 2 > r * r for u, v in taken)
    for px, y, pz, yaw in T['poles']: things.append((KI['road_pole'], px - O[0], y, pz - O[1], yaw, 1.)); taken.append((px, pz))
    d, k = road.query(signals); sg = sorted({int(q) for q, e in zip(k, d) if e < 13 and a + 8 < q < b - 8}); cl = []
    for q in sg:
        if cl and q - cl[-1][-1] < 11: cl[-1].append(q)
        else: cl.append([q])
    for c in cl:
        for sd, q in ((1, c[-1] + 3), (-1, c[0] - 3)): p = L2[q] + RT[q] * sd * (rw[q] / 2 + 1.0); put('road_mast', p, face(q, sd)); taken.append(tuple(p))
    lit = 0
    for q in grid(a + 5, b - 5, 13):  # Street lights on the wide avenue and in the villages.
        nm = R['names'][q]; wide = lanes[q] >= 4 or nm == 'Hudson Terrace'
        if not (wide or rs[q] == 0): continue
        sd = 1 if q // 13 % 2 else -1; sd = 1 if not wide else sd; p = L2[q] + RT[q] * sd * (rw[q] / 2 + .8)
        if clear(p, 5): put('road_light', p, face(q, sd)); taken.append(tuple(p)); lit += 1
    for q in grid(a + 8, b - 140, 330, 40):
        for sd in (1, -1):
            for kind, o in (('road_shield', 0), ('road_limit', 90)):
                e = q + o + (sd < 0) * 40
                if e < b - 4 and R['names'][e] in S9: p = L2[e] + RT[e] * sd * (rw[e] / 2 + 1.3); clear(p, 3) and put(kind, p, face(e, sd))
    for q in grid(a + 9, b - 9, 41):
        if rs[q] == 0: p = L2[q] + RT[q] * -1 * (rw[q] / 2 + .7); clear(p, 2) and put('road_hydrant' if q % 3 else 'road_mailbox', p, face(q, 1) + math.pi / 2)
    for kind, f in (('bench', lambda t: t.get('amenity') == 'bench'), ('bin', lambda t: t.get('amenity') == 'waste_basket')):
        w = node(f); w = w[inbox(w)]; w = w[near(w) < 260] if len(w) else w
        for p in w: q = road.query(p)[1]; v = L2[q] - p; put(kind, p, math.atan2(-v[0], -v[1]))
    # Cars that stand: along the kerb in the villages, in the lots, on the drives.
    pickcar = lambda rng: 'road_' + str(rng.choice(CARS, p=[.14, .12, .12, .05, .11, .11, .08, .11, .06, .05, .05])); kerbcars = lotcars = 0; parked = []
    def free(p, r): return all((p[0] - u) ** 2 + (p[1] - v) ** 2 > r * r for u, v in parked[-400:])
    for sd in (1, -1):
        for slot in range(int((a + 4) * 4 / 6.4) + 1, int((b - 4) * 4 / 6.4)):
            s = slot * 6.4; q = int(s / 4); rng = one(slot, sd + 1)
            if rs[q] != 0 or rw[q] < 9.2 or lanes[q] > 2 or op[q - a, (sd + 1) // 2] > .05 or rng.random() > .52 or any(abs(q - c) < 5 for c in cr) or any(abs(q - e) < 9 for c in cl for e in c) or R['bridge'][q]: continue
            f = s / 4 - q; c = L2[q] * (1 - f) + L2[q + 1] * f; p = c + RT[q] * sd * (rw[q] / 2 - 1.08); put(pickcar(rng), p, face(q, -sd), ry[q] - .055); parked.append(tuple(p)); kerbcars += 1
    for g, t in lots:
        c = np.array(g.centroid.coords[0])
        if not inbox(c[None], 40)[0] or near(c) > 190 or g.area < 140: continue
        rect = np.array(g.minimum_rotated_rectangle.exterior.coords)[:4]; u, v = rect[1] - rect[0], rect[2] - rect[1]; (u, v) = (u, v) if np.hypot(*u) > np.hypot(*v) else (v, u); Lu, Lv = np.hypot(*u), np.hypot(*v); u, v = u / Lu, v / Lv; c0 = rect.mean(0); inn = g.buffer(-1.7); rng = one(*c * 10); busy = rng.uniform(.25, .7)
        rows = [r + o for r in np.arange(-Lv / 2 + 2.9, Lv / 2 - 2, 16.8) for o in (0, 11.0) if r + o < Lv / 2 - 2]
        for r in rows:
            for s in np.arange(-Lu / 2 + 2, Lu / 2 - 1.6, 2.75):
                p = c0 + u * s + v * r
                if rng.random() < busy and inn.contains(Point(p)) and near(p) > 9: w = v * (1 if rng.random() < .6 else -1); put(pickcar(rng), p, math.atan2(-w[0], -w[1])); parked.append(tuple(p)); lotcars += 1
    for l in drives:
        if len(l) < 2 or near(l.mean(0)) > 120 or not inbox(l.mean(0)[None], 20)[0]: continue
        rng = one(*l[0] * 10)
        if rng.random() > .6: continue
        e = l[-1] if near(l[-1]) > near(l[0]) else l[0]; f = l[-2] if near(l[-1]) > near(l[0]) else l[1]; w = e - f; w /= max(np.hypot(*w), .1); p = e - w * 3
        if near(p) > 9 and free(p, 5): put(pickcar(rng), p, math.atan2(-w[0], -w[1])); parked.append(tuple(p)); lotcars += 1
    T_ = np.array(things, np.float32); tp = np.stack([T_[:, 1] + O[0], T_[:, 3] + O[1]], 1); d, k = road.query(tp); car = T_[:, 0] >= KI['road_suv_white']; bad = ~car & (d < rw[k] / 2 + .3); q_ = RIDE.query(tp)[0]; bad |= (q_ < 2.6) & (d > 6) | ~car & (q_ < 1.2); T_ = T_[~bad]
    if parked: dd = cKDTree(np.array(parked)).query(np.stack([x, z], 1))[0]; trees = trees[dd > 2.6]
    trees = trees[RIDE.query(np.stack([trees['p'][:, 0] + O[0], trees['p'][:, 2] + O[1]], 1))[0] > 1.6]
    # Where people walk.
    walks = []
    def keep(p):
        if len(p) > 14: walks.append(np.stack([p[:, 0] - O[0], hat(*p.T), p[:, 1] - O[1]], 1))
    for l in foot:
        if near(l).min() > 70: continue
        s = np.r_[0, np.cumsum(np.hypot(*np.diff(l, axis=0).T))]
        if s[-1] < 45: continue
        q = np.arange(0, s[-1], 3.); p = np.stack([np.interp(q, s, l[:, 0]), np.interp(q, s, l[:, 1])], 1); e, k = road.query(p)
        if inbox(p, 10).all() and (e > rw[k] / 2 + .8).all() and (at(G['water'], *p.T) < .45).all(): keep(p)
    for sd in (1, -1):
        run = []
        for q in range(a + 3, b - 3):
            ok = rs[q] == 0 and not R['bridge'][q]; ok and run.append(L2[q] + RT[q] * sd * (rw[q] / 2 + 1.75))
            if (not ok or q == b - 4 or len(run) > 90) and run: p = np.array(run); s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; k = np.arange(0, s[-1], 3.); keep(np.stack([np.interp(k, s, p[:, 0]), np.interp(k, s, p[:, 1])], 1)) if len(p) > 1 else None; run = []
    # Water: the river, as far as one can see, and the ponds.
    wv, wi, nv = [], [], 0; look = box(O[0] - 6000, O[1] - 6000, O[0] + 6000, O[1] + 6000)
    for g, lv in [(river.buffer(5).simplify(1.).intersection(look), TIDE)] + [(g.buffer(.8).simplify(.2), lv) for g, lv in pickle.load(open(f'ponds{K}.pkl', 'rb'))]:
        for q in getattr(g, 'geoms', [g]):
            if q.geom_type == 'Polygon' and q.area > 50: v, t = cutup(q); wv.append(np.stack([v[:, 0] - O[0], np.full(len(v), lv), v[:, 1] - O[1]], 1)); wi.append(t.ravel() + nv); nv += len(v)
    wv, wi = np.concatenate(wv).astype(np.float32), np.concatenate(wi).astype('<u4')
    fx, fz = np.meshgrid(np.arange(-6000, 6001, 10.) + O[0], np.arange(-6000, 6001, 10.) + O[1]); far = np.maximum(dem(fx, fz), TIDE + .6); im = Image.new('L', (1201, 1201)); dr = ImageDraw.Draw(im); [dr.polygon([((u - O[0] + 6000) / 10, (v - O[1] + 6000) / 10) for u, v in q.exterior.coords], fill=1) for q in getattr(river, 'geoms', [river])]; wet = np.asarray(im) > 0; far = np.where(wet, TIDE - .5 - np.minimum(edt(wet) * 1.5, 7), far)
    f2 = q16((H[::2, ::2] + H[1::2, ::2] + H[::2, 1::2] + H[1::2, 1::2]) / 4); cn = np.clip(G['canopy'], 0, 36); cn = cn[:cn.shape[0] // 4 * 4, :cn.shape[1] // 4 * 4].reshape(cn.shape[0] // 4, 4, cn.shape[1] // 4, 4); cn = np.round((cn.max((1, 3)) * .4 + cn.mean((1, 3)) * .6) * 7).astype(np.uint8)
    e = np.arange(2 * n - 1) / 2; ln = np.stack([np.interp(e, np.arange(n), v[a:b + 1]) for v in (rx, ry, rz)], 1); ln = np.round((ln - [O[0], 0, O[1]]) * 100).astype('<i4')
    ch = dict(line=ln, canopy=cn, ground=f2, far=q16(far), trees=trees, blocks=T['v'], blockIndex=T['i'].astype('<u4'), kerb=kerb, things=T_, water=wv, waterIndex=wi, circuit=np.zeros((0, 3), np.float32), walks=np.concatenate(walks).astype(np.float32) if walks else np.zeros((0, 3), np.float32), roofs=np.round(np.clip(T['roofs'], 0, 600) * 100).astype('<u2')); hd, blob, o = {}, [], 0
    for k, A in ch.items(): B_ = np.ascontiguousarray(A).tobytes(); c = zlib.compress(B_, 9)[2:-4]; hd[k] = dict(at=o, size=len(c), full=len(B_)); blob.append(c); o += len(c)
    meta = dict(chunks=hd, box=[X0 - int(O[0]), Z0 - int(O[1]), X1 - int(O[0]), Z1 - int(O[1])], groundSize=[f2.shape[1], f2.shape[0]], farSize=1201, farHalf=6005, roofSize=960, roofCell=6, canopySize=[cn.shape[1], cn.shape[0]], canopyCell=4, roadPoints=n, walkLengths=[len(w) for w in walks], crossings=[int(q - a) for q in cr], thingKinds=KINDS, origin=[int(O[0]), int(O[1])], heightStep=200, heightBase=10, highway=True, roadStart=a * 4.); hb = json.dumps(meta).encode(); open(f'{ROOT}/Assets/worlds/nine-w-{K}.world', 'wb').write(b'SBW1' + struct.pack('<I', len(hb)) + hb + b''.join(blob))
    print(K, 'km', a * 4 / 1000, b * 4 / 1000, 'trees', len(trees), 'things', len(T_), 'signals', len(cl), 'cars at kerbs', kerbcars, 'in lots', lotcars, 'walks', len(walks), 'crosswalks', len(cr), 'file', round(o / 1e6, 1), 'MB', {k: round(v['size'] / 1e6, 1) for k, v in hd.items() if v['size'] > 3e5}, flush=True)
    if '--no-textures' not in REST: tex(f'nine_w_cover_{K}', np.dstack([G['pave'], G['walk'], G['water'], G['wood']])); half = lambda A: (A[::2, ::2] + A[1::2, ::2] + A[::2, 1::2] + A[1::2, 1::2]) / 4; tex(f'nine_w_land_{K}', np.dstack([np.ones_like(half(G['lawn'])), half(G['lawn']), half(G['rock']), half(np.clip(.5 + (G['dirt'] - .5) * 2, 0, 1))]))
