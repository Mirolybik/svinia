"""
Свинья-единорог — скульптурная модель для Blender 5.x.

Запуск (из корня проекта):
  DISPLAY=:0 blender --background --factory-startup --python tools/blender/build_pig.py -- \
      --out assets/model_src/pig_unicorn.blend --preview docs/model_preview [--nofur] [--fast] [--res 900]

Модель строится «с нуля», без компоновки из готовых примитивов:
  * туловище-капля, голова и ножки — единая органическая сетка (метаболы -> меш) с жировыми складками,
  * пятачок — отдельная скульптурная деталь с выдавленными ноздрями и бугристой кожей,
  * глаза — крошечные чёрные бусины с искоркой-бликом,
  * уши — маленькие гнутые чашевидные поверхности с розовой кожей и пушком,
  * рог — витой конус с рельефной спиралью и оранжевой лентой,
  * крылья — четыре полупрозрачных перепончатых крыла стрекозы с сетью жилок,
  * грива — короткая радужная полоса на затылке, хвост — маленький закрученный хвостик,
  * тело — короткий бархатный пушок из тысяч отдельных ворсинок,
  * копыта — раздвоенные, с рёбрами кератина и прибылыми пальцами.
"""
import os
import sys
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import bpy
from mathutils import Vector, Matrix

from pig.common import RNG, log, make_mat, empty
from pig import body as B
from pig import wings as W
from pig import fur as F
from pig import scene as S


def make_materials(tex_dir):
    def tp(name):
        return os.path.join(tex_dir, name)

    M = {}
    # светлая сиренево-белая «кожа» тела (складки затемняются вершинными цветами)
    M["undercoat"] = make_mat("BodyUndercoat", (0.930, 0.885, 0.940), rough=0.68, sss=0.12,
                              sheen=0.18, bump_path=tp("fur_grain.png"), bump_strength=0.30, bump_scale=2.2,
                              vcol_tint=True)
    M["snout"] = make_mat("SnoutSkin", (0.915, 0.595, 0.700), rough=0.40, sss=0.16, coat=0.26,
                          coat_rough=0.22, bump_path=tp("snout_bump.png"), bump_strength=0.45,
                          bump_scale=2.6, vcol_tint=True)
    M["nostril"] = make_mat("Nostril", (0.30, 0.10, 0.17), rough=0.55, sss=0.05)
    M["eye"] = make_mat("Eye", (0.010, 0.010, 0.012), rough=0.96, spec=0.0, coat=0.0, sheen=0.0,
                        double_sided=True)
    M["glint"] = make_mat("EyeGlint", (1.0, 1.0, 1.0), rough=0.3, emission=((1.0, 1.0, 1.0), 3.5))
    M["ear_inner"] = make_mat("EarInner", (0.90, 0.46, 0.62), rough=0.50, sss=0.18,
                              bump_path=tp("fur_grain.png"), bump_strength=0.15, bump_scale=2.4)
    M["ear_outer"] = make_mat("EarOuter", (0.935, 0.870, 0.940), rough=0.68, sss=0.10)
    M["hoof"] = make_mat("Hoof", (0.86, 0.66, 0.74), rough=0.26, coat=0.35, coat_rough=0.10, sss=0.10)
    M["dew"] = make_mat("Dewclaw", (0.82, 0.62, 0.70), rough=0.32)
    M["horn_gold"] = make_mat("HornGold", (0.99, 0.84, 0.42), rough=0.34, metal=0.12, coat=0.25, coat_rough=0.15)
    M["horn_orange"] = make_mat("HornOrange", (0.95, 0.55, 0.10), rough=0.36, metal=0.10, coat=0.25, coat_rough=0.15)
    M["hair"] = make_mat("Hair", (1.0, 1.0, 1.0), rough=0.40, spec=0.45, sheen=0.22, vcol=True, double_sided=True)
    M["wing"] = make_mat("DragonflyWing", (1.0, 1.0, 1.0), rough=0.16, spec=0.70, coat=0.30,
                         coat_rough=0.06, tex_path=tp("wing_membrane.png"), tex_alpha=True,
                         double_sided=True)
    return M


def build_all(args, M):
    root = empty("PigUnicorn")

    body = B.build_body_mesh()
    B.assign_body_materials(body, [M["undercoat"]])
    body.parent = root
    log("body mesh done")

    bvh = B.bvh_from_object(body)
    snout = B.build_snout(M["snout"], M["nostril"], root)
    log("snout done")

    frames = B.eye_frames(bvh)
    eye_objs, eye_centers = B.build_bead_eyes(frames, B.EYE_R, M["eye"], M["glint"], root)
    log("eyes done")

    eframes = B.ear_frames(bvh)
    ears = B.build_ears(eframes, M["ear_inner"], M["ear_outer"], root)
    log("ears done")
    horn = B.build_horn(B.horn_frame(bvh), M["horn_gold"], M["horn_orange"], root)
    log("horn done")
    hooves = B.build_hooves(M["hoof"], M["dew"], root)
    log("hooves done")
    wings = W.build_wings(bvh, M["wing"], root, root)
    log("wings done")

    if not args["nofur"]:
        F.build_body_fur(body, eye_centers, M["hair"], root, n=args["furn"])
        log("body fur done")
        F.build_ear_fur(ears, M["hair"])
        log("ear fur done")
        mane, _ = F.build_mane(bvh, M["hair"], root)
        log("mane done")
        tail, _ = F.build_tail(bvh, M["hair"], root)
        log("tail done")
    return root


def stats():
    dg = bpy.context.evaluated_depsgraph_get()
    tris = 0
    verts = 0
    for o in bpy.context.scene.objects:
        if o.type != 'MESH' or o.name.startswith("Preview"):
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        verts += len(me.vertices)
        ev.to_mesh_clear()
    log("TOTAL verts %d, tris %d" % (verts, tris))


def add_game_decimate(ratio):
    """Облегчение тяжёлых мешей для игрового GLB (модификаторы применяются при экспорте)."""
    if ratio is None or ratio >= 0.999:
        return
    for name, r in (("Body", ratio), ("SnoutDisc", min(1.0, ratio + 0.25)), ("Horn", 0.5),
                    ("EarL_Skin", 0.6), ("EarR_Skin", 0.6)):
        ob = bpy.data.objects.get(name)
        if ob is None or ob.type != 'MESH':
            continue
        mod = ob.modifiers.new("game_decimate", 'DECIMATE')
        mod.ratio = r
        log("decimate %s: %.2f" % (name, r))


def export_glb(root, path):
    bpy.ops.object.select_all(action='DESELECT')
    todo = [root]
    while todo:
        o = todo.pop()
        o.select_set(True)
        todo.extend(o.children)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    kw = dict(filepath=os.path.abspath(path), export_format='GLB',
              use_selection=True, export_apply=True, export_yup=True,
              export_animations=False)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color='MATERIAL', **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    log("EXPORTED", path)


def main():
    argv = sys.argv
    args_list = argv[argv.index("--") + 1:] if "--" in argv else []
    args = {"out": "assets/model_src/pig_unicorn.blend", "preview": "docs/model_preview",
            "nofur": False, "fast": False, "res": 900, "views": None, "export": None,
            "norender": False, "furn": 17000, "decimate": None}
    i = 0
    while i < len(args_list):
        a = args_list[i]
        if a == "--out":
            args["out"] = args_list[i + 1]; i += 2
        elif a == "--preview":
            args["preview"] = args_list[i + 1]; i += 2
        elif a == "--nofur":
            args["nofur"] = True; i += 1
        elif a == "--fast":
            args["fast"] = True; i += 1
        elif a == "--res":
            args["res"] = int(args_list[i + 1]); i += 2
        elif a == "--views":
            args["views"] = args_list[i + 1].split(","); i += 2
        elif a == "--export":
            args["export"] = args_list[i + 1]; i += 2
        elif a == "--norender":
            args["norender"] = True; i += 1
        elif a == "--furn":
            args["furn"] = int(args_list[i + 1]); i += 2
        elif a == "--decimate":
            args["decimate"] = float(args_list[i + 1]); i += 2
        else:
            i += 1

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    tex_dir = os.path.join(PROJECT_DIR, "assets", "model_src", "textures")
    M = make_materials(tex_dir)
    root = build_all(args, M)
    if args["decimate"] is not None:
        add_game_decimate(args["decimate"])
    bpy.context.view_layer.update()
    stats()

    cam = S.setup_studio(scene, res=args["res"], fast=args["fast"])

    out_blend = os.path.abspath(args["out"])
    os.makedirs(os.path.dirname(out_blend), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out_blend)
    log("SAVED_BLEND", out_blend)

    if args["export"]:
        export_glb(root, args["export"])

    if not args["norender"]:
        views = S.VIEWS
        if args["views"]:
            views = [v for v in S.VIEWS if any(k in v[0] for k in args["views"])]
        S.render_views(scene, cam, args["preview"], views=views)


if __name__ == "__main__":
    main()
