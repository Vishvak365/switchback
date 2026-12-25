"""People in the park, from Microsoft's Rocketbox avatars (MIT licence): smaller bodies, their own bones, and clips for running, walking and sitting, stored as matrices.
Usage: park_people.py -- ROCKETBOX_DIR   (a/<name>/<name>.fbx with its .tga pictures, and the .max.fbx clips beside it)"""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from lib import *
import export as X, json, struct, re
from mathutils import Matrix
R = sys.argv[-1]
WHO = ['Sports_Male_04', 'Sports_Female_02', 'Male_Adult_10', 'Male_Adult_18', 'Male_Adult_05', 'Male_Adult_09', 'Male_Adult_17', 'Female_Adult_05', 'Female_Adult_07', 'Female_Adult_08', 'Female_Adult_13', 'Business_Male_01']
CLIPS = dict(m=[('run', 'm_run_neutral_02'), ('jog', 'm_run_slow_01'), ('walk', 'm_walk_neutral_02'), ('stroll', 'm_walk_stroll_01'), ('sit', 'm_sit_chair_idle_neutral_01'), ('stand', 'm_idle_breathe_01'), ('cheer', 'm_cheer_01'), ('shout', 'm_cheer_03'), ('clap', 'm_claphands_01'), ('wave', 'm_wave_01'), ('phone', 'm_cell_phone_textmessage')], f=[('run', 'f_run_neutral_01'), ('jog', 'f_run_slow_01'), ('walk', 'f_walk_neutral_02'), ('stroll', 'f_walk_stroll_01'), ('sit', 'f_sit_chair_idle_neutral_01'), ('stand', 'f_idle_breathe_01'), ('cheer', 'f_cheer_01'), ('shout', 'f_cheer_03'), ('clap', 'f_claphands_01'), ('wave', 'f_wave_01'), ('phone', 'f_cell_phone_textmessage')])
BONES = ['Pelvis', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head'] + [f'{s} {b}' for s in 'LR' for b in ('Clavicle', 'UpperArm', 'Forearm', 'Hand', 'Thigh', 'Calf', 'Foot', 'Toe0')]; IDX = {b: i for i, b in enumerate(BONES)}
SPOT = ('stand', 'cheer', 'shout', 'clap', 'wave', 'phone', 'hand')  # On the spot: every other frame, and the end melts into the beginning.
PARENT = {'Pelvis': None, 'Spine': 'Pelvis', 'Spine1': 'Spine', 'Spine2': 'Spine1', 'Neck': 'Spine2', 'Head': 'Neck'}
for s in 'LR': PARENT |= {f'{s} Clavicle': 'Neck', f'{s} UpperArm': f'{s} Clavicle', f'{s} Forearm': f'{s} UpperArm', f'{s} Hand': f'{s} Forearm', f'{s} Thigh': 'Pelvis', f'{s} Calf': f'{s} Thigh', f'{s} Foot': f'{s} Calf', f'{s} Toe0': f'{s} Foot'}
SLOT = ['R Grip' if b == 'Spine' else b for b in BONES]  # The lowest of the three spine bones hardly bends: its place in the file goes to the four fingers of the right hand.
KNUCKLES = {}
def wipe():
    bpy.ops.wm.read_factory_settings(use_empty=True)
def rig(): return [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
def world(A, m): return np.array(A.matrix_world @ m)
def unscale(m): m = m.copy(); m[:3, :3] /= np.linalg.norm(m[:3, :3], axis=0); return m
def to_bone(name):
    """The nearest bone that is kept: fingers belong to the hand, faces to the head."""
    n = name.replace('Bip01 ', '')
    if n in IDX: return IDX[n]
    q = re.match(r'([LR]) Finger', n)
    return IDX[f'{q[1]} Hand'] if q else IDX['Head']
def clip(path):
    """World matrices of the kept bones for every frame, and how far one loop travels."""
    wipe(); bpy.ops.import_scene.fbx(filepath=path); A = rig(); a, b = (int(x) for x in A.animation_data.action.frame_range); sit = '_sit_' in path; out = []
    if sit: b = a + 1
    for f in range(a, b + 1): bpy.context.scene.frame_set(f); out.append([unscale(world(A, A.pose.bones['Bip01 ' + n].matrix)) for n in BONES])
    if '_idle_' in path: KNUCKLES[path.split('/')[-1][0]] = [(np.linalg.inv(out[-1][IDX['R Hand']]) @ np.r_[world(A, A.pose.bones[f'Bip01 R Finger{k}'].matrix)[:3, 3], 1])[:3] for k in (1, 4)]
    M = np.array(out); d = M[-1, 0, :3, 3] - M[0, 0, :3, 3]; go = -float(d[1]); n = len(M) - 1
    for i in range(len(M)): M[i, :, 1, 3] += go * i / n
    legs = np.linalg.norm(M[0, IDX['L Calf'], :3, 3] - M[0, IDX['L Thigh'], :3, 3]) + np.linalg.norm(M[0, IDX['L Foot'], :3, 3] - M[0, IDX['L Calf'], :3, 3]); return M[:-1], go, legs
def still(m):
    M, _, legs = m; M = M[::2]; n = min(len(M), 90 + 10); q = min(10, n // 4); m_ = n - q; out = M[:m_].copy()
    for i in range(q):
        a = (i + 1) / (q + 1); X_ = out[i] * a + M[m_ + i] * (1 - a)
        for b in range(len(BONES)): u, _, v = np.linalg.svd(X_[b, :3, :3]); X_[b, :3, :3] = u @ v
        out[i] = X_
    return out, 0., legs
moves = {s: {k: clip(f'{R}/{f}.max.fbx') for k, f in CLIPS[s]} for s in 'mf'}; C = np.eye(4); C[:3, :3] = X.TO_APP; moves = {s: {k: still(v) if k in SPOT else v for k, v in m.items()} for s, m in moves.items()}
unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)
def about(axis, angle, at):
    m = np.eye(4); m[:3, :3] = np.array(Matrix.Rotation(angle, 3, Vector(axis))); m[:3, 3] = at - m[:3, :3] @ at; return m
def reach(M, knuckles):
    """Somebody at an aid station: stands and breathes, the right arm held out with a bottle."""
    M = M.copy(); turn = lambda a, b: np.array((Vector(a).rotation_difference(Vector(b))).to_matrix())
    for f in range(len(M)):
        for n, d in (('UpperArm', (-.34, -.86, -.36)), ('Forearm', (-.10, -.97, .20))):
            i = IDX[f'R {n}']; j = IDX['R ' + dict(UpperArm='Forearm', Forearm='Hand')[n]]; R = turn(M[f, j, :3, 3] - M[f, i, :3, 3], np.array(d) / np.linalg.norm(d)); at = M[f, i, :3, 3].copy(); q = [IDX[f'R {m}'] for m in ('UpperArm', 'Forearm', 'Hand')]; q = q[q.index(i):]
            for b in q: M[f, b, :3, :3] = R @ M[f, b, :3, :3]; M[f, b, :3, 3] = at + R @ (M[f, b, :3, 3] - at)
        # The hand goes on where the forearm ends, thumb up, and the forearm turns halfway with it.
        h, a = IDX['R Hand'], IDX['R Forearm']; at = M[f, h, :3, 3].copy(); k = [M[f, h, :3, :3] @ q for q in knuckles]; d = unit(at - M[f, a, :3, 3]); d = unit(d + [.10, 0, -.10]); frame = lambda x, up: (lambda z: np.stack([x, np.cross(z, x), z], 1))(unit(up - x * (up @ x)))
        T = frame(d, np.array([0, 0, 1.])) @ frame(unit(k[0] + k[1]), k[0] - k[1]).T; e = unit(M[f, h, :3, 3] - M[f, a, :3, 3]); q = Matrix(T).to_quaternion(); twist = 2 * math.atan2(np.array(q.axis) @ e * math.sin(q.angle / 2), math.cos(q.angle / 2)); twist = (twist + math.pi) % (2 * math.pi) - math.pi
        M[f, h, :3, :3] = T @ M[f, h, :3, :3]; M[f, a, :3, :3] = about(e, twist * .5, np.zeros(3))[:3, :3] @ M[f, a, :3, :3]
    return M
def drive(M):
    """The coachman: sitting, both hands in front of him with the reins."""
    M = M.copy(); turn = lambda a, b: np.array((Vector(a).rotation_difference(Vector(b))).to_matrix())
    for s, k in (('L', 1), ('R', -1)):
        for n, d in (('UpperArm', (k * .16, -.42, -.89)), ('Forearm', (-k * .30, -.93, .16))):  # Each joint in turn, with everything beyond it.
            i = IDX[f'{s} {n}']; j = IDX[f'{s} ' + dict(UpperArm='Forearm', Forearm='Hand')[n]]; R = turn(M[0, j, :3, 3] - M[0, i, :3, 3], np.array(d) / np.linalg.norm(d)); at = M[0, i, :3, 3].copy(); q = [IDX[f'{s} {m}'] for m in ('UpperArm', 'Forearm', 'Hand')]; q = q[q.index(i):]
            for b in q: M[0, b, :3, :3] = R @ M[0, b, :3, :3]; M[0, b, :3, 3] = at + R @ (M[0, b, :3, 3] - at)
    return M
for s in 'mf': moves[s]['hand'] = (reach(moves[s]['stand'][0], KNUCKLES[s]), 0., moves[s]['stand'][2])
data, meta = b'', []
for who in WHO:
    wipe(); bpy.ops.import_scene.fbx(filepath=f'{R}/a/{who}/{who}.fbx'); A = rig(); sex = 'f' if 'Female' in who else 'm'; o = [q for q in bpy.data.objects if q.type == 'MESH'][0]; rest = {n: unscale(world(A, A.data.bones['Bip01 ' + n].matrix_local)) for n in BONES}; joint = {(s, k): np.array(A.matrix_world @ A.data.bones[f'Bip01 {s} Finger{k}'].head_local) for s in 'LR' for i in range(1, 5) for k in (f'{i}', f'{i}1', f'{i}2')}
    # The body in metres, in its rest pose, free of the rig.
    mw = o.matrix_world.copy(); o.modifiers.clear(); o.parent = None; o.data.transform(mw); o.matrix_world = Matrix.Identity(4)
    for m in o.data.materials: m.name = m.name.split('_')[-1]
    g = {q.index: to_bone(q.name) for q in o.vertex_groups}; region = np.zeros(len(o.data.vertices)); zone = {IDX[n]: (3 if n[2:] in ('Thigh', 'Calf') or n == 'Pelvis' else 4 if n[2:] in ('Foot', 'Toe0') else 2 if n[2:] in ('UpperArm', 'Forearm') else 0 if n[2:] == 'Hand' or n in ('Head', 'Neck', 'Spine') else 1) for n in BONES}
    names = [q.name for q in o.vertex_groups]; old = {q.index: q.name for q in o.vertex_groups}; w = np.zeros((len(o.data.vertices), len(BONES)))
    for v in o.data.vertices:
        for e in v.groups: w[v.index, g[e.group]] += e.weight
    # Nobody walks about with flat hands. The outer joints of the fingers are bent for good, the right hand a little more; the knuckles of the right hand move.
    bend = {}; knuckle = {}
    for s, sx in (('L', -1), ('R', 1)):
        i, l = joint[s, '1'], joint[s, '4']; axis = unit(i - l); palm = np.cross(axis, unit(joint[s, '21'] - joint[s, '2'])); palm = palm if palm[0] * sx > 0 else -palm; way = 1 if np.cross(axis, unit(joint[s, '21'] - joint[s, '2'])) @ palm > 0 else -1; knuckle[s] = (axis, way, unit(palm))
        for k in range(1, 5): one = about(axis, way * math.radians(34 if s == 'R' else 20), joint[s, f'{k}1']); two = one @ about(axis, way * math.radians(30 if s == 'R' else 14), joint[s, f'{k}2']); bend[f'Bip01 {s} Finger{k}1'], bend[f'Bip01 {s} Finger{k}2'] = one, two
    grip = np.zeros(len(o.data.vertices))
    for v in o.data.vertices:
        p = np.r_[np.array(v.co), 1]; to = np.zeros(4); sum_ = 0.
        for e in v.groups:
            n = names[e.group]; to += e.weight * (bend.get(n, np.eye(4)) @ p); sum_ += e.weight
            if re.match(r'Bip01 R Finger[1-4]', n): grip[v.index] += e.weight; w[v.index, IDX['R Hand']] -= e.weight
        if sum_ > 0: v.co = Vector(to[:3] / sum_)
    w[:, IDX['Pelvis']] += w[:, IDX['Spine']] * .5; w[:, IDX['Spine1']] += w[:, IDX['Spine']] * .5; w[:, IDX['Spine']] = grip; mid = np.mean([joint['R', f'{k}'] for k in range(1, 5)], 0); fingers = unit(joint['R', '21'] - joint['R', '2']); hold = mid - fingers * .004 + knuckle['R'][2] * .047
    region = np.array([zone[i] for i in w.argmax(1)]); o.vertex_groups.clear()
    for i, n in enumerate(SLOT):
        q = o.vertex_groups.new(name=n)
        for v in np.nonzero(w[:, i] > .02)[0]: q.add([int(v)], float(w[v, i]), 'REPLACE')
    at = o.data.attributes.new('zone', 'FLOAT', 'POINT'); at.data.foreach_set('value', region.astype(np.float32))
    # The head and the hair share one picture, side by side.
    uv = o.data.uv_layers.active.data; slots = [m.name for m in o.data.materials]
    for p in o.data.polygons:
        k = slots[p.material_index]
        for l in p.loop_indices:
            if k != 'body': u = uv[l].uv; u.x = (u.x % 1.0 if not 0 <= u.x <= 1 else u.x) * .5 + (.5 if k == 'opacity' else 0)
    lods = []
    for r in (.80, .28, .075):
        c = o.copy(); c.data = o.data.copy(); bpy.context.collection.objects.link(c); m = c.modifiers.new('d', 'DECIMATE'); m.ratio = r; bpy.context.view_layer.update(); e = bpy.data.objects.new('l', bpy.data.meshes.new_from_object(c.evaluated_get(bpy.context.evaluated_depsgraph_get()))); bpy.context.collection.objects.link(e)
        for n in SLOT: e.vertex_groups.new(name=n)
        z = np.empty(len(e.data.vertices), np.float32); e.data.attributes['zone'].data.foreach_get('value', z); e['sway'] = [float(round(x)) * 40 / 255 for x in z]; P = X.coords(e.data); e['occ'] = [float(x) for x in np.clip(.62 + .38 * (P[:, 2] / 1.1), .62, 1)]
        for q in e.data.polygons: q.use_smooth = True
        lods.append(X.arrays(e, {n: i for i, n in enumerate(SLOT)}, {'body': 0, 'head': 1, 'opacity': 2}))
    X.write(f'{ROOT}/Assets/models/person_{len(meta):02d}.sbm', lods, dict(materials=[dict(name=n) for n in ('body', 'head', 'opacity')]))
    legs = np.linalg.norm(rest['L Calf'][:3, 3] - rest['L Thigh'][:3, 3]) + np.linalg.norm(rest['L Foot'][:3, 3] - rest['L Calf'][:3, 3]); inv = {n: np.linalg.inv(rest[n]) for n in BONES}; mine = {}
    
    if who.startswith('Business'): moves[sex]['reins'] = (drive(moves[sex]['sit'][0]), 0., moves[sex]['sit'][2])
    for k, (M, go, l) in moves[sex].items():
        s = legs / l; out = []
        for F in M:
            P = {}
            for i, n in enumerate(BONES):
                m = F[i].copy(); p = PARENT[n]
                if p is None: m[:3, 3] *= s
                else: m[:3, 3] = (P[p] @ inv[p] @ np.append(rest[n][:3, 3], 1))[:3]
                P[n] = m
            D = {n: P[n] @ inv[n] for n in BONES}; D['Spine'] = D['R Hand'] @ about(knuckle['R'][0], knuckle['R'][1] * math.radians(48 if k == 'hand' else -14 if k == 'clap' else 6), mid); out.append([C @ D[n] @ C.T for n in BONES])
        out = np.array(out)
        # Shoes touch the ground at the lowest point of the loop, not a finger above it.
        v = np.c_[np.array([q['p'] for q in [lods[1][0]]])[0], np.ones(len(lods[1][0]))]; I, W = lods[1][0]['i'], lods[1][0]['w'] / 255.; low = min(float((np.einsum('vb,vbij,vj->vi', W, f[I], v))[:, 1].min()) for f in out)
        if k not in ('sit', 'reins'): out[:, :, 1, 3] -= low
        hand = [round(float(x), 3) for x in out[:, IDX['R Hand']].mean(0) @ np.append(C[:3, :3] @ rest['R Hand'][:3, 3], 1)][:3]; mine[k] = dict(at=len(data) // 48, frames=len(out), stride=0. if k in SPOT else round(float(go * s), 4)) | (dict(rate=15, hand=hand) if k in SPOT else {}) | (dict(grip=[round(float(x), 3) for x in out[:, IDX['R Hand']].mean(0) @ np.append(C[:3, :3] @ hold, 1)][:3]) if k == 'hand' else {}); data += out[:, :, :3, :].astype('<f4').tobytes(); print('CLIP', who, k, len(out), 'frames, stride', round(go * s, 2), 'm, lifted', round(-low, 3), 'hip', round(float(out[0][0] @ np.append(C[:3, :3] @ rest['Pelvis'][:3, 3], 1) @ [0, 1, 0, 0]), 2))
    meta.append(dict(name=who, clips=mine))
try:  # The horse and its carriage stay as they are; park_horse.py makes them.
    raw = open(f'{ROOT}/Assets/models/people.clips', 'rb').read(); n = struct.unpack('<I', raw[4:8])[0]
    for p in json.loads(raw[8:8 + n])['people'][12:]:
        for c in p['clips'].values(): a = 8 + n + c['at'] * 48; c['at'] = len(data) // 48; data += raw[a:a + c['frames'] * 22 * 48]
        meta.append(p)
except FileNotFoundError: pass
h = json.dumps(dict(bones=len(BONES), people=meta)).encode(); h += b' ' * (-(len(h) + 8) % 16); open(f'{ROOT}/Assets/models/people.clips', 'wb').write(b'SBC1' + struct.pack('<I', len(h)) + h + data); print('CLIPS', round(len(data) / 1e6, 2), 'MB')
