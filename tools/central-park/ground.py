"""The ground: heights from the laser scan, and maps of what covers it. Usage: ground.py data_dir -> data_dir/ground.npz, trees.npz"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import json, math, pickle, numpy as np
from geo import *
from PIL import Image, ImageDraw
from scipy.ndimage import map_coordinates, gaussian_filter as gf, distance_transform_edt as edt, maximum_filter, binary_dilation
from scipy.spatial import cKDTree
os.chdir(sys.argv[1])
X0, X1, Z0, Z1 = -1500, 1452, -2148, 2100; NX, NZ = X1 - X0, Z1 - Z0  # Maps at 1 m, x east and z south.
R = np.load('road.npz'); rx, rz, rw = R['x'], R['z'], R['w']; road = cKDTree(np.stack([rx, rz], 1))
P = np.load('pts.npy'); P = P[(P[:, 0] > X0) & (P[:, 0] < X1) & (P[:, 1] > Z0) & (P[:, 1] < Z1)]; cell = lambda q: ((q[:, 1] - Z0).astype(int), (q[:, 0] - X0).astype(int))
D2 = np.load('dem2.npz'); D, cx, cy, h2 = D2['D'], float(D2['cx']), float(D2['cy']), float(D2['h'])
def coarse(x, z):
    lon, lat = ll(x, z); mx = lon * 20037508.342789 / 180; my = np.log(np.tan(np.pi / 4 + np.radians(lat) / 2)) * 6378137; return map_coordinates(D, [(cy + h2 - my) / (2 * h2) * len(D) - .5, (mx - cx + h2) / (2 * h2) * len(D) - .5], order=1, mode='nearest')
gx, gz = np.meshgrid(np.arange(X0, X1) + .5, np.arange(Z0, Z1) + .5)
def grid(polys, holes=True, lines=None):
    """Rasterises shapes given in metres, four samples a cell."""
    im = Image.new('L', (NX * 2, NZ * 2)); d = ImageDraw.Draw(im); T = lambda a: [((x - X0) * 2, (z - Z0) * 2) for x, z in a]
    for g in polys:
        for q in getattr(g, 'geoms', [g]):
            if q.geom_type != 'Polygon' or q.is_empty: continue
            d.polygon(T(q.exterior.coords), fill=1)
            for r in q.interiors: d.polygon(T(r.coords), fill=0)
    for a, w in lines or []:
        d.line(T(a), fill=1, width=max(1, round(w * 2)), joint='curve')
        for x, z in (a[0], a[-1]): r = w; d.ellipse(((x - X0) * 2 - r, (z - Z0) * 2 - r, (x - X0) * 2 + r, (z - Z0) * 2 + r), fill=1)
    a = np.asarray(im, np.float32); return a
def sdf(a, reach=6.):
    """Signed distance in metres to the edge, positive inside, at 1 m."""
    i = edt(a > .5) / 2; o = edt(a <= .5) / 2; s = i - o; s = s.reshape(NZ, 2, NX, 2).mean((1, 3)); return np.clip(s / reach * .5 + .5, 0, 1).astype(np.float32)
# Heights.
G = P[(P[:, 3] == 2) | (P[:, 3] == 18)]; j, i = cell(G); s = np.zeros((NZ, NX)); n = np.zeros((NZ, NX)); np.add.at(s, (j, i), G[:, 2]); np.add.at(n, (j, i), 1); ok = n > 0; H = np.where(ok, s / np.maximum(n, 1), 0); base = coarse(gx, gz); print('ground cells', ok.mean().round(3), 'laser - survey', np.percentile((H - base)[ok], [5, 50, 95]).round(2))
E_ = np.where(ok, H - base, 0); w = ok.astype(float); F = E_.copy(); W = w.copy()
for sg in (1.2, 3, 8, 24, 70): a, b = gf(E_ * w, sg), gf(w, sg); m = (W < .5) & (b > .02); F[m] = a[m] / b[m]; W[m] = 1
F[W < .5] = 0; H = base + F; edge = np.minimum.reduce([gx - X0, X1 - gx, gz - Z0, Z1 - gz]); H = base + (H - base) * np.clip(edge / 60, 0, 1); H = gf(H, .6)
# Water, level by level.
from shapely.geometry import shape, Polygon, LineString, Point
from shapely import transform, contains_xy
from shapely.ops import unary_union
sh = lambda g: transform(shape(g), lambda a: np.stack(xz(a[:, 0], a[:, 1]), 1)).buffer(0)
OSM = json.load(open('park.json'))['elements']; park = Polygon(json.load(open('parkpoly.json'))).buffer(0); line = lambda e: np.stack(xz([q['lon'] for q in e['geometry']], [q['lat'] for q in e['geometry']]), 1)
water = []
for r in json.load(open('hydro.json')):
    g = sh(r['the_geom'])
    if g.area < 250 or not park.buffer(20).contains(g.representative_point()): continue
    for q in getattr(g, 'geoms', [g]):
        a = grid([q])[::2, ::2] > .5; w9 = P[(P[:, 3] == 9)]; jj, ii = cell(w9); inn = w9[a[jj, ii], 2]; lv = float(np.median(inn)) if len(inn) > 8 else float(np.percentile(H[a], 8)); water.append((q, lv)); print('water', round(q.area), 'm2 at', round(lv, 2), 'c', [round(v) for v in q.centroid.coords[0]])
W = grid([q for q, _ in water]); wd = edt(W[::2, ::2] > .5)
for q, lv in water: a = grid([q])[::2, ::2] > .5; H = np.where(a, lv - .25 - np.clip(wd, 0, 12) * .14, H); near = binary_dilation(a, iterations=3) & ~a; H = np.where(near, np.maximum(H, lv + .12), H)
# What covers the ground.
hw = [e for e in OSM if e['type'] == 'way' and e.get('tags', {}).get('highway') and 'geometry' in e]; loop = set(json.load(open('loop.json'))['ids']); hard, soft, steps = [], [], []
def width(t, d):
    try: return float(str(t.get('width', d)).split(' ')[0])
    except ValueError: return d
for e in hw:
    t = e['tags']; k = t['highway']; a = line(e)
    if e['id'] in loop or t.get('tunnel') not in (None, 'no') or str(t.get('layer', '0')).startswith('-') or t.get('area') == 'yes' or t.get('indoor') == 'yes': continue
    un = t.get('surface') in ('unpaved', 'dirt', 'ground', 'gravel', 'fine_gravel', 'compacted', 'woodchips', 'mulch', 'pebblestone')
    if k == 'bridleway': soft.append((a, width(t, 4.6)))
    elif k in ('footway', 'path', 'steps', 'pedestrian', 'cycleway', 'track'): (soft if un else hard).append((a, width(t, 3.2 if k != 'path' else 2.2)))
roadbed = pickle.load(open('roadbed.pkl', 'rb')); area = [Polygon(line(e)).buffer(0) for e in OSM if e['type'] == 'way' and 'geometry' in e and len(e['geometry']) > 3 and e['geometry'][0] == e['geometry'][-1] and ((e['tags'].get('highway') and e['tags'].get('area') == 'yes') or e['tags'].get('leisure') in ('playground',) or e['tags'].get('surface') in ('asphalt', 'concrete', 'paving_stones', 'sett', 'acrylic', 'rubber', 'concrete:plates') and not e['tags'].get('highway'))]
closed = lambda f: [Polygon(line(e)).buffer(0) for e in OSM if e['type'] == 'way' and 'geometry' in e and len(e['geometry']) > 3 and e['geometry'][0] == e['geometry'][-1] and f(e['tags'])]
drive = grid([], lines=[(np.stack([rx, rz], 1).tolist() + [(rx[0], rz[0])], 1)]); pave = np.maximum(grid([roadbed]), np.maximum(grid(area), grid([], lines=hard)))
dirt = np.maximum(grid([], lines=soft), grid(closed(lambda t: t.get('surface') in ('clay', 'sand', 'dirt', 'woodchips', 'ground') or t.get('natural') == 'sand')))
rock = grid(closed(lambda t: t.get('natural') in ('bare_rock', 'rock') or t.get('surface') == 'rock')); wood = grid(closed(lambda t: t.get('natural') in ('wood', 'scrub'))); lawn = grid(closed(lambda t: t.get('landuse') in ('grass', 'recreation_ground') or t.get('leisure') in ('pitch', 'garden') and t.get('surface') in (None, 'grass'))); pk = grid([park]); beds = grid(closed(lambda t: t.get('landuse') == 'flowerbed' or t.get('leisure') == 'garden'))
print('cover done')
# Trees: every top in the laser scan.
bl = [sh(r['the_geom']) for r in json.load(open('near.json')) if 'the_geom' in r]; roofs = grid(bl)[::2, ::2] > .5; V = P[(P[:, 3] != 9) & (P[:, 3] != 7)]; j, i = cell(V); C = np.full((NZ, NX), -99., np.float32); np.maximum.at(C, (j, i), V[:, 2]); C = np.where(C > -90, C - H, 0); C[binary_dilation(roofs, iterations=2)] = 0; C[(pk[::2, ::2] < .5)] = 0; C[C > 42] = 0; can = gf(C, .9)
yy, xx = np.mgrid[-7:8, -7:8]; tops = np.zeros((NZ, NX), bool)
for lo, hi, r in ((2.2, 6, 1.6), (6, 11, 2.3), (11, 17, 3.1), (17, 24, 3.9), (24, 45, 4.6)): tops |= (can > lo) & (can <= hi) & (can >= maximum_filter(can, footprint=(xx ** 2 + yy ** 2 <= r * r)))
tj, ti = np.nonzero(tops); th = C[tj, ti]; cov = gf((C > 3).astype(np.float32), 5); print('tree tops in the park', len(tj), 'heights', np.percentile(th, [5, 25, 50, 75, 95]).round(1))
ngr = gf(np.where(np.isin(np.arange(1), 0), 0, n), 2.2); al = np.zeros((NZ, NX)); jj, ii = cell(P); np.add.at(al, (jj, ii), 1); dens = ngr / np.maximum(gf(al, 2.2), .01); ever = dens[tj, ti]  # Leafless trees let the laser through to the ground; pines do not.
tx, tz = ti + X0 + .5, tj + Z0 + .5; pav = sdf(np.maximum(pave, W), 6)
for _ in range(9):  # Trunks do not stand on paths, in the water or on the drive.
    d, k = road.query(np.stack([tx, tz], 1)); need = rw[k] / 2 + 1.1; bad = d < need; ux, uz = (tx - rx[k]) / np.maximum(d, .01), (tz - rz[k]) / np.maximum(d, .01); tx = np.where(bad, rx[k] + ux * need, tx); tz = np.where(bad, rz[k] + uz * need, tz); s = map_coordinates(pav, [tz - Z0 - .5, tx - X0 - .5], order=1); gz_, gx_ = map_coordinates(np.gradient(pav, axis=0), [tz - Z0 - .5, tx - X0 - .5], order=1), map_coordinates(np.gradient(pav, axis=1), [tz - Z0 - .5, tx - X0 - .5], order=1); g = np.maximum(np.hypot(gx_, gz_), 1e-4); m = (s > .46) & ~bad; tx = np.where(m, tx - gx_ / g * .8, tx); tz = np.where(m, tz - gz_ / g * .8, tz)
d, k = road.query(np.stack([tx, tz], 1)); s = map_coordinates(pav, [tz - Z0 - .5, tx - X0 - .5], order=1); keep = (d > rw[k] / 2 + .9) & (s < .53); print('kept', keep.mean().round(3)); np.savez('trees.npz', x=tx[keep], z=tz[keep], h=th[keep], ever=ever[keep], d=d[keep])
np.savez('ground.npz', H=H.astype(np.float32), pave=sdf(pave), dirt=sdf(dirt), water=sdf(W), wood=np.clip(cov * .9 + .35 * sdf(wood, 4), 0, 1), park=sdf(pk), lawn=sdf(lawn), rock=sdf(rock, 3), beds=sdf(beds, 3), canopy=can.astype(np.float32), box=[X0, X1, Z0, Z1]); gx2, gz2 = np.meshgrid(np.arange(-4800, 4801, 10.), np.arange(-4800, 4801, 10.)); np.savez('coarse.npz', H=coarse(gx2, gz2).astype(np.float32)); pickle.dump(water, open('water.pkl', 'wb'))
v = lambda a: (np.clip(a, 0, 1) * 255).astype(np.uint8); Image.fromarray(np.dstack([v(sdf(pave)), v(cov), v(sdf(W))])[::2, ::2]).save('cover.png'); Image.fromarray(v((H - 0) / 45)[::2, ::2]).save('height.png')
