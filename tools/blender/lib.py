"""Shared helpers for the model build scripts. Run with Blender 5.2: see build.sh."""
import bpy, math, os, sys, struct
import numpy as np
from mathutils import Vector, Matrix, Quaternion
SCRATCH = os.environ['SB_SCRATCH']; ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
HUMAN = os.path.join(SCRATCH, 'human/b/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend')

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
def load(path, names):
    with bpy.data.libraries.load(path) as (a, b): b.objects = [n for n in a.objects if n in names]
    for o in b.objects: bpy.context.collection.objects.link(o)
    return b.objects
def active(o):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
def coords(me):
    a = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', a); return a.reshape(-1, 3)
def set_coords(me, a): me.vertices.foreach_set('co', np.asarray(a, np.float32).ravel()); me.update()
def look(cam, eye, at):
    cam.location = eye; cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler()
def studio(engine='CYCLES', samples=48, res=(900, 900)):
    s = bpy.context.scene; s.render.engine = engine; s.render.resolution_x, s.render.resolution_y = res; s.render.film_transparent = False
    if engine == 'CYCLES':
        p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices()
        for d in p.devices: d.use = d.type == 'METAL'
        s.cycles.device = 'GPU'; s.cycles.samples = samples; s.cycles.use_denoising = True
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True; n = w.node_tree
    sky = n.nodes.new('ShaderNodeTexSky')
    sky.sun_elevation = math.radians(32); sky.sun_rotation = math.radians(140); sky.sun_intensity = .5
    n.nodes['Background'].inputs[1].default_value = .12; n.links.new(sky.outputs[0], n.nodes['Background'].inputs[0])
    s.view_settings.view_transform = 'AgX'
    c = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); bpy.context.collection.objects.link(c); s.camera = c; c.data.lens = 60
    return c
def shot(cam, eye, at, name, lens=60):
    cam.data.lens = lens; look(cam, eye, at); bpy.context.scene.render.filepath = os.path.join(SCRATCH, 'shots', name + '.png'); bpy.ops.render.render(write_still=True)
def material(name, color, rough=.5, metal=0., **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    for k, v in kw.items(): b.inputs[k.replace('_', ' ')].default_value = v
    m.diffuse_color = (*color, 1); return m
