"""A modern aero road bike with a 12-speed electronic drivetrain, modelled in metres to the fit in rider_pose.FIT."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from parts import *
from rider_pose import FIT
COL = dict(paint=((.02, .09, .20), .22, .0), carbon=((.018, .018, .02), .38, .0), rubber=((.022, .022, .023), .82, 0), rim=((.015, .015, .017), .28, 0), metal=((.62, .62, .64), .28, 1), dark=((.05, .05, .055), .38, .9),
           chain=((.42, .40, .36), .35, 1), rotor=((.55, .55, .56), .3, 1), tape=((.02, .02, .022), .75, 0), saddle=((.02, .02, .022), .55, 0), accent=((.80, .45, .02), .3, 0), decal=((.35, .35, .36), .35, 0), light=((.8, .02, .01), .2, 0), tan=((.42, .25, .12), .7, 0), pad=((.03, .03, .03), .9, 0), bottle=((.85, .85, .83), .45, 0), screen=((.01, .012, .016), .08, 0))
# One bike shop. width, depth, power: tube shape. deep: rim depth front and rear, of 50 mm. tyre: radius. swap: other materials for some parts.
KINDS = dict(aero=dict(), climber=dict(width=.86, depth=.74, power=2.1, deep=(.52, .52), tyre=.0138), tri=dict(width=.88, depth=1.35, power=2.7, deep=(1.55, 1.55), disc=True, bars='tri'),
             gravel=dict(width=.98, depth=.86, power=2.2, deep=(.45, .45), tyre=.0215, flare=.045, tan=True), steel=dict(width=.62, depth=.52, power=2., deep=(.22, .22), tyre=.0140, spokes=32, tan=True, swap=dict(carbon='metal', rim='metal', dark='metal')))
class Shop(Parts):
    def __init__(s, k): super().__init__(); s.k = k; s.steer = False
    def tube(s, path, r, mat, grp, **kw):
        if mat == 'paint':
            a, b = s.k.get('width', 1), s.k.get('depth', 1); two = lambda x: (x[0] * a, x[1] * b) if hasattr(x, '__len__') else (x * a, x * b); r = two(r) if isinstance(r, tuple) else [two(x) for x in r] if hasattr(r, '__len__') else two(r)
            if 'power' in kw or 'power' in s.k: kw['power'] = s.k.get('power', kw.get('power', 2.))
        super().tube(path, r, mat, grp, **kw)
    def add(s, v, f, uv, mat, grp):
        if s.steer and grp == 'frame': grp = 'steer'  # Fork, stem and bars turn together.
        super().add(v, f, uv, s.k.get('swap', {}).get(mat, mat), grp)
BOTTLE = []  # Grip point and spout of the last bike built.
def bike(kind='aero'):
    K = KINDS[kind]; P = Shop(K); tr = K.get('tyre', .0143); nsp = K.get('spokes', 24); tri = K.get('bars') == 'tri'; V = np.array; bb = V(FIT['bb']); rear = V(FIT['rear']); front = V(FIT['front']); R = FIT['wheel']
    st = V([0, .284, .959]); seat = lambda d: bb + st * d; ha = V([0, .292, .956])                       # Seat tube 73.5 deg, head tube 73 deg
    crown = front + ha * .372 + V([0, .045 * .956, -.045 * .292]) * 1.; ht0 = crown + ha * .008; ht1 = ht0 + ha * .135; bar = ht1 + ha * .030 + V([0, -.098, .004])
    # Frame: lofted tubes with truncated aerofoil depth.
    P.tube(spline([ht1 - ha * .022, ht1 * .75 + seat(.52) * .25, ht1 * .3 + seat(.52) * .7, seat(.525)], 14), [(.020 - .004 * t, .027 - .009 * t) for t in np.linspace(0, 1, 14)], 'paint', 'frame', seg=24, power=2.6)
    P.tube(spline([ht0 + ha * .030, ht0 * .7 + bb * .3 + V([0, 0, -.006]), ht0 * .3 + bb * .7 + V([0, 0, -.004]), bb + V([0, -.01, .006])], 18), [(.021 + .012 * t, .033 - .002 * t) for t in np.linspace(0, 1, 18)], 'paint', 'frame', seg=24, power=2.7)
    P.tube(spline([bb, seat(.12), seat(.30), seat(.545)], 18), [(.026 - .009 * t, .024 + .003 * math.sin(3 * t)) for t in np.linspace(0, 1, 18)], 'paint', 'frame', seg=24, power=2.6)
    P.tube([ht0 - ha * .004, ht0 + ha * .02, ht0 + ha * .07, ht1 - ha * .015, ht1], [(.028, .031), (.026, .033), (.021, .030), (.022, .027), (.022, .025)], 'paint', 'frame', seg=28)
    P.lathe([(-.043, .021), (-.043, .0245), (.043, .0245), (.043, .021)], bb, 'dark', 'frame', seg=32, caps=(True, True))
    for s in (1, -1):
        ax = rear + V([s * .066, -.006, 0])
        P.tube(spline([bb + V([s * .027, .018, -.004]), bb * .62 + rear * .38 + V([s * .043, 0, .001]), bb * .25 + rear * .75 + V([s * .058, 0, 0]), ax], 16), [(.0085 + .001 * math.sin(3 * t), .016 - .006 * t) for t in np.linspace(0, 1, 16)], 'paint', 'frame', seg=16, power=2.5)
        P.tube(spline([seat(.44) + V([s * .012, .012, 0]), seat(.44) * .75 + rear * .25 + V([s * .036, 0, .004]), seat(.44) * .3 + rear * .7 + V([s * .056, 0, 0]), ax], 16), [(.0065, .010 - .002 * t) for t in np.linspace(0, 1, 16)], 'paint', 'frame', seg=14, power=2.4)
        P.box(ax, (.005, .017, .015), 'paint', 'frame'); fx = front + V([s * .055, .004, 0]); P.steer = True
        P.tube(spline([crown + V([s * .016, 0, .006]), crown * .85 + front * .15 + V([s * .042, .002, .006]), crown * .4 + front * .6 + V([s * .052, .010, 0]), fx], 18), [(.0125 - .005 * t, .024 - .012 * t) for t in np.linspace(0, 1, 18)], 'paint', 'frame', seg=18, power=2.4)
        P.lathe([(-.004, .009), (.004, .009)], fx, 'dark', 'frame', seg=20, caps=(True, True)); P.steer = False
    P.steer = True; P.tube([crown + V([-.030, 0, .004]), crown + V([0, 0, .012]), crown + V([.030, 0, .004])], (.020, .024), 'paint', 'frame', seg=20, up=(0, 0, 1)); P.steer = False
    # Seatpost, saddle.
    sad = V(FIT['saddle']); top = seat(.655)
    P.tube([seat(.50), seat(.60), top + V([0, 0, -.020])], (.0095, .017), 'carbon', 'frame', seg=20, power=2.5); P.box(top + V([0, .002, -.012]), (.018, .020, .011), 'dark', 'frame')
    for s in (1, -1): P.tube(spline([sad + V([s * .012, -.135, -.032]), sad + V([s * .021, -.06, -.046]), sad + V([s * .022, .04, -.046]), sad + V([s * .035, .105, -.026])], 12), .0035, 'metal', 'frame', seg=8)
    prof = [(-.150, .012, .012, -.013), (-.143, .019, .015, -.008), (-.10, .021, .017, -.004), (-.04, .025, .018, -.003), (.01, .038, .018, -.001), (.05, .060, .019, .002), (.09, .072, .020, .006), (.112, .070, .017, .008), (.120, .050, .009, .006)]
    o = []
    for y, w, h, z in spline(prof, 26):
        a = np.linspace(0, 2 * np.pi, 32, endpoint=False); x = np.cos(a) * w; zz = np.where(np.sin(a) > 0, np.sin(a) * h * .55, np.sin(a) * h * 1.25) - (np.abs(x) / .072) ** 2 * .010 - np.exp(-(x / .009) ** 2) * (np.sin(a) > 0) * .006 * np.clip((y + .13) / .05, 0, 1); o.append(np.stack([x, np.full(32, y), zz + z - .008], 1) + sad)
    P.grid(o, 'saddle', 'frame', caps=(True, True))
    # Cockpit: one-piece aero bar, drops, hoods, tape, computer.
    P.steer = True
    P.tube([ht1, ht1 + ha * .012, ht1 + ha * .026], [(.021, .026), (.019, .025), (.019, .025)], 'carbon', 'frame', seg=24); P.tube(spline([ht1 + ha * .030, ht1 * .5 + bar * .5 + ha * .012, bar], 8), [(.019, .015), (.016, .014), (.021, .012)] [0:0] or [(.019 + .002 * t, .015 - .003 * t) for t in np.linspace(0, 1, 8)], 'carbon', 'frame', seg=20, power=2.6)
    if tri:  # A flat base bar with bullhorns, arm pads, and two extensions that curve up into the hands.
        by, bz = bar[1], bar[2]
        for s in (1, -1):
            m = lambda x, y, z: V([s * x, y, z]); P.tube([m(*q) for q in spline([(0, by, bz), (.09, by, bz), (.165, by - .004, bz - .004), (.192, by - .030, bz - .010), (.198, by - .095, bz - .012), (.198, by - .165, bz + .004)], 22)], [(.0085 + .004 * t, .021 - .008 * t) for t in np.linspace(0, 1, 22)], 'carbon', 'frame', seg=18, up=(0, 0, 1)); P.tube([m(.198, by - .080, bz - .012), m(.198, by - .165, bz + .004)], .0145, 'tape', 'frame', seg=16)
            P.tube([m(*q) for q in spline([(.198, by - .168, bz - .006), (.198, by - .165, bz - .045), (.200, by - .120, bz - .068)], 10)], (.0075, .0035), 'dark', 'frame', seg=10)
            P.rod(m(.075, by + .004, bz), m(.080, by + .004, bz + .062), .010, 'dark', 'frame', 14); P.box(m(.088, by + .030, bz + .070), (.042, .052, .008), 'pad', 'frame', bevel=.5); P.tube([m(*q) for q in spline([(.074, by + .055, bz + .052), (.070, by - .10, bz + .054), (.058, by - .235, bz + .072), (.050, by - .300, bz + .118), (.048, by - .318, bz + .165)], 26)], .0110, 'carbon', 'frame', seg=16); P.tube([m(*q) for q in spline([(.055, by - .262, bz + .088), (.050, by - .300, bz + .118), (.048, by - .318, bz + .165)], 10)], .0138, 'tape', 'frame', seg=16); P.box(m(.048, by - .320, bz + .172), (.010, .010, .008), 'dark', 'frame')
        P.box(bar + V([0, -.20, .105]), (.026, .041, .0075), 'dark', 'frame'); P.box(bar + V([0, -.20, .1115]), (.0225, .036, .0018), 'screen', 'frame'); P.lathe([(0, .026), (.17, .026), (.19, .012), (.20, .010)], bar + V([0, .02, .075]), 'bottle', 'frame', seg=32, axis=(0, -1, 0), caps=(True, True)); print('TRI', by, bz)
    hood = V(FIT['hood']); hw = hood[0]; fl = K.get('flare', 0)
    for s in (() if tri else (1, -1)):
        m = lambda x, y, z: V([s * x, y, z]); by, bz = bar[1], bar[2]
        P.tube([m(0, by, bz), m(.05, by - .001, bz), m(.12, by, bz + .001), m(hw - .045, by - .002, bz + .001)], [(.012, .017), (.0085, .020), (.0085, .021), (.0095, .017)], 'carbon', 'frame', seg=18, up=(0, 0, 1))
        drop = spline([(hw - .045, by - .002, bz + .001), (hw - .016, by - .008, bz), (hw - .002, by - .032, bz - .002), (hw, by - .066, bz - .012), (hw + .004 + fl * .3, by - .082, bz - .045), (hw + .008 + fl * .7, by - .068, bz - .088), (hw + .010 + fl * .9, by - .030, bz - .118), (hw + .012 + fl, by + .030, bz - .128), (hw + .012 + fl * 1.1, by + .062, bz - .130)], 40)
        P.tube([m(*q) for q in drop], [.0135 if i > 1 else .0125 for i in range(40)], 'tape', 'frame', seg=18, uvs=(1, 60)); P.lathe([(-.001, .013), (.005, .011)], m(*drop[-1]), 'dark', 'frame', seg=18, axis=(0, 1, 0), caps=(True, True))
        hb = V([hw - .001, by - .040, bz + .004]); ho = spline([(hb[0], hb[1] + .012, hb[2] + .004), (hb[0], hb[1] - .020, hb[2] + .008), (hb[0] - .001, hb[1] - .055, hb[2] + .012), (hb[0] - .003, hb[1] - .078, hb[2] + .028), (hb[0] - .004, hb[1] - .088, hb[2] + .048)], 16)
        P.tube([m(*q) for q in ho], [(.0145 + .0015 * math.sin(3 * t), .017 + .003 * math.sin(2.6 * t) - .004 * t * t) for t in np.linspace(0, 1, 16)], 'rubber', 'frame', seg=20, power=2.3)
        lv = spline([(hw - .001, by - .112, bz + .006), (hw + .002, by - .122, bz - .030), (hw + .006, by - .112, bz - .070), (hw + .010, by - .100, bz - .104)], 14); P.tube([m(*q) for q in lv], [(.0095 - .002 * t, .0035) for t in np.linspace(0, 1, 14)], 'dark', 'frame', seg=12)
        P.box(m(hw + .002, by - .098, bz - .036), (.0085, .010, .024), 'dark', 'frame')
    if not tri: P.box(bar + V([0, -.068, .022]), (.026, .041, .0075), 'dark', 'frame'); P.box(bar + V([0, -.068, .0285]), (.0225, .036, .0018), 'screen', 'frame'); P.tube([bar + V([0, -.005, .004]), bar + V([0, -.035, .016])], (.010, .004), 'dark', 'frame')
    P.steer = False
    # Wheels: 50 mm rims, 28 mm tyres, 24 spokes, hubs, centre-lock rotors.
    for c, g, w, flange in ((front, 'wheelF', .013, (.030, .024)), (rear, 'wheelR', .0135, (.020, .032))):
        a = np.linspace(0, 2 * np.pi, 22, endpoint=False); ty = R - tr; dp = K.get('deep', (1, 1))[0 if g == 'wheelF' else 1]; disc = K.get('disc') and g == 'wheelR'; q = lambda x: ty - .012 - (x - .012) * dp
        P.lathe([(math.sin(t) * tr, ty + math.cos(t) * tr) for t in a], c, 'rubber', g, seg=160, uvs=(80, 1), close=True)
        if K.get('tan'): [P.lathe([(sd * math.sin(t) * (tr + .0002), ty + math.cos(t) * (tr + .0002)) for t in np.linspace(1.15, 2.35, 7)], c, 'tan', g, seg=160) for sd in (1, -1)]
        rm = [(.0118, ty - .004), (.0140, ty - .012), (.0145, q(.024)), (.0125, q(.040)), (.0075, q(.053)), (0, q(.058))]; rp = rm + [(-x, y) for x, y in rm[-2::-1]]; P.lathe(rp + [(-.008, ty - .001), (.008, ty - .001)], c, 'rim', g, seg=160, close=True, uvs=(6, 1))
        if dp > .4: [P.lathe([(s * .01462, q(.0262)), (s * .01466, q(.0246))], c, 'decal', g, seg=160, uvs=(6, 1)) for s in (1, -1)]
        if disc: [P.lathe([(s * .030, .018), (s * .027, .10), (s * .019, .20), (s * .0122, ty - .012)], c, 'rim', g, seg=128, uvs=(6, 1)) for s in (1, -1)]
        P.lathe([(-.045, .008), (-.040, .012), (-flange[1] - .003, .013), (-flange[1], .021), (-flange[1] + .004, .021), (-flange[1] + .008, .012), (flange[0] - .008, .012), (flange[0] - .004, .021), (flange[0], .021), (flange[0] + .003, .013), (.040, .012), (.045, .008)], c, 'dark', g, seg=40, caps=(True, True))
        for i in range(0 if disc else nsp):
            sd = 1 if i % 2 else -1; t0 = i * 2 * math.pi / nsp; t1 = t0 + (.42 if i // 2 % 2 else -.42); f = flange[0] if sd > 0 else -flange[1]
            P.tube([c + V([f - sd * .002, math.sin(t1) * .0195, math.cos(t1) * .0195]), c + V([sd * .002, math.sin(t0) * (q(.056)), math.cos(t0) * (q(.056))])], (.0004 * 2, .0013), 'dark', 'spokes' + g[-1], seg=6, up=(1, 0, 0))
        rr = .070 if g == 'wheelF' else .070; k = c + V([.036 if g == 'wheelF' else .040, 0, 0]); n = 144; rings = []
        for rad, wob in ((rr, .0022), (rr - .014, .0018)):
            t = np.linspace(0, 2 * np.pi, n, endpoint=False); q = rad + wob * np.sin(t * 12); rings.append(np.stack([np.zeros(n), np.sin(t) * q, np.cos(t) * q], 1))
        for sx in (-.0009, .0009): P.grid([rings[0] + k + V([sx, 0, 0]), rings[1] + k + V([sx, 0, 0])], 'rotor', g)
        P.grid([rings[0] + k + V([-.0009, 0, 0]), rings[0] + k + V([.0009, 0, 0])], 'rotor', g)
        for i in range(6): t = i * math.pi / 3; P.tube([k + V([0, math.sin(t) * .016, math.cos(t) * .016]), k + V([0, math.sin(t + .5) * .057, math.cos(t + .5) * .057])], (.0009, .0035), 'dark', g, seg=8)
        P.steer = g == 'wheelF'; P.box(c + V([k[0] - c[0], .062 if g == 'wheelF' else -.058, .032 if g == 'wheelF' else .030]), (.015, .016, .024), 'dark', 'frame'); P.steer = False
    # Cassette 10-33 and rear derailleur with battery.
    for i, T in enumerate((10, 11, 12, 13, 14, 15, 17, 19, 21, 24, 28, 33)):
        n = T * 6; t = np.linspace(0, 2 * np.pi, n, endpoint=False); r = T * .0127 / (2 * np.pi); q = r + .0026 * np.sin(t * T); x = -.0545 + i * .00285 + .002
        ring = lambda dx, k: np.stack([np.full(n, x + dx), np.sin(t) * k, np.cos(t) * k], 1) + rear; P.grid([ring(-.0008, np.full(n, r * .70)), ring(-.0008, q), ring(.0008, q), ring(.0008, np.full(n, r * .70))], 'metal' if i % 3 else 'chain', 'wheelR')
    cogx, cog = -.0385, 17 * .0127 / 2 / math.pi; ringT = 48; cr = ringT * .0127 / 2 / math.pi; cx = -.0455
    up, lo = rear + V([cogx, -.004, -.063]), rear + V([cogx, -.040, -.116]); dx = -.054
    P.box(rear + V([dx - .012, .006, -.018]), (.007, .013, .018), 'dark', 'frame'); P.box(rear + V([dx - .014, .014, -.050]), (.012, .017, .020), 'dark', 'frame'); P.box(rear + V([dx - .010, .036, -.036]), (.010, .010, .018), 'dark', 'frame')
    P.tube([up + V([-.010, 0, 0]), lo + V([-.010, 0, 0])], (.0016, .013), 'dark', 'frame', seg=16); P.tube([up + V([.006, 0, 0]), lo + V([.006, 0, 0])], (.0012, .010), 'dark', 'frame', seg=16)
    for c in (up, lo): P.lathe([(-.0022, .006), (-.0018, .0245), (.0018, .0245), (.0022, .006)], c, 'dark', 'frame', seg=28, caps=(True, True))
    # Cranks: ring turns about the bottom bracket. Drawn with the left pedal at the top.
    n = ringT * 6; t = np.linspace(0, 2 * np.pi, n, endpoint=False)
    for T, x, mt in ((48, cx, 'chain'), (35, cx + .0072, 'dark')):
        r = T * .0127 / 2 / math.pi; n = T * 6; t = np.linspace(0, 2 * np.pi, n, endpoint=False); q = r + .0026 * np.sin(t * T); ring = lambda dx, k: np.stack([np.full(n, x + dx), np.sin(t) * k, np.cos(t) * k], 1) + bb
        P.grid([ring(-.0015, np.full(n, r * .82)), ring(-.0011, q), ring(.0011, q), ring(.0015, np.full(n, r * .82))], mt, 'crank', close_v=True)
    for i in range(4): a = i * math.pi / 2 + .5; P.tube(spline([bb + V([cx - .004, math.sin(a) * .020, math.cos(a) * .020]), bb + V([cx - .006, math.sin(a) * .050, math.cos(a) * .050]), bb + V([cx - .002, math.sin(a) * .081, math.cos(a) * .081])], 8), [(.004, .017 - .006 * k) for k in np.linspace(0, 1, 8)], 'carbon', 'crank', seg=14)
    C = FIT['crank']
    for s in (1, -1):
        e = V([0, 0, C * s]); x0, x1 = s * .062, s * .073
        P.tube(spline([bb + V([x0, 0, -.018 * s]), bb + V([x0, 0, 0]), bb + V([x0 + s * .003, 0, C * .5 * s]), bb + V([x1, 0, C * .96 * s]), bb + V([x1, 0, C * s + .014 * s])], 20), [(.0075, .0185 - .007 * k) for k in np.linspace(0, 1, 20)], 'carbon', 'crank', seg=18, power=2.7); P.lathe([(-.047, .012), (.047, .012)], bb, 'metal', 'crank', seg=20)
        g = 'pedalL' if s > 0 else 'pedalR'; pc = bb + e + V([s * .112, 0, 0]); P.rod(bb + e + V([x1, 0, 0]), pc, .0065, 'metal', g, 12); P.box(pc + V([s * .006, 0, .001]), (.029, .036, .0065), 'carbon', g); P.box(pc + V([s * .002, .030, .004]), (.022, .012, .009), 'dark', g); P.box(pc + V([0, 0, .0085]), (.024, .022, .0012), 'metal', g)
    # Chain along its true path, one strip of links.
    def arc(c, r, a0, a1, k): return [c + V([0, math.sin(a) * r, math.cos(a) * r]) for a in np.linspace(a0, a1, k)]
    ce, rr0 = bb + V([cx, 0, 0]), rear + V([cogx, 0, 0]); path = arc(ce, cr, -.05, -math.pi + .1, 26) + arc(lo, .021, math.pi + .3, 0.4 , 8) + arc(up, .021, math.pi + .5, 2 * math.pi - .4, 8)[::1] + arc(rr0, cog, math.pi - .35, .02, 14)
    path = np.array(path); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.vstack([path, path[:1]]), axis=0), axis=1))]; L = round(d[-1] / .0127); u = np.linspace(0, d[-1], L * 1, endpoint=False); cl = np.vstack([path, path[:1]]); pts = np.stack([np.interp(u, d, cl[:, i]) for i in range(3)], 1)
    P.tube(pts, (.0030, .0038), 'chain', 'chain', seg=8, up=(1, 0, 0), close=True, uvs=(1, L), power=3)
    # Bottles, cage, rear light.
    for a, b, mt in ((ht0 * .62 + bb * .38, ht0 * .28 + bb * .72, 'bottle'),):
        ax = (a - b) / np.linalg.norm(a - b); nrm = V([0, ax[2], -ax[1]]) * 1; nrm = nrm if nrm[2] > 0 else -nrm; q = b + nrm * .070
        P.lathe([(0, .030), (.004, .0365), (.105, .0365), (.112, .034), (.120, .0365), (.160, .0355), (.172, .026), (.176, .014), (.190, .012), (.192, .008)], q, mt, 'bottle', seg=40, axis=ax, caps=(True, True)); P.lathe([(.020, .0372), (.090, .0372)], q, 'accent', 'bottle', seg=40, axis=ax); BOTTLE[:] = [q + ax * .095, q + ax * .192]
        P.tube([b + nrm * .034 - ax * .01, b + nrm * .034 + ax * .13], (.010, .003), 'carbon', 'frame')
        for h in (.03, .075): P.tube([q + ax * h + V([math.sin(t) * .0395, 0, 0]) - nrm * math.cos(t) * .0395 for t in np.linspace(-2.2, 2.2, 20)], (.0055, .0014), 'carbon', 'frame', seg=8, up=ax)
    ax = st; q = seat(.575) + V([0, .019, 0]); P.box(q + V([0, .008, 0]), (.010, .009, .020), 'dark', 'frame'); P.box(q + V([0, .016, 0]), (.008, .003, .016), 'light', 'frame')
    return P
def colors(): return {k: material(k, *v) for k, v in COL.items()}
if __name__ == '__main__':
    clear(); c = studio(samples=24, res=(1500, 760)); g = bpy.data.meshes.new('g'); g.from_pydata([(-19, -19, 0), (19, -19, 0), (19, 19, 0), (-19, 19, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.16, .16, .165), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g)); pal = dict(aero=(.02, .09, .20), climber=(.62, .62, .60), tri=(.03, .03, .035), gravel=(.10, .15, .08), steel=(.35, .02, .02))
    for i, k in enumerate(KINDS): o = bike(k).object(k, dict(colors(), paint=material('p' + k, pal[k], .22))); o.location = (0, (i % 3 - 1) * -1.75 if i < 3 else (i - 3.5) * -1.75, 1.2 if i < 3 else 0); print('BIKE', k, sum(len(p.vertices) - 2 for p in o.data.polygons))
    shot(c, (-8.5, .6, 1.5), (0, 0, 1.02), 'kinds', 58)
