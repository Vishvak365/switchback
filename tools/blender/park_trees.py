"""The park's trees, grown limb by limb: elm, oak, plane, cherry and pine, three detail levels each. The leaves come from the season's picture (park_leaves.py)."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from trees import *; import trees as T0
CELLS = dict(elm=(0, 0), oak=(1, 0), plane=(1, 0), cherry=(0, 1), pine=(1, 1))
# height, where the crown starts, limbs, their angle from upright, limb length, arch, trunk width, card size
KIND = dict(elm=(24, .22, 9, .50, .56, -.06, .0155, 1.0), oak=(22, .20, 13, 1.10, .40, .03, .0175, 1.0), plane=(25, .28, 13, .92, .34, .05, .0165, 1.05), cherry=(8, .16, 9, .98, .50, 0, .020, .55))
def grown(kind, seed, lod):
    H, base, limbs, tilt, reach, arch, girth, card = KIND[kind]; rng = random.Random(seed); T = Tree(); twigs = []; cen = np.array([0, 0, H * .62]); fork = kind in ('elm', 'cherry')
    def go(p, d, L, r, depth):
        n = (7, 6, 5, 4)[depth]; path, rad = [p], [r]
        for i in range(n - 1):
            g = np.array([rng.gauss(0, .11), rng.gauss(0, .11), rng.gauss(0, .05)]) * (.35 if depth == 0 else .95); lift = (0, .10 + arch, .02, -.05)[depth] - (.20 * i / n if kind == 'elm' and depth in (1, 2) else 0); d = nz(d + g + np.array([0, 0, lift])); path.append(path[-1] + d * L / (n - 1)); rad.append(r * (1 - (.42 if depth == 0 else .72) * (i + 1) / (n - 1)))
        keep = (4, 3, 2)[lod]; step = (1, 1, 2)[lod]
        if depth < keep:
            q = list(range(0, n, step)); q = q if q[-1] == n - 1 else q + [n - 1]; rr = [rad[i] for i in q]
            if depth == 0: rr[0] *= 1.45; T.trunk([path[0] - np.array([0, 0, .5])] + [path[i] + (np.array([0, 0, .35]) if i == 0 else 0) for i in q], [rr[0] * 1.15] + [rr[0] * .82] + rr[1:], (14, 9, 6)[lod])
            else: T.trunk([path[i] for i in q], rr, max(3, (9, 6, 4)[lod] - 2 * (depth - 1)))
        if depth == 3 or depth == 2: twigs.append((path, L, depth))
        if depth == 3: return
        kids = (limbs, 9, 5)[depth]
        for i in range(kids):
            t = (base / .72 + (1 - base / .72) * (i + .5) / kids if not fork else .72 + .28 * (i + .5) / kids) if depth == 0 else rng.uniform(.25, 1) if i else 1.; k = min(int(t * (n - 1)), n - 2); b = path[k] + (path[k + 1] - path[k]) * (t * (n - 1) - k); rb = rad[k] + (rad[k + 1] - rad[k]) * (t * (n - 1) - k); a = i * 2.39996 + rng.uniform(-.2, .2)
            if depth == 0: w = tilt * rng.uniform(.85, 1.12) * (1.30 - .85 * t if not fork else .62 + .75 * ((i * 5) % kids) / kids); h = np.array([math.cos(a), math.sin(a), 0]); go(b, nz(h * math.sin(w) + np.array([0, 0, 1.]) * math.cos(w)), H * reach * rng.uniform(.90, 1.10) * ((math.sin(math.pi * (.30 + .62 * (t - base / .72) / (1 - base / .72))) ** .8) if not fork else 1.08 - .25 * ((i * 5) % kids) / kids), rb * rng.uniform(.46, .62), 1)
            else: u = nz(np.cross(d, [math.cos(a), math.sin(a), .3])); w = rng.uniform(.45, .95) if i else .2; go(b, nz(d * math.cos(w) + u * math.sin(w)), L * rng.uniform(.42, .62) * (1.12 - .35 * t), rb * rng.uniform(.5, .7), depth + 1)
    go(np.array([0, 0, 0.]), nz([rng.uniform(-.03, .03), rng.uniform(-.03, .03), 1.]), H * (.72 if not fork else base + .08), H * girth, 0); cell = CELLS[kind]; c0 = 0
    for i, (path, L, dp) in enumerate(twigs):
        for h, q in enumerate((.25, .45, .62, .80, 1.) if dp == 2 else (.10, .24, .38, .50, .62, .74, .86, 1.)):
            z = [rng.gauss(0, .5), rng.gauss(0, .5), rng.uniform(0, 3.14), rng.uniform(.75, 1.25)]; c0 += 1
            if lod == 1 and (c0 * 7) % 10 > 3 or lod == 2 and (c0 * 7) % 40 > 3: continue
            k = min(int(q * (len(path) - 1)), len(path) - 2); a = path[k] + (path[k + 1] - path[k]) * (q * (len(path) - 1) - k); d = nz(nz(path[-1] - path[0]) + np.array([z[0], z[1], -.10])); g = card * z[3] * (1, 1.40, 2.75)[lod]; e = a + d * g; u = nz(np.cross(d, [0, 0, 1.]) + 1e-6); s1 = nz(u * math.cos(z[2]) + np.cross(d, u) * math.sin(z[2])); dist = np.linalg.norm(((a + e) / 2 - cen) * [1, 1, 1.1]) / (H * .42); ao = .28 + .68 * min(1, dist) ** 1.5
            T.strip([a, (a + e) / 2 + np.array([0, 0, .04 * g]), e - np.array([0, 0, .10 * g])] if lod == 0 else [a, e], s1, g * .42, cell, (ao * .85, ao), (.35, 1), cen, crop=(.03, 1))
    return T
def pine(lod):
    T0.CELL['pine'] = [CELLS['pine']]; T0.CELL['spruce'] = [CELLS['pine']]; return conifer('pine', 11, 19, lod, .20, .26)
SPEC = [(k, lambda l, k=k, s=s: grown(k, s, l)) for k, s in (('elm', 3), ('oak', 12), ('plane', 7), ('cherry', 5))] + [('pine', pine)]
if __name__ == '__main__':
    clear(); season = sys.argv[-1] if sys.argv[-1] in ('spring', 'summer', 'autumn', 'winter') else 'summer'; m = material('foliage', (.1, .2, .05), .75); n = m.node_tree; t = n.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(os.path.join(SCRATCH, f'baked/leaves_{season}_color.png')); b = n.nodes['Principled BSDF']; n.links.new(t.outputs[0], b.inputs['Base Color']); n.links.new(t.outputs[1], b.inputs['Alpha']); mats = [material('bark', (.13, .10, .08), .9), m]; names = {'bark': 0, 'foliage': 1}; show = []
    for i, (n, f) in enumerate(SPEC):
        lods = []
        for l in range(3): o = f(l).object(f'{n}_{l}', mats); lods.append(X.arrays(o, {}, names)); o.location = (i * 21, l * 40, 0); show.append(o)
        P = lods[0][0]['p']; print('SIZE', n, 'height', round(float(P[:, 1].max()), 1), 'radius', round(float(np.hypot(P[:, 0], P[:, 2]).max()), 1)); X.write(ROOT + f'/Assets/models/park_{n}.sbm', lods, dict(materials=[dict(name='bark'), dict(name='foliage')]))
    c = studio(samples=24, res=(1500, 760)); bpy.context.scene.cycles.transparent_max_bounces = 32; g = bpy.data.meshes.new('g'); g.from_pydata([(-190, -190, 0), (190, -190, 0), (190, 190, 0), (-190, 190, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.10, .13, .05), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g))
    for o in show: o.hide_render = not o.name.endswith('_0')
    shot(c, (42, -62, 9), (42, 0, 11.5), 'park_' + season, 24)
    if season == 'summer':
        for o in show: o.hide_render = not o.name.endswith('_2')
        shot(c, (42, 18, 9), (42, 80, 11.5), 'park_lod2', 24)
