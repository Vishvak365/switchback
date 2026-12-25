"""The carriage horse and its carriage. The horse's body is "Draft Horse" by BlueMesh (CC BY 4.0); bones, walk, harness and the carriage are made here.
Usage: park_horse.py -- DRAFT_HORSE.glb [picture]. Adds both to Assets/models/people.clips (run park_people.py first)."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from lib import *
import export as X, json, struct, bmesh, random
SRC = [a for a in sys.argv if a.endswith('.glb')][0]; K = .90; ZG = -1.262; FLIP = np.diag([-1., -1., 1.])
def J(y, z, x=0.): return FLIP @ np.array([x, y, z - ZG]) * K  # A joint measured on the model, in metres, looking towards -y.
xf, xh = .215, .215
JOINTS = dict(body=(J(-.95, .30), J(.10, .30)), neck1=(J(.22, .30), J(.62, .66)), neck2=(J(.62, .66), J(.98, .98)), head=(J(.98, .98), J(1.45, .55)), tail1=(J(-1.27, .42), J(-1.46, .05)), tail2=(J(-1.46, .05), J(-1.60, -.70)))
for s, k in (('L', -1), ('R', 1)):  # Seen from the saddle after turning round.
    JOINTS |= {f'{s}f_up': (J(.32, .38, k * .16), J(.36, -.16, k * xf)), f'{s}f_arm': (J(.36, -.16, k * xf), J(.42, -.62, k * xf)), f'{s}f_can': (J(.42, -.62, k * xf), J(.375, -1.02, k * xf)), f'{s}f_hoof': (J(.375, -1.02, k * xf), J(.63, -1.262, k * (xf + .02))), f'{s}h_up': (J(-1.08, .20, k * .17), J(-.88, -.12, k * xh)), f'{s}h_arm': (J(-.88, -.12, k * xh), J(-1.33, -.58, k * xh)), f'{s}h_can': (J(-1.33, -.58, k * xh), J(-1.39, -1.03, k * xh)), f'{s}h_hoof': (J(-1.39, -1.03, k * xh), J(-1.205, -1.262, k * (xh + .02)))}
NAMES = list(JOINTS); IDX = {n: i for i, n in enumerate(NAMES)}; assert len(NAMES) == 22
clear(); bpy.ops.import_scene.gltf(filepath=SRC); objs = [o for o in bpy.data.objects if o.type == 'MESH']; body = [o for o in objs if o.name.startswith('BASE LOW')][0]; hair = [o for o in objs if o.name.startswith('Mesh_0')]
M = Matrix(((-K, 0, 0, 0), (0, -K, 0, 0), (0, 0, K, -ZG * K), (0, 0, 0, 1)))
for o in [body] + hair: m = M @ o.matrix_world; o.parent = None; o.data.transform(m); o.matrix_world = Matrix.Identity(4)
b = bmesh.new(); b.from_mesh(body.data); bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-4); b.to_mesh(body.data); b.free()
# Weights: bone heat, by Blender.
body.vertex_groups.clear(); body.modifiers.clear(); ad = bpy.data.armatures.new('rig'); rig = bpy.data.objects.new('rig', ad); bpy.context.collection.objects.link(rig); active(rig); bpy.ops.object.mode_set(mode='EDIT')
for n, (p, q) in JOINTS.items(): e = ad.edit_bones.new(n); e.head, e.tail = p, q; e.use_deform = not n.startswith('tail')
bpy.ops.object.mode_set(mode='OBJECT'); bpy.ops.object.select_all(action='DESELECT'); body.select_set(True); rig.select_set(True); bpy.context.view_layer.objects.active = rig; bpy.ops.object.parent_set(type='ARMATURE_AUTO'); body.modifiers.clear(); body.parent = None
W = np.zeros((len(body.data.vertices), 22)); gn = {g.index: IDX[g.name] for g in body.vertex_groups}
for v in body.data.vertices:
    for g in v.groups: W[v.index, gn[g.group]] = g.weight
print('UNWEIGHTED', int((W.sum(1) < .01).sum()), 'of', len(W)); BP = coords(body.data)
def seg(p, a, b): t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1); return np.linalg.norm(p - a - t[:, None] * (b - a), axis=1)
bad = W.sum(1) < .01; near = np.array([seg(BP, *JOINTS[n]) if 'tail' not in n else np.full(len(BP), 9.) for n in NAMES]).argmin(0); W[bad, near[bad]] = 1; body.vertex_groups.clear()
def paint(o, w):
    for n in NAMES: o.vertex_groups.new(name=n)
    for i in range(22):
        for v in np.nonzero(w[:, i] > .02)[0]: o.vertex_groups[NAMES[i]].add([int(v)], float(w[v, i]), 'REPLACE')
paint(body, W); mat = lambda n: bpy.data.materials.get(n) or material(n, (.5, .5, .5)); body.data.materials.clear(); body.data.materials.append(mat('coat'))
# Mane and tail: some of the strands, made wider.
rng = random.Random(4); V, F = [], []
def strands():
    b = bmesh.new()
    for o in hair: b.from_mesh(o.data)
    bmesh.ops.remove_doubles(b, verts=b.verts, dist=2e-4); seen, out = set(), []
    for f in b.faces:
        if f in seen: continue
        st, c = [f], []
        while st:
            g = st.pop()
            if g in seen: continue
            seen.add(g); c.append(g); st += [h for e in g.edges for h in e.link_faces if h not in seen]
        q = np.array([v.co[:] for v in {v for g in c for v in g.verts}])
        if len(q) >= 6: out.append(q)
    b.free(); return out

MATS = ['coat', 'hair', 'leather', 'brass', 'plume', 'paint', 'cushion', 'spoke', 'iron', 'hood', 'glow', 'flower']  # In the shader: 0 is the coat, then a table.
class Parts:
    """Loose geometry with a material and a bone per part."""
    def __init__(s): s.v, s.f, s.m, s.b = [], [], [], []
    def add(s, v, f, m, bone=None): n = len(s.v); s.v += [tuple(p) for p in v]; s.f += [tuple(n + i for i in q) for q in f]; s.m += [MATS.index(m)] * len(f); s.b += [bone] * len(v)
    def box(s, c, d, m, bone=None, tilt=0., top=1.):
        c, d = np.array(c, float), np.array(d, float) / 2; R = np.array(Matrix.Rotation(tilt, 3, 'X')); v = [R @ (np.array([x * (top if z > 0 else 1), y * (top if z > 0 else 1), z]) * d) + c for z in (-1, 1) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; s.add(v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m, bone)
    def pad(s, c, d, m, r=.05, tilt=0.):
        """A cushion: a box whose edges are round."""
        b = bmesh.new(); bmesh.ops.create_cube(b, size=1); [setattr(v, 'co', Vector(np.array(v.co) * d)) for v in b.verts]; bmesh.ops.bevel(b, geom=b.edges[:], offset=r, segments=3, profile=.5, affect='EDGES'); R = Matrix.Rotation(tilt, 3, 'X'); b.verts.index_update(); s.add([np.array(R @ v.co) + c for v in b.verts], [[v.index for v in f.verts] for f in b.faces], m); b.free()
    def tube(s, path, r, m, n=6, bone=None, closed=False):
        P = np.array(path, float); k = len(P); r = np.broadcast_to(r, k); v, f = [], []; up = np.array([.31, .2, .93])
        for i in range(k): d = P[(i + 1) % k if closed else min(i + 1, k - 1)] - P[(i - 1) % k if closed else max(i - 1, 0)]; d /= np.linalg.norm(d) + 1e-9; a = np.cross(d, up); a /= np.linalg.norm(a) + 1e-9; c = np.cross(d, a); v += [P[i] + (a * math.cos(t) + c * math.sin(t)) * r[i] for t in np.arange(n) * 2 * math.pi / n]
        for i in range(k if closed else k - 1): j = (i + 1) % k; f += [(i * n + q, i * n + (q + 1) % n, j * n + (q + 1) % n, j * n + q) for q in range(n)]
        if not closed: f += [tuple(range(n))[::-1], tuple((k - 1) * n + q for q in range(n))]
        s.add(v, f, m, bone)
    def band(s, ring, across, w, t, m, bone=None, closed=True):
        """A strap of width w along the unit vector `across`, lying on a line of points."""
        R = np.array(ring, float); k = len(R); c = R.mean(0); v, f = [], []; a = np.array(across, float)
        for i in range(k): d = R[(i + 1) % k] - R[i - 1] if closed else R[min(i + 1, k - 1)] - R[max(i - 1, 0)]; o = np.cross(d, a); o /= np.linalg.norm(o) + 1e-9; o = o if o @ (R[i] - c) > 0 else -o; v += [R[i] - a * w / 2, R[i] - a * w / 2 + o * t, R[i] + a * w / 2 + o * t, R[i] + a * w / 2]
        for i in range(k if closed else k - 1): j = (i + 1) % k; f += [(i * 4 + q, i * 4 + q + 1, j * 4 + q + 1, j * 4 + q) for q in range(3)]
        s.add(v, f, m, bone)
    def object(s, name):
        me = bpy.data.meshes.new(name); me.from_pydata(s.v, [], s.f); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        for n in MATS: me.materials.append(mat(n))
        me.polygons.foreach_set('material_index', s.m); me.uv_layers.new(name='uv'); b = bmesh.new(); b.from_mesh(me); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.to_mesh(me); b.free(); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(38)); return o
def outline(at, normal, keep=lambda p: True, loose=1.015):
    """The tight loop that a strap makes round the body where a plane cuts it."""
    from mathutils.geometry import convex_hull_2d; b = bmesh.new(); b.from_mesh(body.data); r = bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=at, plane_no=normal); q = np.array([g.co[:] for g in r['geom_cut'] if isinstance(g, bmesh.types.BMVert) and keep(g.co)]); b.free()
    n = np.array(normal, float); n /= np.linalg.norm(n); u = np.cross(n, [0, 0, 1.] if abs(n[2]) < .9 else [1., 0, 0]); u /= np.linalg.norm(u); w = np.cross(n, u); p2 = np.c_[q @ u, q @ w]; h = p2[convex_hull_2d([tuple(p) for p in p2])]; d = np.r_[0, np.cumsum(np.linalg.norm(np.roll(h, -1, 0) - h, axis=1))]; t = np.linspace(0, d[-1], 37)[:-1]; e = np.r_[h, h[:1]]; h = np.c_[np.interp(t, d, e[:, 0]), np.interp(t, d, e[:, 1])]; c = h.mean(0); h = c + (h - c) * loose; return h[:, :1] * u + h[:, 1:] * w + n * (np.array(at) @ n)
# Harness.
H = Parts(); torso = lambda p: abs(p.x) < .45
nd = np.array(JOINTS['neck1'][1]) - np.array(JOINTS['neck1'][0]); nd /= np.linalg.norm(nd); cd = nd * .55 + np.array([0, -.45, .35]) * .3; cd /= np.linalg.norm(cd); ring = outline(J(.36, .30), cd, lambda p: p.z > .75); H.tube(ring + cd * .01, .040, 'leather', 7, closed=True); H.tube(ring * 1. + cd * .055, .014, 'brass', 5, closed=True)
girth = outline(J(-.02, 0), (0, 1, 0), lambda p: p.z > .62); H.band(girth, (0, 1, 0), .085, .012, 'leather'); top = girth[girth[:, 2].argmax()]; H.pad(top + [0, 0, .015], (.26, .15, .05), 'leather', .02); H.tube([top + [0, 0, .03], top + [0, 0, .075]], .012, 'brass')
trace = outline(J(0, .0), (0, 0, 1), torso); H.band(trace, (0, 0, 1), .055, .012, 'leather')
hip = outline(J(-.86, 0), (0, 1, 0), lambda p: p.z > J(0, .0)[2] - .02, 1.045); hip = hip[hip[:, 2] > J(0, .0)[2]]; hip = hip[np.argsort(hip[:, 0])]; H.band(hip, (0, 1, 0), .04, .010, 'leather', closed=False)
back = [J(y, 0) for y in np.linspace(-1.05, -.02, 9)]; tops = [BP[(abs(BP[:, 1] - p[1]) < .03) & (abs(BP[:, 0]) < .05)][:, 2].max() for p in back]; H.band([[0, p[1], z + .003] for p, z in zip(back, tops)], (1, 0, 0), .04, .010, 'leather', closed=False)
hd = np.array(JOINTS['head'][1]) - np.array(JOINTS['head'][0]); hl = np.linalg.norm(hd); hd /= hl; near_head = lambda p: seg(np.array([p]), *JOINTS['head'])[0] < .26 and p.z > 1.45
for t, w in ((.70, .026), (.24, .03)): H.band(outline(np.array(JOINTS['head'][0]) + hd * hl * t, hd, near_head), hd, w, .008, 'leather')
nose = outline(np.array(JOINTS['head'][0]) + hd * hl * .70, hd, near_head); brow = outline(np.array(JOINTS['head'][0]) + hd * hl * .24, hd, near_head)
for sd in (-1, 1):
    a, c = nose[(nose[:, 0] * sd).argmax()], brow[(brow[:, 0] * sd).argmax()]; H.band([c + (a - c) * t for t in np.linspace(0, 1, 6)], np.cross(a - c, [sd, 0, 0]) / np.linalg.norm(np.cross(a - c, [sd, 0, 0])), .022, .008, 'leather', closed=False); e = c + (a - c) * .12 + np.array([sd * .022, .0, .02]); H.box(e, (.012, .11, .10), 'leather', tilt=.5); H.tube([a + [sd * .012, 0, -.02], a + [sd * .012, 0, .02]], .02, 'brass', 8)
pole = brow[brow[:, 2].argmax()] + np.array([0, .03, .0]); H.tube([pole, pole + [0, 0, .06]], .012, 'brass'); rng = random.Random(9)
for k in range(46):
    a, l = rng.uniform(0, 6.283), rng.uniform(.12, .24); o = np.array([math.cos(a), math.sin(a), 0]) * rng.uniform(.02, .075); H.tube([pole + [0, 0, .05], pole + o * .5 + [0, 0, .05 + l * .7], pole + o + [0, 0, .05 + l]], [.006, .012, .003], 'plume', 3)
for sd in (-1, 1):  # Reins to the coachman's hands.
    a = nose[(nose[:, 0] * sd).argmax()] + [sd * .02, 0, 0]; H.tube([a, [sd * .24, J(.30, 0)[1], 1.55], [sd * .13, top[1], top[2] + .08]], .008, 'leather', 4)
# Mane and tail: strands of the original, fewer and wider.
def ribbons(step, segs, wide):
    G = Parts()
    for q in sorted(strands(), key=lambda q: tuple(q[0]))[::step]:
        c = q.mean(0); d = np.linalg.svd(q - c)[2][0]; d = -d if d[2] > 0 else d; t = (q - c) @ d; L = np.ptp(t)
        if L < .10 or c[2] < 1.05 and abs(c[0]) > .10 or c[2] < .35: continue  # Feathers at the hooves are in the coat's picture already.
        e = np.linspace(t.min(), t.max(), segs + 1); P = np.array([q[np.argsort(abs(t - x))[:3]].mean(0) for x in e]); tail = c[1] > .5; out = np.array([1., 0, 0]) if not tail else np.array([math.cos(hash(round(c[0] * 1e4)) % 7), math.sin(hash(round(c[0] * 1e4)) % 7), 0]); a = np.cross(d, out) if not tail else out; a /= np.linalg.norm(a) + 1e-9; w = wide * (np.linspace(1, .35, segs + 1) if L > .2 else 1.) * (1.3 if tail else 1.) / 2; w = np.broadcast_to(w, segs + 1)
        G.add([x for i in range(segs + 1) for x in (P[i] - a * w[i], P[i] + a * w[i])], [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(segs)], 'hair')
    return G
from mathutils.kdtree import KDTree
kd = KDTree(len(BP)); [kd.insert(p, i) for i, p in enumerate(BP)]; kd.balance(); Wn = W / W.sum(1, keepdims=True)
def follow(o, tail=False):
    """Straps and hair move with the skin beneath them; the tail has bones of its own."""
    P = coords(o.data); w = np.zeros((len(P), 22)); y1, z1 = JOINTS['tail1'][1][1], JOINTS['tail1'][1][2]
    for i, p in enumerate(P):
        if tail and p[1] > J(-1.24, 0)[1] and p[2] > .3 or tail and p[1] > J(-1.36, 0)[1]: t = float(np.clip((z1 + .12 - p[2]) / .24, 0, 1)); w[i, IDX['tail1']] = 1 - t; w[i, IDX['tail2']] = t; continue
        for _, j, d in kd.find_n(p, 4): w[i] += Wn[j] / (d + .01)
    paint(o, w / w.sum(1, keepdims=True))
def join(objs):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in objs]; bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join(); return objs[0]
def cut(o, ratio):
    c = o.copy(); c.data = o.data.copy(); bpy.context.collection.objects.link(c); m = c.modifiers.new('d', 'DECIMATE'); m.ratio = ratio; bpy.context.view_layer.update(); e = bpy.data.objects.new('l', bpy.data.meshes.new_from_object(c.evaluated_get(bpy.context.evaluated_depsgraph_get()))); bpy.context.collection.objects.link(e); [e.vertex_groups.new(name=g.name) for g in o.vertex_groups if g.name not in e.vertex_groups]; return e
def shaded(o):
    P = coords(o.data); under = np.clip((P[:, 2] - .55) / .7, 0, 1); o['occ'] = [float(x) for x in np.where((P[:, 2] > .55) & (P[:, 2] < 1.3) & (abs(P[:, 0]) < .18), .45 + .5 * under, 1)]
    for m in MATS:
        if m not in [q.name for q in o.data.materials]: o.data.materials.append(mat(m))
    return o
ids = {n: i for i, n in enumerate(MATS)}; hlods = []
for ratio, step, segs, wide in ((.42, 5, 3, .024), (.12, 14, 2, .040), (.035, 60, 1, .085)):
    b = cut(body, ratio); b.data.polygons.foreach_set('use_smooth', [True] * len(b.data.polygons)); b.data.uv_layers.active.name = 'uv'; g = ribbons(step, segs, wide).object('hair'); follow(g, True); s = H.object('straps'); s = cut(s, 1. if ratio > .4 else .5 if ratio > .1 else .12); follow(s); o = shaded(join([b, g, s])); hlods.append(X.arrays(o, IDX, ids)); keep = o if ratio > .4 else o; o.name = f'horse_{len(hlods)}'; print('HORSE', len(o.data.polygons))
X.write(f'{ROOT}/Assets/models/person_12.sbm', hlods, dict(materials=[dict(name=n) for n in MATS]))
# The walk: four beats, hooves fixed to the ground while they bear weight. Worked out in the plane (forward, up).
STRIDE, STANCE, N = 1.62, .62, 32; R2 = lambda a: np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]]); P2 = lambda p: np.array([-p[1], p[2]]); ease = lambda u: u * u * u * (u * (u * 6 - 15) + 10); lerp = lambda x, xs, ys: float(np.interp(x, xs, ys)); REST = {n: (P2(a), P2(b)) for n, (a, b) in JOINTS.items()}
def place(n, a, b=None, rot=None):
    """World matrix that carries bone n to begin at a and point to b."""
    p, q = REST[n]; t = rot if rot is not None else (lambda d, e: math.atan2(d[0] * e[1] - d[1] * e[0], d @ e))(q - p, b - a); m = np.eye(4); c, s = math.cos(t), math.sin(t); r = np.array([[1, 0, 0], [0, c, s], [0, -s, c]])  # Forward is -y.
    m[:3, :3] = r; h = np.array([0, -p[0], p[1]]); m[:3, 3] = np.array([0, -a[0], a[1]]) - r @ h; return m
def two(a, c, l1, l2, front):
    d = c - a; D = min(np.linalg.norm(d), (l1 + l2) * .999); u = d / np.linalg.norm(d); x = (l1 * l1 - l2 * l2 + D * D) / (2 * D); h = math.sqrt(max(l1 * l1 - x * x, 0)); n = np.array([-u[1], u[0]]); n = n if (n[0] > 0) == front else -n; return a + u * x + n * h
def walk(t, stand=False):
    B = {}; bob = 0 if stand else .010 * math.cos(4 * math.pi * t); pitch = 0 if stand else .010 * math.sin(4 * math.pi * t + .5); c0 = REST['body'][0]; mid = np.array([0., 1.2]); rb = R2(pitch); on = lambda p: mid + rb @ (p - mid) + [0, bob]; B['body'] = place('body', on(c0), rot=pitch)
    nod = 0 if stand else .035 * math.sin(4 * math.pi * t + 1.1); a1 = pitch - .20 + nod; n0 = on(REST['neck1'][0]); B['neck1'] = place('neck1', n0, rot=a1); n1 = n0 + R2(a1) @ (REST['neck1'][1] - REST['neck1'][0]); a2 = a1 - .10 + nod * .4; B['neck2'] = place('neck2', n1, rot=a2); n2 = n1 + R2(a2) @ (REST['neck2'][1] - REST['neck2'][0]); B['head'] = place('head', n2, rot=a2 + .22 - nod * .9)
    for leg, off in (('Lh', 0.), ('Lf', .25), ('Rh', .5), ('Rf', .75)):
        u = (t - off) % 1; fore = leg[1] == 'f'; up, arm, can, hoof = (REST[f'{leg}_{k}'] for k in ('up', 'arm', 'can', 'hoof')); toe0, fet0 = hoof[1], hoof[0]; S = STRIDE * STANCE; mid_f = .05 if fore else .07; hgt = 0.
        if stand: x, ph = 0., 0.; mid_f = 0
        elif u < STANCE: v = u / STANCE; x = S / 2 - S * v; ph = .55 * ease(max(0, (v - .84) / .16))
        else: v = (u - STANCE) / (1 - STANCE); x = -S / 2 + S * ease(v) * 1.0; hgt = (.115 if fore else .085) * math.sin(math.pi * min(1, v * 1.08)) ** 1.2 if v < .926 else 0; ph = lerp(v, [0, .22, .5, .8, 1], [.55, 1.15, .75, -.08, 0])
        toe = toe0 + [x + mid_f, hgt]; fet = toe + R2(-ph) @ (fet0 - toe0); q = x / (S / 2) if not stand else 0.
        if fore:
            p = on(up[0]); e = p + R2(.20 * q + .03) @ (up[1] - up[0]); l1, l2 = np.linalg.norm(arm[1] - arm[0]), np.linalg.norm(can[1] - can[0]); D = np.linalg.norm(fet - e); over = max(0, D - (l1 + l2) * .9985); slide = (fet - e) / D * over; e = e + slide; k = two(e, fet, l1, l2, True); B[f'{leg}_up'] = place(f'{leg}_up', p + slide * .6, e); B[f'{leg}_arm'] = place(f'{leg}_arm', e, k); B[f'{leg}_can'] = place(f'{leg}_can', k, fet)
        else:
            p = on(up[0]); a = lambda d: math.atan2(d[0], -d[1]); turn = a(fet - p) - a(fet0 - up[0]); flex = 0 if u < STANCE or stand else .55 * math.sin(math.pi * v) ** 1.3; late = 0 if stand or u >= STANCE else .16 * ease(max(0, (u / STANCE - .6) / .4)); flex += 0 if stand or u < STANCE else .16 * (1 - ease(min(1, v * 2))); hock = fet + R2(turn * .85 - flex - late) @ (can[0] - can[1]); l1, l2 = np.linalg.norm(up[1] - up[0]), np.linalg.norm(arm[1] - arm[0]); D = np.linalg.norm(hock - p); over = max(0, D - (l1 + l2) * .995); p = p + (hock - p) / D * over; k = two(p, hock, l1, l2, True); B[f'{leg}_up'] = place(f'{leg}_up', p, k); B[f'{leg}_arm'] = place(f'{leg}_arm', k, hock); B[f'{leg}_can'] = place(f'{leg}_can', hock, fet)
        B[f'{leg}_hoof'] = place(f'{leg}_hoof', fet, toe)
    sw = 0 if stand else .07 * math.sin(2 * math.pi * t); r0 = np.array(JOINTS['tail1'][0]); r1 = np.array(JOINTS['tail2'][0])
    def swing(at, ang): c, s = math.cos(ang), math.sin(ang); m = np.eye(4); m[:3, :3] = [[c, 0, s], [0, 1, 0], [-s, 0, c]]; m[:3, 3] = at - m[:3, :3] @ at; return m
    B['tail1'] = B['body'] @ swing(r0, sw); B['tail2'] = B['tail1'] @ swing(r1, sw * .9 * math.cos(.8)); return np.array([B[n] for n in NAMES])
C = np.eye(4); C[:3, :3] = X.TO_APP; app = lambda F: np.array([[C @ m @ C.T for m in f] for f in F])[:, :, :3, :].astype('<f4')
GAIT = np.array([walk(i / N) for i in range(N)]); STAND = np.array([walk(0, True)])
def posed(o, F):
    """A copy of an object in one frame of the walk, for pictures."""
    P = coords(o.data); w = np.zeros((len(P), 22)); names = {g.index: IDX[g.name] for g in o.vertex_groups}
    for v in o.data.vertices:
        for g in v.groups: w[v.index, names[g.group]] += g.weight
    w /= w.sum(1, keepdims=True); q = np.einsum('vb,bij,vj->vi', w, F, np.c_[P, np.ones(len(P))])[:, :3]; c = o.copy(); c.data = o.data.copy(); bpy.context.collection.objects.link(c); c.data.vertices.foreach_set('co', q.astype(np.float32).ravel()); return c, q
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'park_carriage.py')).read())
raw = open(f'{ROOT}/Assets/models/people.clips', 'rb').read(); n = struct.unpack('<I', raw[4:8])[0]; h = json.loads(raw[8:8 + n]); data = raw[8 + n:]; h['people'] = h['people'][:12]; end = max(c['at'] + c['frames'] * 22 for p in h['people'] for c in p['clips'].values()); data = data[:end * 48]
for name, clips in (('Horse', dict(walk=(app(GAIT), STRIDE), stand=(app(STAND), 0.))), ('Carriage', dict(walk=(app(ROLL), SPOKE)))):
    mine = {}
    for k, (a, stride) in clips.items(): mine[k] = dict(at=len(data) // 48, frames=len(a), stride=round(float(stride), 5)); data += a.tobytes()
    h['people'].append(dict(name=name, clips=mine))
t = json.dumps(h).encode(); t += b' ' * (-(len(t) + 8) % 16); open(f'{ROOT}/Assets/models/people.clips', 'wb').write(b'SBC1' + struct.pack('<I', len(t)) + t + data); print('CLIPS', round(len(data) / 1e6, 2), 'MB')
if 'picture' in sys.argv:
    col = dict(hair=(.03, .02, .015), leather=(.012, .011, .010), brass=(.75, .5, .15), plume=(.6, .02, .03), paint=(.75, .73, .68), cushion=(.35, .02, .025), spoke=(.7, .68, .62), iron=(.03, .03, .03), hood=(.02, .02, .022), glow=(1, .8, .5), flower=(.7, .05, .1)); [setattr(mat(k).node_tree.nodes['Principled BSDF'].inputs['Base Color'], 'default_value', (*v, 1)) for k, v in col.items()]
    m = mat('coat'); im = m.node_tree.nodes.new('ShaderNodeTexImage'); im.image = bpy.data.images['Image_0']; m.node_tree.links.new(im.outputs[0], m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    for o in bpy.data.objects: o.hide_render = True
    c = studio(samples=16, res=(1800, 800)); hobj = bpy.data.objects['horse_1']; g = bpy.data.meshes.new('g'); g.from_pydata([(-90, -90, 0), (90, -90, 0), (90, 90, 0), (-90, 90, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.25, .25, .25), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g))
    for i in range(8): o, q = posed(hobj, GAIT[i * 4]); o.hide_render = False; o.location = ((i // 4) * -5, (i % 4) * 3.4, 0); print('LOW', i, q[:, 2].min().round(3))
    shot(c, (22, 5.1, 2.2), (0, 5.1, .75), 'gait', 62); shot(c, (-3.5, -4.5, 1.9), (0, .2, 1.2), 'face', 40)
    for o in bpy.data.objects: o.hide_render = o.name != 'g'
    o, q = posed(hobj, GAIT[3]); o.hide_render = False; o.location = (0, -3.1, 0); wagon.hide_render = False; shot(c, (6.5, -6.5, 2.6), (0, -.7, 1.0), 'wagon', 42); shot(c, (-3.0, 7.2, 2.2), (0, 0, 1.0), 'wagon2', 38)
