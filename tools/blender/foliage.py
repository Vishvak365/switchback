"""Models real twigs, needle by needle, and photographs them flat into one atlas: colour + alpha, and normals."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from lib import *
import random
def emit(name, color, vary=.25, normal=False):
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree; N, K = n.nodes, n.links; N.remove(N['Principled BSDF']); e = N.new('ShaderNodeEmission'); K.new(e.outputs[0], N['Material Output'].inputs[0])
    if normal:
        g = N.new('ShaderNodeNewGeometry'); a = N.new('ShaderNodeVectorMath'); a.operation = 'MULTIPLY_ADD'; K.new(g.outputs['Normal'], a.inputs[0]); a.inputs[1].default_value = a.inputs[2].default_value = (.5, .5, .5); K.new(a.outputs[0], e.inputs[0]); return m
    at = N.new('ShaderNodeAttribute'); at.attribute_name = 'tint'; ao = N.new('ShaderNodeAmbientOcclusion'); ao.inputs['Distance'].default_value = .03; ao.samples = 8; x = N.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs[0].default_value = 1; r = N.new('ShaderNodeMapRange'); K.new(ao.outputs['AO'], r.inputs[0]); r.inputs[3].default_value = .35; K.new(at.outputs['Color'], x.inputs[6]); K.new(r.outputs[0], x.inputs[7]); K.new(x.outputs[2], e.inputs[0]); return m
class Quads:
    def __init__(s): s.v, s.f, s.c = [], [], []
    def leaf(s, p, d, side, L, w, col, fold=.0, shape=(.55, 1, .75, .0)):
        """A pointed blade along d, folded along its middle."""
        up = np.cross(d, side); b = len(s.v); k = len(shape)
        for i, q in enumerate(shape):
            t = i / (k - 1); c = p + d * L * t - up * (t * t) * L * .06; s.v += [c - side * w * q + up * fold * w * q, c, c + side * w * q + up * fold * w * q]; s.c += [col] * 3
        for i in range(k - 1): a = b + i * 3; s.f += [(a, a + 1, a + 4, a + 3), (a + 1, a + 2, a + 5, a + 4)]
    def stem(s, a, b, r0, r1, col, seg=6):
        d = (b - a) / max(np.linalg.norm(b - a), 1e-9); u = np.cross(d, [0, 0, 1.]); u = u / max(np.linalg.norm(u), 1e-6) if np.linalg.norm(u) > 1e-3 else np.array([1., 0, 0]); w = np.cross(d, u); k = len(s.v)
        for p, r in ((a, r0), (b, r1)):
            for i in range(seg): t = i * 2 * math.pi / seg; s.v.append(p + (u * math.cos(t) + w * math.sin(t)) * r); s.c.append(col)
        for i in range(seg): s.f.append((k + i, k + (i + 1) % seg, k + seg + (i + 1) % seg, k + seg + i))
    def obj(s, name, loc):
        me = bpy.data.meshes.new(name); me.from_pydata((np.array(s.v) + loc).tolist(), [], s.f); a = me.color_attributes.new('tint', 'FLOAT_COLOR', 'POINT'); a.data.foreach_set('color', np.c_[np.array(s.c), np.ones(len(s.c))].astype(np.float32).ravel()); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o
def nrm(v): return v / np.linalg.norm(v)
def twig(q, rng, p, d, L, kind, depth):
    """Grow a twig with needles; returns its points."""
    n = max(4, int(L / .02)); pts = [p]; bend = rng.uniform(-.25, .25)
    for i in range(n): d = nrm(d + np.array([-d[1], d[0], 0]) * bend / n + np.array([0, 0, rng.uniform(-.04, .02)])); pts.append(pts[-1] + d * L / n)
    pts = np.array(pts); wood = np.array([.16, .09, .045]) * rng.uniform(.8, 1.2) if kind != 'birch' else np.array([.10, .055, .035])
    for i in range(n): q.stem(pts[i], pts[i + 1], .0042 * (1 - i / n * .7) * (1.6 if depth == 0 else .7), .0042 * (1 - (i + 1) / n * .7) * (1.6 if depth == 0 else .7), wood, 5)
    if kind == 'spruce':
        for j in range(int(L * 1500)):
            t = rng.random(); i = min(int(t * n), n - 1); c = pts[i] + (pts[i + 1] - pts[i]) * (t * n - i); dd = nrm(pts[i + 1] - pts[i]); a = rng.uniform(-.35, math.pi + .35); s1 = nrm(np.cross(dd, [0, 0, 1.])); out = s1 * math.cos(a) + np.array([0, 0, 1.]) * math.sin(a); dr = nrm(dd * rng.uniform(.65, 1.0) + out * rng.uniform(.65, .95)); young = t > .80 and depth > 0
            base = np.array([.045, .105, .030]) if not young else np.array([.10, .20, .045]); col = base * rng.uniform(.65, 1.35) * np.array([rng.uniform(.85, 1.25), 1, 1]); q.leaf(c, dr, nrm(np.cross(dr, out) + 1e-6), rng.uniform(.013, .019) * (1 - .3 * (t > .95)), .00105, col, .5)
    elif kind == 'larch':
        for j in range(int(L * 75)):
            t = (j + rng.random()) / max(int(L * 75), 1); i = min(int(t * n), n - 1); c = pts[i] + (pts[i + 1] - pts[i]) * (t * n - i); dd = nrm(pts[i + 1] - pts[i]); a0 = rng.uniform(0, 6.28); s1 = nrm(np.cross(dd, [0, 0, 1.])); ax = s1 * math.cos(a0) + np.array([0, 0, 1.]) * math.sin(a0)
            for k in range(22): dr = nrm(ax * rng.uniform(.3, 1) + np.array([rng.gauss(0, .7) for _ in range(3)])); col = np.array([.13, .22, .05]) * rng.uniform(.7, 1.35); q.leaf(c, dr, nrm(np.cross(dr, ax) + 1e-6), rng.uniform(.018, .028), .0009, col, .2)
    else:
        for j in range(int(L * 62)):
            t = (j + rng.random()) / max(int(L * 62), 1); i = min(int(t * n), n - 1); c = pts[i]; dd = nrm(pts[min(i + 1, n)] - pts[i] + 1e-9); sd = 1 if j % 2 else -1; s1 = nrm(np.cross(dd, [0, 0, 1.])) * sd; dr = nrm(dd * rng.uniform(.3, .9) + s1 * rng.uniform(.5, 1) + np.array([0, 0, rng.uniform(-.5, .5)])); c2 = c + dr * .012; q.stem(c, c2, .0006, .0006, wood, 4); col = np.array([.115, .215, .040]) * rng.uniform(.65, 1.4) * np.array([rng.uniform(.8, 1.3), 1, .9]); sidev = nrm(np.cross(dr, nrm(np.array([rng.gauss(0, .5), rng.gauss(0, .5), 1.]))))
            q.leaf(c2, dr, sidev, rng.uniform(.034, .054), rng.uniform(.0125, .0185), col, rng.uniform(-.1, .35), (.15, .85, 1, .72, .38, .0))
    return pts
def spray(kind, seed, L=.94, spread=.36):
    """One flat branch end, 1 m tall, growing towards +Y."""
    rng = random.Random(seed); q = Quads(); main = twig(q, rng, np.array([0, .01, 0]), np.array([0, 1., 0]), L, kind, 0); n = len(main); y = .05 if kind != 'spruce' else .02; k = 0
    while y < L * .94:
        i = int(y / L * (n - 1)); sd = 1 if k % 2 else -1; t = y / L; ln = spread * (1 - t) ** .75 * (.55 + .45 * min(1, t / .18)) * (rng.uniform(.8, 1.12) if kind != 'birch' else rng.uniform(.35, 1.2)) + .05; a = math.radians(rng.uniform(42, 58)); d = np.array([sd * math.sin(a), math.cos(a), rng.uniform(-.10, .06)])
        sub = twig(q, rng, main[i], nrm(d), ln, kind, 1); m = len(sub)
        if ln > .10:
            s = .03
            while s < ln * .88: j = int(s / ln * (m - 1)); e = 1 if rng.random() < .5 else -1; b = math.atan2(d[1], d[0]) + e * math.radians(rng.uniform(35, 55)); twig(q, rng, sub[j], nrm(np.array([math.cos(b), math.sin(b), rng.uniform(-.15, .1)])), (ln - s) * rng.uniform(.38, .62) + .02, kind, 2); s += {'spruce': .034, 'larch': .06, 'birch': .075}[kind]
        y += {'spruce': .026, 'larch': .040, 'birch': .062}[kind] * rng.uniform(.8, 1.2); k += 1
    return q
CELLS = [('spruce', 3), ('spruce', 8), ('larch', 5), ('birch', 7)]
if __name__ == '__main__':
    clear(); T = os.path.join(SCRATCH, 'baked'); os.makedirs(T, exist_ok=True); obs = []
    for i, (k, s) in enumerate(CELLS): obs.append(spray(k, s).obj(k + str(i), np.array([(i % 2) + .5, i // 2 + .01, 0]))); print('TWIG', k, len(obs[-1].data.polygons))
    c = studio(samples=48, res=(2048, 2048)); s = bpy.context.scene; s.render.film_transparent = True; s.cycles.use_denoising = False; s.view_settings.view_transform = 'Raw'; s.render.image_settings.file_format = 'PNG'; s.render.image_settings.color_mode = 'RGBA'; c.data.type = 'ORTHO'; c.data.ortho_scale = 2; c.location = (1, 1, 3); c.rotation_euler = (0, 0, 0)
    for n, m in (('color', emit('c', None)), ('normal', emit('n', None, normal=True))):
        for o in obs: o.data.materials.clear(); o.data.materials.append(m)
        s.render.filepath = f'{T}/foliage_{n}_raw.png'; bpy.ops.render.render(write_still=True)
