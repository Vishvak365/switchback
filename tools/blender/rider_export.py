"""Exports one body (BODY=m or f) with its textures and helmets, and with `bikes` as argument all bikes. All files share one bone list."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from rider_build import *; import export as X, bike, hair as H, head as HD
OUT = os.path.join(ROOT, 'Assets/models/'); TEX = os.path.join(SCRATCH, 'baked'); os.makedirs(TEX, exist_ok=True); B = rp.BODY
body, arm, o, G, kb = assemble(); studio(samples=8, res=(64, 64)); bpy.data.objects.remove(body); bpy.data.objects.remove(G); HEAD, FACTS = HD.build(arm, o); H.BROW[:] = [None, None] if B == 'f' else [FACTS['lm'][17:22][::-1], FACTS['lm'][22:27]]
active(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.context.scene.tool_settings.use_uv_select_sync = True; bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(udim_source='CLOSEST_UDIM', rotate=True, scale=True, merge_overlap=True, margin_method='FRACTION', margin=.004, shape_method='CONCAVE'); bpy.ops.object.mode_set(mode='OBJECT')
MG = {k: material(k, *v) for k, v in GEAR.items()}; MH = [MG['hair'], MG['haircore'], MG['elastic']]; pony, HAIR = H.ponytail(arm, MH); bpy.data.objects.remove(pony); bike.bike(); BOTTLE = bike.BOTTLE; rest = gear(arm, only='rest').object('rest', MG); hats = {h: gear(arm, h, 'helmet').object(h, MG) for h in ('vented', 'aero')}
names = [b[0] for b in rp.BONES] + [n + s for s in ('.L', '.R') for n in ('clav', 'uparm', 'forearm', 'hand', 'thigh', 'shank', 'foot', 'toes')] + ['frame', 'wheelF', 'wheelR', 'crank', 'pedalL', 'pedalR', 'steer', 'bottle', 'hair1', 'hair2']; idx = {n: i for i, n in enumerate(names)}
grp = dict(idx, spokesF=idx['wheelF'], spokesR=idx['wheelR'], chain=idx['frame'])
for s in ('.L', '.R'): grp.update({f'fg{i}{k}{s}': idx['hand' + s] for i in range(5) for k in range(3)})
f3 = lambda v: [round(float(x), 5) for x in X.TO_APP @ np.array(v)]; bones = []; par = {b[0]: b[3] for b in rp.BONES}
for s in ('.L', '.R'): par.update({n + s: (p if p in ('chest', 'pelvis') else p + s) for n, _, _, p in rp.SIDE})
for n in names:
    if n in par: b = arm.pose.bones[n]; bones.append(dict(name=n, parent=idx[par[n]] if par[n] else -1, head=f3(b.head), tail=f3(b.tail)))
    else:
        c = {'frame': (0, 0, 0), 'wheelF': FIT['front'], 'wheelR': FIT['rear'], 'crank': FIT['bb']}.get(n)
        if c is None: k = 1 if n == 'pedalL' else -1; a = math.radians(100); c = (k * .112, FIT['bb'][1] - k * FIT['crank'] * math.sin(a), FIT['bb'][2] + k * FIT['crank'] * math.cos(a))
        ha = np.array([0, .292, .956]); crown = np.array(FIT['front']) + ha * .372 + np.array([0, .043, -.013])
        if n == 'steer': bones.append(dict(name=n, parent=idx['frame'], head=f3(crown), tail=f3(crown + ha * .15))); continue
        if n == 'bottle': bones.append(dict(name=n, parent=idx['frame'], head=f3(BOTTLE[0]), tail=f3(BOTTLE[1]))); continue
        if n in HAIR: bones.append(dict(name=n, parent=idx['head'], head=f3(HAIR[n][0]), tail=f3(HAIR[n][1]))); continue
        bones.append(dict(name=n, parent=-1 if n == 'frame' else idx['frame'], head=f3(c), tail=f3(c)))
bpy.context.scene.world.light_settings.distance = .22; allm = dict(GEAR, **bike.COL)
def occlusion(q, hide=()):
    for h in bpy.data.objects: h.hide_render = h in hide
    a = q.data.color_attributes.new('ao', 'FLOAT_COLOR', 'POINT'); q.data.color_attributes.active_color = a; active(q); bpy.context.scene.cycles.samples = 48; bpy.ops.object.bake(type='AO', target='VERTEX_COLORS')
def put(path, parts, ratios, extra=False):
    mats, lods = {}, []; X.EXTRA.clear()
    for r in ratios:
        V, T, base = [], [], 0
        for q in parts:
            c = q.copy(); c.data = q.data.copy(); bpy.context.collection.objects.link(c)
            if r < 1:
                m = c.modifiers.new('d', 'DECIMATE'); m.ratio = r
                if 'spare' in c.vertex_groups: m.vertex_group = 'spare'; m.vertex_group_factor = 1.; m.invert_vertex_group = SPARE
                active(c); bpy.ops.object.modifier_apply(modifier='d')
            k = np.empty(len(c.data.vertices) * 4, np.float32); c.data.color_attributes['ao'].data.foreach_get('color', k); v, t = X.arrays(c, grp, mats, k[::4]); v['m'][:, 1][v['m'][:, 0] == mats.get('eye', 255)] = 200; V.append(v); T.append(t + base); base += len(v); bpy.data.objects.remove(c)
        lods.append((np.concatenate(V), np.concatenate(T)))
    X.write(OUT + path + '.sbm', lods, dict(bones=bones, crankAngle=100, crank=FIT['crank'], wheel=FIT['wheel'], materials=[dict(name=n, color=allm[n][0] if n in allm else (1, 1, 1), roughness=allm[n][1] if n in allm else .6, metallic=allm[n][2] if n in allm else 0) for n in mats]))
    if extra: open(OUT + path + '.rest', 'wb').write(np.concatenate(X.EXTRA).tobytes())
def hairs():
    """Long hair in a tie, and a short cut. Coarser levels are built with fewer, wider cards instead of being decimated."""
    for kind in ('long', 'short'):
        mats, lods = {}, []
        for d in (1, .34, .11):
            V, T, base = [], [], 0
            for q in [H.scalp(arm, HEAD, MH, kind == 'long', d)] + ([H.ponytail(arm, MH, d)[0]] if kind == 'long' else []): v, t = X.arrays(q, grp, mats); V.append(v); T.append(t + base); base += len(v); bpy.data.objects.remove(q)
            lods.append((np.concatenate(V), np.concatenate(T)))
        X.write(OUT + f'hair_{kind}_{B}.sbm', lods, dict(bones=bones, crankAngle=100, crank=FIT['crank'], wheel=FIT['wheel'], materials=[dict(name=n, color=allm[n][0], roughness=allm[n][1], metallic=allm[n][2]) for n in mats]))
SPARE = False
hatl = list(hats.values())
if 'bikes' in sys.argv:
    bpy.data.objects.remove(kb); t = math.radians(100); bb = np.array(FIT['bb']); Rx = np.array([[1, 0, 0], [0, math.cos(t), -math.sin(t)], [0, math.sin(t), math.cos(t)]])
    for kind in bike.KINDS:
        P = bike.bike(kind); V = np.vstack(P.v); g = np.array(P.grp); k = g == 'crank'; V[k] = (V[k] - bb) @ Rx.T + bb
        for s, n in ((1, 'pedalL'), (-1, 'pedalR')): p0 = np.array([0, 0, FIT['crank'] * s]); V[g == n] += Rx @ p0 - p0
        P.v = [V]; q = P.object(kind, bike.colors()); occlusion(q, [o, rest] + hatl); put('bike_' + kind, [q], (1, .26, .06)); bpy.data.objects.remove(q)
else:
    sp = o.vertex_groups.new(name='spare'); rr = np.empty(len(o.data.vertices) * 3, np.float32); o.data.attributes['rest'].data.foreach_get('vector', rr); rr = rr.reshape(-1, 3)
    for i, w in enumerate(np.clip(np.where(rr[:, 2] > 1.44, .16 + 3 * np.clip(rr[:, 2] - 1.60, 0, .3), 1), 0, 1)): sp.add([i], float(w), 'REPLACE')
    occlusion(o, [hats['aero']]); occlusion(HEAD, [hats['aero'], rest]); occlusion(rest, [hats['aero']]); occlusion(hats['vented'], [hats['aero']]); occlusion(hats['aero'], [hats['vented']]); bpy.context.scene.view_settings.view_transform = 'Standard'
    X.bake(o, kit_material(), f'{TEX}/rider_{B}_color.png', 'DIFFUSE'); X.bake(o, kit_material(((1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, 0))), f'{TEX}/rider_{B}_mask.png', 'EMIT', non_color=True); X.bake(o, kit_material(), f'{TEX}/rider_{B}_normal.png', 'NORMAL', non_color=True); o.data.materials.clear(); o.data.materials.append(material('rider', (.5, .5, .5)))
    fm = HD.skin(FACTS); HEAD.data.uv_layers.active_index = 0; X.bake(HEAD, fm, f'{TEX}/head_{B}_color.png', 'DIFFUSE'); X.bake(HEAD, fm, f'{TEX}/head_{B}_normal.png', 'NORMAL', non_color=True); HEAD.data.materials.clear(); HEAD.data.materials.append(material('face', (.5, .5, .5))); put('head_' + B, [HEAD], (.5, .16, .04), True)
    put('rider_' + B, [o, rest], (.42, .13, .035), True); hairs(); [put(f'helmet_{h}_{B}', [q], (.6, .16, .04)) for h, q in hats.items()]
