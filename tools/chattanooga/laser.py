"""The road seen in laser light. Every return of the surveys says how bright the thing was that it hit: asphalt is dark, paint and grass are bright, and tree shade makes no difference. From that come the yellow line, the lanes and the edge of the asphalt along the whole course.
Usage: laser.py data_dir -> laser.npz. Fetches the brightness of the points beside the road (public USGS data, half a gigabyte) the first time."""
import sys, os, io, glob, time, urllib.request, warnings; import numpy as np; import concurrent.futures as cf
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter1d as gf, median_filter
os.chdir(sys.argv[1]); warnings.simplefilter('ignore'); LA0, LO0 = 34.88, -85.35; MY = 110940.; MX = 111320 * np.cos(np.radians(LA0)); E = 20037508.342789244; HOST = 'https://s3-us-west-2.amazonaws.com/usgs-lidar-public/'; SURVEY = {'USGS_LPC': 'USGS_LPC_TN_27County_blk4_2015_LAS_2018', 'GA_State': 'GA_Statewide_B1_2018'}
z = np.load('strip.npz'); P, r = z['P'][::4], z['r'][::4]; N = 23060; P, r = P[:N], r[:N]; BACK = 74132 // 4; T = cKDTree(P)
def fetch(f):
    import laspy
    if (T.query(np.asarray(np.load(f, mmap_mode='r')[:, :2]), distance_upper_bound=16)[0] < 16).sum() < 4: return np.zeros((0, 6), np.float32)
    for i in range(6):
        try: b = urllib.request.urlopen(urllib.request.Request(HOST + SURVEY[f.split('/')[0]] + '/ept-data/' + f.split('/')[1][:-4] + '.laz', headers={'User-Agent': 'switchback-map-builder/1.0'}), timeout=90).read(); break
        except OSError: time.sleep(1.5 * (i + 1))
    l = laspy.read(io.BytesIO(b)); x, y = np.asarray(l.x), np.asarray(l.y); lon = x / E * 180; lat = np.degrees(2 * np.arctan(np.exp(y / E * np.pi)) - np.pi / 2); X, Z = (lon - LO0) * MX, -(lat - LA0) * MY; k = (T.query(np.stack([X, Z], 1), distance_upper_bound=16)[0] < 16) & (np.asarray(l.classification) == 2); return np.stack([X, Z, np.asarray(l.z), np.asarray(l.intensity), np.asarray(l.point_source_id), np.zeros(len(X))], 1)[k].astype(np.float32)
if not os.path.exists('bright.npy'):
    with cf.ThreadPoolExecutor(16) as e: np.save('bright.npy', np.concatenate(list(e.map(fetch, glob.glob('USGS_LPC/*.npy') + glob.glob('GA_State/*.npy')))))
A = np.load('bright.npy'); g = np.zeros(len(A), np.float32)
for p in np.unique(A[:, 4]): k = A[:, 4] == p; g[k] = A[k, 3] / max(np.median(A[k, 3]), 1)  # Each flight line has a scale of its own.
d = .25; V = np.arange(-14, 14.01, d); X = np.full((N, len(V)), np.nan, np.float32); B = cKDTree(A[:, :2])
for i in range(N):
    k = np.array(B.query_ball_point(P[i], 15.5), int)
    if not len(k): continue
    o = A[k, :2] - P[i]; m = np.abs(o @ np.array([r[i][1], -r[i][0]])) < 6; j = np.round((o[m] @ r[i] + 14) / d).astype(int); q = (j >= 0) & (j < len(V)); j, k = j[q], k[m][q]; X[i] = np.bincount(j, g[k], minlength=len(V)) / np.bincount(j, minlength=len(V))
ok = np.isfinite(X); w = gf(ok.astype(np.float32), 1.2, axis=0); X = gf(np.where(ok, X, 0), 1.2, axis=0) / np.maximum(w, 1e-3); X[w < .05] = np.nan
# The lanes: the darkest band with bright on both sides and paint in the middle that runs on without a jump. Best path over place and half width.
L = np.log(np.maximum(X, .02)); f = np.nan_to_num(L); G = np.isfinite(L).astype(np.float32); cs = lambda a: np.concatenate([np.zeros((N, 1), np.float32), np.cumsum(a, 1)], 1); F, G = cs(f), cs(G); col = np.arange(len(V))
def mean(a, b): lo, hi = np.clip(col + a, 0, len(V)), np.clip(col + b, 0, len(V)); n = G[:, hi] - G[:, lo]; return np.where(n > .6 * (b - a), (F[:, hi] - F[:, lo]) / np.maximum(n, 1), np.nan)
right = np.nan_to_num(np.clip(mean(0, 5) - mean(-3, 0), -.5, 1.3)); left = np.nan_to_num(np.clip(mean(-4, 1) - mean(1, 4), -.5, 1.3)); band = mean(-9, 10); rid = np.nan_to_num(np.clip(mean(-1, 2) - (mean(-4, -1) + mean(2, 5)) / 2, -.3, .7))
cc, hh = np.arange(-7.25, 7.26, d), np.arange(2.5, 6.51, d); ic = np.round((cc + 14) / d).astype(int); S = np.stack([left[:, ic - k] + right[:, ic + k] for k in np.round(hh / d).astype(int)], 1); S += .8 * np.maximum.reduce([rid[:, ic + j] for j in (-2, -1, 0, 1, 2)])[:, None]; S -= .35 * (np.nan_to_num(band)[:, ic] - np.nanmin(band, axis=1, keepdims=True))[:, None]; S = np.nan_to_num(S)
q = np.arange(40950 // 4, 41800 // 4); known = np.interp(q * 4, [40950, 41220, 41250, 41280, 41320, 41360, 41390, 41420, 41450, 41480, 41540, 41600, 41700, 41800], [1.4, 1.3, 2.8, 3, 2.6, 3.1, 3.1, 2, .5, -.3, 0, 1, 1.3, .8]); S[q] -= 6. * (np.abs(cc[None] - known[:, None]) > .9)[:, None]  # By mile 25.7 the asphalt is pale and a ditch beside it is dark: followed by eye.
D = np.zeros_like(S[0]); who = np.zeros((N,) + D.shape, np.int16); moves = [(a, b, .5 * abs(a) + .18 * abs(b) + .25 * (abs(b) == 2)) for a in (-1, 0, 1) for b in (-2, -1, 0, 1, 2)]; nh, nc = D.shape; part = lambda a, n: (slice(max(a, 0), n + min(a, 0)), slice(max(-a, 0), n + min(-a, 0)))
for i in range(N):
    if i == BACK: D[:] = D.max(); who[i] = -1; D = D + S[i]; continue
    new = np.full(D.shape, -1e9, np.float32)
    for m, (a, b, p) in enumerate(moves): t = np.full(D.shape, -1e9, np.float32); (y1, y0), (x1, x0) = part(a, nh), part(b, nc); t[y1, x1] = D[y0, x0] - p; u = t > new; new[u] = t[u]; who[i][u] = m
    D = new + S[i]; D -= D.max()
h, c = np.zeros(N, int), np.zeros(N, int); h[-1], c[-1] = np.unravel_index(D.argmax(), D.shape)
for i in range(N - 1, 0, -1): m = who[i, h[i], c[i]]; a, b = moves[m][:2] if m >= 0 else (0, 0); h[i - 1], c[i - 1] = h[i] - a, c[i] - b
c = cc[c]
# The yellow line within that band, to a few centimetres.
e = .125; u = np.arange(-1.5, 1.51, e); n = len(u); s = gf(np.stack([np.interp(c[i] + u, V, rid[i]) for i in range(N)]), 1.5, axis=0) - .06 * u * u; D = np.zeros(n); back = np.zeros((N, n), int); at = np.arange(n)
for i in range(N):
    step = (c[i] - c[i - 1]) / e if i else 0; t = np.stack([np.where((at + j >= 0) & (at + j < n), D[np.clip(at + j, 0, n - 1)], -1e9) - .02 * abs(j - step) for j in range(-18, 19)]); k = t.argmax(0); D = t[k, at] + s[i]; back[i] = np.clip(at + k - 18, 0, n - 1)
p = np.zeros(N, int); p[-1] = D.argmax()
for i in range(N - 1, 0, -1): p[i - 1] = back[i, p[i]]
fine = np.array([(lambda a, b, q: 0 if a - 2 * b + q >= 0 else np.clip(.5 * (a - q) / (a - 2 * b + q), -.5, .5))(*[s[i, np.clip(p[i] + o, 0, n - 1)] for o in (-1, 0, 1)]) for i in range(N)]); yel = c + u[p] + fine * e
# How far it is from there to where the lane ends on either side: at the white line, or where there is none at the grass.
v = np.arange(0, 7.01, .05); W = np.full((N, 2), np.nan)
for i in range(N):
    a = [np.interp(yel[i] + q * v, V, X[i]) for q in (-1, 1)]; dark = np.nanmedian(np.concatenate([b[(v > .75) & (v < 2.)] for b in a]))
    for q in (0, 1):
        out = np.nanpercentile(a[q][(v > 3) & (v < 6.)], 75) if np.isfinite(a[q][(v > 3) & (v < 6.)]).any() else np.nan; m = np.flatnonzero((v > 1.8) & (a[q] > dark + .4 * (out - dark)))
        if out > dark * 1.25 and len(m): W[i, q] = v[m[0]]
np.savez('laser.npz', yel=yel, score=s[np.arange(N), p], left=W[:, 0], right=W[:, 1], X=X, V=V); print('lane ends measured at %.0f %%' % (np.isfinite(W).mean() * 100), 'medians', np.nanmedian(W, 0))
