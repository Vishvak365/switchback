"""Everything built along the 9W road: houses with their real footprints and measured heights, the George Washington and Mario Cuomo bridges, guard rails, parapets, utility wires.
Usage: town.py data_dir [stretch ...] -> t<k>.npz. Positions are metres from the stretch's own origin."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import math, json, glob, re, pickle, numpy as np, mapbox_earcut as ear
from ground import *
from shapely.geometry import Polygon, MultiPolygon, Point
from shapely.geometry.polygon import orient
from scipy.ndimage import percentile_filter
MASONRY, ROW, WHITE, GLASS, STONE, WALL, HOUSE, WIRE, STEEL, BRIDGE = 0, 1, 2, 3, 4, 5, 8, 9, 10, 11
def origin(a, b): i = slice(a, b + 1); return tuple(round((r[i].min() + r[i].max()) / 4) * 2 for r in (rx, rz))
DT = np.dtype([('p', '<f4', 3), ('uv', '<f4', 2), ('h', '<f2', 2), ('n', 'i1', 4), ('s', 'u1', 4)])
class Mesh:
    def __init__(s, o): s.V, s.I, s.nv, s.o = [], [], 0, np.array([o[0], 0, o[1]], float)
    def add(s, p, uv, h, n, st, tri):
        p = np.asarray(p, float) - s.o; a = np.zeros(len(p), DT); a['p'] = p; a['uv'] = uv; a['h'] = h; n = np.broadcast_to(n, (len(p), 3)); a['n'][:, :3] = np.round(np.asarray(n) * 127); a['s'] = st; s.V.append(a); s.I.append(np.asarray(tri, np.uint32).ravel() + s.nv); s.nv += len(p)
    def quads(s, q, uv, h, st):
        """q: n x 4 x 3 corners, in order round each face; lit from both sides by the shader."""
        q = np.asarray(q, float); n = np.cross(q[:, 1] - q[:, 0], q[:, 3] - q[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); m = len(q); s.add(q.reshape(-1, 3), np.asarray(uv, float).reshape(-1, 2), h, np.repeat(n, 4, 0), st, np.arange(m)[:, None] * 4 + [0, 1, 2, 0, 2, 3])
    def walls(s, co, y0, y1, base, H, st):
        a, b = co[:-1], co[1:]; L = np.linalg.norm(b - a, axis=1); k = L > .05; a, b, L = a[k], b[k], L[k]; m = len(a)
        if not m: return
        q = np.zeros((m, 4, 3)); q[:, 0, [0, 2]] = q[:, 3, [0, 2]] = a; q[:, 1, [0, 2]] = q[:, 2, [0, 2]] = b; q[:, :2, 1] = y0; q[:, 2:, 1] = y1; uv = np.zeros((m, 4, 2)); uv[:, 1, 0] = uv[:, 2, 0] = L; uv[:, :, 1] = q[:, :, 1] - base; h = np.zeros((m * 4, 2)); h[:, 0] = H; h[:, 1] = np.repeat(L, 4); n = np.stack([(b - a)[:, 1] / L, np.zeros(m), -(b - a)[:, 0] / L], 1); s.add(q.reshape(-1, 3), uv.reshape(-1, 2), h, np.repeat(n, 4, 0), st, np.arange(m)[:, None] * 4 + [0, 1, 2, 0, 2, 3])
    def tris(s, t, st):
        t = np.asarray(t, float); n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); L = np.linalg.norm(n, axis=1); k = L > 1e-4; t, n = t[k], n[k] / L[k][:, None]; f = n[:, 1] < 0; n[f] *= -1
        if len(t): s.add(t.reshape(-1, 3), t.reshape(-1, 3)[:, [0, 2]], [0, 0], np.repeat(n, 3, 0), st, np.arange(len(t) * 3))
    def flat(s, q, y, st):
        v, t = cutup(q); s.tris(np.stack([v[:, 0], np.full(len(v), y), v[:, 1]], 1)[t], st)
    def beam(s, a, b, w, d, st, up=(0, 1, 0)):
        """A square bar from a to b."""
        a, b = np.asarray(a, float), np.asarray(b, float); t = b - a; L = np.linalg.norm(t); t = t / max(L, 1e-6); u = np.asarray(up, float); u = u - t * u.dot(t); u = u if np.linalg.norm(u) > .05 else np.array([1., 0, 0]) - t * t[0]; u /= np.linalg.norm(u); r = np.cross(t, u); c = [r * w / 2 * i + u * d / 2 * j for i, j in ((1, 1), (-1, 1), (-1, -1), (1, -1))]; q = [[a + c[i], b + c[i], b + c[(i + 1) % 4], a + c[(i + 1) % 4]] for i in range(4)]; s.quads(q, [[(0, 0), (L, 0), (L, w), (0, w)]] * 4, [0, 0], st)
def cutup(q):
    rs = [np.array(r.coords)[:-1] for r in [q.exterior, *q.interiors]]; v = np.concatenate(rs); return v, ear.triangulate_float64(v, np.cumsum([len(r) for r in rs]).astype(np.uint32)).reshape(-1, 3)
def hipped(M, q, y, slope, st):
    """A roof that rises from every eave at the same slope: insets of the plan, one above the other."""
    lo, hi = 0., 30.
    for _ in range(12): m = (lo + hi) / 2; lo, hi = (m, hi) if not q.buffer(-m, join_style=2).is_empty else (lo, m)
    r = lo; n = max(int(math.ceil(r / 1.6)), 1); cur, d0 = q, 0.
    for i in range(n):
        d1 = r * (i + 1) / n * (.995 if i == n - 1 else 1); inn = q.buffer(-d1, join_style=2); ring = cur.difference(inn) if not inn.is_empty else cur
        for g in getattr(ring, 'geoms', [ring]):
            if g.geom_type != 'Polygon' or g.area < .02: continue
            v, t = cutup(g); d = np.array([q.exterior.distance(Point(p)) for p in v]); s_ = np.stack([v[:, 0], y + np.minimum(d, r) * slope, v[:, 1]], 1); M.tris(s_[t], st)
        cur, d0 = inn, d1
        if inn.is_empty: break
    return r * slope
def gabled(M, q, y, slope, st, wall, base, H):
    c = np.array(q.minimum_rotated_rectangle.exterior.coords)[:4]
    if np.hypot(*(c[1] - c[0])) < np.hypot(*(c[2] - c[1])): c = np.roll(c, -1, 0)
    a, b, cc, d = c; w = np.hypot(*(cc - b)) / 2; up = w * slope; u = (b - a) / np.hypot(*(b - a)); v = (d - a) / np.hypot(*(d - a)); o = .38; m0, m1 = (a + d) / 2, (b + cc) / 2; at = lambda p, h: (p[0], y + h, p[1]); e0, e1 = m0 - u * o, m1 + u * o
    M.quads([[at(a - u * o - v * o, -o * slope), at(b + u * o - v * o, -o * slope), at(e1, up), at(e0, up)], [at(d - u * o + v * o, -o * slope), at(cc + u * o + v * o, -o * slope), at(e1, up), at(e0, up)]], [[(0, 0), (9, 0), (9, 5), (0, 5)]] * 2, [0, 0], st)
    for p, r_, m, n in ((a, d, m0, -u), (b, cc, m1, u)): L = 2 * w; M.add([at(p, -.02), at(r_, -.02), at(m, up)], [(0, y - base), (L, y - base), (L / 2, y - base + up)], [H + up, L], (n[0], 0, n[1]), wall, [0, 1, 2])
    return up
def num(s, d=None): m = re.match(r"\s*([\d.]+)", str(s or '')); return float(m.group(1)) if m else d
RELS = {e['id']: e for f in ('rels',) for e in json.load(open(f + '.json'))['elements'] if 'building' in e.get('tags', {})}
B = [(Polygon(line(e)).buffer(0), e['tags'], e['id']) for e in COVER.values() if 'building' in e['tags'] and len(e['geometry']) > 3]
for e in RELS.values():
    for m in e['members']:
        if m.get('role') == 'outer' and len(m.get('geometry') or []) > 3: B.append((Polygon(line(m)).buffer(0), e['tags'], e['id']))
B = [(max(getattr(g, 'geoms', [g]), key=lambda q: q.area), t, i) for g, t, i in B if g.area > 14]; BC = np.array([g.centroid.coords[0] for g, _, _ in B]); BD = road.query(BC)[0]; print('buildings', len(B), 'within 420 m', (BD < 420).sum())
L2 = np.stack([rx, rz], 1); TN = np.gradient(L2, axis=0); TN /= np.hypot(*TN.T)[:, None]; RT = np.stack([-TN[:, 1], TN[:, 0]], 1)  # Right of travel, away from Fort Lee.
def axis_of(name):
    ls = [line(e) for e in WAYS.values() if name in e['tags'].get('name', '') and 'Upper' in e['tags']['name'] and e['tags']['highway'] == 'motorway']; P = np.concatenate(ls); c = P.mean(0); d = np.linalg.svd(P - c, full_matrices=False)[2][0]; d = d if d[0] > 0 else -d; s = (P - c) @ d; return c, d, s.min(), s.max(), len(ls)
def washington(M):
    """The George Washington Bridge: two lattice towers 184 m high, 1067 m apart, and their four cables."""
    c, d, *_ = axis_of('George Washington Bridge'); from shapely.geometry import LineString; cut_ = LineString([c - d * 3000, c + d * 3000]).intersection(river); cut_ = max(getattr(cut_, 'geoms', [cut_]), key=lambda g: g.length); s = sorted((np.array(p) - c) @ d for p in cut_.coords); s0 = s[0] + 25; mid = s0 + 533; r = np.array([-d[1], d[0]]); S = [BRIDGE, 40, 0, 0]
    at = lambda s_, x, y: np.array([*(c + d * s_ + r * x), y])[[0, 2, 1]]
    deck = lambda s_: 66 - 5 * ((s_ - mid) / 533) ** 2 * .6
    for y0, w, h in ((0, 36, 3.2), (-9, 33, 1.6)):
        q = np.linspace(s0 - 480, s0 + 1067 + 420, 60)
        for a, b in zip(q[:-1], q[1:]): M.beam(at(a, 0, deck(a) + y0), at(b, 0, deck(b) + y0), w, h, S)
    for a in np.arange(s0 - 180, s0 + 1067 + 190, 18.):
        for x in (-17, 17): b = a + 18; M.beam(at(a, x, deck(a) - 1), at(b, x, deck(b) - 8.5), .7, .7, S); M.beam(at(b, x, deck(b) - 1), at(b, x, deck(b) - 8.5), .7, .7, S)
    for T in (s0, s0 + 1067):
        H = 181.; lv = np.r_[np.linspace(4, 60, 5), np.linspace(74, H, 9)]
        for side in (-1, 1):
            for leg in ((12.5, 23.5),):
                f = lambda y: 1 - .10 * y / H; cs = [(sx, sy) for sx in (-8.5, 8.5) for sy in leg]
                for sx, sy in cs: M.beam(at(T + sx, side * sy, 2), at(T + sx * f(H), side * sy * f(H) + side * .8, H), 2.4, 2.4, S)
                for y0, y1 in zip(lv[:-1], lv[1:]):
                    k0, k1 = f(y0), f(y1)
                    for (a, b) in ((cs[0], cs[1]), (cs[2], cs[3]), (cs[0], cs[2]), (cs[1], cs[3])):
                        P_ = lambda q_, y, k: at(T + q_[0] * k, side * q_[1] * k, y); M.beam(P_(a, y0, k0), P_(b, y1, k1), 1.1, 1.1, S); M.beam(P_(b, y0, k0), P_(a, y1, k1), 1.1, 1.1, S); M.beam(P_(a, y1, k1), P_(b, y1, k1), 1.3, 1.3, S)
        for y, th in ((H - 4, 9), (deck(T) - 4, 10)):  # The arches over and under the road.
            for sx in (-8, 8):
                M.beam(at(T + sx, -13, y), at(T + sx, 13, y), 1.6, th, S); an = np.linspace(0, math.pi, 13); p = [at(T + sx, -math.cos(t) * 12.2, y - th / 2 - 12 + math.sin(t) * 12) for t in an]; [M.beam(p[i], p[i + 1], 1.4, 1.8, S) for i in range(12)]
        M.beam(at(T, -26, 3), at(T, 26, 3), 28, 9, [BRIDGE, 200, 0, 0])
    for x in (-18.2, -16.2, 16.2, 18.2):
        k = lambda s_: 184 - (184 - deck(mid) - 3) * (1 - ((s_ - mid) / 533) ** 2) if abs(s_ - mid) <= 533.1 else 184 - (184 - 66) * (abs(s_ - mid) - 533) / 200
        q = np.r_[np.linspace(s0 - 198, s0, 6)[:-1], np.linspace(s0, s0 + 1067, 41), np.linspace(s0 + 1067, s0 + 1265, 6)[1:]]; [M.beam(at(a, x, k(a)), at(b, x, k(b)), .95, .95, S) for a, b in zip(q[:-1], q[1:])]
        if abs(x) > 17: [M.beam(at(a, x, k(a)), at(a, x, deck(a)), .22, .22, S) for a in np.arange(s0 + 18, s0 + 1060, 18.3)]
def cuomo(M):
    """The Governor Mario M. Cuomo Bridge: two decks, piers every 107 m, and eight towers that lean outwards."""
    decks = []
    for w in (804529723, 549576862):
        g = line(WAYS[w]); g = g if g[0, 0] < g[-1, 0] else g[::-1]; s_ = np.r_[0, np.cumsum(np.hypot(*np.diff(g, axis=0).T))]; q = np.arange(0, s_[-1], 12.); decks.append(np.stack([np.interp(q, s_, g[:, k]) for k in (0, 1)], 1))
    mid = decks[0][int(len(decks[0]) * .655)]; W = 27.; far = np.hypot(*(decks[0][len(decks[0]) // 2] - decks[1][len(decks[1]) // 2])); print('Cuomo bridge decks', [len(q) * 12 for q in decks], 'apart', round(far))
    for D in decks:
        t = np.gradient(D, axis=0); t /= np.hypot(*t.T)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], 1); n = len(D); m = np.hypot(*(D - mid).T).argmin(); y = np.interp(np.arange(n), [0, 12, 60, m - 75, m, m + 60, n - 1], [13, 13.5, 18, 36, 46, 38, 30]); at = lambda i, x, h: np.array([D[i, 0] + r[i, 0] * x, h, D[i, 1] + r[i, 1] * x]); C = lambda k: [BRIDGE, k, 0, 0]
        for i in range(0, n - 1, 4):
            k = min(i + 4, n - 1); M.beam(at(i, 0, y[i] - .6), at(k, 0, y[k] - .6), W, 1.0, C(200)); [M.beam(at(i, o, y[i] - 3), at(k, o, y[k] - 3), .9, 3.6, C(90)) for o in (-9.5, -3.2, 3.2, 9.5)]; [M.beam(at(i, o, y[i] + .45), at(k, o, y[k] + .45), .4, 1.1, C(200)) for o in (-W / 2, W / 2)]
        for i in range(5, n - 2, 9):
            if abs(i - m) < 13: continue
            h = y[i] - 4.8; along = (t[i, 0], 0, t[i, 1]); M.beam(at(i, -12, h - 1.4), at(i, 12, h - 1.4), 3.6, 2.8, C(200)); [M.beam(at(i, o, -3), at(i, o, h - 2), 3.4, 3.4, C(200), up=along) for o in (-7, 7)]
        for T in (m - 15, m + 15):
            h = y[T]; along = (t[T, 0], 0, t[T, 1])
            for o in (-1, 1):
                M.beam(at(T, o * 14.5, -3), at(T, o * 21.5, 128), 4.4, 5.6, C(220), up=along)
                for k in range(1, 13):
                    for sg in (-1, 1): yy = 62 + k * 5.0; e = T + sg * k; M.beam(at(T, o * (14.5 + 7 * (yy + 3) / 131), yy), at(e, o * 14, y[e] + .6), .30, .30, C(250))
            M.beam(at(T, -15.5, h - 6), at(T, 15.5, h - 6), 4.5, 4, C(220))
def armstrong(M, y, p):
    """Armstrong's tower at Alpine, 1938, where FM radio began: a lattice mast 130 m high with three long arms."""
    S = [STEEL, 0, 0, 0]; H = 121.; f = lambda h: 7.0 - 4.6 * min(h / 80, 1) ** .8; at = lambda h, i, j: np.array([p[0] + i * f(h), y + h, p[1] + j * f(h)]); lv = np.r_[np.linspace(0, 80, 10), np.linspace(80, H, 9)[1:]]; C = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
    for a, b in zip(lv[:-1], lv[1:]):
        for k in range(4): c, d = C[k], C[(k + 1) % 4]; M.beam(at(a, *c), at(b, *c), .42, .42, S); M.beam(at(a, *c), at(b, *d), .2, .2, S); M.beam(at(a, *d), at(b, *c), .2, .2, S); M.beam(at(b, *c), at(b, *d), .2, .2, S)
    for h in (84., 101., 118.):
        for j in (-1, 1):
            for dy in (0, 3.4): M.beam([p[0] - 23, y + h + dy * .3, p[1] + j * 2.0], [p[0] + 23, y + h + dy * .3, p[1] + j * 2.0], .32, .32, S) if dy == 0 else M.beam([p[0] - 18, y + h + dy, p[1] + j * 2.0], [p[0] + 18, y + h + dy, p[1] + j * 2.0], .3, .3, S)
            for q in np.arange(-21, 21, 3.): M.beam([p[0] + q, y + h, p[1] + j * 2.0], [p[0] + q + 1.5, y + h + 3.2, p[1] + j * 2.0], .14, .14, S); M.beam([p[0] + q + 1.5, y + h + 3.2, p[1] + j * 2.0], [p[0] + q + 3, y + h, p[1] + j * 2.0], .14, .14, S)
        for q in np.arange(-22, 23, 5.5): M.beam([p[0] + q, y + h, p[1] - 2], [p[0] + q, y + h, p[1] + 2], .14, .14, S)
def overpasses(M, a, b, near):
    """Every bridge that crosses over the road, at the height the laser found it."""
    from shapely.geometry import LineString; own = LineString(L2[a:b + 1]); n = 0; ids = set(json.load(open('path.json'))['out'][1])
    for e in WAYS.values():
        t = e['tags']
        if t.get('bridge') in (None, 'no') or e['id'] in ids or e['id'] in (804529723, 549576862): continue
        g = line(e); q = LineString(g)
        if not q.crosses(own): continue
        x = q.intersection(own); x = getattr(x, 'geoms', [x])[0]; i = road.query([x.x, x.y])[1]; u = TN[i]; c_ = np.array([x.x, x.y]); s_ = np.r_[0, np.cumsum(np.hypot(*np.diff(g, axis=0).T))]; k = np.arange(0, s_[-1] + .1, max(s_[-1] / max(round(s_[-1] / 6), 1), 1)); P = np.stack([np.interp(k, s_, g[:, z]) for z in (0, 1)], 1); d = P[-1] - P[0]; d /= np.hypot(*d)
        if abs(d @ u) > .9: continue
        o = near[near[:, 3] == 17]; o = o[(np.hypot(o[:, 0] - c_[0], o[:, 1] - c_[1]) < 9)]; h = float(np.median(o[:, 2])) if len(o) > 20 else ry[i] + 5.6
        if h < ry[i] + 3.4: h = ry[i] + 5.6
        hw_ = t['highway']; W = 3.2 if hw_ in ('footway', 'cycleway', 'path', 'steps') else float(t['lanes']) * 3.7 + 3.5 if t.get('lanes', '').isdigit() else WIDE.get(hw_, 8) + 1.5; n += 1; print('   bridge over', R['names'][i], round(i * 4 / 1000, 2), 'km', t.get('name'), hw_, 'clear', round(h - ry[i], 1), 'width', W); C = lambda k: [BRIDGE, k, 0, 0]
        for A, B_ in zip(P[:-1], P[1:]):
            v = B_ - A; v = v / np.hypot(*v); r = np.array([-v[1], v[0]]); f = lambda p, x, y: np.array([p[0] + r[0] * x, y, p[1] + r[1] * x]); M.beam(f(A, 0, h - .45), f(B_, 0, h - .45), W, .5, C(200)); [M.beam(f(A, x, h - 1.0), f(B_, x, h - 1.0), .35, 1.0, C(60)) for x in np.linspace(-W / 2 + .5, W / 2 - .5, 2 if W < 5 else 5)]; [M.beam(f(A, x, h + .35), f(B_, x, h + .35), .3, 1.1, C(200)) for x in (-W / 2, W / 2)]
        for e_ in (P[0], P[-1]):
            dd, kk = road.query(e_)
            if dd < rw[kk] / 2 + 2.2 + W * .5 * abs(np.array([-d[1], d[0]]) @ RT[kk]): continue
            r = np.array([-d[1], d[0]]); M.beam(np.array([e_[0] - r[0] * W / 2, h - 4.2, e_[1] - r[1] * W / 2]), np.array([e_[0] + r[0] * W / 2, h - 4.2, e_[1] + r[1] * W / 2]), 1.2, 7.4, C(200))
    print('  bridges over the road', n)
if __name__ == '__main__':
    NEAR = np.load('near.npy'); tiles = [(f, *(lambda a: (a[:, 0].min(), a[:, 0].max(), a[:, 1].min(), a[:, 1].max()))(np.load(f, mmap_mode='r')[:, :2])) for d in ('NY_SE4', 'USGS_L') for f in glob.glob(d + '/*.npy') if os.path.getsize(f) > 200]
    for K in ([int(v) for v in sys.argv[2:]] or range(STRETCHES)):
        G = np.load(f'g{K}.npz'); X0, X1, Z0, Z1 = [int(v) for v in G['box']]; H = G['H']; a, b = [int(v) for v in G['span']]; O = origin(a, b); M = Mesh(O); NX, NZ = X1 - X0, Z1 - Z0
        def hat(x, z): x, z = np.atleast_1d(x), np.atleast_1d(z); i = (x > X0 + 2) & (x < X1 - 2) & (z > Z0 + 2) & (z < Z1 - 2); return np.where(i, map_coordinates(H, [z - Z0 - .5, x - X0 - .5], order=1, mode='nearest'), dem(x, z))
        inside = (BC[:, 0] > X0 + 8) & (BC[:, 0] < X1 - 8) & (BC[:, 1] > Z0 + 8) & (BC[:, 1] < Z1 - 8); lab = Image.new('I', (NX, NZ)); d = ImageDraw.Draw(lab); pick = np.flatnonzero(inside)
        for i in pick: d.polygon([(x - X0, z - Z0) for x, z in B[i][0].exterior.coords], fill=int(i) + 1)
        lab = np.asarray(lab); hs = {}; acc = []
        for f, x0, x1, z0, z1 in tiles:
            if x1 < X0 or x0 > X1 or z1 < Z0 or z0 > Z1: continue
            p = np.load(f); p = p[(p[:, 0] > X0) & (p[:, 0] < X1 - .01) & (p[:, 1] > Z0) & (p[:, 1] < Z1 - .01) & (p[:, 3] != 2)]; j, i = (p[:, 1] - Z0).astype(int), (p[:, 0] - X0).astype(int); l = lab[j, i]; k = l > 0; acc.append(np.stack([l[k], p[k, 2] - H[j[k], i[k]]], 1))
        acc = np.concatenate(acc); acc = acc[(acc[:, 1] > 1.5) & (acc[:, 1] < 130)]; acc = acc[acc[:, 0].argsort(kind='stable')]; u, s0 = np.unique(acc[:, 0], return_index=True); s1 = np.r_[s0[1:], len(acc)]
        for l, i, j in zip(u, s0, s1):
            if j - i > 5: hs[int(l) - 1] = (float(np.percentile(acc[i:j, 1], 25)), float(np.percentile(acc[i:j, 1], 88)))
        kinds = np.zeros(4, int); roofs = np.zeros((960, 960), np.float32); reach = 420 if K else 340
        for i in np.flatnonzero((inside & (BD < reach)) | (np.hypot(*(BC - O).T) < 4300)):
            g, t, id_ = B[i]; rng = np.random.default_rng(id_); near = inside[i] and BD[i] < reach; h_ = num(t.get('height')) or (num(t.get('building:levels'), 0) * 3.2) or None; m = hs.get(int(i)); h = m[1] if m else h_ or (6.5 if g.area < 400 else 5.)
            if h_ and not m: h = h_
            if not near and h < (21 if BD[i] < 1600 else 34): continue
            if near and h < 2.2: continue
            if h > 45 and np.hypot(*(BC[i] - [(-73.9229 - LO0) * MX, -(40.9608 - LA0) * MY])) < 90: armstrong(M, float(hat(*BC[i])[0]), BC[i]); print('  Armstrong tower', round(h)); continue
            g = orient(g.simplify(.25 if near else 1.), 1.)
            if g.geom_type != 'Polygon' or g.area < 14: continue
            co = np.array(g.exterior.coords); y = float(np.percentile(hat(*co.T), 20)); low = float(hat(*co.T).min()); area = g.area; seed = int(rng.integers(256)); kind = t.get('building', 'yes'); st = None; d_ = BD[i]; ri = road.query(BC[i])[1]; town = rs[ri] == 0
            if kind in ('church', 'cathedral', 'chapel') or t.get('amenity') == 'place_of_worship': st = STONE
            elif h > 23: st = GLASS if rng.random() < .28 else WHITE if rng.random() < .7 else MASONRY
            elif area > 430 or kind in ('retail', 'commercial', 'office', 'industrial', 'warehouse', 'school', 'college', 'university', 'apartments', 'hospital'): st = ROW if town and d_ < 22 and area < 900 else GLASS if kind not in ('school', 'apartments') and rng.random() < .55 else MASONRY if h < 12 or kind == 'apartments' else WHITE
            elif d_ < rw[ri] / 2 + 11 and R['names'][ri] in ('Piermont Avenue', 'Burd Street', 'South Broadway', 'North Broadway') and h > 6.5 and (ri > 0) and rng.random() < (.75 if 27.9e3 / 4 < ri < 29.8e3 / 4 or 23.3e3 / 4 < ri < 24.2e3 / 4 else .1): st = ROW
            if st is None:
                rect = g.minimum_rotated_rectangle; full = area / max(rect.area, 1); c = np.array(rect.exterior.coords)[:4]; w = min(np.hypot(*(c[1] - c[0])), np.hypot(*(c[2] - c[1]))); sl = rng.uniform(.52, .85) if area > 60 else .5; rise = w / 2 * sl; eave = max(h - rise * .72, 2.4 if area < 60 else 3.0); s_ = [HOUSE, seed, 0, 0]; r_ = [HOUSE, seed, 0, 2]; M.walls(co, low - 1.2, y + eave, y, eave, s_); kinds[0] += 1
                if full > .90 and rng.random() < .8: gabled(M, g, y + eave, sl, r_, s_, y, eave)
                else: hipped(M, orient(g.buffer(.35, join_style=2), 1.), y + eave - .1, sl * .9, r_)
                if area > 70 and rng.random() < .7 and near: p = np.array(g.representative_point().coords[0]); hh = eave + rise * .8 + 1.0; bx = np.array([p + [i_ * .42, j_ * .3] for i_, j_ in ((1, 1), (-1, 1), (-1, -1), (1, -1), (1, 1))]); bx = np.array(orient(Polygon(bx), 1.).exterior.coords); M.walls(bx, y + eave, y + hh, y + eave, 0, [ROW, 20, 0, 3]); M.flat(Polygon(bx), y + hh, [WALL, 0, 0, 0])
                h = eave + rise * .6
            else:
                year = 60 if st == MASONRY else 130 if st == GLASS else 40; kinds[1 + (st == ROW)] += 1; M.walls(co, low - 1.2, y + h, y, h, [st, seed, year, 0])
                if st == STONE: hipped(M, orient(g.buffer(.3, join_style=2), 1.), y + h - .1, 1.0, [HOUSE, seed, 0, 2])
                else: M.flat(orient(g, 1.), y + h - .7, [st, seed, year, 1])
            if h > 5: q = ((co - O) + 2880) / 6; x0, z0 = np.floor(q.min(0)).astype(int); x1, z1 = np.ceil(q.max(0)).astype(int) + 1
            if h > 5 and min(x0, z0) >= 0 and max(x1, z1) <= 960: m_ = Image.new('L', (int(x1 - x0), int(z1 - z0))); ImageDraw.Draw(m_).polygon([tuple(v - [x0, z0]) for v in q], fill=1); w_ = np.asarray(m_) > 0; t_ = roofs[z0:z1, x0:x1]; t_[w_] = np.maximum(t_[w_], y + h)
        nb = M.nv
        # Guard rails where the ground falls away, and parapets on bridges.
        rails = 0; br = R['bridge']; idx = np.arange(max(a, 1), min(b, N - 2))
        for sd in (1, -1):
            e = L2 + RT * sd * (rw / 2 + .55)[:, None]; o6 = L2 + RT * sd * (rw / 2 + 6)[:, None]; drop = ry[idx] - hat(*o6[idx].T); P0 = map_coordinates(G['pave'], [e[idx, 1] - Z0 - .5, e[idx, 0] - X0 - .5], order=1, mode='nearest'); pv = map_coordinates(G['pave'], [o6[idx, 1] - Z0 - .5, o6[idx, 0] - X0 - .5], order=1, mode='nearest'); on = (drop > 1.5) & (pv < .56) & (rs[idx] != 0) & ~br[idx]; on = np.convolve(on, np.ones(9), 'same') > 3; on &= pv < .58; k = 0
            while k < len(on):
                if not on[k]: k += 1; continue
                j = k
                while j < len(on) and on[j]: j += 1
                if j - k > 6:
                    i = idx[k:j]; p = e[i]; y = ry[i] - rw[i] / 2 * .015 + .02; n = -RT[i] * sd; prof = [(.02, .47), (.075, .52), (.02, .58), (.02, .63), (.075, .69), (.02, .75)]; V_ = np.stack([np.stack([p[:, 0] + n[:, 0] * q0, y + q1, p[:, 1] + n[:, 1] * q0], 1) for q0, q1 in prof], 1); s_ = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; q = np.stack([V_[:-1, :-1], V_[1:, :-1], V_[1:, 1:], V_[:-1, 1:]], 2).reshape(-1, 4, 3); uv = np.zeros((len(q), 4, 2)); uv[:, :, 0] = np.repeat(s_[:-1], 5)[:, None]; M.quads(q, uv, [0, 0], [STEEL, 0, 0, 0]); rails += len(i) * 4
                    for q0 in range(0, len(i)): c = np.array([p[q0, 0] - n[q0, 0] * .09, 0, p[q0, 1] - n[q0, 1] * .09]); M.beam(c + [0, y[q0] - .8, 0], c + [0, y[q0] + .74, 0], .10, .15, [STEEL, 1, 0, 0], up=(n[q0, 0], 0, n[q0, 1]))
                k = j
            k = 0
            while k < len(idx):
                if not br[idx[k]]: k += 1; continue
                j = k
                while j < len(idx) and br[idx[j]]: j += 1
                i = np.arange(max(idx[k] - 3, a), min(idx[j - 1] + 4, b)); side = rs[i[0]] == 0; w0 = rw[i] / 2 + (2.7 if side else .5); p0 = L2[i] + RT[i] * sd * w0[:, None]; p1 = L2[i] + RT[i] * sd * (w0 + .4)[:, None]; y = ry[i]; f = lambda p, h: np.stack([p[:, 0], y + h, p[:, 1]], 1)
                for A_, B_ in ((f(p0, -1.6), f(p0, 1.05)), (f(p1, -1.6), f(p1, 1.05)), (f(p0, 1.05), f(p1, 1.05))): s_ = np.arange(len(i)) * 4.; M.quads(np.stack([A_[:-1], A_[1:], B_[1:], B_[:-1]], 1), np.stack([np.stack([s_[:-1], s_[1:], s_[1:], s_[:-1]], 1), np.tile([-1.6, -1.6, 1.05, 1.05], (len(i) - 1, 1))], 2), [1.05, 0], [BRIDGE, 200, 0, 0])
                k = j
        # Poles and the wires between them, along one side.
        poles = []; k = a + 8 + (-a) % 10
        while k < b - 4:
            for dk in range(0, 7):
                q = k + dk; sd = -1 if R['names'][q] not in ('River Road',) else 1; off = rw[q] / 2 + (1.0 if rs[q] == 0 else 2.6); w = L2[q] + RT[q] * sd * off; pv = map_coordinates(G['pave'], [[w[1] - Z0 - .5], [w[0] - X0 - .5]], order=1, mode='nearest')[0]
                if q < b - 4 and q > 80 and (pv < .53) and not br[q] and R['names'][q] != 'Park lane': poles.append((w[0], float(hat(*w)[0]) - .15, w[1], math.atan2(TN[q, 0], TN[q, 1]), q)); break
            k += 10
        for A_, B_ in zip(poles[:-1], poles[1:]):
            if B_[4] - A_[4] > 18: continue
            A0, B0 = np.array(A_[:3]), np.array(B_[:3]); n = np.array([B0[2] - A0[2], 0, -(B0[0] - A0[0])]); n /= np.linalg.norm(n)
            for off, y, sag, th in ((-1.1, 10.44, .9, .022), (.55, 10.44, .9, .022), (1.1, 10.44, .9, .022), (.17, 8.35, 1.0, .035), (.14, 7.0, .8, .075), (.14, 6.6, .85, .055)):
                t = np.linspace(0, 1, 9)[:, None]; p = A0 + (B0 - A0) * t + n * off + np.array([0, 1, 0]) * (y - 4 * sag * t * (1 - t)); m = len(p)
                for v in (np.array([0, 1., 0]), n): M.add(np.concatenate([p, p]), np.zeros((2 * m, 2)), [th / 2, 0], np.concatenate([np.repeat(-v[None], m, 0), np.repeat(v[None], m, 0)]), [WIRE, 0, 0, 0], [[(i, i + 1, i + m + 1), (i, i + m + 1, i + m)] for i in range(m - 1)])  # A line without width: the shader gives it as much as can be seen.
        overpasses(M, a, b, NEAR)
        if K <= 1: washington(M)
        if K >= 4: cuomo(M)
        V = np.concatenate(M.V); I = np.concatenate(M.I); np.savez(f't{K}.npz', v=V.view(np.uint8).reshape(-1, 32), i=I, roofs=roofs, poles=np.array([p[:4] for p in poles]), origin=O); print(K, 'houses, big, rows', kinds[:3], 'rail m', rails, 'poles', len(poles), 'vertices', len(V), 'triangles', len(I) // 3, round((V.nbytes + I.nbytes) / 1e6, 1), 'MB', flush=True)
