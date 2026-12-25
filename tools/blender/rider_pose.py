"""Step 1: rig the base body and put it on the bike. Saves pose.blend."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from lib import *
S = 1.045  # 1.69 m base body to 1.77 m rider.
# Bike fit, metres. Rider faces -Y, up is Z, their left is +X. Bottom bracket at y=0.
FIT = dict(bb=(0, 0, .272), crank=.1725, saddle=(0, .170, .945), hood=(.198, -.565, .905), rear=(0, .405, .34), front=(0, -.590, .34), wheel=.34)
J = {  # Rest joints on the base body, before scaling. Left side; right is mirrored.
 'pelvis': (0, .02, .90), 'spine1': (0, .01, 1.00), 'spine2': (0, .02, 1.12), 'chest': (0, .03, 1.24), 'neck': (0, .015, 1.415), 'head': (0, -.02, 1.50), 'top': (0, -.03, 1.68),
 'clav': (.025, -.01, 1.385), 'shoulder': (.165, .012, 1.375), 'elbow': (.268, .02, 1.115), 'wrist': (.362, -.055, .885), 'knuckle': (.392, -.095, .800), 'mid': (.408, -.105, .755), 'tip': (.415, -.115, .708),
 'thumb0': (.352, -.085, .862), 'thumb1': (.352, -.135, .800), 'thumb2': (.358, -.150, .765),
 'hip': (.088, .005, .885), 'knee': (.128, -.012, .475), 'ankle': (.168, .062, .082), 'ball': (.205, -.055, .018), 'toe': (.222, -.125, .012)}
JM = {k: np.array(v, float) for k, v in J.items()}  # Joints of the male body, unscaled. Garments are defined in this space for both bodies.
BODY = os.environ.get('BODY', 'm'); SC = np.array([1, 1, 1.] if BODY == 'm' else [.956, 1, .9745]); S = 1.045
J = {k: Vector(v * SC) * S for k, v in JM.items()}
BONES = [('pelvis', 'pelvis', 'spine1', None), ('spine1', 'spine1', 'spine2', 'pelvis'), ('spine2', 'spine2', 'chest', 'spine1'), ('chest', 'chest', 'neck', 'spine2'), ('neck', 'neck', 'head', 'chest'), ('head', 'head', 'top', 'neck')]
SIDE = [('clav', 'clav', 'shoulder', 'chest'), ('uparm', 'shoulder', 'elbow', 'clav'), ('forearm', 'elbow', 'wrist', 'uparm'), ('hand', 'wrist', 'knuckle', 'forearm'), ('thigh', 'hip', 'knee', 'pelvis'), ('shank', 'knee', 'ankle', 'thigh'), ('foot', 'ankle', 'ball', 'shank'), ('toes', 'ball', 'toe', 'foot')]
mir = lambda v: Vector((-v.x, v.y, v.z))

def two_bone(a, c, l1, l2, pole):
    d = c - a; L = min(d.length, (l1 + l2) * .999); u = d.normalized(); x = (l1 * l1 - l2 * l2 + L * L) / (2 * L); h = math.sqrt(max(l1 * l1 - x * x, 0))
    p = (pole - u * pole.dot(u)).normalized(); return a + u * x + p * h

def targets(crank_deg, side):
    """Joint positions for one leg. crank_deg: 0 = this pedal at the top, turning forward."""
    t = math.radians(crank_deg); bb = Vector(FIT['bb']); r = FIT['crank']; x = side * .118
    pedal = Vector((x, bb.y - r * math.sin(t), bb.z + r * math.cos(t)))
    pitch = math.radians(16 + 11 * math.sin(t - math.radians(115)))  # Heel up; most at the back of the stroke.
    ball = pedal + Vector((0, 0, .030)); L = ((J['ankle'] - J['ball']) * 1).length
    base = math.atan2(J['ankle'].z - J['ball'].z, J['ankle'].y - J['ball'].y)
    ankle = ball + Vector((0, math.cos(base + pitch) * L, math.sin(base + pitch) * L))
    return pedal, ball, ankle, pitch

def fingers(v, edges):
    """Joint chains of the left hand, thumb first, found on the mesh: the tips are the farthest points from the wrist along the skin."""
    import heapq
    on = (v[:, 0] > .30) & (v[:, 2] < .93) & (v[:, 2] > .60); nb = {}
    for a, b in edges:
        if on[a] and on[b]: d = float(np.linalg.norm(v[a] - v[b])); nb.setdefault(a, []).append((b, d)); nb.setdefault(b, []).append((a, d))
    w = np.array(J['wrist']) / S; dist = {}; q = [(0., int(i)) for i in nb if abs(v[i, 2] - w[2]) < .012]
    while q:
        d, i = heapq.heappop(q)
        if i in dist: continue
        dist[i] = d
        for k, e in nb[i]:
            if k not in dist: heapq.heappush(q, (d + e, k))
    def grow(i, span):
        near, st = {i}, [i]
        while st:
            k = st.pop()
            for m, _ in nb[k]:
                if m not in near and dist.get(m, 0) > dist[i] - span and np.linalg.norm(v[m] - v[i]) < span * 1.15: near.add(m); st.append(m)
        return near
    tips = []
    for i in sorted(dist, key=lambda i: -dist[i]):
        if dist[i] < .075 or len(tips) == 5: break
        if any(np.linalg.norm(v[i] - v[t[0]]) < .012 for t in tips): continue
        near = grow(i, .032)
        if max(dist[m] for m in near) <= dist[i] and not any(near & t[1] for t in tips): tips.append((i, near))
    tips = [(i, grow(i, .054)) for i, _ in tips]
    out = []
    for i, near in tips:
        k = np.array(list(near)); d = np.array([dist[m] for m in near]); D = dist[i]; c = lambda a: v[k[np.abs(d - (D - a)) < .006]].mean(0)
        j2, j1 = c(.024), c(.046); axis = (j1 - j2) / np.linalg.norm(j1 - j2); out.append([j1 + axis * .036, j1, j2, v[i] + axis * .004])
    out.sort(key=lambda c: -c[3][2]); out[1:] = sorted(out[1:], key=lambda c: c[0][1]); print('TIPS', [np.round(c[3], 3).tolist() for c in out]); return [[Vector(p) * S for p in c] for c in out]

def fit(v, hers):
    """A trained rider's limbs. Both base bodies share one mesh, so his muscles can be laid over hers, scaled to her joints. Hands and feet stay hers."""
    o = load(HUMAN, ['GEO-body_male_realistic'])[0]; his = coords(o.data).astype(float) * SC; bpy.data.objects.remove(o); assert len(his) == len(v), 'the bodies no longer share a mesh'
    ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1)); x, y, z = (v / SC).T; ax = np.abs(x); arm = ss(.150, .215, ax) * ss(.865, .925, z) * ss(1.46, 1.42, z); leg = ss(.86, .74, z) * ss(.09, .17, z) * (1 - ss(.24, .27, ax))
    out = hers + arm[:, None] * (v * .48 + his * .52 - hers); return out + leg[:, None] * .55 * (v * .45 + his * .55 - out)
def build():
    clear(); body = load(HUMAN, ['GEO-body_male_realistic' if BODY == 'm' else 'GEO-body_female_realistic'])[0]; body.name = 'body'; body.location = (0, 0, 0)
    for m in list(body.modifiers):
        if m.type == 'MULTIRES': m.levels = m.render_levels = m.sculpt_levels = 0; keep = m
    v = coords(body.data)
    rest = body.data.attributes.new('rest', 'FLOAT_VECTOR', 'POINT'); rest.data.foreach_set('vector', (v / SC).astype(np.float32).ravel())
    if BODY == 'f': import rocket; set_coords(body.data, fit(v, rocket.shape(body, v, J, SC, S)))
    body.scale = (S, S, S); active(body); bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    E = np.empty(len(body.data.edges) * 2, np.int32); body.data.edges.foreach_get('vertices', E); F = fingers(v.astype(float), E.reshape(-1, 2).tolist()); print('FINGERS', len(F), [round(c[3].y, 3) for c in F])
    arm = bpy.data.objects.new('rig', bpy.data.armatures.new('rig')); bpy.context.collection.objects.link(arm); active(arm); bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.data.edit_bones
    def add(n, h, t, p): b = eb.new(n); b.head, b.tail = h, t; b.parent = eb.get(p) if p else None
    for n, h, t, p in BONES: add(n, J[h], J[t], p)
    for s, f in (('.L', lambda q: q), ('.R', mir)):
        for n, h, t, p in SIDE: add(n + s, f(J[h]), f(J[t]), p if p in ('chest', 'pelvis') else p + s)
        for i, c in enumerate(F):
            for k in range(3): add(f'fg{i}{k}' + s, f(c[k]), f(c[k + 1]), (f'fg{i}{k-1}' if k else 'hand') + s)
    bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='DESELECT'); body.select_set(True); arm.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    # The riding pose, as joint positions.
    P = {}; hip = Vector((0, .208, 1.038) if BODY == 'm' else (0, .200, 1.022))  # Sit bones on the wide part of the saddle; the knee opens to about 142 degrees at the bottom and comes over the pedal at the front.
    def along(a, deg, L): return a + Vector((0, -math.sin(math.radians(deg)), math.cos(math.radians(deg)))) * L
    ln = lambda a, b: (J[b] - J[a]).length
    P['pelvis'] = hip + Vector((0, .012, .016)); P['spine1'] = along(P['pelvis'], 36, ln('pelvis', 'spine1')); P['spine2'] = along(P['spine1'], 49, ln('spine1', 'spine2'))
    P['chest'] = along(P['spine2'], 60, ln('spine2', 'chest')); P['neck'] = along(P['chest'], 64, ln('chest', 'neck')); P['head'] = along(P['neck'], 46, ln('neck', 'head')); P['top'] = along(P['head'], 12, ln('head', 'top'))
    pb = arm.pose.bones
    def aim(n, a, b, twist=0.):
        bpy.context.view_layer.update(); q = pb[n]; r = arm.data.bones[n]; d0 = (r.tail_local - r.head_local).normalized(); d1 = (b - a).normalized()
        R = Quaternion(d1, twist).to_matrix() @ d0.rotation_difference(d1).to_matrix(); q.matrix = Matrix.Translation(a) @ (R @ r.matrix_local.to_3x3()).to_4x4()
    for n, h, t, _ in BONES: aim(n, P[h], P[t])
    bpy.context.view_layer.update()
    crank = {1: 100, -1: 280}  # Bind mid-stroke so that skinning bends half as far each way.
    for s, tag in ((1, '.L'), (-1, '.R')):
        f = (lambda q: q) if s > 0 else mir
        M = pb['chest'].matrix @ arm.data.bones['chest'].matrix_local.inverted()
        clav = M @ f(J['clav']); sh = M @ f(J['shoulder']) + Vector((-.012 * s, -.050, .018))
        # The palm sits on the hood, turned in; fingers go round it, the thumb goes over the top.
        kn = sum((f(c[0]) for c in F[1:]), Vector()) / 4; w0 = f(J['wrist'])
        def basis(fw, ac): fw = fw.normalized(); ac = (ac - fw * ac.dot(fw)).normalized(); return Matrix((fw, ac, fw.cross(ac))).transposed()
        B0 = basis(kn - w0, f(F[4][0]) - f(F[1][0])); fw = Vector((-.10 * s, -.96, -.20)).normalized(); palm = Vector((-.84 * s, 0, -.54)); palm = (palm - fw * palm.dot(fw)).normalized()
        p0 = B0.col[2] if B0.col[2].x * s < 0 else -B0.col[2]; sg = 1 if p0.dot(B0.col[2]) > 0 else -1; ac = (palm * sg).cross(fw); B1 = basis(fw, ac); H = B1 @ B0.inverted()
        hoodp = Vector((s * FIT['hood'][0], FIT['hood'][1] - .030, FIT['hood'][2] - .020)); grip = w0.lerp(kn, .80) + p0 * .015; wrist = hoodp - palm * .0165 + H @ (w0 - grip)
        elbow = two_bone(sh, wrist, ln('shoulder', 'elbow'), ln('elbow', 'wrist'), Vector((s * .30, .45, -.80)))
        aim('clav' + tag, clav, sh); aim('uparm' + tag, sh, elbow, s * math.radians(20))
        d1 = (wrist - elbow).normalized(); base = (f(J['wrist']) - f(J['elbow'])).normalized().rotation_difference(d1).to_matrix(); rel = (H @ base.inverted()).to_quaternion(); tw = 2 * math.atan2(Vector((rel.x, rel.y, rel.z)).dot(d1), rel.w); tw = (tw + math.pi) % (2 * math.pi) - math.pi
        aim('forearm' + tag, elbow, wrist, tw * .6); print('WRIST twist', round(math.degrees(tw)), 'bend', round(math.degrees(d1.angle(fw))))
        def seg(n, a, R): bpy.context.view_layer.update(); pb[n].matrix = Matrix.Translation(a) @ (R @ arm.data.bones[n].matrix_local.to_3x3()).to_4x4()
        seg('hand' + tag, wrist, H); up1 = (H @ (f(F[1][0]) - f(F[4][0]))).normalized()
        for i, c in enumerate(F):
            a = wrist + H @ (f(c[0]) - w0); tot = 0
            for k in range(3):
                d0 = (H @ (f(c[k + 1]) - f(c[k]))).normalized(); tot += (0, (28, 50, 38), (42, 58, 40), (50, 60, 42), (56, 60, 42))[i][k] if i else 0
                g = math.radians(tot); want = fw * math.cos(g) + palm * math.sin(g) + up1 * ((2.5 - i) * -.03) if i else (palm * .72 + fw * .62 + up1 * .20, palm * .50 + fw * .85 - up1 * .10, palm * .30 + fw * .92 - up1 * .25)[k]
                want.normalize(); seg(f'fg{i}{k}' + tag, a, d0.rotation_difference(want).to_matrix() @ H); a = a + want * (c[k + 1] - c[k]).length
        hipj = hip + Vector((s * .088 * S, 0, 0)); pedal, ball, ankle, pitch = targets(crank[s], s)
        knee = two_bone(hipj, ankle, ln('hip', 'knee'), ln('knee', 'ankle'), Vector((s * .05, -1, .25)))
        aim('thigh' + tag, hipj, knee, -s * math.radians(4)); aim('shank' + tag, knee, ankle, -s * math.radians(8)); 
        toe = ball + Vector((0, -math.cos(pitch) * .07, -math.sin(pitch) * .07)); aim('foot' + tag, ankle, ball, 0); aim('toes' + tag, ball, toe)
        print('LEG', tag, 'reach', round((ankle - hipj).length, 3), 'of', round(ln('hip', 'knee') + ln('knee', 'ankle'), 3), 'arm', round((wrist - sh).length, 3), 'of', round(ln('shoulder', 'elbow') + ln('elbow', 'wrist'), 3))
    # The joints are relaxed after bending; the head keeps every sculpted detail.
    keep.levels = keep.render_levels = int(os.environ.get('DETAIL', 2)); soft = body.vertex_groups.new(name='soft'); rz = v[:, 2] / SC[2]
    # Cloth hides the trunk, so that may be smooth all over. On bare arms and legs only the joints are, and the muscles stay.
    q = v / SC * [1, 1, 1]; q[:, 0] = np.abs(q[:, 0]); near = sum(np.exp(-(np.linalg.norm(q - JM[k], axis=1) / w) ** 2) for k, w in (('shoulder', .13), ('elbow', .055), ('wrist', .035), ('hip', .20), ('knee', .075), ('ankle', .05))); limb = np.maximum(np.clip((q[:, 0] - .19) / .04, 0, 1) * (rz > .6), np.clip((.72 - rz) / .10, 0, 1)); hold = 1 - limb * .90 * (1 - np.clip(near, 0, 1))
    for i, z in enumerate(rz): soft.add([i], float(np.clip((1.47 - z) / .05, 0, 1) * hold[i]), 'REPLACE')
    while body.modifiers[0] != keep: active(body); bpy.ops.object.modifier_move_to_index(modifier=keep.name, index=0)
    cs = body.modifiers.new('relax', 'CORRECTIVE_SMOOTH'); cs.factor = .6; cs.iterations = 14 * 3; cs.vertex_group = 'soft'; cs.use_only_smooth = True; cs.smooth_type = 'LENGTH_WEIGHTED'
    for p in body.data.polygons: p.use_smooth = True
    return body, arm
if __name__ == '__main__':
    body, arm = build(); bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SCRATCH, 'pose.blend'))
    c = studio(samples=16, res=(520, 520)); body.data.materials.append(material('skin', (.55, .33, .24), .5))
    t = os.environ.get('TAG', 'p'); h = (.2, -.57, .93); shot(c, (1.0, -.9, 1.35), h, t + '1', 90); shot(c, (.35, .5, 1.6), h, t + '2', 90)
