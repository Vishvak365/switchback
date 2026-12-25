"""The woman: Sports_Female_01 from Microsoft Rocketbox (MIT licence), modelled and photographed by professional artists.
head() gives her head with a slight smile. shape() bends the base body's skin onto her body, so that kit, weights and textures keep working."""
from lib import *; from mathutils.bvhtree import BVHTree
import os
SRC = os.environ.get('ROCKET', 'Professions/Sports_Female_01'); PRE = os.environ.get('ROCKET_ID', 'f021'); DIR = SCRATCH + '/rb/Assets/Avatars/'
MOOD = dict(AK_44_MouthSmileLeft=.75, AK_45_MouthSmileRight=.75, AK_07_CheekSquintLeft=.5, AK_08_CheekSquintRight=.5, AK_19_EyeSquintLeft=.25, AK_20_EyeSquintRight=.25, AK_03_BrowInnerUp=.12)
_c = {}
def raw():
    """World positions, faces, corner UVs, material name per face, skin weights and joints. Taken once, then the import is removed."""
    if _c: return _c
    old = set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=f'{DIR}{SRC}/Export/{SRC.split("/")[1]}_facial.fbx'); new = [o for o in bpy.data.objects if o not in old]; o = [q for q in new if q.type == 'MESH'][0]; arm = [q for q in new if q.type == 'ARMATURE'][0]; me = o.data
    kb = me.shape_keys.key_blocks; get = lambda k: (lambda a: (k.data.foreach_get('co', a), a.reshape(-1, 3).astype(float))[1])(np.empty(len(me.vertices) * 3, np.float32)); base = get(kb['Basis']); v = base.copy()
    for k, a in MOOD.items(): v += (get(kb[k]) - base) * a
    M = np.array(o.matrix_world); w = lambda q: q @ M[:3, :3].T + M[:3, 3]; A = np.array(arm.matrix_world); uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get('uv', uv); uv = uv.reshape(-1, 2); names = {g.index: g.name for g in o.vertex_groups}
    _c.update(v=w(v), calm=w(base), F=[list(p.vertices) for p in me.polygons], UV=[[tuple(uv[l]) for l in p.loop_indices] for p in me.polygons], mat=[me.materials[p.material_index].name for p in me.polygons], W=[{names[g.group]: g.weight for g in q.groups} for q in me.vertices], J={b.name.replace('Bip01 ', ''): A[:3, :3] @ np.array(b.head_local) + A[:3, 3] for b in arm.data.bones})
    for q in new: bpy.data.objects.remove(q)
    return _c
def head(scale):
    """Vertices in real metres, faces, UVs, kind per face ('face' or 'iris'), eye centres and radius. Mouth inside, bun and loose cards stay behind."""
    r = raw(); F, UV, K = [], [], []
    for f, uv, m in zip(r['F'], r['UV'], r['mat']):
        if 'head' not in m:  # A strap ran round her neck. Its place is filled with plain skin.
            q = r['v'][f]
            if 'body' in m and q[:, 2].min() > 1.30 and np.abs(q[:, 0]).max() < .20: F.append(f); UV.append([(.45 + .2 * a, .12 + .3 * (c - 1.45)) for a, _, c in q]); K.append('face')
            continue
        u, t = np.mean(uv, 0)
        if t < .37 and u < .19 or t < .15 and u < .20: continue  # Teeth, gums and tongue.
        eye = .19 < u < .36 and t < .17
        if not eye and u > .51 and t < .345: continue  # The bun: our own hair takes over there.
        F.append(f); UV.append(uv); K.append('iris' if eye else 'face')
    v = r['v'] * scale; e = np.unique([i for f, k in zip(F, K) if k == 'iris' for i in f]); L = e[v[e, 0] > 0]; Rr = e[v[e, 0] < 0]; fits = []
    for q in (L, Rr):  # The ball that fits her eye surface best.
        a = np.c_[2 * v[q], np.ones(len(q))]; g = np.linalg.lstsq(a, (v[q] ** 2).sum(1), rcond=None)[0]; fits.append((g[:3], math.sqrt(g[3] + g[:3] @ g[:3]))); print('EYE', g[:3].round(4), 'r', round(fits[-1][1], 4), 'spread', round(float(np.abs(np.linalg.norm(v[q] - g[:3], axis=1) - fits[-1][1]).max()), 5), 'span', np.ptp(v[q], axis=0).round(4), 'front', round(float(v[q][:, 1].min()), 4))
    c = np.array([f[0] for f in fits]); er = float(np.mean([f[1] for f in fits])); return v, F, UV, K, c, er
def shape(body, v, J, SC, S):
    """Moves the skin of the base body (metres, unposed) onto hers. J: joints of the base body in the same space."""
    r = raw(); q = r['calm']; RJ = r['J']; j = {k: np.array(p) / S for k, p in J.items()}; s = (j['shoulder'][2] - j['ankle'][2]) / (RJ['L UpperArm'][2] - RJ['L Foot'][2]); out = np.zeros_like(q); tot = np.zeros(len(q))
    zs = [RJ['L Foot'][2] - .1, RJ['L Thigh'][2], RJ['L UpperArm'][2], RJ['Neck'][2], RJ['Head'][2] + .2]; zt = [j['ankle'][2] - .1 * s, j['hip'][2], j['shoulder'][2], j['neck'][2], j['neck'][2] + s * (RJ['Head'][2] + .2 - RJ['Neck'][2])]; ym = [(RJ['L Thigh'][2], j['hip'][1] - s * RJ['L Thigh'][1]), (RJ['L UpperArm'][2], j['shoulder'][1] - s * RJ['L UpperArm'][1])]
    def trunk(p): t = np.interp(p[:, 2], [ym[0][0], ym[1][0]], [0, 1]); return np.stack([p[:, 0] * s, p[:, 1] * s + ym[0][1] * (1 - t) + ym[1][1] * t, np.interp(p[:, 2], zs, zt)], 1)
    def limb(a0, a1, b0, b1):
        d0, d1 = Vector(a1 - a0), Vector(b1 - b0); R = np.array(d0.rotation_difference(d1).to_matrix()); u = np.array(d0.normalized()); k = d1.length / d0.length
        def f(p): t = (p - a0) @ u; return b0 + ((p - a0 - t[:, None] * u) * s + t[:, None] * u * k) @ R.T
        return f
    m = np.array([-1, 1, 1.]); T = {}
    for side, sg in (('L', 1), ('R', -1)):
        t = (lambda k: j[k]) if sg > 0 else (lambda k: j[k] * m)
        for n, a, b, c, d in (('UpperArm', 'UpperArm', 'Forearm', 'shoulder', 'elbow'), ('Forearm', 'Forearm', 'Hand', 'elbow', 'wrist'), ('Thigh', 'Thigh', 'Calf', 'hip', 'knee'), ('Calf', 'Calf', 'Foot', 'knee', 'ankle')): T[f'{side} {n}'] = limb(RJ[f'{side} {a}'], RJ[f'{side} {b}'], t(c), t(d))
    N = len(q); wt = {}
    for i, w in enumerate(r['W']):
        for n, a in w.items(): n = n.replace('Bip01 ', ''); n = n if n in T else (n[:2] + 'Forearm') if any(k in n for k in ('Hand', 'Finger')) else (n[:2] + 'Calf') if any(k in n for k in ('Foot', 'Toe')) else 'trunk'; wt.setdefault(n, np.zeros(N))[i] += a
    for n, a in wt.items(): out += a[:, None] * (trunk(q) if n == 'trunk' else T[n](q)); tot += a
    out /= np.maximum(tot, 1e-6)[:, None]; tree = BVHTree.FromPolygons(out.tolist(), [f for f, m_ in zip(r['F'], r['mat']) if 'opacity' not in m_])
    p = v.astype(float); E = np.empty(len(body.data.edges) * 2, np.int32); body.data.edges.foreach_get('vertices', E); E = E.reshape(-1, 2); deg = np.maximum(np.bincount(E.ravel(), minlength=len(p)), 1); smooth = lambda a: np.stack([np.bincount(E[:, 0], a[E[:, 1], k], len(a)) + np.bincount(E[:, 1], a[E[:, 0], k], len(a)) for k in range(3)], 1) / deg[:, None]
    ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1)); Nn = np.zeros(len(p) * 3, np.float32); body.data.vertices.foreach_get('normal', Nn); Nn = Nn.reshape(-1, 3); x, y, z = (p / SC).T; ax = np.abs(x); keep = ss(.10, .17, z) * ss(1.45, 1.41, z) * (1 - ss(.93, .87, z) * ss(.30, .33, ax)) * (1 - ss(.70, .76, z) * ss(.86, .80, z) * ss(.05, .02, ax)); d = np.zeros_like(p); ok = np.zeros(len(p))
    for i in np.nonzero(keep > 0)[0]:
        h, n, _, dist = tree.find_nearest(Vector(p[i]))
        if h is not None and dist < .06 and np.dot(np.array(n), Nn[i]) > .35: d[i] = np.array(h) - p[i]; ok[i] = 1
    a, b = d * ok[:, None], np.repeat(ok[:, None], 3, 1)
    for _ in range(6): a, b = .5 * a + .5 * smooth(a), .5 * b + .5 * smooth(b)
    d = a / np.maximum(b, .05) * keep[:, None]; print('SHAPE scale', round(s, 3), 'matched', int(ok.sum()), 'of', int((keep > 0).sum()), 'move mm mean', round(float(np.linalg.norm(d, axis=1)[keep > .5].mean() * 1000), 1), 'max', round(float(np.linalg.norm(d, axis=1).max() * 1000), 1)); return p + d
def hairline(x):
    """Where the hair begins in the photo, counted from the top, on a picture 800 wide."""
    return np.interp(np.minimum(x, 800 - x), [0, 130, 150, 165, 185, 215, 240, 262, 285, 320, 360, 400], [325, 335, 310, 262, 240, 238, 240, 205, 150, 118, 98, 92])
def paint():
    """Her photo for the game. Skin is brought to the game's base tone. Hair turns grey, because grey is how the shader knows it and gives it the rider's own colour."""
    im = bpy.data.images.load(f'{DIR}{SRC}/Textures/{PRE}_head_color.tga', check_existing=True); n = im.size[0]; px = np.array(im.pixels[:], np.float32).reshape(n, n, 4)[::-1, :, :3]; lin = np.where(px < .04045, px / 12.92, ((px + .055) / 1.055) ** 2.4); k = n / 800; at = lambda x0, x1, y0, y1: lin[int(y0 * k):int(y1 * k), int(x0 * k):int(x1 * k)].reshape(-1, 3)
    tone = np.concatenate([at(290, 320, 290, 320), at(480, 510, 290, 320), at(375, 425, 135, 165)]).mean(0); skin = lin * (np.array([.46, .25, .17]) / tone); y, x = np.mgrid[0:n, 0:n] / k; x = np.minimum(x, 800 - x); skin = np.where(((lin.sum(2) < .06) & (y > 420))[..., None], [.46, .25, .17], skin); line = hairline(x); lum = lin @ [.30, .55, .15]
    box = lambda a, r: (lambda c: (c[2 * r:, 2 * r:] - c[:-2 * r, 2 * r:] - c[2 * r:, :-2 * r] + c[:-2 * r, :-2 * r]) / (4 * r * r))(np.pad(np.pad(a, r, mode='edge').cumsum(0).cumsum(1), ((1, 0), (1, 0)))[:n + 2 * r, :n + 2 * r]); hp = (lum - box(lum, 12)) / (box(lum, 12) + .02)
    t = np.clip((line - y + 8 - hp * 48) / 26, 0, 1); m = (t * t * (3 - 2 * t) * (y < 345))[..., None]; hair = lum / lum[(line - y > 30) & (y < 300)].mean(); g = np.clip(hair, .1, 3.2)[..., None] * .20; out = np.clip(skin * (1 - m) + g * m, 0, 1); srgb = np.where(out < .0031308, out * 12.92, 1.055 * out ** (1 / 2.4) - .055); path = SCRATCH + '/rb/face.png'; q = bpy.data.images.new('facepaint', n, n); a = np.ones((n, n, 4), np.float32); a[..., :3] = srgb[::-1]; q.pixels.foreach_set(a.ravel()); q.filepath_raw = path; q.file_format = 'PNG'; q.save(); print('TONE f', tone.round(3)); return path
