"""Тело-капля (единый скульпт), большой проработанный пятачок, маленькие глаза-бусины,
уши, рог и копыта. Референс — модель из исходного видео: округлое тело-капля с
жировыми складками, крошечные чёрные глазки, огромный розовый пятачок."""
import bpy
import math
import numpy as np
from mathutils import Vector, Euler, Matrix
from mathutils.bvhtree import BVHTree

from pig.common import (RNG, log, srgb, make_mat, empty, quad_mesh, grid_quads,
                        norm3)

SURF = 0.57          # поверхность ELLIPSOID-метабола на единицу size*radius

# ---- ключевые размеры (мировые координаты, лицо смотрит в -Y) ----
SNOUT_C = (0.0, -0.44, 0.865)          # центр пятачка
SNOUT_R = (0.305, 0.245, 0.232)        # полуоси пятачка
NOSTRIL_X = 0.112
NOSTRIL_Z = 0.872
MUZZLE_C = (0.0, 0.875)                # розовое «лицо» вокруг пятачка (x, z)
MUZZLE_R = (0.365, 0.305)
EYE_R = 0.038
EYE_X = 0.176
EYE_Z = 1.088
EAR_X = 0.215
EAR_Y = -0.05
HORN_Y = -0.13


def bvh_from_object(ob):
    me = ob.data
    me.calc_loop_triangles()
    verts = [v.co[:] for v in me.vertices]
    tris = [tuple(t.vertices) for t in me.loop_triangles]
    return BVHTree.FromPolygons(verts, tris)


def ray_hit(bvh, origin, direction, dist=5.0):
    loc, nrm, idx, d = bvh.ray_cast(Vector(origin), Vector(direction).normalized(), dist)
    return loc, nrm


# ============================================================================
#  Тело: метаболы -> единая органическая сетка
# ============================================================================

def _mb_ell(mb, co, half, rot=(0, 0, 0), stiffness=2.0, negative=False):
    el = mb.elements.new(type='ELLIPSOID')
    el.co = co
    el.radius = 1.0
    el.size_x = half[0] / SURF
    el.size_y = half[1] / SURF
    el.size_z = half[2] / SURF
    el.rotation = Euler(rot, 'XYZ').to_quaternion()
    el.stiffness = stiffness
    el.use_negative = negative
    return el


def _mb_sym(mb, co, half, rot=(0, 0, 0), **kw):
    _mb_ell(mb, co, half, rot, **kw)
    _mb_ell(mb, (-co[0], co[1], co[2]), half, (rot[0], -rot[1], -rot[2]), **kw)


def metaballs_to_object(mb_name, res, fill_fn):
    mb = bpy.data.metaballs.new(mb_name)
    mb.resolution = res
    mb.render_resolution = res
    mb.threshold = 0.6
    fill_fn(mb)
    ob = bpy.data.objects.new(mb_name + "_tmp", mb)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.convert(target='MESH')
    res_ob = bpy.context.view_layer.objects.active
    res_ob.name = mb_name
    return res_ob


def _fill_body(mb):
    rad = math.radians
    # ---- единое тело-капля: широкий тяжёлый низ, плавно сужающийся округлый верх
    _mb_ell(mb, (0, 0.00, 0.60), (0.452, 0.452, 0.43))        # основной жировой «шар»
    _mb_ell(mb, (0, 0.00, 0.43), (0.415, 0.412, 0.275))       # свисающее книзу брюхо
    _mb_ell(mb, (0, 0.02, 0.66), (0.442, 0.456, 0.38))        # полнота сзади-снизу
    _mb_ell(mb, (0, 0.05, 0.78), (0.415, 0.428, 0.36))        # круглый зад
    _mb_ell(mb, (0, -0.03, 0.99), (0.385, 0.385, 0.335))      # верхняя часть (слитая с головой)
    _mb_ell(mb, (0, -0.05, 1.205), (0.292, 0.290, 0.225))     # купол головы (капля)
    _mb_ell(mb, (0, -0.32, 0.905), (0.282, 0.230, 0.265))     # лицевая подушка под пятачок
    # ---- ножки-пеньки (крошечные, чуть выглядывают из-под круглого тела)
    for sx in (-1, 1):
        for ly in (-0.195, 0.215):
            _mb_ell(mb, (0.245 * sx, ly, 0.145), (0.086, 0.092, 0.115))
            _mb_ell(mb, (0.248 * sx, ly, 0.062), (0.066, 0.070, 0.062))


def _sstep(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _crease_field(P):
    """Рельеф складок отключён: тело гладкое, без жировых валиков.
    Функция оставлена для совместимости (возвращает нулевые поля)."""
    z = np.zeros(len(P))
    return z, z.copy()


def build_body_mesh(res=0.0100):
    body = metaballs_to_object("Body", res, _fill_body)
    me = body.data
    me.update()
    nv = len(me.vertices)
    co = np.empty(nv * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3).astype(np.float64)
    vn = np.empty(nv * 3, dtype=np.float32)
    try:
        me.vertex_normals.foreach_get("vector", vn)
    except Exception:
        me.vertices.foreach_get("normal", vn)
    vn = vn.reshape(-1, 3).astype(np.float64)
    d, groove = _crease_field(co)
    co = co + vn * d[:, None]
    me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    # вершинное затенение в канавках (умножается на цвет кожи в материале)
    dark = np.clip(groove * 0.86, 0.0, 1.0)
    fold = np.stack([1.0 - 0.30 * dark, 1.0 - 0.42 * dark, 1.0 - 0.38 * dark], axis=1)
    # плавный розовый «пятачковый» градиент на всё лицо (через вершинный тинт)
    px, py, pz = co[:, 0], co[:, 1], co[:, 2]
    rho_p = np.sqrt((px / (MUZZLE_R[0] * 1.02)) ** 2 + ((pz - MUZZLE_C[1]) / (MUZZLE_R[1] * 1.02)) ** 2)
    t = (1.0 - _sstep(rho_p, 0.90, 1.12)) * _sstep(-py, 0.26, 0.40)
    pink_lin = np.array([0.95, 0.42, 0.52])
    tint = 1.0 - t[:, None] * (1.0 - pink_lin[None, :])
    rgb = np.clip(tint * fold, 0.0, 1.2)
    cols = np.ones((nv, 4), dtype=np.float32)
    cols[:, :3] = rgb
    ca = me.color_attributes.new(name="Col", type='FLOAT_COLOR', domain='POINT')
    ca.data.foreach_set("color", cols.ravel())
    bmin = co.min(axis=0)
    bmax = co.max(axis=0)
    log("body: folds max depth %.3f, verts %d, bbox x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f]"
        % (float(np.abs(d).max()), nv, bmin[0], bmax[0], bmin[1], bmax[1], bmin[2], bmax[2]))
    return body


def assign_body_materials(body, mats):
    """mats: [undercoat, muzzle_skin]. Розовая кожа вокруг пятачка — «лицо»."""
    me = body.data
    F = len(me.polygons)
    cen = np.empty(F * 3, dtype=np.float32)
    me.polygons.foreach_get("center", cen)
    cen = cen.reshape(F, 3).astype(np.float64)
    x, y, z = cen[:, 0], cen[:, 1], cen[:, 2]
    for mt in mats:
        me.materials.append(mt)
    me.update()


# ============================================================================
#  Пятачок — большой, проработанный
# ============================================================================

def _fill_snout(mb):
    rad = math.radians
    # большая толстая подушка пятачка, уходящая в лицо
    _mb_ell(mb, (0.0, -0.350, 0.865), (0.275, 0.170, 0.205), rot=(rad(-6), 0, 0))
    _mb_ell(mb, SNOUT_C, (SNOUT_R[0], SNOUT_R[1], SNOUT_R[2]), rot=(rad(-6), 0, 0))
    # глубокие овальные ноздри
    for sx in (-1, 1):
        _mb_ell(mb, (NOSTRIL_X * sx, -0.657, NOSTRIL_Z), (0.052, 0.108, 0.066),
                rot=(rad(-6), 0, rad(10 * sx)), negative=True)


def build_snout(mat_skin, mat_nostril, parent):
    ob = metaballs_to_object("SnoutDisc", 0.0040, _fill_snout)
    me = ob.data
    nv = len(me.vertices)
    co = np.empty(nv * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3).astype(np.float64)
    vn = np.empty(nv * 3, dtype=np.float32)
    try:
        me.vertex_normals.foreach_get("vector", vn)
    except Exception:
        me.vertices.foreach_get("normal", vn)
    vn = vn.reshape(-1, 3).astype(np.float64)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    # проработка: вертикальная бороздка-фильтр между ноздрями и книзу,
    # лёгкие «пупырышки» кожи и мягкие валики у ноздрей
    front = _sstep(-y, 0.52, 0.62)
    phil = np.exp(-(x / 0.020) ** 2) * _sstep(z, 0.70, 0.78) * (1.0 - _sstep(z, 0.80, 0.86)) * front
    dimple = (np.sin(23.0 * x + 1.3) * np.sin(21.0 * z + 0.4)
              + 0.6 * np.sin(37.0 * x + 2.0 * z + 1.1))
    rim = np.zeros(nv)
    for sx in (-1, 1):
        rn = np.sqrt(((x - NOSTRIL_X * sx) / 0.090) ** 2 + ((z - NOSTRIL_Z) / 0.112) ** 2)
        rim += np.exp(-((rn - 1.08) / 0.20) ** 2)
    disp = -0.010 * phil + 0.0013 * dimple * front + 0.0030 * rim * front
    co = co + vn * disp[:, None]
    me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    # вершинное затемнение внутри ноздрей и в фильтре
    cols = np.ones((nv, 4), dtype=np.float32)
    dk = np.clip(0.55 * phil, 0.0, 0.6)
    cols[:, 0] = 1.0 - 0.25 * dk
    cols[:, 1] = 1.0 - 0.42 * dk
    cols[:, 2] = 1.0 - 0.36 * dk
    ca = me.color_attributes.new(name="Col", type='FLOAT_COLOR', domain='POINT')
    ca.data.foreach_set("color", cols.ravel())

    F = len(me.polygons)
    cen = np.empty(F * 3, dtype=np.float32)
    me.polygons.foreach_get("center", cen)
    cen = cen.reshape(F, 3).astype(np.float64)
    fx, fy, fz = cen[:, 0], cen[:, 1], cen[:, 2]
    n = np.zeros(F, dtype=np.int32)
    for sx in (-1, 1):
        nd = ((fx - NOSTRIL_X * sx) / 0.055) ** 2 + ((fz - NOSTRIL_Z) / 0.071) ** 2
        n[(nd < 1.0) & (fy < -0.58)] = 1
    me.materials.append(mat_skin)
    me.materials.append(mat_nostril)
    me.polygons.foreach_set("material_index", n)
    me.update()
    ob.parent = parent
    return ob


# ============================================================================
#  Маленькие глаза-бусины
# ============================================================================

def eye_frames(bvh):
    """Маленькие чёрные глазки по обе стороны над пятачком."""
    res = []
    for sx in (-1.0, 1.0):
        loc, nrm = ray_hit(bvh, (sx * EYE_X, -2.0, EYE_Z), (0, 1, 0), 2.5)
        if loc is None:
            loc = Vector((sx * EYE_X, -0.44, EYE_Z))
        n = Vector((nrm[0], nrm[1], nrm[2])) if nrm is not None else Vector((sx * 0.35, -1.0, 0.15)).normalized()
        n.normalize()
        res.append((sx, loc, n))
    return res


def _sphere_mesh(name, center, r, segs=20, rings=12, mat=None, parent=None):
    verts = [Vector(center) + Vector((0, 0, r))]
    for i in range(1, rings):
        ph = math.pi * i / rings
        for j in range(segs):
            th = 2 * math.pi * j / segs
            verts.append(Vector(center) + Vector((r * math.sin(ph) * math.cos(th),
                                                  r * math.sin(ph) * math.sin(th),
                                                  r * math.cos(ph))))
    last = len(verts)
    verts.append(Vector(center) + Vector((0, 0, -r)))
    tris_top = [(0, 1 + j, 1 + (j + 1) % segs) for j in range(segs)]
    base = 1 + (rings - 2) * segs
    tris_bot = [(last, base + (j + 1) % segs, base + j) for j in range(segs)]
    mid_q = []
    for i in range(rings - 2):
        for j in range(segs):
            a = 1 + i * segs + j
            b = 1 + i * segs + (j + 1) % segs
            c = 1 + (i + 1) * segs + (j + 1) % segs
            d = 1 + (i + 1) * segs + j
            mid_q.append((a, b, c, d))
    V = np.array([v[:] for v in verts])
    me = bpy.data.meshes.new(name)
    me.from_pydata(V.tolist(), [], tris_top + mid_q + tris_bot)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()
    if mat:
        me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    return ob


def build_bead_eyes(frames, radius, mat_eye, mat_glint, parent):
    """Крошечные матовые чёрные глазки-бусины без бликов. Возвращает (объекты, центры)."""
    objs = []
    centers = []
    for sx, loc, n in frames:
        tag = "L" if sx < 0 else "R"
        C = loc + n * (radius * 0.42)
        centers.append(C)
        eye = _sphere_mesh("Eye" + tag, C, radius, segs=24, rings=14, mat=mat_eye, parent=parent)
        objs.append(eye)
    return objs, centers


# ============================================================================
#  Уши — маленькие, розовые внутри
# ============================================================================

EAR_L = 0.255
EAR_W = 0.108
EAR_CUP = 0.52


def ear_local(u, v):
    """Параметрическая поверхность уха в локальных координатах (x — поперёк, y — назад, z — вдоль)."""
    u = np.asarray(u, dtype=np.float64)
    v = np.asarray(v, dtype=np.float64)
    hw = EAR_W * np.sin(np.pi * np.clip(0.06 + 0.94 * v, 0.0, 1.0)) ** 0.60 * (1.0 - 0.22 * v)
    hw = hw * (1.0 + 0.10 * np.abs(u) ** 2)
    x = u * hw
    cup = -EAR_CUP * (u * u) * hw
    bend = -0.10 * (v ** 2.5)
    y = cup + bend
    z = EAR_L * v
    return np.stack([x, y, z], axis=-1)


def ear_normal_local(u, v, du=1e-3, dv=1e-3):
    pu = ear_local(u + du, v) - ear_local(u - du, v)
    pv = ear_local(u, v + dv) - ear_local(u, v - dv)
    n = np.cross(pu, pv)
    return norm3(n)  # указывает примерно в -Y (внутренняя сторона)


def ear_frames(bvh):
    res = []
    for sx in (-1.0, 1.0):
        loc, _ = ray_hit(bvh, (sx * EAR_X, EAR_Y, 3.0), (0, 0, -1), 3.0)
        z = loc.z if loc is not None else 1.33
        base = Vector((sx * EAR_X, EAR_Y, z - 0.040))
        rot = Euler((-0.24, sx * 0.48, -sx * 0.30), 'XYZ')
        res.append((sx, base, rot))
    return res


def build_ears(frames, mat_inner, mat_outer, parent):
    out = []
    R, C = 24, 15
    vv = np.linspace(0.0, 1.0, R)
    uu = np.linspace(-1.0, 1.0, C)
    for sx, base, rot in frames:
        tag = "L" if sx < 0 else "R"
        ear = empty("Ear" + tag, parent, loc=base, rot=rot)
        U, V = np.meshgrid(uu, vv)
        P = ear_local(U, V).reshape(-1, 3)
        Q = grid_quads(R, C, wrap_c=False)
        ob = quad_mesh("Ear%s_Skin" % tag, P, Q, mats=[mat_inner, mat_outer], parent=ear)
        mod = ob.modifiers.new("solid", 'SOLIDIFY')
        mod.thickness = 0.020
        mod.offset = 1.0
        mod.material_offset = 1
        mod.material_offset_rim = 1
        mod.use_even_offset = True
        out.append((ear, sx, tag))
    return out


# ============================================================================
#  Рог — жёлтый с оранжевой спиральной лентой
# ============================================================================

HORN_LEN = 0.50
HORN_R0 = 0.080
HORN_DIR = Vector((0.0, -0.15, 1.0)).normalized()


def horn_frame(bvh):
    loc, _ = ray_hit(bvh, (0.0, HORN_Y, 3.0), (0, 0, -1), 3.0)
    z = loc.z if loc is not None else 1.39
    base = Vector((0.0, HORN_Y, z - 0.045))
    return base


def build_horn(base, mat_gold, mat_orange, parent):
    NS, NR = 56, 44
    ts = np.linspace(0.0, 1.0, NR + 1)
    th = np.linspace(0.0, 2.0 * np.pi, NS, endpoint=False)
    T, TH = np.meshgrid(ts, th, indexing='ij')          # (NR+1, NS)
    curve = Vector((0.0, 0.05, 0.0))
    axis0 = HORN_DIR
    e1 = Vector((1.0, 0.0, 0.0))
    C = np.zeros((NR + 1, 3))
    e2s = np.zeros((NR + 1, 3))
    for i, t in enumerate(ts):
        p = base + axis0 * (HORN_LEN * t) + curve * (t * t)
        tang = (axis0 + curve * (2.0 * t)).normalized()
        e2 = tang.cross(e1).normalized()
        C[i] = p[:]
        e2s[i] = e2[:]
    base_r = HORN_R0 * (1.0 - T) ** 0.86 + 0.0040
    twist = 3.2
    phase = 2.0 * TH + 2.0 * np.pi * twist * T
    env = np.clip(T / 0.05, 0.0, 1.0)
    flutes = 1.0 + env * (0.032 * np.sin(phase) + 0.010 * np.sin(2.0 * phase + 0.7))
    flutes = flutes * (1.0 + 0.010 * np.sin(11.0 * TH + 2.0 * np.pi * 9.0 * T))
    R = base_r * flutes
    c1 = np.cos(TH)[:, :, None]
    s2 = np.sin(TH)[:, :, None]
    e1_np = np.array([1.0, 0.0, 0.0])
    V = (C[:, None, :] + R[:, :, None] * (c1 * e1_np[None, None, :] + s2 * e2s[:, None, :])).reshape(-1, 3)
    Q = grid_quads(NR + 1, NS, wrap_c=True)
    fm = (np.sin(phase) > 0.45).astype(np.int32)
    fm = fm[:NR, :].ravel()
    ob = quad_mesh("Horn", V, Q, mats=[mat_gold, mat_orange], face_mat=fm, parent=parent)
    return ob


# ============================================================================
#  Копытца — маленькие, аккуратные
# ============================================================================

FOOT_POS = [(-0.248, -0.200, "FL"), (0.248, -0.200, "FR"), (-0.248, 0.210, "BL"), (0.248, 0.210, "BR")]


def _toe_mesh(name, cx, cy, toe_sign, ax=0.040, ay=0.072, H=0.084, mat=None, parent=None,
              y_shift=-0.008, ridges=13.0, shift=0.030):
    NA, NZ = 26, 10
    th = np.linspace(0.0, 2.0 * np.pi, NA, endpoint=False)
    s = np.linspace(0.0, 1.0, NZ + 1)
    TH, S = np.meshgrid(th, s, indexing='ij')             # (NA, NZ+1)
    shape = 1.0 - 0.15 * np.cos(TH)
    ridge = 1.0 + 0.014 * np.sin(TH * ridges + 0.4 * np.sin(TH * 4.0))
    fz = 0.86 + 0.14 * np.sin(np.pi * np.clip(S * 1.3 + 0.30, 0.0, 1.0)) * (1.0 - 0.32 * S)
    fz = fz * ridge
    X = cx + toe_sign * shift + ax * np.sin(TH) * shape * fz
    Y = cy + y_shift - ay * np.cos(TH) * fz
    Z = H * S
    top_taper = 1.0 - 0.18 * np.clip((S - 0.55) / 0.45, 0.0, 1.0)
    X = cx + toe_sign * shift + (X - cx - toe_sign * shift) * top_taper
    Y = cy + y_shift + (Y - cy - y_shift) * top_taper
    V = np.stack([X, Y, Z], axis=-1).reshape(-1, 3)
    quads = []
    for i in range(NA):
        i2 = (i + 1) % NA
        for j in range(NZ):
            a = i * (NZ + 1) + j
            b = i2 * (NZ + 1) + j
            c = i2 * (NZ + 1) + j + 1
            d = i * (NZ + 1) + j + 1
            quads.append((a, d, c, b))
    Q = np.array(quads, dtype=np.int32)
    return quad_mesh(name, V, Q, mats=[mat] if mat else None, parent=parent)


def build_hooves(mat_hoof, mat_dew, parent):
    objs = []
    for cx, cy, tag in FOOT_POS:
        for sign in (-1.0, 1.0):
            t = _toe_mesh("Toe", cx, cy, sign, mat=mat_hoof, parent=parent)
            objs.append(t)
        for sign in (-1.0, 1.0):
            d = _toe_mesh("Dew", cx + sign * 0.014, cy + 0.052, sign, ax=0.014, ay=0.022,
                          H=0.032, mat=mat_dew, parent=parent, y_shift=0.0, ridges=3.0, shift=0.018)
            d.location = (0.0, 0.0, 0.074)
            objs.append(d)
    return objs
