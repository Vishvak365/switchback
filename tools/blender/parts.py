"""Mesh building blocks. Every part carries a material name and a group (what moves together)."""
from lib import *
class Parts:
    def __init__(s): s.v, s.f, s.uv, s.mat, s.grp, s.mats = [], [], [], [], [], {}
    def add(s, v, f, uv, mat, grp):
        b = sum(len(x) for x in s.v); s.v.append(np.asarray(v, float)); m = s.mats.setdefault(mat, len(s.mats))
        s.f += [[i + b for i in q] for q in f]; s.uv += uv; s.mat += [m] * len(f); s.grp += [grp] * len(v)
    def grid(s, P, mat, grp, close_u=True, close_v=False, caps=(False, False), uvs=(1, 1), flip=False):
        """P[i][j]: i along, j around."""
        P = np.asarray(P, float); n, m, _ = P.shape; F, U = [], []
        for i in range(n if close_v else n - 1):
            for j in range(m if close_u else m - 1):
                a, b, c, d = i * m + j, i * m + (j + 1) % m, (i + 1) % n * m + (j + 1) % m, (i + 1) % n * m + j
                q = [a, d, c, b] if flip else [a, b, c, d]; F.append(q)
                w = {a: (i, j), b: (i, j + 1), c: (i + 1, j + 1), d: (i + 1, j)}; U += [(w[k][1] / (m if close_u else m - 1) * uvs[0], w[k][0] / (n - 1 + close_v) * uvs[1]) for k in q]
        V = P.reshape(-1, 3)
        for e, i in ((caps[0], 0), (caps[1], n - 1)):
            if e:
                k = len(V); V = np.vstack([V, P[i].mean(0)])
                for j in range(m):
                    a, b = i * m + j, i * m + (j + 1) % m; q = [k, b, a] if (i == 0) != flip else [k, a, b]; F.append(q); U += [(.5, .5)] * 3
        s.add(V, F, U, mat, grp)
    def tube(s, path, r, mat, grp, seg=16, caps=(True, True), up=(1, 0, 0), power=2., uvs=(1, 1), close=False):
        """Sweep along a path. r: per point, a radius or (half width across `up`, half depth)."""
        p = np.asarray(path, float); n = len(p); r = [x if hasattr(x, '__len__') else (x, x) for x in (r if hasattr(r, '__len__') and len(r) == n else [r] * n)]
        t = np.roll(p, -1, 0) - np.roll(p, 1, 0) if close else np.gradient(p, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1), 1e-9)[:, None]
        a = np.linspace(0, 2 * np.pi, seg, endpoint=False); sg = lambda x: np.sign(x) * np.abs(x) ** (2 / power); out = []; u = np.asarray(up, float)
        for i in range(n):
            u = u - t[i] * u.dot(t[i]); u = u if np.linalg.norm(u) > 1e-6 else np.cross(t[i], (0., 1., 0.) if abs(t[i][1]) < .9 else (0., 0., 1.)); u /= np.linalg.norm(u); w = np.cross(t[i], u); out.append(p[i] + np.outer(sg(np.cos(a)) * r[i][0], u) + np.outer(sg(np.sin(a)) * r[i][1], w))
        s.grid(out, mat, grp, caps=caps if not close else (False, False), close_v=close, uvs=uvs)
    def lathe(s, prof, c, mat, grp, seg=96, axis=(1, 0, 0), caps=(False, False), uvs=(1, 1), close=False):
        """prof: (offset along axis, radius)."""
        ax = np.asarray(axis, float); ax /= np.linalg.norm(ax); e = np.array([0, 0, 1.]) if abs(ax[2]) < .9 else np.array([0, 1., 0]); e -= ax * e.dot(ax); e /= np.linalg.norm(e); g = np.cross(ax, e); a = np.linspace(0, 2 * np.pi, seg, endpoint=False)
        s.grid([np.asarray(c) + ax * o + np.outer(np.cos(a) * r, e) + np.outer(np.sin(a) * r, g) for o, r in prof], mat, grp, caps=caps, close_v=close, uvs=uvs)
    def rod(s, a, b, r, mat, grp, seg=6): s.tube([a, b], r, mat, grp, seg=seg)
    def box(s, c, h, mat, grp, R=None, bevel=.2):
        """A rounded box as a superellipse loft."""
        R = np.eye(3) if R is None else np.array(R); c = np.asarray(c, float); a = np.linspace(0, 2 * np.pi, 20, endpoint=False); q = .35; sg = lambda x: np.sign(x) * np.abs(x) ** q; o = []
        for z, k in ((-1, 1 - bevel), (-1 + bevel, 1), (1 - bevel, 1), (1, 1 - bevel)): o.append([c + R @ np.array([sg(np.cos(t)) * h[0] * k, sg(np.sin(t)) * h[1] * k, z * h[2]]) for t in a])
        s.grid(o, mat, grp, caps=(True, True))
    def object(s, name, colors=None, sharp=35):
        me = bpy.data.meshes.new(name); V = np.vstack(s.v); me.from_pydata(V.tolist(), [], s.f); me.uv_layers.new(name='UVMap').data.foreach_set('uv', np.asarray(s.uv, np.float32).ravel())
        for m in s.mats: me.materials.append(colors[m] if colors else material(m, (.5, .5, .5)))
        me.polygons.foreach_set('material_index', s.mat); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        for g in sorted(set(s.grp)): o.vertex_groups.new(name=g).add([i for i, x in enumerate(s.grp) if x == g], 1, 'REPLACE')
        # Loose faces know which way they look; only joined surfaces need Blender's guess.
        use = np.zeros(len(V), int); [use.__setitem__(i, use[i] + 1) for f in s.f for i in f]; loose = {k: me.polygons[k].normal.copy() for k, f in enumerate(s.f) if all(use[i] == 1 for i in f)}
        active(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
        for k, n in loose.items():
            if me.polygons[k].normal.dot(n) < 0: me.polygons[k].flip()
        me.update(); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(sharp)); return o
def spline(pts, n):
    """Catmull-Rom through points of any width."""
    p = np.asarray(pts, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); k = len(p) - 3; out = []
    for t in np.linspace(0, k - 1e-9, n):
        i = int(t); f = t - i; a, b, c, d = p[i:i + 4]; out.append(.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return np.array(out)
