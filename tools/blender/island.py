"""The island as a miniature, seen from straight above. Writes the coloured map and the same map uncharted.
Spots and their landscapes are read from Roads.swift, so a new road finds its own country."""
import sys, os, re; sys.path.insert(0, os.path.dirname(__file__))
from lib import *; import random
from mathutils import noise
src = open(ROOT + '/Kit/Sources/RideCore/Roads.swift').read(); biome = dict(re.findall(r'"([a-z-]+)", (?:name: )?"[^"]+", (?:blurb: "[^"]*", biome: )?\.(\w+)', src))
SP = [(m[0], float(m[1]), float(m[2]), float(m[3]), biome[m[0]]) for m in re.findall(r'\.init\(id: "([a-z-]+)", x: ([\d.]+), y: ([\d.]+), width: ([\d.]+)', src)]
A = 4 / 3; NX, NY = 1600, 1200; X, Y = np.meshgrid((np.arange(NX) + .5) / NX, (np.arange(NY) + .5) / NY)
def fbm(x, y, f, oct=6, seed=0, ridge=False):
    """Value noise on a grid, quick enough for two million points."""
    out = np.zeros_like(x); a = 1.; tot = 0
    for o in range(oct):
        r = np.random.default_rng(seed * 31 + o); G = r.random((67, 67)); u, v = x * f * A % 66, y * f % 66; i, j = u.astype(int), v.astype(int); s, t = u - i, v - j; s, t = s * s * (3 - 2 * s), t * t * (3 - 2 * t); q = (G[j, i] * (1 - s) + G[j, i + 1] * s) * (1 - t) + (G[j + 1, i] * (1 - s) + G[j + 1, i + 1] * s) * t; q = 1 - abs(q * 2 - 1) if ridge else q; out += a * (q * q if ridge else q); tot += a; a *= .5; f *= 2.03
    return out / tot
dx, dy = (fbm(X, Y, 5, 4, 1) - .5) * .13, (fbm(X, Y, 5, 4, 2) - .5) * .13; XX, YY = X + dx, Y + dy
HB = dict(alpine=.105, winter=.100, fjord=.085, highland=.050, forest=.024, autumn=.032, farmland=.007, coast=.016, desert=.036, volcanic=.012, blossom=.022)
COL = dict(alpine=(.20, .27, .09), winter=(.82, .87, .93), fjord=(.15, .25, .09), highland=(.29, .23, .17), forest=(.055, .125, .035), autumn=(.40, .17, .035), farmland=(.36, .37, .11), coast=(.33, .36, .15), desert=(.62, .27, .11), volcanic=(.060, .056, .060), blossom=(.34, .37, .15))
W = {}; land = np.full(X.shape, -9.)
for n, x, y, w, b in SP:
    d2 = ((XX - x) ** 2 * A * A + (YY - y) ** 2); W[b] = W.get(b, 0) + np.exp(-d2 / (.055 + w * .35) ** 2); land = np.maximum(land, 1.05 - np.sqrt(d2) / (.098 + w * .62))
for x0, y0, x1, y1, r in ((.25, .34, .20, .52, .09), (.32, .20, .55, .20, .11), (.35, .55, .60, .55, .19), (.42, .35, .66, .42, .15), (.40, .72, .72, .72, .14), (.66, .45, .82, .55, .11), (.75, .72, .86, .86, .085), (.80, .5, .78, .75, .09), (.22, .66, .42, .74, .09)):  # Land between the roads.
    t = np.clip(((XX - x0) * (x1 - x0) + (YY - y0) * (y1 - y0)) / ((x1 - x0) ** 2 + (y1 - y0) ** 2), 0, 1); land = np.maximum(land, 1.05 - np.hypot((XX - x0 - t * (x1 - x0)) * A, YY - y0 - t * (y1 - y0)) / r)
land += (fbm(X, Y, 14, 6, 3) - .5) * 1.0; land = np.minimum(land, (np.minimum(np.minimum(Y, 1 - Y), np.minimum(X, 1 - X) * A) - .052 + (fbm(X, Y, 11, 5, 11) - .5) * .085) / .05)  # Sea all round.
def channel(p, w):
    """A fjord or a river mouth cut into the coast."""
    global land
    for (x0, y0), (x1, y1) in zip(p, p[1:]): t = np.clip(((XX - x0) * (x1 - x0) + (YY - y0) * (y1 - y0)) / ((x1 - x0) ** 2 + (y1 - y0) ** 2), 0, 1); d = np.hypot((XX - x0 - t * (x1 - x0)) * A, YY - y0 - t * (y1 - y0)); land = np.minimum(land, (d - w) / .022)
channel([(.12, .30), (.21, .315), (.27, .335), (.31, .315)], .010); channel([(.20, .10), (.265, .175), (.285, .215)], .009); channel([(.08, .42), (.16, .425), (.21, .44)], .008); channel([(.47, .98), (.475, .90)], .012)
T = sum(W.values()) + 1e-9; tot = {b: w / T for b, w in W.items()}; m = np.clip(land, 0, 1) ** .8; ridge = fbm(XX, YY, 9, 7, 4, True); soft = fbm(XX, YY, 11, 6, 5)
mountain = sum(tot[b] * HB[b] for b in tot); rough = sum(tot[b] * k for b, k in dict(alpine=1, winter=.9, fjord=1, highland=.75, volcanic=.6, desert=.15, autumn=.35, forest=.35, coast=.35, blossom=.3, farmland=.1).items() if b in tot)
H = m * (mountain * (.35 + 1.5 * ridge * rough + .55 * soft * (1 - rough)) + .004); mes = tot['desert']; terr = np.floor(soft * 9) / 9 + np.clip((soft * 9 % 1 - .55) / .2, 0, 1) / 9; H = H * (1 - mes * .8) + mes * .8 * m * terr * .075
cr = [s for s in SP if s[0] == 'ash-ring'][0]; r = np.hypot((X - cr[1]) * A, (Y - cr[2])) * (1 + (fbm(X, Y, 20, 4, 6) - .5) * .3); cone = .13 * np.clip(1 - r / .085, 0, 1) ** 1.5; rim = .012; cone = np.where(r < rim, np.minimum(cone, .13 * (1 - rim / .085) ** 1.5 - (rim - r) * 1.6), cone); H = np.maximum(H, cone * np.clip(land * 3, 0, 1))
lakes = [(.372, .392, .013), (.505, .225, .009), (.45, .60, .010), (.235, .60, .015), (.70, .455, .010), (.835, .505, .012), (.61, .60, .008)]; wet = land < 0
for x, y, rr in lakes: q = np.hypot((X - x) * A, Y - y) * (1 + (fbm(X, Y, 24, 3, 12) - .5) * .7); H = np.where(q < rr * 1.7, np.minimum(H, H * np.clip((q - rr) / (rr * .7), 0, 1) + .004), H); wet |= q < rr
H = np.where(land < 0, np.maximum(land, -1) * .05, H)
gy, gx = np.gradient(H, 1 / NY, A / NX); slope = np.hypot(gx, gy); C = np.zeros(X.shape + (3,))
for b, w in tot.items(): C += w[..., None] * np.array(COL[b])
f1, f2 = fbm(X, Y, 60, 4, 7), fbm(X, Y, 28, 3, 8); C *= (.72 + .56 * f1)[..., None]
def mixin(mask, c): global C; mask = np.clip(mask, 0, 1)[..., None]; C = C * (1 - mask) + np.array(c) * mask
fx, fy = X + (fbm(X, Y, 7, 3, 13) - .5) * .06, Y + (fbm(X, Y, 7, 3, 14) - .5) * .06; gu, gv = (fx * A * .80 + fy * .60) * 46, (fy * .80 - fx * A * .60) * 66; row = np.floor(gv); wide = .6 + .9 * np.modf(np.abs(np.sin(row * 41.3)) * 917.7)[0]; gu = gu * wide; col = np.floor(gu + row * .37); fh = np.modf(np.abs(np.sin(col * 12.9898 + row * 78.233) * 43758.5453))[0]; edge = np.minimum(np.minimum(gu + row * .37 - col, 1 - (gu + row * .37 - col)), np.minimum(gv - row, 1 - (gv - row)))
fa = np.clip((tot['farmland'] - .45) * 5, 0, 1) * (slope < .8)
for lo, hi, c in ((0, .3, (.24, .34, .08)), (.3, .52, (.60, .45, .16)), (.52, .68, (.26, .17, .10)), (.68, .86, (.33, .42, .11)), (.86, 1, (.72, .56, .05))): mixin(fa * ((fh >= lo) & (fh < hi)) * .85, c)
mixin(fa * (edge < .07), (.06, .13, .03)); mixin(np.clip(tot['highland'] * 1.4 - .2, 0, 1) * np.clip((f2 - .44) * 6, 0, 1) * .8, (.27, .115, .23)); mixin(np.clip(tot['volcanic'] * 1.4 - .3, 0, 1) * np.clip((f2 - .54) * 8, 0, 1), (.23, .28, .05)); mixin(np.clip((slope - .85) * 1.6, 0, 1) * (1 - mes) * (1 - tot['volcanic']) * .85, (.30, .28, .26)); mixin((1 - tot['volcanic']) * np.clip((H - .100 + (f2 - .5) * .03) * 60, 0, 1) * np.clip(1.6 - slope * .45, .25, 1) * (1 - mes), (.88, .91, .95)); mixin(np.clip(tot['winter'] * 2 - .5, 0, 1) * np.clip(1.5 - slope * .3, .3, 1), (.86, .90, .95))
mixin((land > 0) * np.clip(1 - land * 7, 0, 1) * (slope < 1.2), (.62, .52, .33))
clear(); sc = bpy.context.scene; c = studio(samples=96, res=(2400, 1800))
for o in list(bpy.data.objects):
    if o.type == 'LIGHT': bpy.data.objects.remove(o)
S = 10.; me = bpy.data.meshes.new('land'); V = np.stack([(X - .5) * A * S, (.5 - Y) * S, H * S * .72], -1).reshape(-1, 3); i = np.arange(NX * NY).reshape(NY, NX); F = np.stack([i[1:, :-1], i[1:, 1:], i[:-1, 1:], i[:-1, :-1]], -1).reshape(-1, 4)
me.vertices.add(len(V)); me.vertices.foreach_set('co', V.astype(np.float32).ravel()); me.loops.add(F.size); me.loops.foreach_set('vertex_index', F.ravel()); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start', np.arange(0, F.size, 4)); me.polygons.foreach_set('use_smooth', np.ones(len(F), bool)); me.update()
ca = me.color_attributes.new('c', 'FLOAT_COLOR', 'POINT'); ca.data.foreach_set('color', np.concatenate([C, np.ones(C.shape[:2] + (1,))], -1).astype(np.float32).ravel()); o = bpy.data.objects.new('land', me); bpy.context.collection.objects.link(o)
def vmat(name, rough=.9):
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree.nodes; p = n['Principled BSDF']; a = n.new('ShaderNodeVertexColor'); a.layer_name = 'c'; m.node_tree.links.new(a.outputs[0], p.inputs['Base Color']); p.inputs['Roughness'].default_value = rough; return m
me.materials.append(vmat('land'))
# Woods: one small tree at a time.
rng = np.random.default_rng(5); N = 420000; px, py = rng.random(N), rng.random(N); ii, jj = (px * NX).astype(int), (py * NY).astype(int); den = sum(tot[b][jj, ii] * k for b, k in dict(forest=.95, autumn=.9, blossom=.55, alpine=.45, fjord=.55, coast=.32, farmland=.07, winter=.45, highland=.06).items()); den = den * np.clip((fbm(px, py, 26, 4, 9) - .36) * 6, 0, 1); keep = (rng.random(N) < den) & (land[jj, ii] > .13) & ~wet[jj, ii] & (slope[jj, ii] < 1.5) & (H[jj, ii] < .078); px, py, ii, jj = px[keep], py[keep], ii[keep], jj[keep]; n = len(px); print('TREES', n)
kinds = {b: tot[b][jj, ii] for b in tot}; best = np.array(list(kinds))[np.argmax(np.stack(list(kinds.values())), 0)]; u = rng.random(n); con = np.where(np.isin(best, ['forest', 'alpine', 'winter', 'fjord']), u < .75, u < .2); base = np.zeros((n, 3))
for b, cs in dict(autumn=[(.62, .22, .02), (.55, .10, .02), (.70, .40, .04)], blossom=[(.80, .42, .52), (.85, .62, .68), (.20, .33, .08)], winter=[(.50, .58, .62), (.72, .78, .84), (.40, .48, .50)]).items():
    q = best == b; base[q] = np.array(cs)[rng.integers(0, 3, q.sum())]
q = ~np.isin(best, ['autumn', 'blossom', 'winter']); base[q] = np.where(con[q][:, None], (.030, .075, .028), (.095, .175, .035)); base *= rng.uniform(.75, 1.25, (n, 1)); k = 6; ang = np.arange(k) * 2 * math.pi / k; R = rng.uniform(.009, .017, n) * np.where(con, .85, 1.15); hh = np.where(con, 3.3, 1.7) * R; P0 = np.stack([(px - .5) * A * S, (.5 - py) * S, H[jj, ii] * S * .72 - .003], -1)
ring = lambda rr, z: P0[:, None] + np.stack([np.cos(ang)[None] * (R * rr)[:, None], np.sin(ang)[None] * (R * rr)[:, None], np.repeat((hh * z)[:, None], k, 1)], -1); vs = np.concatenate([ring(np.where(con, 1., .75), np.where(con, .05, .1)), ring(np.where(con, .55, 1.), np.where(con, .5, .5)), (P0 + np.stack([0 * hh, 0 * hh, hh], -1))[:, None]], 1).reshape(-1, 3); st = np.arange(n)[:, None, None] * (2 * k + 1); a = np.arange(k); b = (a + 1) % k; q1 = np.stack([a, b, b + k], -1); q2 = np.stack([a, b + k, a + k], -1); q3 = np.stack([a + k, b + k, np.full(k, 2 * k)], -1); fs = (np.concatenate([q1, q2, q3])[None] + st).reshape(-1, 3)
tm = bpy.data.meshes.new('trees'); tm.vertices.add(len(vs)); tm.vertices.foreach_set('co', vs.astype(np.float32).ravel()); tm.loops.add(fs.size); tm.loops.foreach_set('vertex_index', fs.ravel()); tm.polygons.add(len(fs)); tm.polygons.foreach_set('loop_start', np.arange(0, fs.size, 3)); tm.polygons.foreach_set('use_smooth', np.ones(len(fs), bool)); tm.update(); tc = tm.color_attributes.new('c', 'FLOAT_COLOR', 'POINT'); tc.data.foreach_set('color', np.concatenate([np.repeat(base, 2 * k + 1, 0), np.ones((len(vs), 1))], 1).astype(np.float32).ravel()); tm.materials.append(vmat('tree')); trees = bpy.data.objects.new('trees', tm); bpy.context.collection.objects.link(trees)
# Water: clear at the shore, dark where it is deep.
def water(z, name, mask=None):
    g = bpy.data.meshes.new(name); g.from_pydata([(-40, -40, z), (40, -40, z), (40, 40, z), (-40, 40, z)], [], [(0, 1, 2, 3)]); w = bpy.data.materials.new(name); w.use_nodes = True; nt = w.node_tree; p = nt.nodes['Principled BSDF']; p.inputs['Base Color'].default_value = (.05, .20, .25, 1); p.inputs['Roughness'].default_value = .22; p.inputs['Alpha'].default_value = .80; b = nt.nodes.new('ShaderNodeBump'); b.inputs['Strength'].default_value = .10; t = nt.nodes.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = 22; t.inputs['Detail'].default_value = 6; co = nt.nodes.new('ShaderNodeTexCoord'); nt.links.new(co.outputs['Object'], t.inputs['Vector']); nt.links.new(t.outputs[0], b.inputs['Height']); nt.links.new(b.outputs[0], p.inputs['Normal']); g.materials.append(w); q = bpy.data.objects.new(name, g); bpy.context.collection.objects.link(q); return q
water(.004, 'sea')
for x, y, rr in lakes:
    a = np.linspace(0, 2 * math.pi, 60, endpoint=False); i0, j0 = int(x * NX), int(y * NY); z = np.nanmin(H[max(j0 - 12, 0):j0 + 12, max(i0 - 12, 0):i0 + 12]) * S * .72 + .035; g = bpy.data.meshes.new('lake'); g.from_pydata([((x - .5) * A * S + math.cos(t) * rr * 1.6 * S, (.5 - y) * S + math.sin(t) * rr * 1.6 * S, z) for t in a], [], [tuple(range(60))]); g.materials.append(bpy.data.materials['sea']); bpy.context.collection.objects.link(bpy.data.objects.new('lake', g))
sun = bpy.data.lights.new('sun', 'SUN'); sun.energy = 4.2; sun.angle = .03; sun.color = (1, .92, .80); so = bpy.data.objects.new('sun', sun); so.rotation_euler = (math.radians(38), math.radians(-34), 0); bpy.context.collection.objects.link(so)
w = sc.world; w.use_nodes = True; bg = w.node_tree.nodes.get('Background') or w.node_tree.nodes.new('ShaderNodeBackground')
for l in list(bg.inputs['Color'].links): w.node_tree.links.remove(l)
bg.inputs['Color'].default_value = (.50, .66, .92, 1); bg.inputs['Strength'].default_value = .65; out = w.node_tree.nodes.get('World Output'); w.node_tree.links.new(bg.outputs[0], out.inputs[0])
c.data.type = 'ORTHO'; c.data.ortho_scale = A * S; c.location = (0, 0, 30); c.rotation_euler = (0, 0, 0); sc.camera = c; sc.view_settings.view_transform = 'AgX'; sc.render.filepath = os.path.join(SCRATCH, 'shots', 'atlas.png'); bpy.ops.render.render(write_still=True)
# The uncharted sheet: coast and contours in ink on paper.
Q = H * 1000; con = np.abs((Q / 7) % 1 - .5) * 2; gm = np.hypot(*np.gradient(Q / 7)); line = np.clip(1 - (1 - con) / np.maximum(gm * 2.2, 1e-4), 0, 1) * (land > 0); land01 = np.clip(land * 60 + .5, 0, 1); coast = np.clip(1 - np.abs(land) / (np.hypot(*np.gradient(land)) * 1.6 + 1e-6), 0, 1); paper = np.array([.135, .155, .165]); sea = np.array([.085, .100, .110]); img = sea + (paper - sea) * land01[..., None]; img = img + np.array([.10, .11, .11]) * (line * .62)[..., None]; img = img * (1 - coast[..., None] * .8) + np.array([.42, .44, .43]) * coast[..., None] * .8; img *= (1 + (f1 - .5) * .10)[..., None]
im = bpy.data.images.new('blank', NX, NY); im.pixels.foreach_set(np.concatenate([np.clip(img, 0, 1), np.ones(img.shape[:2] + (1,))], -1)[::-1].astype(np.float32).ravel()); im.filepath_raw = os.path.join(SCRATCH, 'shots', 'blank.png'); im.file_format = 'PNG'; im.save()
np.save(os.path.join(SCRATCH, 'land.npy'), land)
for n, x, y, w, b in SP: v = land[int(y * NY), int(x * NX)]; print('SPOT', n, b, round(float(v), 2)) if v < .25 else None
