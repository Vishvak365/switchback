"""What a long triathlon puts beside a road, and the road signs of Tennessee and Georgia. All names on banners are made up. Origin on the ground, front towards -Z in the app (-Y here).
Usage: race_props.py [-- name ...]"""
import sys, os, re, json; sys.path.insert(0, os.path.dirname(__file__))
from road_props import *
K.LOOK.update(orange=((.80, .13, .012), .55), lime=((.42, .72, .03), .55), rubber=((.020, .020, .021), .9), vinylblack=((.014, .014, .016), .45), vinylblue=((.012, .07, .34), .45), vinylred=((.46, .018, .020), .45), vinylteal=((.01, .26, .27), .45), cloth=((.76, .76, .75), .8), card=((.55, .38, .21), .9), johnblue=((.03, .16, .38), .5), wood=((.20, .13, .08), .85), stopred=((.50, .012, .016), .4), warn=((.78, .46, .015), .4), sgreen2=((.004, .18, .075), .4), clear=((.62, .72, .78), .2), banana=((.78, .52, .05), .6), alu=((.55, .56, .57), .4), carbon=((.018, .018, .02), .3), spray=((.80, .17, .02), .9), beaconr=((.40, .01, .01), .2), beaconb=((.01, .04, .40), .2))
K.LOOK.update(grape=((.145, .025, .62), .5), banner=((.7, .7, .7), .8))
G = 'frame'; RECT = json.load(open(os.path.join(os.path.dirname(__file__), '../brands/rects.json')))  # Where each drawing lies on the picture that tools/brands/art.py paints.
def art(P, name, x0, x1, z0, z1, y, back=False, crop=(0, 1)):
    """One of the drawings, upright, towards -Y or with back towards +Y."""
    a, b, w, h = RECT[name]; e = .0012; u0, u1, v0, v1 = a + w * crop[0] + e, a + w * crop[1] - e, 1 - b - h + e, 1 - b - e; q = [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)]; uv = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    if back: q = [(-x, y_, z) for x, y_, z in q] if x0 != -x1 else [(x1, y, z0), (x0, y, z0), (x0, y, z1), (x1, y, z1)]
    P.add(q, [(0, 1, 2, 3)], uv, 'banner', G)
def letters(P, t, size, at, m='signwhite', back=False, up=False, w=0.):
    """Words that stand upright and look towards -Y, or towards +Y with back. up: written from the ground to the top. w: no wider than this."""
    c = bpy.data.curves.new('t', 'FONT'); c.body = t; c.size = size; c.align_x = 'CENTER'; c.align_y = 'CENTER'; c.offset = size * .016; c.resolution_u = 3; o = bpy.data.objects.new('t', c); bpy.context.collection.objects.link(o); me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); v = coords(me).copy(); f = [list(p.vertices) for p in me.polygons]; bpy.data.objects.remove(o)
    if w and np.ptp(v[:, 0]) > w: v *= w / np.ptp(v[:, 0])
    if up: v = np.stack([-v[:, 1], v[:, 0], v[:, 2]], 1)
    s = -1 if back else 1; P.add(np.stack([v[:, 0] * s + at[0], np.full(len(v), at[1]), v[:, 1] + at[2]], 1), f, [(0, 0) for q in f for _ in q], m, G)
def quad(P, pts, m): P.add(pts, [(0, 1, 2, 3)], [(0, 0)] * 4, m, G)
def board(P, w, h, z, m, y=0., t=.012): P.box((0, y, z), (w / 2, t, h / 2), m, G, bevel=.06)
def cone(m, white=True):
    def f(seg):
        P = Parts(); P.box((0, 0, .02), (.19, .19, .02), m if m == 'lime' else 'rubber', G, bevel=.2); P.lathe([(.035, .145), (.30, .092)], (0, 0, 0), m, G, seg=16, axis=UP); P.lathe([(.30, .093), (.44, .066)], (0, 0, 0), 'signwhite' if white else m, G, seg=16, axis=UP); P.lathe([(.44, .066), (.70, .026), (.705, .001)], (0, 0, 0), m, G, seg=16, axis=UP); return cobj(P, 'cone')
    return f
BRAND = ['gorge', 'cicada', 'pickle', 'otter', 'biscuit', 'mule', 'terrapin', 'possum']
def barrier(b, flip=0):
    def f(seg):
        P = Parts()
        for x in (-1.12, 1.12): P.tube([(x, 0, .10), (x, 0, 1.06)], .019, 'alu', G, seg=8); P.tube([(x, -.32, .02), (x, 0, .12), (x, .32, .02)], .016, 'alu', G, seg=6)
        P.tube([(-1.12, 0, 1.06), (1.12, 0, 1.06)], .019, 'alu', G, seg=8); P.tube([(-1.12, 0, .20), (1.12, 0, .20)], .016, 'alu', G, seg=8); [P.tube([(x, 0, .20), (x, 0, 1.06)], .007, 'alu', G, seg=5) for x in np.linspace(-1, 1, 15)]
        for s in (-1, 1): art(P, ('logo_' if s < 0 else 'joke_') + b if flip == 0 else ('joke_' if s < 0 else 'logo_') + b, -1.17, 1.17, .17, 1.02, s * .028, s > 0)
        return cobj(P, 'barrier')
    return f
def arch(seg):
    """A black arch of air over both lanes: ten metres inside."""
    P = Parts(); R = .62; W = 5.7; H = 5.3; pts = [(-W, 0, 0), (-W, 0, H - 1.0), (-W + 1.0, 0, H), (W - 1.0, 0, H), (W, 0, H - 1.0), (W, 0, 0)]; P.tube(pts, [R] * 6, 'vinylblack', G, seg=28)
    for x in (-W, W): P.lathe([(0, .85), (.05, .86), (.10, .66)], (x, 0, 0), 'vinylblack', G, seg=24, axis=UP); [P.tube([(x + sx * .3, sy * .2, 3.6), (x + sx * 1.9, sy * 1.5, 0)], .008, 'signwhite', G, seg=4) for sx in (-1, 1) if sx * x > 0 for sy in (-1, 1)]
    for s in (-1, 1):
        y = s * (R + .02); q = [(-4.3, y, H - .50), (4.3, y, H - .50), (4.3, y, H + .50), (-4.3, y, H + .50)]; art(P, 'arch', -4.32, 4.32, H - .50, H + .50, y, s > 0)
        for x in (-W, W): letters(P, 'BIKE', .62, (x, y + s * .02, 3.0), 'signwhite', back=s > 0, up=True)
    return cobj(P, 'arch')
def flag(b):
    def f(seg):
        P = Parts(); a0, b0, w0, h0 = RECT['flag_' + b]; P.box((0, 0, .03), (.26, .26, .025), 'rubber', G, bevel=.2); z = np.linspace(0, 1, 14); bow = lambda u: (.02 + .78 * max(u - .72, 0) ** 1.7 * 6.5, 0, .05 + 4.55 * (u - .16 * max(u - .72, 0) ** 2 * 6)); P.tube([bow(u) for u in z], [.022 * (1 - .6 * u) for u in z], 'alu', G, seg=8)
        u = np.linspace(.20, 1, 20); L = [bow(v) for v in u]; far = [(max(p[0], .72 + .03 * math.sin(v * 9)), .05 * math.sin(v * 7), p[2] - .10 * (v < .25)) for p, v in zip(L, u)]
        zs = [p[2] for p in L]; lo, hi = min(p[2] for p in far), max(zs); mid = [[(a[0] + (b_[0] - a[0]) * k, a[1] + (b_[1] - a[1]) * k, a[2] + (b_[2] - a[2]) * k) for k in np.linspace(0, 1, 5)] for a, b_ in zip(L, far)]
        for s in (-1, 1):  # Both sides read the right way round.
            V, F, UV = [], [], []; w_ = lambda p: min(max((p[0] - .0) / .80, 0.), 1.); uv_ = lambda p: (a0 + w0 * (.02 + .96 * (w_(p) if s < 0 else 1 - w_(p))), 1 - b0 - h0 * (.01 + .98 * (hi - p[2]) / (hi - lo)))
            for i in range(len(mid)):
                for p in mid[i]: V.append((p[0], p[1] + s * .012, p[2]))
            for i in range(len(mid) - 1):
                for k in range(4): f_ = [i * 5 + k, i * 5 + k + 1, i * 5 + k + 6, i * 5 + k + 5]; f_ = f_ if s < 0 else f_[::-1]; F.append(tuple(f_)); UV += [uv_(V[v]) for v in f_]
            P.add(V, F, UV, 'banner', G)
        return cobj(P, 'flag')
    return f
def tent(m, word_=None):
    def f(seg):
        P = Parts(); e = 1.5; [P.box((x, y, 1.1), (.022, .022, 1.1), 'alu', G) for x in (-e, e) for y in (-e, e)]; c = [(-e, -e, 2.2), (e, -e, 2.2), (e, e, 2.2), (-e, e, 2.2)]
        for i in range(4): a, b = np.array(c[i]), np.array(c[(i + 1) % 4]); top = np.array([0, 0, 3.15]); g = [[a + (b - a) * u + (top - (a + (b - a) * u)) * v - [0, 0, .10 * math.sin(math.pi * v)] for u in np.linspace(0, 1, 5)] for v in np.linspace(0, 1, 6)]; P.grid(g, m, G, close_u=False); n = np.cross(b - a, (0, 0, 1)); n = n / np.linalg.norm(n) * .01; quad(P, [a - [0, 0, .28] + n, b - [0, 0, .28] + n, b + n, a + n], m); quad(P, [a - [0, 0, .28] - n, a - n, b - n, b - [0, 0, .28] - n], m)
        if word_: [art(P, word_, -e, e, 1.92, 2.20, s * (e + .02), s > 0) for s in (-1, 1)]
        return cobj(P, 'tent')
    return f
def bottle_(P, c, m='clear', cap='orange', ax=UP): P.lathe([(0, .001), (.002, .034), (.12, .036), (.135, .030), (.15, .035), (.18, .034), (.19, .022), (.192, .001)], c, m, G, seg=10, axis=ax); a = np.array(ax, float); P.lathe([(.188, .022), (.205, .020), (.225, .010), (.226, .001)], c, cap, G, seg=8, axis=ax)
def aid(seg):
    P = Parts(); P.box((0, 0, .73), (.92, .38, .018), 'cloth', G, bevel=.1); [P.box((x, y, .36), (.016, .016, .36), 'alu', G) for x in (-.85, .85) for y in (-.32, .32)]; q = [(-.93, -.385, .30), (.93, -.385, .30), (.93, -.385, .75), (-.93, -.385, .75)]; quad(P, q, 'grape'); art(P, 'logo_pickle', -.62, .62, .30, .75, -.390); rng = random.Random(4)
    for i in range(9):
        for j in range(3): rng.random() < .9 and bottle_(P, (-.82 + i * .115 + rng.uniform(-.01, .01), -.28 + j * .12, .75), 'clear' if i % 3 else 'vinylred', 'orange' if i % 2 else 'signwhite')
    for i in range(3): a = np.linspace(-.7, .7, 7); [P.tube([(.45 + i * .15 + math.sin(t) * .10, .02 + k * .05, .77 + math.cos(t) * .08 - .05) for t in a], [.004, .016, .019, .020, .019, .015, .004], 'banana', G, seg=7) for k in range(4)]
    P.box((.62, .55, .20), (.30, .22, .20), 'card', G, bevel=.05); P.box((-.3, .60, .17), (.34, .24, .17), 'vinylblue', G, bevel=.1); P.box((-.3, .60, .36), (.35, .25, .02), 'signwhite', G, bevel=.2); return cobj(P, 'aid')
def bike(P, at, turn, m, disc, lean=0.):
    """A time-trial bike seen from across a fence: right shapes, few parts. It points towards -Y."""
    B = Parts(); r = .335; a, b = np.array([0, -.50, r]), np.array([0, .49, r])
    for c, solid in ((a, False), (b, disc)):
        B.lathe([(-.011, r - .012), (0, r), (.011, r - .012)], c, 'rubber', G, seg=30); B.lathe([(-.012, r - .012), (-.013, r - .075), (.013, r - .075), (.012, r - .012)], c, 'carbon', G, seg=30)
        if solid: B.lathe([(-.013, r - .07), (-.026, .02), (-.026, .001)], c, 'carbon', G, seg=30); B.lathe([(.013, r - .07), (.026, .02), (.026, .001)], c, 'carbon', G, seg=30)
        else: [B.tube([c, c + np.array([0, math.cos(t), math.sin(t)]) * (r - .07)], .0022, 'signblack', G, seg=3) for t in np.linspace(0, 2 * math.pi, 16, endpoint=False)]; B.lathe([(-.04, .001), (-.04, .018), (.04, .018), (.04, .001)], c, 'carbon', G, seg=8)
    bb, st, hd, cr = np.array([0, .07, .275]), np.array([0, .13, .74]), np.array([0, -.37, .73]), np.array([0, -.41, .62]); up = (1, 0, 0)
    B.tube([hd, cr], [(.022, .035)] * 2, m, G, seg=10, up=up); B.tube([cr + [0, .02, .01], bb], [(.020, .045)] * 2, m, G, seg=10, up=up); B.tube([hd + [0, .02, -.03], st - [0, 0, .02]], [(.016, .026)] * 2, m, G, seg=10, up=up); B.tube([bb, st], [(.016, .045)] * 2, m, G, seg=10, up=up); B.tube([st, st + np.array([0, .02, .16])], [(.012, .028)] * 2, 'carbon', G, seg=8, up=up)
    for x in (-.045, .045): B.tube([bb + [x * .5, 0, 0], b + [x * 1.3, 0, 0]], [(.009, .017)] * 2, m, G, seg=6, up=up); B.tube([st + [x * .3, .01, -.18], b + [x * 1.3, 0, 0]], [(.008, .014)] * 2, m, G, seg=6, up=up); B.tube([cr + [x * .5, 0, 0], cr + [x * 1.0, -.012, -.10], a + [x * 1.1, 0, 0]], [(.010, .024)] * 3, m, G, seg=6, up=up)
    B.tube([(0, .28, .915), (0, .15, .925), (0, .03, .925)], [(.065, .018), (.045, .016), (.018, .012)], 'vinylblack', G, seg=10, up=up); B.tube([(-.20, -.45, .76), (0, -.40, .77), (.20, -.45, .76)], [(.012, .018)] * 3, 'carbon', G, seg=8, up=(0, 1, 0))
    for x in (-.055, .055): B.tube([(x, -.38, .85), (x, -.55, .85), (x * .9, -.70, .89), (x * .8, -.73, .94)], .011, 'carbon', G, seg=7); B.box((x * 1.6, -.40, .865), (.036, .05, .008), 'rubber', G, bevel=.4); B.tube([(x, -.38, .76), (x, -.38, .85)], .012, 'carbon', G, seg=6)
    B.lathe([(-.003, .092), (.003, .092)], bb + [.055, 0, 0], 'steel', G, seg=22, caps=(True, True)); B.tube([bb + [.075, 0, 0], bb + [.08, -.16, -.05]], .010, 'carbon', G, seg=6); B.tube([bb + [-.055, 0, 0], bb + [-.06, .16, .05]], .010, 'carbon', G, seg=6); bottle_(B, (0, .27, .84), 'clear', 'orange', (0, .5, 1)); quad(B, [(.02, .13, .78), (.02, .22, .78), (.02, .22, .90), (.02, .13, .90)], 'signwhite')
    V = np.vstack(B.v); c, s = math.cos(turn), math.sin(turn); V = np.stack([V[:, 0] * c - V[:, 1] * s + at[0], V[:, 0] * s + V[:, 1] * c + at[1], V[:, 2] + at[2]], 1); k = sum(len(v) for v in P.v); names = list(B.mats); P.v.append(V); P.grp += B.grp; P.f += [[i + k for i in f] for f in B.f]; P.uv += B.uv
    for q in names: P.mats.setdefault(q, len(P.mats))
    P.mat += [P.mats[names[i]] for i in B.mat]
def rack(seg):
    P = Parts(); [P.tube([(x, -.42, .02), (x, 0, 1.0), (x, .42, .02)], .021, 'alu', G, seg=8) for x in (-2.1, 2.1)]; P.tube([(-2.1, 0, 1.0), (2.1, 0, 1.0)], .021, 'alu', G, seg=8); cs = ['paint_white', 'paint_red', 'carbon', 'vinylblue', 'carbon', 'lime', 'paint_silver', 'carbon']
    for i in range(7): x = -1.72 + i * .57; s = 1 if i % 2 else -1; bike(P, (x, -.17 * s, .075), 0 if s > 0 else math.pi, cs[i], i % 3 != 1)
    for i in range(7):
        x, s = -1.45 + i * .57, 1 if i % 2 else -1; quad(P, [(x - .16, s * .55, .008), (x + .16, s * .55, .008), (x + .16, s * 1.05, .008), (x - .16, s * 1.05, .008)][::int(s)], ['vinylteal', 'vinylred', 'cloth', 'vinylblue'][i % 4]); [P.box((x + dx, s * .72, .045), (.035, .12, .035), ['signwhite', 'orange', 'lime'][i % 3], G, bevel=.5) for dx in (-.05, .05)]
    return cobj(P, 'rack')
def mat_(seg):
    """Rubber over the rails, so that thin tyres get across."""
    P = Parts(); P.grid([[(x, y, z) for y, z in ((-1.5, .003), (-1.25, .045), (1.25, .045), (1.5, .003))] for x in (-1.8, 1.8)], 'rubber', G, close_u=False, flip=True); [P.box((x, 0, .046), (.004, 1.2, .003), 'signblack', G) for x in np.linspace(-1.7, 1.7, 18)]; return cobj(P, 'mat')
def timing(seg):
    P = Parts(); P.grid([[(x, y, z) for y, z in ((-.55, .003), (-.35, .03), (.35, .03), (.55, .003))] for x in (-2.4, 2.4)], 'vinylblue', G, close_u=False, flip=True); [quad(P, [(-2.4, y - .05, .032), (2.4, y - .05, .032), (2.4, y + .05, .032), (-2.4, y + .05, .032)], 'warn') for y in (-.28, .28)]; P.box((2.62, 0, .16), (.13, .20, .16), 'vinylblack', G, bevel=.15); return cobj(P, 'timing')
def aframe(P, w, h, m, z0=.05):
    for s in (-1, 1): q = [(-w / 2, s * .30, z0), (w / 2, s * .30, z0), (w / 2, s * .03, z0 + h), (-w / 2, s * .03, z0 + h)]; quad(P, q if s < 0 else q[::-1], m); q = [(x, y - s * .02, z) for x, y, z in q]; quad(P, q[::-1] if s < 0 else q, m)
def staked(P, h, x=.0): [P.box((dx, .02, h / 2), (.013, .010, h / 2), 'alu', G) for dx in ((-x, x) if x else (0,))]
def mile(n):
    def f(seg):
        P = Parts(); P.box((0, 0, .03), (.24, .24, .03), 'rubber', G, bevel=.2); P.tube([(0, .03, 0), (0, .03, 2.3)], .018, 'alu', G, seg=8); board(P, .74, 1.10, 1.70, 'vinylblack')
        for s in (-1, 1): letters(P, 'MILE', .24, (0, s * .014, 2.07), 'signwhite', back=s > 0); letters(P, str(n), .62, (0, s * .014, 1.66), 'lime', back=s > 0, w=.64); letters(P, 'RIVER GORGE HALF', .10, (0, s * .014, 1.27), 'signwhite', back=s > 0, w=.66)
        return cobj(P, 'mile')
    return f
def arrow(P, kind, z, m, y, s=1.):
    A = dict(right=[(-.30, -.05), (.06, -.05), (.06, -.17), (.32, 0), (.06, .17), (.06, .05), (-.30, .05)], straight=[(-.05, -.30), (.05, -.30), (.05, .06), (.17, .06), (0, .32), (-.17, .06), (-.05, .06)]); A['left'] = [(-x, q) for x, q in A['right']][::-1]; p = [(x * s, y, z + q * s) for x, q in A[kind]]; f = [(0, 1, 5, 6), (2, 3, 4)] if kind != 'left' else [(0, 1, 5, 6), (2, 3, 4)]; f = [(6, 0, 1, 5), (2, 3, 4)]; P.add(p, f, [(0, 0)] * 7, m, G)
def turnsign(kind):
    def f(seg): P = Parts(); staked(P, 1.0, .28); board(P, .82, .82, 1.0, 'orange'); arrow(P, kind, 1.10, 'ink', -.016, 1.0); letters(P, 'BIKE', .17, (0, -.016, .71), 'ink'); return cobj(P, 'turn')
    return f
def notice(lines, m='vinylblack', ink='signwhite', w=1.2, h=.85, z=.85):
    def f(seg):
        P = Parts(); staked(P, z, w * .36); board(P, w, h, z, m); n = len(lines)
        for i, t in enumerate(lines): letters(P, t, h / n * .72, (0, -.016, z + h * (.5 - (i + .5) / n) * .92), ink, w=w * .9)
        return cobj(P, 'notice')
    return f
def john(seg):
    P = Parts(); P.box((0, 0, 1.12), (.55, .55, 1.08), 'johnblue', G, bevel=.06); P.box((0, 0, .05), (.60, .62, .05), 'signblack', G, bevel=.1); P.box((0, -.555, 1.10), (.38, .012, .94), 'vinylblue', G, bevel=.05); P.box((.28, -.575, 1.12), (.03, .012, .07), 'signwhite', G); a = np.linspace(-.55, .55, 7); P.grid([[(x, y, 2.19 + .16 * (1 - (x / .56) ** 2)) for x in a] for y in (-.55, .55)], 'cloth', G, close_u=False, flip=True); P.lathe([(0, .05), (.45, .05)], (.38, .38, 2.2), 'signblack', G, seg=8, axis=UP); art(P, 'john', -.35, .35, 1.62, 1.81, -.572); return cobj(P, 'john')
def big(b):
    """A sheet the size of a van on a frame of scaffold tubes, for those who come by at forty."""
    def f(seg):
        P = Parts(); w, z, h = 2.45, .95, 2.41
        for x in (-w, 0, w): P.tube([(x, .05, 0), (x, .05, z + h + .05)], .027, 'alu', G, seg=8); P.tube([(x, .06, z + h * .75), (x, 1.35, .03)], .024, 'alu', G, seg=8); P.tube([(x, .05, .10), (x, 1.35, .10)], .024, 'alu', G, seg=8); [P.box((x, y, .10), (.24, .15, .09), 'vinylblack', G, bevel=.45) for y in (.28, 1.20)]
        for q in (z, z + h / 2, z + h): P.tube([(-w - .06, .05, q), (w + .06, .05, q)], .024, 'alu', G, seg=8)
        art(P, 'board_' + b, -w, w, z, z + h, -.004); quad(P, [(w, .012, z), (-w, .012, z), (-w, .012, z + h), (w, .012, z + h)], 'cloth'); return cobj(P, 'big')
    return f
def chair(seg):
    """A folding lawn chair with woven bands."""
    P = Parts(); t = .013
    for x in (-.28, .28): P.tube([(x, -.26, .02), (x, .22, .42), (x, .40, .98)], t, 'alu', G, seg=8); P.tube([(x, .30, .02), (x, -.24, .42)], t, 'alu', G, seg=8); P.tube([(x, -.24, .42), (x, .22, .40)], t, 'alu', G, seg=8); P.tube([(x, -.24, .42), (x, -.24, .62), (x, .26, .62)], t, 'alu', G, seg=8); P.box((x, -.02, .635), (.028, .20, .010), 'signwhite', G, bevel=.3)
    for i, y in enumerate(np.linspace(-.20, .18, 5)): P.box((0, y, .425), (.28, .032, .003), 'vinylteal' if i % 2 else 'signwhite', G)
    for i, k in enumerate(np.linspace(.08, .95, 6)): P.box((0, .22 + .18 * k, .42 + .56 * k), (.28, .004, .036), 'vinylteal' if i % 2 else 'signwhite', G)
    for i, x in enumerate(np.linspace(-.22, .22, 5)): P.box((x, -.01, .431), (.030, .21, .003), 'signwhite' if i % 2 else 'vinylteal', G)
    return cobj(P, 'chair')
def spray(kind):
    """An arrow that somebody sprayed on the road the day before, with ragged edges."""
    def f(seg):
        P = Parts(); rng = random.Random(len(kind)); A = [(0, -1.2), (0, .5)] if kind == 'straight' else [(0, -1.2), (0, .3), ((1 if kind == 'right' else -1) * .55, .75)]; tip = np.array(A[-1]); d = tip - np.array(A[-2]); d /= np.hypot(*d); n = np.array([-d[1], d[0]]); lines = [A, [tuple(tip - d * .38 + n * .34), tuple(tip + d * .05), tuple(tip - d * .38 - n * .34)]]
        for l in lines:
            for a, b in zip(l[:-1], l[1:]):
                a, b = np.array(a), np.array(b); L = np.hypot(*(b - a)); u = (b - a) / L; m = np.array([-u[1], u[0]]); k = max(int(L / .09), 2); g = [[(*(a + u * L * i / k + m * s * (.055 + rng.uniform(-.012, .012))), .012) for s in (-1, 1)] for i in range(k + 1)]; P.grid(g, 'spray', G, close_u=False)
        o = cobj(P, 'spray'); return o
    return f
def bottle(seg): P = Parts(); bottle_(P, (-.11, 0, .036), 'clear', 'orange', (1, 0, 0)); return cobj(P, 'bottle')
def held(seg): P = Parts(); bottle_(P, (0, 0, -.10), 'clear', 'orange'); return cobj(P, 'held')
def bell(seg): P = Parts(); P.lathe([(0, .055), (.08, .045), (.10, .02), (.12, .001)], (0, 0, 0), 'banana', G, seg=10, axis=UP); return cobj(P, 'bell')
def police(seg):
    import cars as C; o = C.car('suv', 'paint_white'); P = Parts(); z = C.KIND['suv']['h'] + .06
    P.box((0, .55, z), (.58, .13, .025), 'signblack', G, bevel=.3); [P.box((x, .55, z + .055), (.13, .11, .045), m, G, bevel=.4) for x, m in ((-.44, 'beaconr'), (-.16, 'beaconr'), (.16, 'beaconb'), (.44, 'beaconb'))]; w = C.KIND['suv']['w'] + .012
    for s in (-1, 1):
        q = [(s * w, -.75, .70), (s * w, 1.75, .70), (s * w, 1.75, .92), (s * w, -.75, .92)]; quad(P, q[::-1] if s > 0 else q, 'vinylblue'); T = Parts(); letters(T, 'POLICE', .26, (0, 0, 0), 'signwhite'); V = np.vstack(T.v); V = np.stack([np.full(len(V), s * (w + .005)), .5 + V[:, 0] * s, .81 + V[:, 2]], 1); k = P.mats.setdefault('signwhite', len(P.mats)); n = sum(len(v) for v in P.v); P.v.append(V); P.grp += T.grp; P.f += [[i + n for i in f] for f in T.f]; P.uv += T.uv; P.mat += [k] * len(T.f)
    e = cobj(P, 'bar'); active(o); e.select_set(True); bpy.ops.object.join(); return o
# The state's own signs.
def ring(P, n, r, z, m, y, a0=0.): P.add([(0, y, z)] + [(math.cos(a0 + i * 2 * math.pi / n) * r, y, z + math.sin(a0 + i * 2 * math.pi / n) * r) for i in range(n)], [(0, i + 1, (i + 1) % n + 1) for i in range(n)], [(0, 0)] * (3 * n), m, G)
def stop(seg): P = Parts(); post(P, 2.75); ring(P, 8, .405, 2.35, 'signwhite', -.036, math.pi / 8); ring(P, 8, .375, 2.35, 'stopred', -.040, math.pi / 8); ring(P, 8, .405, 2.35, 'steel', .036, math.pi / 8); word(P, 'STOP', .30, (0, -.044, 2.35), 'signwhite'); return cobj(P, 'stop')
def limit_(n):
    def f(seg):
        P = Parts(); post(P, 2.7); plate(P, .305, .38, 2.30, 'signwhite'); y = -.042; [quad(P, [(a, y, c), (b, y, c), (b, y, d), (a, y, d)], 'ink') for a, b, c, d in ((-.285, .285, 2.645, 2.655), (-.285, .285, 1.945, 1.955), (-.285, -.275, 1.95, 2.65), (.275, .285, 1.95, 2.65))]; word(P, 'SPEED', .135, (0, y, 2.565)); word(P, 'LIMIT', .135, (0, y, 2.435)); word(P, str(n), .40, (0, y, 2.165)); return cobj(P, 'limit')
    return f
def georgia(n, tag=None):
    def f(seg):
        """A Georgia state route: black square, white shape of the state, black number."""
        P = Parts(); post(P, 2.75); plate(P, .305, .305, 2.38, 'signwhite'); s = .0032; pts = [(-68, 78), (18, 78), (14, 70), (40, 42), (64, 10), (72, -14), (62, -44), (58, -66), (40, -68), (38, -78), (30, -72), (-48, -72), (-56, -50), (-52, -20), (-60, 4)][::-1]; P.add([(0, -.041, 2.38)] + [(x * s, -.041, 2.38 + z * s) for x, z in pts], [(0, i + 1, (i + 1) % len(pts) + 1) for i in range(len(pts))], [(0, 0)] * 3 * len(pts), 'ink', G); pts = [(x * .93, z * .93) for x, z in pts]; P.add([(0, -.043, 2.38)] + [(x * s, -.043, 2.38 + z * s) for x, z in pts], [(0, i + 1, (i + 1) % len(pts) + 1) for i in range(len(pts))], [(0, 0)] * 3 * len(pts), 'signwhite', G); word(P, str(n), .19, (-.005, -.047, 2.36))
        if tag: plate(P, .305, .15, 2.86, 'signwhite'); word(P, tag, .15, (0, -.042, 2.86))
        return cobj(P, 'georgia')
    return f
def diamond(P, m='warn'): ring(P, 4, .54, 2.35, 'ink', -.036); ring(P, 4, .525, 2.35, m, -.038); ring(P, 4, .54, 2.35, 'steel', .036)
def bend(kind, mph):
    def f(seg):
        P = Parts(); post(P, 2.8); diamond(P); s = 1 if 'right' in kind else -1; pts = [(-.08, -.24), (-.08, -.05), (-.02, .08), (.10, .17)] if 'curve' in kind else [(-.10, -.24), (-.10, .10), (-.10, .115), (.06, .115)]; p = np.array(pts) * [s, 1]; w = .036
        for a, b in zip(p[:-1], p[1:]): d = (b - a) / max(np.hypot(*(b - a)), 1e-6); n = np.array([-d[1], d[0]]) * w; quad(P, [(q[0], -.042, 2.35 + q[1]) for q in (a - n - d * .01, b - n + d * .01, b + n + d * .01, a + n - d * .01)], 'ink')
        d = (p[-1] - p[-2]); d /= np.hypot(*d); n = np.array([-d[1], d[0]]) * .09; e = p[-1]; P.add([(q[0], -.042, 2.35 + q[1]) for q in (e - n, e + d * .14, e + n)], [(0, 1, 2)], [(0, 0)] * 3, 'ink', G); plate(P, .23, .23, 1.66, 'warn'); word(P, str(mph), .24, (0, -.042, 1.70)); word(P, 'MPH', .09, (0, -.042, 1.52)); return cobj(P, 'bend')
    return f
def rrsign(seg):
    P = Parts(); post(P, 2.7); ring(P, 28, .39, 2.3, 'ink', -.036); ring(P, 28, .375, 2.3, 'warn', -.038); w = .035
    for a in (math.pi / 4, -math.pi / 4): d = np.array([math.cos(a), math.sin(a)]); n = np.array([-d[1], d[0]]) * w; quad(P, [(q[0], -.041, 2.3 + q[1]) for q in (-d * .37 - n, d * .37 - n, d * .37 + n, -d * .37 + n)], 'ink')
    word(P, 'R', .22, (-.22, -.042, 2.3)); word(P, 'R', .22, (.22, -.042, 2.3)); return cobj(P, 'rr')
def cross(seg):
    """The crossbuck and lamps of a level crossing."""
    P = Parts(); P.lathe([(0, .20), (.06, .20), (.07, .055), (3.6, .055), (3.62, .001)], (0, 0, 0), 'steel', G, seg=12, axis=UP)
    for a in (.72, -.72): d = np.array([math.cos(a), math.sin(a)]); n = np.array([-d[1], d[0]]) * .115; quad(P, [(q[0], -.075 - (a > 0) * .006, 3.2 + q[1]) for q in (-d * .61 - n, d * .61 - n, d * .61 + n, -d * .61 + n)], 'signwhite')
    P.box((0, -.06, 2.35), (.50, .03, .03), 'steel', G)
    for x in (-.40, .40): P.lathe([(0, .30), (.01, .30)], (x, -.09, 2.35), 'signblack', G, seg=22, axis=(0, -1, 0), caps=(True, True)); P.lathe([(0, .15), (.03, .12), (.04, .001)], (x, -.10, 2.35), 'sred', G, seg=16, axis=(0, -1, 0))
    return cobj(P, 'cross')
def street(t):
    def f(seg):
        P = Parts(); post(P, 2.75); w = .10 + .085 * len(t); P.box((0, 0, 2.86), (w / 2 + .04, .004, .115), 'sgreen2', G, bevel=.03); [letters(P, t, .155, (0, s * .006, 2.86), 'signwhite', back=s > 0) for s in (-1, 1)]; return cobj(P, 'street')
    return f
def postbox(seg):
    P = Parts(); P.box((0, .06, .53), (.045, .045, .53), 'wood', G, bevel=.1); P.box((0, -.08, 1.045), (.075, .22, .012), 'wood', G); a = np.linspace(0, math.pi, 10); pr = [(.085, 1.06)] + [(math.cos(t) * .085, 1.16 + math.sin(t) * .085) for t in a] + [(-.085, 1.06)]; P.grid([[(x, y, z) for x, z in pr] for y in (-.33, .16)], 'signblack', G, caps=(True, True)); P.box((.092, -.05, 1.22), (.004, .012, .07), 'stopred', G); return cobj(P, 'postbox')
def bale(seg): P = Parts(); r = .72; P.lathe([(-.62, .001), (-.62, r - .05), (-.58, r), (.58, r), (.62, r - .05), (.62, .001)], (0, 0, r - .04), 'card', G, seg=26, axis=(1, 0, 0)); return cobj(P, 'bale')
def hoop(seg):
    P = Parts(); P.tube([(0, .30, 0), (0, .30, 2.6), (0, -.1, 3.1)], .05, 'signblack', G, seg=10); P.box((0, -.12, 3.45), (.55, .02, .37), 'signwhite', G, bevel=.04); a = np.linspace(0, 2 * math.pi, 18, endpoint=False); P.tube([(math.cos(t) * .23, -.38 + math.sin(t) * .23, 3.05) for t in a], .010, 'orange', G, seg=6, close=True); P.box((0, .3, .10), (.38, .30, .10), 'signblack', G, bevel=.2); return cobj(P, 'hoop')
HOME = [(['GO MOM GO!'], 'cloth', 'vinylred'), (['WORST', 'PARADE', 'EVER'], 'card', 'ink'), (['YOU TRAINED', 'LONGER THAN', 'KIM WAS MARRIED'], 'cloth', 'ink'), (['PAIN IS JUST', 'FRENCH BREAD'], 'lime', 'ink'), (['WELCOME TO', 'THE COVE'], 'cloth', 'sgreen2'), (['PROUD OF YOU', 'RANDOM', 'STRANGER!'], 'warn', 'ink'), (['DAD YOU', 'GOT THIS'], 'cloth', 'vinylblue'), (['ONE MORE HILL', '(WE LIED)'], 'card', 'ink')]; HOME[2] = (['TAP HERE', 'FOR POWER'], 'cloth', 'stopred')
STREETS = ['W 20TH ST', 'S MARKET ST', 'ALTON PARK BLVD', 'TENNESSEE AVE', 'ST ELMO AVE', 'W COVE RD', 'ANDREWS LN', 'HOG JOWL RD', 'COVE RD', 'LEE AVE', 'CHICKAMAUGA RD', 'W 40TH ST', 'W 42ND ST', 'W 46TH ST']
RACE = [('road_cone_orange', cone('orange')), ('road_cone_lime', cone('lime', False))] + [(f'road_barrier_{b}{n}', barrier(b, n)) for b in BRAND for n in (0, 1)] + [(f'road_board_{b}', big(b)) for b in BRAND] + [('road_arch', arch)] + [(f'road_flag_{b}', flag(b)) for b in BRAND] + [('road_tent_white', tent('cloth', 'strip_gorge')), ('road_tent_black', tent('vinylblack', 'service')), ('road_tent_cicada', tent('sgreen2', 'strip_cicada')), ('road_tent_pickle', tent('grape', 'strip_pickle')), ('road_tent_otter', tent('vinylteal', 'strip_otter')), ('road_tent_biscuit', tent('vinylred', 'strip_biscuit')), ('road_tent_mule', tent('warn', 'strip_mule')), ('road_tent_terrapin', tent('cloth', 'strip_terrapin')), ('road_tent_possum', tent('vinylblue', 'strip_possum')), ('road_aid', aid), ('road_rack', rack), ('road_mat', mat_), ('road_timing', timing)] + [(f'road_mile_{n}', mile(n)) for n in range(5, 56, 5)] + [(f'road_turn_{k}', turnsign(k)) for k in ('left', 'right', 'straight')] + [*[(f'road_spray_{k}', spray(k)) for k in ('left', 'right', 'straight')], ('road_say_mount', notice(['MOUNT', 'LINE'], 'lime', 'ink')), ('road_say_dismount', notice(['DISMOUNT', 'LINE'], 'orange', 'ink')), ('road_say_aid', notice(['AID STATION', '1/2 MILE'], 'vinylblue')), ('road_say_tracks', notice(['CAUTION', 'TRAIN TRACKS'], 'warn', 'ink')), ('road_say_slow', notice(['SLOW', 'SHARP TURN'], 'warn', 'ink')), ('road_say_race', notice(['BIKE RACE', 'IN PROGRESS'], 'orange', 'ink')), ('road_say_draft', notice(['KEEP RIGHT', 'NO DRAFTING']))] + [(f'road_home_{i}', notice(l, m, k, 1.0, .72, .80)) for i, (l, m, k) in enumerate(HOME)] + [('road_john', john), ('road_chair', chair), ('road_bottle', bottle), ('road_held', held), ('road_police', police)]
SIGNS = [('road_stop', stop)] + [(f'road_limit_{n}', limit_(n)) for n in (25, 30, 35, 40, 45, 55)] + [('road_ga193_south', georgia(193, 'SOUTH')), ('road_ga193_north', georgia(193, 'NORTH')), ('road_ga341', georgia(341)), ('road_ga136', georgia(136))] + [(f'road_{k}_{s}', bend(f'{k}_{s}', v)) for k, v in (('curve', 35), ('sharp', 20)) for s in ('left', 'right')] + [('road_rr', rrsign), ('road_cross', cross), ('road_postbox', postbox), ('road_bale', bale), ('road_hoop', hoop)] + [('road_street_' + t.lower().replace(' ', '_'), street(t)) for t in STREETS]
if __name__ == '__main__':
    want = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []; clear(); studio(samples=24, res=(1900, 1000)); show = []; x = 0; sheet = 'props'
    if want and want[0].startswith('sheet='): sheet = want.pop(0)[6:]
    for n, f in RACE + SIGNS:
        if want and not any(re.fullmatch(w, n) for w in want): continue
        NAMES.clear(); o = f(24); small = len(o.data.vertices) < 400; finish(n, [o], ratios=[1, .5 if small else .22 if n == 'road_rack' else .35]); w = max(o.dimensions.x, 1.) + .5; o.location.x = x + w / 2; x += w; show.append(o); print('MODEL', n, len(o.data.polygons))
    c = bpy.context.scene.camera
    for q in bpy.data.objects: q.hide_render = False
    g = bpy.data.meshes.new('g'); g.from_pydata([(-30, -60, 0), (180, -60, 0), (180, 60, 0), (-30, 60, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.22, .22, .22), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g)); shot(c, (x * .5, -max(x * .75, 6), 2.6), (x * .5, 0, 1.2), 'race_' + sheet, 24)
