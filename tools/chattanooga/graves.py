"""The headstones beside the course, one by one: small bright spots on the grass of a cemetery in the aerial pictures. -> graves.npz: x, z in metres, how wide and which stone.
Usage: graves.py data_dir. Runs after ride.py and before town.py."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glob
from ground import *
from scipy.ndimage import gaussian_filter, maximum_filter
REACH = 210.  # Farther from the road than this nobody sees them.
# Chickamauga's own cemetery is not on the map as one: both sides of its lane.
PLOTS = [Polygon([(4890 + x / 3, 107 + z / 3) for x, z in q]) for q in ([(380, 870), (480, 832), (880, 768), (1190, 762), (1232, 893), (940, 908), (900, 960), (900, 1130), (720, 1190), (720, 1320), (380, 1320)], [(760, 380), (950, 325), (1000, 560), (1050, 715), (780, 728), (755, 580), (705, 480)])]
def aerial(x0, z0, n, m):
    """The picture, n x n points m metres apart. The server stretches every tile north-south a little; this puts it back."""
    X, Z = np.meshgrid(x0 + (np.arange(n) + .5) * m, z0 + (np.arange(n) + .5) * m); O = np.zeros((n, n, 3), np.float32); I, J = np.floor(X / 600).astype(int), np.floor(Z / 600).astype(int)
    for i in np.unique(I):
        for j in np.unique(J):
            f = f'naip/{i}_{j}.jpg'; q = (I == i) & (J == j)
            if not q.any() or not os.path.exists(f): continue
            a = np.asarray(Image.open(f).convert('RGB')).astype(np.float32); u = (X[q] - i * 600) / .3 - .5; v = (Z[q] - j * 600 - 300) / (.3 * MY / MX) + 999.5
            for k in range(3): O[..., k][q] = map_coordinates(a[..., k], [v, u], order=1, mode='nearest')
    return O
def main():
    r = np.load('ride.npz'); ride = cKDTree(np.stack([r['x'], r['z']], 1)); out = []; done = set(); plots = [(q, 'Chickamauga') for q in PLOTS]
    for f in ('cover_n.json', 'cover_c.json', 'cover_s.json'):
        for e in json.load(open(f))['elements']:
            t = e.get('tags', {})
            if (t.get('landuse') == 'cemetery' or t.get('amenity') == 'grave_yard') and len(e.get('geometry') or []) > 3 and e['id'] not in done: done.add(e['id']); plots.append((Polygon(line(e)).buffer(0), t.get('name', '')))
    M_ = .2
    for g, name in plots:
        q = np.array(g.envelope.exterior.coords); d, i = ride.query(q)
        if g.distance(Point(*ride.data[i[d.argmin()]])) > REACH and ride.query(np.array(g.representative_point().coords[0]))[0] > REACH + 200: continue
        g = g.buffer(-.8); x0, z0, x1, z1 = [int(v) for v in g.bounds]; found = []
        for a in range(x0, x1 + 1, 200):
            for b in range(z0, z1 + 1, 200):
                if ride.query([a + 100, b + 100])[0] > REACH + 142: continue
                X0, Z0 = a - 4, b - 4; lx, lz = lean(a + 100, b + 100); p = aerial(X0 - lx, Z0 - lz, 1040, M_)
                grey = p.mean(2); near = gaussian_filter(grey, 1.5 / M_); s = gaussian_filter(grey, .30 / M_) - near; broad = gaussian_filter(grey, 5 / M_); green = gaussian_filter(p[..., 1] - p[..., 2], 1.6 / M_)
                ok = (s == maximum_filter(s, int(1.3 / M_) | 1)) & (s > 9) & (near > 62) & (near < 185) & (green > 6) & (np.abs(broad - near) < 26)
                along = [gaussian_filter(grey, q_) - near for q_ in ((.15 / M_, .7 / M_), (.7 / M_, .15 / M_))]; wide = float(np.mean(along[0][ok] - along[1][ok])) if ok.any() else 0.
                for j, i_ in np.argwhere(ok):
                    x, z = X0 + (i_ + .5) * M_, Z0 + (j + .5) * M_
                    if a <= x < a + 200 and b <= z < b + 200 and g.contains(Point(x, z)) and ride.query([x, z])[0] < REACH: found.append((x, z, s[j, i_], wide))
        if found: across = np.mean([f_[3] for f_ in found]) > 0; print(name, len(found), 'wide east-west' if across else 'wide north-south'); out += [(*f_[:3], across) for f_ in found]
    o = np.array(out); np.savez('graves.npz', x=o[:, 0], z=o[:, 1], bright=o[:, 2], across=o[:, 3]); print(len(o), 'stones')
if __name__ == '__main__': main()
