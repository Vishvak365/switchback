"""Everything built along the course: houses with their real footprints, heights and roof colours, churches, sheds, the bridges, railways, guard rails, fences, poles and wires.
Usage: town.py data_dir [window ...] -> t<k>.npz. Positions are metres from the window's own origin."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glob, pickle
from ground import *
from mesh import *
from shapely.geometry import LineString, MultiLineString
METAL = 13; POLE = np.load('poles.npz')['off']; OLGIATI = {'US 27'}
def origin(a, b): i = slice(a, b + 1); return tuple(round((r[i].min() + r[i].max()) / 4) * 2 for r in (rx, rz))
B = [(Polygon(line(e)).buffer(0), e['tags'], e['id']) for e in COVER.values() if 'building' in e['tags'] and len(e['geometry']) > 3]
for e in json.load(open('rels.json'))['elements']:
    if 'building' in e.get('tags', {}):
        for m in e['members']:
            if m.get('role') == 'outer' and len(m.get('geometry') or []) > 3: B.append((Polygon(line(m)).buffer(0), e['tags'], e['id']))
B = [(max(getattr(g, 'geoms', [g]), key=lambda q: q.area), t, i) for g, t, i in B if g.area > 14]; BC = np.array([g.centroid.coords[0] for g, _, _ in B]); print('buildings', len(B))
RAIL = [e for e in COVER.values() if e['tags'].get('railway') in ('rail', 'disused', 'funicular') and len(e['geometry']) > 1 and e['tags'].get('tunnel') in (None, 'no')]
def tone(rgb):
    """What a roof reflects, from its colour in the picture: lightness, and how much warmer than grey."""
    l = float(np.mean(rgb)); return float(np.clip(.72 * (l / 255) ** 3.3, .02, .70)), float(np.clip((rgb[0] - rgb[2]) / max(l, 30) * .9, -.35, .6))
def steeple(M, q, y, H, u, seed):
    """A square tower at the front of a church, with a pointed spire."""
    w = 1.5; r = np.array([-u[1], u[0]]); c = [q + u * i * w + r * j * w for i, j in ((1, 1), (-1, 1), (-1, -1), (1, -1), (1, 1))]; co = np.array(orient(Polygon(c), 1.).exterior.coords); top = y + H + 3.2; M.walls(co, y + 1, top, y, 0, [HOUSE, 20, 0, 4]); M.flat(Polygon(co), top, [PAINT, WHITE_, 0, 0]); s = [np.array([p[0] * .8 + q[0] * .2, top, p[1] * .8 + q[1] * .2]) for p in co[:4]]; tip = np.array([q[0], top + 7.5, q[1]]); M.tris([[s[i], s[(i + 1) % 4], tip] for i in range(4)], [PAINT, WHITE_, 0, 0]); M.beam(tip - [0, .3, 0], tip + [0, 1.1, 0], .07, .07, [PAINT, WHITE_, 0, 0])
MANSION = 1063858680  # The Gordon-Lee Mansion, by its number in OpenStreetMap.
def portico(M, co, v, y, H):
    """A porch as tall as the house, on four round pillars, on the side that faces the road."""
    p, q = max(((p, q) for p, q in zip(co[:-1], co[1:]) if np.hypot(*(q - p)) > 8), key=lambda e: np.array([(e[1] - e[0])[1], -(e[1] - e[0])[0]]) @ v / np.hypot(*(e[1] - e[0]))); L = np.hypot(*(q - p)); u = (q - p) / L; o = np.array([u[1], -u[0]]); at = lambda s, d, h: np.array([*(p + u * (L / 2 + s) + o * d), y + h])[[0, 2, 1]]; w = min(L / 2 - .6, 5.2); W_ = [PAINT, WHITE_, 0, 0]
    M.beam(at(-w, 1.7, .25), at(w, 1.7, .25), 3.6, .7, [BRIDGE, 170, 0, 0]); M.beam(at(-w - .3, 3.0, H - .3), at(w + .3, 3.0, H - .3), .7, .75, W_); [M.beam(at(s, 0, H - .3), at(s, 3.3, H - .3), .6, .75, W_) for s in (-w, w)]; M.quads([[at(-w, 0, H - .1), at(w, 0, H - .1), at(w, 3.2, H - .1), at(-w, 3.2, H - .1)]], [[(0, 0), (9, 0), (9, 5), (0, 5)]], (0, 0), W_)
    top = H + 1.9; M.tris([[at(-w - .5, 3.4, H + .05), at(w + .5, 3.4, H + .05), at(0, 3.4, top)]], W_); r_ = [HOUSE, 60, 0, 2]; M.quads([[at(a * (w + .7), 3.6, H), at(0, 3.6, top + .05), at(0, -1.5, top + .05), at(a * (w + .7), -1.5, H)] for a in (-1, 1)], [[(0, 0), (9, 0), (9, 5), (0, 5)]] * 2, (.10, .02), r_)
    for s in np.linspace(-w + .3, w - .3, 4):
        for k in range(4): a = math.pi / 8 * k; M.beam(at(s, 2.9, .5), at(s, 2.9, H - .6), .56 if k % 2 else .60, .24, W_, up=(math.cos(a), 0, math.sin(a)))
        M.beam(at(s, 2.55, .68), at(s, 3.25, .68), .74, .26, W_); M.beam(at(s, 2.55, H - .72), at(s, 3.25, H - .72), .74, .18, W_)
def decks(M, a, b, box_, pts, hat):
    """Every bridge in the window but the course's own: decks at the height that the laser found, girders, rails, piers."""
    X0, X1, Z0, Z1 = box_; n = 0; tree = cKDTree(pts[:, :2]); road = cKDTree(L2[a:b + 1])
    for e in list(WAYS.values()) + RAIL:
        t = e['tags']
        if t.get('bridge') in (None, 'no') or e['id'] in OWN or t.get('highway') in ('construction', 'proposed'): continue
        g = line(e); c = g.mean(0)
        if not (X0 - 900 < c[0] < X1 + 900 and Z0 - 900 < c[1] < Z1 + 900): continue
        train = 'railway' in t; W = 4.2 if train else {'footway': 3.4, 'cycleway': 3.4, 'path': 3., 'steps': 3.}.get(t['highway']) or (width(t) or 5) + (1.6 if t['highway'] in ('motorway', 'trunk', 'primary') else .6); P, s = along(g, 6.); L = s[-1]
        if L < 5: continue
        h = np.full(len(P), np.nan); low = hat(*P.T)
        for i, q in enumerate(tree.query_ball_point(P, 2.4)):
            if len(q) < 5: continue
            z = pts[q, 2]; z = z[z < low[i] + 34]
            if len(z) > 4: top = np.percentile(z, 55); h[i] = top if top > low[i] + 1.8 else np.nan
        ends = low[[0, -1]] + .1; k = np.isfinite(h); name = t.get('name') or ''; long_ = L > 260
        if k.sum() < 2: h = np.interp(s, [0, L], ends) + (np.sin(s / L * math.pi) * 0 + (0 if L < 60 else 4))
        else: h = np.interp(np.arange(len(P)), np.flatnonzero(k), h[k])
        if len(h) > 6: h = gf(h, 2)
        d, i = road.query(P); over = LineString(g).crosses(LineString(L2[a:b + 1]))
        if over: j = d.argmin(); h = np.maximum(h, ry[a + i[j]] + (4.6 if train else 5.0) - np.abs(np.arange(len(P)) - j) * .4)
        n += 1; blue = name in ('Walnut Street Bridge', 'Market Street Bridge') or 'John Ross' in name; C = lambda v: [BRIDGE, v, 0, 0]; f3 = lambda i, x, y: np.array([P[i, 0] + rr[i, 0] * x, y, P[i, 1] + rr[i, 1] * x]); tt = np.gradient(P, axis=0); tt /= np.hypot(*tt.T)[:, None]; rr = np.stack([-tt[:, 1], tt[:, 0]], 1); st = 1 if d.min() < 500 else 3; deep = .9 if L < 45 else 1.5 if L < 120 else 2.3
        for i in range(0, len(P) - 1, st):
            j = min(i + st, len(P) - 1); M.beam(f3(i, 0, h[i] - .22), f3(j, 0, h[j] - .22), W, .45, C(205))
            for x in np.linspace(-W / 2 + .5, W / 2 - .5, 2 if W < 6 else 4 if W < 12 else 6): M.beam(f3(i, x, h[i] - .4 - deep / 2), f3(j, x, h[j] - .4 - deep / 2), .3 if not train else .5, deep, [PAINT, BLUE, 0, 0] if blue else C(120 if not train else 25))
            for x in (-W / 2, W / 2): M.beam(f3(i, x, h[i] + (.42 if not train else .5)), f3(j, x, h[j] + (.42 if not train else .5)), .28 if not train else .12, .95, [PAINT, BLUE, 0, 0] if blue else C(195) if not train else C(25))
        if train:
            for x in (-.75, .75): [M.beam(f3(i, x, h[i] + .12), f3(i + 1, x, h[i + 1] + .12), .08, .15, [PAINT, IRON, 0, 0]) for i in range(len(P) - 1)]
        gap = 24 if L < 200 else 36; m = int(L // gap)
        for q in range(1, m + 1) if m > 1 else ([1, 2] if L > 30 else []):  # Piers, kept off the road.
            i = min(int(round((q / (m + 1) if m > 1 else (.22 if q == 1 else .78)) * (len(P) - 1))), len(P) - 1); dd, kk = road.query(P[i]); base = low[i] - 1
            if dd < rw[a + kk] / 2 + 2.6 + (W / 2 if W > 6 else 1) * abs(rr[i] @ TN[a + kk]) * 0 + (W / 2) * abs(rr[i] @ RT[a + kk]) and not (W > 8 and dd > rw[a + kk] / 2 + 2.4 and False): continue
            if h[i] - base < 3.2: continue
            cap = h[i] - .4 - deep; M.beam(f3(i, -W / 2 + .3, cap - .5), f3(i, W / 2 - .3, cap - .5), 1.2, 1.1, C(200)); [M.beam(f3(i, x, base), f3(i, x, cap - .8), 1.1, 1.1, C(200), up=(tt[i, 0], 0, tt[i, 1])) for x in (np.linspace(-W / 2 + 1.2, W / 2 - 1.2, 3 if W > 9 else 2) if W > 5 else [0])]
        if blue and L > 200:  # Steel trusses above the deck.
            span = 64.; tall = 10. if 'Walnut' in name else 8.; cs = [PAINT, BLUE, 0, 0]; m = max(int(round(L / span)), 1)
            for x in (-W / 2 - .3, W / 2 + .3):
                k_ = np.linspace(0, len(P) - 1, m * 8 + 1); pt = lambda v, y: np.array([np.interp(v, np.arange(len(P)), P[:, 0] + rr[:, 0] * x), np.interp(v, np.arange(len(P)), h) + y, np.interp(v, np.arange(len(P)), P[:, 1] + rr[:, 1] * x)]); up = lambda q: tall * (1 - (abs(q % 8 - 4) / 4) ** 2 * .55) if q % 8 else 0.
                for q in range(m * 8):
                    A_, B_ = up(q), up(q + 1); M.beam(pt(k_[q], A_), pt(k_[q + 1], B_), .42, .42, cs)
                    if q % 8: M.beam(pt(k_[q], 0), pt(k_[q], A_), .26, .26, cs); M.beam(pt(k_[q], A_ if q % 8 < 4 else 0), pt(k_[q + 1], 0 if q % 8 < 4 else B_), .2, .2, cs)
        if over: print('   over the course at mi %.2f' % R['mi'][a + road.query(P)[1][d.argmin()]], name or t.get('ref'), 'clear %.1f' % (h[d.argmin()] - ry[a + road.query(P)[1][d.argmin()]]), 'width %.1f' % W)
    return n
def aquarium(M, hat):
    """The Tennessee Aquarium by the start: two brick halls with peaks of glass."""
    for la, lo, w, turn in ((35.05585, -85.31085, 30, .25), (35.05535, -85.31015, 26, .5)):
        c = xy(la, lo); y = float(hat(*c)[0]); u = np.array([math.cos(turn), math.sin(turn)]); r = np.array([-u[1], u[0]])
        for dx, dy, k, h in ((-.32, 0, .42, 34), (.18, .22, .46, 40), (.30, -.28, .34, 28)):
            q = c + u * dx * w + r * dy * w; s = [q + u * i * k * w / 1.3 + r * j * k * w / 1.3 for i, j in ((1, 1), (-1, 1), (-1, -1), (1, -1))]; tip = np.array([q[0] + 2, y + h, q[1] + 1]); M.tris([[np.array([s[i][0], y + 13, s[i][1]]), np.array([s[(i + 1) % 4][0], y + 13, s[(i + 1) % 4][1]]), tip] for i in range(4)], [PAINT, PALE, 0, 0])
if __name__ == '__main__':
    tiles = [(f, *(lambda a: (a[:, 0].min(), a[:, 0].max(), a[:, 1].min(), a[:, 1].max()))(np.load(f, mmap_mode='r')[:, :2])) for d in ('USGS_LPC', 'GA_State') for f in glob.glob(d + '/*.npy') if os.path.getsize(f) > 200]
    for K in ([int(v) for v in sys.argv[2:]] or range(WINDOWS + 1)):
        G = np.load(f'g{K}.npz'); X0, X1, Z0, Z1 = [int(v) for v in G['box']]; H, PV = G['H'], G['pave']; a, b = [int(v) for v in G['span']]; O = origin(a, b); M = Mesh(O); NX, NZ = X1 - X0, Z1 - Z0; road = cKDTree(L2[a:b + 1]); DR = {'n': 0}
        def hat(x, z): x, z = np.atleast_1d(x), np.atleast_1d(z); i = (x > X0 + 2) & (x < X1 - 2) & (z > Z0 + 2) & (z < Z1 - 2); return np.where(i, map_coordinates(H, [z - Z0 - .5, x - X0 - .5], order=1, mode='nearest'), dem(x, z))
        paved = lambda p: map_coordinates(PV, [np.atleast_2d(p)[:, 1] - Z0 - .5, np.atleast_2d(p)[:, 0] - X0 - .5], order=1, mode='nearest'); BD, BI = road.query(BC); BI = BI + a
        inside = (BC[:, 0] > X0 + 8) & (BC[:, 0] < X1 - 8) & (BC[:, 1] > Z0 + 8) & (BC[:, 1] < Z1 - 8); lab = Image.new('I', (NX, NZ)); d = ImageDraw.Draw(lab); pick = np.flatnonzero(inside)
        for i in pick: d.polygon([(x - X0, z - Z0) for x, z in B[i][0].exterior.coords], fill=int(i) + 1)
        lab = np.asarray(lab); hs = {}; acc = []; hi = []
        for f, x0, x1, z0, z1 in tiles:
            if x1 < X0 or x0 > X1 or z1 < Z0 or z0 > Z1: continue
            p = np.load(f); p = p[(p[:, 0] > X0) & (p[:, 0] < X1 - .01) & (p[:, 1] > Z0) & (p[:, 1] < Z1 - .01)]; j, i = (p[:, 1] - Z0).astype(int), (p[:, 0] - X0).astype(int); l = lab[j, i]; k = (l > 0) & (p[:, 3] != 2); acc.append(np.stack([l[k], p[k, 2] - H[j[k], i[k]], j[k] * float(NX) + i[k], p[k, 3] == 6], 1)); hi.append(p[p[:, 2] > H[j, i] + 1.6][:, :3])
        # Leaves let some of the light through and a roof does not: the lowest echo in each square metre is the roof, also under a tree.
        acc = np.concatenate(acc); acc = acc[(acc[:, 1] > 1.5) & (acc[:, 1] < 130)]; acc = acc[np.lexsort((acc[:, 1], acc[:, 2], acc[:, 0]))]; low_ = acc[np.r_[True, (acc[1:, 2] != acc[:-1, 2]) | (acc[1:, 0] != acc[:-1, 0])]]
        u, s0 = np.unique(low_[:, 0], return_index=True); s1 = np.r_[s0[1:], len(low_)]
        for l, i, j in zip(u, s0, s1):
            g_ = B[int(l) - 1][0]; m_ = low_[i:j]; q = m_[m_[:, 3] > 0]; m_ = q if len(q) > max(5, .25 * g_.area) else m_
            if len(m_) < 6: continue
            c_ = np.array(g_.minimum_rotated_rectangle.exterior.coords); w_ = min(np.hypot(*(c_[1] - c_[0])), np.hypot(*(c_[2] - c_[1]))); q15, q30, q88 = np.percentile(m_[:, 1], [15, 30, 88]); top = min(q88, q15 + .36 * w_ + .3, q30 + .3 * w_ + .3) if g_.area < 700 else q88
            if g_.area < 60 and top > 9 and not len(q): top = 3.2  # A shed quite hidden by its tree.
            hs[int(l) - 1] = (float(q15), float(top))
        pic, _ = picture(X0, X1, Z0, Z1); fl = lab.ravel(); cn = np.maximum(np.bincount(fl), 1); col = np.stack([np.bincount(fl, pic[..., k].ravel()) / cn for k in range(3)], 1); del pic
        kinds = np.zeros(5, int); roofs = np.zeros((960, 960), np.float32); reach = 330 if K in (0, 1, 2, WINDOWS) else 420
        for i in np.flatnonzero((inside & (BD < reach)) | (np.hypot(*(BC - O).T) < 4300)):
            g, t, id_ = B[i]; rng = np.random.default_rng(id_); near = inside[i] and BD[i] < reach; h_ = num(t.get('height')) or (num(t.get('building:levels'), 0) * 3.2) or None; m = hs.get(int(i)); h = m[1] if m else h_ or (5.5 if g.area < 400 else 5.)
            if not near and h < (21 if BD[i] < 1600 else 34): continue
            if near and h < 2.2: continue
            g = orient(g.simplify(.25 if near else 1.), 1.)
            if g.geom_type != 'Polygon' or g.area < 14: continue
            co = np.array(g.exterior.coords); y = float(np.percentile(hat(*co.T), 20)); low = float(hat(*co.T).min()); area = g.area; seed = int(rng.integers(256)); kind = t.get('building', 'yes'); st = None; ri = BI[i]; town = R['mi'][ri] < 6.6 or abs(R['mi'][ri] - 40.7) < .75 or K == WINDOWS; tn = tone(col[i + 1]) if i + 1 < len(col) and inside[i] else (0, 0); name = t.get('name', ''); rect = g.minimum_rotated_rectangle; c = np.array(rect.exterior.coords)[:4]; e0, e1 = np.hypot(*(c[1] - c[0])), np.hypot(*(c[2] - c[1])); w, l = min(e0, e1), max(e0, e1); full = area / max(rect.area, 1)
            holy = kind in ('church', 'cathedral', 'chapel') or t.get('amenity') == 'place_of_worship'
            if holy: st = HOUSE; seed = 20 if rng.random() < .4 else 240
            elif id_ == MANSION: st = HOUSE; seed = 250  # Brick, made on the site.
            elif h > 23: st = GLASS if rng.random() < .28 else WHITE if rng.random() < .6 else MASONRY
            elif kind in ('industrial', 'warehouse', 'hangar', 'barn', 'farm_auxiliary', 'shed', 'garage', 'garages', 'carport', 'roof', 'storage_tank', 'silo', 'greenhouse') or (town and area > 900 and h < 14 and rng.random() < .55) or (not town and (area > 420 or area < 45 or l > 4.2 * w or (area > 130 and h > 5.2 and BD[i] > 55 and rng.random() < .45))): st = METAL
            elif area > 480 or kind in ('retail', 'commercial', 'office', 'school', 'college', 'university', 'apartments', 'hospital', 'hotel', 'supermarket'): st = ROW if town and area < 900 and h > 5 else MASONRY if h < 14 or kind == 'apartments' else GLASS if rng.random() < .4 else MASONRY
            if st in (HOUSE, None, METAL) and (st != METAL or w < 26 and full > .8):
                # The ridge is as high as it was measured, no higher.
                sl = (rng.uniform(.42, .72) if not holy else .9) if st != METAL else rng.uniform(.22, .4); sl = min(sl, max((h * 1.08 - 2.8) / (w / 2), .2)); rise = w / 2 * sl; eave = max(h - rise * .72, 2.4 if area < 60 or st == METAL else 2.9); wall = HOUSE if st != METAL else METAL; tn = tn if tn[0] else (.10, .02); s_ = [wall, seed, 0, 0]; r_ = [HOUSE if wall == HOUSE else METAL, seed, 0, 2]; M.walls(co, low - 1.2, y + eave, y, eave, s_); kinds[0 if wall == HOUSE else 4] += 1
                if holy or full > .86 and (wall == METAL or rng.random() < .85): gabled(M, g if full > .86 else rect, y + eave, sl, r_, [PAINT, WHITE_, 0, 0] if holy else s_, y, eave, tn)
                else: hipped(M, orient(g.buffer(.35, join_style=2), 1.), y + eave - .1, sl * .9, r_, tn)
                if wall == HOUSE and not holy and area > 80 and rng.random() < .5 and near: p = np.array(g.representative_point().coords[0]); hh = eave + rise * .8 + .8; bx = np.array([p + [i_ * .42, j_ * .3] for i_, j_ in ((1, 1), (-1, 1), (-1, -1), (1, -1), (1, 1))]); bx = np.array(orient(Polygon(bx), 1.).exterior.coords); M.walls(bx, y + eave, y + hh, y + eave, 0, [ROW, 20, 0, 3]); M.flat(Polygon(bx), y + hh, [WALL, 0, 0, 0])
                if holy and near and area > 90: v = L2[ri] - BC[i]; ax = (c[1] - c[0]) / e0 if e0 > e1 else (c[2] - c[1]) / e1; ax = ax if ax @ v > 0 else -ax; steeple(M, np.array(rect.centroid.coords[0]) + ax * (l / 2 - 2.2), y, eave + rise * .75, ax, seed)
                if wall == HOUSE and not holy and near and BD[i] < 90 and area > 70 and rng.random() < .55:  # A porch towards the road.
                    v = L2[ri] - BC[i]; ed = [(p, q) for p, q in zip(co[:-1], co[1:]) if np.hypot(*(q - p)) > 5]; best = max(ed, key=lambda e: (np.array([(e[1] - e[0])[1], -(e[1] - e[0])[0]]) @ v) / np.hypot(*(e[1] - e[0])), default=None)
                    if best is not None: p, q = best; L_ = np.hypot(*(q - p)); u_ = (q - p) / L_; o_ = np.array([u_[1], -u_[0]]); f3 = lambda s, d, h: [*(p + u_ * s + o_ * d), h]; k3 = lambda s, d, h: np.array(f3(s, d, h))[[0, 2, 1]]; M.quads([[k3(.2, 0, y + 2.75), k3(L_ - .2, 0, y + 2.75), k3(L_ - .2, 2.1, y + 2.45), k3(.2, 2.1, y + 2.45)]], [[(0, 0), (9, 0), (9, 5), (0, 5)]], tn, r_); M.beam(k3(.2, 1.05, y + .12), k3(L_ - .2, 1.05, y + .12), 2.0, .5, [BRIDGE, 170, 0, 0]); [M.beam(k3(s, 1.95, y), k3(s, 1.95, y + 2.5), .13, .13, [PAINT, WHITE_, 0, 0]) for s in np.linspace(.4, L_ - .4, max(int(L_ / 2.6), 2))]
                if id_ == MANSION: portico(M, co, L2[ri] - BC[i], y, eave)
                h = eave + rise * .6
            else:
                year = 60 if st == MASONRY else 130 if st == GLASS else 40; kinds[1 + (st == ROW)] += 1; M.walls(co, low - 1.2, y + h, y, h, [st, seed, year, 0]); M.flat(orient(g, 1.), y + h - (.7 if st != METAL else .05), [st, seed, year, 1], tn)
            if h > 5: q = ((co - O) + 2880) / 6; x0, z0 = np.floor(q.min(0)).astype(int); x1, z1 = np.ceil(q.max(0)).astype(int) + 1
            if h > 5 and min(x0, z0) >= 0 and max(x1, z1) <= 960: m_ = Image.new('L', (int(x1 - x0), int(z1 - z0))); ImageDraw.Draw(m_).polygon([tuple(v - [x0, z0]) for v in q], fill=1); w_ = np.asarray(m_) > 0; t_ = roofs[z0:z1, x0:x1]; t_[w_] = np.maximum(t_[w_], y + h)
        nd = decks(M, a, b, (X0, X1, Z0, Z1), np.concatenate(hi), hat)
        if K == 0: aquarium(M, hat)
        # Headstones, each where the picture shows one; not on the lanes and not where a tree stands in the light.
        gv = np.load('graves.npz'); q = np.stack([gv['x'], gv['z']], 1); m = (q[:, 0] > X0 + 4) & (q[:, 0] < X1 - 4) & (q[:, 1] > Z0 + 4) & (q[:, 1] < Z1 - 4); ns = 0
        for (x, z), br, ac in zip(q[m], gv['bright'][m], gv['across'][m]):
            if paved((x, z))[0] > .22 or G['canopy'][int(z - Z0), int(x - X0)] > 2.5 or road.query([x, z])[0] < 9: continue
            rng = np.random.default_rng(int(x * 7 + z * 13) % 2 ** 32); wd = rng.uniform(.55, .8) if br < 22 else rng.uniform(.8, 1.35); hh = rng.choice([.55, .75, .9, 1.15], p=[.3, .35, .25, .1]); y = float(hat(x, z)[0]); e = np.array([wd / 2, 0, 0]) if ac else np.array([0, 0, wd / 2]); c = np.array([x, y, z]); st = [PAINT, int(rng.choice([0, 10, 10, 9])), 0, 0]
            M.beam(c - e + [0, hh / 2 - .1, 0], c + e + [0, hh / 2 - .1, 0], .16, hh + .2, st); f_ = np.cross(e / np.linalg.norm(e), [0, 1, 0]) * .08; u_ = np.array([0, hh, 0]); s_ = e * 1.
            M.quads([[c - s_ - f_ - [0, .2, 0], c - s_ + f_ - [0, .2, 0], c - s_ + f_ + u_, c - s_ - f_ + u_], [c + s_ - f_ - [0, .2, 0], c + s_ + f_ - [0, .2, 0], c + s_ + f_ + u_, c + s_ - f_ + u_]], [[(0, 0), (.2, 0), (.2, 1), (0, 1)]] * 2, [0, 0], st); ns += 1
        if ns: print(K, 'headstones', ns)
        # Railways: two rails on their ties; across the course they lie flush in the road.
        nr = 0
        for e in RAIL:
            if e['tags'].get('bridge') not in (None, 'no'): continue
            p, s = along(line(e), 4.); dd, kk = road.query(p); k = (dd < 260) & (p[:, 0] > X0 + 9) & (p[:, 0] < X1 - 9) & (p[:, 1] > Z0 + 9) & (p[:, 1] < Z1 - 9)
            if k.sum() < 3: continue
            y = hat(*p.T) + .10; on = dd < rw[a + kk] / 2 + 1; y = np.where(on, ry[a + kk] + banked(a + kk, ((p - L2[a + kk]) * RT[a + kk]).sum(1)) + .012, y); g = np.gradient(p, axis=0); g /= np.maximum(np.hypot(*g.T), .01)[:, None]; r = np.stack([-g[:, 1], g[:, 0]], 1); run = np.flatnonzero(np.diff(np.r_[0, k, 0])); nr += int(k.sum()) * 4
            for i, j in zip(run[::2], run[1::2]):
                if j - i > 2: ribbon(M, p[i:j], y[i:j], 2.6, [PAINT, TRACK, 0, 1], .0); [ribbon(M, p[i:j] + r[i:j] * o_, y[i:j], .09, [PAINT, IRON, 0, 1], .05) for o_ in (-.75, .75)]
        # Guard rails where the ground falls away, parapets on the course's bridges.
        rails = 0; br = R['bridge']; idx = np.arange(max(a, 1), min(b, N - 2)); country = rs != 0
        for sd in (1, -1):
            e = L2 + RT * sd * (rw / 2 + .8)[:, None]; o6 = L2 + RT * sd * (rw / 2 + 5.5)[:, None]; drop = ry[idx] - hat(*o6[idx].T); on = (drop > 1.9) & (paved(o6[idx]) < .56) & country[idx] & ~br[idx]
            for k in np.flatnonzero(br[idx]): on[max(k - 9, 0):k + 10] |= country[idx][max(k - 9, 0):k + 10]
            on &= ~br[idx]; on = np.convolve(on, np.ones(9), 'same') > 3; on &= paved(e[idx] + (RT[idx] * sd) * 1.2) < .60; k = 0
            while k < len(on):
                if not on[k]: k += 1; continue
                j = k
                while j < len(on) and on[j]: j += 1
                if j - k > 5:
                    i = idx[k:j]; p = e[i]; y = ry[i] + banked(i, sd * rw[i] / 2) - .02; n = -RT[i] * sd; prof = [(.02, .47), (.075, .52), (.02, .58), (.02, .63), (.075, .69), (.02, .75)]; V_ = np.stack([np.stack([p[:, 0] + n[:, 0] * q0, y + q1, p[:, 1] + n[:, 1] * q0], 1) for q0, q1 in prof], 1); s_ = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; q = np.stack([V_[:-1, :-1], V_[1:, :-1], V_[1:, 1:], V_[:-1, 1:]], 2).reshape(-1, 4, 3); uv = np.zeros((len(q), 4, 2)); uv[:, :, 0] = np.repeat(s_[:-1], 5)[:, None]; M.quads(q, uv, [0, 0], [STEEL, 0, 0, 0]); rails += len(i) * 4
                    for q0 in range(0, len(i)): c = np.array([p[q0, 0] - n[q0, 0] * .09, 0, p[q0, 1] - n[q0, 1] * .09]); M.beam(c + [0, y[q0] - .9, 0], c + [0, y[q0] + .74, 0], .15, .15, [WOOD, 60, 0, 0], up=(n[q0, 0], 0, n[q0, 1]))
                k = j
            k = 0
            while k < len(idx):
                if not br[idx[k]]: k += 1; continue
                j = k
                while j < len(idx) and br[idx[j]]: j += 1
                i = np.arange(max(idx[k] - 1, a), min(idx[j - 1] + 2, b)); side = rs[i[0]] == 0; w0 = rw[i] / 2 + (1.9 if side else .35); p0 = L2[i] + RT[i] * sd * w0[:, None]; p1 = L2[i] + RT[i] * sd * (w0 + .35)[:, None]; y = ry[i] + banked(i, sd * rw[i] / 2) + rw[i] / 2 * .015; f = lambda p, h: np.stack([p[:, 0], y + h, p[:, 1]], 1); top = .82
                for A_, B_ in ((f(p0, -1.6), f(p0, top)), (f(p1, -1.6), f(p1, top)), (f(p0, top), f(p1, top))): s_ = np.arange(len(i)) * 4.; M.quads(np.stack([A_[:-1], A_[1:], B_[1:], B_[:-1]], 1), np.stack([np.stack([s_[:-1], s_[1:], s_[1:], s_[:-1]], 1), np.tile([-1.6, -1.6, top, top], (len(i) - 1, 1))], 2), [1.05, 0], [BRIDGE, 200, 0, 0])
                k = j
        # Poles where the survey has them, every fifty metres or so, and the wires between them.
        off = np.r_[POLE, np.full(N - NOUT, -7.)]; off[NOUT:] = np.where(np.arange(NOUT, N) >= 20600, off[NOUT:], np.nan); poles = []; k = a - a % 12 + 12
        while k < b - 4:
            for dk in range(0, 6):
                q = k + dk
                if q >= b - 4 or not np.isfinite(off[q]): break
                o_ = off[q]; o_ = np.sign(o_) * max(abs(o_), rw[q] / 2 + 1.0)
                w = L2[q] + RT[q] * o_
                if paved(w)[0] < .53 and not br[q] and road.query(w)[0] > rw[q] / 2 + .7: poles.append((w[0], float(hat(*w)[0]) - .15, w[1], math.atan2(TN[q, 0], TN[q, 1]), q, np.sign(o_))); break
            k += 12
        for A_, B_ in zip(poles[:-1], poles[1:]):
            if B_[4] - A_[4] > 20: continue
            A0, B0 = np.array(A_[:3]), np.array(B_[:3]); n = np.array([B0[2] - A0[2], 0, -(B0[0] - A0[0])]); n /= np.linalg.norm(n)
            for o_, y, sag, th in ((-1.1, 10.44, .9, .022), (.55, 10.44, .9, .022), (1.1, 10.44, .9, .022), (.17, 8.35, 1.0, .035), (.14, 7.0, .8, .075), (.14, 6.6, .85, .055)):
                t = np.linspace(0, 1, 9)[:, None]; p = A0 + (B0 - A0) * t + n * o_ + np.array([0, 1, 0]) * (y - 4 * sag * t * (1 - t)); m = len(p)
                for v in (np.array([0, 1., 0]), n): M.add(np.concatenate([p, p]), np.zeros((2 * m, 2)), [th / 2, 0], np.concatenate([np.repeat(-v[None], m, 0), np.repeat(v[None], m, 0)]), [WIRE, 0, 0, 0], [[(i, i + 1, i + m + 1), (i, i + m + 1, i + m)] for i in range(m - 1)])
        # Walls and fences from the map, and the farms' own fences where a field meets the road.
        nf = 0
        def fence(p, y, sort):
            n = len(p); f3 = lambda i, h: np.array([p[i, 0], y[i] + h, p[i, 1]])
            if sort == 'wire':
                for i in range(n): M.beam(f3(i, -.3), f3(i, 1.25), .11, .11, [WOOD, 90, 0, 0])
                for h in (.35, .7, 1.1):
                    q = np.stack([p[:, 0], y + h, p[:, 1]], 1); g = np.gradient(p, axis=0); g /= np.maximum(np.hypot(*g.T), .01)[:, None]; v = np.stack([np.zeros(n), np.ones(n), np.zeros(n)], 1); M.add(np.concatenate([q, q]), np.zeros((2 * n, 2)), [.004, 0], np.concatenate([-v, v]), [WIRE, 0, 0, 0], [[(i, i + 1, i + n + 1), (i, i + n + 1, i + n)] for i in range(n - 1)])
            else:
                c = [PAINT, WHITE_, 0, 0] if sort == 'white' else [PAINT, BLACK, 0, 0] if sort == 'black' else [WOOD, 120, 0, 0]
                for i in range(n): M.beam(f3(i, -.3), f3(i, 1.3), .12, .12, c)
                for h in (.4, .78, 1.15): [M.beam(f3(i, h), f3(i + 1, h), .035, .14, c) for i in range(n - 1)]
        for e in COVER.values():
            k = e['tags'].get('barrier')
            if k not in ('fence', 'wall', 'retaining_wall', 'city_wall') or len(e['geometry']) < 2: continue
            l = line(e)
            if road.query(l)[0].min() > 90 or not ((l[:, 0] > X0 + 5) & (l[:, 0] < X1 - 5) & (l[:, 1] > Z0 + 5) & (l[:, 1] < Z1 - 5)).all(): continue
            p, s = along(l, 2.6); y = hat(*p.T); nf += 1
            if k == 'fence': fence(p, y, 'black')
            else:
                for i in range(len(p) - 1): q0, q1 = np.array([p[i, 0], y[i], p[i, 1]]), np.array([p[i + 1, 0], y[i + 1], p[i + 1, 1]]); M.walls(p[i:i + 2], min(y[i:i + 2]) - .4, max(y[i:i + 2]) + .85, min(y[i:i + 2]), .85, [WALL, 0, 0, 0]); M.beam(q0 + [0, .85, 0], q1 + [0, .85, 0], .42, .12, [BRIDGE, 170, 0, 0])
        W = G['wood']; field = lambda p: map_coordinates(W, [p[:, 1] - Z0 - .5, p[:, 0] - X0 - .5], order=1, mode='nearest'); homes = cKDTree(BC[inside]) if inside.any() else None
        if K not in (0, 1, WINDOWS):
            for sd in (1, -1):
                w1, w2 = L2[idx] + (RT[idx] * sd) * (rw[idx] / 2 + 6)[:, None], L2[idx] + (RT[idx] * sd) * (rw[idx] / 2 + 26)[:, None]; ok = country[idx] & (field(w1) < .30) & (field(w2) < .30) & (paved(w1) < .5) & (paved(w2) < .5) & ~br[idx] & (map_coordinates(G['water'], [w1[:, 1] - Z0 - .5, w1[:, 0] - X0 - .5], order=1) < .45) & (homes.query(w2)[0] > 30); run = np.flatnonzero(np.diff(np.r_[0, ok, 0]))
                for i, j in zip(run[::2], run[1::2]):
                    if j - i < 14: continue
                    q = int(idx[i]) // 60; r = np.random.default_rng(q * 2 + (sd > 0)).random(); sort = 'wire' if r < .50 else 'rail' if r < .60 else 'white' if r < .64 else None
                    if sort is None: continue
                    p = along(w1[i:j], 3.2)[0]; dd = road.query(p)[0]; k = (dd > 5); p = p[k]
                    if len(p) > 4: fence(p, hat(*p.T), sort); nf += 1
        # Paint on the streets beside the course.
        np_ = 0
        for e in WAYS.values():
            t = e['tags']; k = t['highway']
            if e['id'] in OWN or k not in ('primary', 'secondary', 'tertiary', 'unclassified', 'residential') or t.get('bridge') not in (None, 'no') or len(e['geometry']) < 2: continue
            l = line(e)
            if road.query(l)[0].min() > 130 or k in ('unclassified', 'residential') and t.get('lanes') not in ('2', '3') and K in (0, 1): continue
            p, s = along(l, 4.); dd, kk = road.query(p); ok = (dd > rw[a + kk] / 2 + 3.5) & (dd < 150) & (p[:, 0] > X0 + 9) & (p[:, 0] < X1 - 9) & (p[:, 1] > Z0 + 9) & (p[:, 1] < Z1 - 9); run = np.flatnonzero(np.diff(np.r_[0, ok, 0])); w = width(t) or 6; one_ = t.get('oneway') == 'yes'; g = np.gradient(p, axis=0); g /= np.maximum(np.hypot(*g.T), .01)[:, None]; r = np.stack([-g[:, 1], g[:, 0]], 1); y = hat(*p.T)
            for i, j in zip(run[::2], run[1::2]):
                if j - i < 4: continue
                np_ += j - i
                if one_:
                    for q in range(i, j - 1, 3): q0 = p[q:q + 2]; ribbon(M, q0 * [1, 1], y[q:q + 2], .11, [PAINT, WHITE_, 0, 1], .035)
                else: [ribbon(M, p[i:j] + r[i:j] * o_, y[i:j], .11, [PAINT, YELLOW, 0, 1], .035) for o_ in (-.12, .12)]
                if w > 7.6 or k in ('primary', 'secondary'): [ribbon(M, p[i:j] + r[i:j] * o_, y[i:j], .11, [PAINT, WHITE_, 0, 1], .035) for o_ in (-w / 2 + .55, w / 2 - .55)]
        V = np.concatenate(M.V); I = np.concatenate(M.I); np.savez(f't{K}.npz', v=V.view(np.uint8).reshape(-1, 32), i=I, roofs=roofs, poles=np.array([p[:4] for p in poles]).reshape(-1, 4), origin=O); print(K, 'houses, big, rows, -, sheds', kinds, 'bridges', nd, 'track m', nr, 'rail m', rails, 'poles', len(poles), 'fences', nf, 'vertices', len(V), 'triangles', len(I) // 3, round((V.nbytes + I.nbytes) / 1e6, 1), 'MB', flush=True)
