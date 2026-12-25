"""The line that a racer takes: out from the arch on the right-hand side, round the loop over Hog Jowl and Cove Road, home on the other side of the same streets, and through transition to the arch again.
Usage: ride.py data_dir repo_dir -> ChattanoogaRoad.swift, ride.npz"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); ROOT = os.path.abspath(sys.argv[2])
import json, zlib, base64
from common import *
from scipy.ndimage import gaussian_filter1d as gf
from scipy.interpolate import splprep, splev
from scipy.spatial import cKDTree
hw = rw / 2; mi = R['mi']; OUT = cKDTree(L2[:NOUT]); START = int(np.abs(mi[:NOUT] - .295).argmin())
# How far right of the middle one rides: on the clean asphalt just inside the white line; in town clear of the gutter and parked cars.
room = np.clip(.9 + (hw - 3) * .4, .9, 1.5); side = np.where(rs == 0, np.minimum(hw - 1.5, 4.6), np.where(hw > 4.7, hw - 2, hw - room)); side = np.where((mi > 1.5) & (mi < 4.4), np.minimum(hw - 1.7, 5.5), side); park = (mi > .52) & (mi < .86); side[park] = hw[park] - 3.3; side = gf(side, 6)
# In town the race has one half of the street: racers who come home ride beside the yellow line against those who go out, with a row of cones between. Where the street is too narrow for that, they have the other lane.
yel = np.full(N, np.nan); Yk = np.isin(R['kind'], (3, 4, 5, 6, 7)); yel[:NOUT] = np.where(Yk[:NOUT].any(1), np.where(Yk, R['off'], -99)[:NOUT].max(1), np.nan); f = np.isfinite(yel[:NOUT]); yel[:NOUT] = gf(np.interp(np.arange(NOUT), np.flatnonzero(f), yel[:NOUT][f]), 7); both = (mi > .32) & (mi < 4.42) & (np.arange(N) < NOUT) & (hw - np.nan_to_num(yel) > 6.6); both = np.convolve(both, np.ones(15), 'same') > 7; home = np.where(both, yel + 1.5, 0); side = np.where(both, np.clip(np.minimum(hw - 1.5, 5.2), yel + 4.9, None), side); side = gf(side, 5)
go = np.arange(START, NOUT); out = L2[go] + RT[go] * side[go][:, None]; yo = ry[go] + banked(go, side[go])
# The way back, laid on the streets of the way out wherever they are the same.
bk = np.arange(NOUT, N); d, near = OUT.query(L2[bk]); same = d < 7.5; lone = np.convolve(~same, np.ones(9), 'same') > 4; lone[np.abs(bk - 20600) > 700] = False; same = ~lone
left = gf(np.where(rs == 0, np.minimum(hw - 1.4, 4.6), np.where(hw > 4.7, hw - 2, hw - room)), 6); left = np.where(both, -home, left); left = gf(left, 7); pb, yb, tag = [], [], []
for i, q, s_ in zip(bk, near, same):
    if s_: p = L2[q] - RT[q] * left[q]; pb.append(p); yb.append(ry[q] + banked(q, -left[q])); tag.append(q)
    else: pb.append(L2[i] + RT[i] * side[i]); yb.append(ry[i] + banked(i, side[i])); tag.append(i)
pb, yb, tag = np.array(pb), np.array(yb), np.array(tag)
print('detour points', int((~same).sum()), 'mi', sorted({float(round(mi[i], 1)) for i in bk[~same]}))
stop = np.flatnonzero(same & (near < int(np.abs(mi[:NOUT] - .262).argmin())))[0]; pb, yb, tag = pb[:stop], yb[:stop], tag[:stop]
# Through the car park where the bikes stand, and back under the bridge to the arch.
px = np.array([[900, 588], [980, 581], [1050, 577], [1082, 583], [1098, 603], [1092, 630], [1066, 646], [1000, 652], [900, 655], [800, 652], [738, 640], [706, 622], [672, 604], [630, 594], [590, 596]], float); turn = np.stack([2939 + px[:, 0] / 3, -19692 + px[:, 1] / 3], 1); turn = turn + lean(*turn.T); g = np.load('g0.npz'); X0, _, Z0, _ = g['box']; hat = lambda p: map_coordinates(g['H'], [p[:, 1] - Z0 - .5, p[:, 0] - X0 - .5], order=1)
c_ = splprep(turn.T, s=0, k=3)[0]; turn = np.stack(splev(np.linspace(0, 1, 220), c_), 1); dd, k = OUT.query(turn); on = np.clip((hw[k] + 1 - dd) / 2, 0, 1); yt = gf(ry[k] * on + hat(turn) * (1 - on), 5) + .03 * (1 - on)
last = OUT.query(turn[-1])[1]; P = np.concatenate([np.c_[out, yo], np.c_[pb, yb], np.c_[turn, yt], np.c_[(L2 + RT * side[:, None])[last + 3:START], (ry + banked(np.arange(N), side))[last + 3:START]]]); tag = np.r_[go, tag, k, np.arange(last + 3, START)]; print('from the bridge to the arch', START - last - 3, 'points; pieces', len(out), len(pb))
s = np.r_[0, np.cumsum(np.hypot(*np.diff(P[:, :2], axis=0).T))]; keep = np.r_[True, np.diff(s) > .01]; s, P, tag = s[keep], P[keep], tag[keep]; Lk = s[-1] + np.hypot(*(P[0, :2] - P[-1, :2])); q = np.arange(0, Lk, 1.); w = lambda c: np.interp(q, np.r_[s, Lk], np.r_[c, c[0]]); sm = lambda c, g: gf(c, g, mode='wrap'); X, Z, Y = sm(w(P[:, 0]), 3.4), sm(w(P[:, 1]), 3.4), sm(w(P[:, 2]), 5); tg = tag[np.searchsorted(s, q, side='right') - 1]
for r in range(120):  # Nobody rides a corner tighter than eight metres.
    h = np.unwrap(np.arctan2(np.gradient(X), -np.gradient(Z))); st_ = np.hypot(np.gradient(X), np.gradient(Z)); m = np.abs(np.gradient(h)) / np.maximum(st_, .05) > 1 / 8.2
    if not m.any(): break
    m = np.clip(gf(m.astype(float), 9) * 12, 0, 1); X, Z = X + m * (sm(X, 4) - X), Z + m * (sm(Z, 4) - Z)
s = np.r_[0, np.cumsum(np.hypot(np.diff(X), np.diff(Z)))]; Lk = s[-1] + np.hypot(X[0] - X[-1], Z[0] - Z[-1]); n = int(round(Lk / 2)); q = np.arange(n) * Lk / n; w = lambda c: np.interp(q, np.r_[s, Lk], np.r_[c, c[0]]); X, Y, Z = w(X), w(Y), w(Z); tg = tg[np.searchsorted(s, q, side='right') - 1]
k = np.flatnonzero((tg >= 20786) & (tg <= 20815)); Y[k] = np.interp(k, [k[0] - 1, k[-1] + 1], [Y[k[0] - 1], Y[k[-1] + 1]]); Y[k[0] - 6:k[-1] + 7] = gf(Y, 1.5, mode='wrap')[k[0] - 6:k[-1] + 7]  # At W 46th the map's line runs on past the corner and comes back; the ground climbs evenly.
dy = np.diff(Y); z4 = gf(Y, 8, mode='wrap'); print('ride km', n * 2 / 1000, 'mi', round(n * 2 / MI, 2), 'climb', np.maximum(dy, 0).sum().round(), 'over 30 m', np.maximum(np.diff(z4), 0).sum().round(), 'steepest', (dy / 2).max().round(3), (dy / 2).min().round(3))
h = np.unwrap(np.arctan2(np.diff(X), -np.diff(Z))); c = np.abs(np.gradient(h)) / 2; tight = np.flatnonzero(c > 1 / 9); print('bends tighter than 9 m', sorted({(int(i) // 20 * 40, round(float(1 / c[max(i - 9, 0):i + 10].max()), 1)) for i in tight})[:30])
# Which window each metre is ridden in.
st = np.where(tg >= NOUT, WINDOWS, np.minimum(tg * WINDOWS // NOUT, WINDOWS - 1)); e = np.flatnonzero(st == WINDOWS); e = e[(tg[e] > 20600) & (tg[e] < 21160)]; assert len(e); lo, hi = max(e.min() - 60, 0), min(e.max() + 60, n); st[lo:hi] = WINDOWS; j = np.flatnonzero((st == WINDOWS) & ((np.arange(n) < lo) | (np.arange(n) >= hi))); st[j] = WINDOWS - 1
for r in range(1, n):  # No flicker between two of them.
    if st[r] != st[r - 1] and r + 40 < n and st[r + 40] == st[r - 1]: st[r] = st[r - 1]
ch = [(0, int(st[0]))] + [(int(i + 1) * 2, int(st[i + 1])) for i in np.flatnonzero(np.diff(st))]; print('stretches', ch)
for f, k in ch: a, b = cut(k); t = tg[(np.arange(n) * 2 >= f) & (st == k)]; t = t[(t >= a - 5000)]; assert ((t > a) | (a == 0)).all() and (t < b).all(), (f, k, t.min(), t.max(), a, b)
C = np.round(np.stack([X, Y, Z], 1) * 100).astype(np.int64); d1 = np.diff(C, axis=0); d2 = np.diff(d1, axis=0, prepend=np.zeros((1, 3), np.int64)); assert abs(d2).max() < 32767; b = base64.b64encode(zlib.compress(d2.astype('<i2').T.copy().tobytes(), 9)[2:-4]).decode(); W = 150
# How the road leans under the wheels, seen the way one rides: thousandths up to the right, every eight metres.
Hx = np.stack([np.gradient(X), np.gradient(Z)], 1); Hx /= np.hypot(*Hx.T)[:, None]; way = np.sign((Hx * TN[tg]).sum(1)); at_ = ((np.stack([X, Z], 1) - L2[tg]) * RT[tg]).sum(1); lean_ = gf(way * (banked(tg, at_ + .5) - banked(tg, at_ - .5)), 5); tilt = np.round(lean_[::4] * 1000).clip(-127, 127).astype(np.int8); print('lean under the wheels', np.percentile(lean_, [1, 5, 50, 95, 99]).round(3)); tb = base64.b64encode(zlib.compress(tilt.tobytes(), 9)[2:-4]).decode()
open(ROOT + '/Kit/Sources/RideCore/ChattanoogaRoad.swift', 'w').write('// Written by tools/chattanooga/ride.py from OpenStreetMap and two public laser surveys. Do not edit.\n/// The half-distance bike course from the river at Chattanooga through north Georgia and back, every two metres, in whole centimetres: x east, y up, z south of 34.88 N, 85.35 W. The first point, then how the steps between points change: all x, then all y, then all z, packed.\nenum ChattanoogaRoad {\n    static let first: (Int, Int, Int) = (%d, %d, %d), count = %d\n    /// From which metre of the ride each stretch of the world is needed.\n    static let stretches: [(from: Double, index: Int)] = %s\n    /// How the road leans under the wheels, thousandths up to the right, every eight metres, packed.\n    static let tilt = "%s"\n    static let steps = """\n' % (*C[0], len(C), '[' + ', '.join('(%d, %d)' % e for e in ch) + ']', tb) + '\n'.join('    ' + b[i:i + W] + '\\' for i in range(0, len(b), W)) + '\n\n    """\n}\n'); print(len(C), 'points', len(b), 'characters')
np.savez('sides.npz', out=side, back=left, both=both, yel=np.nan_to_num(yel)); np.savez('ride.npz', x=X, y=Y, z=Z, tag=tg, st=st)
for nm, m in (('US-27 bridge', .27), ('W 20th', 1.9), ('I-24', 2.78), ('Rail bridge', 3.91), ('St Elmo', 5.21), ('State line', 6.7), ('GA 341 junction', 12.4), ('GA 136', 19.85), ('W Cove', 22.6), ('Cassandra', 23.94), ('Andrews', 26.16), ('Hog Jowl', 28.06), ('Cove Rd', 30.59), ('GA136b', 33.9), ('Chickamauga', 40.41), ('Lee right', 41.12), ('193', 46.06)): i = int(np.abs(np.where(tg < NOUT, mi[np.minimum(tg, N - 1)], 99) - m)[:n * 4 // 5].argmin()); print(nm, i * 2, end=' | ')
