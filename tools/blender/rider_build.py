"""Step 2: dress the posed body. Kit is modelled on the skin itself (it is lycra), other gear is separate geometry."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from parts import *
import rider_pose as rp
from rider_pose import FIT, J, S
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
def fields(r, armw):
    """Distances in metres inside each garment, from rest positions on the unscaled body."""
    x, y, z = np.abs(r[:, 0]), r[:, 1], r[:, 2]; a, b = rp.JM['shoulder'], rp.JM['elbow']; d = (b - a); L = np.linalg.norm(d); d /= L; q = np.stack([x, y, z], 1)
    t = (q - a) @ d; w = rp.JM['wrist']; e = (w - b) / np.linalg.norm(w - b); tw = (q - b) @ e
    arm = armw > .66
    sleeve = np.where(arm, L * .87 - t, 1); neck = (1.426 + .16 * y) - z + .6 * (np.hypot(x, y - .02) - .072); hem = z - (.972 - .25 * np.clip(y, -.06, .06))
    jersey = np.minimum(np.minimum(sleeve, neck), np.where(arm, 1, hem)); short = np.where(arm, -1, np.minimum(z - (.575 + .02 * np.clip((x - .1) / .08, -1, 1)), 1.2 - z))
    glove = np.where(arm, tw - np.linalg.norm(w - b) + .004, -1); sock = np.where(arm, -1, np.minimum(.105 - z, z - .02)); return dict(jersey=jersey, shorts=short, glove=glove, sock=sock, arm=arm, t=t, sleeve=sleeve, hem=hem, neck=neck)
def smile(r):
    """A small closed smile: corners up and back, cheeks lifted, lower lids a little raised."""
    x, y, z = r.T; ax = np.abs(x); d = np.zeros_like(r); g = lambda a, c, s: np.exp(-((a - c) / s) ** 2); ex, ey, ez = EYES[rp.BODY]; front = ss(-.095, -.115, y)
    c = g(ax, .0265, .0105) * g(z, 1.5015, .0095) * front; d[:, 2] += .0042 * c; d[:, 0] += np.sign(x) * .0030 * c; d[:, 1] += .0016 * c
    d[:, 2] -= .0007 * g(x, 0, .010) * g(z, 1.5015, .006) * front
    k = g(ax, .041, .014) * g(z, 1.537, .014) * ss(-.08, -.10, y); d[:, 2] += .0024 * k; d[:, 1] -= .0026 * k; d[:, 0] += np.sign(x) * .0010 * k
    d[:, 2] += .0011 * g(ax, ex, .012) * g(z, ez - .0062, .0036) * ss(ey - .006, ey - .009, y); return d
def soften(r):
    """The woman's face, in metres on the unposed head: a narrower jaw and mouth, a finer nose, a flatter brow, fuller cheeks and relaxed upper lids."""
    x, y, z = r.T; ax = np.abs(x); d = np.zeros_like(r); g = lambda a, c, s: np.exp(-((a - c) / s) ** 2); ex, ey, ez = EYES['f']
    d[:, 0] -= x * (.085 * ss(1.43, 1.465, z) * ss(1.545, 1.500, z) * ss(-.02, -.06, y) + .10 * g(z, 1.457, .016) * ss(-.09, -.12, y))
    d[:, 0] -= x * .09 * g(z, 1.501, .013) * ss(-.115, -.130, y) + x * .15 * g(z, 1.529, .011) * g(ax, .013, .010) * ss(-.130, -.142, y)
    d[:, 1] += .0024 * g(z, 1.503, .010) * g(ax, 0, .020) * ss(-.125, -.140, y); d[:, 1] += .0020 * g(z, 1.596, .010) * ss(-.105, -.125, y) * ss(.060, .040, ax); d[:, 0] += np.sign(x) * .0016 * g(ax, .052, .016) * g(z, 1.538, .016) * ss(-.07, -.095, y); d[:, 1] -= .0016 * g(ax, .042, .016) * g(z, 1.540, .015) * ss(-.09, -.11, y)
    d[:, 2] += .0010 * g(ax, .024, .007) * g(z, 1.501, .006) * ss(-.110, -.125, y); d[:, 2] -= .0019 * g(ax, ex, .013) * g(z, ez + .0060, .0042) * ss(ey - .006, ey - .009, y); return d
def dress():
    body, arm = rp.build(); dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); o = bpy.data.objects.new('rider', me); bpy.context.collection.objects.link(o)
    for g in body.vertex_groups: o.vertex_groups.new(name=g.name) if g.name not in o.vertex_groups else None
    r = np.empty(len(me.vertices) * 3, np.float32); me.attributes['rest'].data.foreach_get('vector', r); r = r.reshape(-1, 3); v = coords(me).astype(float); n = np.empty_like(r); me.vertices.foreach_get('normal', n.ravel()) if False else None
    a = me.attributes.new('posed', 'FLOAT_VECTOR', 'POINT'); a.data.foreach_set('vector', v.astype(np.float32).ravel()); N = np.zeros(len(v) * 3, np.float32); me.vertices.foreach_get('normal', N); N = N.reshape(-1, 3); softi = o.vertex_groups['soft'].index; ids = {g.index for g in o.vertex_groups if g.name.startswith(('uparm', 'forearm', 'hand', 'fg'))}; aw = np.array([sum(g.weight for g in q.groups if g.group in ids) / max(sum(g.weight for g in q.groups if g.group != softi), 1e-6) for q in me.vertices]); f = fields(r, aw); x, y, z = r.T; ax_ = np.array([0, -math.sin(math.radians(44)), math.cos(math.radians(44))]); level = (v - np.array(arm.pose.bones['thigh.L'].head) * [0, 1, 1]) @ ax_ - .088; f['hem'] = np.where(np.abs(z - .972) < .16, level, f['hem']); f['jersey'] = np.minimum(np.minimum(f['sleeve'], f['neck']), np.where(f['arm'], 1, f['hem']))  # The hem is level round the waist of the bent body.
    mid = (np.abs(x) < .02) & (y > 0) & ~f['arm']; c0 = v[mid & (np.abs(z - 1.246) < .006)].mean(0); ch = np.array([0, -math.sin(math.radians(60)), math.cos(math.radians(60))]); f['band'] = np.where(np.abs(z - 1.246) < .12, 1.246 + (v - c0) @ ch, z); print('HEM', rp.BODY, 'rest height at the spine', round(float(np.median(z[mid & (np.abs(f['hem']) < .004)])), 4))
    ax = np.abs(x)
    torso = ~f['arm']; slim = -.005 * ss(.95, 1.05, z) * ss(1.42, 1.34, z) - .0045 * f['arm'] * ss(.93, 1.0, z); push = slim
    push = push + .0022 * ss(0, .005, f['shorts']) + .0026 * ss(0, .005, f['jersey']) + .0018 * ss(0, .006, f['glove']) + .0016 * ss(0, .005, f['sock'])
    # Three rear pockets with a little in them. The hem ends in a gripper at the hips, as on race kit, and the shorts cover the rest.
    back = ss(.0, .05, y) * torso; pk = ss(.972, .990, z) * ss(1.112, 1.098, z) * ss(.150, .138, ax) * back; fill = np.maximum.reduce([np.exp(-((x - c) / .040) ** 2 - ((z - 1.045) / .050) ** 2) * k for c, k in ((-.093, .005), (0, .003), (.093, .006))]); push += pk * (.0012 + fill)
    # A standing collar with a turned edge, and a zip down to the chest.
    col_ = ss(0, .003, f['neck']) * ss(.030, .022, f['neck']) * torso; push += .0030 * col_ + .0010 * ss(.0045, .002, np.abs(f['neck'] - .0025)) * col_; push += .0010 * ss(.0040, .0022, ax) * ss(-.02, -.04, y) * ss(1.10, 1.12, z) * (f['jersey'] > 0) * torso
    # Nipples, navel, spine and buttock cleft vanish under stretched fabric: relax the covered skin.
    v2 = v + N * push[:, None]; set_coords(me, v2); nb = [[] for _ in range(len(v))]; E = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get('vertices', E); E = E.reshape(-1, 2); deg = np.bincount(E.ravel(), minlength=len(v)).astype(float)
    cover = np.maximum(ss(.0, .02, f['jersey']) * (1 - pk * .8), ss(0, .02, f['shorts']) * ss(.95, .80, z) * .9); p = v2.copy()
    cover *= 1 - .8 * col_
    for _ in range(56):
        acc = np.stack([np.bincount(E[:, 0], p[E[:, 1], k], len(p)) + np.bincount(E[:, 1], p[E[:, 0], k], len(p)) for k in range(3)], 1); p += (acc / deg[:, None] - p) * (cover * .55)[:, None]
    p += N * (cover * .0016)[:, None]
    Rh, _ = frame_of(arm, 'head'); p += ((smile(r) + (soften(r) if rp.BODY == 'f' else 0)) * rp.SC * S) @ Rh.T
    set_coords(me, p)
    for k in ('jersey', 'shorts', 'glove', 'sock', 'sleeve', 'hem', 'neck', 'band'):
        a = me.attributes.new('g_' + k, 'FLOAT', 'POINT'); a.data.foreach_set('value', np.clip(f[k], -1, 2).astype(np.float32))
    a = me.attributes.new('g_pocket', 'FLOAT', 'POINT'); a.data.foreach_set('value', pk.astype(np.float32)); import hair as hr; a = me.attributes.new('g_hair', 'FLOAT', 'POINT'); a.data.foreach_set('value', hr.hairline(r, rp.BODY == 'f').astype(np.float32)); a = me.attributes.new('g_arm', 'FLOAT', 'POINT'); a.data.foreach_set('value', aw.astype(np.float32))
    # Feet disappear into shoes, scalp into the helmet.
    kill = (z < .062) & (z < 2) if True else None; bpy.context.view_layer.objects.active = o; import bmesh; b = bmesh.new(); b.from_mesh(me); b.verts.ensure_lookup_table(); bmesh.ops.delete(b, geom=[b.verts[i] for i in np.nonzero(kill)[0]], context='VERTS'); b.to_mesh(me); b.free()
    for q in me.polygons: q.use_smooth = True
    return body, arm, o
def frame_of(arm, bone):
    m = arm.pose.bones[bone].matrix @ arm.data.bones[bone].matrix_local.inverted(); return np.array(m.to_3x3()), np.array(m.translation)
def gear(arm, helmet='vented', only=None):
    """only: 'helmet' or 'rest' to build one half."""
    P = Parts(); R, T = frame_of(arm, 'head'); place = lambda q: (np.asarray(q, float) * rp.SC * S) @ R.T + T
    # Helmet. Built on a sphere grid in head space: forward -Y, up Z; slots are pushed in, not painted on.
    c = np.array([0, -.052, 1.585]); nu, nv = 170, 280; th = np.linspace(.0001, 1, nu); ph = np.linspace(0, 2 * np.pi, nv, endpoint=False); rows, depth = [], []
    for t in th:
        fr = -np.cos(ph); sd = np.sin(ph)  # fr>0 is the front.
        low = np.radians(np.where(fr > 0, 93 - 17 * fr ** 2, 93 + 27 * np.abs(fr) ** 1.6)) - .10 * np.exp(-((ph % np.pi - np.pi / 2) / .28) ** 2) * 0; el = t * low; k = np.sin(el)
        rx, ryf, ryb, rz = .0935, .121, .148, .1215; dy = -np.cos(ph) * -1; dirx, diry = np.sin(ph) * k, -fr * k
        X = dirx * rx; Y = np.where(diry < 0, diry * ryf, diry * ryb); Z = np.cos(el) * rz * .965; Z = np.where(Z < 0, Z * .80, Z); tail = np.clip(Y / ryb, 0, 1); Z += .010 * tail ** 2 * (Z > -.02); X *= 1 - .20 * tail ** 2.2
        q = np.stack([X, Y, Z], 1); nrm = q / np.linalg.norm(q, axis=1)[:, None]; d = np.zeros(nv)
        for cx, w, y0, y1, dep in ((0, .0105, -.108, -.012, .020), (.031, .0105, -.106, -.002, .020), (.0605, .0090, -.090, .008, .018), (.0155, .0095, .022, .142, .017), (.045, .0095, .026, .134, .017), (.071, .0070, .030, .100, .013)):
            xx = np.abs(X) - cx * (1 - .18 * tail); d = np.maximum(d, dep * ss(w, w * .55, np.abs(xx)) * ss(y0, y0 + .012, Y) * ss(y1, y1 - .012, Y) * (Z > -.004))
        d *= helmet == 'vented'; rim = ss(.93, 1, t);
        if helmet == 'aero':  # Smooth shell, a longer tail, three slots in front.
            q[:, 1] += .045 * tail ** 2 * (Z > -.04); q[:, 2] -= .012 * tail ** 2; d = np.maximum.reduce([.012 * ss(.0075, .004, np.abs(np.abs(X) - cx)) * ss(-.112, -.102, Y) * ss(-.066, -.076, Y) * (Z > .02) for cx in (0, .030)])
        rows.append((q - nrm * d[:, None]) * (1 - .035 * rim ** 3)); depth.append(d)
    G = np.array(rows) + c; Pw = place(G.reshape(-1, 3)).reshape(nu, nv, 3)
    inner = place(((np.array(rows)[-1] * np.array([.90, .92, 1]) + c))); lip = np.stack([Pw[-1], (Pw[-1] + inner) / 2 - R[:, 2] * .003, inner]); mid = place((np.array(rows)[-31] * .90 + c)); P.grid(np.concatenate([lip, mid[None]]), 'foam', 'head')
    F0 = len(P.f); P.grid(Pw, 'shell', 'head', uvs=(4, 1)); D = np.array(depth) / .02  # Depth of the slots goes into uv.y; the shader draws the edge there, sharper than the grid.
    n_ = (nu - 1) * nv * 4; P.uv[-n_:] = [(0., float(D[a_, b_ % nv])) for i in range(nu - 1) for j in range(nv) for a_, b_ in ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))]
    if only == 'helmet': return P
    if only == 'rest': P = Parts()
    # Straps and glasses.
    for s in (1, -1):
        w = lambda *q: place([(s * a, b, d) for a, b, d in q])
        P.tube(w((.078, -.105, 1.592), (.0800, -.085, 1.545), (.0790, -.062, 1.505)), (.0055, .0008), 'strap', 'head', seg=8, up=R @ np.array([0, 1, 0])); P.tube(w((.080, .012, 1.580), (.0810, -.022, 1.535), (.0790, -.060, 1.505)), (.0055, .0008), 'strap', 'head', seg=8, up=R @ np.array([0, 1, 0]))
        P.tube(w(*spline([(.0790, -.060, 1.506), (.064, -.082, 1.470), (.035, -.102, 1.449), (0, -.108, 1.443)], 10)), (.006, .0009), 'strap', 'head', seg=8, up=R @ np.array([0, 1, .4]))
        P.tube(w(*spline([(.074, -.118, 1.571), (.0800, -.085, 1.572), (.0815, -.035, 1.568)], 8)), (.0016, .0042), 'frame', 'head', seg=10, up=R @ np.array([1, 0, 0]))
    a = np.linspace(-1.12, 1.12, 40); lens = []
    for t in np.linspace(0, 1, 12):
        zz = 1.590 - t * .050 * (1 - .22 * np.abs(a / 1.12) ** 2) + .012 * np.exp(-(a / .10) ** 2) * t; lens.append(np.stack([np.sin(a) * .083, -.072 - np.cos(a) * .096 + .004 * (1 - t), zz], 1))
    lens = np.array(lens); P.grid(place(lens.reshape(-1, 3)).reshape(12, 40, 3), 'lens', 'head', close_u=False); P.tube(place(lens[0]), .0022, 'frame', 'head', seg=8)
    # Eyes: a ball with a raised cornea. The shader draws the iris from uv.y.
    for s_ in (1, -1):
        er = EYES.get('r', .012); ec = place([np.array(EYES[rp.BODY]) * [s_, 1, 1]])[0]; ax_ = R @ np.array([s_ * .03, -1, -.05]); ax_ /= np.linalg.norm(ax_); th_ = np.linspace(.001, 2.0, 34); P.lathe([((er - .0006) * math.cos(t) * S + .0009 * max(0, 1 - (t * er / .0060) ** 2), (er - .0006) * math.sin(t) * S) for t in th_], ec, 'eye', 'head', seg=36, axis=ax_, uvs=(1, er / .0137))
    # Shoes: lofted uppers on the posed foot, a carbon sole, one dial, a cleat.
    for s, tag in ((1, '.L'), (-1, '.R')):
        R2, T2 = frame_of(arm, 'foot' + tag); h, b = rp.JM['ankle'], rp.JM['ball']; h = h * [s, 1, 1]; b = b * [s, 1, 1]; heel = np.array([s * .158, .098, 0]); toe = np.array([s * .232, -.142, 0]); d = toe - heel; Lf = np.linalg.norm(d); d /= Lf; side = np.array([-d[1], d[0], 0]) * 1.
        pl = lambda q: (np.asarray(q) * rp.SC * S) @ R2.T + T2; st = spline([(0, .016, .030, .050), (.04, .027, .034, .090), (.16, .033, .033, .098), (.27, .034, .031, .100), (.36, .036, .032, .086), (.50, .040, .036, .068), (.66, .046, .046, .055), (.80, .046, .046, .046), (.91, .038, .036, .038), (.98, .022, .020, .030), (1.0, .010, .010, .022)], 46); up, so = [], []
        for u, wi, wo, ht in st:
            ang = np.linspace(0, 2 * np.pi, 40, endpoint=False); cs, sn = np.cos(ang), np.sin(ang); W = np.where(cs > 0, wi, wo); zb = .002 + .010 * ss(.55, .2, u) * 0; Z = np.where(sn > 0, np.abs(sn) ** .82 * (ht - .012), -np.abs(sn) ** .5 * .012) + .012 + zb; P0 = heel + d * u * Lf; up.append(pl(P0 + side * (np.sign(cs) * np.abs(cs) ** .75 * W)[:, None] + np.array([0, 0, 1]) * Z[:, None]))
            so.append(pl(P0 + side * (np.sign(cs) * np.abs(cs) ** .6 * W * 1.03)[:, None] + np.array([0, 0, 1]) * (sn * .0045 - .0005)[:, None]))
        P.grid(up, 'shoe', 'foot' + tag, caps=(True, True), uvs=(1, 1)); P.grid(so, 'sole', 'foot' + tag, caps=(True, True)); nz = R2[:, 2]
        dl = pl(heel + d * Lf * .47 + np.array([0, 0, .074]) + side * .008 * s); P.lathe([(-.004, .0125), (.003, .0125), (.0045, .011)], dl, 'dial', 'foot' + tag, seg=28, axis=nz, caps=(True, True)); cl = pl(b * [1, 1, 0] + [0, 0, -.008]); P.box(cl, (.022, .030, .005), 'cleat', 'foot' + tag, R=R2)
    return P
EYES = dict(m=(.0329, -.1218, 1.5737), f=(.0344, -.1215, 1.5745))  # Centre of the left eye on the unposed male-sized body.
GEAR = dict(eye=((.8, .78, .75), .08, 0), haircore=((.05, .03, .02), .5, 0), elastic=((.02, .02, .02), .7, 0), hair=((.05, .03, .02), .45, 0), shell=((.86, .85, .82), .25, 0), vent=((.012, .012, .013), .7, 0), foam=((.03, .03, .03), .9, 0), strap=((.02, .02, .02), .8, 0), frame=((.02, .02, .02), .3, 0), lens=((.10, .035, .015), .05, .9), shoe=((.84, .84, .82), .32, 0), sole=((.02, .02, .022), .3, 0), dial=((.05, .05, .05), .3, .6), cleat=((.55, .06, .04), .5, 0))
def kit_material(pal=None):
    """Node-built kit. Distances to each garment edge come from the mesh, so every edge is sharp at any size."""
    m = bpy.data.materials.new('kit'); m.use_nodes = True; n = m.node_tree; N, K = n.nodes, n.links; b = N['Principled BSDF']
    def nd(t, **kw):
        q = N.new('ShaderNode' + t)
        for k, v in kw.items(): setattr(q, k, v)
        return q
    def at(k, out='Fac'): q = nd('Attribute', attribute_name=k); return q.outputs[out]
    def mth(op, a, c=0., d=0.):
        q = nd('Math', operation=op)
        for i, v in enumerate((a, c, d)):
            if isinstance(v, (int, float)): q.inputs[i].default_value = v
            else: K.new(v, q.inputs[i])
        return q.outputs[0]
    def step(a, e0, e1): q = nd('MapRange', interpolation_type='SMOOTHSTEP'); K.new(a, q.inputs[0]); q.inputs[1].default_value, q.inputs[2].default_value = e0, e1; return q.outputs[0]
    def mix(f, a, c):
        q = nd('Mix', data_type='RGBA'); K.new(f, q.inputs[0])
        for i, v in ((6, a), (7, c)):
            if isinstance(v, tuple): q.inputs[i].default_value = (*v, 1)
            else: K.new(v, q.inputs[i])
        return q.outputs[2]
    rest = at('rest', 'Vector'); sp = nd('SeparateXYZ'); K.new(rest, sp.inputs[0]); x, y, z = sp.outputs; ax = mth('ABSOLUTE', x)
    def noise(scale, detail=4., vec=None, rough=.55): q = nd('TexNoise'); q.inputs['Scale'].default_value = scale; q.inputs['Detail'].default_value = detail; q.inputs['Roughness'].default_value = rough; K.new(vec or rest, q.inputs['Vector']); return q.outputs[0]
    def stretch(sx, sy, sz): q = nd('Mapping'); K.new(rest, q.inputs[0]); q.inputs['Scale'].default_value = (sx, sy, sz); return q.outputs[0]
    jer, sho, glo, soc, slv, hem, pk, isarm = (at('g_' + k) for k in ('jersey', 'shorts', 'glove', 'sock', 'sleeve', 'hem', 'pocket', 'arm'))
    on = lambda g: step(g, -.0006, .0006)
    band = lambda v, c, w: mth('MULTIPLY', step(v, c - w, c - w + .0008), step(v, c + w, c + w - .0008))
    ell = lambda cx, cy, cz, rx, ry, rz: mth('SQRT', mth('ADD', mth('ADD', mth('POWER', mth('ABSOLUTE', mth('DIVIDE', mth('SUBTRACT', ax, cx), rx)), 2), mth('POWER', mth('ABSOLUTE', mth('DIVIDE', mth('SUBTRACT', y, cy), ry)), 2)), mth('POWER', mth('ABSOLUTE', mth('DIVIDE', mth('SUBTRACT', z, cz), rz)), 2)))
    face = step(z, 1.44, 1.47); man = rp.BODY == 'm'; mul = lambda *q: q[0] if len(q) == 1 else mth('MULTIPLY', q[0], mul(*q[1:]))
    skin = mix(noise(9), (.42, .218, .145), (.51, .285, .20)); skin = mix(mul(step(noise(70, 4), .52, .74), .30), skin, (.40, .165, .115)); skin = mix(mul(step(noise(330, 2), .62, .78), .22), skin, (.24, .11, .07))
    warm = mth('MAXIMUM', step(ell(.044, -.115, 1.532, .030, .040, .024), 1, .2), mth('MAXIMUM', step(ell(0, -.160, 1.540, .017, .020, .015), 1, .2), step(ell(.088, -.03, 1.565, .016, .04, .055), 1, .5))); skin = mix(mul(warm, .42), skin, (.56, .185, .135))  # Cheeks, nose and ears.
    skin = mix(mul(step(ell(.030, -.13, 1.563, .022, .030, .012), 1, .3), .30), skin, (.30, .135, .115))  # Under the eyes.
    if man: beard = mul(step(ell(0, -.100, 1.480, .078, .075, .050), 1.05, .75), step(z, 1.545, 1.515), step(y, -.035, -.060)); skin = mix(mul(beard, .34), skin, (.20, .135, .115)); skin = mix(mul(beard, step(noise(900, 1), .56, .70), .55), skin, (.10, .062, .050))
    lz = mth('SUBTRACT', z, 1.5025); lw = mth('SQRT', mth('MAXIMUM', mth('SUBTRACT', 1, mth('POWER', mth('DIVIDE', ax, .0265), 2)), 0)); lu = mth('SUBTRACT', mul(lw, .0108), mul(step(ax, .0065, 0), .0016)); ll = mul(lw, .0118); lip = mul(step(mth('SUBTRACT', lu, lz), 0, .0016), step(mth('ADD', ll, lz), 0, .0018), step(y, -.115, -.125)); skin = mix(mul(lip, .80), skin, (.40, .125, .110) if man else (.49, .185, .155)); skin = mix(mul(step(mth('ABSOLUTE', lz), .0012, .0002), lip, .6), skin, (.12, .03, .028))
    arc = mth('ADD', 1.5935, mul(mth('SINE', mul(mth('SUBTRACT', ax, .012), 62)), .0055)); brow = mul(step(mth('ABSOLUTE', mth('SUBTRACT', z, arc)), .0048, .0022), step(ax, .010, .016), step(ax, .055, .044), step(y, -.095, -.105)); skin = mix(mul(brow, .52 if man else .34), skin, (.090, .055, .040))
    hl = at('g_hair'); hair = step(mth('ADD', hl, mul(mth('SUBTRACT', noise(300, 2), .5), .010)), -.003, .012); skin = mix(mul(hair, .92), skin, (.035, .022, .016))
    J1, J2, J3, K0 = pal or ((.86, .52, .035), (.80, .79, .75), (.026, .045, .09), (.017, .018, .021)); flat = pal is not None
    top = J1; zb = at('g_band'); fade = step(zb, 1.245, 1.247); top = mix(fade, J3, J1); top = mix(band(zb, 1.236, .0085), top, J2); top = mix(band(zb, 1.214, .0030), top, J2)
    sleeve = mix(band(slv, .034, .009), J1, J2); top = mix(step(isarm, .65, .67), top, sleeve); top = mix(mth('MULTIPLY', step(slv, .0135, .013), isarm), top, J3); pe = mth('MULTIPLY', band(z, 1.100, .0045), step(pk, .02, .3)); top = mix(pe, top, J3)
    shorts = mix(mth('MULTIPLY', step(sho, .050, .0495), step(isarm, .5, .4)), K0, (.045, .046, .052)); shorts = mix(band(sho, .042, .0016), shorts, J1); sock = mix(band(z, .188, .006), J2, J1)
    col = mix(on(sho), skin, shorts); col = mix(on(jer), col, top); col = mix(on(glo), col, (.02, .021, .024)); col = mix(on(soc), col, sock); 
    if flat:  # Colour masks for recolouring: red main, green trim, blue second colour. Everything else black.
        cl = mth('MAXIMUM', on(sho), on(jer)); col = mix(on(soc), mix(on(jer), mix(on(sho), (0, 0, 0), shorts), top), sock); col = mix(on(glo), col, (0, 0, 0)); em = nd('Emission'); K.new(col, em.inputs[0]); K.new(em.outputs[0], N['Material Output'].inputs[0]); return m
    K.new(col, b.inputs['Base Color'])
    cloth = mth('MAXIMUM', mth('MAXIMUM', on(sho), on(jer)), mth('MAXIMUM', on(glo), on(soc)))
    rough = nd('Mix'); K.new(cloth, rough.inputs[0]); rough.inputs[2].default_value = .47; rough.inputs[3].default_value = .62; K.new(rough.outputs[0], b.inputs['Roughness']); b.inputs['Subsurface Weight'].default_value = 0
    sh = nd('Mix'); K.new(cloth, sh.inputs[0]); sh.inputs[2].default_value = 0; sh.inputs[3].default_value = .12; K.new(sh.outputs[0], b.inputs['Sheen Weight'])
    # Height, metres: creases where fabric is slack, seams, flatlocked edges, pores.
    # Folds: thin ridges where a warped noise crosses its middle. Each region has its own direction and depth.
    warp = nd('VectorMath', operation='ADD'); K.new(rest, warp.inputs[0]); wn = nd('TexNoise'); wn.inputs['Scale'].default_value = 9; K.new(rest, wn.inputs['Vector']); wm = nd('VectorMath', operation='SCALE'); K.new(wn.outputs[1], wm.inputs[0]); wm.inputs['Scale'].default_value = .055; K.new(wm.outputs[0], warp.inputs[1])
    def fold(sx, sy, sz, sharp=.10, tilt=0.):
        q = nd('Mapping'); K.new(warp.outputs[0], q.inputs[0]); q.inputs['Scale'].default_value = (sx, sy, sz); q.inputs['Rotation'].default_value = (0, tilt, 0); return step(mth('ABSOLUTE', mth('SUBTRACT', noise(1, 2, q.outputs[0]), .5)), sharp, 0)
    front = step(y, .02, -.05); body_ = mth('SUBTRACT', 1, step(isarm, .4, .6)); low = mul(step(z, 1.20, 1.02), on(jer), body_); w1 = mul(fold(4, 4, 24), low, mth('ADD', mul(front, .0019), .0001)); w2 = mul(fold(5, 5, 13, .12, .5), on(jer), body_, step(z, 1.02, 1.12), step(z, 1.40, 1.30), step(ax, .09, .14), .0007); w3 = mul(noise(1, 2, stretch(3, 3, 30)), low, front, .0010)
    arm_w = mul(mth('ADD', mul(fold(16, 14, 34), .0005), mul(noise(1, 3, stretch(20, 14, 22)), .0006)), on(jer), step(ax, .12, .19)); hipf = mul(on(sho), body_, step(z, .78, .84), step(z, .96, .90)); knee = mul(on(sho), mth('ADD', mul(fold(7, 7, 30), mth('ADD', mul(hipf, .0004), .0002)), mul(noise(1, 3, stretch(12, 12, 46)), .0002)))
    seams = mth('ADD', mth('MULTIPLY', band(ax, .1495, .0011), -.0006), mth('MULTIPLY', mth('MULTIPLY', band(ax, .0465, .0012), step(pk, .1, .4)), -.0016)); edges = mth('ADD', mth('MULTIPLY', mth('ADD', on(sho), on(jer)), .0011), mth('MULTIPLY', pe, .0012)); zipl = mth('MULTIPLY', mth('MULTIPLY', band(ax, 0, .003), step(y, -.02, -.03)), mth('MULTIPLY', on(jer), .0012))
    pores = mul(mth('SUBTRACT', 1, cloth), mth('ADD', mul(noise(850, 2), .00024 if man else .00012), mul(noise(160, 3), .00026 if man else .00010))); weave = mth('MULTIPLY', cloth, mth('MULTIPLY', noise(1500, 1), .00016)); h = w1
    for q in (w2, w3, arm_w, knee, seams, edges, zipl, pores, weave): h = mth('ADD', h, q)
    bp = nd('Bump'); bp.inputs['Strength'].default_value = 1; bp.inputs['Distance'].default_value = 1; K.new(h, bp.inputs['Height']); K.new(bp.outputs[0], b.inputs['Normal']); return m
def assemble():
    import bike
    body, arm, o = dress(); G = gear(arm).object('gear', {k: material(k, *v) for k, v in GEAR.items()}); B = bike.bike()
    t = math.radians(100); bb = np.array(FIT['bb'])  # Turn cranks to the bind position.
    V = np.vstack(B.v); Rx = np.array([[1, 0, 0], [0, math.cos(t), -math.sin(t)], [0, math.sin(t), math.cos(t)]]); g = np.array(B.grp); k = g == 'crank'; V[k] = (V[k] - bb) @ Rx.T + bb
    for s, n in ((1, 'pedalL'), (-1, 'pedalR')): p0 = np.array([0, 0, FIT['crank'] * s]); V[g == n] += Rx @ p0 - p0
    B.v = [V]; kb = B.object('bike', bike.colors()); o.data.materials.clear(); o.data.materials.append(kit_material()); body.hide_render = True; return body, arm, o, G, kb
if __name__ == '__main__':
    body, arm, o, G, kb = assemble(); bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SCRATCH, 'rider.blend')); print('RIDER', len(o.data.vertices), 'gear', len(G.data.vertices))
    c = studio(samples=40, res=(620, 760)); gm = bpy.data.meshes.new('g'); gm.from_pydata([(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [], [(0, 1, 2, 3)]); gm.materials.append(material('ground', (.13, .13, .135), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', gm))
    shot(c, (-1.0, 3.7, 1.75), (0, .02, .82), 'r1', 78); shot(c, (1.15, -1.75, 1.5), (.08, -.42, 1.12), 'r2', 70); shot(c, (.75, .45, 1.75), (.12, -.5, .98), 'r3', 60)
