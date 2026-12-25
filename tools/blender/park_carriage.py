# The open carriage of the park's south end, faced seats and a folded hood. Runs inside park_horse.py. Metres, looking towards -y, origin on the ground between the axles.
G = Parts(); RF, RR, NF, NR = .44, .56, 11, 14; SPOKE = 2 * math.pi * RR / NR; AF, AR = -.98, .95  # Both wheels turn by one spoke over the same stretch of road.
def wheel(cx, cy, r, n, bone):
    sd = 1 if cx > 0 else -1; ring = lambda q, m=36: [[cx, cy + math.cos(a) * q, r + math.sin(a) * q] for a in np.arange(m) * 2 * math.pi / m]; G.band(ring(r - .045), (1, 0, 0), .038, .035, 'spoke', bone); G.band(ring(r - .012), (1, 0, 0), .042, .012, 'iron', bone); G.band([p for p in ring(r - .045)][::-1], (1, 0, 0), .038, .004, 'spoke', bone); G.tube([[cx - .09, cy, r], [cx - .05, cy, r], [cx + .05, cy, r], [cx + .09, cy, r]], [.045, .075, .075, .045], 'spoke', 10, bone); G.tube([[cx + sd * .08, cy, r], [cx + sd * .115, cy, r]], .035, 'brass', 8, bone)
    for i in range(n): a = 2 * math.pi * (i + .5) / n; d = np.array([0, math.cos(a), math.sin(a)]); G.tube([np.array([cx, cy, r]) + d * .06, np.array([cx, cy, r]) + d * (r - .04)], [.018, .012], 'spoke', 5, bone)
for x in (-.74, .74): wheel(x, AF, RF, NF, 1); wheel(x, AR, RR, NR, 2)
for y, r in ((AF, RF), (AR, RR)): G.tube([[-.74, y, r], [.74, y, r]], .024, 'iron', 6)
for x in (-.42, .42):  # Leaf springs, two bows back to back.
    for y, r in ((AF, RF), (AR, RR)):
        for sg in (-1, 1): z = r + (.02 if y == AF else -.02) + .08; G.band([[x, y + t * .38, z + sg * .075 * (1 - t * t)] for t in np.linspace(-1, 1, 9)], (1, 0, 0), .05, .012, 'iron', closed=False)
# Body: two shaped sides, floor and ends.
side = [(-.78, .98), (-.80, .70), (-.70, .60), (-.46, .56), (-.36, .46), (.40, .46), (.50, .58), (.80, .62), (1.08, .74), (1.16, 1.02), (1.06, 1.06), (.62, 1.05), (.46, .98), (.38, .80), (.26, .74), (-.26, .74), (-.36, .80), (-.44, .95)]
def smooth(q, k=2):
    q = np.array(q, float)
    for _ in range(k): q = np.stack([q * .8 + np.roll(q, -1, 0) * .2, q * .2 + np.roll(q, -1, 0) * .8], 1).reshape(-1, 2)
    return q
sd = smooth(side, 1); n = len(sd)
for x0, x1 in ((-.60, -.565), (.565, .60)): G.add([(x, y, z) for x in (x0, x1) for y, z in sd], [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], 'paint')
for sx in (-1, 1): G.tube([[sx * .604, y, z] for y, z in (sd - sd.mean(0)) * [.93, .86] + sd.mean(0)], .006, 'brass', 4, closed=True); G.tube([[sx * .60, y, z] for y, z in [(-.44, .97), (-.34, .81), (-.24, .755), (.24, .755), (.36, .81), (.46, .99), (.62, 1.07), (1.06, 1.08)]], .016, 'leather', 5); G.box((sx * .70, 0, .34), (.20, .30, .02), 'iron'); G.tube([[sx * .62, 0, .47], [sx * .70, 0, .35]], .012, 'iron', 4)
G.box((0, 0, .475), (1.13, .86, .03), 'leather'); G.box((0, -.79, .82), (1.13, .035, .34), 'paint'); G.box((0, 1.10, .86), (1.13, .035, .34), 'paint', tilt=-.25); G.box((0, -.62, .62), (1.13, .36, .10), 'paint'); G.box((0, .80, .66), (1.13, .60, .10), 'paint')
def seat(y, face, back):
    """A buttoned bench; `face` is the way that people on it look along y."""
    G.pad((0, y, .845), (1.10, .50, .16), 'cushion', .055); G.box((0, y, .73), (1.12, .48, .10), 'paint')
    for k in range(5): G.pad((-.44 + k * .22, y - face * .27, .845 + .10 + back / 2), (.225, .13, back), 'cushion', .05, tilt=face * -.16)
    for k in range(4): G.pad((-.33 + k * .22, y - face * .195, .97 + back * .5), (.03, .03, .03), 'brass', .012)
seat(.72, -1, .50); seat(-.56, 1, .30)
# The hood, folded down behind the back seat.
for k in range(5): G.tube([[x, 1.16 + .035 * k + .16 * (abs(x) / .62) ** 6 * -1.2, 1.13 + .072 * k - .05 * k * (abs(x) / .62) ** 4 - .03 * math.cos(x * 9 + k)] for x in np.linspace(-.62, .62, 13)], .062 - .004 * k, 'hood', 8)
for x in (-.63, .63): G.tube([[x, .74, 1.05], [x, 1.02, 1.26], [x, 1.26, 1.40]], .010, 'brass', 5)
rng = random.Random(3)
for k in range(60): a = rng.uniform(-1, 1); p = np.array([a * .55, 1.22 + rng.uniform(-.05, .09), 1.49 + rng.uniform(-.03, .05) - .05 * a * a]); r = rng.uniform(.018, .034); G.pad(p, (r * 2, r * 2, r * 1.6), 'flower' if k % 4 else 'hair', r * .8)
# The box where the driver sits, with lamps.
G.box((0, -1.10, 1.00), (.86, .40, .52), 'paint', top=.94); G.pad((0, -1.12, 1.315), (.92, .46, .11), 'leather', .04); G.tube([[-.46, -.92, 1.36], [-.46, -.90, 1.56], [0, -.88, 1.60], [.46, -.90, 1.56], [.46, -.92, 1.36]], .014, 'brass', 6); G.box((0, -1.62, .845), (.90, .52, .03), 'leather', tilt=-.10); G.box((0, -1.90, 1.02), (.90, .03, .36), 'paint', tilt=.30); G.box((0, -1.36, .76), (.80, .50, .10), 'paint', tilt=-.10)
for x in (-.55, .55): G.pad((x, -1.02, 1.24), (.12, .12, .19), 'brass', .02); G.pad((x + (.012 if x > 0 else -.012), -1.03, 1.24), (.115, .118, .12), 'glow', .02); G.tube([[x, -1.02, 1.33], [x, -1.02, 1.40]], [.055, .012], 'brass', 8); G.tube([[x * .82, -1.0, 1.15], [x, -1.02, 1.15]], .012, 'iron', 4)
# Guards over the wheels, shafts to the horse.
for x in (-.75, .75):
    for y, r, a0, a1 in ((AF, RF, .35, 2.75), (AR, RR, .35, 2.75)): G.band([[x, y + math.cos(a) * (r + .07), r + math.sin(a) * (r + .07)] for a in np.linspace(a0, a1, 12)], (1, 0, 0), .17, .012, 'leather', closed=False)
for x in (-1, 1): G.tube([[x * .30, AF + .05, .50], [x * .40, -1.55, .66], [x * .46, -2.2, .92], [x * .45, -3.0, 1.05], [x * .40, -3.62, 1.12]], [.030, .028, .026, .024, .018], 'spoke', 7)
G.tube([[-.42, -1.60, .70], [.42, -1.60, .70]], .024, 'iron', 6); G.box((0, 1.20, .78), (.10, .02, .07), 'glow')
def coachman():
    """Where the top of his head and his hands are, once he sits on the box."""
    raw = open(f'{ROOT}/Assets/models/people.clips', 'rb').read(); n = struct.unpack('<I', raw[4:8])[0]; h = json.loads(raw[8:8 + n]); at = h['people'][11]['clips']['reins']['at']; M = np.frombuffer(raw[8 + n:], '<f4', 22 * 12, at * 48).reshape(22, 3, 4); d = open(f'{ROOT}/Assets/models/person_11.sbm', 'rb').read(); hl = struct.unpack('<I', d[4:8])[0]; m = json.loads(d[12:12 + hl]); k = m['lods'][0]['vertexCount']
    v = np.frombuffer(d[12 + hl:], np.dtype([('p', '<f4', 3), ('n', '<i2', 4), ('t', '<i2', 4), ('uv', '<f4', 2), ('i', 'u1', 4), ('w', 'u1', 4), ('m', 'u1', 4)]), k); q = np.einsum('vb,vbij,vj->vi', v['w'] / 255., M[v['i']], np.c_[v['p'], np.ones(k)]); q = q @ X.TO_APP; hd = q[v['i'][:, 0] == 5]; hands = [q[v['i'][:, 0] == b].mean(0) for b in (9, 17)]; return hd, hands
hd, hands = coachman(); seatAt = np.array([0, -1.10, .90]); top = hd[:, 2].max(); band = hd[hd[:, 2] > top - .10]; c = np.array([band[:, 0].mean(), (band[:, 1].min() + band[:, 1].max()) / 2 + .005, top - .085]) + seatAt; r = max(np.ptp(band[:, 0]), np.ptp(band[:, 1])) / 2 + .006; print('HAT', c.round(2), round(r, 3), [h.round(2) for h in hands])
tilt = lambda z, k: [c + [0, .10 * z, z]]; G.tube([c + [0, 0, 0], c + [0, .004, .02], c + [0, .008, .13], c + [0, .010, .165]], [r, r * .99, r * .98, r * 1.04], 'hood', 18); G.tube([c + [0, 0, -.004], c + [0, 0, .006]], [r * 1.42, r * 1.42], 'hood', 18); G.tube([c + [0, .001, .010], c + [0, .003, .034]], r * 1.012, 'cushion', 18)
for x, hnd in zip((1, -1), sorted(hands, key=lambda h: -h[0])): G.tube([[x * .13, -3.08, 1.66], [x * .11, -2.3, 1.62], hnd + seatAt + [0, -.05, .0], hnd + seatAt + [0, .02, -.05]], .008, 'leather', 4)
wagon = G.object('wagon'); [wagon.vertex_groups.new(name=str(i)) for i in range(3)]
o = wagon; bones = [b or 0 for b in G.b]; [wagon.vertex_groups[b].add([i], 1., 'REPLACE') for i, b in enumerate(bones)]; clods = []; BI = {str(i): i for i in range(3)}
for r in (.70, .30, .09): e = cut(wagon, r); z = coords(e.data); e['occ'] = [float(np.clip(.45 + (p[2] - .3) * .9, .45, 1)) if abs(p[0]) < .55 else 1. for p in z]; clods.append(X.arrays(e, BI, ids))
X.write(f'{ROOT}/Assets/models/person_13.sbm', clods, dict(materials=[dict(name=n) for n in MATS]))
def roll(t):
    out = np.tile(np.eye(4), (22, 1, 1))
    for b, y, r, n in ((1, AF, RF, NF), (2, AR, RR, NR)): a = t * 2 * math.pi / n; c, s = math.cos(a), math.sin(a); R3 = np.array([[1, 0, 0], [0, c, -s], [0, s, c]]); at = np.array([0, y, r]); out[b, :3, :3] = R3; out[b, :3, 3] = at - R3 @ at
    return out
ROLL = np.array([roll(i / 6) for i in range(6)])
