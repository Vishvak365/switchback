"""Everyday cars for the open road: suv, sedan, pickup, van. A lofted body with real wheel arches, a glasshouse on top, and lamps, grilles and door gaps laid onto the surface itself, so that they follow its curves."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from props import *; import park_props as K
from mathutils.bvhtree import BVHTree
G = 'frame'
# l: front, back; w: half width; f: floor; top, belt: height of the middle and of the shoulder along the length; base, roof: glasshouse from, to, half width, corner; side: what the flank is made of
KIND = dict(
    suv=dict(l=(-2.34, 2.34), w=.945, f=.25, top=[(-2.34, .97), (-2.1, 1.02), (-1.6, 1.07), (-.95, 1.12), (2.0, 1.12), (2.34, 1.08)], belt=[(-2.34, .90), (-2.0, .94), (-1.4, .98), (-.6, 1.00), (1.4, 1.06), (2.34, 1.06)], base=(-1.12, 2.20, .865, .20), roof=(-.28, 1.92, .655, .20), h=1.69, sweep=(.30, .13), R=.365, ax=(-1.40, 1.36), lean=(.06, .02), side=[(.36, 'g'), (.40, 'b'), (.70, 'g'), (.745, 'p'), (.955, 'g'), (1, 'p')], back='g', clad=1),
    sedan=dict(l=(-2.42, 2.42), w=.915, f=.18, top=[(-2.42, .78), (-2.15, .84), (-1.6, .91), (-.9, .97), (1.7, 1.03), (2.2, 1.05), (2.42, 1.02)], belt=[(-2.42, .72), (-2.0, .78), (-1.4, .84), (-.6, .88), (1.4, .95), (2.42, .97)], base=(-1.08, 2.02, .84, .20), roof=(-.12, 1.14, .60, .20), h=1.44, sweep=(.34, .18), R=.338, ax=(-1.44, 1.40), lean=(.07, .03), side=[(.43, 'g'), (.47, 'b'), (.90, 'g'), (1, 'p')], back='g', clad=0),
    pickup=dict(l=(-2.88, 2.92), w=1.0, f=.36, top=[(-2.88, 1.18), (-2.6, 1.23), (-2.0, 1.27), (-1.3, 1.31), (2.92, 1.31)], belt=[(-2.88, 1.10), (-2.4, 1.15), (-1.4, 1.19), (2.92, 1.24)], base=(-1.42, 1.16, .90, .16), roof=(-.62, 1.00, .70, .16), h=1.90, sweep=(.17, .04), R=.41, ax=(-1.86, 1.86), lean=(.03, .0), side=[(.44, 'g'), (.48, 'b'), (.95, 'g'), (1, 'p')], back='g', clad=0),
    van=dict(l=(-2.78, 2.78), w=1.0, f=.26, top=[(-2.78, 1.05), (-2.5, 1.17), (-2.1, 1.28), (-1.8, 1.30), (-1.4, 1.25), (2.78, 1.25)], belt=[(-2.78, .96), (-2.3, 1.10), (-1.7, 1.20), (2.78, 1.24)], base=(-2.02, 2.80, .985, .10), roof=(-1.02, 2.72, .85, .12), h=2.36, sweep=(.26, .03), R=.36, ax=(-1.82, 1.78), lean=(.08, .0), side=[(.215, 'g'), (1, 'p')], back='w', clad=0))
at = lambda T, y: float(np.interp(y, [a for a, _ in T], [b for _, b in T]))
def body(q):
    """Rings of points from the underside round to the middle of the top, and the same mirrored."""
    a, b = q['l']; w0, f, r = q['w'], q['f'], .11; H = [(a, None, 0.)]; ys = [(a + r * (1 - math.sin(t)), r * (1 - math.cos(t))) for t in np.linspace(math.pi / 2, 0, 6)] + [(y, 0) for y in np.linspace(a + .2, b - .2, 46)] + [(b - r * (1 - math.sin(t)), r * (1 - math.cos(t))) for t in np.linspace(0, math.pi / 2, 6)]
    def ring(y, d, k=1.):
        w = w0 * (1 - .045 * np.clip((a + 1.1 - y) / 1.1, 0, 1) ** 2 - .05 * np.clip((y - b + 1.1) / 1.1, 0, 1) ** 2); zt, zs = at(q['top'], y), at(q['belt'], y); lo = f + .05 * np.clip((a + .5 - y) / .5, 0, 1) + .10 * np.clip((y - b + .6) / .6, 0, 1)
        P = [(0, lo), (.5 * w, lo), (.84 * w, lo), (.945 * w, lo + .035), (.975 * w, lo + .12), (.986 * w, lo + .24), (w, lo + (zs - lo) * .60), (.992 * w, zs - .13), (.972 * w, zs - .045), (.935 * w, zs + .005), (.86 * w, zs + (zt - zs) * .38), (.66 * w, zs + (zt - zs) * .78), (.35 * w, zt - .004), (0, zt)]
        s = np.array(P); u = np.r_[0, np.cumsum(np.hypot(*np.diff(s, axis=0).T))]; m = np.interp(np.linspace(0, 1, 33), np.linspace(0, 1, 14), u); from_ = spline(np.c_[s], 14 * 12); v = np.linspace(0, 13, len(from_)); s = np.array([[np.interp(np.interp(x, u, range(14)), v, from_[:, c]) for c in (0, 1)] for x in m]); s[:, 1] = np.maximum(s[:, 1], lo)
        zc, hh = (zt + lo) / 2, (zt - lo) / 2; s = np.c_[s[:, 0] * (1 - d / w) * k, zc + (s[:, 1] - zc) * (1 - d / hh) * k]; o = []
        for x, z in s:  # Noses and tails are round in plan and lean a little.
            kf, kb = np.clip((a + 1.25 - y) / 1.25, 0, 1) ** 1.5, np.clip((y - b + 1.0) / 1.0, 0, 1) ** 1.5; e = (abs(x) / w0) ** 2.8; l = np.clip((z - lo - .25) / max(zt - lo - .25, .1), 0, 1) ** 2; o.append((x, y + kf * (q['sweep'][0] * e + q['lean'][0] * l) - kb * (q['sweep'][1] * e + q['lean'][1] * l), z))
        return o
    R = [ring(a, r, k) for k in (.04, .3, .55, .78, .92)] + [ring(y, d) for y, d in ys] + [ring(b, r, k) for k in (.92, .78, .55, .3, .04)]; n = 33; return [[*h, *[(-x, y, z) for x, y, z in h[-2:0:-1]]] for h in R], n
def cabin(P, q, paint):
    (y0, y1, wb, rb), (r0, r1, wr, rr) = q['base'], q['roof']; z1 = q['h']; tag = []
    def outline(t):
        s = lambda a, b: a + (b - a) * t; ya, yb, w, r = s(y0, r0), s(y1, r1), s(wb, wr) + .035 * math.sin(math.pi * min(t, 1)), s(rb, rr); bow = s(.20, .13); back = s(.10, .07); o = []; tag.clear()
        for x in np.linspace(0, w - r, 7)[:-1]: o.append((x, ya + bow * (x / w) ** 2)); tag.append('g')
        yc = ya + bow * ((w - r) / w) ** 2
        for k in np.linspace(0, math.pi / 2, 7)[:-1]: o.append((w - r + math.sin(k) * r, yc + r * 1.5 * (1 - math.cos(k)))); tag.append('g' if k < .5 else 'p')
        ys, ye = yc + r * 1.5, yb - back - r; u0 = 0
        for u, m in q['side']:
            for u_ in np.linspace(u0, u, 4)[:-1]: o.append((w, ys + (ye - ys) * u_)); tag.append(m)
            u0 = u
        for k in np.linspace(0, math.pi / 2, 7)[:-1]: o.append((w - r * (1 - math.cos(k)), ye + r * math.sin(k))); tag.append('p')
        for k, x in enumerate(np.linspace(w - r, 0, 7)): o.append((x, yb - back * (x / w) ** 2)); tag.append(q['back'] if q['back'] != 'w' or 0 < k < 5 else 'p')
        return o
    def full(o, z): return [(x, y, z(x, y)) for x, y in o] + [(-x, y, z(x, y)) for x, y in o[-2:0:-1]]
    foot = lambda x, y: at(q['belt'], y) + (at(q['top'], y) - at(q['belt'], y)) * np.clip(1.45 - abs(x) / wb * 1.30, 0, 1) - .035
    T = [0, .13, .2, .35, .5, .65, .78, .90, .955, 1.]; rows = []
    for t in T: o = outline(t); rows.append(full(o, lambda x, y: foot(x, y) * (1 - t) + z1 * t - .012 * (t == 1)))
    edge = outline(1.); cy = (r0 + r1) / 2; crown = .05 if q['h'] < 2 else .035
    for k in (.975, .92, .80, .6, .35, .02): rows.append(full([(x * k, cy + (y - cy) * k) for x, y in edge], lambda x, y: z1 + crown * (1 - k * k) ** .6 - .006))
    V = np.array(rows); n, m, _ = V.shape; mt = tag[:-1] + tag[:-1][::-1]; F = {}
    for i in range(n - 1):
        for j in range(m):
            c = mt[j]; c = 'p' if c == 'w' and not 3 <= i < 7 else 'g' if c == 'w' else c; k = paint if i >= 7 or c == 'p' or (i == 0) else 'glassdark' if c == 'g' else 'trim'; k = 'trim' if i == 1 and c != 'p' else k; F.setdefault(k, []).append([i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j])
    P.v.append(V.reshape(-1, 3)); P.grp += [G] * (n * m)
    for k, fs in F.items(): c = P.mats.setdefault(k, len(P.mats)); P.f += fs; P.mat += [c] * len(fs); P.uv += [(0, 0)] * (4 * len(fs))
def wheel(P, q, y, sd):
    R = q['R']; c = (sd * (q['w'] - .145), y, R); ax = (sd, 0, 0); r = R * .70
    P.lathe([(-.10, r), (-.10, R * .93), (-.075, R * .985), (-.03, R), (.06, R), (.10, R * .985), (.122, R * .93), (.130, R * .84), (.122, r * 1.02), (.112, r)], c, 'tire', G, seg=32, axis=ax); P.lathe([(.112, r * 1.01), (.124, r * .995), (.124, r * .955), (.095, r * .92), (-.02, r * .88)], c, 'rim', G, seg=32, axis=ax); P.lathe([(-.03, r * .90), (-.03, .001)], c, 'trim', G, seg=20, axis=ax); P.lathe([(.02, r * .60), (.026, r * .59), (.026, .06)], c, 'steel', G, seg=24, axis=ax); P.lathe([(.03, .062), (.098, .056), (.108, .034), (.109, .001)], c, 'rim', G, seg=14, axis=ax)
    for k in range(5):
        for e in (-.17, .17):
            t = k * 2 * math.pi / 5 + .3; d0 = np.array([0, math.cos(t + e * .5), math.sin(t + e * .5)]); d1 = np.array([0, math.cos(t + e), math.sin(t + e)]); P.tube([np.array(c) + d0 * .045 + np.array([sd * .088, 0, 0]), np.array(c) + d1 * r * .55 + np.array([sd * .100, 0, 0]), np.array(c) + d1 * r * .95 + np.array([sd * .110, 0, 0])], [(.018, .014), (.014, .012), (.017, .012)], 'rim', G, seg=6, up=(0, -math.sin(t), math.cos(t)))
def car(kind, paint, seg=24):
    q = KIND[kind]; a, b = q['l']; W = q['w']; rings, n = body(q); P = Parts(); V = np.array(rings); N, m, _ = V.shape; low = 7 if q['clad'] else 4
    F = {paint: [], 'trim': []}
    for i in range(N - 1):
        for j in range(m): jj = j if j < n - 1 else m - 1 - j; F['trim' if jj < (low if 9 <= i < N - 10 else 4 if 4 <= i < N - 5 else 0) else paint].append([i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j])
    P.v.append(V.reshape(-1, 3)); P.grp += [G] * (N * m)
    for k, fs in F.items(): c = P.mats.setdefault(k, len(P.mats)); P.f += fs; P.mat += [c] * len(fs); P.uv += [(0, 0)] * (4 * len(fs))
    P.f += [list(range(m))[::-1], list(range((N - 1) * m, N * m))]; P.mat += [0, 0]; P.uv += [(0, 0)] * (2 * m); shell = K.obj(P, 'shell', 34); tree = BVHTree.FromObject(shell, bpy.context.evaluated_depsgraph_get())
    for y in q['ax']:
        for sd in (1, -1):
            C = Parts(); ro = q['R'] + .062; an = np.linspace(0, 2 * math.pi, 40, endpoint=False); C.grid([[(x, y + math.cos(t) * ro, q['R'] + .012 + math.sin(t) * ro) for t in an] for x in (sd * (W - .36), sd * (W + .2))], 'trim', G, caps=(True, True)); cut = K.obj(C, 'cut', 30); e = shell.modifiers.new('b', 'BOOLEAN'); e.operation = 'DIFFERENCE'; e.object = cut; e.solver = 'EXACT'; e.material_mode = 'TRANSFER'; active(shell); bpy.ops.object.modifier_apply(modifier='b'); bpy.data.objects.remove(cut)
    active(shell); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(34)); P = Parts(); cabin(P, q, paint)
    def cast(o, d): h, nn, _, _ = tree.ray_cast(Vector(o), Vector(d)); return (np.array(h), np.array(nn)) if h is not None else None
    def lay(g, d, mat, off=.004):
        """A sheet of points thrown along d onto the body."""
        O = []; last = None
        for row in g:
            r = []
            for p in row:
                h = cast(p, d); last = h or last; h = h or last; nn = h[1] if h[1].dot(d) < 0 else -h[1]; r.append(h[0] + nn * off)
            O.append(r)
        e1, e2 = np.array(O[0][1]) - O[0][0], np.array(O[1][0]) - O[0][0]; P.grid(O, mat, G, close_u=False, flip=np.cross(e1, e2).dot(d) > 0)
    def face(lo, hi, front, mat, off=.004, nx=16, nz_=5):
        """Between two curves of (x, z), seen from ahead or from behind."""
        lo, hi = spline(lo, nx) if len(lo) > 2 else np.linspace(*lo, nx), spline(hi, nx) if len(hi) > 2 else np.linspace(*hi, nx); lay([[(x0 + (x1 - x0) * t, -5 if front else 5, z0 + (z1 - z0) * t) for (x0, z0), (x1, z1) in zip(lo, hi)] for t in np.linspace(0, 1, nz_)], (0, 1, 0) if front else (0, -1, 0), mat, off)
    def flank(pts, sd, wd=.004, mat='trim', off=.0025):
        p = np.array(pts, float); t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; s = np.c_[-t[:, 1], t[:, 0]] * wd; lay([[(sd * 3, y, z) for y, z in p - s], [(sd * 3, y, z) for y, z in p + s]], (-sd, 0, 0), mat, off)
    rect = lambda x, z0, z1: ([(-x, z0), (x, z0)], [(-x, z1), (x, z1)])
    for y in q['ax']: [wheel(P, q, y, sd) for sd in (1, -1)]
    # The face: grille, intake, lamps with a dark house, two lenses and a line of light.
    fz = dict(suv=(.70, .84, .43, .36, .50), sedan=(.52, .61, .34, .29, .41), pickup=(.72, 1.02, .60, .50, .60), van=(.62, .80, .50, .40, .52))[kind]; g0, g1, gx, i0, i1 = fz
    face(*rect(gx, g0, g1), True, 'trim', .005); face(*rect(W * .66, i0, i1), True, 'trim', .005)
    for z in np.linspace(g0 + .025, g1 - .02, 5 if kind != 'sedan' else 3): face(*rect(gx * .96, z - .005, z + .005), True, 'steel' if kind != 'sedan' else 'signblack', .012, 14, 2)
    face(*rect(gx * 1.01, g1 - .006, g1 + .008), True, 'rim', .010, 14, 2); h = cast((0, -5, (g0 + g1) / 2 + .01), (0, 1, 0)); P.lathe([(0, .058), (.014, .056), (.018, .044), (.018, .001)], h[0] + np.array([0, -.004, 0]), 'rim', G, seg=18, axis=(0, -1, 0)); h = cast((0, -5, (i1 + g0) / 2), (0, 1, 0)); P.box(h[0] + np.array([0, -.014, 0]), (.152, .008, .076), 'signwhite', G, bevel=.04)
    for sd in (1, -1):
        lx = dict(suv=[(.47, .735, .845), (.62, .735, .855), (.78, .755, .872), (.885, .80, .885)], sedan=[(.44, .555, .635), (.60, .550, .660), (.76, .565, .685), (.862, .61, .70)], pickup=[(.63, .80, 1.02), (.74, .80, 1.025), (.85, .80, 1.03), (.945, .83, 1.03)], van=[(.56, .72, .90), (.68, .72, .95), (.80, .74, 1.0), (.90, .80, 1.03)])[kind]
        lo, hi = [(sd * x, z) for x, z, _ in lx], [(sd * x, z) for x, _, z in lx]; face(lo, hi, True, 'glassdark', .006); mid = lambda t: [(x, z0 + (z1 - z0) * t) for (x, z0), (_, z1) in zip(lo, hi)]; face(mid(.06), mid(.20), True, 'headlamp', .010, 16, 2)
        for t0, t1 in ((.10, .40), (.50, .80)):
            s = np.array(lx); xs = [np.interp(t, [0, 1], [s[0, 0], s[-1, 0]]) for t in (t0, t1)]; L = [np.interp(x, s[:, 0], s[:, 1]) for x in xs]; U = [np.interp(x, s[:, 0], s[:, 2]) for x in xs]; face([(sd * x, l + (u - l) * .36) for x, l, u in zip(xs, L, U)], [(sd * x, l + (u - l) * .82) for x, l, u in zip(xs, L, U)], True, 'headlamp', .010, 5, 3)
        if kind != 'van': face([(sd * .66 * W, i0 + .02), (sd * .84 * W, i0 + .06)], [(sd * .70 * W, i1 + .03), (sd * .86 * W, i1 + .04)], True, 'trim', .005, 7, 3)
        tl = dict(suv=[(.50, .90, .965), (.68, .87, .975), (.80, .82, .985), (.895, .80, .985)], sedan=[(.36, .80, .875), (.56, .775, .885), (.74, .75, .895), (.862, .75, .895)], pickup=[(.80, .78, 1.12), (.87, .78, 1.13), (.965, .80, 1.13)], van=[(.84, .72, 1.12), (.90, .72, 1.14), (.965, .74, 1.14)])[kind]; lo, hi = [(sd * x, z) for x, z, _ in tl], [(sd * x, z) for x, _, z in tl]; face(lo, hi, False, 'tail', .010); mid = lambda t: [(x, z0 + (z1 - z0) * t) for (x, z0), (_, z1) in zip(lo, hi)]; face(mid(.42), mid(.56), False, 'headlamp' if 0 else 'sred', .014, 12, 2)
        # Doors, handles, mirrors, sills, the flap for petrol.
        zb = lambda y: at(q['belt'], y) - .012; sill = q['f'] + .17; D = dict(suv=[(-.86, -.78), (.26, .26), (1.30, 1.02)], sedan=[(-.80, -.72), (.34, .34), (1.30, 1.02)], pickup=[(-1.12, -1.06), (.16, .16), (1.14, 1.14)], van=[(-1.24, -1.24), (-.22, -.22)])[kind]
        for y, yl in D: flank([(yl + (y - yl) * min(1, (z - sill) / .45), z) for z in np.linspace(sill, zb(y), 12)], sd)
        flank([(y, sill) for y in np.linspace(D[0][1], D[-1][1], 14)], sd)
        for y, _ in D[1:]: z = zb(y) - (.115 if kind != 'van' else .16); h = cast((sd * 3, y - .15, z), (-sd, 0, 0)); P.box(h[0] + np.array([sd * .012, 0, 0]), (.013, .095, .014), paint, G, bevel=.4)
        if kind == 'van': flank([(y, .95) for y in np.linspace(.05, 2.5, 18)], sd, .012); flank([(y, .66) for y in np.linspace(-1.2, 1.2, 14)], sd, .035, off=.012)
        my = D[0][0] + (.26 if kind != 'van' else -.30); mz = zb(my) + .10; mx = q['base'][2] + .115; big = 1.35 if kind in ('van', 'pickup') else 1; P.lathe([(-.056, .001), (-.055, .03), (-.045, .070), (-.01, .088), (.03, .088), (.052, .082), (.054, .001)], (0, 0, 0), paint, G, seg=16, axis=(0, 1, 0)); v = P.v[-1]; v *= [1.22 * big, 1, .84 * big]; v += [sd * mx, my, mz + (.05 if big > 1 else 0)]; P.tube([(sd * (q['base'][2] - .03), my, zb(my) + .02), (sd * (mx - .03), my, mz - .03)], [(.030, .016)] * 2, 'trim', G, seg=8)
        if kind == 'suv': P.tube([(sd * .565, -.06, q['h'] + .005), (sd * .585, .10, q['h'] + .055), (sd * .585, 1.55, q['h'] + .052), (sd * .565, 1.72, q['h'] - .002)], .013, 'trim', G, seg=8)
    pz = dict(suv=.80, sedan=.66, pickup=.70, van=.66)[kind]; h = cast((0, 5, pz), (0, -1, 0)); P.box(h[0] + np.array([0, .010, 0]), (.152, .008, .076), 'signwhite', G, bevel=.04); face(*rect(W * .70, q['f'] + .16, q['f'] + .30), False, 'trim' if kind != 'pickup' else 'rim', .008)
    if kind == 'van': face([(-.004, .56), (.004, .56)], [(-.004, 1.2), (.004, 1.2)], False, 'trim', .003, 2, 12)
    if kind in ('suv', 'van'): z0 = .62; face([(-W * .80, z0 - .004), (W * .80, z0 - .004)], [(-W * .80, z0 + .004), (W * .80, z0 + .004)], False, 'trim', .003, 14, 2)
    if kind == 'suv': P.box((0, q['roof'][1] + .02, q['h'] - .005), (.56, .13, .018), paint, G, bevel=.3)
    if kind == 'sedan': [flank([(1.72 + .0 * z, z) for z in np.linspace(.7, .71, 2)], 1, .0001)]; face([(-.70, .715), (.70, .715)], [(-.70, .722), (.70, .722)], False, 'trim', .003, 14, 2)
    if kind == 'pickup':
        z = at(q['top'], 2) + .006; w = W * .80; y0, y1 = 1.24, b - .10; P.add([(-w, y0, z), (w, y0, z), (w, y1, z), (-w, y1, z)], [(0, 1, 2, 3)], [(0, 0)] * 4, 'trim', G); face([(-W * .76, .74), (W * .76, .74)], [(-W * .76, .748), (W * .76, .748)], False, 'trim', .003, 12, 2)
        for sd in (1, -1): flank([(1.20, z) for z in np.linspace(q['f'] + .1, 1.22, 12)], sd, .008)
    rest = K.obj(P, f'{kind}_{paint}', 40); active(rest); shell.select_set(True); bpy.ops.object.join(); return bpy.context.view_layer.objects.active
CARS = [(f'road_{k}_{c}', k, 'paint_' + c) for k, c in (('suv', 'white'), ('suv', 'black'), ('suv', 'grey'), ('suv', 'red'), ('sedan', 'silver'), ('sedan', 'black'), ('sedan', 'blue'), ('sedan', 'white'), ('pickup', 'grey'), ('pickup', 'white'), ('van', 'white'))]
if __name__ == '__main__':
    import road_props  # Its colours.
    only = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []; look = 'look' in only; clear(); studio(samples=24, res=(1600, 800)); show = []; x = 0
    for n, k, c in CARS:
        if look and n not in ('road_suv_white', 'road_suv_black', 'road_sedan_silver', 'road_sedan_blue', 'road_pickup_grey', 'road_van_white'): continue
        o = car(k, c); print(n, sum(len(p.vertices) - 2 for p in o.data.polygons), 'triangles')
        if not look: finish(n, [o], ratios=[1, .12])
        x += 3.0; o.location.x = x; show.append(o)
    if look:
        c = bpy.context.scene.camera
        for q in bpy.data.objects: q.hide_render = False
        g = bpy.data.meshes.new('g'); g.from_pydata([(-30, -40, 0), (80, -40, 0), (80, 40, 0), (-30, 40, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.22, .22, .22), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g))
        shot(c, (2, -9, 1.7), (6.6, 0, .7), 'cars_front', 40); shot(c, (21.5, -9.5, 1.9), (15.5, 0, .8), 'cars_front2', 38); shot(c, (3, 9.5, 2.0), (7.5, 0, .7), 'cars_back', 40); shot(c, (20.5, 9.5, 2.0), (15, 0, .8), 'cars_back2', 38)
