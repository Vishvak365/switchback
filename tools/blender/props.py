"""Rocks, grass, flowers, road furniture and alpine buildings."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from parts import *; import export as X; import random
from mathutils import noise
OUT = ROOT + '/Assets/models/'; NAMES = {}
def M(n): return bpy.data.materials.get(n) or material(n, dict(rock=(.32, .31, .29), grass=(.12, .22, .05), wood=(.20, .11, .06), plaster=(.75, .72, .66), stone=(.42, .40, .37), roof=(.16, .13, .12), steel=(.55, .56, .58), white=(.85, .85, .83), red=(.62, .03, .02), black=(.03, .03, .03), glass=(.06, .08, .10), petal=(.8, .55, .05), brand=(.85, .50, .03), brand2=(.026, .045, .09)).get(n, (.5, .5, .5)), .7)
def finish(name, objs, ratios=None, ao=True):
    """Joined copies, AO baked at close range, detail levels by decimation."""
    lods = []; o = objs[0]
    if ao:
        bpy.context.scene.world.light_settings.distance = .8; a = o.data.color_attributes.new('ao', 'FLOAT_COLOR', 'POINT'); o.data.color_attributes.active_color = a; bpy.context.scene.cycles.samples = 48; active(o)
        for q in bpy.data.objects: q.hide_render = q != o and q.type == 'MESH'
        bpy.ops.object.bake(type='AO', target='VERTEX_COLORS')
    for i, r in enumerate(ratios or [1] * len(objs)):
        c = objs[i if ratios is None else 0]; c = c.copy(); c.data = c.data.copy(); bpy.context.collection.objects.link(c)
        if r < 1: m = c.modifiers.new('d', 'DECIMATE'); m.ratio = r; active(c); bpy.ops.object.modifier_apply(modifier='d')
        k = None
        if 'ao' in c.data.color_attributes: k = np.empty(len(c.data.vertices) * 4, np.float32); c.data.color_attributes['ao'].data.foreach_get('color', k); k = k[::4]
        lods.append(X.arrays(c, {}, NAMES, k)); bpy.data.objects.remove(c)
    X.write(OUT + name + '.sbm', lods, dict(materials=[dict(name=n) for n in NAMES]))
def rock(seed, sx, sy, sz):
    rng = random.Random(seed); bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=1); o = bpy.context.object; v = coords(o.data).astype(float); d = v / np.linalg.norm(v, axis=1)[:, None]; r = np.full(len(d), 1.25)
    for i in range(26): n = nz(np.array([rng.gauss(0, 1) for _ in range(3)])); k = rng.uniform(.62, 1.0); c = d @ n; r = np.where(c > .05, np.minimum(r, k / np.maximum(c, .05)), r)  # Broken along planes.
    off = Vector((seed * 7.1, 3.3, 1.7)); q = np.array([noise.fractal(Vector(p) * 1.6 + off, .8, 2.1, 7) * .085 + abs(noise.noise(Vector(p) * 5 + off)) * -.045 for p in d]); p = d * (r * (1 + q))[:, None] * [sx, sy, sz]; p[:, 2] += sz * .45; set_coords(o.data, p)
    uv = o.data.uv_layers.active or o.data.uv_layers.new(name='UVMap'); o.data.materials.append(M('rock')); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(48)); active(o); [bpy.ops.object.modifier_apply(modifier=m.name) for m in list(o.modifiers)]; return o
def nz(v): return np.asarray(v, float) / max(np.linalg.norm(v), 1e-9)
def grass(seed, n, H, spread, seg, w, flower=0, lean=.55):
    rng = random.Random(seed); v, f, uv, nr, ao, sw, mi = [], [], [], [], [], [], []
    def blade(p, a, h, le, w, mat=0):
        d = np.array([math.cos(a), math.sin(a), 0]); s = np.array([-d[1], d[0], 0]); b = len(v); tone = rng.random()
        for i in range(seg + 1):
            t = i / seg; c = p + d * h * le * t * t + np.array([0, 0, h * (t - .22 * le * t * t)]); ww = w * (1 - t) ** .7 if i < seg else 0
            for k in ((-1, 1) if i < seg else (0,)): v.append(c + s * ww * k); uv.append((tone, t)); nr.append(nz(np.array([0, 0, 1.]) + s * k * .45 - d * .25 + p * .4)); ao.append(.30 + .70 * t); sw.append(t * t)
        for i in range(seg): q = b + i * 2; f.append((q, q + 1, q + 3, q + 2) if i < seg - 1 else (q, q + 1, q + 2)); mi.append(mat)
        return c
    for i in range(n): r = spread * math.sqrt(rng.random()); a = rng.uniform(0, 6.28); blade(np.array([r * math.cos(a), r * math.sin(a), 0]), a + rng.gauss(0, .9), H * rng.uniform(.55, 1.15), lean * rng.uniform(.4, 1.6), w * rng.uniform(.7, 1.2))
    for i in range(flower):
        r = spread * math.sqrt(rng.random()); a = rng.uniform(0, 6.28); c = blade(np.array([r * math.cos(a), r * math.sin(a), 0]), a, H * rng.uniform(1., 1.4), .25, w * .5); b = len(v); tone = rng.random(); R = rng.uniform(.010, .017); tl = np.array([rng.gauss(0, .3), rng.gauss(0, .3), 1]); u = nz(np.cross(tl, [1, 0, 0])); q = np.cross(nz(tl), u); v.append(c); uv.append((tone, 0)); nr.append(nz(tl)); ao.append(1); sw.append(1)
        for k in range(10): t = k * .6283; m = R * (1 if k % 2 == 0 else .72); v.append(c + (u * math.cos(t) + q * math.sin(t)) * m + nz(tl) * R * .25); uv.append((tone, 1)); nr.append(nz(tl)); ao.append(1); sw.append(1)
        for k in range(10): f.append((b, b + 1 + k, b + 1 + (k + 1) % 10)); mi.append(1)
    me = bpy.data.meshes.new('g'); me.from_pydata(np.array(v).tolist(), [], f); me.materials.append(M('grass')); me.materials.append(M('petal')); me.polygons.foreach_set('material_index', mi); li = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', li); me.uv_layers.new(name='UVMap').data.foreach_set('uv', np.array(uv, np.float32)[li].ravel()); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.normals_split_custom_set_from_vertices(np.array(nr).tolist()); o = bpy.data.objects.new('g', me); bpy.context.collection.objects.link(o); o['sway'] = [float(x) for x in sw]; o['occ'] = [float(x) for x in ao]; return o
def slab(P, lo, hi, mat, tile=1.):
    """A box with world-scaled UVs."""
    lo, hi = np.array(lo, float), np.array(hi, float); c = lambda *k: np.array([hi[i] if k[i] else lo[i] for i in range(3)])
    for a, b, cc, d, u, v in (((0,0,0),(1,0,0),(1,0,1),(0,0,1),0,2), ((1,1,0),(0,1,0),(0,1,1),(1,1,1),0,2), ((0,1,0),(0,0,0),(0,0,1),(0,1,1),1,2), ((1,0,0),(1,1,0),(1,1,1),(1,0,1),1,2), ((0,0,1),(1,0,1),(1,1,1),(0,1,1),0,1), ((0,1,0),(1,1,0),(1,0,0),(0,0,0),0,1)):
        q = [c(*a), c(*b), c(*cc), c(*d)]; P.add(q, [(0, 1, 2, 3)], [(p[u] / tile, p[v] / tile) for p in q], mat, 'frame')
def quad(P, q, mat, uv): P.add(np.array(q, float), [(0, 1, 2, 3)], uv, mat, 'frame')
def chalet(seed, W=9, D=10.5, H=5.4):
    """Stone foot, plastered ground floor, dark timber above, wide eaves, balcony with flowers, shutters."""
    rng = random.Random(seed); P = Parts(); w, d = W / 2, D / 2; rise = W * .30; g = H * .47; slab(P, (-w - .06, -d - .06, -1.6), (w + .06, d + .06, .55), 'stone', 2); slab(P, (-w, -d, .55), (w, d, g), 'plaster', 3); slab(P, (-w - .05, -d - .05, g), (w + .05, d + .05, H), 'wood', 1.6)
    for s in (-1, 1): y = s * (d + .05); P.add([(-w - .05, y, H), (w + .05, y, H), (0, y, H + rise)], [(0, 1, 2)] if s < 0 else [(1, 0, 2)], [((x) / 1.6, z / 1.6) for x, z in ((-w, H), (w, H), (0, H + rise))][:: 1 if s < 0 else 1] if s < 0 else [(w / 1.6, H / 1.6), (-w / 1.6, H / 1.6), (0, (H + rise) / 1.6)], 'wood', 'frame')
    e, f = 1.15, 1.5; k = rise / w; X1 = w + e
    for s in (-1, 1):  # Two roof planes with thickness.
        for z0, flip in ((.26, 0), (.04, 1)):
            a, b = (0, -d - f, H + rise + z0), (s * X1, -d - f, H + rise - X1 * k + z0); q = [a, b, (b[0], d + f, b[2]), (0, d + f, a[2])]; L = math.hypot(X1, X1 * k); uv = [(0, 0), (0, L / 2), ((D + 2 * f) / 2, L / 2), ((D + 2 * f) / 2, 0)]; q, uv = (q[::-1], uv[::-1]) if (s < 0) != bool(flip) else (q, uv); quad(P, q, 'roof' if not flip else 'wood', uv)
        for y in (-d - f, d + f): P.box((s * X1 / 2, y, H + rise - X1 * k / 2 + .13), (.05, .16, math.hypot(X1, X1 * k) / 2 + .05), 'wood', 'frame', R=Matrix.Rotation(-s * math.atan2(-X1 * k, X1) + s * math.pi / 2 if False else s * (math.pi / 2 + math.atan(k)), 3, 'Y'))
        slab(P, (s * X1 - .06, -d - f, H + rise - X1 * k + .0), (s * X1 + .06, d + f, H + rise - X1 * k + .27), 'wood')
        for y in np.linspace(-d - f + .3, d + f - .3, 9): P.box((s * (w + e / 2), y, H + rise - (w + e / 2) * k - .03), (.06, .08, e / 2 + .1), 'wood', 'frame', R=Matrix.Rotation(s * (math.pi / 2 + math.atan(k)), 3, 'Y'))
    def window(x, y, z, ax, s, ww=.5, hh=.62, shutters=True):
        """ax 0: wall facing +-x. ax 1: wall facing +-y."""
        def b(u0, u1, z0, z1, o0, o1, m):
            if ax: lo, hi = (x + u0, min(y + s * o0, y + s * o1), z + z0), (x + u1, max(y + s * o0, y + s * o1), z + z1)
            else: lo, hi = (min(x + s * o0, x + s * o1), y + u0, z + z0), (max(x + s * o0, x + s * o1), y + u1, z + z1)
            slab(P, lo, hi, m)
        b(-ww, ww, -hh, hh, -.02, .015, 'glass'); [b(a - .035, a + .035, -hh, hh, 0, .05, 'white') for a in (-ww, 0, ww)]; [b(-ww, ww, a - .035, a + .035, 0, .05, 'white') for a in (-hh, .15, hh)]; b(-ww - .08, ww + .08, -hh - .10, -hh - .03, 0, .14, 'stone')
        if shutters: [b(q * (ww + .30) - .24, q * (ww + .30) + .24, -hh, hh, .01, .055, 'wood') for q in (-1, 1)]
    for s in (-1, 1):
        for y in np.linspace(-d + 1.8, d - 1.8, 3): window(s * w, y, 1.55, 0, s); window(s * (w + .05), y, g + 1.35, 0, s)
        for x in (-w + 1.7, w - 1.7): window(x, s * d, 1.55, 1, s)
        for x in (-w + 1.6, 0, w - 1.6): window(x, s * (d + .05), g + 1.45, 1, s, .5, .75)
        window(0, s * (d + .05), H + rise * .42, 1, s, .38, .42, False)
    y = -d; slab(P, (-w - .3, y - 1.35, g + .02), (w + .3, y, g + .20), 'wood'); [slab(P, (-w - .3, y - 1.36, g + z), (w + .3, y - 1.28, g + z + .10), 'wood') for z in (.35, 1.08)]
    for x in np.linspace(-w - .25, w + .25, 42): slab(P, (x - .055, y - 1.33, g + .25), (x + .055, y - 1.30, g + 1.12), 'wood')
    for x in np.linspace(-w + .8, w - .8, 5):
        slab(P, (x - .6, y - 1.60, g + .92), (x + .6, y - 1.38, g + 1.12), 'wood'); c = rng.choice(('petal', 'red'))
        for _ in range(16): p = np.array([x + rng.uniform(-.58, .58), y - 1.49 + rng.uniform(-.12, .10), g + 1.17 + rng.uniform(-.06, .12)]); P.box(p, (.05, .05, .045), 'grass' if rng.random() < .4 else c, 'frame', bevel=.5)
    slab(P, (-.55, -d - .03, .55), (.55, -d + .02, 2.65), 'wood'); slab(P, (-.9, -d - 1.2, -.5), (.9, -d, .55), 'stone', 2); slab(P, (w * .4 - .45, -.4, H + .4), (w * .4 + .45, .5, H + rise + 1.0), 'stone', 2); slab(P, (w * .4 - .55, -.5, H + rise + 1.0), (w * .4 + .55, .6, H + rise + 1.12), 'stone', 2); return P
def guardrail():
    P = Parts(); pr = [(-.155, 0), (-.150, .030), (-.105, .075), (-.055, .075), (-.012, .028), (.012, .028), (.055, .075), (.105, .075), (.150, .030), (.155, 0)]; n = 5
    for off, fl in ((0, 0), (-.004, 1)): P.grid([[(y0 * 1., -(x + off) - .06, .62 + z) for z, x in pr] for y0 in np.linspace(-2, 2, n)], 'steel', 'frame', close_u=False, uvs=(1, 4), flip=bool(fl))
    slab(P, (-.055, -.055, -.5), (.055, .055, .74), 'steel'); slab(P, (-.05, -.075, .50), (.05, 0, .74), 'steel'); P.box((0, -.145, .62), (.045, .008, .03), 'red', 'frame'); return P
def kmstone():
    P = Parts(); a = np.linspace(0, math.pi, 17); body = [(-.24, z) for z in (-.3, .30)] + [(-.24 * math.cos(t), .46 + .24 * math.sin(t)) for t in a] + [(.24, z) for z in (.30, -.3)]
    for lo, hi, m in ((-.3, .46, 'white'), (.46, .72, 'red')):
        pts = [(x, min(max(z, lo), hi)) for x, z in body if lo - 1e-6 <= z <= hi + 1e-6]; pts = ([(-.24, lo)] + pts + [(.24, lo)]) if m == 'red' else [(-.24, lo), (-.24, hi), (.24, hi), (.24, lo)]
        P.grid([[(x, y, z) for x, z in pts] for y in (-.11, -.10, .10, .11)], m, 'frame', close_u=True, caps=(True, True))
    return P
def pole():
    P = Parts()
    for i in range(6): P.lathe([(i * .36 - .2, .024), (i * .36 + .16, .024)], (0, 0, 0), 'red' if i % 2 else 'white', 'frame', seg=10, axis=(0, 0, 1), caps=(i == 0, i == 5))
    return P
def fence():
    P = Parts()
    for x in (-1.5, 1.5): P.tube([(x, 0, -.4), (x + .02, .01, .5), (x, 0, 1.12)], (.065, .060), 'wood', 'frame', seg=9)
    for z in (.42, .88): P.tube([(-1.62, -.06, z + .02), (-.5, -.07, z - .015), (.6, -.06, z + .01), (1.62, -.07, z)], (.030, .055), 'wood', 'frame', seg=8, up=(0, 1, 0))
    return P
def arch():
    """Inflatable summit arch over an 8 m road."""
    P = Parts(); pts = spline([(-5.2, 0, -.2), (-5.2, 0, 2.6), (-4.95, 0, 4.5), (-4.0, 0, 5.35), (-2, 0, 5.5), (0, 0, 5.5), (2, 0, 5.5), (4.0, 0, 5.35), (4.95, 0, 4.5), (5.2, 0, 2.6), (5.2, 0, -.2)], 72); P.tube(pts[:21], [(.62, .55 + .015 * abs(math.sin(i * 1.05))) for i in range(21)], 'brand2', 'frame', seg=30, up=(0, 1, 0), power=2.5); P.tube(pts[20:52], [(.62, .55 + .015 * abs(math.sin(i * 1.05))) for i in range(32)], 'brand', 'frame', seg=30, up=(0, 1, 0), power=2.5); P.tube(pts[51:], [(.62, .55 + .015 * abs(math.sin(i * 1.05))) for i in range(21)], 'brand2', 'frame', seg=30, up=(0, 1, 0), power=2.5); return P
def sign():
    P = Parts(); [P.lathe([(-.3, .035), (2.5, .035)], (x, 0, 0), 'steel', 'frame', seg=12, axis=(0, 0, 1), caps=(True, True)) for x in (-.7, .7)]; slab(P, (-1.05, -.06, 1.35), (1.05, -.04, 2.45), 'brand2'); slab(P, (-1.0, -.066, 1.40), (1.0, -.06, 2.40), 'white'); return P
if __name__ == '__main__':
    clear(); c = studio(samples=24, res=(1300, 560)); show = []
    def put(name, objs, x, y, ratios=None, ao=True, sc=1): finish(name, objs, ratios, ao); o = objs[0]; o.location = (x, y, 0); o.scale = (sc,) * 3; show.append(o); [bpy.data.objects.remove(q) for q in objs[1:]]
    for i, a in enumerate(((1, 1.2, .8), (2, .8, 1.2), (3, 1.4, 1.0))): put(f'rock{i+1}', [rock(a[0], a[1], 1, a[2])], 9 + i * 3.2, -5, (.12, .025, .004))
    put('grass1', [grass(1, 34, .24, .20, 3, .0050, lean=.30), grass(1, 11, .25, .22, 2, .011, lean=.3)], 7.0, -9.0, ao=False); put('grass2', [grass(2, 26, .42, .24, 3, .0046, lean=.42), grass(2, 9, .42, .24, 2, .011, lean=.4)], 7.6, -9.0, ao=False); put('flowers', [grass(3, 24, .22, .22, 3, .0046, 8, lean=.3), grass(3, 8, .22, .22, 2, .010, 4, lean=.3)], 8.3, -9.0, ao=False)
    b = lambda P: P.object('p', {n: M(n) for n in P.mats}); put('chalet1', [b(chalet(1))], 0, 6, (1, .35)); put('chalet2', [b(chalet(2, 7.4, 8.2, 5.0))], 16, 8, (1, .35)); put('guardrail', [b(guardrail())], 3, -7, (1, .5)); put('kmstone', [b(kmstone())], 5.6, -8.5); put('pole', [b(pole())], 0.2, -7); put('fence', [b(fence())], -2.2, -6.5); put('arch', [b(arch())], -10, 0, (1, .3)); put('sign', [b(sign())], 5.6, -5.5)
    for o in show: o.hide_render = False
    g = bpy.data.meshes.new('g'); g.from_pydata([(-90, -90, 0), (90, -90, 0), (90, 90, 0), (-90, 90, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.10, .12, .05), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g)); shot(c, (3, -25, 5.5), (3, 0, 2.4), 'q1', 34); shot(c, (7.4, -11.6, 1.1), (7.6, -8, .35), 'q2', 34)
