"""The rider's head: ICT-FaceKit (USC, MIT licence), a face model made from real scans, wearing a CC0 photo of skin. It takes the place of the base body's head and is held by the same bones."""
from rider_build import *; from mathutils.bvhtree import BVHTree; import json, pickle
ICT = SCRATCH + '/ict/'
PHOTO = dict(f='f/young_eurasian_female_diffuse.png', m='m/young_lightskinned_male_diffuse_Eyeliner.png')
def person(b):
    Z = np.load(ICT + 'ict.npz'); v = Z['neutral'].astype(float)
    for k, a in json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'people.json')))[b].items(): v = v + Z[k] * a
    return np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1) * .01  # The body's axes: y towards the back, z up, metres.
def collar(r): return (1.426 + .16 * r[:, 1]) - r[:, 2] + .6 * (np.hypot(r[:, 0], r[:, 1] - .02) - .072)
def build(arm, o):
    """Cuts the old head off `o` above the collar and returns (head, facts for the hair)."""
    b = rp.BODY; me = o.data; r = np.empty(len(me.vertices) * 3, np.float32); me.attributes['rest'].data.foreach_get('vector', r); r = r.reshape(-1, 3).astype(float); woman = b == 'f'
    if woman: return woman_head(arm, o, r)
    K = pickle.load(open(ICT + 'topo.pkl', 'rb')); v = person(b); lm = np.array(json.load(open(ICT + 'x/vertex_indices.json'))['idx_to_landmark_verts'])
    ball = [v[21451:23021], v[23021:24591]]; eye = np.array([(q.max(0) + q.min(0)) / 2 for q in ball]); eye = eye[np.argsort(-eye[:, 0])]; er = float((ball[0][:, 2].max() - ball[0][:, 2].min()) / 2)
    # Same height of head as the body had, eyes where its eyes were.
    crown = r[:, 2].max(); chin = v[lm[8], 2]; e0 = np.array(EYES[b]); up = (crown - e0[2]) / (v[:11248, 2].max() - eye[0, 2]); s = up * (1.0 if b == 'f' else 1.0); mid = eye.mean(0); at = np.array([0, e0[1], e0[2]]); put = lambda q: (q - mid) * s + at
    F = [f for f in K['F'][:11144]]; UV = [f for f in K['FT'][:11144]]; h = put(v[:11248]); eye = put(eye); er *= s; print('HEAD scale', round(s, 3), 'eyes', eye.round(4).tolist(), 'r', round(er, 4), 'chin z', round(float(put(v[lm[8]])[2]), 4), 'width', round(float(np.ptp(h[h[:, 2] > 1.60][:, 0])), 4), 'of', round(float(np.ptp(r[r[:, 2] > 1.60][:, 0])), 4), 'back', round(float(h[h[:, 2] > 1.55][:, 1].max()), 4), 'of', round(float(r[r[:, 2] > 1.55][:, 1].max()), 4))
    return seat(arm, o, r, h, F, [[(u[0] * .75, .25 + u[1] * .75) if u[0] <= 1 else (.75 + (u[0] - 1) * .25, .75 + u[1] * .25) for u in (K['T'][q] for q in f)] for f in UV], eye, er, dict(lm=h[lm] if (lm < 11248).all() else put(v[lm])), photo=np.load(ICT + f'skin_{b}.npz')['uv'])
def seat(arm, o, r, h, F, UV, eye, er, facts, photo=None, kinds=None, level=1):
    """h: head vertices in the unposed space of the body. Joins them to the neck of `o`, bends them with the bones and cuts the old head away."""
    b = rp.BODY; me = o.data
    # The neck runs into the collar along the body's own neck.
    T = np.array([[p.vertices[0], p.vertices[k], p.vertices[k + 1]] for p in me.polygons if r[p.vertices[0], 2] > 1.30 for k in range(1, len(p.vertices) - 1)]); old = BVHTree.FromPolygons(r.tolist(), T.tolist()); w = ss(1.480, 1.432, h[:, 2] - .16 * np.minimum(h[:, 1], 0) * 0 - .10 * h[:, 1])
    keep = collar(h) < .030; near = np.zeros((len(h), 3), int); skin_ = np.empty(len(r) * 3, np.float32); me.attributes['posed'].data.foreach_get('vector', skin_); skin_ = skin_.reshape(-1, 3).astype(float); seat = np.zeros_like(h); bary = np.zeros((len(h), 3))
    under = collar(h)  # Below the hem the neck sinks away under the jersey.
    for i in range(len(h)):
        c, n, k, d = old.find_nearest(Vector(h[i])); c, n = np.array(c), np.array(n); near[i] = T[k]
        if w[i] > 0:
            A, B, C_ = r[T[k]]; e0_, e1_, e2_ = B - A, C_ - A, c - A; d00, d01, d11, d20, d21 = e0_ @ e0_, e0_ @ e1_, e1_ @ e1_, e2_ @ e0_, e2_ @ e1_; dn = d00 * d11 - d01 * d01 + 1e-18; q1 = (d11 * d20 - d01 * d21) / dn; q2 = (d00 * d21 - d01 * d20) / dn; pa, pb_, pc = skin_[T[k]]; nn = np.cross(pb_ - pa, pc - pa); nn /= np.linalg.norm(nn) + 1e-12; seat[i] = pa * (1 - q1 - q2) + pb_ * q1 + pc * q2 + nn * (.0005 - .35 * max(0., float(under[i]) - .010))
            h[i] = h[i] * (1 - w[i]) + (c + n * .0007) * w[i]
    names = [g.name for g in o.vertex_groups]; Wt = np.zeros((len(h), len(names)))
    for i in range(len(h)):
        for j in near[i]:
            for g in me.vertices[int(j)].groups:
                if names[g.group] not in ('soft', 'spare'): Wt[i, g.group] += g.weight / 3
    hi = names.index('head'); lift = ss(1.455, 1.50, h[:, 2]); Wt = Wt * (1 - lift[:, None]); Wt[:, hi] += lift * np.maximum(1, 0) ; Wt /= Wt.sum(1)[:, None]
    P = np.zeros_like(h)
    for g in np.nonzero(Wt.max(0) > .002)[0]:
        if names[g] in arm.data.bones: R, t = frame_of(arm, names[g]); P += Wt[:, g:g + 1] * ((h * rp.SC * S) @ R.T + t)
    P = P * (1 - w[:, None]) + seat * w[:, None]; idx = np.full(len(h), -1); fk = [i for i, f in enumerate(F) if keep[f].all()]; used = np.unique([q for i in fk for q in F[i]]); idx[used] = np.arange(len(used))
    m = bpy.data.meshes.new('head'); m.from_pydata(P[used].tolist(), [], [[int(idx[q]) for q in F[i]] for i in fk]); H = bpy.data.objects.new('head', m); bpy.context.collection.objects.link(H)
    lay = m.uv_layers.new(name='UVMap'); pic = m.uv_layers.new(name='photo') if photo is not None else None
    for p, i in zip(m.polygons, fk):
        for c_, l in enumerate(p.loop_indices):
            lay.data[l].uv = UV[i][c_]
            if pic: pic.data[l].uv = photo[F[i][c_]]
    if kinds:
        for n_ in ('face', 'iris'): m.materials.append(material(n_, (.5, .5, .5)))
        m.polygons.foreach_set('material_index', [int(kinds[i] == 'iris') for i in fk])
    a = m.attributes.new('rest', 'FLOAT_VECTOR', 'POINT'); a.data.foreach_set('vector', h[used].astype(np.float32).ravel())
    for g in np.nonzero(Wt.max(0) > .002)[0]:
        vg = H.vertex_groups.new(name=names[g])
        for i in used:
            if Wt[i, g] > .003: vg.add([int(idx[i])], float(Wt[i, g]), 'REPLACE')
    import hair as hr; lift_ = m.attributes.new('g_hair', 'FLOAT', 'POINT'); lift_.data.foreach_set('value', (hr.hairline(h[used], False) if b == 'm' else photo_line(F, UV, len(h))[used]).astype(np.float32)); m.attributes.new('g_arm', 'FLOAT', 'POINT')
    m.polygons.foreach_set('use_smooth', [True] * len(m.polygons))
    if level: sub = H.modifiers.new('s', 'SUBSURF'); sub.levels = sub.render_levels = level; active(H); bpy.ops.object.modifier_apply(modifier='s')
    import bmesh; bm = bmesh.new(); bm.from_mesh(me); rl = bm.verts.layers.float_vector['rest']; hem = lambda v: float(collar(np.array([v[rl][:]]))[0]); near_ = lambda v: v[rl][2] > 1.38 and abs(v[rl][0]) < .16
    for _ in range(2): bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if any(near_(v) and abs(hem(v)) < .012 for v in e.verts)], cuts=1, use_grid_fill=True)
    for _ in range(14): bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if near_(v) and -.030 < hem(v) < .014], factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if hem(v) < -.0035 and near_(v)], context='VERTS')  # Fine enough here that the edge the shader draws always has cloth under it.
    bm.to_mesh(me); bm.free()
    EYES[b] = tuple(eye[0]); EYES['r'] = er
    return H, dict(facts, eye=eye, er=er, h=h[used])

def photo_line(F, UV, n):
    """Metres inside the hair of the photo, per vertex."""
    import rocket; out = np.full(n, -1.)
    for f, u in zip(F, UV):
        for i, (a, b) in zip(f, u): out[i] = max(out[i], (float(rocket.hairline(a * 800)) - (1 - b) * 800) * .00038)
    return out
def refine(h, F, UV):
    """Smooths a coarse head before it is seated, so that the neck follows the body closely."""
    _, one, inv = np.unique(np.round(h, 4), axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); good = [i for i, f in enumerate(F) if len({int(inv[q]) for q in f}) == len(f)]; UV = [UV[i] for i in good]; F = [[int(inv[q]) for q in F[i]] for i in good]; h = h[one]
    m = bpy.data.meshes.new('t'); m.from_pydata(h.tolist(), [], F); q = bpy.data.objects.new('t', m); bpy.context.collection.objects.link(q); lay = m.uv_layers.new(name='UVMap'); lay.data.foreach_set('uv', np.array([c for f in UV for c in f], np.float32).ravel()); s = q.modifiers.new('s', 'SUBSURF'); s.levels = 2; active(q); bpy.ops.object.modifier_apply(modifier='s')
    m = q.data; m.validate(); u = np.empty(len(m.loops) * 2, np.float32); m.uv_layers[0].data.foreach_get('uv', u); u = u.reshape(-1, 2); out = coords(m).astype(float), [list(p.vertices) for p in m.polygons], [[tuple(u[l]) for l in p.loop_indices] for p in m.polygons]; bpy.data.objects.remove(q); return out
def woman_head(arm, o, r):
    import rocket; k = 1.69 / 1.73; v, F, UV, K, eye, er = rocket.head(k); z = rp.SC * S; crown = r[:, 2].max(); e0 = np.array(EYES['f']); f = lambda q: (q - eye.mean(0)) / z + [0, e0[1], e0[2]]
    used = np.unique([i for q in F for i in q]); new = np.full(len(v), -1); new[used] = np.arange(len(used)); h = f(v[used]); F = [[int(new[i]) for i in q] for q in F]; e = f(eye); up = h[:, 2] > 1.60; print('WOMAN crown', round(float(h[:, 2].max()), 4), 'of', round(float(crown), 4), 'width', round(float(np.ptp(h[up][:, 0])), 4), 'back', round(float(h[h[:, 2] > 1.55][:, 1].max()), 4), 'eyes', e.round(4).tolist(), 'r', round(er, 4))
    ok = [i for i, q in enumerate(K) if q == 'face']; return seat(arm, o, r, *refine(h, [F[i] for i in ok], [UV[i] for i in ok]), e, er / S * .965, {}, level=0)  # The game brings its own eyes.
def woman_skin():
    import rocket; m = material('photo', (1, 1, 1), .5); n = m.node_tree; K = n.links; bs = n.nodes['Principled BSDF']; nd = n.nodes.new; uv = nd('ShaderNodeUVMap'); uv.uv_map = 'UVMap'
    t = nd('ShaderNodeTexImage'); t.image = bpy.data.images.load(rocket.paint()); K.new(uv.outputs[0], t.inputs[0]); a = nd('ShaderNodeAttribute'); a.attribute_name = 'rest'; s = nd('ShaderNodeSeparateXYZ'); K.new(a.outputs['Vector'], s.inputs[0]); r = nd('ShaderNodeMapRange'); r.interpolation_type = 'SMOOTHSTEP'; lean = nd('ShaderNodeMath'); lean.operation = 'MULTIPLY_ADD'; K.new(s.outputs[1], lean.inputs[0]); lean.inputs[1].default_value = -.35; K.new(s.outputs[2], lean.inputs[2]); K.new(lean.outputs[0], r.inputs[0]); r.inputs[1].default_value, r.inputs[2].default_value = 1.475, 1.435
    x = nd('ShaderNodeMix'); x.data_type = 'RGBA'; K.new(r.outputs[0], x.inputs[0]); K.new(t.outputs[0], x.inputs[6]); x.inputs[7].default_value = (.46, .25, .17, 1); K.new(x.outputs[2], bs.inputs['Base Color'])
    q = nd('ShaderNodeTexImage'); q.image = bpy.data.images.load(f'{rocket.DIR}{rocket.SRC}/Textures/{rocket.PRE}_head_normal.tga'); q.image.colorspace_settings.name = 'Non-Color'; K.new(uv.outputs[0], q.inputs[0]); nm = nd('ShaderNodeNormalMap'); nm.uv_map = 'UVMap'; g = nd('ShaderNodeMapRange'); g.interpolation_type = 'SMOOTHSTEP'; K.new(lean.outputs[0], g.inputs[0]); g.inputs[1].default_value, g.inputs[2].default_value, g.inputs[4].default_value = 1.468, 1.500, .7; K.new(g.outputs[0], nm.inputs[0]); K.new(q.outputs[0], nm.inputs[1])
    z = nd('ShaderNodeTexNoise'); z.inputs['Scale'].default_value = 900; K.new(a.outputs['Vector'], z.inputs['Vector']); h = nd('ShaderNodeMath'); h.operation = 'MULTIPLY'; h.inputs[1].default_value = .00012; K.new(z.outputs[0], h.inputs[0]); b = nd('ShaderNodeBump'); b.inputs['Strength'].default_value = 1; b.inputs['Distance'].default_value = 1; K.new(h.outputs[0], b.inputs['Height']); K.new(nm.outputs[0], b.inputs['Normal']); K.new(b.outputs[0], bs.inputs['Normal']); return m
def skin(facts, photo_uv='photo'):
    """The photo, brought to the game's base skin tone so that the rider's own tone can tint it, with hair painted under the cards and pores as bumps."""
    if rp.BODY == 'f': return woman_skin()
    b = rp.BODY; im = bpy.data.images.load(SCRATCH + '/mhskin/' + PHOTO[b], check_existing=True); px = np.array(im.pixels[:], np.float32).reshape(2048, 2048, 4)[::-1]; X = slice(1620 + 150, 1620 + 200); col = np.concatenate([px[X2, X, :3].reshape(-1, 3) for X2 in (slice(870 + 60, 870 + 110), slice(870 + 260, 870 + 310))]); lin = np.where(col < .04045, col / 12.92, ((col + .055) / 1.055) ** 2.4).mean(0); gain = np.array([.46, .25, .17]) / lin; print('TONE', b, lin.round(3), gain.round(3))
    m = material('photo', (1, 1, 1), .5); n = m.node_tree; K = n.links
    def nd(t, **k):
        q = n.nodes.new('ShaderNode' + t)
        for a, v in k.items(): setattr(q, a, v)
        return q
    def mth(op, *a):
        q = nd('Math', operation=op)
        for i, v in enumerate(a): K.new(v, q.inputs[i]) if hasattr(v, 'links') else setattr(q.inputs[i], 'default_value', v)
        return q.outputs[0]
    def step(a, e0, e1): q = nd('MapRange', interpolation_type='SMOOTHSTEP'); K.new(a, q.inputs[0]); q.inputs[1].default_value, q.inputs[2].default_value = e0, e1; return q.outputs[0]
    def mix(f, a, c):
        q = nd('Mix', data_type='RGBA'); K.new(f, q.inputs[0]) if hasattr(f, 'links') else setattr(q.inputs[0], 'default_value', f)
        for v, i in ((a, 6), (c, 7)): K.new(v, q.inputs[i]) if hasattr(v, 'links') else setattr(q.inputs[i], 'default_value', (*v, 1))
        return q.outputs[2]
    rest = nd('Attribute', attribute_name='rest').outputs['Vector']; sx = nd('SeparateXYZ'); K.new(rest, sx.inputs[0]); x, y, z = sx.outputs; hl = nd('Attribute', attribute_name='g_hair').outputs['Fac']
    def noise(s, d=3): q = nd('TexNoise'); q.inputs['Scale'].default_value = s; q.inputs['Detail'].default_value = d; K.new(rest, q.inputs['Vector']); return q.outputs[0]
    u = nd('UVMap', uv_map=photo_uv); t = nd('TexImage'); t.image = im; K.new(u.outputs[0], t.inputs[0]); g = nd('Mix', data_type='RGBA', blend_type='MULTIPLY'); g.inputs[0].default_value = 1; g.clamp_result = False; K.new(t.outputs[0], g.inputs[6]); g.inputs[7].default_value = (*gain, 1); c = g.outputs[2]
    c = mix(step(z, 1.470, 1.440), c, (.46, .25, .17)); lm = facts['lm']; mo = lm[48:60].mean(0); mw = abs(lm[54, 0] - lm[48, 0]) / 2; ell = lambda rx, rz: mth('ADD', mth('POWER', mth('ABSOLUTE', mth('DIVIDE', x, rx)), 2), mth('POWER', mth('ABSOLUTE', mth('DIVIDE', mth('SUBTRACT', z, float(mo[2])), rz)), 2))
    if b == 'm':
        beard = mth('MULTIPLY', mth('MULTIPLY', step(z, float(lm[33, 2]) + .002, float(lm[33, 2]) - .006), step(y, -.040, -.064)), step(ell(mw * 1.12, .0125), .9, 1.35)); c = mix(mth('MULTIPLY', beard, .22), c, (.20, .14, .12)); c = mix(mth('MULTIPLY', mth('MULTIPLY', beard, step(noise(1000, 1), .55, .68)), .45), c, (.10, .065, .052))
    for side in (0, 1):  # Colour under the brow hairs.
        q = lm[17:22] if side == 0 else lm[22:27]; co = np.polyfit(q[:, 0], q[:, 2], 2); arc = mth('ADD', mth('MULTIPLY', mth('ADD', mth('MULTIPLY', x, float(co[0])), float(co[1])), x), float(co[2])); lo, hi = sorted((float(q[0, 0]), float(q[-1, 0]))); band = mth('MULTIPLY', mth('MULTIPLY', step(mth('ABSOLUTE', mth('SUBTRACT', z, arc)), .0042, .0012), mth('MULTIPLY', step(x, lo - .002, lo + .008), step(x, hi + .002, hi - .008))), step(y, -.07, -.085)); c = mix(mth('MULTIPLY', band, .78 if b == 'm' else .66), c, (.070, .042, .030))
    c = mix(mth('MULTIPLY', step(mth('ADD', hl, mth('MULTIPLY', mth('SUBTRACT', noise(300, 2), .5), .012)), -.003, .014), .94), c, (.035, .022, .016)); bs = n.nodes['Principled BSDF']; K.new(c, bs.inputs['Base Color'])
    h = mth('ADD', mth('MULTIPLY', noise(1100, 2), .00016 if b == 'm' else .00010), mth('MULTIPLY', noise(300, 3), .00014 if b == 'm' else .00008)); lipl = nd('Mapping'); K.new(rest, lipl.inputs[0]); lipl.inputs['Scale'].default_value = (900, 60, 60); ln = nd('TexNoise'); ln.inputs['Scale'].default_value = 1; K.new(lipl.outputs[0], ln.inputs['Vector']); h = mth('ADD', h, mth('MULTIPLY', mth('MULTIPLY', ln.outputs[0], step(ell(mw, .010), 1.1, .7)), .00030))
    bp = nd('Bump'); bp.inputs['Strength'].default_value = 1; bp.inputs['Distance'].default_value = 1; K.new(h, bp.inputs['Height']); K.new(bp.outputs[0], bs.inputs['Normal']); return m
