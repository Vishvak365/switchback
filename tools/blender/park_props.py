"""What stands beside the drives of Central Park: lamp post, bench, crossing beacon, bin, drinking fountain, speed limit sign, low railing. Origin on the ground, front towards -Z in the app (+Y here is behind)."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from props import *; import props as PR
LOOK = dict(iron=((.022, .026, .024), .55), slat=((.085, .062, .040), .62), globe=((.86, .84, .78), .35), concrete=((.46, .45, .42), .9), signgreen=((.62, .80, .05), .5), signwhite=((.80, .80, .78), .5), ink=((.015, .015, .015), .6), amber=((.90, .42, .03), .35), granite=((.40, .39, .38), .8), pole=((.018, .050, .034), .5), syenite=((.50, .40, .34), .8), glyph=((.33, .26, .22), .9), bronze=((.050, .046, .034), .45))
def mat(n): return bpy.data.materials.get(n) or material(n, LOOK[n][0], LOOK[n][1])
def obj(P, name, sharp=32): return P.object(name, {k: mat(k) for k in P.mats}, sharp)
UP = (0, 0, 1)
def lamp(seg):
    P = Parts(); G = 'frame'; k = max(seg // 2, 8)
    P.lathe([(0, .20), (.05, .20), (.07, .165), (.22, .155), (.26, .125), (.42, .118), (.50, .078), (.56, .088), (.60, .066)], (0, 0, 0), 'iron', G, seg=8, axis=UP, caps=(True, False))
    P.lathe([(.58, .058), (1.5, .052), (2.55, .044), (2.60, .062), (2.64, .062), (2.68, .046), (2.92, .044), (2.98, .075), (3.03, .095), (3.07, .10)], (0, 0, 0), 'iron', G, seg=seg, axis=UP)
    P.tube([(-.24, 0, 2.62), (.24, 0, 2.62)], .012, 'iron', G, seg=6); [P.lathe([(-.018, .001), (0, .020), (.018, .001)], (x, 0, 2.62), 'iron', G, seg=8, axis=UP) for x in (-.25, .25)]
    P.lathe([(3.06, .095), (3.12, .135), (3.22, .178), (3.34, .192), (3.46, .178), (3.53, .150)], (0, 0, 0), 'globe', G, seg=seg, axis=UP)
    P.lathe([(3.52, .165), (3.55, .172), (3.58, .150), (3.66, .105), (3.72, .055), (3.76, .030), (3.80, .034), (3.84, .016), (3.92, .003)], (0, 0, 0), 'iron', G, seg=seg, axis=UP, caps=(True, False))
    for i in range(8): a = i * math.pi / 4; P.tube([(math.cos(a) * r, math.sin(a) * r, z) for r, z in ((.100, 3.06), (.183, 3.22), (.197, 3.34), (.183, 3.46), (.160, 3.54))], .0065, 'iron', G, seg=4)
    return obj(P, 'lamp')
def bench(seg):
    P = Parts(); G = 'frame'; L = 1.98
    for i, (y, z, t) in enumerate([(.02 - .115 * k, .435 - .008 * k + (.012 if k == 3 else 0), 0) for k in range(4)]): P.box((0, y - .02, z), (L / 2, .050, .016), 'slat', G, bevel=.12)
    c, s = math.cos(.22), math.sin(.22); R = np.array([[1, 0, 0], [0, s, -c], [0, c, s]]).T
    for k in range(4): h = .10 + .105 * k; P.box((0, .075 + h * s, .435 + h * c), (L / 2, .046, .015), 'slat', G, R=np.array([[1, 0, 0], [0, s, c], [0, c, -s]]).T, bevel=.12)
    for x in (-.78, 0, .78):
        P.tube([(x, -.36, 0), (x, -.355, .20), (x, -.34, .40), (x, -.10, .412), (x, .055, .40), (x, .10, .52), (x, .195, .93)], (.017, .024), 'iron', G, seg=6); P.tube([(x, .055, .41), (x, .12, .22), (x, .16, 0)], (.017, .024), 'iron', G, seg=6)
        if x: P.tube([(x, -.345, .41), (x, -.345, .62), (x, -.30, .665), (x, -.05, .66), (x, .135, .655)], (.022, .015), 'iron', G, seg=6)
    return obj(P, 'bench')
def word(P, t, size, at, m='ink'):
    c = bpy.data.curves.new('t', 'FONT'); c.body = t; c.size = size; c.align_x = 'CENTER'; c.align_y = 'CENTER'; c.offset = size * .014; o = bpy.data.objects.new('t', c); bpy.context.collection.objects.link(o); d = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(d)); v = coords(me); f = [list(p.vertices) for p in me.polygons]; bpy.data.objects.remove(o)
    V = np.stack([-v[:, 0] + at[0], np.full(len(v), at[1]), v[:, 1] + at[2]], 1); V[:, 0] = v[:, 0] + at[0]; P.add(V, f, [(0, 0) for q in f for _ in q], m, 'frame')
def beacon(seg):
    P = Parts(); G = 'frame'; P.lathe([(0, .16), (.06, .16), (.10, .11), (.34, .095), (.40, .062)], (0, 0, 0), 'pole', G, seg=8, axis=UP, caps=(True, False)); P.lathe([(.38, .050), (3.25, .044), (3.30, .055), (3.34, .001)], (0, 0, 0), 'pole', G, seg=seg, axis=UP)
    P.box((0, -.10, 2.93), (.15, .055, .15), 'ink', G, bevel=.15); P.lathe([(0, .108), (.012, .104), (.030, .070), (.036, .001)], (0, -.155, 2.93), 'amber', G, seg=seg, axis=(0, -1, 0)); a = np.linspace(-.3, math.pi + .3, 14)
    P.grid([[(math.cos(t) * .125, y, 2.93 + math.sin(t) * .125) for t in a] for y in (-.155, -.30)], 'ink', G, close_u=False)
    h = .33; P.add([(0, -.062, 2.30 - h * 1.05), (h * 1.05, -.062, 2.30), (0, -.062, 2.30 + h * 1.05), (-h * 1.05, -.062, 2.30)], [(0, 1, 2, 3)], [(0, 0)] * 4, 'signgreen', G); P.add([(0, -.058, 2.30 - h * 1.1), (-h * 1.1, -.058, 2.30), (0, -.058, 2.30 + h * 1.1), (h * 1.1, -.058, 2.30)], [(0, 1, 2, 3)], [(0, 0)] * 4, 'ink', G)
    y = -.066; blob = lambda c, r, n=10: P.add([(c[0], y, c[1])] + [(c[0] + math.cos(t) * r, y, c[1] + math.sin(t) * r) for t in np.linspace(0, 2 * math.pi, n, endpoint=False)], [(0, i + 1, (i + 1) % n + 1) for i in range(n)], [(0, 0)] * (3 * n), 'ink', G)
    def limb(p, q, w): d = nz(np.array(q, float) - p); s = np.array([-d[1], d[0]]) * w; P.add([(p[0] + s[0], y, p[1] + s[1]), (p[0] - s[0], y, p[1] - s[1]), (q[0] - s[0], y, q[1] - s[1]), (q[0] + s[0], y, q[1] + s[1])], [(0, 1, 2, 3)], [(0, 0)] * 4, 'ink', G)
    blob((.01, 2.46), .034); limb((.0, 2.41), (-.01, 2.27), .030); limb((-.01, 2.28), (.07, 2.10), .017); limb((-.01, 2.28), (-.035, 2.20), .017); limb((-.035, 2.20), (-.10, 2.12), .015); limb((0, 2.40), (.085, 2.31), .013); limb((0, 2.40), (-.075, 2.33), .013); return obj(P, 'signal')
def bin_(seg):
    P = Parts(); G = 'frame'; P.lathe([(.05, .24), (.09, .27), (.12, .27)], (0, 0, 0), 'iron', G, seg=seg, axis=UP, caps=(True, False)); P.lathe([(.12, .235), (.86, .25)], (0, 0, 0), 'ink', G, seg=seg, axis=UP)
    for i in range(24): a = i * math.pi / 12; e = np.array([math.cos(a), math.sin(a)]); P.tube([(*e * r, z) for r, z in ((.262, .10), (.272, .30), (.292, .60), (.318, .86))], (.020, .006), 'iron', G, seg=4, up=(-e[1], e[0], 0))
    P.lathe([(.86, .325), (.90, .330), (.92, .300), (.90, .245), (.84, .235)], (0, 0, 0), 'iron', G, seg=seg, axis=UP); return obj(P, 'bin')
def fountain(seg):
    P = Parts(); G = 'frame'; P.lathe([(0, .19), (.06, .19), (.10, .14), (.62, .115), (.74, .15), (.80, .215), (.90, .235), (.93, .225), (.90, .19), (.86, .06)], (0, 0, 0), 'granite', G, seg=seg, axis=UP, caps=(True, True)); P.tube([(0, .12, .88), (0, .12, .99), (0, .07, 1.02), (0, .02, .99)], .012, 'steel', G, seg=8); return P.object('fountain', {k: (mat(k) if k in LOOK else M(k)) for k in P.mats})
def limit(seg):
    P = Parts(); G = 'frame'; P.box((0, 0, 1.35), (.028, .028, 1.35), 'pole', G, bevel=.1); P.box((0, -.036, 2.30), (.305, .004, .38), 'signwhite', G, bevel=.02); y = -.042
    for a, b, c, d in ((-.285, .285, 2.645, 2.655), (-.285, .285, 1.945, 1.955), (-.285, -.275, 1.95, 2.65), (.275, .285, 1.95, 2.65)): P.add([(a, y, c), (b, y, c), (b, y, d), (a, y, d)], [(0, 1, 2, 3)], [(0, 0)] * 4, 'ink', G)
    word(P, 'SPEED', .135, (0, y, 2.565)); word(P, 'LIMIT', .135, (0, y, 2.435)); word(P, '15', .40, (0, y, 2.165)); return obj(P, 'limit')
def rail(seg):
    P = Parts(); G = 'frame'; [P.box((x, 0, .26), (.016, .016, .27), 'iron', G, bevel=.1) for x in (-1.2, 0)]; P.tube([(-1.2, 0, .47), (1.2, 0, .47)], .013, 'iron', G, seg=6); P.tube([(-1.2, 0, .12), (1.2, 0, .12)], .010, 'iron', G, seg=5)
    for i in range(12): x = -1.1 + i * .2; P.tube([(x - .085, 0, .12), (x - .085, 0, .34), (x - .05, 0, .40), (x, 0, .42), (x + .05, 0, .40), (x + .085, 0, .34), (x + .085, 0, .12)], .006, 'iron', G, seg=4)
    return obj(P, 'rail')
def obelisk(seg):
    """Cleopatra's Needle: 21 m of red granite, 2.4 m wide at the foot, with three columns of signs on every face, on a stepped base."""
    P = Parts(); G = 'frame'; Z0 = 2.55; H = 18.9; w = lambda z: 1.17 - .39 * z / H; rnd = np.random.default_rng(4)
    for h, z in ((3.6, .22), (3.0, .66), (2.4, 1.10)): P.box((0, 0, z), (h, h, .22), 'granite', G, bevel=.004)
    P.box((0, 0, 1.86), (1.42, 1.42, .55), 'granite', G, bevel=.006); [P.box((x, y, 2.44), (.24, .24, .13), 'bronze', G, bevel=.1) for x in (-.95, .95) for y in (-.95, .95)]
    ring = lambda z, r: [(-r, -r, Z0 + z), (r, -r, Z0 + z), (r, r, Z0 + z), (-r, r, Z0 + z)]; v = ring(0, 1.10) + ring(.30, w(.3)) + ring(H, w(H)) + [(0, 0, Z0 + H + 1.75)]; f = [(3, 2, 1, 0)] + [(a + i, a + (i + 1) % 4, a + 4 + (i + 1) % 4, a + 4 + i) for a in (0, 4) for i in range(4)] + [(8 + i, 8 + (i + 1) % 4, 12) for i in range(4)]; P.add(np.array(v), f, [(0, 0) for q in f for _ in q], 'syenite', G)
    def sign(side, u, z, a, b, turn=0.):
        """A cut sign as a dark patch just proud of the face."""
        k = 10 if a == b else 4; an = (np.arange(k) + (.5 if k == 4 else 0)) * 2 * math.pi / k; q = np.stack([np.cos(an) * a, np.sin(an) * b], 1) * (1 if k == 10 else 1.414); q = q @ np.array([[math.cos(turn), math.sin(turn)], [-math.sin(turn), math.cos(turn)]]); c, s_ = math.cos(side * math.pi / 2), math.sin(side * math.pi / 2); o = []
        for du, dz in q: zz = z + dz; y = -w(zz) - .006; x = u * w(zz) + du; o.append((x * c - y * s_, x * s_ + y * c, Z0 + zz))
        P.add(np.array(o), [tuple(range(k))], [(0, 0)] * k, 'glyph', G)
    for side in range(4):
        for u in (-.62, 0, .62):
            z = 1.0
            while z < H - 1.2:
                g = rnd.integers(6); h = .17 + .12 * rnd.random(); t = u + rnd.uniform(-.06, .06)
                if g == 0: sign(side, t, z, .12, .12)
                elif g == 1: sign(side, t - .11, z, .024, h); sign(side, t + .09, z, .024, h * .8)
                elif g == 2: sign(side, t, z, .19, .024); sign(side, t, z + .10, .19, .024); sign(side, t, z - .10, .19, .024)
                elif g == 3: sign(side, t, z, .035, h); sign(side, t + .07, z + h * .5, .10, .035, .5)
                elif g == 4: sign(side, t, z, .14, .055); sign(side, t - .09, z - .13, .022, .09); sign(side, t + .07, z - .13, .022, .09); sign(side, t + .15, z + .09, .05, .05)
                else: sign(side, t, z, .16, .10, .3); sign(side, t - .13, z + .13, .05, .07)
                z += .46 + .10 * rnd.random()
            for e in (-.27, .27): [sign(side, u + e, zz, .010, .9) for zz in np.arange(1.0, H - 1, 1.8)] if abs(u + e) < .95 else None
    return obj(P, 'obelisk')
def panther(seg):
    """Still Hunt: a bronze cat, low on a ledge, about to jump. It looks along -Z in the app."""
    d = bpy.data.metaballs.new('cat'); d.resolution = .024 if seg > 16 else .04; d.threshold = .25; q = bpy.data.objects.new('cat', d); bpy.context.collection.objects.link(q)
    def line(a, b, ra, rb, n=None):
        a, b = np.array(a, float), np.array(b, float); n = n or max(int(np.linalg.norm(b - a) / (min(ra, rb) * .45)), 2)
        for t in np.linspace(0, 1, n): e = d.elements.new(); e.co = tuple(a + (b - a) * t); e.radius = (ra + (rb - ra) * t) * 1.36; e.stiffness = 2.
    K = -.02  # The ledge under it is part of the ground.
    line((0, -.62, K + .43), (0, -.20, K + .40), .185, .175); line((0, -.20, K + .40), (0, .34, K + .37), .175, .165); line((0, .34, K + .37), (0, .72, K + .43), .165, .185); line((0, .72, K + .43), (0, .88, K + .34), .17, .12)
    line((0, -.66, K + .44), (0, -.96, K + .42), .125, .105); line((-.035, -1.02, K + .425), (.035, -1.02, K + .425), .122, .122); line((-.030, -1.10, K + .375), (.030, -1.10, K + .375), .076, .076); line((-.022, -1.135, K + .365), (.022, -1.135, K + .365), .064, .064); [line((s * .055, -1.04, K + .39), (s * .06, -1.05, K + .38), .078, .072, 3) for s in (-1, 1)]
    for s in (-1, 1):
        line((s * .13, -.60, K + .50), (s * .17, -.52, K + .26), .11, .088); line((s * .17, -.52, K + .26), (s * .17, -.70, K + .10), .066, .050); line((s * .17, -.70, K + .10), (s * .17, -.98 + .10 * s, K + .045), .050, .046); line((s * .17, -.98 + .10 * s, K + .045), (s * .17, -1.05 + .10 * s, K + .04), .060, .052)
        line((s * .13, .70, K + .40), (s * .20, .42, K + .24), .150, .105); line((s * .20, .42, K + .24), (s * .20, .74, K + .12), .075, .046); line((s * .20, .74, K + .12), (s * .20, .50, K + .045), .044, .044); line((s * .20, .50, K + .045), (s * .20, .40, K + .04), .055, .050)
        line((s * .088, -.985, K + .500), (s * .100, -.975, K + .545), .044, .034, 4)
    T = [(0, .90, K + .34), (.03, 1.10, K + .20), (.10, 1.32, K + .08), (.22, 1.54, K + .05), (.38, 1.68, K + .06), (.50, 1.70, K + .10)]; [line(a, b, .042 - .003 * i, .039 - .003 * i) for i, (a, b) in enumerate(zip(T[:-1], T[1:]))]
    bpy.context.view_layer.update(); me = bpy.data.meshes.new_from_object(q.evaluated_get(bpy.context.evaluated_depsgraph_get())); cv = coords(me); cf = [tuple(p.vertices) for p in me.polygons]; bpy.data.objects.remove(q)
    P = Parts(); P.add(cv, cf, [(0, 0) for f in cf for _ in f], 'bronze', 'frame'); return obj(P, 'panther', 40)
if __name__ == '__main__':
    clear(); studio(samples=16, res=(1500, 700)); show = []
    for i, (n, f) in enumerate([('lamp', lamp), ('bench', bench), ('signal', beacon), ('bin', bin_), ('fountain', fountain), ('limit', limit), ('rail', rail), ('obelisk', obelisk), ('panther', panther)]):
        o = f(24); finish('park_' + n, [o], ratios=[1, .28]); o.location.x = i * 2.2 + (12 if n == 'panther' else 0); show.append(o)
    c = bpy.context.scene.camera
    for q in bpy.data.objects: q.hide_render = False
    g = bpy.data.meshes.new('g'); g.from_pydata([(-30, -30, 0), (50, -30, 0), (50, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.25, .25, .24), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g)); shot(c, (5, -13, 2.6), (6.5, 0, 1.6), 'park_props', 30); shot(c, (24.6, -3.4, 2.1), (29.6, .1, 1.15), 'park_panther', 50); shot(c, (30.9, -5.6, 2.0), (29.6, 0, 1.2), 'park_panther2', 60); shot(c, (2, -36, 6), (15.4, 0, 10), 'park_obelisk', 30)
