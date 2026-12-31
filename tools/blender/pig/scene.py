"""Студия для превью-рендеров: сумеречный фон, мягкий свет, пол, камера."""
import bpy
import os
from mathutils import Vector
from pig.common import make_mat, empty


def _gradient_world(scene, strength=0.65):
    world = bpy.data.worlds.new("PigPreviewWorld")
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputWorld')
    bg = nt.nodes.new('ShaderNodeBackground')
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    mad = nt.nodes.new('ShaderNodeMath')
    mad.operation = 'MULTIPLY_ADD'
    mad.inputs[1].default_value = 0.5
    mad.inputs[2].default_value = 0.5
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    nt.links.new(tc.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], mad.inputs[0])
    nt.links.new(mad.outputs["Value"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    stops = [
        (0.00, (0.020, 0.014, 0.045)),
        (0.46, (0.060, 0.035, 0.110)),
        (0.56, (0.190, 0.085, 0.200)),
        (0.64, (0.560, 0.230, 0.290)),
        (0.72, (0.640, 0.300, 0.360)),
        (0.82, (0.300, 0.170, 0.400)),
        (1.00, (0.090, 0.070, 0.260)),
    ]
    el = ramp.color_ramp.elements
    el[0].position = stops[0][0]
    el[0].color = (*stops[0][1], 1.0)
    el[1].position = stops[-1][0]
    el[1].color = (*stops[-1][1], 1.0)
    for pos, col in stops[1:-1]:
        e = el.new(pos)
        e.color = (*col, 1.0)
    bg.inputs["Strength"].default_value = strength
    scene.world = world


def _area_light(scene, name, loc, target, energy, color, size, col_name):
    ld = bpy.data.lights.new(name, 'AREA')
    ld.energy = energy
    ld.color = color
    ld.size = size
    try:
        ld.shape = 'DISK'
    except Exception:
        pass
    ob = bpy.data.objects.new(name, ld)
    col_name.objects.link(ob)
    ob.location = loc
    d = Vector(target) - Vector(loc)
    ob.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    return ob


def setup_studio(scene, res=900, fast=False):
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGB'
    scene.render.film_transparent = False
    try:
        scene.view_settings.view_transform = 'AgX'
    except Exception:
        pass
    try:
        scene.view_settings.look = 'AgX - Medium High Contrast'
    except Exception:
        try:
            scene.view_settings.look = 'Medium High Contrast'
        except Exception:
            pass
    scene.view_settings.exposure = 0.35
    try:
        scene.eevee.taa_render_samples = 16 if fast else 64
    except Exception:
        pass
    try:
        scene.eevee.use_shadows = True
        scene.eevee.use_raytracing = False
    except Exception:
        pass

    _gradient_world(scene, strength=0.85)

    # пол — мягкий подиум-диск
    col = bpy.data.collections.new("Preview")
    scene.collection.children.link(col)
    mat_ground = make_mat("PreviewGround", (0.30, 0.22, 0.40), rough=0.82, spec=0.25)
    bpy.ops.mesh.primitive_circle_add(vertices=96, radius=14.0, fill_type='NGON', location=(0, 0, 0.0))
    ground = bpy.context.object
    ground.name = "PreviewGround"
    ground.data.materials.append(mat_ground)
    for c in list(ground.users_collection):
        c.objects.unlink(ground)
    col.objects.link(ground)

    _area_light(scene, "Key", (-2.7, -3.6, 3.4), (0.0, -0.25, 1.05), 520.0, (1.0, 0.90, 0.80), 2.4, col)
    _area_light(scene, "Fill", (3.5, -2.8, 1.9), (0.0, -0.10, 1.05), 130.0, (0.78, 0.83, 1.0), 3.2, col)
    _area_light(scene, "Rim", (1.2, 3.6, 3.0), (0.0, 0.10, 1.15), 620.0, (1.0, 0.74, 0.86), 1.9, col)
    _area_light(scene, "Rim2", (-3.2, 2.6, 2.4), (0.0, 0.10, 1.10), 280.0, (0.70, 0.72, 1.0), 2.2, col)
    _area_light(scene, "FrontLow", (0.2, -3.4, 0.55), (0.0, -0.7, 0.95), 55.0, (1.0, 0.86, 0.84), 1.6, col)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    col.objects.link(cam)
    scene.camera = cam
    cam.data.sensor_width = 36.0
    return cam


VIEWS = [
    ("01_hero_34.png", (2.00, -3.55, 1.42), (0.0, 0.02, 0.80), 55.0),
    ("02_front.png", (0.0, -4.25, 1.02), (0.0, 0.00, 0.80), 58.0),
    ("03_side.png", (4.30, 0.05, 1.02), (0.0, 0.10, 0.80), 55.0),
    ("04_back_34.png", (2.15, 3.60, 1.65), (0.0, 0.12, 0.78), 52.0),
    ("05_back.png", (0.0, 4.40, 1.20), (0.0, 0.10, 0.82), 56.0),
    ("06_face_close.png", (0.62, -2.55, 1.18), (0.0, -0.50, 0.90), 78.0),
]


def look_from(cam, loc, target, lens):
    cam.location = loc
    cam.data.lens = lens
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def render_views(scene, cam, preview_dir, views=None, prefix=""):
    os.makedirs(preview_dir, exist_ok=True)
    for name, loc, target, lens in (views or VIEWS):
        look_from(cam, loc, target, lens)
        scene.render.filepath = os.path.join(os.path.abspath(preview_dir), prefix + name)
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath, flush=True)
