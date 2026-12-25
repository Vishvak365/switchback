"""Hair as layered cards. Each card carries about a dozen strands, cut out and lit in the shader (kind 5). Cards follow a combed flow over the head.
uv.x = card number + position across, uv.y = root to tip. `density` thins the cards for the coarser meshes and widens those that stay."""
from rider_build import *
from mathutils.bvhtree import BVHTree
def hairline(r, long=False):
    """Metres above the hairline, on the unposed head. Under it is skin."""
    y, x = r[:, 1], np.abs(r[:, 0]); ys = [-.16, -.112, -.092, -.074, -.062, -.050, -.046, -.040, -.012, -.007, .004, .018, .06]; zs = [1.664, 1.650, 1.628, 1.604, 1.572, 1.560, 1.585, 1.606, 1.606, 1.548, 1.516, 1.503, 1.500]
    zs[:3] = [1.634, 1.625, 1.613]
    if long: zs[:3] = [1.634, 1.625, 1.613]; zs[3:7] = [1.606, 1.594, 1.588, 1.594]; zs[9:] = [1.560, 1.528, 1.514, 1.511]
    return r[:, 2] - np.interp(y, ys, zs) - .22 * x * ss(-.01, .02, y)
BROW = [None, None]  # Five points along each brow, from the nose outwards. head.py knows them.
class Cards:
    def __init__(s): s.v, s.n, s.f, s.uv, s.w, s.occ, s.sway, s.mat, s.id = [], [], [], [], [], [], [], [], 0
    def strip(s, P, side, N, width, occ, sway, bones, mat=0):
        """P: points root to tip. side: unit vectors across. width, occ, sway: per point. bones: per point {name: weight}."""
        b = len(s.v); n = len(P)
        for i in range(n):
            for k in (-1, 1): s.v.append(P[i] + side[i] * width[i] * .5 * k); s.n.append(N[i]); s.occ.append(occ[i]); s.sway.append(sway[i]); s.w.append(bones[i])
        for i in range(n - 1):
            a = b + 2 * i; s.f.append((a, a + 1, a + 3, a + 2)); s.mat.append(mat); v0, v1 = i / (n - 1), (i + 1) / (n - 1); s.uv += [(s.id + .02, v0), (s.id + .98, v0), (s.id + .98, v1), (s.id + .02, v1)]
        s.id = (s.id + 1) % 1021
    def tube(s, P, R, up, occ, sway, bones, mat, seg=12):
        b = len(s.v); n = len(P); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]
        for i in range(n):
            u = up - T[i] * up.dot(T[i]); u /= np.linalg.norm(u); w = np.cross(T[i], u)
            for j in range(seg): a = 2 * math.pi * j / seg; d = math.cos(a) * u + math.sin(a) * w * .85; s.v.append(P[i] + d * R[i]); s.n.append(d / np.linalg.norm(d)); s.occ.append(occ[i]); s.sway.append(sway[i]); s.w.append(bones[i])
        for i in range(n - 1):
            for j in range(seg): a, c = b + i * seg + j, b + i * seg + (j + 1) % seg; s.f.append((a, c, c + seg, a + seg)); s.mat.append(mat); s.uv += [(s.id + j / seg * 6, i / (n - 1)), (s.id + (j + 1) / seg * 6, i / (n - 1)), (s.id + (j + 1) / seg * 6, (i + 1) / (n - 1)), (s.id + j / seg * 6, (i + 1) / (n - 1))]
    def object(s, name, mats):
        me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, q)) for q in s.v], [], s.f); me.uv_layers.new(name='UVMap').data.foreach_set('uv', np.asarray(s.uv, np.float32).ravel())
        for m in mats: me.materials.append(m)
        me.polygons.foreach_set('material_index', s.mat); me.polygons.foreach_set('use_smooth', [True] * len(s.f)); N = np.asarray(s.n, float); N /= np.linalg.norm(N, axis=1)[:, None]; me.normals_split_custom_set_from_vertices([tuple(q) for q in N]); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        for g in sorted({k for w in s.w for k in w}):
            vg = o.vertex_groups.new(name=g)
            for i, w in enumerate(s.w):
                if w.get(g, 0) > .003: vg.add([i], w[g], 'REPLACE')
        o['occ'] = [float(q) for q in s.occ]; o['sway'] = [float(q) for q in s.sway]; return o
def scalp(arm, o, mats, long, density=1., seed=3):
    """Hair on the head. long: combed back into the tie. Otherwise a short cut that lies down towards the neck."""
    me = o.data; R, T = frame_of(arm, 'head'); P = coords(me).astype(float); r = np.empty(len(P) * 3, np.float32); me.attributes['rest'].data.foreach_get('vector', r); r = r.reshape(-1, 3); h = hairline(r, long)
    if rp.BODY == 'f': h = np.empty(len(P), np.float32); me.attributes['g_hair'].data.foreach_get('value', h); h = h.astype(float)
    rng = np.random.default_rng(seed)
    me.calc_loop_triangles(); F = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get('vertices', F); F = F.reshape(-1, 3); F = F[(r[F][:, :, 2] > 1.44).all(1) & (np.abs(r[F][:, :, 0]).max(1) < .13)]; bvh = BVHTree.FromPolygons(P.tolist(), F.tolist())
    c = r[F].mean(1); ear = (np.abs(c[:, 0]) > .0765) & (c[:, 1] > -.058) & (c[:, 1] < -.004) & (c[:, 2] > 1.515) & (c[:, 2] < 1.606); inside = (h[F].min(1) > -.003) & ~ear & (r[F][:, :, 1].min(1) > -.150); Fi = F[inside]; ci = c[inside]
    A = np.linalg.norm(np.cross(P[Fi[:, 1]] - P[Fi[:, 0]], P[Fi[:, 2]] - P[Fi[:, 0]]), axis=1); A *= np.where(ci[:, 2] > 1.625, .75 if long else .55, 1.) * np.where(h[Fi].mean(1) < .020, 2.6 if long else 2., 1.); pick = rng.choice(len(Fi), int((1150 if long else 1400) * density), p=A / A.sum()); pick = [t for t in pick if ci[t][2] < 1.605] if rp.BODY == 'f' else pick; C = Cards(); wide = density ** -.62
    head = lambda q: (np.asarray(q, float) * rp.SC * S) @ R.T + T; tie = head((0, .046, 1.543)); down = R @ np.array([0, .30, -.95]); back = R @ np.array([0, 1., -.12]); mid = head((0, -.03, 1.58))
    for t in pick:
        a = rng.dirichlet((1, 1, 1)); p = a @ P[Fi[t]]; rr = a @ r[Fi[t]]; hh = a @ h[Fi[t]]; layer = rng.uniform(.0006, .0040 if long else .0055); top = ss(1.60, 1.65, rr[2]); jitter = rng.normal(0, .10 if long else .20); L = rng.uniform(.045, .085) if long else rng.uniform(.014, .026) * (1 + .8 * top); L *= float(ss(-.004, .016, hh)) * .55 + .45
        n = 5 if density > .5 else 3; pts, ns, sd = [], [], []; q = Vector(p); lift = rng.uniform(0, .0022)
        for i in range(n):
            hit, nn, _, _ = bvh.find_nearest(q); nn = np.array(nn); nn = nn if nn.dot(np.array(hit) - mid) > 0 else -nn; goal = (tie - np.array(hit)) if long else (back * top + down * (1 - top)); far = np.linalg.norm(goal); d = goal - nn * goal.dot(nn); d /= max(np.linalg.norm(d), 1e-6); w = np.cross(nn, d); d = d * math.cos(jitter) + w * math.sin(jitter); u = i / (n - 1); out = layer * min(1, .25 + u * 3) + (0 if long else lift * u * u * 1.6)
            pts.append(np.array(hit) + nn * out); ns.append(nn * .92 + d * .1); sd.append(np.cross(nn, d)); step = L / (n - 1)
            if long and far < step * 1.2: step = far * .5
            q = Vector(np.array(hit) + d * step)
        edge = float(ss(.002, .020, hh)); wd = rng.uniform(.0060, .0095) * wide * (1 if long else .85) * (.40 + .60 * edge); pinch = [min(1, .35 + np.linalg.norm(tie - x) / .035) if long else 1 - .25 * i / (n - 1) for i, x in enumerate(pts)]; C.strip(np.array(pts), sd, ns, [wd * k for k in pinch], [min(1, .55 + layer * 110 + .25 * i / (n - 1)) for i in range(n)], [0] * n, [{'head': 1}] * n)
    if long:  # A few hairs that got away at the temples and the neck.
        for _ in range(int(6 * density)):
            sgn = rng.choice((-1, 1)); a = head((sgn * rng.uniform(.01, .045), .020, 1.505)); hit, nn, _, _ = bvh.find_nearest(Vector(a)); nn = np.array(nn); L = rng.uniform(.03, .055); d = np.array([sgn * .25, .55, -.8]) + rng.normal(0, .15, 3); d /= np.linalg.norm(d); pts = np.array([np.array(hit) + nn * (.001 + .010 * u * rng.uniform(.5, 1)) + d * L * u + np.array([0, .012, .004]) * u * u for u in np.linspace(0, 1, 5)]); C.strip(pts, [np.cross(nn, d)] * 5, [nn] * 5, [.0013] * 5, [.9] * 5, [0, .1, .25, .45, .7], [{'head': 1}] * 5)
    for sgn in (-1, 1) if rp.BODY == 'm' else ():  # Brows: short hairs that lie outwards.
        for _ in range(int((46 if long else 60) * density)):
            u = rng.uniform(0, 1); bl = BROW[0 if sgn < 0 else 1]; q = head(np.array([np.interp(u * 4, np.arange(5), bl[:, k]) for k in range(3)]) + [0, 0, rng.normal(0, .0009 if long else .0015) * (1.2 - u)]); hit, nn, _, _ = bvh.find_nearest(Vector(q)); hit, nn = np.array(hit), np.array(nn); d = R @ np.array([sgn * (.55 + .4 * u), .25, .62 - .95 * u]) + rng.normal(0, .12, 3); d -= nn * d.dot(nn); d /= np.linalg.norm(d); L = rng.uniform(.0050, .0075); pts = []
            for k in np.linspace(0, 1, 3): a, m_, _, _ = bvh.find_nearest(Vector(hit + d * L * k)); pts.append(np.array(a) + np.array(m_) * (.0002 + .0008 * k))
            C.strip(np.array(pts), [np.cross(nn, d)] * 3, [nn] * 3, [.0014, .0012, .0006], [.9] * 3, [0] * 3, [{'head': 1}] * 3)
    lashes(C, bvh, R, head, rng, long, density); return C.object('scalp', mats)
def lashes(C, bvh, R, head, rng, long, density):
    """Finds the edge of the upper lid by looking in from the front, then lays a thin dark line and short curved hairs along it."""
    ex, ey, ez = EYES[rp.BODY]; er = EYES.get('r', .012); fw = Vector(R @ np.array([0, 1., 0])); up, out = R @ np.array([0, 0, 1.]), R @ np.array([1., 0, 0]); ball = head((ex, ey, ez))
    for sgn in (-1, 1):
        edge = []
        for x in np.linspace(-.0145, .0145, 30):
            last = None
            for z in np.arange(-.001, .011, .0003):
                h, _, _, _ = bvh.ray_cast(Vector(head((sgn * (ex + x), ey - .05, ez + z))), fw)
                if h is None: continue
                h = np.array(h); c = head((sgn * ex, ey, ez))
                if (h - c) @ np.array(fw) < -(er - .0045) * S and np.linalg.norm(h - c) < (er + .006) * S: last = h; break
            if last is not None and z > -.0006: edge.append((x, last))
        print('LASH', sgn, len(edge), [round(float((q - head((sgn * ex, ey, ez))) @ up), 4) for _, q in edge][::4])
        zz = np.array([(q - ball) @ up for _, q in edge]); keep = np.abs(zz - np.array([np.median(zz[max(i - 3, 0):i + 4]) for i in range(len(zz))])) < .0012; keep &= zz < np.median(zz) + .0022; edge = [q for q, k in zip(edge, keep) if k]
        if len(edge) < 6: continue
        P = np.array([q for _, q in edge]); P[1:-1] = (P[:-2] + P[1:-1] * 2 + P[2:]) / 4; X = np.array([x for x, _ in edge]); f = -np.array(fw); n = len(P)
        for i in range(int((40 if long else 26) * max(density, .3))):
            u = rng.uniform(0, 1); q = np.array([np.interp(u * (n - 1), np.arange(n), P[:, k]) for k in range(3)]); x = np.interp(u * (n - 1), np.arange(n), X) / .0125; L = rng.uniform(.0048, .0070) * (1 if long else .72) * (.75 + .25 * x); s = out * sgn * (x * .55 + .1)
            pts = [q + f * .0003 + (f * .75 + s * .5) * L * k + up * L * (-.10 * k + .62 * k * k) for k in np.linspace(0, 1, 4)]; C.strip(np.array(pts), [out] * 4, [f] * 4, [.0007, .0006, .0004, .0002], [.6] * 4, [0] * 4, [{'head': 1}] * 4, 1)
        w = [.0011 * math.sin(math.pi * min(max(i / (n - 1), .06), .94)) ** .5 * (1 if long else .6) for i in range(n)]; C.strip(P + f * .0005, [up] * n, [f] * n, w, [.6] * n, [0] * n, [{'head': 1}] * n, 1)
def ponytail(arm, mats, density=1., seed=11):
    """A core for body, two layers of cards round it, and an elastic. Weights slide along the bones so that it bends without a crease."""
    R, T = frame_of(arm, 'head'); head = lambda q: (np.asarray(q, float) * rp.SC * S) @ R.T + T; root = head((0, .040, 1.545)); p0 = head((0, .066, 1.532)); mid = p0 + [0, .058, -.075]; end = p0 + [0, .082, -.250]; rng = np.random.default_rng(seed)
    line = np.array(spline([root, p0 + [0, .006, .002], p0 + [0, .040, -.026], mid + [0, .003, -.012], mid * .45 + end * .55 + [0, .004, 0], end], 121)); seg = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]; seg /= seg[-1]; at = lambda t: np.array([np.interp(t, seg, line[:, k]) for k in range(3)]) + (end - line[-12]) / np.linalg.norm(end - line[-12]) * max(t - 1, 0) * .25
    rad = lambda t: float(np.interp(t, [0, .07, .12, .22, .42, .65, .85, 1, 1.15], [.0080, .0085, .0088, .0158, .0205, .0175, .0110, .0045, .0010])); X = np.array([1., 0, 0]); tm = float(np.interp(mid[2], line[::-1, 2], seg[::-1]))
    def bones(t): a = float(ss(.02, .12, t)); b = float(ss(tm - .22, tm + .24, t)); return dict(head=1 - a, hair1=a * (1 - b), hair2=a * b)
    C = Cards(); ts = np.linspace(0, .90, 16 if density > .5 else 8); C.tube(np.array([at(t) for t in ts]), [rad(t) * .66 * (1 if t < .7 else 1 - (t - .7) / .24) for t in ts], X, [.42 + .2 * t for t in ts], [t ** 1.6 * .5 for t in ts], [bones(t) for t in ts], 1, 14 if density > .5 else 7)
    te = np.linspace(.085, .125, 5); C.tube(np.array([at(t) for t in te]), [rad(.1) * k for k in (.98, 1.22, 1.28, 1.22, .98)], X, [.8] * 5, [0] * 5, [bones(t) for t in te], 2, 14); wide = density ** -.6; n = 13 if density > .5 else 7
    for i in range(int(190 * density)):
        inner = i % 3 == 0; rho = rng.uniform(.45, .75) if inner else rng.uniform(.80, 1.10); phi = rng.uniform(0, 2 * math.pi); t0 = 0 if rng.random() < .55 else rng.uniform(.10, .42); t1 = min(t0 + rng.uniform(.55, .95), rng.uniform(.70, 1.16)); tw = rng.normal(.15, .35); wave, ph, am = rng.uniform(7, 12), rng.uniform(0, 6.28), rng.uniform(.0004, .0019); tilt = rng.normal(0, .45); stray = rng.random() < .10; P, N, D = [], [], []
        for t in np.linspace(t0, t1, n):
            c = at(t); tan = at(t + .01) - at(t - .01 if t > .01 else 0); tan /= np.linalg.norm(tan); u = X - tan * X.dot(tan); u /= np.linalg.norm(u); w = np.cross(tan, u); a = phi + tw * t; d = math.cos(a) * u + math.sin(a) * w * .85; d /= np.linalg.norm(d); e = np.cross(tan, d); k = (t - t0) / (t1 - t0); r = rad(t) * rho + (.0105 * k ** 2.2 if stray else 0); P.append(c + d * r + (e * math.sin(wave * t + ph) + d * math.cos(wave * .8 * t + ph) * .6) * am * (1 + 2 * k)); N.append(d * .9 + e * math.sin(tilt) * .35); D.append(e * math.cos(tilt) + d * math.sin(tilt))
        wd = rng.uniform(.0075, .0125) * wide * (.45 if stray else 1); tt = np.linspace(t0, t1, n); C.strip(np.array(P), D, N, [wd * min(1, .55 + 3 * float(t)) * (1 - .45 * ((t - t0) / (t1 - t0)) ** 2) for t in tt], [(.55 if inner else .92) * (.75 + .25 * min(1, t * 4)) for t in tt], [min(1, max(t, 0) ** 1.6) for t in tt], [bones(t) for t in tt])
    return C.object('pony', mats), dict(hair1=(p0, mid), hair2=(mid, end))
