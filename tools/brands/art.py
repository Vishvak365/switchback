"""Draws the sponsors of the race: seven companies that do not exist, each with an animal or a breakfast of its own.
Usage: art.py FONTS OUT.png [sheet.jpg]   FONTS holds the typefaces listed in docs/CREDITS.md (SIL Open Font License).
Everything lands on one 4096 x 4096 picture. RECT says where, and tools/blender/race_props.py reads it from rects.json."""
import sys, os, math, json, random
import skia
HERE = os.path.dirname(os.path.abspath(__file__)); FONTS = sys.argv[1]; N = 4096
def col(h, a=1.): h = h.lstrip('#'); return skia.Color(int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), int(a * 255))
def fill(h, a=1.): return skia.Paint(Color=col(h, a), AntiAlias=True)
def line(h, w, a=1.): return skia.Paint(Color=col(h, a), AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=w, StrokeCap=skia.Paint.kRound_Cap, StrokeJoin=skia.Paint.kRound_Join)
FACE = {}
def font(name, size): FACE.setdefault(name, skia.Typeface.MakeFromFile(f'{FONTS}/{name}.ttf')); return skia.Font(FACE[name], size)
def poly(pts, close=True): p = skia.Path(); p.moveTo(*pts[0]); [p.lineTo(*q) for q in pts[1:]]; close and p.close(); return p
def smooth(pts, close=True):
    """A soft curve through the points."""
    n = len(pts); p = skia.Path(); p.moveTo(*pts[0]); at = lambda i: pts[i % n] if close else pts[min(max(i, 0), n - 1)]
    for i in range(n if close else n - 1): a, b, c, d = at(i - 1), at(i), at(i + 1), at(i + 2); p.cubicTo(b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6, c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6, *c)
    close and p.close(); return p
def oval(c, x, y, rx, ry, p, turn=0.): c.save(); c.translate(x, y); c.rotate(turn); c.drawOval(skia.Rect.MakeLTRB(-rx, -ry, rx, ry), p); c.restore()
def text(c, t, face, box, ink, edge=None, ew=.0, shade=None, sd=(.0, .0), track=0., slant=0., align=0.):
    """Words fitted into box = (x, y, w, h): as large as they go. align -1 left, 0 middle, 1 right."""
    x, y, w, h = box; f = font(face, 200); f.setSkewX(slant); gl = f.textToGlyphs(t); W = f.getWidths(gl); path = skia.Path(); at = 0.
    for g, a in zip(gl, W):
        p = f.getPath(g)
        if p is not None: p.offset(at, 0); path.addPath(p)
        at += a + track * 200
    b = path.computeTightBounds(); s = min(w / b.width(), h / b.height()); m = skia.Matrix(); m.setScale(s, s); m.preTranslate(-b.left(), -b.top()); path.transform(m); path.offset(x + (w - b.width() * s) * (align + 1) / 2, y + (h - b.height() * s) / 2); hh = b.height() * s
    if shade: q = skia.Path(path); q.offset(sd[0] * hh, sd[1] * hh); edge and c.drawPath(q, line(shade, ew * hh)); c.drawPath(q, fill(shade))
    if edge: c.drawPath(path, line(edge, ew * hh))
    c.drawPath(path, ink if isinstance(ink, skia.Paint) else fill(ink)); return path.computeTightBounds()
def grad(a, b, y0, y1): return skia.Paint(AntiAlias=True, Shader=skia.GradientShader.MakeLinear([(0, y0), (0, y1)], [col(a), col(b)]))
def rays(c, x, y, r, n, p, turn=0.):
    for i in range(n): a = 2 * math.pi * i / n + turn; d = math.pi / n / 1; c.drawPath(poly([(x, y), (x + math.cos(a) * r, y + math.sin(a) * r), (x + math.cos(a + d) * r, y + math.sin(a + d) * r)]), p)
BOLT = [(.10, -1), (-.62, .12), (-.12, .12), (-.34, 1), (.62, -.24), (.10, -.24), (.46, -1)]
# Mascots live in a square from -1 to 1.
def gorge(c):
    c.save(); clip = skia.Path(); clip.addCircle(0, 0, .92); c.clipPath(clip, doAntiAlias=True); c.drawPaint(grad('#F7B733', '#E8552D', -.9, .3)); oval(c, .10, -.18, .34, .34, fill('#FFF1C9'))
    c.drawPath(smooth([(-1.2, .30), (-.80, -.10), (-.52, -.16), (-.30, .02), (.05, .10), (.4, .0), (.7, -.22), (1.2, -.05), (1.2, 1.2), (-1.2, 1.2)]), fill('#2B4C3F')); c.drawPath(smooth([(-1.2, .55), (-.6, .25), (-.1, .40), (.3, .32), (.8, .22), (1.3, .5), (1.2, 1.3), (-1.2, 1.3)]), fill('#16302A'))
    c.drawPath(smooth([(.10, .38), (.44, .44), (.50, .54), (.05, .62), (-.44, .72), (-.40, .92), (.1, 1.2), (.75, 1.2), (.20, .90), (.28, .78), (.78, .66), (.80, .46), (.45, .36)]), fill('#BFE3E8')); c.restore(); oval(c, 0, 0, .92, .92, line('#FFF6E5', .07))
def cicada(c):
    for s in (-1, 1):  # Wings that are nearly wheels.
        c.save(); c.scale(s, 1); c.translate(.50, .22); c.rotate(-24); w = smooth([(-.40, -.52), (-.02, -.66), (.34, -.34), (.40, .16), (.22, .64), (-.06, .74), (-.28, .30)]); c.drawPath(w, grad('#F9D976', '#C98A1B', -.7, .8)); c.save(); c.clipPath(w, doAntiAlias=True)
        for r in (.22, .38, .54, .70, .86, 1.02, 1.18): oval(c, -.34, -.44, r, r, line('#3A2508', .022))
        for a in range(10, 130, 17): t = math.radians(a); c.drawLine(-.34, -.44, -.34 + 1.6 * math.cos(t), -.44 + 1.6 * math.sin(t), line('#3A2508', .018))
        c.restore(); c.drawPath(w, line('#3A2508', .045)); c.restore()
    c.drawPath(smooth([(-.24, -.10), (.24, -.10), (.26, .30), (.14, .72), (0, .92), (-.14, .72), (-.26, .30)]), fill('#17231B'))
    for i in range(6): y = .12 + i * .115; w = .235 - .028 * i; c.drawPath(smooth([(-w, y), (0, y + .045), (w, y)], False), line('#54D17A', .03))
    c.drawPath(smooth([(-.32, -.46), (0, -.56), (.32, -.46), (.34, -.12), (0, .0), (-.34, -.12)]), fill('#22352A')); c.drawPath(smooth([(-.16, -.38), (0, -.20), (.16, -.38)], False), line('#54D17A', .04)); c.drawPath(smooth([(-.22, -.22), (0, -.08), (.22, -.22)], False), line('#54D17A', .03))
    c.drawPath(smooth([(-.34, -.62), (0, -.74), (.34, -.62), (.26, -.46), (0, -.42), (-.26, -.46)]), fill('#17231B'))
    for s in (-1, 1): oval(c, s * .35, -.62, .135, .135, fill('#17231B')); oval(c, s * .35, -.62, .108, .108, fill('#F0452E')); oval(c, s * .35 - .03, -.66, .032, .032, fill('#FFE3D6')); c.drawLine(s * .10, -.72, s * .20, -.92, line('#17231B', .025))
def pickle(c):
    b = [(-.10, -.86), (-.42, .02), (.18, -.10), (-.16, .84)]; p = smooth(b, False); p = poly(b, False)
    c.save(); c.scale(1.0, 1.0); c.rotate(8); c.drawPath(poly([(x * 1.55, y * 1.06) for x, y in BOLT]), line('#FFE94A', .16)); c.drawPath(poly([(x * 1.55, y * 1.06) for x, y in BOLT]), fill('#FFE94A')); c.restore()
    for w, h in ((.60, '#123B16'), (.50, '#3E9B2F')): c.drawPath(p, line(h, w))
    q = skia.Path(p); q.offset(-.08, -.05); c.drawPath(q, line('#7CCB3F', .16)); q.offset(-.035, -.03); c.drawPath(q, line('#C6F06B', .035)); rng = random.Random(3)
    for a, z in zip(b[:-1], b[1:]):
        for k in range(5): u = (k + .5) / 5; x, y = a[0] + (z[0] - a[0]) * u + rng.uniform(-.17, .17), a[1] + (z[1] - a[1]) * u + rng.uniform(-.05, .05); oval(c, x, y, .026, .026, fill('#1F6B22'))
    for x, y in ((-.36, -.12), (-.10, -.16)): oval(c, x, y, .125, .145, fill('#FFFFFF')); oval(c, x, y, .125, .145, line('#123B16', .03)); oval(c, x + .03, y + .03, .05, .06, fill('#123B16'))
    c.drawLine(-.53, -.34, -.27, -.25, line('#123B16', .055)); c.drawLine(.06, -.38, -.18, -.28, line('#123B16', .055)); m = smooth([(-.44, .09), (-.18, .06), (.08, .03), (.02, .17), (-.18, .21), (-.36, .19)]); c.drawPath(m, fill('#FFFFFF')); c.drawPath(m, line('#123B16', .03)); [c.drawLine(x, .055, x + .01, .20, line('#123B16', .018)) for x in (-.32, -.22, -.12, -.03)]
def otter(c):
    """Cryptobranchus alleganiensis, two feet of salamander. Along the Tennessee they do call it a snot otter."""
    n = 90; P = [(-.92 + 1.42 * u, .30 * math.sin(u * 6.6 + 2.6) + .30 - .42 * u) for u in (i / (n - 1) for i in range(n))]; R = [.035 + .19 * math.sin(min(u / .80, 1) * math.pi / 2) ** 1.2 - .05 * max(u - .8, 0) / .2 for u in (i / (n - 1) for i in range(n))]
    def body(g, p): [oval(c, x, y, r + g, r + g, p) for (x, y), r in zip(P, R)]
    legs = [(P[36], 1, 100), (P[40], -1, -70), (P[72], 1, 80), (P[70], -1, -100)]
    for o, h in ((.045, '#241208'), (0, '#8A5A2B')):
        for (x, y), s, a in legs:
            t = math.radians(a); e = (x + math.cos(t) * .38, y + math.sin(t) * .34); c.drawLine(x, y, *e, line(h, .13 + 2 * o)); [c.drawLine(*e, e[0] + math.cos(t + d) * .12, e[1] + math.sin(t + d) * .12, line(h, .05 + 2 * o)) for d in (-.8, -.25, .3, .85)]
        body(o, fill(h))
    [oval(c, x, y - r * .30, r * .50, r * .30, fill('#B37B3C')) for (x, y), r in list(zip(P, R))[14:78]]; rng = random.Random(8)
    for i in range(12, 74, 5): x, y = P[i]; oval(c, x + rng.uniform(-.4, .4) * R[i], y + rng.uniform(-.55, .55) * R[i], .042, .030, fill('#4A2A10'), rng.uniform(0, 90))
    h = smooth([(.34, -.34), (.56, -.44), (.82, -.32), (.95, -.10), (.86, .10), (.60, .17), (.36, .08), (.28, -.12)]); c.drawPath(h, line('#241208', .09)); c.drawPath(h, fill('#9B6732')); c.drawPath(smooth([(.40, -.27), (.58, -.36), (.78, -.27), (.80, -.20), (.58, -.26)]), fill('#C08A47'))
    c.drawPath(smooth([(.42, .01), (.60, .085), (.78, .045), (.91, -.07)], False), line('#241208', .04)); c.drawPath(smooth([(.33, -.20), (.48, -.17), (.66, -.15), (.90, -.14)], False), line('#111820', .055))
    for x, y in ((.52, -.17), (.76, -.17)): oval(c, x, y, .125, .098, fill('#111820')); oval(c, x, y, .095, .070, fill('#4FE3E0')); oval(c, x - .03, y - .025, .030, .018, fill('#FFFFFF'))
    [oval(c, x, y, r, r, line('#DFFBF6', .022)) for x, y, r in ((.98, -.46, .06), (.86, -.62, .04), (1.0, -.72, .03))]
def biscuit(c):
    for x, y, s, a in ((-.40, .52, .36, 8), (.34, .56, .40, -6), (-.02, .62, .30, 4)):
        c.save(); c.translate(x, y); c.rotate(a); c.scale(s, s); b = poly(BOLT); c.drawPath(b, line('#4A2208', .26)); c.drawPath(b, fill('#FFD83D')); c.restore()
    top = smooth([(-.82, .16), (-.90, -.10), (-.70, -.30), (-.62, -.56), (-.32, -.62), (-.10, -.80), (.20, -.70), (.44, -.68), (.62, -.44), (.84, -.30), (.90, -.04), (.80, .16), (.40, .24), (0, .20), (-.40, .25)]); c.drawPath(top, line('#4A2208', .12)); c.drawPath(top, grad('#E9A23B', '#F8DDA0', -.75, .10)); c.save(); c.clipPath(top, doAntiAlias=True)
    c.drawPath(smooth([(-1, .02), (-.5, .08), (0, .0), (.5, .07), (1, -.01), (1, .5), (-1, .5)]), fill('#FBE9C0')); [c.drawPath(smooth([(-.9, y), (-.45, y + .05), (0, y - .02), (.45, y + .05), (.9, y)], False), line('#D99A43', .028)) for y in (.02, .11)]; oval(c, -.36, -.46, .20, .07, fill('#F7C873'), -18); c.restore()
    p = smooth([(-.26, -.78), (.30, -.80), (.36, -.60), (.30, -.44), (.22, -.54), (.10, -.34), (.0, -.52), (-.14, -.46), (-.30, -.58)]); c.drawPath(p, line('#4A2208', .05)); c.drawPath(p, fill('#FFE56B')); oval(c, -.06, -.70, .14, .03, fill('#FFF6BF'))
    for s in (-1, 1): oval(c, s * .24, -.14, .062, .085, fill('#4A2208')); oval(c, s * .24 - .018, -.17, .02, .026, fill('#FFFFFF')); c.drawLine(s * .40, -.33, s * .13, -.24, line('#4A2208', .06))
    c.drawPath(smooth([(-.13, .04), (0, -.02), (.13, .04)], False), line('#4A2208', .045))
def mule(c):
    for w, h in ((.36, '#17120E'), (.27, '#3A332D')): c.drawOval(skia.Rect.MakeLTRB(-.66, .22, .66, .86), line(h, w))
    for i in range(26): a = 2 * math.pi * i / 26; x, y = .66 * math.cos(a), .54 + .32 * math.sin(a); c.drawLine(x * .90, .54 + (y - .54) * .84, x * 1.12, .54 + (y - .54) * 1.24, line('#17120E', .03))
    for s in (-1, 1): e = smooth([(s * .16, -.52), (s * .22, -.86), (s * .42, -1.0), (s * .52, -.82), (s * .44, -.52), (s * .30, -.40)]); c.drawPath(e, line('#241509', .08)); c.drawPath(e, fill('#7B5333')); c.drawPath(smooth([(s * .26, -.54), (s * .32, -.80), (s * .41, -.88), (s * .43, -.74), (s * .36, -.52)]), fill('#D9A98A'))
    h = smooth([(-.30, -.52), (0, -.62), (.30, -.52), (.38, -.24), (.28, .10), (.32, .42), (.22, .66), (0, .72), (-.22, .66), (-.32, .42), (-.28, .10), (-.38, -.24)]); c.drawPath(h, line('#241509', .09)); c.drawPath(h, fill('#8C6040')); m = smooth([(-.25, .22), (0, .14), (.25, .22), (.30, .46), (.19, .65), (0, .69), (-.19, .65), (-.30, .46)]); c.drawPath(m, fill('#E3CDB0'))
    c.drawPath(poly([(-.15, -.62), (-.10, -.36), (-.03, -.50), (.03, -.32), (.08, -.50), (.15, -.40), (.16, -.62), (0, -.72)]), fill('#241509'))
    for s in (-1, 1): oval(c, s * .22, -.16, .10, .10, fill('#FFFFFF')); oval(c, s * .20, -.13, .05, .055, fill('#241509')); c.drawPath(smooth([(s * .10, -.17), (s * .16, -.28), (s * .30, -.27), (s * .34, -.15), (s * .22, -.155)]), fill('#5E3D24')); c.drawLine(s * .11, -.165, s * .34, -.155, line('#241509', .035)); oval(c, s * .12, .34, .045, .062, fill('#4A3020'), s * 14)
    c.drawLine(-.17, .56, .17, .54, line('#4A3020', .04)); c.drawPath(smooth([(.10, .55), (.34, .62), (.56, .54)], False), line('#C9A227', .035)); [oval(c, .56 + dx, .54 + dy, .05, .022, fill('#E8C547'), a) for dx, dy, a in ((.03, -.03, -30), (.05, .02, 10), (-.02, -.05, -70))]
def terrapin(c):
    for x in (-.52, .26): f = smooth([(x, .46), (x + .26, .46), (x + .30, .78), (x + .02, .82), (x - .06, .70)]); c.drawPath(f, line('#10231A', .07)); c.drawPath(f, fill('#5E8F4E'))
    n = smooth([(.40, .30), (.62, .10), (.72, -.10), (.92, -.12), (1.0, .08), (.96, .26), (.80, .36), (.64, .52), (.44, .56)]); c.drawPath(n, line('#10231A', .08)); c.drawPath(n, fill('#6FA35B')); [c.drawPath(smooth(q, False), line('#F2C230', .03)) for q in ([(.55, .46), (.70, .30), (.80, .14)], [(.50, .36), (.64, .20), (.72, .06)])]
    s = smooth([(-1.0, .36), (-.86, .10), (-.62, -.34), (-.18, -.62), (.26, -.52), (.54, -.18), (.62, .20), (.58, .44), (.1, .50), (-.5, .50)]); c.drawPath(s, line('#10231A', .09)); c.drawPath(s, grad('#FF8A2B', '#D4490F', -.6, .5)); c.save(); c.clipPath(s, doAntiAlias=True)
    for q in ([(-.30, -.38), (.04, -.44), (.24, -.16), (.06, .10), (-.30, .08), (-.46, -.14)],): c.drawPath(poly(q), fill('#FFB04D')); c.drawPath(poly(q), line('#7A2606', .045))
    for a, b in (((-.30, -.38), (-.38, -.70)), ((.04, -.44), (.14, -.72)), ((.24, -.16), (.62, -.24)), ((.06, .10), (.20, .36)), ((-.30, .08), (-.36, .36)), ((-.46, -.14), (-.90, -.06))): c.drawLine(*a, *b, line('#7A2606', .045))
    c.drawPath(smooth([(-1.1, .30), (-.3, .36), (.2, .36), (.7, .26), (.7, .6), (-1.1, .6)]), fill('#F6E7C8')); c.drawPath(smooth([(-1.1, .30), (-.3, .36), (.2, .36), (.7, .26)], False), line('#7A2606', .045)); c.restore()
    oval(c, .82, .03, .075, .075, fill('#FFFFFF')); oval(c, .85, .05, .034, .034, fill('#10231A')); c.drawLine(.70, -.11, .92, -.02, line('#10231A', .06)); c.drawPath(smooth([(.80, .25), (.88, .18), (.97, .20)], False), line('#10231A', .04)); c.drawPath(smooth([(-.52, -.44), (-.24, -.58), (.02, -.58)], False), line('#FFE2B8', .035))
def possum(c):
    c.drawPath(smooth([(-.62, .34), (-.86, .30), (-1.0, .08), (-.90, -.14), (-.72, -.10), (-.74, .04), (-.84, .02)], False), line('#2A1A33', .13)); c.drawPath(smooth([(-.62, .34), (-.86, .30), (-1.0, .08), (-.90, -.14), (-.72, -.10), (-.74, .04), (-.84, .02)], False), line('#F29BB4', .075))
    for x, a in ((-.46, -12), (-.20, 4), (.12, -6), (.32, 12)):
        c.save(); c.translate(x, .08); c.rotate(a); c.drawLine(0, 0, 0, -.42, line('#2A1A33', .19)); c.drawLine(0, 0, 0, -.42, line('#6E6679', .12)); [c.drawLine(0, -.42, d, -.56, line('#2A1A33', .085)) for d in (-.08, 0, .08)]; [c.drawLine(0, -.42, d, -.56, line('#F29BB4', .045)) for d in (-.08, 0, .08)]; c.restore()
    b = smooth([(-.72, .30), (-.60, .06), (-.20, -.06), (.22, -.04), (.46, .14), (.44, .42), (.10, .56), (-.40, .56)]); c.drawPath(b, line('#2A1A33', .08)); c.drawPath(b, fill('#8B8496')); c.drawPath(smooth([(-.52, .16), (-.18, .02), (.20, .04), (.36, .16), (.10, .26), (-.30, .28)]), fill('#CFC9D6'))
    for x, y in ((.40, -.10), (.70, -.14)): oval(c, x, y, .135, .135, fill('#2A1A33')); oval(c, x, y, .075, .075, fill('#F29BB4'))
    f = smooth([(.34, .12), (.44, -.08), (.62, -.12), (.80, .0), (.88, .20), (1.0, .42), (.92, .50), (.70, .46), (.46, .38)]); c.drawPath(f, line('#2A1A33', .08)); c.drawPath(f, fill('#FFFFFF')); oval(c, .98, .45, .055, .05, fill('#F0668F'))
    for x, y in ((.54, .10), (.74, .10)): [c.drawLine(x - .055, y - .055 * s, x + .055, y + .055 * s, line('#2A1A33', .04)) for s in (-1, 1)]
    t = smooth([(.70, .44), (.82, .46), (.84, .62), (.76, .70), (.68, .60)]); c.drawPath(t, line('#2A1A33', .05)); c.drawPath(t, fill('#F0668F'))
    c.drawPath(poly([(-.16, .02), (-.06, .02), (.02, .24), (-.06, .28)]), fill('#46D9C8')); c.drawPath(poly([(.10, .02), (.20, .02), (.02, .28), (-.04, .22)]), fill('#2BB3A4')); oval(c, 0, .33, .125, .125, fill('#2A1A33')); oval(c, 0, .33, .10, .10, fill('#FFC93C')); text(c, '1', 'Anton-Regular', (-.03, .27, .06, .12), '#8A5A00')
def put(c, m, x, y, s): c.save(); c.translate(x, y); c.scale(s, s); m(c); c.restore()
B = dict(
    gorge=dict(m=gorge, face='Anton-Regular', name='RIVER GORGE HALF', sub='CHATTANOOGA', joke=['SWIM.', 'BIKE.', 'REGRET.', 'REPEAT.'], ground=('#101B24', '#0A1118'), ink='#FFF6E5', accent='#F7A531', dark='#05090D', short='GORGE HALF'),
    cicada=dict(m=cicada, face='Monoton-Regular', plain='Anton-Regular', name='CICADA', sub='WHEELWORKS', joke=["YOU'LL HEAR", 'US COMING'], ground=('#173A2C', '#0C2018'), ink='#FFD86B', accent='#54D17A', dark='#07140E'),
    pickle=dict(m=pickle, face='Bangers-Regular', name='PICKLE LIGHTNING', sub='BRINE FOR THE BRAVE', joke=['CRAMPS HATE', 'THIS STUFF'], ground=('#6A2BD9', '#3C1191'), ink='#D6FF3F', accent='#FFE94A', dark='#1E0750', slant=-.08),
    otter=dict(m=otter, face='Chango-Regular', plain='LilitaOne-Regular', name='SNOT OTTER', sub='WETSUITS', joke=['SLIPPERY SINCE', 'THE ICE AGE'], ground=('#12B5B0', '#0A7F88'), ink='#FFF3DC', accent='#FFD166', dark='#083A42'),
    biscuit=dict(m=biscuit, face='Shrikhand-Regular', name='Thunder Biscuit', sub='ENERGY, WITH LAYERS', joke=['Butter is', 'a strategy'], ground=('#D7352B', '#A81D1D'), ink='#FFF0C9', accent='#FFD83D', dark='#4A0D0A'),
    mule=dict(m=mule, face='Rye-Regular', name='STUBBORN MULE', sub='TIRE CO.', joke=['REFUSES', 'TO GO FLAT'], ground=('#F1B92E', '#DD9A12'), ink='#2A1608', accent='#A33A12', dark='#FBE3A0'),
    terrapin=dict(m=terrapin, face='LilitaOne-Regular', name='GRUMPY TERRAPIN', sub='HELMETS', joke=['HARD HEAD.', 'HARDER HAT.'], ground=('#F6E7C8', '#E9D2A4'), ink='#1F5A3A', accent='#D4490F', dark='#FFFFFF'),
    possum=dict(m=possum, face='TitanOne-Regular', name='POSSUM', sub='RECOVERY CO.', joke=['PLAY DEAD', 'TOMORROW'], ground=('#3B2A6B', '#221545'), ink='#FFFFFF', accent='#FF8FB1', dark='#130A2B'))
BOARDS = [('otter', ['THE SWIM IS OVER.', 'YOU CAN STOP', 'SQUEAKING NOW.']), ('cicada', ['THAT HUM', 'BEHIND YOU?', "THAT'S A CUSTOMER."]), ('mule', ['THE HILL', 'STARTED IT.']), ('pickle', ['TASTES', 'LIKE A DARE.']), ('biscuit', ['You could be', 'eating a biscuit', 'right now.']), ('terrapin', ['WE ARE NOT ANGRY.', 'THIS IS JUST', 'OUR FACE.']), ('possum', ['13.1 MILES', 'TO GO. THEN', 'PLAY DEAD.']), ('gorge', ['BARRY SAID', 'IT WAS FLAT.'])]
def ground(c, b, w, h, seed=0):
    c.drawPaint(grad(*b['ground'], 0, h)); k = b['m']
    if k is pickle: rays(c, w * .16, h * .5, w * 1.2, 22, fill('#8A4BFF', .35))
    elif k is biscuit: rays(c, w * .16, h * .5, w * 1.2, 18, fill('#FF6A4A', .28))
    elif k is cicada: [oval(c, w * .16, h * .5, r * h, r * h, line('#54D17A', h * .012, .22)) for r in (.55, .75, .95, 1.15, 1.35, 1.55, 1.75, 1.95, 2.15, 2.4, 2.65, 2.9)]
    elif k is otter:
        for j in range(4): y = h * (.66 + .11 * j); c.drawPath(smooth([(x * w / 14, y + h * .022 * (1 if x % 2 else -1)) for x in range(-1, 17)], False), line('#BFF5EE', h * .016, .28))
    elif k is mule: [c.drawPath(poly([(x, h), (x + h * .10, h), (x + h * .10 + h * .08, h * .95), (x + h * .08, h * .95)]), fill('#A33A12', .85)) for x in [i * h * .22 - h * .2 for i in range(int(w / h / .22) + 3)]]
    elif k is terrapin:
        r = h * .17
        for i in range(-1, int(w / r / 1.5) + 2):
            for j in range(-1, 5): x, y = i * r * 1.5, j * r * 1.732 + (i % 2) * r * .866; c.drawPath(poly([(x + r * .94 * math.cos(a * math.pi / 3), y + r * .94 * math.sin(a * math.pi / 3)) for a in range(6)]), line('#C9A766', h * .010, .35))
    elif k is possum: rng = random.Random(seed + 5); [oval(c, rng.uniform(0, w), rng.uniform(0, h), q, q, fill('#FFFFFF', .55)) for q in [rng.uniform(.004, .010) * h for _ in range(int(40 * w / h))]]
    else: [c.drawPath(smooth([(x * w / 8, h * (.74 + .10 * j) - h * .10 * math.sin(x * 1.3 + j * 1.7)) for x in range(-1, 10)] + [(w * 1.2, h * 1.3), (-w * .2, h * 1.3)]), fill('#F7A531', .07)) for j in range(3)]
def words(c, b, t, box, face=None, **k): f = face or b['face']; heavy = f not in ('Monoton-Regular', 'Rye-Regular'); return text(c, t, f, box, b['ink'], edge=b['dark'] if heavy else None, ew=.10 if heavy else 0, shade=b['dark'] if heavy else None, sd=(.045, .06), slant=b.get('slant', 0), **k)
def split(n): a = n.split(); return [n] if len(a) == 1 else [' '.join(a[:-1]), a[-1]] if len(a) > 2 else a
def banner(c, b, w, h):
    """The name, as it hangs on a barrier."""
    ground(c, b, w, h); put(c, b['m'], w * .165, h * .5, h * .44); x, W = w * .325, w * .65; L = split(b['name'])
    if len(L) == 1: words(c, b, L[0], (x, h * .13, W, h * .50), align=0); words(c, b, b['sub'], (x, h * .72, W, h * .145), 'Anton-Regular', track=.10)
    else: words(c, b, L[0], (x, h * .075, W, h * .36)); words(c, b, L[1], (x, h * .475, W, h * .32)); text(c, b['sub'], 'Anton-Regular', (x, h * .855, W, h * .080), b['accent'], track=.14)
def joke(c, b, w, h, lines=None, board=False):
    ground(c, b, w, h, 1); L = lines or b['joke']; f = b.get('plain', b['face']); s = -1 if not board else 1; mx = w * (.835 if not board else .195); x, W = (w * .035, w * .62) if not board else (w * .41, w * .56); put(c, b['m'], mx, h * (.5 if not board else .44), h * .42 if not board else h * .37); n = len(L)
    if n > 2 and not board: L = [L[0] + ' ' + L[1], L[2] + ' ' + L[3]]; n = 2
    if not board: [words(c, b, t, (x, h * (.10 + .42 * i), W, h * .36), f) for i, t in enumerate(L)]
    else: [words(c, b, t, (x, h * (.07 + .63 / n * i), W, h * .63 / n * .84), f) for i, t in enumerate(L)]; text(c, b['name'], b['face'], (x, h * .77, W, h * .13), b['accent'])
def flag(c, b, w, h):
    """Read from the bottom to the top, with the animal upright at the head."""
    c.drawPaint(grad(*b['ground'], 0, h)); k = b['m']; c.save(); c.clipRect(skia.Rect.MakeWH(w, h)); [c.drawPath(poly([(0, y), (w, y - w * .5), (w, y - w * .5 + w * .16), (0, y + w * .16)]), fill(b['accent'], .20)) for y in range(int(w * .4), int(h * 1.2), int(w * .5))]; c.restore()
    put(c, k, w * .5, w * .62, w * .43); c.save(); c.translate(0, h); c.rotate(-90); words(c, b, b.get('short', b['name']), (h * .05, w * .16, h * .69, w * .62)); c.restore()
def strip(c, b, w, h): ground(c, b, w, h); put(c, b['m'], h * .62, h * .5, h * .44); put(c, b['m'], w - h * .62, h * .5, h * .44); words(c, b, b['name'], (h * 1.3, h * .18, w - h * 2.6, h * .62))
def service(c, w, h): c.drawPaint(fill('#141414')); text(c, 'BIKE SERVICE', 'Anton-Regular', (h, h * .2, w - 2 * h, h * .6), '#FFFFFF', track=.08)
def archway(c, w, h):
    c.drawPaint(grad('#E8552D', '#C93A1C', 0, h)); text(c, 'RIVER GORGE HALF', 'Anton-Regular', (w * .16, h * .16, w * .68, h * .68), '#FFF6E5', track=.04); [put(c, gorge, x, h * .5, h * .42) for x in (w * .075, w * .925)]
def john(c, w, h): c.drawPaint(fill('#F6E7C8')); text(c, 'OCCUPIED & SONS', 'AbrilFatface-Regular', (w * .05, h * .12, w * .90, h * .46), '#17375E'); text(c, 'ESTABLISHED JUST IN TIME', 'Anton-Regular', (w * .08, h * .68, w * .84, h * .17), '#A33A12', track=.06)
ORDER = ['gorge', 'cicada', 'pickle', 'otter', 'biscuit', 'mule', 'terrapin', 'possum']; RECT = {}; JOBS = []
def job(name, x, y, w, h, f): RECT[name] = [x, y, w, h]; JOBS.append((x, y, w, h, f))
for i, k in enumerate(ORDER): job(f'logo_{k}', i % 4 * 1024, i // 4 * 372, 1024, 372, lambda c, w, h, b=B[k]: banner(c, b, w, h)); job(f'joke_{k}', i % 4 * 1024, 744 + i // 4 * 372, 1024, 372, lambda c, w, h, b=B[k]: joke(c, b, w, h)); job(f'flag_{k}', i * 320, 1488, 320, 1600, lambda c, w, h, b=B[k]: flag(c, b, w, h)); job(f'strip_{k}', 2560, 1488 + i * 152, 1536, 152, lambda c, w, h, b=B[k]: strip(c, b, w, h))
for i, (k, l) in enumerate(BOARDS): job(f'board_{k}', i % 4 * 1024, 3088 + i // 4 * 504, 1024, 504, lambda c, w, h, b=B[k], l=l: joke(c, b, w, h, l, True))
job('arch', 2560, 2704, 1536, 178, lambda c, w, h: archway(c, w, h)); job('john', 2560, 2882, 760, 206, lambda c, w, h: john(c, w, h)); job('service', 3320, 2882, 776, 78, lambda c, w, h: service(c, w, h))
def paint(size):
    s = skia.Surface(size, size); c = s.getCanvas(); c.drawPaint(fill('#141414')); c.scale(size / N, size / N)
    for x, y, w, h, f in JOBS: c.save(); c.clipRect(skia.Rect.MakeXYWH(x, y, w, h)); c.translate(x, y); f(c, w, h); c.restore()
    return s.makeImageSnapshot()
if __name__ == '__main__':
    paint(N).save(sys.argv[2], skia.kPNG); json.dump({k: [v / N for v in r] for k, r in RECT.items()}, open(f'{HERE}/rects.json', 'w'), indent=0); print(len(RECT), 'pieces')
