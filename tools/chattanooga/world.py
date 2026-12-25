"""Packs each window of the river race's bike course into one file for the app. Usage: world.py data_dir astcenc repo_dir [--no-textures] [window ...]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
DATA, ENC, ROOT = sys.argv[1:4]; REST = sys.argv[4:]; ROOT = os.path.abspath(ROOT); sys.argv = [sys.argv[0], DATA]
import math, struct, subprocess, tempfile, zlib, shutil
from town import *
from race import race
KINDS = [m for m in sorted(os.path.basename(f)[:-4] for f in glob.glob(ROOT + '/Assets/models/road_*.sbm')) if m not in ('road_shield', 'road_limit')] + ['bench', 'bin']; KI = {k: i for i, k in enumerate(KINDS)}; CARS = ['suv_white', 'suv_black', 'suv_grey', 'suv_red', 'sedan_silver', 'sedan_black', 'sedan_blue', 'sedan_white', 'pickup_grey', 'pickup_white', 'van_white']
_r = np.load('ride.npz'); RIDE = cKDTree(np.stack([_r[k] for k in 'xz'], 1)); SIDES = np.load('sides.npz'); mi = R['mi']; hw = rw / 2
TALL = np.array([28.6, 23.4, 24.9, 8.5, 19.4]); STEP, LOW = 80, 10; u16 = lambda a: np.clip(np.round((a + LOW) * STEP), 0, 65535).astype(np.uint16)
def packed(a):
    """Heights as steps from one point to the next, low bytes first, then high bytes: a third of the size."""
    d = a.copy(); d[:, 1:] = a[:, 1:] - a[:, :-1]; d[1:, 0] = a[1:, 0] - a[:-1, 0]; e = d.copy(); e[1:, 1:] = d[1:, 1:] - d[:-1, 1:]; e = e.astype(np.uint16); s = e.astype(np.int16); z = ((s.astype(np.int32) << 1) ^ (s.astype(np.int32) >> 15)).astype(np.uint16); b = z.tobytes(); b = np.frombuffer(b, np.uint8).reshape(-1, 2); return np.concatenate([b[:, 0], b[:, 1]])
def tex(name, a, srgb=0):
    tmp = tempfile.mkdtemp(dir='.'); h, w = a.shape[:2]; h, w = h // 4 * 4, w // 4 * 4; a = a[:h, :w]; data = b''; n = 0; ch = Image.fromarray((np.clip(a, 0, 1) * 255).round().astype(np.uint8), 'RGBA').split(); W_, H_ = w, h
    while True:
        m = Image.merge('RGBA', [c.resize((W_, H_), Image.BOX) for c in ch]) if n else Image.merge('RGBA', ch); m.save(tmp + '/a.png'); r = subprocess.run([ENC, '-cl', tmp + '/a.png', tmp + '/a.astc', '8x8', '-medium', '-silent', '-j', '4', *(['-cw', '3', '4', '1', '.3'] if 'cover' in name else [])], capture_output=True, text=True); assert r.returncode == 0, r.stderr; data += open(tmp + '/a.astc', 'rb').read()[16:]; n += 1
        if min(W_, H_) <= 16: break
        W_, H_ = max(W_ // 2, 1), max(H_ // 2, 1)
    shutil.rmtree(tmp); open(f'{ROOT}/Assets/textures/{name}.sbt', 'wb').write(b'SBT1' + struct.pack('<6I', w, h, 1, n, 8, srgb) + data); return len(data)
crossing, signals, stops = node(lambda t: t.get('highway') == 'crossing'), node(lambda t: t.get('highway') == 'traffic_signals'), [(np.array(p), t) for p, t in NODES if t.get('highway') == 'stop']; lots = [(Polygon(line(e)).buffer(0), e['tags']) for e in COVER.values() if e['tags'].get('amenity') == 'parking' and len(e['geometry']) > 3 and 'building' not in e['tags']]; drives = [line(e) for e in WAYS.values() if e['tags'].get('service') == 'driveway']
foot = [line(e) for e in WAYS.values() if e['tags']['highway'] in ('footway', 'path', 'pedestrian', 'cycleway') and e['tags'].get('footway') != 'crossing' and e['tags'].get('bridge') in (None, 'no') and e['tags'].get('area') != 'yes']
class Dice:
    """The same tree gets the same dice in both windows that hold it."""
    def __init__(s, x, z): s.k, s.n = np.round(x * 2).astype(np.int64) * 73856093 ^ np.round(z * 2).astype(np.int64) * 19349663, 0
    def random(s, m=0): s.n += 1; k = s.k ^ s.n * 83492791; k = (k ^ k >> 13) * 1274126177 & 0x7fffffff; return ((k ^ k >> 16) & 0xffffff) / 0x1000000
one = lambda *k: np.random.default_rng([int(abs(v)) for v in k]); steps = lambda lo, hi, step, o=0: range(lo + (o - lo) % step, hi, step)
if len(OWN) and __name__ == '__main__': pass
def wide(O):
    """The land around, twelve kilometres square: its colour in the aerial pictures against the middle colour of open ground, and the share of trees."""
    n = 1024; c = (np.arange(n) + .5) / n * 12288 - 6144; X, Z_ = np.meshgrid(c + O[0], c + O[1]); wood = canopy(X, Z_) / 100; I = np.zeros((n, n, 3), np.float32); got = np.zeros((n, n), bool)
    for f in glob.glob('wide/*.jpg'):
        i, j = [int(v) for v in os.path.basename(f)[:-4].split('_')]; x0, z0 = i * 1200, j * 1200
        if x0 > O[0] + 6144 or x0 + 1200 < O[0] - 6144 or z0 > O[1] + 6144 or z0 + 1200 < O[1] - 6144: continue
        im = np.asarray(Image.open(f).convert('RGB').resize((100, 100), Image.BOX), np.float32); m = (X >= x0) & (X < x0 + 1200) & (Z_ >= z0) & (Z_ < z0 + 1200); I[m] = im[((Z_[m] - z0) // 12).astype(int).clip(0, 99), ((X[m] - x0) // 12).astype(int).clip(0, 99)]; got |= m
    o = got & (wood < .4); mean = np.median(I[o], 0) if o.sum() > 300 else np.array([128.] * 3); T_ = np.where(got[..., None], (np.maximum(I, 20) / mean) ** .75, 1.); w = gf(o.astype(np.float32), 1.) + 1e-3; T_ = np.stack([gf(np.where(o, T_[..., k], 0), 1.) / w for k in range(3)], 2); a = np.clip(w * 3, 0, 1)[..., None]; T_ = np.clip(T_ * a + 1 - a, .45, 1.9); return np.dstack([T_ / 2, np.clip((wood - .12) * 1.25, 0, 1)])
SIGNS_AT = [(1.90 - .06, 'W_20TH_ST', 1), (2.59, 'S_MARKET_ST', 1), (4.32, 'W_40TH_ST', 1), (4.45, 'TENNESSEE_AVE', -1), (5.17, 'W_42ND_ST', 1), (5.21, 'ST_ELMO_AVE', -1), (22.60, 'W_COVE_RD', -1), (26.16, 'ANDREWS_LN', -1), (28.06, 'HOG_JOWL_RD', -1), (30.59, 'COVE_RD', 1), (40.41, 'LEE_AVE', 1), (41.12, 'CHICKAMAUGA_RD', -1)]
ROUTES = [(m, k) for m, k in ((7.3, 'ga193_south'), (9.6, 'ga193_south'), (12.55, 'ga193_south'), (15.2, 'ga193_south'), (17.9, 'ga193_south'), (20.05, 'ga193_south'), (31.0, 'ga341'), (34.1, 'ga341'), (37.2, 'ga341'), (42.2, 'ga341'), (44.6, 'ga341'), (19.7, 'ga136'), (33.75, 'ga136'))]
def bends():
    """Yellow signs before the bends that ask for them, by how tight they are."""
    h = np.unwrap(np.arctan2(TN[:, 0], -TN[:, 1])); c = np.gradient(gf(h, 2)) / 4; o = []; i = 0; lim = R['limit']
    while i < NOUT - 20:
        k = abs(c[i])
        if mi[i] > 6.8 and k > 1 / 85:
            j = i
            while j < NOUT and abs(c[j]) > 1 / 140: j += 1
            turn = abs(h[j] - h[i]); t = k_ = abs(c[i:j + 1]).max()
            if turn > .35 and turn < 2.2: o.append((i, j, 'sharp' if k_ > 1 / 34 else 'curve', 1 if c[i:j + 1].mean() > 0 else -1))
            i = j + 6
        else: i += 1
    return o
BENDS = bends()
def apron(pave, X0, Z0):
    """Where the riders cut a corner between two streets, the corner is asphalt too."""
    r = np.load('ride.npz'); p = np.stack([r['x'], r['z']], 1); m = (p[:, 0] > X0 + 8) & (p[:, 0] < X0 + pave.shape[1] - 8) & (p[:, 1] > Z0 + 8) & (p[:, 1] < Z0 + pave.shape[0] - 8); out = pave.copy()
    for x, z in p[m]:
        j, i = int(z - Z0), int(x - X0); jj, ii = np.mgrid[j - 4:j + 5, i - 4:i + 5]; d = np.hypot(ii + .5 + X0 - x, jj + .5 + Z0 - z); w = slice(j - 4, j + 5), slice(i - 4, i + 5); out[w] = np.maximum(out[w], np.clip((1.9 - d) / 12 + .5, 0, 1))
    return out
if __name__ == '__main__':
    print('signs before bends', len(BENDS))
    for K in ([int(v) for v in REST if v.isdigit()] or range(WINDOWS + 1)):
        G = {k: v for k, v in np.load(f'g{K}.npz').items()}; T = np.load(f't{K}.npz'); X0, X1, Z0, Z1 = [int(v) for v in G['box']]; H = G['H']; a, b = [int(v) for v in G['span']]; G['pave'] = apron(G['pave'], X0, Z0); O = T['origin']; n = b - a + 1; at = lambda A, x, z: map_coordinates(A, [np.atleast_1d(z) - Z0 - .5, np.atleast_1d(x) - X0 - .5], order=1, mode='nearest'); road = cKDTree(L2[a:b + 1])
        near = lambda p: road.query(p)[0]
        def hat(x, z): x, z = np.atleast_1d(x), np.atleast_1d(z); i = (x > X0 + 2) & (x < X1 - 2) & (z > Z0 + 2) & (z < Z1 - 2); return np.where(i, at(H, x, z), dem(x, z))
        inbox = lambda p, m=4: (p[:, 0] > X0 + m) & (p[:, 0] < X1 - m) & (p[:, 1] > Z0 + m) & (p[:, 1] < Z1 - m)
        i = np.arange(a, b + 1); q_ = np.clip(i, 1, N - 2); side = lambda sd, o: at(G['pave'], *(L2[i] + RT[i] * sd * (hw[i] + o)[:, None]).T); op = np.stack([np.minimum(side(sd, 1.2), side(sd, 2.4)) for sd in (-1, 1)], 1); op = np.clip((op - .52) / .10, 0, 1); op[(rs[i] != 0) & ~R['bridge'][i]] = 1
        for _ in range(2): op = (np.vstack([op[:1], op[:-1]]) + 2 * op + np.vstack([op[1:], op[-1:]])) / 4
        code = np.where(rs[i] == 0, np.where(hw[i] > 6.2, 4, 2), np.where(rs[i] == 2, 2, 1)); kerb = np.stack([hw[i], op[:, 0], op[:, 1], code + bank[i] * 3], 1).astype(np.float32)
        paint = np.concatenate([R['off'][i], R['kind'][i], R['surf'][i]], 1).astype(np.float32)
        d, k = road.query(crossing); k = k + a; cr = sorted({int(q) for q, e in zip(k, d) if e < 5 and a + 6 < q < b - 6}); cr = [q for j, q in enumerate(cr) if j == 0 or q - cr[j - 1] > 7]
        # Trees.
        x, z, h = G['tx'], G['tz'], G['th']; m = len(x); rng = Dice(x, z); sp = np.searchsorted([.16, .84, .90, .90], rng.random(), side='right'); ev = G['ever']; pine = (ev < .05) & (h > 7) & (h < 34); sp[pine & (rng.random() < .55)] = 4; low = h < 7; home = at(G['lawn'], x, z) > .55; sp[low & (rng.random() < np.where(home, .40, .15))] = 3; h = np.where(sp == 3, np.minimum(h, 9), h); sc = np.clip(h * (.95 + .10 * rng.random()) / TALL[sp], .11, 1.27)
        trees = np.zeros(m, np.dtype([('p', '<f4', 3), ('d', '<u4')])); trees['p'] = np.round(np.stack([x - O[0], hat(x, z) - .12, z - O[1]], 1) * 16) / 16; trees['d'] = sp | (rng.random() * 256).astype(int) << 3 | np.round((sc - .10) / 1.18 * 255).astype(int) << 11 | (rng.random() * 256).astype(int) << 19
        things = []; taken = []; put = lambda kind, p, yaw, y=None: things.append((KI[kind], p[0] - O[0], float(hat(*p)[0]) if y is None else y, p[1] - O[1], yaw, 1.)); face = lambda q, sd: math.atan2(sd * TN[q, 0], sd * TN[q, 1])
        def clear(p, r, pv=.53): return at(G['pave'], *p)[0] < pv and all((p[0] - u) ** 2 + (p[1] - v) ** 2 > r * r for u, v in taken)
        def post(kind, q, sd, out=1.6, r=3, yaw=None, tries=9):
            """Stands a sign beside the road for those who ride along it (sd 1) or towards it (-1), at the first free place."""
            for e in range(tries):
                g = q + (e + 1) // 2 * (1 if e % 2 else -1)
                if not a + 3 < g < b - 3: continue
                p = L2[g] + RT[g] * sd * (hw[g] + out)
                if clear(p, r) and not R['bridge'][g]: put(kind, p, face(g, sd) if yaw is None else yaw); taken.append(tuple(p)); return True
            return False
        for px, y, pz, yaw in T['poles']: things.append((KI['road_pole'], px - O[0], y, pz - O[1], yaw, 1.)); taken.append((px, pz))
        d, k = road.query(signals); k = k + a; cl = []
        for q in sorted({int(q) for q, e in zip(k, d) if e < 14 and a + 8 < q < b - 8}):
            if cl and q - cl[-1][-1] < 11: cl[-1].append(q)
            else: cl.append([q])
        for c in cl:
            for sd, q in ((1, c[-1] + 3), (-1, c[0] - 3)): p = L2[q] + RT[q] * sd * (hw[q] + 1.1); put('road_mast', p, face(q, sd)); taken.append(tuple(p))
        lit = 0
        for q in steps(a + 5, b - 5, 13):
            if rs[q] != 0 or (mi[q] > 6 and mi[q] < 40.3): continue
            sd = 1 if q // 13 % 2 else -1; sd = -sd if hw[q] < 6 else sd; p = L2[q] + RT[q] * sd * (hw[q] + .8)
            if clear(p, 5): put('road_light', p, face(q, sd)); taken.append(tuple(p)); lit += 1
        for p, t in stops:
            e, q = road.query(p); q += a
            if e > 45 or not a + 3 < q < b - 3: continue
            v = L2[q] - p; along = abs(v @ TN[q]) / max(np.hypot(*v), .1)
            if e < 5.5: sd = 1 if q < NOUT or K == WINDOWS else -1; post('road_stop', q - 1, sd, 1.8)
            else:  # On a side road, for those who come out of it.
                w = v / e; r_ = np.array([-w[1], w[0]]); g = p + r_ * 3.6
                for o_ in (0, .8, 1.6, 2.4):
                    if clear(g + r_ * o_, 2): put('road_stop', g + r_ * o_, math.atan2(w[0], w[1])); taken.append(tuple(g + r_ * o_)); break
        rail = [q for m_ in (1.76, 3.69) for q in [int(m_ * MI / 4)] if a + 40 < q < b - 40] + ([q for q in [int(np.abs(mi[NOUT:] - 51.63).argmin()) + NOUT] if a + 40 < q < b - 40] if K == WINDOWS else [])
        for q in rail:
            for sd in (1, -1): post('road_cross', q - 2 * sd, sd, 1.4, 2); post('road_rr', q - 32 * sd, sd, 1.4, 2)
        for q0, k_ in [(int(m_ * MI / 4), k_) for m_, k_ in ROUTES]:
            if a + 60 < q0 < b - 60: post('road_' + k_, q0, 1, 1.9); 'south' in k_ and post('road_ga193_north', q0 + 30, -1, 1.9)
        # A limit where it changes, and again every two kilometres.
        L_ = R['limit']; last = None
        for q in range(max(a, 1), min(b, NOUT if K != WINDOWS else N) - 2):
            v = int(L_[q]) if f'road_limit_{int(L_[q])}' in KI else 0
            if v and (v != int(L_[q - 1]) or q % 520 == 100): post(f'road_limit_{v}', q + 12, 1, 1.9); post(f'road_limit_{v}', q + 60, -1, 1.9)
        for i0, i1, kind, s_ in BENDS:
            for sd, q, t in ((1, i0 - 26, s_), (-1, i1 + 26, -s_)):
                if a + 6 < q < b - 6 and q > 0 and mi[q] < 46: post(f'road_{kind}_' + ('right' if t > 0 else 'left'), q, sd, 1.9)
        for m_, name, sd in SIGNS_AT:
            q = int(m_ * MI / 4)
            if a + 6 < q < b - 6: post('road_street_' + name.lower(), q, sd, 2.4, 2)
        for q in steps(a + 9, b - 9, 41):
            if rs[q] == 0 and mi[q] < 6.6: p = L2[q] - RT[q] * (hw[q] + .7); clear(p, 2) and put('road_hydrant', p, face(q, 1) + math.pi / 2)
        for kind, f in (('bench', lambda t: t.get('amenity') == 'bench'), ('bin', lambda t: t.get('amenity') == 'waste_basket')):
            w = node(f); w = w[inbox(w)]; w = w[near(w) < 260] if len(w) else w
            for p in w: q = road.query(p)[1] + a; v = L2[q] - p; put(kind, p, math.atan2(-v[0], -v[1]))
        # Letterboxes where a drive meets the road, a car or a pickup at its end, now and then a hoop.
        pickcar = lambda rng: 'road_' + str(rng.choice(CARS, p=[.13, .09, .10, .05, .10, .09, .07, .09, .12, .12, .04])); parked = []; lotcars = boxes = 0
        free = lambda p, r: all((p[0] - u) ** 2 + (p[1] - v) ** 2 > r * r for u, v in parked[-400:])
        for l in drives:
            if len(l) < 2 or not inbox(l.mean(0)[None], 20)[0]: continue
            e0, e1 = near(l[0]), near(l[-1])
            if min(e0, e1) > 120: continue
            rng = one(*l[0] * 10); end, prev = (l[-1], l[-2]) if e1 > e0 else (l[0], l[1]); mouth = l[0] if e1 > e0 else l[-1]; w = end - prev; w /= max(np.hypot(*w), .1)
            if min(e0, e1) < 9:
                q = road.query(mouth)[1] + a
                if rs[q] and a + 3 < q < b - 3:
                    sd = np.sign((mouth - L2[q]) @ RT[q]) or 1
                    if rng.random() < .8: g = q + (2 if rng.random() < .5 else -2); p = L2[g] + RT[g] * sd * (hw[g] + .85); clear(p, 1.5) and (put('road_postbox', p, math.atan2(sd * RT[g, 0], sd * RT[g, 1])), taken.append(tuple(p)))
            if rng.random() < .62:
                p = end - w * 3
                if near(p) > 10 and free(p, 5): put(pickcar(rng), p, math.atan2(-w[0], -w[1])); parked.append(tuple(p)); lotcars += 1
                if rng.random() < .06: g = end + np.array([-w[1], w[0]]) * 3.4; near(g) > 9 and clear(g, 3) and put('road_hoop', g, math.atan2(w[0], w[1]))
        if K > 1:  # Most farms and houses out here have no drive on the map: a letterbox at the road, and a car where the pictures show gravel or concrete by the house.
            for j in np.flatnonzero((BC[:, 0] > X0 + 30) & (BC[:, 0] < X1 - 30) & (BC[:, 1] > Z0 + 30) & (BC[:, 1] < Z1 - 30)):
                g, t, id_ = B[j]; e = near(BC[j])
                if e > 130 or not 70 < g.area < 420 or t.get('amenity') or t.get('shop') or t.get('building') in ('church', 'industrial', 'warehouse', 'commercial', 'retail', 'barn', 'shed', 'farm_auxiliary'): continue
                rng = one(id_, 3); q = road.query(BC[j])[1] + a
                if a + 5 < q < b - 5 and rs[q] and rng.random() < .75: sd = 1 if (BC[j] - L2[q]) @ RT[q] > 0 else -1; s_ = q + int(rng.integers(-3, 4)); p = L2[s_] + RT[s_] * sd * (hw[s_] + .85); clear(p, 9) and (put('road_postbox', p, math.atan2(sd * RT[s_, 0], sd * RT[s_, 1])), taken.append(tuple(p)))
                a_ = rng.uniform(0, 6.28, 60); r_ = np.sqrt(g.area) * .5 + rng.uniform(2.5, 14, 60); c_ = BC[j] + np.stack([np.cos(a_), np.sin(a_)], 1) * r_[:, None]; hard = np.maximum(at(G['pave'], *c_.T), at(G['dirt'], *c_.T)); n_ = 0
                for i_ in np.argsort(-hard):
                    if hard[i_] < .52 or n_ >= 2 or (n_ == 1 and rng.random() < .5): break
                    p = c_[i_]
                    if near(p) > 9 and g.distance(Point(p)) > 1.8 and free(p, 4.2) and at(G['canopy'], *p)[0] < 6: w = BC[j] - p; w /= max(np.hypot(*w), .1); w = w if rng.random() < .6 else np.array([-w[1], w[0]]); put(pickcar(rng), p, math.atan2(-w[0], -w[1])); parked.append(tuple(p)); lotcars += 1; n_ += 1
        for g, t in lots:
            c = np.array(g.centroid.coords[0])
            if not inbox(c[None], 40)[0] or near(c) > 200 or g.area < 140 or (K == 0 and near(c) < 75 and .04 < mi[road.query(c)[1] + a] < .34): continue
            rect = np.array(g.minimum_rotated_rectangle.exterior.coords)[:4]; u, v = rect[1] - rect[0], rect[2] - rect[1]; (u, v) = (u, v) if np.hypot(*u) > np.hypot(*v) else (v, u); Lu, Lv = np.hypot(*u), np.hypot(*v); u, v = u / Lu, v / Lv; c0 = rect.mean(0); inn = g.buffer(-1.7); rng = one(*c * 10); busy = rng.uniform(.10, .5); church = any(np.hypot(*(BC[j] - c)) < 90 and B[j][1].get('amenity') == 'place_of_worship' for j in np.flatnonzero(np.hypot(*(BC - c).T) < 90)); busy = .55 if church else busy
            for r in [r + o for r in np.arange(-Lv / 2 + 2.9, Lv / 2 - 2, 16.8) for o in (0, 11.0) if r + o < Lv / 2 - 2]:
                for s in np.arange(-Lu / 2 + 2, Lu / 2 - 1.6, 2.75):
                    p = c0 + u * s + v * r
                    if rng.random() < busy and inn.contains(Point(p)) and near(p) > 10: w = v * (1 if rng.random() < .6 else -1); put(pickcar(rng), p, math.atan2(-w[0], -w[1])); parked.append(tuple(p)); lotcars += 1
        # Round bales on some of the hayfields.
        if K not in (0, 1, 2, WINDOWS):
            for q in steps(a, b, 110, 30):
                rng = one(q, 5); sd = 1 if rng.random() < .5 else -1
                if q <= a + 2 or q >= b - 2 or rng.random() > .30: continue
                c = L2[q] + RT[q] * sd * rng.uniform(45, 90)
                for j in range(int(rng.integers(4, 11))):
                    p = c + rng.normal(0, 26, 2)
                    if inbox(p[None], 20)[0] and near(p) > 24 and at(G['wood'], *p)[0] < .12 and at(G['pave'], *p)[0] < .3 and at(G['water'], *p)[0] < .3 and at(G['lawn'], *p)[0] < .5: put('road_bale', p, rng.uniform(0, 6.28))
        T_ = np.array(things, np.float32); tp = np.stack([T_[:, 1] + O[0], T_[:, 3] + O[1]], 1); d, k = road.query(tp); car = np.isin(T_[:, 0], [KI['road_' + c] for c in CARS]); bad = ~car & (d < hw[k + a] + .3); q_ = RIDE.query(tp)[0]; bad |= (q_ < 2.6) & (d > 6) | ~car & (q_ < 1.2); T_ = T_[~bad]
        if parked: dd = cKDTree(np.array(parked)).query(np.stack([x, z], 1))[0]; trees = trees[dd > 2.6]
        # Race day, in a part of its own: what is put up, and who stands there.
        class W: pass
        w_ = W(); w_.__dict__.update(K=K, a=a, b=b, O=O, KI=KI, hat=hat, at=at, G=G, road=road, clear=clear, taken=taken, inbox=inbox, sides=SIDES, rail=rail, signals=cl, ride=(np.stack([_r[k] for k in 'xyz'], 1), _r['tag'], RIDE), inside=inbox); RC, FN, cut_ = race(w_)
        if len(cut_): dd = cKDTree(cut_).query(np.stack([trees['p'][:, 0] + O[0], trees['p'][:, 2] + O[1]], 1))[0]; trees = trees[dd > 2.2]
        trees = trees[RIDE.query(np.stack([trees['p'][:, 0] + O[0], trees['p'][:, 2] + O[1]], 1))[0] > 1.7]; ts = np.lexsort((trees['p'][:, 0] // 64, trees['p'][:, 2] // 64)); trees = trees[ts]
        walks = []
        def keep(p):
            if len(p) > 14: walks.append(np.stack([p[:, 0] - O[0], hat(*p.T), p[:, 1] - O[1]], 1))
        for l in foot:
            if near(l).min() > 90: continue
            s = np.r_[0, np.cumsum(np.hypot(*np.diff(l, axis=0).T))]
            if s[-1] < 45: continue
            q = np.arange(0, s[-1], 3.); p = np.stack([np.interp(q, s, l[:, 0]), np.interp(q, s, l[:, 1])], 1); e, k = road.query(p)
            if inbox(p, 10).all() and (e > hw[k + a] + .8).all() and (at(G['water'], *p.T) < .45).all(): keep(p)
        for sd in (1, -1):
            run = []
            for q in range(a + 3, b - 3):
                ok = rs[q] == 0 and not R['bridge'][q]; ok and run.append(L2[q] + RT[q] * sd * (hw[q] + 1.75))
                if (not ok or q == b - 4 or len(run) > 90) and run: p = np.array(run); s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; k = np.arange(0, s[-1], 3.); keep(np.stack([np.interp(k, s, p[:, 0]), np.interp(k, s, p[:, 1])], 1)) if len(p) > 1 else None; run = []
        # Water, near and far.
        wv, wi, nv = [], [], 0; look = box(O[0] - 6000, O[1] - 6000, O[0] + 6000, O[1] + 6000)
        for g, lv in [(river.buffer(4).simplify(1.).intersection(look), LEVEL)] + [(g.buffer(.8).simplify(.2), lv) for g, lv in pickle.load(open(f'ponds{K}.pkl', 'rb'))]:
            for q in getattr(g, 'geoms', [g]):
                if q.geom_type == 'Polygon' and q.area > 50: v, t = cutup(q); wv.append(np.stack([v[:, 0] - O[0], np.full(len(v), lv), v[:, 1] - O[1]], 1)); wi.append(t.ravel() + nv); nv += len(v)
        if not wv: wv, wi = [np.zeros((3, 3))], [np.array([0, 1, 2])]
        wv, wi = np.concatenate(wv).astype(np.float32), np.concatenate(wi).astype('<u4')
        fx, fz = np.meshgrid(np.arange(-6000, 6001, 10.) + O[0], np.arange(-6000, 6001, 10.) + O[1]); far = dem(fx, fz); im = Image.new('L', (1201, 1201)); dr = ImageDraw.Draw(im); [dr.polygon([((u - O[0] + 6000) / 10, (v - O[1] + 6000) / 10) for u, v in q.exterior.coords], fill=1) for q in getattr(river, 'geoms', [river])]; wet = np.asarray(im) > 0; far = np.where(wet, LEVEL - .5 - np.minimum(edt(wet) * 1.5, 7), np.where(binary_dilation(wet, iterations=2), np.maximum(far, LEVEL + .4), far))
        f2 = u16((H[::2, ::2] + H[1::2, ::2] + H[::2, 1::2] + H[1::2, 1::2]) / 4); cn = np.clip(G['canopy'], 0, 36); cn = cn[:cn.shape[0] // 4 * 4, :cn.shape[1] // 4 * 4].reshape(cn.shape[0] // 4, 4, cn.shape[1] // 4, 4); cn = np.round((cn.max((1, 3)) * .4 + cn.mean((1, 3)) * .6) * 7).astype(np.uint8)
        e = np.arange(2 * n - 1) / 2; ln = np.stack([np.interp(e, np.arange(n), v[a:b + 1]) for v in (rx, ry, rz)], 1); rx_, rz_ = np.meshgrid((np.arange(512) + .5) * 64 - 16384 + O[0], (np.arange(512) + .5) * 64 - 16384 + O[1]); rim = dem(rx_, rz_); ln = np.round((ln - [O[0], 0, O[1]]) * 100).astype('<i4'); WD_ = wide(O); fw = np.round(WD_[::4, ::4, 3] * 255).astype(np.uint8)
        ch = dict(line=ln, canopy=cn, ground=packed(f2), far=packed(u16(far)), trees=np.concatenate([np.frombuffer(trees.tobytes(), np.uint8).reshape(-1, 16)[:, k] for k in range(16)]) if len(trees) else np.zeros(0, np.uint8), blocks=T['v'], blockIndex=T['i'].astype('<u4'), kerb=kerb, paint=paint, things=T_, race=RC, fans=FN, farWood=fw, rim=packed(u16(rim)), water=wv, waterIndex=wi, circuit=np.zeros((0, 3), np.float32), walks=np.concatenate(walks).astype(np.float32) if walks else np.zeros((0, 3), np.float32), roofs=np.round(np.clip(T['roofs'], 0, 600) * 100).astype('<u2')); hd, blob, o = {}, [], 0
        for k, A in ch.items(): B_ = np.ascontiguousarray(A).tobytes(); c = zlib.compress(B_, 9)[2:-4]; hd[k] = dict(at=o, size=len(c), full=len(B_)); blob.append(c); o += len(c)
        meta = dict(chunks=hd, box=[X0 - int(O[0]), Z0 - int(O[1]), X1 - int(O[0]), Z1 - int(O[1])], groundSize=[f2.shape[1], f2.shape[0]], farSize=1201, farHalf=6005, roofSize=960, roofCell=6, canopySize=[cn.shape[1], cn.shape[0]], canopyCell=4, roadPoints=n, walkLengths=[len(w) for w in walks], crossings=[int(q - a) for q in cr], thingKinds=KINDS, origin=[int(O[0]), int(O[1])], heightStep=STEP, heightBase=LOW, highway=True, roadStart=a * 4., packed=True, waterLevel=LEVEL); hb = json.dumps(meta).encode(); open(f'{ROOT}/Assets/worlds/chattanooga-{K}.world', 'wb').write(b'SBW1' + struct.pack('<I', len(hb)) + hb + b''.join(blob)); size = o
        if '--no-textures' not in REST:
            half = lambda A: (A[::2, ::2] + A[1::2, ::2] + A[::2, 1::2] + A[1::2, 1::2]) / 4; size += tex(f'chattanooga_cover_{K}', np.dstack([G['pave'], G['walk'], G['water'], G['wood']])); size += tex(f'chattanooga_land_{K}', np.dstack([np.ones_like(half(G['lawn'])), half(G['lawn']), half(G['rock']), half(np.clip(.5 + (G['dirt'] - .5) * 2, 0, 1))])); size += tex(f'chattanooga_tint_{K}', np.dstack([G['tint'] / 2, np.ones(G['tint'].shape[:2])])); size += tex(f'chattanooga_wide_{K}', WD_)
        print(K, 'mi %.1f-%.1f' % (mi[a], mi[min(b, N - 1)]), 'trees', len(trees), 'things', len(T_), 'race', len(RC), 'fans', len(FN), 'signals', len(cl), 'cars', lotcars, 'walks', len(walks), 'crosswalks', len(cr), 'file %.1f MB, all %.1f' % (o / 1e6, size / 1e6), {k: round(v['size'] / 1e6, 1) for k, v in hd.items() if v['size'] > 2e5}, flush=True)
