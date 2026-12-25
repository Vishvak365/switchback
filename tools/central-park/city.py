"""Buildings round the park: city footprints and measured heights, with the detailed parts from OpenStreetMap where somebody mapped them.
Only what can be seen from somewhere on the drive is kept. Usage: city.py data_dir -> data_dir/city.npz"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import json, math, numpy as np, mapbox_earcut as ear, re
from geo import *
from shapely.geometry import shape, Polygon, MultiPolygon, Point
from shapely.geometry.polygon import orient
from shapely import transform, STRtree, points
from scipy.ndimage import map_coordinates
os.chdir(sys.argv[1]); FT = .3048; rng = np.random.default_rng(5)
C = np.load('coarse.npz')['H']; ground = lambda x, z: float(map_coordinates(C, [[(z + 4800) / 10], [(x + 4800) / 10]], order=1, mode='nearest')[0])
park = Polygon(json.load(open('parkpoly.json'))).buffer(0); R = np.load('road.npz'); eye = np.stack([R['x'], R['z'], R['y']], 1)[::60]
def num(s, d=None):
    m = re.match(r"\s*([\d.]+)", str(s or '')); return float(m.group(1)) if m else d
sh = lambda g: transform(shape(g), lambda a: np.stack(xz(a[:, 0], a[:, 1]), 1)).buffer(0); ring = lambda g: np.stack(xz([q['lon'] for q in g], [q['lat'] for q in g]), 1)
city, seen = [], set()
for f in ('near.json', 'south.json'):
    for r in json.load(open(f)):
        if 'the_geom' not in r or r['bin'] in seen or not r.get('height_roof'): continue
        seen.add(r['bin']); g = sh(r['the_geom']); h = float(r['height_roof']) * FT
        if h > 3 and g.area > 25: city.append(dict(g=g, h=h, y=float(r.get('ground_elevation') or 0) * FT, year=int(num(r.get('construction_year'), 1920)), bin=r['bin']))
B = json.load(open('buildings.json'))['elements']; parts, whole = [], []
for e in B:
    t = e.get('tags', {})
    if e['type'] == 'way' and len(e.get('geometry', [])) > 3: g = Polygon(ring(e['geometry'])).buffer(0)
    elif e['type'] == 'relation':
        rs = [ring(m['geometry']) for m in e['members'] if m.get('role') == 'outer' and len(m.get('geometry') or []) > 3]
        if not rs: continue
        g = MultiPolygon([q for a in rs for q in getattr(Polygon(a).buffer(0), 'geoms', [Polygon(a).buffer(0)]) if q.geom_type == 'Polygon' and q.area > 1]).buffer(0)
    else: continue
    if g.area < 4 or g.is_empty: continue
    (parts if 'building:part' in t else whole).append((g, t))
tree = STRtree([p[0].representative_point() for p in parts]); ct = STRtree([c['g'].representative_point() for c in city]); drop = set(); solids = []; used = set()
GLASS, MASONRY, ROW, WHITE, STONE, WALL, WOOD, GRID = 3, 0, 1, 2, 4, 5, 6, 7
def style(h, year, t, area):
    if t.get('building:material') == 'stone' and h < 7: return 5
    m = t.get('building:material') or t.get('building:facade:material') or ''
    if t.get('name') == '432 Park Avenue': return GRID
    if 'museum' in t.get('building', '') or t.get('tourism') == 'museum' or t.get('building') in ('church', 'synagogue', 'cathedral') or t.get('amenity') == 'place_of_worship': return STONE
    if m == 'glass' or (year >= 1980 and h > 75 and m not in ('brick', 'stone', 'concrete')): return GLASS
    if 1946 <= year < 1985 and h > 24: return WHITE
    return ROW if h < 23 else MASONRY
for g, t in whole:
    inside = [i for i in tree.query(g, 'contains')]; a = sum(parts[i][0].area for i in inside if not num(parts[i][1].get('min_height'), 0)); nyc = [int(i) for i in ct.query(g.buffer(1), 'contains')]; y = np.median([city[i]['y'] for i in nyc]) if nyc else ground(g.centroid.x, g.centroid.y); H = max([city[i]['h'] for i in nyc], default=num(t.get('height'), (num(t.get('building:levels'), 4)) * 3.3)); year = int(num(t.get('start_date'), 0) or (min(city[i]['year'] for i in nyc) if nyc else 1925))
    if inside and a > .30 * g.area:
        drop.update(nyc); seed = int(rng.integers(256))
        for i in inside:
            if i in used: continue
            used.add(i); q, p = parts[i]; h = num(p.get('height'), None); h = h if h else (num(p.get('building:levels'), 0) * 3.3 or H); lo = num(p.get('min_height'), num(p.get('building:min_level'), 0) * 3.3 if p.get('building:min_level') else 0); rh = num(p.get('roof:height'), None); rs = p.get('roof:shape', 'flat')
            if rs in ('pyramidal', 'dome', 'cone', 'hipped', 'gabled', 'mansard', 'round', 'onion') and rh is None: rh = min(8, math.sqrt(q.area) * .5)
            if h - lo > .8: solids.append(dict(g=q, y=y, lo=lo, h=h, rs=rs, rh=min(rh or 0, h - lo), st=style(H, year, {**t, **p}, g.area), seed=seed, H=H, year=year, name=t.get('name')))
    elif not nyc and (t.get('height') or t.get('building:levels')) and g.area > 40: solids.append(dict(g=g, y=y, lo=0, h=H, rs='flat', rh=0, st=style(H, year, t, g.area), seed=int(rng.integers(256)), H=H, year=year, name=t.get('name')))
    else:
        for i in nyc: city[i]['t'] = t
for i, c in enumerate(city):
    if i not in drop: solids.append(dict(g=c['g'], y=c['y'], lo=0, h=c['h'], rs='flat', rh=0, st=style(c['h'], c['year'], c.get('t', {}), c['g'].area), seed=int(rng.integers(256)), H=c['h'], year=c['year'], name=c.get('t', {}).get('name')))
print('solids', len(solids), 'from parts', len(used))
# Which can be seen: from every eye, nearest first, does the top rise above everything before it?
cx = np.array([s['g'].centroid.coords[0] for s in solids]); rad = np.array([math.sqrt(s['g'].area / math.pi) for s in solids]); top = np.array([s['y'] + s['h'] for s in solids]); vis = np.zeros(len(solids), bool); NB = 1440
for ex, ez, ey in eye:
    d = np.hypot(cx[:, 0] - ex, cx[:, 1] - ez); a = np.arctan2(cx[:, 1] - ez, cx[:, 0] - ex); w = np.arctan2(rad, d); el = (top - ey - 14) / np.maximum(d - rad, 5); hor = np.full(NB, .0)
    for k in np.argsort(d):
        i0, i1 = int((a[k] - w[k]) / (2 * math.pi) * NB), int((a[k] + w[k]) / (2 * math.pi) * NB) + 1; q = np.arange(i0, i1) % NB
        if (el[k] > hor[q] * 1.0).any(): vis[k] = True
        q2 = np.arange(i0 + 1, i1 - 1) % NB
        if len(q2): hor[q2] = np.maximum(hor[q2], (top[k] - ey - 14) / (d[k] + rad[k]))
near = np.array([s['g'].distance(park) < 45 for s in solids]); vis |= near; print('can be seen', vis.sum(), 'on the edge', near.sum())
V, I, nv = [], [], 0; dt = np.dtype([('p', '<f4', 3), ('uv', '<f4', 2), ('h', '<f2', 2), ('n', 'i1', 4), ('s', 'u1', 4)])
def add(p, uv, h, n, st, tri):
    global nv; a = np.zeros(len(p), dt); a['p'] = p; a['uv'] = uv; a['h'] = h; n = np.broadcast_to(n, (len(p), 3)); a['n'][:, :3] = np.round(np.asarray(n) * 127); a['s'] = st; V.append(a); I.append(np.asarray(tri, np.uint32).ravel() + nv); nv += len(p)
def walls(co, y0, y1, base, H, st):
    a, b = co[:-1], co[1:]; L = np.linalg.norm(b - a, axis=1); k = L > .05; a, b, L = a[k], b[k], L[k]; m = len(a); u = np.concatenate([[0], np.cumsum(L)]); n = np.stack([(b - a)[:, 1] / L, np.zeros(m), -(b - a)[:, 0] / L], 1); p = np.zeros((m, 4, 3)); p[:, 0, [0, 2]] = p[:, 3, [0, 2]] = a; p[:, 1, [0, 2]] = p[:, 2, [0, 2]] = b; p[:, :2, 1] = y0; p[:, 2:, 1] = y1; uv = np.zeros((m, 4, 2)); uv[:, 0, 0] = uv[:, 3, 0] = 0; uv[:, 1, 0] = uv[:, 2, 0] = L; uv[:, :, 1] = p[:, :, 1] - base; h = np.zeros((m, 4, 2)); h[..., 0] = np.minimum(H, 900); h[..., 1] = L[:, None]; t = (np.arange(m)[:, None] * 4 + [0, 1, 2, 0, 2, 3]); add(p.reshape(-1, 3), uv.reshape(-1, 2), h.reshape(-1, 2), np.repeat(n, 4, 0), st, t)
def flat(q, y, st, base=0):
    rs = [np.array(r.coords)[:-1] for r in [q.exterior, *q.interiors]]; v = np.concatenate(rs); t = ear.triangulate_float64(v, np.cumsum([len(r) for r in rs]).astype(np.uint32)).reshape(-1, 3); a = v[t]; cr = (a[:, 1, 0] - a[:, 0, 0]) * (a[:, 2, 1] - a[:, 0, 1]) - (a[:, 1, 1] - a[:, 0, 1]) * (a[:, 2, 0] - a[:, 0, 0]); t = np.where((cr > 0)[:, None], t[:, ::-1], t); p = np.stack([v[:, 0], np.full(len(v), y), v[:, 1]], 1); add(p, v, [0, 0], [0, 1, 0], st, t)
def cone(q, y0, y1, st, base, H, dome=False):
    c = np.array(q.centroid.coords[0]); co = np.array(q.exterior.coords); rings = [(1 - 1e-6, y0)] + ([(math.cos(t), y0 + (y1 - y0) * math.sin(t)) for t in np.linspace(.3, 1.45, 5)] if dome else [(.01, y1)])
    for (r0, a0), (r1, a1) in zip(rings[:-1], rings[1:]):
        A, B_ = c + (co - c) * r0, c + (co - c) * r1
        for i in range(len(co) - 1):
            p = np.array([[A[i][0], a0, A[i][1]], [A[i + 1][0], a0, A[i + 1][1]], [B_[i + 1][0], a1, B_[i + 1][1]], [B_[i][0], a1, B_[i][1]]]); n = np.cross(p[3] - p[0], p[1] - p[0]); n = n / max(np.linalg.norm(n), 1e-6); n = n if n[1] >= 0 else -n; add(p, p[:, [0, 2]], [0, 0], n, st, [0, 1, 2, 0, 2, 3])
towers = 0
for s, ok in zip(solids, vis):
    if not ok: continue
    g = s['g'].simplify(.3); far = g.distance(park); g = g if far < 250 else s['g'].simplify(1.0)
    for q in getattr(g, 'geoms', [g]):
        if q.geom_type != 'Polygon' or q.area < 4: continue
        q = orient(q, 1.); body = s['h'] - s['rh']; st = [s['st'], s['seed'], min(max((s['year'] - 1850) // 1, 0), 255), 0]; roof = [s['st'], s['seed'], st[2], 1]
        for r in [q.exterior, *q.interiors]: walls(np.array(r.coords), s['y'] + (s['lo'] if s['lo'] > .5 else -6), s['y'] + body, s['y'], s['H'], st)
        if s['rs'] in ('pyramidal', 'cone', 'hipped', 'dome', 'onion', 'round', 'mansard') and s['rh'] > .5: cone(q, s['y'] + body, s['y'] + s['h'], [s['st'], s['seed'], st[2], 2], 0, 0, s['rs'] in ('dome', 'onion', 'round'))
        else: flat(q, s['y'] + body - (0 if s['h'] - s['lo'] < 3 else .9), roof)
        if s['lo'] > 3: flat(q, s['y'] + s['lo'], roof)
        # The tanks on the roofs.
        if s['st'] == MASONRY and s['rs'] == 'flat' and far < 420 and q.area > 160 and s['h'] == s['H'] or s['st'] == WHITE and far < 200 and q.area > 200:
            c = np.array(q.representative_point().coords[0]); y = s['y'] + s['h'] - .9
            if q.buffer(-3).contains(Point(c)):
                a = rng.uniform(0, 3.1); e1, e2 = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)]); bx = np.array([c + e1 * 3 * i + e2 * 2.5 * j for i, j in ((1, 1), (-1, 1), (-1, -1), (1, -1), (1, 1))]); bx = np.array(orient(Polygon(bx), 1.).exterior.coords); walls(bx, y, y + 4.2, y - 60, 0, [STONE, s['seed'], 0, 3]); flat(Polygon(bx), y + 4.2, roof)
                if s['st'] == MASONRY and rng.random() < .75:
                    c2 = c + e1 * 1.0; ci = np.array([c2 + 2.0 * np.array([math.cos(t), math.sin(t)]) for t in np.linspace(0, 2 * math.pi, 15)]); walls(ci, y + 7.0, y + 11.4, y, 0, [WOOD, s['seed'], 0, 0]); cone(Polygon(ci * 1.), y + 11.4, y + 13.0, [WOOD, s['seed'], 0, 2], 0, 0); flat(Polygon(ci), y + 7.0, [WOOD, 0, 0, 1]); towers += 1
                    for k in range(4): t = k * math.pi / 2 + .6; l = c2 + 1.6 * np.array([math.cos(t), math.sin(t)]); b4 = np.array([l + .14 * np.array(o) for o in ((1, 1), (-1, 1), (-1, -1), (1, -1), (1, 1))]); walls(np.array(orient(Polygon(b4), 1.).exterior.coords), y + 4.2, y + 7.0, y, 0, [WOOD, 0, 0, 3])
nb = nv; print('buildings', nv, 'vertices', sum(len(i) for i in I) // 3, 'triangles; roof tanks', towers)
# The park's stone wall, and the parapets where the drive crosses a bridge.
G = np.load('ground.npz'); X0, _, Z0, _ = G['box']; Hm = np.load('ground.npz')['H']; pave = G['pave']; at = lambda a, x, z: map_coordinates(a, [np.atleast_1d(z) - Z0 - .5, np.atleast_1d(x) - X0 - .5], order=1, mode='nearest')
def wall(p, y, high, thick, runs=None):
    """A wall along points p with ground heights y."""
    t = np.gradient(p, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-6); n = np.stack([-t[:, 1], t[:, 0]], 1); l = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    for sd in (1, -1):
        q = p + n * thick / 2 * sd; m = len(p); P = np.zeros((m * 2, 3)); P[:, [0, 2]] = np.repeat(q, 2, 0); P[::2, 1] = y - 1.2; P[1::2, 1] = y + high; uv = np.stack([np.repeat(l, 2), np.tile([-1.2, high], m)], 1); nn = np.stack([n[:, 0] * sd, np.zeros(m), n[:, 1] * sd], 1); tr = [(i * 2, i * 2 + 1, i * 2 + 2) if sd < 0 else (i * 2, i * 2 + 2, i * 2 + 1) for i in range(m - 1)] + [(i * 2 + 1, i * 2 + 3, i * 2 + 2) if sd < 0 else (i * 2 + 1, i * 2 + 2, i * 2 + 3) for i in range(m - 1)]; add(P, uv, [high, 0], np.repeat(nn, 2, 0), [WALL, 0, 0, 0], tr)
    m = len(p); P = np.zeros((m * 2, 3)); P[::2, [0, 2]] = p + n * (thick / 2 + .06); P[1::2, [0, 2]] = p - n * (thick / 2 + .06); P[:, 1] = np.repeat(y + high, 2); add(P, np.stack([np.repeat(l, 2), np.tile([0, thick], m)], 1), [high, 0], [0, 1, 0], [WALL, 0, 0, 1], [t for i in range(m - 1) for t in ((i * 2, i * 2 + 1, i * 2 + 2), (i * 2 + 1, i * 2 + 3, i * 2 + 2))])
co = park.exterior; L = co.length; s = np.arange(0, L, 2.0); p = np.array([co.interpolate(v).coords[0] for v in s]); ok = at(pave, *p.T) < .60; d = np.hypot(*(p[:, None] - eye[None, :, :2]).transpose(2, 0, 1)).min(1); ok &= True; i = 0; cnt = 0
while i < len(p):
    if not ok[i]: i += 1; continue
    j = i
    while j < len(p) and ok[j]: j += 1
    if j - i > 3: wall(p[i:j], at(Hm, *p[i:j].T), 1.15, .5); cnt += j - i
    i = j
b = R['bridge'] > .5; e = np.nonzero(np.diff(b.astype(int)))[0]
for a0, b0 in zip(e[::2], e[1::2]):
    k = np.arange(a0 - 7, b0 + 9); tx, tz = np.gradient(R['x'])[k], np.gradient(R['z'])[k]; l = np.hypot(tx, tz)
    for sd in (1, -1): wall(np.stack([R['x'][k] - tz / l * sd * (R['w'][k] / 2 + .75), R['z'][k] + tx / l * sd * (R['w'][k] / 2 + .75)], 1), R['y'][k], .95, .42)
print('wall', cnt * 2, 'm; bridges', len(e) // 2); V = np.concatenate(V); I = np.concatenate(I); np.savez('city.npz', v=V.view(np.uint8).reshape(-1, 32), i=I, split=nb); print('total', len(V), 'vertices', len(I) // 3, 'triangles', round((V.nbytes + I.nbytes) / 1e6, 1), 'MB')
# For the sun: how high the roofs are, on a coarse map.
from PIL import Image, ImageDraw
im = np.zeros((960, 960), np.float32)
for s, ok in sorted(zip(solids, vis), key=lambda q: q[0]['y'] + q[0]['h']):
    if not ok or s['h'] < 8: continue
    for q in getattr(s['g'], 'geoms', [s['g']]):
        if q.geom_type != 'Polygon': continue
        a = (np.array(q.exterior.coords) + 2880) / 6; x0, z0 = np.floor(a.min(0)).astype(int); x1, z1 = np.ceil(a.max(0)).astype(int) + 1
        if x0 < 0 or z0 < 0 or x1 > 960 or z1 > 960: continue
        m = Image.new('L', (int(x1 - x0), int(z1 - z0))); ImageDraw.Draw(m).polygon([tuple(v - [x0, z0]) for v in a], fill=1); w = np.asarray(m) > 0; t = im[z0:z1, x0:x1]; t[w] = np.maximum(t[w], s['y'] + s['h'])
np.save('roofs.npy', im)
