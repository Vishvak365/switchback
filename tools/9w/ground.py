"""The ground along the 9W road in seven stretches: heights from the laser surveys, what covers it, and every tree top.
Usage: ground.py data_dir [stretch ...] -> data_dir/g<k>.npz. Metres, x east and z south of 40.985 N 73.93 W."""
import sys, os, json, glob, pickle, numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import map_coordinates, gaussian_filter as gf, distance_transform_edt as edt, maximum_filter, binary_dilation
from scipy.spatial import cKDTree
from shapely.geometry import Polygon, LineString, box
os.chdir(sys.argv[1]); LA0, LO0 = 40.985, -73.93; MY = 111046.; MX = 111320 * np.cos(np.radians(LA0)); STRETCHES, OVER = 7, 225; TIDE = .35
line = lambda e: np.array([((p['lon'] - LO0) * MX, -(p['lat'] - LA0) * MY) for p in e['geometry']])
R = np.load('road.npz'); rx, rz, ry, rw, rs = R['x'], R['z'], R['y'], R['w'], R['style']; N = len(rx); road = cKDTree(np.stack([rx, rz], 1)); river, still, _ = pickle.load(open('water.pkl', 'rb'))
_d = np.load('dem10.npz'); DEM = np.maximum(_d['D'], 0)
def dem(x, z):
    la = LA0 - z / MY; lo = LO0 + x / MX; mx = lo * 20037508.342789 / 180; my = np.log(np.tan((90 + la) * np.pi / 360)) * 6378137; return map_coordinates(DEM, [(_d['y1'] - my) / _d['st'] - .5, (mx - _d['x0']) / _d['st'] - .5], order=1, mode='nearest')
def cut(k): return max(0, k * N // STRETCHES - OVER), min(N - 1, (k + 1) * N // STRETCHES + OVER)
WAYS, COVER = {}, {}
for b in ('nj', 'ny'):
    WAYS |= {e['id']: e for e in json.load(open(f'roads_{b}.json'))['elements'] if 'geometry' in e}; COVER |= {e['id']: e for e in json.load(open(f'cover_{b}.json'))['elements'] if e['type'] == 'way' and 'geometry' in e}
WIDE = dict(motorway=11.5, trunk=11.5, primary=11., secondary=10., tertiary=9., unclassified=7.6, residential=8.2, living_street=6, motorway_link=6., trunk_link=6., primary_link=6., secondary_link=6, service=5.4)
if __name__ == '__main__':
    files = []
    for d in ('NY_SE4', 'USGS_L'):
        for f in glob.glob(d + '/*.npy'):
            a = np.load(f, mmap_mode='r')
            if len(a): files.append((f, a[:, 0].min(), a[:, 0].max(), a[:, 1].min(), a[:, 1].max(), d == 'NY_SE4'))
    for K in ([int(v) for v in sys.argv[2:]] or range(STRETCHES)):
        a, b = cut(K); px, pz = rx[a:b + 1], rz[a:b + 1]; X0, X1 = [int(v // 12) * 12 for v in (px.min() - 470, px.max() + 480)]; Z0, Z1 = [int(v // 12) * 12 for v in (pz.min() - 320, pz.max() + 330)]; NX, NZ = X1 - X0, Z1 - Z0; print(K, 'road', a * 4, b * 4, 'box', NX, NZ, flush=True)
        frame = box(X0 - 30, Z0 - 30, X1 + 30, Z1 + 30); P = []
        for f, x0, x1, z0, z1, ny in files:
            if x1 < X0 or x0 > X1 or z1 < Z0 or z0 > Z1: continue
            p = np.load(f); p = p[(p[:, 0] > X0) & (p[:, 0] < X1) & (p[:, 1] > Z0) & (p[:, 1] < Z1)]; len(p) and P.append(np.c_[p, np.full(len(p), ny, np.float32)])
        P = np.concatenate(P); cell = lambda q, s=1: (((q[:, 1] - Z0) / s).astype(int), ((q[:, 0] - X0) / s).astype(int)); gx, gz = np.meshgrid(np.arange(X0, X1) + .5, np.arange(Z0, Z1) + .5)
        def grid(polys=(), lines=()):
            im = Image.new('L', (NX * 2, NZ * 2)); d = ImageDraw.Draw(im); T = lambda a: [((x - X0) * 2, (z - Z0) * 2) for x, z in a]
            for g in polys:
                if not g.intersects(frame): continue
                g = g.intersection(frame)
                for q in getattr(g, 'geoms', [g]):
                    if q.geom_type != 'Polygon' or q.is_empty: continue
                    d.polygon(T(q.exterior.coords), fill=1)
                    for r in q.interiors: d.polygon(T(r.coords), fill=0)
            for l, w in lines:
                if l[:, 0].max() < X0 or l[:, 0].min() > X1 or l[:, 1].max() < Z0 or l[:, 1].min() > Z1: continue
                d.line(T(l), fill=1, width=max(1, round(w * 2)), joint='curve')
                for x, z in (l[0], l[-1]): d.ellipse(((x - X0) * 2 - w, (z - Z0) * 2 - w, (x - X0) * 2 + w, (z - Z0) * 2 + w), fill=1)
            return np.asarray(im, np.uint8)
        def sdf(a, reach=6.): s = (edt(a > 0) - edt(a == 0)) / 2; return np.clip(s.reshape(NZ, 2, NX, 2).mean((1, 3)) / reach * .5 + .5, 0, 1).astype(np.float32)
        W = grid([river] + [q for q, _ in still]); water = W[::2, ::2] > 0; RIV = grid([river])[::2, ::2] > 0
        # Heights. The newer survey wins where both looked.
        G = P[P[:, 3] == 2]; s, n = np.zeros((2, NZ, NX)), np.zeros((2, NZ, NX))
        for k in (0, 1): g = G[G[:, 5] == k]; j, i = cell(g); np.add.at(s[k], (j, i), g[:, 2]); np.add.at(n[k], (j, i), 1)
        new = gf(np.minimum(n[1], 1), 6) > .05; s, n = np.where(new, s[1], s[0]), np.where(new, n[1], n[0]); ok = (n > 0) & ~water; base = dem(gx, gz); E = np.where(ok, s / np.maximum(n, 1) - base, 0); w = ok.astype(float); F, Q = E.copy(), w.copy()
        for sg in (1.2, 3, 8, 24, 60): u, v = gf(E * w, sg), gf(w, sg); m = (Q < .5) & (v > .015); F[m] = u[m] / v[m]; Q[m] = 1
        F[Q < .5] = 0; H = base + F; edge = np.minimum.reduce([gx - X0, X1 - gx, gz - Z0, Z1 - gz]); H = base + (H - base) * np.clip(edge / 60, 0, 1); H = gf(H, .6); wd = edt(water); near = binary_dilation(water, iterations=4) & ~water
        H = np.where(RIV, TIDE - .5 - np.clip(wd, 0, 20) * .16, np.where(near & (H < TIDE + .3) & binary_dilation(RIV, iterations=4), TIDE + .3, H)); levels = []
        for q, name in still:
            if not q.intersects(frame): continue
            a_ = grid([q])[::2, ::2] > 0
            if a_.sum() < 60: continue
            rim = binary_dilation(a_, iterations=3) & ~a_; lv = float(np.percentile(H[rim], 12)); lv = max(lv - .1, .3); levels.append((q, lv)); H = np.where(a_, lv - .25 - np.clip(wd, 0, 12) * .14, H); H = np.where(rim, np.maximum(H, lv + .1), H)
        # At the creek in Piermont the survey calls roofs and boats ground; the shore there is flat.
        yb = (gx - rx[5816]) ** 2 + (gz - rz[5816]) ** 2 < 75 ** 2; H = np.where(yb & ~water, np.minimum(H, np.clip(base, .8, 3.2)), H)
        # Where a bridge passes over the road the survey calls its deck ground. The road is known, so the ground beside it may rise like a bank and no steeper.
        yc = map_coordinates(H, [rz - Z0 - .5, rx - X0 - .5], order=1, mode='nearest'); inside_ = (rx > X0 + 60) & (rx < X1 - 60) & (rz > Z0 + 60) & (rz < Z1 - 60); high = np.flatnonzero(inside_ & (yc > ry + .3)); high = high[high < N - 24]
        if len(high):
            off_ = np.abs(np.arange(N)[:, None] - high[None]).min(1); m = np.zeros((NZ, NX), bool)
            for i in high: m[max(int(rz[i] - Z0) - 60, 0):int(rz[i] - Z0) + 60, max(int(rx[i] - X0) - 60, 0):int(rx[i] - X0) + 60] = True
            q = np.stack([gx[m], gz[m]], 1); dd, i = road.query(q); lim = ry[i] - .02 + np.clip(dd - rw[i] / 2 - 2.5, 0, None) * .55 + off_[i] * 2.; h_ = H[m]; H[m] = np.minimum(h_, lim); print('  decks taken off the road at', sorted({int(k) * 4 // 40 * 40 for k in high}), 'most %.1f m' % (h_ - H[m]).max())
        # Cover.
        hard, walk = [], []
        for e in WAYS.values():
            t = e['tags']; k = t['highway']; l = line(e)
            if t.get('tunnel') not in (None, 'no', 'building_passage') or t.get('bridge') not in (None, 'no') or t.get('area') == 'yes' or k in ('proposed', 'construction', 'corridor', 'elevator'): continue
            lanes = t.get('lanes', ''); w = WIDE.get(k)
            if w: w = max(w * (.62 if t.get('oneway') == 'yes' and k in ('residential', 'service', 'unclassified') else 1), float(lanes) * 3.5 + (2.5 if k in ('motorway', 'trunk') else .8) if lanes.isdigit() and k != 'service' else 0); w = 3.4 if t.get('service') == 'driveway' else w; hard.append((l, w))
            elif k in ('footway', 'pedestrian', 'steps', 'cycleway'): walk.append((l, 1.7 if k != 'pedestrian' else 4))
            elif k in ('path', 'track'): walk.append((l, 1.5))
        shut = lambda f: [Polygon(line(e)).buffer(0) for e in COVER.values() if len(e['geometry']) > 3 and f(e['tags'])]
        lots = shut(lambda t: t.get('amenity') in ('parking', 'fuel') or t.get('leisure') == 'pitch' and t.get('surface') in ('asphalt', 'acrylic', 'concrete')) + [Polygon(line(e)).buffer(0) for e in WAYS.values() if e['tags'].get('area') == 'yes' and len(e['geometry']) > 3]
        L = np.stack([rx, rz], 1); own = [(L[i:i + 2], float(rw[i])) for i in range(max(0, a - 1), min(N - 1, b + 1))]; pave = grid(lots, hard + own)
        t_ = np.gradient(L, axis=0); t_ /= np.hypot(*t_.T)[:, None]; nrm = np.stack([-t_[:, 1], t_[:, 0]], 1); town = rs == 0
        for sd in (1, -1):
            q = L + nrm * (sd * (rw / 2 + 1.75))[:, None]
            for i in range(a, b):
                if town[i] and town[i + 1]: walk.append((q[i:i + 2], 1.6))
        side = grid([], walk) * (pave == 0)
        homes = [Polygon(line(e)).buffer(0) for e in COVER.values() if 'building' in e['tags'] and len(e['geometry']) > 3]; homes = [h for h in homes if h.intersects(frame)]; roofs = grid(homes)[::2, ::2] > 0
        grass = grid(shut(lambda t: t.get('landuse') in ('grass', 'recreation_ground', 'cemetery') or t.get('leisure') in ('pitch', 'golf_course', 'garden') and t.get('surface') in (None, 'grass'))); rock = grid(shut(lambda t: t.get('natural') in ('bare_rock', 'scree', 'rock'))); sand = grid(shut(lambda t: t.get('natural') in ('sand', 'beach')))
        # Trees: every top close to the road; farther off, one to a small square.
        V = P[P[:, 3] != 9]; j, i = cell(V); C = np.full((NZ, NX), -99., np.float32); np.maximum.at(C, (j, i), V[:, 2]); C = np.where(C > -90, C - H, 0).astype(np.float32); C[binary_dilation(roofs, iterations=2) | water] = 0; C[C > 40] = 0; far = road.query(np.stack([gx[::4, ::4].ravel(), gz[::4, ::4].ravel()], 1))[0].reshape(gx[::4, ::4].shape); far = np.kron(far, np.ones((4, 4), np.float32))[:NZ, :NX]; can = gf(C, .9)
        yy, xx = np.mgrid[-7:8, -7:8]; tops = np.zeros((NZ, NX), bool)
        for lo, hi, r in ((2.4, 6, 1.6), (6, 11, 2.3), (11, 17, 3.1), (17, 24, 3.9), (24, 45, 4.6)): tops |= (can > lo) & (can <= hi) & (can >= maximum_filter(can, footprint=(xx ** 2 + yy ** 2 <= r * r)))
        tops &= far < 235; tj, ti = np.nonzero(tops); th = C[tj, ti]; tx, tz = ti + X0 + .5, tj + Z0 + .5
        S_ = 7; V2 = V[road.query(V[:, :2], distance_upper_bound=235)[0] == np.inf]; ii, jj = ((V2[:, 0] - X0) // S_).astype(int), ((V2[:, 1] - Z0) // S_).astype(int); hh = V2[:, 2] - H[cell(V2)]; bad = (roofs | water)[cell(V2)] | (hh > 40); C7 = np.zeros((NZ // S_ + 1, NX // S_ + 1), np.float32); np.maximum.at(C7, (jj[~bad], ii[~bad]), hh[~bad]); fj, fi = np.nonzero(C7 > 5); rng = np.random.default_rng(100 + K); tx = np.r_[tx, X0 + (fi + rng.uniform(.1, .9, len(fi))) * S_]; tz = np.r_[tz, Z0 + (fj + rng.uniform(.1, .9, len(fi))) * S_]; th = np.r_[th, C7[fj, fi]]
        gd = np.zeros((NZ, NX), np.float32); al = gd.copy(); np.add.at(gd, cell(G), 1); np.add.at(al, cell(P), 1); dens = gf(gd, 2.2) / np.maximum(gf(al, 2.2), .01); inn = (tx > X0 + 3) & (tx < X1 - 3) & (tz > Z0 + 3) & (tz < Z1 - 3); tx, tz, th = tx[inn], tz[inn], th[inn]; ever = dens[(tz - Z0).astype(int), (tx - X0).astype(int)]
        solid = sdf(np.maximum(pave, W)); g0, g1 = np.gradient(solid)
        for _ in range(9):
            d, k = road.query(np.stack([tx, tz], 1)); need = rw[k] / 2 + 1.3; bad = d < need; ux, uz = (tx - rx[k]) / np.maximum(d, .01), (tz - rz[k]) / np.maximum(d, .01); tx = np.where(bad, rx[k] + ux * need, tx); tz = np.where(bad, rz[k] + uz * need, tz); c = [tz - Z0 - .5, tx - X0 - .5]; s = map_coordinates(solid, c, order=1, mode='nearest'); vz, vx = map_coordinates(g0, c, order=1, mode='nearest'), map_coordinates(g1, c, order=1, mode='nearest'); m = np.maximum(np.hypot(vx, vz), 1e-5); st = (s > .52) * .5; tx -= vx / m * st; tz -= vz / m * st
        d, k = road.query(np.stack([tx, tz], 1)); s = map_coordinates(solid, [tz - Z0 - .5, tx - X0 - .5], order=1, mode='nearest'); keep = (d > rw[k] / 2 + 1.1) & (s < .53) & ~((d < rw[k] / 2 + 5) & (np.convolve(R['bridge'], np.ones(5), 'same') > 0)[k])
        cov = gf((np.kron(C7, np.ones((S_, S_), np.float32))[:NZ, :NX] * (far > 235) + maximum_filter(C, 3) * (far <= 235) > 3).astype(np.float32), 5); nearhome = gf(roofs.astype(np.float32), 9); lawn = np.maximum(sdf(grass), np.clip(.5 + (nearhome - .05) * 3, 0, .8) * (cov < .55)); ch = np.where(far <= 235, can, np.kron(C7, np.ones((S_, S_), np.float32))[:NZ, :NX])
        np.savez(f'g{K}.npz', H=H.astype(np.float32), pave=sdf(pave), walk=sdf(side, 3), water=sdf(W), wood=np.clip(cov, 0, 1), lawn=lawn.astype(np.float32), rock=sdf(rock, 3), dirt=sdf(sand), canopy=ch.astype(np.float32), box=[X0, X1, Z0, Z1], span=[a, b], tx=tx[keep], tz=tz[keep], th=th[keep], ever=ever[keep], td=d[keep]); pickle.dump(levels, open(f'ponds{K}.pkl', 'wb'))
        v = lambda a: (np.clip(a, 0, 1) * 255).astype(np.uint8); Image.fromarray(np.dstack([v(np.maximum(sdf(pave) > .5, (sdf(side, 3) > .5) * .6)), v(cov * .6 + roofs * .4), v(water * .7)])[::3, ::3]).save(f'g{K}.png'); print('  trees', keep.sum(), 'ground seen', round(float(ok.mean()), 2), 'height', H.min().round(1), H.max().round(1), 'ponds', len(levels), flush=True)
