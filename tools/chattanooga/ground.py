"""The ground along the course in eighteen windows: heights from the laser surveys, what covers it from maps and aerial pictures, and every tree top.
Usage: ground.py data_dir [window ...] -> data_dir/g<k>.npz"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glob, pickle
from common import *
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter as gf, distance_transform_edt as edt, maximum_filter, binary_dilation, binary_opening, label, percentile_filter, find_objects
from scipy.spatial import cKDTree
from shapely.geometry import Polygon, LineString, Point, box
river, still, creeks = pickle.load(open('water.pkl', 'rb')); LEVEL = 193.2
WIDE = dict(motorway=12.5, trunk=11.5, primary=11., secondary=8., tertiary=7., unclassified=6., residential=6.2, living_street=6, motorway_link=6., trunk_link=6., primary_link=6., secondary_link=6, service=4.6)
def width(t):
    k = t['highway']; w = WIDE.get(k); lanes = t.get('lanes', ''); w = w and (max(w, float(lanes) * 3.5 + (2.5 if k in ('motorway', 'trunk') else .8)) if lanes.isdigit() and k != 'service' else w); return 3.2 if t.get('service') == 'driveway' else w
OWN = set(json.load(open('path.json'))['out'][1]) | set(json.load(open('path.json'))['back'][1]); DECKS = [(line(e), (width(e['tags']) or 4) + 4 if 'highway' in e['tags'] else 9) for e in list(WAYS.values()) + list(COVER.values()) if e['tags'].get('bridge') not in (None, 'no') and ('highway' in e['tags'] or 'railway' in e['tags']) and e['id'] not in OWN]
def picture(X0, X1, Z0, Z1):
    """The aerial picture on the window's own metres."""
    gx, gz = np.meshgrid(np.arange(X0, X1, .5) + .25, np.arange(Z0, Z1, .5) + .25); by = lean(gx, gz); gx, gz = gx - by[..., 0], gz - by[..., 1]; O = np.zeros((*gx.shape, 3), np.float32); got = np.zeros(gx.shape, bool)
    for d, s, n in (('wide', 1200, 1000), ('naip', 600, 2000)):
        px = s / n
        for i in range(int(np.floor(X0 / s)), int(np.floor(X1 / s)) + 1):
            for j in range(int(np.floor(Z0 / s)), int(np.floor(Z1 / s)) + 1):
                f = f'{d}/{i}_{j}.jpg'
                if not os.path.exists(f): continue
                a = np.asarray(Image.open(f).convert('RGB')).astype(np.float32); a0, a1, b0, b1 = max(X0, i * s), min(X1, i * s + s), max(Z0, j * s), min(Z1, j * s + s)
                if a0 >= a1 or b0 >= b1: continue
                q = slice(int((b0 - Z0) * 2), int((b1 - Z0) * 2)), slice(int((a0 - X0) * 2), int((a1 - X0) * 2)); c = [(gz[q] - j * s - s / 2) / (px * MY / MX) + n / 2 - .5, (gx[q] - i * s) / px - .5]; O[q] = np.stack([map_coordinates(a[..., k], c, order=1, mode='nearest') for k in range(3)], 2); got[q] = True
    h, w = O.shape[:2]; return O.reshape(h // 2, 2, w // 2, 2, 3).mean((1, 3)), got[::2, ::2]
def lane(e, I, open_, X0, Z0):
    """What a side lane is made of, as the picture shows it: 'dirt', 'grass' where there is nothing to see, or None: paved, or hidden by trees."""
    t = e['tags']; l = line(e)
    if t.get('surface') in ('unpaved', 'gravel', 'dirt', 'ground', 'fine_gravel', 'compacted'): return 'dirt'
    if t.get('surface') or t.get('service') == 'parking_aisle' or len(l) < 2: return None
    g = LineString(l); s = np.arange(2, g.length - 1, 2.)
    if len(s) < 8: return None
    p = np.array([g.interpolate(v).coords[0] for v in s]); d = np.gradient(p, axis=0); d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]; n = np.stack([-d[:, 1], d[:, 0]], 1); o = np.arange(-8, 8.1, .5); q = p[:, None] + n[:, None] * o[None, :, None]; j, i = ((q[..., 1] - Z0) * 1).astype(int), ((q[..., 0] - X0) * 1).astype(int); ok = (j >= 0) & (i >= 0) & (j < I.shape[0]) & (i < I.shape[1]); c = np.where(ok[..., None], I[np.clip(j, 0, I.shape[0] - 1), np.clip(i, 0, I.shape[1] - 1)], 0); see = ok & open_[np.clip(j, 0, I.shape[0] - 1), np.clip(i, 0, I.shape[1] - 1)]
    row = see.mean(1) > .75
    if row.sum() < max(6, .3 * len(s)): return None
    m = np.median(c[row], 0); mid = np.abs(o) < 4.2; b = np.array([m[np.abs(o - v) <= 1].mean(0) for v in o]); w = b[:, 0] - b[:, 2]; lum = b.mean(1); score = lum - 1.2 * w; k = np.flatnonzero(mid)[score[mid].argmax()]; side = np.abs(o - o[k]) > 4; stand = score[k] - np.median(score[side])
    return 'grass' if stand < 7 else 'dirt' if w[k] > 21 else None
def under_road(H, X0, Z0, a, b):
    """The ground under the course itself lies at the height that was measured for the road, bridges aside."""
    q = np.arange(a, b + 1)[~binary_dilation(R['bridge'][a:b + 1], iterations=6)]; q = q[np.r_[True, np.diff(q) == 1]]; H = H.copy()
    for o in np.arange(-8, 8.1, .4):
        m = q[abs(o) < rw[q] / 2 + 1]
        for f_ in (0, .25, .5, .75):
            p = L2[m] + f_ * (L2[np.minimum(m + 1, N - 1)] - L2[m]) + RT[m] * o; j, i = (p[:, 1] - Z0).astype(int), (p[:, 0] - X0).astype(int); k = (j >= 0) & (i >= 0) & (j < H.shape[0]) & (i < H.shape[1]) & (np.hypot(*(p - L2[m]).T) < 12); H[j[k], i[k]] = (ry[m] + banked(m, o))[k] - .03
    return H
if __name__ == '__main__':
    files = []
    for d in ('USGS_LPC', 'GA_State'):
        for f in glob.glob(d + '/*.npy'):
            a = np.load(f, mmap_mode='r')
            if len(a): files.append((f, a[:, 0].min(), a[:, 0].max(), a[:, 1].min(), a[:, 1].max(), d == 'GA_State'))
    for K in ([int(v) for v in sys.argv[2:]] or range(WINDOWS + 1)):
        a, b = cut(K); px, pz = rx[a:b + 1], rz[a:b + 1]; road = cKDTree(L2[a:b + 1]); edge_ = 400 if K < 3 or K == WINDOWS else 330; X0, X1 = [int(v // 12) * 12 for v in (px.min() - edge_, px.max() + edge_ + 10)]; Z0, Z1 = [int(v // 12) * 12 for v in (pz.min() - edge_, pz.max() + edge_ + 10)]; NX, NZ = X1 - X0, Z1 - Z0; frame = box(X0 - 30, Z0 - 30, X1 + 30, Z1 + 30); P = []
        for f, x0, x1, z0, z1, ga in files:
            if x1 < X0 or x0 > X1 or z1 < Z0 or z0 > Z1: continue
            p = np.load(f); p = p[(p[:, 0] > X0) & (p[:, 0] < X1) & (p[:, 1] > Z0) & (p[:, 1] < Z1)]; len(p) and P.append(np.c_[p, np.full(len(p), ga, np.float32)])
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
        far = road.query(np.stack([gx[::4, ::4].ravel(), gz[::4, ::4].ravel()], 1))[0].reshape(gx[::4, ::4].shape); far = np.kron(far, np.ones((4, 4), np.float32))[:NZ, :NX]
        own_ = LineString(L2[a:b + 1]).buffer(9); W = grid([river] + [q for q, _ in still]); water = W[::2, ::2] > 0; RIV = grid([river])[::2, ::2] > 0
        # Heights. Where both states looked, the newer survey of Georgia wins.
        G = P[P[:, 3] == 2]; s, n = np.zeros((2, NZ, NX)), np.zeros((2, NZ, NX))
        for k in (0, 1): g = G[G[:, 5] == k]; j, i = cell(g); np.add.at(s[k], (j, i), g[:, 2]); np.add.at(n[k], (j, i), 1)
        spans = grid([], DECKS)[::2, ::2] > 0; new = gf(np.minimum(n[1], 1), 6) > .05; s, n = np.where(new, s[1], s[0]), np.where(new, n[1], n[0]); ok = (n > 0) & ~water & ~spans; base = dem(gx, gz); D = np.where(ok, s / np.maximum(n, 1) - base, 0)
        # Georgia's survey counts some roofs as ground. The coarse map of the whole country does not: what stands up from it under a building, or as a lump the size of one, is no hill.
        under = binary_dilation(grid([q for q in (Polygon(line(e)).buffer(0) for e in COVER.values() if len(e["geometry"]) > 3 and "building" in e["tags"]) if q.intersects(frame)])[::2, ::2] > 0, iterations=3); full = gf(D * ok, 1.5) / np.maximum(gf(ok.astype(float), 1.5), .05); lumps, nl = label(full > 1.1); size = np.bincount(lumps.ravel()); small = np.isin(lumps, [k for k, v in enumerate(find_objects(lumps), 1) if (top := full[v][lumps[v] == k].max()) > 4 or size[k] < 900 and max(q.stop - q.start for q in v) < 42 and top > 1.9])
        ok &= ~((under & (D > .5)) | binary_dilation(small, iterations=2) & (D > .4)); D = np.where(ok, D, 0); print('  lumps', nl, 'taken off', int(small.sum()), 'm2')
        w = ok.astype(float); F, Q = D.copy(), w.copy()
        for sg in (1.2, 3, 8, 24, 60): u, v = gf(D * w, sg), gf(w, sg); m = (Q < .5) & (v > .015); F[m] = u[m] / v[m]; Q[m] = 1
        F[Q < .5] = 0; H = base + F; rim_ = np.minimum.reduce([gx - X0, X1 - gx, gz - Z0, Z1 - gz]); H = base + (H - base) * np.clip(rim_ / 60, 0, 1); H = gf(H, .6); wd = edt(water); near = binary_dilation(water, iterations=4) & ~water
        H = np.where(RIV, LEVEL - .5 - np.clip(wd, 0, 20) * .16, np.where(near & (H < LEVEL + .3) & binary_dilation(RIV, iterations=4), LEVEL + .3, H)); levels = []
        for q, name in still:
            if not q.intersects(frame): continue
            a_ = grid([q])[::2, ::2] > 0
            if a_.sum() < 40: continue
            rim = binary_dilation(a_, iterations=3) & ~a_; lv = float(np.percentile(H[rim], 12)) - .1; levels.append((q, lv)); H = np.where(a_, lv - .25 - np.clip(wd, 0, 12) * .14, H); H = np.where(rim, np.maximum(H, lv + .1), H)
        # Where a bridge passes over the road the survey calls its deck ground. The road is known, so the ground beside it may rise like a bank and no steeper.
        yc = map_coordinates(H, [pz - Z0 - .5, px - X0 - .5], order=1, mode='nearest'); high = np.flatnonzero(yc > ry[a:b + 1] + .7); high = high[~R['bridge'][a:b + 1][high]]
        if len(high):
            off_ = np.abs(np.arange(len(px))[:, None] - high[None]).min(1); m = np.zeros((NZ, NX), bool)
            for i in high: m[max(int(pz[i] - Z0) - 60, 0):int(pz[i] - Z0) + 60, max(int(px[i] - X0) - 60, 0):int(px[i] - X0) + 60] = True
            q = np.stack([gx[m], gz[m]], 1); dd, i = road.query(q); lim = ry[a:b + 1][i] - .02 + np.clip(dd - rw[a:b + 1][i] / 2 - 2.5, 0, None) * .55 + off_[i] * 2. + np.abs(bank[a:b + 1][i]) * rw[a:b + 1][i] / 2; h_ = H[m]; H[m] = np.minimum(h_, lim); print('  decks taken off the road at mi', sorted({float(np.round(R['mi'][a + k], 1)) for k in high}), 'most %.1f m' % (h_ - H[m]).max())
        H = under_road(H, X0, Z0, a, b)
        # Cover: streets and lots from the map, then every other grey or bare place that the picture shows.
        I, got = picture(X0, X1, Z0, Z1); clear = got & (I.mean(2) >= 88); hard, walk, dirt, made = [], [], [], {'dirt': 0, 'grass': 0}; rails = [(line(e), 3.4) for e in COVER.values() if e['tags'].get('railway') in ('rail', 'disused') and e['tags'].get('bridge') in (None, 'no') and e['tags'].get('tunnel') in (None, 'no')]
        for e in WAYS.values():
            t = e['tags']; k = t['highway']; l = line(e)
            if t.get('tunnel') not in (None, 'no', 'building_passage') or t.get('bridge') not in (None, 'no') or t.get('area') == 'yes' or k in ('proposed', 'construction', 'corridor', 'elevator'): continue
            w = width(t)
            kind = lane(e, I, clear, X0, Z0) if k == 'service' and e['id'] not in OWN else None
            if kind: made[kind] += 1; dirt += [(l, 2.6)] * (kind == 'dirt')
            elif w: hard.append((l, w))
            elif k in ('footway', 'pedestrian', 'steps', 'cycleway'): walk.append((l, 1.7 if k == 'footway' else 3.2 if k == 'cycleway' else 4))
            elif k in ('path', 'track'): walk.append((l, 1.5))
        shut = lambda f: [Polygon(line(e)).buffer(0) for e in COVER.values() if len(e['geometry']) > 3 and f(e['tags'])]
        lots = shut(lambda t: t.get('amenity') in ('parking', 'fuel') or t.get('leisure') == 'pitch' and t.get('surface') in ('asphalt', 'acrylic', 'concrete')) + [Polygon(line(e)).buffer(0) for e in WAYS.values() if e['tags'].get('area') == 'yes' and len(e['geometry']) > 3]
        homes = [h for h in shut(lambda t: 'building' in t) if h.intersects(frame)]; roofs = grid(homes)[::2, ::2] > 0; roof2 = binary_dilation(roofs, iterations=2)
        V = P[P[:, 3] != 9]; j, i = cell(V); C = np.full((NZ, NX), -99., np.float32); np.maximum.at(C, (j, i), V[:, 2]); C = np.where(C > -90, C - H, 0).astype(np.float32); C[C > 42] = 0; tall = gf((C > 1.6).astype(np.float32), 1.) > .25
        lum = I.mean(2); ex = 2 * I[..., 1] - I[..., 0] - I[..., 2]; warm = I[..., 0] - I[..., 2]; dark = lum < 88; open_ = got & ~dark & ~tall & ~roof2 & ~water
        paved = grid(lots, hard); own = [(L2[i:i + 2], float(rw[i])) for i in range(max(0, a - 1), min(N - 1, b + 1))]; flat = binary_dilation(paved[::2, ::2] > 0, iterations=2)
        gw, ge = (np.median(warm[open_ & (paved[::2, ::2] > 0) & (far > 4)]), np.median(ex[open_ & (paved[::2, ::2] > 0) & (far > 4)])) if (open_ & (paved[::2, ::2] > 0)).sum() > 500 else (8, 4)
        grey = open_ & (np.abs(warm - gw) < 13) & (np.abs(ex - ge) < 11) & (lum > 105); grey = binary_opening(gf(grey.astype(np.float32), .8) > .5, iterations=1); lab, nl = label(grey); size = np.bincount(lab.ravel()); grey &= (size > 60)[lab]; bare = open_ & ~grey & (lum > 178) & (ex < ge + 16) & ~flat; bare = binary_opening(gf(bare.astype(np.float32), .8) > .5, iterations=1); lab, nl = label(bare); size = np.bincount(lab.ravel()); bare &= (size > 40)[lab]
        pave = np.maximum(grid(lots, hard + own), np.kron(grey & (far > 9), np.ones((2, 2), np.uint8))); town = rs == 0
        # Maps draw the course's own streets as broad lines a little to one side. Only what goes on past three metres from its edge, a drive or a lot, is paved beside it.
        jj, ii = np.nonzero(pave & (np.kron(far < 16, np.ones((2, 2), bool)))); p = np.stack([X0 + (ii + .5) / 2, Z0 + (jj + .5) / 2], 1); _, k = road.query(p); k += a; u = ((p - L2[k]) * RT[k]).sum(1); o_ = np.abs(u) - rw[k] / 2; m = (o_ > .1) & (o_ < 3); q = p[m] + (RT[k] * np.sign(u)[:, None] * (3.5 - o_)[:, None])[m]; jq, iq = np.clip(((q[:, 1] - Z0) * 2).astype(int), 0, NZ * 2 - 1), np.clip(((q[:, 0] - X0) * 2).astype(int), 0, NX * 2 - 1); lone = pave[jq, iq] == 0; pave[jj[m][lone], ii[m][lone]] = 0; pave = np.maximum(pave, grid([], own))
        for sd in (1, -1):
            q = L2 + RT * (sd * (rw / 2 + 1.75))[:, None]
            for i in range(a, min(b, N - 1)):
                if town[i] and town[i + 1]: walk.append((q[i:i + 2], 1.6))
        side = grid([], walk) * (pave == 0)
        grass = grid(shut(lambda t: t.get('landuse') in ('grass', 'recreation_ground', 'cemetery') or t.get('leisure') in ('pitch', 'golf_course', 'garden', 'park') and t.get('surface') in (None, 'grass'))); sand = np.maximum(grid(shut(lambda t: t.get('natural') == 'sand')), np.kron(bare & (far > 7), np.ones((2, 2), np.uint8))); sand = np.maximum(sand, grid([], dirt) * (pave == 0)); rail = grid([], rails) * (pave == 0)
        # Trees: every top close to the road; farther off, one to a small square.
        C[roof2 | water] = 0; C[(pave[::2, ::2] > 0) & (C < 3)] = 0; can = gf(C, .9); yy, xx = np.mgrid[-7:8, -7:8]; tops = np.zeros((NZ, NX), bool); REACH = 150
        for lo, hi, r in ((1.9, 6, 1.5), (6, 11, 2.2), (11, 17, 3.0), (17, 24, 3.8), (24, 45, 4.6)): tops |= (can > lo) & (can <= hi) & (can >= maximum_filter(can, footprint=(xx ** 2 + yy ** 2 <= r * r)))
        tops &= far < REACH; tj, ti = np.nonzero(tops); th = C[tj, ti]; tx, tz = ti + X0 + .5, tj + Z0 + .5
        S_ = 8; hh = V[:, 2] - H[cell(V)]; m = (far[cell(V)] >= REACH) & ~(roof2 | water)[cell(V)] & (hh < 42); V2, hh = V[m], hh[m]; ii, jj = ((V2[:, 0] - X0) // S_).astype(int), ((V2[:, 1] - Z0) // S_).astype(int); CB = np.zeros((NZ // S_ + 1, NX // S_ + 1), np.float32); np.maximum.at(CB, (jj, ii), hh); rng = np.random.default_rng(100 + K); seen = np.zeros_like(CB); j, i = cell(P); np.add.at(seen, (j // S_, i // S_), 1); cj, ci = np.mgrid[0:CB.shape[0], 0:CB.shape[1]]; none = (gf(seen, 2) < 1.5); lost = none & (canopy(X0 + ci * S_ + 4, Z0 + cj * S_ + 4) > rng.uniform(25, 75, CB.shape)); free = ~(roof2 | water | (pave[::2, ::2] > 0)); free = np.pad(free, ((0, CB.shape[0] * S_ - NZ), (0, CB.shape[1] * S_ - NX)))[4::S_, 4::S_]; CB = np.where(none, np.where(lost & free, rng.uniform(11, 21, CB.shape), 0), CB).astype(np.float32); fj, fi = np.nonzero(CB > 5); tx = np.r_[tx, X0 + (fi + rng.uniform(.1, .9, len(fi))) * S_]; tz = np.r_[tz, Z0 + (fj + rng.uniform(.1, .9, len(fi))) * S_]; th = np.r_[th, CB[fj, fi]]
        gd = np.zeros((NZ, NX), np.float32); al = gd.copy(); np.add.at(gd, cell(G), 1); np.add.at(al, cell(P), 1); dens = gf(gd, 2.2) / np.maximum(gf(al, 2.2), .01); inn = (tx > X0 + 3) & (tx < X1 - 3) & (tz > Z0 + 3) & (tz < Z1 - 3); tx, tz, th = tx[inn], tz[inn], th[inn]; at_ = (tz - Z0).astype(int), (tx - X0).astype(int); ever = dens[at_]
        solid = sdf(np.maximum(pave, W)); g0, g1 = np.gradient(solid); lw = rw[a:b + 1]; lb = np.convolve(R['bridge'], np.ones(5), 'same')[a:b + 1] > 0
        for _ in range(9):
            d, k = road.query(np.stack([tx, tz], 1)); need = lw[k] / 2 + 1.3; bad = d < need; ux, uz = (tx - px[k]) / np.maximum(d, .01), (tz - pz[k]) / np.maximum(d, .01); tx = np.where(bad, px[k] + ux * need, tx); tz = np.where(bad, pz[k] + uz * need, tz); c = [tz - Z0 - .5, tx - X0 - .5]; s = map_coordinates(solid, c, order=1, mode='nearest'); vz, vx = map_coordinates(g0, c, order=1, mode='nearest'), map_coordinates(g1, c, order=1, mode='nearest'); m = np.maximum(np.hypot(vx, vz), 1e-5); st = (s > .52) * .5; tx -= vx / m * st; tz -= vz / m * st
        d, k = road.query(np.stack([tx, tz], 1)); s = map_coordinates(solid, [tz - Z0 - .5, tx - X0 - .5], order=1, mode='nearest'); keep = (d > lw[k] / 2 + 1.1) & (s < .53) & ~((d < lw[k] / 2 + 5) & lb[k]); at_ = np.clip((tz - Z0).astype(int), 0, NZ - 1), np.clip((tx - X0).astype(int), 0, NX - 1); blur = gf(ex, 1.6); green = blur[at_] - 0.
        big = np.kron(CB, np.ones((S_, S_), np.float32))[:NZ, :NX]; cov = gf((big * (far >= REACH) + maximum_filter(C, 3) * (far < REACH) > 3).astype(np.float32), 4); nearhome = gf(roofs.astype(np.float32), 9); lawn = np.maximum(sdf(grass), np.clip(.5 + (nearhome - .04) * 3, 0, .8) * (cov < .55)); ch = np.where(far < REACH, can, big)
        # The colour of open ground compared with the window's own middle colour: hay, pasture, worn earth. Autumn's brown is left out; only what differs from place to place stays.
        o = open_ & ~grey & (paved[::2, ::2] == 0) & (cov < .5); w = gf(o.astype(np.float32), 3.) + 1e-4; tint = np.stack([gf(I[..., k] * o, 3.) / w for k in range(3)], 2); mean = np.median(I[o], 0) if o.sum() > 100 else np.array([128.] * 3); tint = (np.maximum(tint, 20) / mean) ** .75; have = np.clip(w * 6, 0, 1)[..., None]; tint = np.clip(tint * have + (1 - have), .45, 1.9)
        np.savez(f'g{K}.npz', H=H.astype(np.float32), pave=sdf(pave), walk=sdf(side, 3), water=sdf(W), wood=np.clip(cov, 0, 1), lawn=lawn.astype(np.float32), rock=sdf(rail, 3), dirt=sdf(sand), canopy=ch.astype(np.float32), tint=tint[2::4, 2::4].astype(np.float32), box=[X0, X1, Z0, Z1], span=[a, b], tx=tx[keep], tz=tz[keep], th=th[keep], ever=ever[keep], green=green[keep], td=d[keep]); pickle.dump(levels, open(f'ponds{K}.pkl', 'wb'))
        v = lambda a: (np.clip(a, 0, 1) * 255).astype(np.uint8); Image.fromarray(np.concatenate([np.dstack([v(np.maximum(sdf(pave) > .5, (sdf(side, 3) > .5) * .6)), v(cov * .6 + roofs * .4), v(water * .7 + (sdf(sand) > .5) * .5)]), I.astype(np.uint8), v(tint / 2)], 1)[::3, ::3]).save(f'g{K}.jpg'); print(K, 'mi %.1f-%.1f' % (R['mi'][a], R['mi'][min(b, N - 1)]), 'box', NX, NZ, 'trees', keep.sum(), 'ground seen %.2f' % ok.mean(), 'height %.0f %.0f' % (H.min(), H.max()), 'ponds', len(levels), 'grey %.3f bare %.3f' % (grey.mean(), bare.mean()), 'lanes of', seen, flush=True)
