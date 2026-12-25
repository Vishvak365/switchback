"""Leaves of the park's trees through the year, photographed flat: four sprays (elm, oak, cherry, pine) for one season. Usage: -- season"""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from foliage import *
SEASON = sys.argv[-1]
OAK = (.10, .62, .34, .95, .50, 1., .42, .0); OVAL = (.10, .80, 1, .84, .42, .0); PETAL = (.35, .9, 1, .55)
def flower(q, rng, c, d, size, col):
    a0 = rng.uniform(0, 6.28); u = nrm(np.cross(d, [.3, .2, 1.])); w = np.cross(d, u)
    for k in range(5): a = a0 + k * 1.2566; o = u * math.cos(a) + w * math.sin(a); q.leaf(c, nrm(o + d * .35), nrm(np.cross(d, o)), size, size * .46, col * rng.uniform(.9, 1.08), .1, PETAL)
def grow(q, rng, p, d, L, kind, depth):
    n = max(4, int(L / .03)); pts = [p]; bend = rng.uniform(-.5, .5)
    for i in range(n): d = nrm(d + np.array([-d[1], d[0], 0]) * (bend / n + rng.gauss(0, .05)) + np.array([0, 0, rng.uniform(-.05, .05)])); pts.append(pts[-1] + d * L / n)
    pts = np.array(pts); wood = {'elm': np.array([.15, .115, .085]), 'oak': np.array([.17, .135, .105]), 'cherry': np.array([.13, .065, .05]), 'pine': np.array([.15, .085, .045])}[kind] * rng.uniform(.8, 1.25); wood = wood * .35 + wood.mean() * np.array([1.08, 1., .92]) * .65 if kind != 'pine' else wood; r0 = (.0085, .0050, .0032, .0022)[depth] * (1.15 if SEASON == 'winter' else 1)
    for i in range(n): q.stem(pts[i], pts[i + 1], r0 * (1 - i / n * .6), r0 * (1 - (i + 1) / n * .6), wood, 5)
    at = lambda t: (lambda i: (pts[i] + (pts[i + 1] - pts[i]) * (t * n - i), nrm(pts[i + 1] - pts[i])))(min(int(t * n), n - 1))
    if kind == 'pine':
        if depth == 0: return pts
        for j in range(int(L * 420)):
            c, dd = at(rng.random()); a = rng.uniform(0, 6.28); s1 = nrm(np.cross(dd, [0, 0, 1.])); o = s1 * math.cos(a) + np.array([0, 0, 1.]) * math.sin(a); dr = nrm(dd * rng.uniform(.5, 1.3) + o * rng.uniform(.4, .9)); q.leaf(c, dr, nrm(np.cross(dr, o) + 1e-6), rng.uniform(.06, .10), .0011, np.array([.055, .115, .045]) * rng.uniform(.6, 1.4), .3)
        return pts
    if depth == 0: return pts
    dens = {'spring': {'elm': 74, 'oak': 46, 'cherry': 60}, 'summer': {'elm': 84, 'oak': 50, 'cherry': 78}, 'autumn': {'elm': 70, 'oak': 42, 'cherry': 58}, 'winter': {'elm': 0, 'oak': .35, 'cherry': 0}}[SEASON][kind]
    if SEASON == 'spring' and kind == 'cherry':
        for j in range(int(L * dens)):
            c, dd = at((j + rng.random()) / max(L * dens, 1)); a = rng.uniform(0, 6.28); o = nrm(np.array([math.cos(a), math.sin(a), rng.uniform(-.2, 1.2)]))
            for k in range(3): e = nrm(o + np.array([rng.gauss(0, .5) for _ in range(3)])); f = c + e * rng.uniform(.012, .034); q.stem(c, f, .0007, .0007, np.array([.18, .20, .07]), 3); flower(q, rng, f, nrm(e + np.array([0, 0, .8])), rng.uniform(.013, .018), np.array([.82, .60, .66]) if rng.random() < .6 else np.array([.86, .74, .76]))
        return pts
    m = int(L * dens + rng.random())
    for j in range(m):
        c, dd = at(min((j + rng.random()) / max(m, 1), .999)); sd = 1 if j % 2 else -1; s1 = nrm(np.cross(dd, [0, 0, 1.])) * sd; dr = nrm(dd * rng.uniform(.2, .9) + s1 * rng.uniform(.5, 1) + np.array([0, 0, rng.uniform(-.6, .5)])); c2 = c + dr * .014; q.stem(c, c2, .0007, .0007, wood, 3); sv = nrm(np.cross(dr, nrm(np.array([rng.gauss(0, .5), rng.gauss(0, .5), 1.]))))
        big = {'spring': .42, 'summer': .60, 'autumn': .58, 'winter': .6}[SEASON]  # The spray is printed twice its size on the tree.
        if SEASON == 'autumn': g = rng.uniform(.62, 1.35); col = np.array([.30, .30, .30]) * g  # Grey here: each tree gets its own colour when it is drawn.
        elif SEASON == 'winter': col = np.array([.20, .11, .05])
        else: base = {'elm': [.095, .185, .040], 'oak': [.075, .160, .036], 'cherry': [.085, .165, .045]}[kind]; base = np.array(base) * (1 if SEASON == 'summer' else np.array([1.75, 1.45, 1.1])); col = base * rng.uniform(.62, 1.42) * np.array([rng.uniform(.8, 1.3), 1, .9])
        if kind == 'oak': q.leaf(c2, dr, sv, rng.uniform(.075, .115) * big, rng.uniform(.028, .040) * big, col, rng.uniform(-.1, .35), OAK)
        else: q.leaf(c2, dr, sv, rng.uniform(.045, .072) * big, rng.uniform(.017, .025) * big, col, rng.uniform(-.1, .35), OVAL)
    return pts
def branch(kind, seed, L=.95):
    rng = random.Random(seed); q = Quads(); main = grow(q, rng, np.array([0, .01, 0]), np.array([0, 1., 0]), L, kind, 0); n = len(main); bare = SEASON == 'winter'; y, k = .06, 0; spread = .42
    while y < L * .97:
        i = min(int(y / L * (n - 1)), n - 2); sd = 1 if k % 2 else -1; t = y / L; ln = spread * (1 - t) ** .6 * (.55 + .45 * min(1, t / .2)) * rng.uniform(.6, 1.15) + .06; a = math.radians(rng.uniform(32, 58)); d = np.array([sd * math.sin(a), math.cos(a), rng.uniform(-.12, .10)]); sub = grow(q, rng, main[i], nrm(d), ln, kind, 1); m = len(sub); s = .05
        while s < ln * .92:
            j = min(int(s / ln * (m - 1)), m - 1); e = 1 if rng.random() < .5 else -1; b = math.atan2(d[1], d[0]) + e * math.radians(rng.uniform(28, 58)); l2 = (ln - s) * rng.uniform(.4, .8) + .04; s2 = grow(q, rng, sub[j], nrm(np.array([math.cos(b), math.sin(b), rng.uniform(-.2, .15)])), l2, kind, 2)
            if bare and l2 > .08:
                for h in range(3): jj = int(rng.uniform(.25, .95) * (len(s2) - 1)); b2 = b + rng.choice((-1, 1)) * math.radians(rng.uniform(25, 55)); grow(q, rng, s2[jj], nrm(np.array([math.cos(b2), math.sin(b2), rng.uniform(-.2, .2)])), l2 * rng.uniform(.3, .6), kind, 3)
            s += (.055 if bare else .085) * rng.uniform(.8, 1.3)
        y += (.045 if bare else .062) * rng.uniform(.8, 1.2); k += 1
    return q
if __name__ == '__main__':
    clear(); T = os.path.join(SCRATCH, 'baked'); obs = []
    for i, (k, s) in enumerate([('elm', 3), ('oak', 8), ('cherry', 5), ('pine', 7)]): obs.append(branch(k, s).obj(k, np.array([(i % 2) + .5, i // 2 + .01, 0]))); print('SPRAY', k, len(obs[-1].data.polygons))
    c = studio(samples=32, res=(2048, 2048)); s = bpy.context.scene; s.render.film_transparent = True; s.cycles.use_denoising = False; s.view_settings.view_transform = 'Raw'; s.render.image_settings.file_format = 'PNG'; s.render.image_settings.color_mode = 'RGBA'; c.data.type = 'ORTHO'; c.data.ortho_scale = 2; c.location = (1, 1, 3); c.rotation_euler = (0, 0, 0)
    for n, m in (('color', emit('c', None)), ('normal', emit('n', None, normal=True))):
        for o in obs: o.data.materials.clear(); o.data.materials.append(m)
        s.render.filepath = f'{T}/leaves_{SEASON}_{n}_raw.png'; bpy.ops.render.render(write_still=True)
