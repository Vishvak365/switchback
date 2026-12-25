"""Shapes for the towns along the course: walls, roofs, beams. The same vertex as the other surveyed roads."""
import math, re, numpy as np, mapbox_earcut as ear
from shapely.geometry import Polygon, Point
from shapely.geometry.polygon import orient
MASONRY, ROW, WHITE, GLASS, STONE, WALL, WOOD, HOUSE, WIRE, STEEL, BRIDGE, PAINT = 0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12
# Colours of the painted style: what lies flat on the road or is made of one colour.
WHITE_, YELLOW, ORANGE, BLACK, BLUE, BROWN, IRON, RED, GREEN, TRACK, PALE = range(11)
DT = np.dtype([('p', '<f4', 3), ('uv', '<f4', 2), ('h', '<f2', 2), ('n', 'i1', 4), ('s', 'u1', 4)])
class Mesh:
    def __init__(s, o): s.V, s.I, s.nv, s.o = [], [], 0, np.array([o[0], 0, o[1]], float)
    def add(s, p, uv, h, n, st, tri):
        p = np.asarray(p, float) - s.o; a = np.zeros(len(p), DT); a['p'] = p; a['uv'] = uv; a['h'] = h; n = np.broadcast_to(n, (len(p), 3)); a['n'][:, :3] = np.round(np.asarray(n) * 127); a['s'] = st; s.V.append(a); s.I.append(np.asarray(tri, np.uint32).ravel() + s.nv); s.nv += len(p)
    def quads(s, q, uv, h, st):
        """q: n x 4 x 3 corners, in order round each face; lit from both sides by the shader."""
        q = np.asarray(q, float); n = np.cross(q[:, 1] - q[:, 0], q[:, 3] - q[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); m = len(q); s.add(q.reshape(-1, 3), np.asarray(uv, float).reshape(-1, 2), h, np.repeat(n, 4, 0), st, np.arange(m)[:, None] * 4 + [0, 1, 2, 0, 2, 3])
    def walls(s, co, y0, y1, base, H, st):
        a, b = co[:-1], co[1:]; L = np.linalg.norm(b - a, axis=1); k = L > .05; a, b, L = a[k], b[k], L[k]; m = len(a)
        if not m: return
        q = np.zeros((m, 4, 3)); q[:, 0, [0, 2]] = q[:, 3, [0, 2]] = a; q[:, 1, [0, 2]] = q[:, 2, [0, 2]] = b; q[:, :2, 1] = y0; q[:, 2:, 1] = y1; uv = np.zeros((m, 4, 2)); uv[:, 1, 0] = uv[:, 2, 0] = L; uv[:, :, 1] = q[:, :, 1] - base; h = np.zeros((m * 4, 2)); h[:, 0] = H; h[:, 1] = np.repeat(L, 4); n = np.stack([(b - a)[:, 1] / L, np.zeros(m), -(b - a)[:, 0] / L], 1); s.add(q.reshape(-1, 3), uv.reshape(-1, 2), h, np.repeat(n, 4, 0), st, np.arange(m)[:, None] * 4 + [0, 1, 2, 0, 2, 3])
    def tris(s, t, st, h=(0, 0)):
        t = np.asarray(t, float); n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); L = np.linalg.norm(n, axis=1); k = L > 1e-4; t, n = t[k], n[k] / L[k][:, None]; f = n[:, 1] < 0; n[f] *= -1
        if len(t): s.add(t.reshape(-1, 3), t.reshape(-1, 3)[:, [0, 2]], h, np.repeat(n, 3, 0), st, np.arange(len(t) * 3))
    def flat(s, q, y, st, h=(0, 0)):
        v, t = cutup(q); s.tris(np.stack([v[:, 0], np.full(len(v), y), v[:, 1]], 1)[t], st, h)
    def beam(s, a, b, w, d, st, up=(0, 1, 0)):
        """A square bar from a to b."""
        a, b = np.asarray(a, float), np.asarray(b, float); t = b - a; L = np.linalg.norm(t); t = t / max(L, 1e-6); u = np.asarray(up, float); u = u - t * u.dot(t); u = u if np.linalg.norm(u) > .05 else np.array([1., 0, 0]) - t * t[0]; u /= np.linalg.norm(u); r = np.cross(t, u); c = [r * w / 2 * i + u * d / 2 * j for i, j in ((1, 1), (-1, 1), (-1, -1), (1, -1))]; q = [[a + c[i], b + c[i], b + c[(i + 1) % 4], a + c[(i + 1) % 4]] for i in range(4)]; s.quads(q, [[(0, 0), (L, 0), (L, w), (0, w)]] * 4, [0, 0], st)
def cutup(q):
    rs = [np.array(r.coords)[:-1] for r in [q.exterior, *q.interiors]]; v = np.concatenate(rs); return v, ear.triangulate_float64(v, np.cumsum([len(r) for r in rs]).astype(np.uint32)).reshape(-1, 3)
def hipped(M, q, y, slope, st, tone=(0, 0)):
    """A roof that rises from every eave at the same slope: insets of the plan, one above the other."""
    lo, hi = 0., 30.
    for _ in range(12): m = (lo + hi) / 2; lo, hi = (m, hi) if not q.buffer(-m, join_style=2).is_empty else (lo, m)
    r = lo; n = max(int(math.ceil(r / 1.6)), 1); cur, d0 = q, 0.
    for i in range(n):
        d1 = r * (i + 1) / n * (.995 if i == n - 1 else 1); inn = q.buffer(-d1, join_style=2); ring = cur.difference(inn) if not inn.is_empty else cur
        for g in getattr(ring, 'geoms', [ring]):
            if g.geom_type != 'Polygon' or g.area < .02: continue
            v, t = cutup(g); d = np.array([q.exterior.distance(Point(p)) for p in v]); s_ = np.stack([v[:, 0], y + np.minimum(d, r) * slope, v[:, 1]], 1); M.tris(s_[t], st, tone)
        cur, d0 = inn, d1
        if inn.is_empty: break
    return r * slope
def gabled(M, q, y, slope, st, wall, base, H, tone=(0, 0)):
    c = np.array(q.minimum_rotated_rectangle.exterior.coords)[:4]
    if np.hypot(*(c[1] - c[0])) < np.hypot(*(c[2] - c[1])): c = np.roll(c, -1, 0)
    a, b, cc, d = c; w = np.hypot(*(cc - b)) / 2; up = w * slope; u = (b - a) / np.hypot(*(b - a)); v = (d - a) / np.hypot(*(d - a)); o = .38; m0, m1 = (a + d) / 2, (b + cc) / 2; at = lambda p, h: (p[0], y + h, p[1]); e0, e1 = m0 - u * o, m1 + u * o
    M.quads([[at(a - u * o - v * o, -o * slope), at(b + u * o - v * o, -o * slope), at(e1, up), at(e0, up)], [at(d - u * o + v * o, -o * slope), at(cc + u * o + v * o, -o * slope), at(e1, up), at(e0, up)]], [[(0, 0), (9, 0), (9, 5), (0, 5)]] * 2, tone, st)
    for p, r_, m, n in ((a, d, m0, -u), (b, cc, m1, u)): L = 2 * w; M.add([at(p, -.02), at(r_, -.02), at(m, up)], [(0, y - base), (L, y - base), (L / 2, y - base + up)], [H + up, L], (n[0], 0, n[1]), wall, [0, 1, 2])
    return up
def num(s, d=None): m = re.match(r"\s*([\d.]+)", str(s or '')); return float(m.group(1)) if m else d
def ribbon(M, p, y, w, st, lift=.0):
    """A strip of a width along a line, lying on heights y."""
    p = np.asarray(p, float); t = np.gradient(p, axis=0); t /= np.maximum(np.hypot(*t.T), 1e-6)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], 1) * (np.asarray(w) / 2 if np.ndim(w) == 0 else np.asarray(w)[:, None] / 2); a, b = p - r, p + r; f = lambda q: np.stack([q[:, 0], y + lift, q[:, 1]], 1); A, B = f(a), f(b); s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; ww = np.ones(len(p)) * w
    M.quads(np.stack([A[:-1], A[1:], B[1:], B[:-1]], 1), np.stack([np.stack([s[:-1], s[1:], s[1:], s[:-1]], 1), np.stack([0 * ww[:-1], 0 * ww[1:], ww[1:], ww[:-1]], 1)], 2), [0, 0], st)
def along(l, step):
    """A line cut into even steps, with the metres of each point."""
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(l, axis=0).T))]; n = max(int(round(s[-1] / step)), 1); q = np.linspace(0, s[-1], n + 1); return np.stack([np.interp(q, s, l[:, k]) for k in (0, 1)], 1), q
