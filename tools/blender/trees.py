"""Builds whole trees from the foliage atlas: three detail levels each, plus impostor views for the far hills."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from parts import *; import export as X; import random
CELL = {'spruce': [(0, 0), (1, 0)], 'larch': [(0, 1)], 'birch': [(1, 1)]}; UX = .31  # Half width of the twig inside its cell, of 1.
class Tree:
    def __init__(s): s.v, s.n, s.uv, s.f, s.m, s.ao, s.sw = [], [], [], [], [], [], []
    def strip(s, path, side, half, cell, ao, sw, center, fold=.0, crop=(0, 1), mat=1):
        """A card along a path, folded by `fold` along its middle; two quads wide when folded."""
        n = len(path); cols = (-1, 0, 1) if fold else (-1, 1); b = len(s.v)
        for i, p in enumerate(path):
            t = crop[0] + (crop[1] - crop[0]) * i / (n - 1); d = nz(path[min(i + 1, n - 1)] - path[max(i - 1, 0)]); up = nz(np.cross(side, d)); up = up if up[2] > 0 else -up
            for c in cols:
                q = p + side * half * c - up * fold * half * abs(c); s.v.append(q); o = nz(q - center); s.n.append(nz(o * .62 + up * .62 + np.array([0, 0, .18]))); s.uv.append(((cell[0] + .5 + c * UX) / 2, (cell[1] + .01 + t * .96) / 2)); s.ao.append(ao[0] + (ao[1] - ao[0]) * i / (n - 1)); s.sw.append(sw[0] + (sw[1] - sw[0]) * i / (n - 1))
        k = len(cols)
        for i in range(n - 1):
            for c in range(k - 1): a = b + i * k + c; s.f.append((a, a + 1, a + k + 1, a + k)); s.m.append(mat)
    def trunk(s, path, r, seg, vs=1.):
        b = len(s.v); L = 0
        for i, p in enumerate(path):
            L += np.linalg.norm(p - path[i - 1]) if i else 0; d = nz(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]); u = nz(np.cross(d, [0, 1., .01])); w = np.cross(d, u)
            for j in range(seg + 1): a = j * 2 * math.pi / seg; o = u * math.cos(a) + w * math.sin(a); s.v.append(p + o * r[i]); s.n.append(o); s.uv.append((j / seg * max(1, round(r[0] * 5)), L * .8 * vs)); s.ao.append(.45 if i else .6); s.sw.append(min(1, i / len(path)) * .25)
        for i in range(len(path) - 1):
            for j in range(seg): a = b + i * (seg + 1) + j; s.f.append((a, a + 1, a + seg + 2, a + seg + 1)); s.m.append(0)
    def object(s, name, mats):
        me = bpy.data.meshes.new(name); me.from_pydata(np.array(s.v).tolist(), [], s.f)
        for m in mats: me.materials.append(m)
        me.polygons.foreach_set('material_index', s.m); li = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', li); me.uv_layers.new(name='UVMap').data.foreach_set('uv', np.array(s.uv, np.float32)[li].ravel()); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.normals_split_custom_set_from_vertices(np.array(s.n).tolist())
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o['sway'] = [float(x) for x in s.sw]; o['occ'] = [float(x) for x in s.ao]; return o
nz = lambda v: np.asarray(v, float) / max(np.linalg.norm(v), 1e-9)
def conifer(kind, seed, H, lod, crown=.17, base=.07):
    rng = random.Random(seed); T = Tree(); lean = np.array([rng.uniform(-.02, .02), rng.uniform(-.02, .02), 0]); axis = lambda z: lean * z * (1 + .4 * math.sin(z * .5)) + np.array([0, 0, z]); r0 = H * .0135; n = (9, 5, 3)[lod]
    T.trunk([axis(H * i / (n - 1) * .985) - np.array([0, 0, .3 if i == 0 else 0]) for i in range(n)], [r0 * (1.35 if i == 0 else 1) * (1 - .97 * i / (n - 1)) for i in range(n)], (9, 5, 3)[lod])
    z = H * base; k = 0; larch = kind == 'larch'; gap = (.040 if larch else .030) * H ** .5 * 1.05
    while z < H * .985:
        t = (z - H * base) / (H * (1 - base)); L = H * crown * ((1 - t) ** (.80 if larch else .86)) * min(1, .62 + t * 3.2) + .28; m = (6, 6, 6)[lod] - (1 if t > .85 else 0); a0 = rng.uniform(0, 6.28)
        for j in range(m):
            zz, ln = z + rng.uniform(-.3, .3) * gap, L * rng.uniform(.70, 1.12); a = a0 + (j + rng.uniform(-.25, .25)) * 2 * math.pi / m; missing = rng.random() < .05; cell = rng.choice(CELL[kind]); dr = rng.uniform(.85, 1.15); skip2 = rng.random()
            if missing or (lod == 2 and (k + j) % 4 == 3): continue
            h = np.array([math.cos(a), math.sin(a), 0]); side = np.array([-h[1], h[0], 0]); drop = (.42 - .75 * t) * dr if not larch else (.18 - .5 * t) * dr; seg = (4, 2, 1)[lod]; o = axis(zz); path = []
            for i in range(seg + 1): q = i / seg; path.append(o + h * ln * q * (1 - .06 * abs(drop)) + np.array([0, 0, ln * (-drop * q + (.34 if not larch else .22) * q ** 2.6)]))
            half = ln * UX * (.98 if ln > 1.2 else 1.15) * (1.55 if lod == 2 else 1); cen = axis(zz - ln * .5); ao = (.22 + .15 * t, 1); sw = (.1, 1)
            T.strip(path, side, half, cell, ao, sw, cen, fold=(.42 if not larch else .3) if lod < 2 else 0)
            if lod == 0 or (lod == 1 and j % 2):  # A second spray, rolled, fills the depth of the branch.
                rl = rng.choice((-1, 1)) * rng.uniform(.5, .9); s2 = nz(side * math.cos(rl) + np.array([0, 0, 1.]) * math.sin(rl)); i0 = 1 if lod == 0 else 0; T.strip([p + np.array([0, 0, -.04 * ln]) for p in path[i0:]], s2, half * .72, rng.choice(CELL[kind]), (.3, .9), sw, cen, crop=(.25, 1))
            if lod == 0 and not larch and ln > 1.4 and skip2 < .75:  # Hanging curtains, as old spruces have.
                for q in (.42, .70): i = min(int(q * seg), seg - 1); p = path[i] + (path[i + 1] - path[i]) * (q * seg - i); g = ln * rng.uniform(.26, .36); T.strip([p, p + h * g * .15 - np.array([0, 0, g * .55]), p + h * g * .2 - np.array([0, 0, g])], nz(side + h * rng.uniform(-.6, .6)), g * .42, cell, (.45, .7), (.5, 1), cen)
        z += gap * (1 - .45 * t) * rng.uniform(.85, 1.15) * (1.25 if lod == 2 else 1); k += 1
    top = axis(H * .93); T.strip([top, axis(H * 1.02)], np.array([1., 0, 0]), .32, CELL[kind][0], (.8, 1), (.2, .3), axis(H * .8)); T.strip([top, axis(H * 1.02)], np.array([0, 1., 0]), .32, CELL[kind][0], (.8, 1), (.2, .3), axis(H * .8)); return T
def broadleaf(seed, H, lod):
    rng = random.Random(seed); T = Tree(); kind = 'birch'; cen = np.array([0, 0, H * .62]); leaves = []
    def grow(p, d, L, r, depth):
        n = (5, 3, 2)[lod]; path = [p]
        for i in range(n - 1): d = nz(d + np.array([rng.gauss(0, .10), rng.gauss(0, .10), .05 if depth < 2 else -.03])); path.append(path[-1] + d * L / (n - 1))
        for _ in range(5 - n): rng.gauss(0, 1); rng.gauss(0, 1)
        if depth < (3, 2, 2)[lod]: T.trunk(path, [r * (1 - .45 * i / (n - 1)) for i in range(n)], max(3, (9, 6, 4)[lod] - 2 * depth))
        if depth >= 2: leaves.append((path, L, depth))
        if depth == 3: return
        for i in range((7, 5, 4)[depth]):
            q = rng.uniform(.38, 1) if depth else .32 + .66 * i / 6; k = min(int(q * (n - 1)), n - 2); b = path[k] + (path[k + 1] - path[k]) * (q * (n - 1) - k); a = rng.uniform(0, 6.28) + i * 2.4; w = rng.uniform(.55, .95); u = nz(np.cross(d, [math.cos(a), math.sin(a), .3])); grow(b, nz(d * math.cos(w) + u * math.sin(w)), L * rng.uniform(.52, .68) * (1.1 - .35 * q if depth == 0 else 1), r * .42, depth + 1)
    grow(np.array([0, 0, -.2]), np.array([0, 0, 1.]), H * .74, H * .014, 0)
    for i, (path, L, dp) in enumerate(leaves):
        for h, q in enumerate((.16, .30, .42, .55, .67, .78, .89, 1.)):
            z1, z2, z3, z4 = rng.gauss(0, .55), rng.gauss(0, .55), rng.uniform(0, 3.14), rng.uniform(.8, 1.2)
            if lod == 1 and (i * 3 + h) % 5 > 2 or lod == 2 and (i * 8 + h) % 7 > 0: continue
            k = min(int(q * (len(path) - 1)), len(path) - 2); a = path[k] + (path[k + 1] - path[k]) * (q * (len(path) - 1) - k); d = nz(nz(path[-1] - path[0]) + np.array([z1, z2, -.15])); g = .86 * z4 * (1, 1.25, 2.1)[lod]; e = a + d * g; u = nz(np.cross(d, [0, 0, 1.]) + 1e-6); s1 = nz(u * math.cos(z3) + np.cross(d, u) * math.sin(z3)); dist = np.linalg.norm((a + e) / 2 - cen) / (H * .36); ao = .30 + .65 * min(1, dist) ** 1.5
            T.strip([a, (a + e) / 2 + np.array([0, 0, .03 * g]), e - np.array([0, 0, .12 * g])] if lod == 0 else [a, e], s1, g * .40, CELL[kind][0], (ao * .85, ao), (.4, 1), cen, crop=(.08, 1))
    return T
def foliage_mat():
    m = material('foliage', (.1, .2, .05), .75); n = m.node_tree; N, K = n.nodes, n.links; t = N.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(os.path.join(SCRATCH, 'baked/foliage_color.png')); b = N['Principled BSDF']; K.new(t.outputs[0], b.inputs['Base Color']); K.new(t.outputs[1], b.inputs['Alpha']); b.inputs['Transmission Weight'].default_value = 0; return m
SPEC = [('spruce1', lambda l: conifer('spruce', 1, 17, l)), ('spruce2', lambda l: conifer('spruce', 2, 22, l, .145, .10)), ('spruce3', lambda l: conifer('spruce', 5, 9, l, .215, .02)), ('larch', lambda l: conifer('larch', 3, 16, l, .19, .16)), ('birch', lambda l: broadleaf(4, 11, l))]
if __name__ == '__main__':
    clear(); mats = [material('bark', (.13, .085, .055), .9), foliage_mat()]; names = {'bark': 0, 'foliage': 1}; show = []
    for i, (n, f) in enumerate(SPEC):
        lods = []
        for l in range(3): o = f(l).object(f'{n}_{l}', mats); lods.append(X.arrays(o, {}, names)); o.location.x = i * 9 + (0, 0, 0)[l]; o.location.y = l * 14; show.append(o)
        # Vertex occlusion travels in m.y
        X.write(ROOT + f'/Assets/models/{n}.sbm', lods, dict(materials=[dict(name='bark'), dict(name='foliage')]))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SCRATCH, 'trees.blend')); c = studio(samples=24, res=(1300, 640)); bpy.context.scene.cycles.transparent_max_bounces = 32; g = bpy.data.meshes.new('g'); g.from_pydata([(-90, -90, 0), (90, -90, 0), (90, 90, 0), (-90, 90, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.10, .13, .05), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g))
    for o in show: o.hide_render = not o.name.endswith('_0')
    shot(c, (36, -20, 5), (36, 0, 6.0), 't1', 32)
    for o in show: o.hide_render = False
    shot(c, (18, 62, 6), (18, 28, 8), 't2', 32)
