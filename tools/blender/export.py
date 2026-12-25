"""Writes .sbm: a JSON header, then vertices (48 bytes), then 32-bit indices. App axes: x right, y up, z back (forward is -z)."""
from lib import *
import json, struct
TO_APP = np.array([[-1, 0, 0], [0, 0, 1], [0, 1, 0]], float)
EXTRA = []  # Welded positions on the unposed body, one array per arrays() call that had them.
def arrays(o, bones, mats, ao=None):
    """Unwelded corners, welded again by value. bones: vertex group name -> bone index. mats: material name -> index."""
    me = o.data
    if any(p.loop_total > 4 for p in me.polygons):  # Tangents need triangles and quads.
        import bmesh; b = bmesh.new(); b.from_mesh(me); bmesh.ops.triangulate(b, faces=[f for f in b.faces if len(f.verts) > 4]); b.to_mesh(me); b.free()
    me.calc_loop_triangles()
    if me.uv_layers: me.calc_tangents()
    nl = len(me.loops); get = lambda c, k, n, t=np.float32: (lambda a: (c.foreach_get(k, a), a.reshape(-1, n) if n > 1 else a)[1])(np.empty(len(c) * n, t))
    vi = get(me.loops, 'vertex_index', 1, np.int32); P = coords(me) @ TO_APP.T; M = np.array(o.matrix_world); assert np.allclose(M, np.eye(4)), o.name; N = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get('vector', N); N = N.reshape(-1, 3) @ TO_APP.T
    T = get(me.loops, 'tangent', 3) @ TO_APP.T; sg = get(me.loops, 'bitangent_sign', 1); uv = get(me.uv_layers.active.data, 'uv', 2); W = np.zeros((len(me.vertices), 4), np.uint8); I = np.zeros_like(W); names = {g.index: g.name for g in o.vertex_groups}
    for v in me.vertices:
        w = {}
        for g in v.groups:
            b = bones.get(names[g.group])
            if b is not None and g.weight > 0: w[b] = w.get(b, 0) + g.weight
        w = sorted(w.items(), key=lambda q: -q[1])[:4] or [(0, 1.)]; t = sum(q[1] for q in w); q = [int(round(k[1] / t * 255)) for k in w]; q[0] += 255 - sum(q)
        for i, (b, _) in enumerate(w): I[v.index, i] = b; W[v.index, i] = q[i]
    lt = get(me.loop_triangles, 'loops', 3, np.int32); mi = get(me.loop_triangles, 'material_index', 1, np.int32); slot = np.array([mats.setdefault(m.name.split('.')[0], len(mats)) for m in me.materials]); lm = np.zeros(nl, np.uint8); lm[lt.ravel()] = np.repeat(slot[mi], 3)
    A = np.full(nl, 255, np.uint8) if ao is None else np.clip(ao[vi] * 255, 0, 255).astype(np.uint8)
    d = np.zeros(nl, np.dtype([('p', '<f4', 3), ('n', '<i2', 4), ('t', '<i2', 4), ('uv', '<f4', 2), ('i', 'u1', 4), ('w', 'u1', 4), ('m', 'u1', 4)])); q = lambda a: np.clip(np.round(a * 32767), -32767, 32767)
    d['p'] = P[vi]; d['n'][:, :3] = q(N); d['t'][:, :3] = q(T); d['t'][:, 3] = np.where(sg < 0, -32767, 32767); d['uv'] = np.stack([uv[:, 0], 1 - uv[:, 1]], 1); d['i'] = I[vi]; d['w'] = W[vi]; d['m'][:, 0] = lm; d['m'][:, 1] = A
    if o.get('occ'): A = np.clip(np.array(o['occ'])[vi] * 255, 0, 255).astype(np.uint8); d['m'][:, 1] = A
    if o.get('sway'): d['m'][:, 2] = np.clip(np.array(o['sway'])[vi] * 255, 0, 255)
    k = d.copy(); k['p'] = np.round(k['p'], 5); k['n'] = k['n'] // 64; k['t'] = np.sign(k['t'] // 8192); k['uv'] = np.round(k['uv'], 5); _, first, inv = np.unique(k.view(np.dtype((np.void, k.dtype.itemsize))), return_index=True, return_inverse=True)
    if 'rest' in me.attributes: r = np.empty(len(me.vertices) * 3, np.float32); me.attributes['rest'].data.foreach_get('vector', r); g = np.empty(len(me.vertices), np.float32); me.attributes['g_arm'].data.foreach_get('value', g); EXTRA.append(np.concatenate([r.reshape(-1, 3), g[:, None]], 1)[vi][first].astype(np.float32))
    else: EXTRA.append(np.full((len(first), 4), 9, np.float32))
    return d[first], inv.ravel()[lt].astype(np.uint32)
def write(path, lods, meta):
    """lods: list of (vertices, triangles)."""
    vb = b''.join(v.tobytes() for v, _ in lods); ib = b''.join(t.tobytes() for _, t in lods); out, a, b = [], 0, 0
    for v, t in lods: out.append(dict(vertexStart=a, vertexCount=len(v), indexStart=b, indexCount=t.size)); a += len(v); b += t.size
    h = json.dumps(dict(meta, lods=out)).encode(); h += b' ' * (-(len(h) + 12) % 16); os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f: f.write(b'SBM1' + struct.pack('<II', len(h), len(vb)) + h + vb + ib)
    print('WROTE', os.path.basename(path), [(len(v), len(t)) for v, t in lods], round((len(vb) + len(ib)) / 1e6, 1), 'MB')
def bake(o, mat, path, kind, size=2048, non_color=False, margin=16):
    im = bpy.data.images.new(os.path.basename(path), size, size, alpha=False, is_data=non_color); im.filepath_raw = path; im.file_format = 'PNG'; o.data.materials.clear(); o.data.materials.append(mat); n = mat.node_tree.nodes.new('ShaderNodeTexImage'); n.image = im; mat.node_tree.nodes.active = n
    bpy.ops.object.select_all(action='DESELECT'); active(o); s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.samples = 24 if kind == 'AO' else 4; s.render.bake.margin = margin; s.render.bake.use_pass_direct = s.render.bake.use_pass_indirect = False; s.render.bake.use_pass_color = True; bpy.ops.object.bake(type=kind); im.save(); print('BAKED', os.path.basename(path))
