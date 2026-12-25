"""Finds, for every vertex of the ICT-FaceKit head, the matching place in a MakeHuman skin photo. Writes ict/skin_{b}.npz.
Marked points pull the MakeHuman head onto the ICT head, then the surfaces settle on each other."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import *; from mathutils.bvhtree import BVHTree; import json, pickle, sys
ICT = SCRATCH + '/ict/'; MH = SCRATCH + '/mh/'
def mh(target):
    V, T, F, on = [], [], [], False
    for l in open(MH + 'base.obj'):
        s = l.split()
        if not s: continue
        if s[0] == 'v': V.append(s[1:4])
        elif s[0] == 'vt': T.append(s[1:3])
        elif s[0] == 'g': on = s[1] == 'body'
        elif s[0] == 'f' and on: F.append([[int(q) - 1 for q in c.split('/')[:2]] for c in s[1:]])
    V = np.array(V, float); T = np.array(T, float)
    for l in open(MH + target):
        s = l.split()
        if len(s) == 4 and s[0][0] != '#': V[int(s[0])] += [float(q) for q in s[1:]]
    tri = [[f[0], f[k], f[k + 1]] for f in F for k in range(1, len(f) - 1)]; A = np.array(tri); return V, T, A[:, :, 0], A[:, :, 1]
def rbf(P, Q, lam):
    n = len(P); K = np.linalg.norm(P[:, None] - P[None], axis=2) + np.eye(n) * -lam; B = np.c_[np.ones(n), P]; M = np.zeros((n + 4, n + 4)); M[:n, :n] = K; M[:n, n:] = B; M[n:, :n] = B.T; W = np.linalg.solve(M, np.r_[Q, np.zeros((4, 3))])
    return lambda X: np.concatenate([np.linalg.norm(x[:, None] - P[None], axis=2) @ W[:n] + np.c_[np.ones(len(x)), x] @ W[n:] for x in np.array_split(X, max(1, len(X) // 4000))])
half = lambda e: {36: e[0], 39: e[1], 37: e[2], 38: e[3], 41: e[4], 40: e[5], 31: (158, 186), 32: (170, 187), 48: (139, 238), 49: (155, 222), 50: (172, 213), 58: (167, 274), 59: (150, 262), 60: (145, 239), 61: (165, 240)}
MIR = {36: 45, 39: 42, 37: 44, 38: 43, 41: 46, 40: 47, 31: 35, 32: 34, 48: 54, 49: 53, 50: 52, 58: 56, 59: 55, 60: 64, 61: 63}
EYE = dict(f=((84, 97), (134, 102), (98, 86), (120, 87), (98, 107), (120, 107)), m=((90, 96), (135, 100), (102, 85), (120, 87), (102, 108), (120, 108)))
for b, tg in (('f', 'caucasian-female-young.target'), ('m', 'caucasian-male-young.target')):
    V, T, FV, FT = mh(tg); px = half(EYE[b]); px.update({MIR[k]: (362 - q[0], q[1]) for k, q in list(px.items())}); px.update({27: (181, 92), 28: (181, 115), 29: (181, 140), 30: (181, 165), 33: (181, 188), 51: (181, 216), 57: (181, 274), 62: (181, 240)})
    Z = np.load(ICT + 'ict.npz'); g = Z['neutral'].astype(float); lm = json.load(open(ICT + 'x/vertex_indices.json'))['idx_to_landmark_verts']; tuv = T[FT]; P, Q = [], []
    for k, (u, v) in px.items():
        X, Y = 1620 + v, 870 + 369 - u; q = np.array([X / 2048, 1 - Y / 2048]); a, c, d = tuv[:, 0], tuv[:, 1], tuv[:, 2]; den = (c[:, 1] - d[:, 1]) * (a[:, 0] - d[:, 0]) + (d[:, 0] - c[:, 0]) * (a[:, 1] - d[:, 1]) + 1e-15; w0 = ((c[:, 1] - d[:, 1]) * (q[0] - d[:, 0]) + (d[:, 0] - c[:, 0]) * (q[1] - d[:, 1])) / den; w1 = ((d[:, 1] - a[:, 1]) * (q[0] - d[:, 0]) + (a[:, 0] - d[:, 0]) * (q[1] - d[:, 1])) / den; w = np.c_[w0, w1, 1 - w0 - w1]; i = int(np.argmax(w.min(1)))
        if w[i].min() < -.02: continue
        P.append(w[i] @ V[FV[i]]); Q.append(g[lm[k]])
    P, Q = np.array(P), np.array(Q); print('SIDE', b, P[0].round(2), Q[0].round(2)); s = np.sqrt(((Q - Q.mean(0)) ** 2).sum() / ((P - P.mean(0)) ** 2).sum()); V = V * s; P = P * s; f = rbf(P, Q, .02); near = V[:, 1] > P[:, 1].min() - 9; W = V.copy(); shift = Q.mean(0) - P.mean(0); W[near] = f(V[near])
    fc = pickle.load(open(ICT + 'topo.pkl', 'rb')); skinf = [q for q in fc['F'][:11144]]; tree = BVHTree.FromPolygons(g.tolist(), skinf); isl = (tuv[:, :, 0].min(1) > .63) & (tuv[:, :, 1].min(1) > .145) & (tuv[:, :, 1].max(1) < .84); used = np.unique(FV[(near[FV]).all(1) & isl]); rng = np.random.default_rng(1)
    pick = used[rng.permutation(len(used))][:900]; core = P.copy(); coreQ = Q.copy()
    for it, maxd in enumerate((2.5, 1.5, 1.0)):
        A, B = [], []
        for i in pick:
            h, n, _, d = tree.find_nearest(Vector(W[i]))
            if h is not None and d < maxd and np.linalg.norm(core - V[i], axis=1).min() > .5: A.append(V[i]); B.append(np.array(h))
        f = rbf(np.r_[core, A], np.r_[coreQ, B], (.8, .3, .1)[it]); W[near] = f(V[near]); print('FIT', b, it, len(A))
    hf = isl & (near[FV]).all(1) & (V[FV][:, :, 1].min(1) > P[:, 1].min() - 8); back = BVHTree.FromPolygons(W.tolist(), FV[hf].tolist()); fi = np.nonzero(hf)[0]; uv = np.zeros((11248, 2)); dist = np.zeros(11248)
    for i in range(11248):
        h, n, k, d = back.find_nearest(Vector(g[i])); t = fi[k]; a, c, e = W[FV[t]]; h = np.array(h); v0, v1, v2 = c - a, e - a, h - a; d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1; dn = d00 * d11 - d01 * d01 + 1e-15; y = (d11 * d20 - d01 * d21) / dn; z = (d00 * d21 - d01 * d20) / dn; uv[i] = np.array([1 - y - z, y, z]) @ T[FT[t]]; dist[i] = d
    np.savez(ICT + f'skin_{b}.npz', uv=uv, dist=dist); print('DIST', b, np.percentile(dist[:9409], [50, 90, 99]).round(3))
