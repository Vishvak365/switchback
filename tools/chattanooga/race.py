"""Race day along the course: what is put up in the morning and gone by night, and everybody who comes to watch or to help. The arch, the two-way street in town, the mats over the rails and the turns are where the race films show them; who stands at which farm gate is made up."""
from town import *
CLIPS = ['stand', 'cheer', 'shout', 'clap', 'wave', 'phone', 'hand', 'sit']; _p = open(sys.path[0] + '/../../Assets/models/people.clips', 'rb').read(); HAND = [np.array(p['clips']['hand']['grip']) for p in json.loads(_p[8:8 + int.from_bytes(_p[4:8], 'little')])['people'][:12]]; MI_ = R['mi']; hw = rw / 2; Q = lambda m: int(np.abs(MI_[:NOUT] - m).argmin())
AID = [(15., 1), (30.2, 1), (44., 1)]  # Race miles; the films show where the first ones stand, the guide says one every twelve to fifteen miles.
TURNS = [1.90, 2.59, 4.32, 4.45, 5.17, 5.215, 22.60, 26.16, 28.06, 30.59, 40.41, 41.12, 46.05]; JUNCTIONS = [.055, 1.90, 2.28, 2.59, 2.82, 3.03, 4.32, 4.45, 5.19, 9.25, 12.4, 19.85, 22.6, 26.16, 28.06, 30.59, 33.9, 40.41, 41.12, 46.0]
CROWDS = [(1.86, 1.98, .10), (2.50, 2.68, .10), (4.30, 4.50, .08), (5.10, 5.95, .16), (12.36, 12.44, .10), (19.80, 19.89, .10), (26.17, 26.42, .12), (30.55, 30.63, .08), (35.85, 35.93, .12), (40.30, 41.16, .20)]  # From mile, to mile, people for every metre of each side.
BRANDS = ['gorge', 'cicada', 'pickle', 'otter', 'biscuit', 'mule', 'terrapin', 'possum']
# The big boards stand where the joke lands: mile on the map, side, whose. The possum looks at those who come home.
BOARDS = [(.56, 1, 'otter'), (.62, -1, 'possum'), (3.42, 1, 'cicada'), (15.18, 1, 'pickle'), (25.92, 1, 'mule'), (30.36, 1, 'pickle'), (40.33, 1, 'biscuit'), (42.55, 1, 'gorge'), (42.55, -1, 'gorge'), (43.30, 1, 'terrapin'), (44.17, 1, 'pickle')]
LAWNS = [(.10, .235, 1, 6, 26, 90)]
def heading(q, w=11): h = np.unwrap(np.arctan2(TN[max(q - w, 0):q + w + 1, 0], -TN[max(q - w, 0):q + w + 1, 1])); return h[-1] - h[0]
def race(w):
    a, b, O, KI, hat, road = w.a, w.b, w.O, w.KI, w.hat, w.road; RP, tag, RT_ = w.ride; things, fans, cut = [], [], []; taken = list(w.taken); rng = np.random.default_rng(700 + w.K); has = lambda q, m=6: a + m < q < b - m
    face = lambda q, sd: math.atan2(sd * TN[q, 0], sd * TN[q, 1]); pave = lambda p: w.at(w.G['pave'], *p)[0]; surf = lambda q, u: float(ry[q] + banked(q, u))
    def put(kind, p, yaw, y=None): things.append((KI['road_' + kind], p[0] - O[0], float(hat(*p)[0]) if y is None else y, p[1] - O[1], yaw, 1.))
    far = lambda p, r: all((p[0] - u) ** 2 + (p[1] - v) ** 2 > r * r for u, v in taken); off = lambda p: RT_.query(p)[0]; f_ = np.arange(a, b, .125); g_ = f_.astype(int); e_ = (f_ - g_)[:, None]; fine = cKDTree(L2[g_] * (1 - e_) + L2[g_ + 1] * e_); wide = np.max([hw[np.clip(g_ + o_, a, b)] for o_ in (-2, -1, 0, 1, 2, 3)], 0); edge = lambda p: (lambda d, k: d - wide[k])(*fine.query(p))
    def beside(kind, q, sd, out, r=1.2, yaw=None):
        if not has(q): return
        p = L2[q] + RT[q] * sd * (hw[q] + out)
        if far(p, r) and off(p) > 1.4 and edge(p) > .2: put(kind, p, face(q, sd) if yaw is None else yaw); taken.append(tuple(p)); return p
    def fan(p, yaw, clip, who=None, vol=0, y=None, size=None):
        if not w.inside(np.array([p]), 6)[0] or off(p) < 1.15: return
        i = int(rng.integers(0, 12)) if who is None else who; fans.append((p[0] - O[0], float(hat(*p)[0]) if y is None else y, p[1] - O[1], yaw, CLIPS.index(clip), i, rng.random() * .999 + vol, size or rng.uniform(.95, 1.05)))
    look = lambda p, to: math.atan2(-(to - p)[0], -(to - p)[1]); mood = lambda: str(rng.choice(['stand', 'cheer', 'shout', 'clap', 'wave', 'phone'], p=[.20, .16, .14, .30, .10, .10])); who = lambda: int(rng.choice([2, 3, 4, 5, 6, 7, 8, 9, 10], p=[.10, .13, .13, .11, .10, .11, .11, .11, .10]))
    def crowd(q, sd, o, n=1, spread=1.2):
        for _ in range(n):
            g = int(np.clip(q + rng.normal(0, spread / 4), a + 2, b - 3)); f = rng.uniform(-.5, .5); p = L2[g] + TN[g] * (rng.uniform(-2, 2)) + RT[g] * sd * (hw[g] + o + rng.exponential(.55)); 
            if edge(p) > .45 and far(p, .55) and w.at(w.G['water'], *p)[0] < .45: taken.append(tuple(p)); fan(p, look(p, L2[g] - TN[g] * rng.uniform(-3, 14)), mood(), who())
    q0 = Q(.295)
    if w.K == 0:
        put('arch', L2[q0], face(q0, 1), float(ry[q0]) - .12); put('timing', L2[q0 + 1] + RT[q0 + 1] * 2.3, face(q0, 1), surf(q0 + 1, 2.3)); put('timing', L2[q0 - 1] - RT[q0 - 1] * 2.3, face(q0, -1), surf(q0, 2.3)); cut += [L2[q0] + RT[q0] * s for s in (-5.7, 5.7)]; taken += [tuple(L2[q0] + RT[q0] * s) for s in (-5.7, 5.7)]
        beside('say_mount', q0 + 4, 1, .55); beside('say_dismount', q0 + 5, -1, .55); kinds = ['gorge', 'cicada', 'pickle', 'otter', 'gorge', 'biscuit', 'mule', 'terrapin', 'possum']; s_ = 0.
        for sd in (1, -1):  # Barriers along both kerbs with a gap for the car park, and people behind them.
            s, e = Q(.262) * 4., Q(.46) * 4.; j = 0
            while s < e:
                q = int(s / 4); f = s / 4 - q; g = L2[q] * (1 - f) + L2[q + 1] * f; p = g + RT[q] * sd * (hw[q] + .42); s += 2.42; j += 1
                if abs(s - q0 * 4) < 2.4 or off(p) < 1.3 or edge(p) < .15: continue
                put(f'barrier_{kinds[j // 2 % 9]}{j % 2}', p, face(q, sd) + sd * math.pi / 2); taken.append(tuple(p))
                for _ in range(rng.poisson(1.7 if s < q0 * 4 + 170 else .7)): r = p + TN[q] * rng.uniform(-1.2, 1.2) + RT[q] * sd * (.75 + rng.exponential(.6)); far(r, .5) and edge(r) > .8 and (taken.append(tuple(r)), fan(r, look(r, L2[max(q - int(rng.integers(-1, 4)), 0)]), mood(), who()))
                if j % 6 == 3: r = p + RT[q] * sd * 1.9; far(r, 1.) and off(r) > 1.6 and (put('flag_' + ['gorge', 'cicada', 'biscuit', 'otter', 'gorge', 'mule', 'possum', 'pickle', 'terrapin'][j // 6 % 9], r, face(q, sd)), taken.append(tuple(r)))
        # Where the bikes stand: the car park between the road and the ball park.
        px = lambda x, y: (lambda p: p + lean(*p))(np.array([2939 + x / 3, -19692 + y / 3])); lot = Polygon([px(*v) for v in ((742, 616), (1080, 594), (1235, 578), (1300, 590), (1300, 640), (1180, 638), (985, 672), (850, 695), (745, 722))]); u = px(1080, 606) - px(742, 632); u /= np.hypot(*u); v = np.array([-u[1], u[0]]); v = v if v[1] > 0 else -v; c0 = px(742, 632); yaw = math.atan2(-v[0], -v[1])
        for r in np.arange(-2, 34, 4.9):
            for s in np.arange(-4, 190, 4.45):
                p = c0 + u * s + v * r; ends = [p + u * t for t in (-2.2, 0, 2.2)]
                if all(lot.contains(Point(e)) and off(e) > 2.5 and pave(e) > .52 for e in ends) and far(p, 2.2): put('rack', p, yaw); taken += [tuple(p), tuple(ends[0]), tuple(ends[2])]; cut += ends; rng.random() < .22 and fan(p + v * 2.4 + u * rng.uniform(-1, 1), rng.uniform(0, 6.28), 'stand', int(rng.choice([0, 1])))
        for i, m in enumerate(np.arange(.105, .235, .0085)):  # Tents, flags and little houses on the river side.
            q = Q(m)
            for j, (o, k) in enumerate(((7.5, ['tent_white', 'tent_otter', 'tent_biscuit', 'tent_black', 'tent_mule', 'tent_possum'][i % 6]), (15., ['tent_cicada', 'tent_white', 'tent_pickle', 'tent_terrapin'][i % 4]))):
                p = L2[q] + RT[q] * (hw[q] + o)
                if pave(p) < .5 and far(p, 3.6) and w.at(w.G['canopy'], *p)[0] < 3: put(k, p, face(q, 1) + math.pi / 2); taken.append(tuple(p)); cut += [p]; [fan(p + rng.normal(0, 1.5, 2), rng.uniform(0, 6.28), str(rng.choice(['stand', 'phone', 'wave'])), who()) for _ in range(3)]
        for i in range(9): q = Q(.345) + 0; p = L2[q] + TN[q] * (i * 1.35) + RT[q] * (hw[q] + 7.5); far(p, 1.) and edge(p) > 3 and (put('john', p, face(q, 1) + math.pi / 2), taken.append(tuple(p)), cut.append(p))
        for i in range(120):  # Friends and families on the grass by the river.
            m = rng.uniform(.06, .33); q = Q(m); sd = 1 if rng.random() < .8 else -1; p = L2[q] + RT[q] * sd * (hw[q] + 1.2 + rng.exponential(5)); far(p, .7) and edge(p) > .6 and w.at(w.G['water'], *p)[0] < .4 and pave(p) < .6 and (taken.append(tuple(p)), fan(p, look(p, L2[q]), mood(), who()))
    # Cones: one row between those who go out and those who come home.
    S, k = w.sides, 0
    if w.K in (0, 1, 2):
        for q in range(max(a, Q(.33)), min(b - 2, Q(6.45))):
            if q % (2 if S['both'][q] else 3): continue
            u = S['yel'][q] + (3.15 if S['both'][q] else 0); p = L2[q] + RT[q] * u
            if off(p) > .95 and not any(abs(q - g) < 3 for g in w.rail): put('cone_orange' if q // 44 % 2 else 'cone_lime', p, 0., surf(q, u))
    for q in w.rail:  # Rubber over the rails, and the bottles that did not make it.
        out, back = float(S['out'][q]), float(-S['back'][q]) if q < NOUT else 0.
        for u, sd in (((out, 1), (back, -1)) if q < NOUT else ((float(RT[q] @ (RP[RT_.query(L2[q])[1]][[0, 2]] - L2[q])), 1),)): put('mat', L2[q] + RT[q] * u, face(q, sd), surf(q, u) + .015); [(lambda g, x: off(L2[g] + RT[g] * x) > .35 and put('bottle', L2[g] + RT[g] * x, rng.uniform(0, 6.28), surf(g, x)))(q + sd * int(rng.integers(0, 6)), u + rng.normal(0, 1.5)) for _ in range(7)]
        for sd in (1, -1): beside('say_tracks', q - sd * 36, sd, 1.3)
        [fan(L2[q + e] + RT[q + e] * sd * (hw[q + e] + .7), face(q, sd) + sd * .8, 'wave', None, 2) for e, sd in ((-4, 1), (4, -1))]
    for m in TURNS:
        q = Q(m) if m < 46 else NOUT - 6
        if not has(q, 22): continue
        t = heading(q); k = 'right' if t > 0 else 'left'; beside('turn_' + k, q - 20, 1, .9); beside('turn_' + k, q - 5, 1 if t < 0 else -1, .9); [(lambda g: put('spray_' + (k if e < 20 else 'straight'), RP[RT_.query(L2[g] + RT[g] * 1.6)[1]][[0, 2]] + RT[g] * .2, face(g, 1), surf(g, 1.8) + .006))(q - e) for e in (4, 14, 26)]; abs(t) > 1.1 and beside('say_slow', q - 34, 1, .9)
        if m < 6 or 40 < m < 41.2:  # Barriers round the outside of the corner in town.
            sd = -1 if t > 0 else 1
            for j in range(-5, 6): p = L2[q] + TN[q] * j * 2.42 + RT[q] * sd * (hw[q] + .5); edge(p) > .15 and off(p) > 1.5 and far(p, 1.) and (put(f'barrier_{BRANDS[(j + int(m * 10)) % 8]}{j % 2}', p, look(p, L2[q])), taken.append(tuple(p)))
    for m in JUNCTIONS:  # Police at the crossings, their car across the side road, volunteers with flags.
        q = Q(m) if m < 46 else NOUT - 6
        if not has(q, 8): continue
        best = None
        for sd in (1, -1):
            for o in np.arange(3.2, 15, .9):
                for t in np.arange(-9, 9.1, 1.5):
                    p = L2[q] + TN[q] * t + RT[q] * sd * (hw[q] + o); g = pave(p)
                    if g > .60 and edge(p) > 2.7 and off(p) > 4.2 and far(p, 3.5): best = min(best or (99,), (o + abs(t) * .2 - g * 3, tuple(p), sd))
        if best: p = np.array(best[1]); yaw = face(q, 1) + rng.uniform(-.25, .25); put('police', p, yaw); taken.append(best[1]); g = p + (L2[q] - p) / max(np.hypot(*(L2[q] - p)), 1) * 2.0; fan(g, look(g, L2[q]), 'stand', int(rng.choice([3, 11])), 4)
        for _ in range(3): sd = 1 if rng.random() < .5 else -1; g = int(q + rng.integers(-5, 6)); p = L2[g] + RT[g] * sd * (hw[g] + .8); edge(p) > .4 and far(p, 1.) and (taken.append(tuple(p)), fan(p, look(p, L2[max(g - 6, 0)]), str(rng.choice(['wave', 'clap', 'stand'])), who(), 2))
    # Cones across every side street that a car could come out of.
    for e in WAYS.values():
        if e['id'] in OWN or e['tags']['highway'] not in ('primary', 'secondary', 'tertiary', 'unclassified', 'residential') or e['tags'].get('bridge') not in (None, 'no') or len(e['geometry']) < 2: continue
        l = line(e); d, k = road.query(l[[0, -1]])
        for i, r in ((0, 1), (-1, -2)):
            q = int(k[i]) + a
            if d[i] > 7 or not has(q) or (MI_[q] > 6.6 and rng.random() < .45): continue
            v = l[r] - l[i]; v /= max(np.hypot(*v), .1); wd = (width(e['tags']) or 6) / 2; p = L2[q] + v * (hw[q] / max(abs(v @ RT[q]), .5) + 2.2); s_ = np.array([-v[1], v[0]])
            for x in np.arange(-wd + .6, wd, 1.9): g = p + s_ * x; edge(g) > .7 and off(g) > 1.3 and far(g, .8) and (put('cone_orange', g, 0.), taken.append(tuple(g)))
    # Miles since the arch. A racer sees them on the right.
    for m in range(5, 56, 5):
        i = int(m * MI / 2); q = int(tag[i]); r = RP[i][[0, 2]]
        if not has(q) or np.hypot(*(L2[q] - r)) > 12: continue
        t = RP[i + 2][[0, 2]] - RP[i - 2][[0, 2]]; sd = 1 if t @ TN[q] > 0 else -1; any(beside(f'mile_{m}', q + g, sd, .8) is not None for g in (0, 1, -1, 2, -2, 3, -3, 5, -5))
    for m, sd in AID:
        i = int(m * MI / 2); q = int(tag[i])
        if not has(q, 24): continue
        def steep(g):  # Tables and tents want level ground.
            if R['bridge'][g:g + 20].any(): return 99
            P_ = [(L2[g + j] + RT[g + j] * sd * (hw[g + j] + o), ry[g + j] + float(banked(g + j, sd * hw[g + j]))) for j in range(0, 20, 3) for o in (1.7, 5.2)]; return max(abs(float(hat(*p)[0]) - y) for p, y in P_) + sum(pave(p) > .5 for p, _ in P_) * .15 + sum(w.at(w.G['canopy'], *p)[0] > 3 for p, _ in P_) * .1
        q = min((g for g in range(max(q - 70, a + 26), min(q + 71, b - 30), 2)), key=lambda g: steep(g) + abs(g - q) * .004); print('aid ride', int(RT_.query(L2[q])[1]) * 2, 'm, slope', round(steep(q), 2))
        if has(q, 230): beside('say_aid', q - 201, sd, 1.)
        for j in range(5): p = beside('aid', q + j * 3, sd, 1.15 + .5, .9, face(q + j * 3, sd) - sd * math.pi / 2); p is not None and cut.append(p)
        for j, k in enumerate(('tent_pickle', 'tent_white', 'tent_black')): g = q + 1 + j * 5; p = L2[g] + RT[g] * sd * (hw[g] + 5.2); far(p, 2) and (put(k, p, face(g, sd) - sd * math.pi / 2), taken.append(tuple(p)), cut.append(p))
        for j in range(3): p = L2[q + 17] + TN[q] * j * 1.4 + RT[q + 17] * sd * (hw[q + 17] + 4.); put('john', p, face(q, sd) - sd * math.pi / 2); taken.append(tuple(p)); cut.append(p)
        for j in range(4): beside('flag_' + ['pickle', 'gorge'][j % 2], q - 6 + j * 8, sd, 2.4)
        for j in range(13):  # Arms out, bottles up.
            g = q - 3 + int(j * 1.5); f = j * 1.5 % 1; p = L2[g] + TN[g] * f * 4 + RT[g] * sd * (hw[g] + .38); yaw = face(g, sd) + sd * .42
            if off(p) < 1.15: continue
            i = who(); fan(p, yaw, 'hand', i, 2, None, 1.); y = float(hat(*p)[0]); c, s = math.cos(yaw), math.sin(yaw); H = HAND[i]; things.append((KI['road_held'], p[0] - O[0] + H[0] * c + H[2] * s, y + H[1] - .045, p[1] - O[1] - H[0] * s + H[2] * c, yaw, 1.))
        for j in range(10): g = q + int(rng.integers(-2, 18)); p = L2[g] + RT[g] * sd * (hw[g] + rng.uniform(1.8, 4.5)); far(p, .8) and (taken.append(tuple(p)), fan(p, look(p, L2[g]), str(rng.choice(['clap', 'stand', 'cheer', 'wave'])), who(), 2))
        for j in range(34): g = min(q + 4 + int(rng.exponential(16)), b - 3); x = sd * (hw[g] + rng.normal(.1, .9)); p = L2[g] + RT[g] * x; off(p) > .4 and put('bottle', p, rng.uniform(0, 6.28), surf(g, x) if abs(x) < hw[g] else None)
    done = set()
    for m, sd, k in BOARDS:
        spots = []
        if (k, m) in done: continue  # The other side was free.
        for q in range(Q(m) - 60, Q(m) + 61):
            if not has(q, 12) or R['bridge'][q]: continue
            for o in np.arange(3.4, 9, .7):
                p = L2[q] + RT[q] * sd * (hw[q] + o); yaw = face(q, sd) - sd * .30; u = np.array([math.cos(yaw), -math.sin(yaw)]); e = [p + u * s for s in (-2.5, 0, 2.5)]; h = [float(hat(*v)[0]) for v in e]
                if all(edge(v) > .8 and off(v) > 1.6 and far(v, 1.6) and pave(v) < .5 and w.at(w.G['water'], *v)[0] < .4 and w.at(w.G['canopy'], *v)[0] < 4 for v in e) and max(h) - min(h) < .9: 
                    n = 0  # What stands between the board and somebody who comes riding.
                    for back in (4, 7, 10, 14):
                        g = min(max(q - sd * back, a), b - 1); eye = L2[g] + RT[g] * sd * (hw[g] * .45)
                        for f in np.arange(.08, .97, .06): v = eye + (p - eye) * f; n += (w.at(w.G['canopy'], *v)[0] > 3) + (0 if far(v, .9) else 1)
                    spots.append((n * 1.5 + abs(q - Q(m)) * .3 + o + abs(h[1] - ry[q]) * 3, tuple(p), yaw, min(h), n))
        if spots: _, p, yaw, y, n = min(spots); u = np.array([math.cos(yaw), -math.sin(yaw)]); put('board_' + k, p, yaw, y); taken += [tuple(np.array(p) + u * s) for s in (-2.2, 0, 2.2)]; cut += [np.array(p) + u * s for s in (-2.2, 0, 2.2)]; done.add((k, m)); print('board', k, 'ride', int(RT_.query(p)[1]) * 2, 'm, in the way', n)
        elif Q(m) in range(a + 40, b - 40): print('no room for the board of', k, m)
    # Everybody else.
    for m0, m1, dens in CROWDS:
        for q in range(max(Q(m0), a + 4), min(Q(m1), b - 4)):
            for sd in (1, -1):
                if rng.random() < dens * 4 / 2.6: crowd(q, sd, .8, 1 + rng.poisson(1.6), 1.6)
                if rng.random() < dens * .16: beside(f'home_{int(rng.integers(0, 8))}', q, sd, 1.1)
                if rng.random() < dens * .12: beside('flag_gorge', q, sd, 1.6)
    if w.K > 1:
        i0 = np.flatnonzero((BC[:, 0] > w.G['box'][0]) & (BC[:, 0] < w.G['box'][1]) & (BC[:, 1] > w.G['box'][2]) & (BC[:, 1] < w.G['box'][3])); d, k = road.query(BC[i0]); k = k + a; last = -99
        for i, e, q in sorted(zip(i0, d, k), key=lambda v: v[2]):
            g, t, id_ = B[i]; r = np.random.default_rng(id_); holy = t.get('amenity') == 'place_of_worship' or t.get('building') == 'church'
            if e > (130 if holy else 85) or g.area < 60 or q - last < 14 or not has(q, 10) or r.random() > (1. if holy else .20): continue
            last = q; sd = 1 if (BC[i] - L2[q]) @ RT[q] > 0 else -1; n = int(r.integers(8, 16)) if holy else int(r.integers(1, 5)); crowd(q, sd, 1.0, n, 3 if holy else 1.4)
            if r.random() < .45: beside(f'home_{4 if r.random() < .3 else int(r.integers(0, 8))}', q + 3, sd, 1.2)
            if r.random() < .40:
                p = beside('chair', q - 2, sd, 1.7, 1., face(q, sd) - sd * math.pi / 2 + sd * .3)
                if p is not None: yaw = things[-1][4]; fan(p + np.array([math.sin(yaw), math.cos(yaw)]) * .02, yaw, 'sit', who(), 0, float(hat(*p)[0]) - .02)
    for q in range(a - a % 900 + 900, b - 10, 900):
        if MI_[q] > 6.8: beside('say_race', q, -1, 1.2)
    for m in (7.05, 31.2): beside('say_draft', Q(m), 1, 1.) if has(Q(m)) else None
    return np.array(things, np.float32).reshape(-1, 6), np.array(fans, np.float32).reshape(-1, 8), np.array(cut).reshape(-1, 2)
