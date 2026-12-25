"""Where the utility poles stand. Wires hang in the laser survey as thin level rows of points with nothing over, under or beside them;
the path that explains most of them is the pole line. Usage: poles.py data_dir -> poles.npz (offset right of the middle for each point of the way out, nan where there are none)"""
import sys, os, glob; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from scipy.spatial import cKDTree
from scipy.ndimage import uniform_filter1d as uf, gaussian_filter1d as g1
import concurrent.futures as cf
T = cKDTree(L2[:NOUT:2])
def one(f):
    a = np.load(f, mmap_mode='r')
    if not len(a): return None
    x0, x1, z0, z1 = a[:, 0].min(), a[:, 0].max(), a[:, 1].min(), a[:, 1].max()
    if T.query(((x0 + x1) / 2, (z0 + z1) / 2))[0] > np.hypot(x1 - x0, z1 - z0) / 2 + 20: return None
    a = np.asarray(a); a = a[a[:, 3] != 2]; d, i = T.query(a[:, :2], distance_upper_bound=20); k = d < 20; a, i = a[k], i[k] * 2; h = a[:, 2] - ry[i]; k = (h > .8) & (h < 16); return np.c_[a[k][:, :2], h[k], a[k][:, 3:5], np.full(k.sum(), i[k])] if k.any() else None
if __name__ == '__main__':
    if not os.path.exists('beside.npy'):
        with cf.ProcessPoolExecutor(4) as e: np.save('beside.npy', np.concatenate([v for v in e.map(one, [f for d in ('USGS_LPC', 'GA_State') for f in glob.glob(d + '/*.npy')], chunksize=40) if v is not None]).astype(np.float32))
    a = np.load('beside.npy'); i = a[:, 5].astype(int); o = ((a[:, :2] - L2[i]) * RT[i]).sum(1); h = a[:, 2]; nb = 72; bi = ((o + 18) / .5).astype(int).clip(0, nb - 1); hb = ((h - 5) / .5).astype(int); M = NOUT // 2 + 1; r = i // 2
    k = (h > 5.2) & (h < 13) & (abs(o) < 18); C = np.zeros((M, nb, 16), np.float32); np.add.at(C, (r[k], bi[k], hb[k].clip(0, 15)), 1); low = np.zeros((M, nb)); q = (h < 4.6) & (abs(o) < 18); np.add.at(low, (r[q], bi[q]), 1); sm = lambda A, ax, n: uf(A, n, axis=ax, mode='constant') * n
    near = sm(sm(C, 1, 3), 2, 3); wide = sm(sm(C, 1, 7), 2, 5); w = ((near > 0) & (wide - near <= 1) & (near <= 14)).any(2) & (low <= 1); s = uf(w.astype(float), 13, axis=0); B = np.arange(nb) * .5 - 18 + .25; edge = rw[:NOUT + 1:2][:M] / 2; ok = (np.abs(B)[None] > (edge + .8)[:, None]) & (np.abs(B) < 14)[None]
    gain = np.where(ok, s - .24, -9.); cost = np.zeros(nb + 1); back = np.zeros((M, nb + 1), np.int16); D = np.abs(np.subtract.outer(np.r_[B, 99], np.r_[B, 99])); step = np.where(D < .1, 0, np.where(D < .6, .12, np.where(D < 90, 4. + .1 * np.minimum(D, 20), 1.6))); step[-1, -1] = 0
    for t in range(M): q = cost[:, None] + step; back[t] = q.argmin(0); cost = q.min(0) - np.r_[gain[t], 0]
    p = np.zeros(M, int); p[-1] = cost.argmin()
    for t in range(M - 1, 0, -1): p[t - 1] = back[t, p[t]]
    off = np.where(p < nb, np.r_[B, 0][p], np.nan); full = np.repeat(off, 2)[:NOUT]; np.savez('poles.npz', off=full); mi = R['mi'][:NOUT]
    print('share with poles by mile', {m: (round(float(np.isfinite(full[(mi >= m) & (mi < m + 1)]).mean()), 2), round(float((full[(mi >= m) & (mi < m + 1)] > 0).mean()), 2)) for m in range(47)}); x = np.isfinite(full); print('all', x.mean().round(2), 'changes of side', int((np.abs(np.diff(np.sign(full[x]))) > 1).sum()))
