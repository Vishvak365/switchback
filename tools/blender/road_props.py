"""What stands beside a road out of town: utility pole, traffic light, route sign, speed limit, street light, hydrant, mailbox. Cars are in cars.py. Origin on the ground, front towards -Z in the app (-Y here)."""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
from props import *; import park_props as K
K.LOOK.update(timber=((.16, .125, .095), .9), steel=((.42, .43, .45), .48), glassdark=((.012, .014, .016), .08), tire=((.018, .018, .019), .85), trim=((.022, .022, .023), .6), rim=((.46, .47, .48), .35), headlamp=((.80, .82, .84), .2), tail=((.36, .012, .010), .3), signblack=((.014, .014, .015), .5), yellow=((.72, .42, .02), .45), sred=((.50, .012, .012), .3), samber=((.55, .28, .01), .3), sgreen=((.01, .42, .20), .3), hydrant=((.62, .07, .03), .45), mail=((.018, .05, .16), .45), ceramic=((.30, .28, .26), .4),
    paint_white=((.72, .72, .70), .28), paint_black=((.012, .012, .013), .22), paint_silver=((.40, .41, .42), .30), paint_grey=((.085, .09, .095), .28), paint_blue=((.020, .055, .15), .26), paint_red=((.26, .014, .012), .26))
UP = (0, 0, 1); mat, obj, word = K.mat, K.obj, K.word
def cobj(P, n, sharp=38): return obj(P, n, sharp)
def pole(seg):
    P = Parts(); G = 'frame'; P.lathe([(0, .165), (10.9, .115), (10.95, .10), (10.96, .001)], (0, 0, 0), 'timber', G, seg=seg // 2, axis=UP); P.box((0, -.17, 10.2), (1.2, .05, .06), 'timber', G, bevel=.1)
    for x in (-1.1, -.55, .55, 1.1): P.lathe([(0, .03), (.05, .05), (.09, .035), (.14, .05), (.18, .02), (.19, .001)], (x, -.17, 10.26), 'ceramic', G, seg=8, axis=UP)
    P.lathe([(0, .001), (.02, .22), (.80, .24), (.86, .20), (.90, .001)], (0, .42, 8.6), 'steel', G, seg=16, axis=UP); [P.box((0, .22, z), (.05, .10, .03), 'steel', G) for z in (8.8, 9.3)]; P.box((0, -.02, 7.0), (.10, .22, .05), 'steel', G); return cobj(P, 'pole')
def head(P, c, turn=0.):
    """A traffic light, three lamps with visors. It looks towards -Y."""
    G = 'frame'; x, y, z = c; P.box((x, y, z), (.17, .10, .50), 'signblack', G, bevel=.08); P.box((x, y + .02, z), (.26, .012, .62), 'signblack', G, bevel=.03)
    for dz, m in ((.33, 'sred'), (0, 'samber'), (-.33, 'sgreen')):
        P.lathe([(0, .11), (.02, .09), (.03, .001)], (x, y - .10, z + dz), m, G, seg=16, axis=(0, -1, 0)); a = np.linspace(-.5, math.pi + .5, 14); P.grid([[(x + math.cos(t) * .125, q, z + dz + math.sin(t) * .125) for t in a] for q in (y - .10, y - .30)], 'signblack', G, close_u=False)
def mast(seg):
    """Stands on the right-hand kerb; the arm reaches left over the road."""
    P = Parts(); G = 'frame'; P.lathe([(0, .26), (.05, .26), (.06, .15), (6.6, .10), (6.64, .001)], (0, 0, 0), 'steel', G, seg=seg // 2, axis=UP); P.tube([(0, 0, 5.8), (-1.5, 0, 6.15), (-4, 0, 6.35), (-7.2, 0, 6.42)], [.085, .075, .06, .045], 'steel', G, seg=12); head(P, (-3.4, -.12, 5.95)); head(P, (-6.7, -.12, 6.0)); head(P, (.02, -.28, 3.2)); return cobj(P, 'mast')
def light(seg):
    P = Parts(); G = 'frame'; P.lathe([(0, .20), (.04, .20), (.05, .10), (8.4, .06)], (0, 0, 0), 'steel', G, seg=seg // 2, axis=UP); P.tube([(0, 0, 8.2), (-.4, 0, 8.75), (-1.2, 0, 9.0), (-2.1, 0, 9.05)], [.05, .045, .04, .035], 'steel', G, seg=10); P.box((-2.4, 0, 9.03), (.36, .13, .06), 'steel', G, bevel=.3); P.box((-2.45, 0, 8.965), (.22, .09, .012), 'globe', G, bevel=.2); return cobj(P, 'light')
def plate(P, w, h, z, m, y=-.036): P.box((0, y, z), (w, .004, h), m, 'frame', bevel=.02)
def post(P, h): P.box((0, 0, h / 2), (.028, .028, h / 2), 'steel', 'frame', bevel=.1)
def shield(seg):
    P = Parts(); G = 'frame'; post(P, 2.75); plate(P, .305, .305, 2.42, 'signblack'); a = [(-.235, 2.60), (-.11, 2.655), (0, 2.63), (.11, 2.655), (.235, 2.60), (.265, 2.47), (.235, 2.33), (.14, 2.23), (0, 2.17), (-.14, 2.23), (-.235, 2.33), (-.265, 2.47)]
    P.add([(0, -.0425, 2.42)] + [(x, -.0425, z) for x, z in a], [(0, i + 1, (i + 1) % 12 + 1) for i in range(12)], [(0, 0)] * 36, 'signwhite', G); word(P, '9W', .27, (0, -.046, 2.405)); plate(P, .305, .15, 2.90, 'signwhite'); word(P, 'NORTH', .15, (0, -.042, 2.90)); return cobj(P, 'shield')
def limit(seg):
    P = Parts(); G = 'frame'; post(P, 2.7); plate(P, .305, .38, 2.30, 'signwhite'); y = -.042
    for a, b, c, d in ((-.285, .285, 2.645, 2.655), (-.285, .285, 1.945, 1.955), (-.285, -.275, 1.95, 2.65), (.275, .285, 1.95, 2.65)): P.add([(a, y, c), (b, y, c), (b, y, d), (a, y, d)], [(0, 1, 2, 3)], [(0, 0)] * 4, 'ink', G)
    word(P, 'SPEED', .135, (0, y, 2.565)); word(P, 'LIMIT', .135, (0, y, 2.435)); word(P, '40', .40, (0, y, 2.165)); return cobj(P, 'limit')
def hydrant(seg):
    P = Parts(); G = 'frame'; P.lathe([(0, .15), (.04, .15), (.05, .10), (.50, .10), (.52, .13), (.56, .13), (.58, .10), (.66, .075), (.70, .03), (.74, .03), (.75, .001)], (0, 0, 0), 'hydrant', G, seg=16, axis=UP); [P.lathe([(0, .055), (.14, .055), (.15, .065), (.19, .065), (.20, .001)], (0, 0, .42), 'hydrant', G, seg=10, axis=a) for a in ((1, 0, 0), (-1, 0, 0), (0, -1, 0))]; return cobj(P, 'hydrant')
def mailbox(seg):
    P = Parts(); G = 'frame'; [P.box((x, y, .10), (.03, .03, .10), 'mail', G) for x in (-.2, .2) for y in (-.18, .18)]; a = np.linspace(0, math.pi, 12); pr = [(.27, .18)] + [(math.cos(t) * .27, 1.0 + math.sin(t) * .27) for t in a] + [(-.27, .18)]; P.grid([[(x, y, z) for x, z in pr] for y in (-.26, .26)], 'mail', G, caps=(True, True)); P.box((0, -.262, .95), (.16, .006, .10), 'signwhite', G, bevel=.05); return cobj(P, 'mailbox')
THINGS = [('road_pole', pole), ('road_mast', mast), ('road_light', light), ('road_shield', shield), ('road_limit', limit), ('road_hydrant', hydrant), ('road_mailbox', mailbox)]
if __name__ == '__main__':
    clear(); studio(samples=24, res=(1600, 800)); show = []; x = 0
    for n, f in THINGS: o = f(24); finish(n, [o], ratios=[1, .30]); x += 1.8; o.location.x = x; show.append(o)
    c = bpy.context.scene.camera
    for q in bpy.data.objects: q.hide_render = False
    g = bpy.data.meshes.new('g'); g.from_pydata([(-30, -40, 0), (80, -40, 0), (80, 40, 0), (-30, 40, 0)], [], [(0, 1, 2, 3)]); g.materials.append(material('ground', (.22, .22, .22), .9)); bpy.context.collection.objects.link(bpy.data.objects.new('g', g)); X = {o.name.split('.')[0]: o.location.x for o in show}
    shot(c, (6.5, -13, 1.8), (6.8, 0, 4.2), 'road_things', 24)
