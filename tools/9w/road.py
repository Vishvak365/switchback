"""The 9W road from Fort Lee to Nyack Beach: line and streets from OpenStreetMap, height from two laser surveys. Usage: road.py data_dir -> road.npz
data_dir holds line.npy (centre line every 2 m; x east, z south of 40.985 N 73.93 W), near.npy (laser points within 12 m: x, z, y, class, return, survey), path.json and roads_*.json."""
import sys, json, itertools, numpy as np, os
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter1d as g1, median_filter
os.chdir(sys.argv[1]); L = np.load('line.npy'); W = {}
for b in ('nj', 'ny'): W |= {e['id']: e for e in json.load(open(f'roads_{b}.json'))['elements']}
LA0, LO0 = 40.985, -73.93; MY = 111046.; MX = 111320 * np.cos(np.radians(LA0)); xz = lambda g: np.stack([(np.array([p['lon'] for p in g]) - LO0) * MX, -(np.array([p['lat'] for p in g]) - LA0) * MY], 1)
# Corners of the map's line become bends that a bike can ride.
P = np.stack([g1(L[:, k], 2.2, mode='nearest') for k in (0, 1)], 1); d = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; q = np.arange(0, d[-1], 4.); X = np.stack([np.interp(q, d, P[:, k]) for k in (0, 1)], 1); N = len(X)
# Height: the middle of the ground points under the tyres (not decks: the Mario Cuomo Bridge passes over River Road), bridges bridged, bumps of the survey smoothed away.
A = np.load('near.npy'); A = A[A[:, 3] == 2]; y = np.full(N, np.nan)
for s, reach in ((1, 2.6), (0, 2.6), (1, 4.2), (0, 4.2)):  # Where parked cars or trees left few points, look a little wider.
    p = A[A[:, 5] == s]; t = cKDTree(p[:, :2])
    for i, k in enumerate(t.query_ball_point(X, reach)):
        if np.isnan(y[i]) and len(k) > 4: y[i] = np.median(p[k, 2])
names, lanes, bridge, kind = np.full(N, '', object), np.full(N, 2.), np.zeros(N, bool), np.full(N, '', object); T = cKDTree(X)
for w, _ in itertools.groupby(json.load(open('path.json'))['out'][1]):
    t = W[w]['tags']; g = xz(W[w]['geometry']); s = np.linspace(0, 1, max(int(np.hypot(*np.diff(g, axis=0).T).sum() / 2), 2)); c = np.r_[0, np.cumsum(np.hypot(*np.diff(g, axis=0).T))]; g = np.stack([np.interp(s * c[-1], c, g[:, k]) for k in (0, 1)], 1); dd, i = T.query(g); i = np.unique(i[dd < 4]); names[i] = t.get('name') or 'Park lane'; kind[i] = t['highway']; lanes[i] = float(t.get('lanes', 2)); bridge[i] |= 'bridge' in t
for i in range(N): names[i] = names[i] or names[i - 1]
known = ~np.isnan(y) & ~bridge; full = np.interp(q, q[known], y[known]); odd = np.abs(full - median_filter(full, 9)) > 1.2;  # Gaps are filled from their neighbours first, or the road next to a gap looks wrong and a hilltop is lost.
bad = np.isnan(y) | (np.convolve(bridge | odd, np.ones(3), 'same') > 0); y = np.interp(q, q[~bad], y[~bad]); y = g1(y, 3.2)
# Kerb to kerb, metres, by street. Lanes add up where the map gives them.
S9 = {'Sylvan Avenue', 'Palisades Boulevard', 'Route 9W', 'Highland Avenue'}; WID = {'Historic Park Road': 6.4, 'Hudson Terrace': 11.4, 'East Palisade Avenue': 12.5, 'Valentine Avenue': 8.6, 'Ferdon Avenue': 8.0, 'Bridge Street': 8.4, 'Piermont Avenue': 8.4, 'River Road': 7.0, 'Burd Street': 9.4, 'South Broadway': 11.0, 'North Broadway': 9.6, 'Park lane': 5.8}
main = np.array([n in S9 for n in names]); w = np.where(main, np.where(lanes >= 4, lanes * 3.35 + 1.4, lanes * 3.4 + 4.6), [WID.get(n, 8.) for n in names]); w = g1(median_filter(w, 5), 5)
style = np.where(main & (lanes < 4), 1, np.where(np.isin(names.astype(str), ['River Road', 'Park lane', 'Historic Park Road']), 2, 0))  # 0 kerbs, 1 shoulders, 2 a narrow lane.
np.savez('road.npz', x=X[:, 0], z=X[:, 1], y=y, w=w, lanes=lanes, style=style, bridge=bridge, names=names.astype(str))
g = np.diff(y) / 4; print('points', N, 'km', (N - 1) * 4 / 1000, 'climb', np.maximum(np.diff(y), 0).sum().round(), np.maximum(-np.diff(y), 0).sum().round(), 'steepest %.1f %.1f' % (g.max() * 100, g.min() * 100), 'at', g.argmax() * 4, g.argmin() * 4)
hd = np.unwrap(np.arctan2(np.diff(X[:, 0]), -np.diff(X[:, 1]))); c = np.abs(np.diff(hd)) / 4; print('tightest bend radius', 1 / c.max(), 'at', c.argmax() * 4)
