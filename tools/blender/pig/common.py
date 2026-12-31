"""Общие утилиты генератора модели: материалы, меши из numpy-массивов, пряди волос."""
import bpy
import math
import os
import time
import numpy as np
from mathutils import Vector

RNG = np.random.default_rng(20261231)
T0 = time.time()


def log(*a):
    print("[pig %6.1fs]" % (time.time() - T0), *a, flush=True)


def srgb(r, g, b):
    def c(v):
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c(r), c(g), c(b))


def srgb_np(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def make_mat(name, color, rough=0.5, metal=0.0, spec=0.5, sss=0.0, coat=0.0,
             sheen=0.0, emission=None, vcol=False, tex_path=None, bump_path=None,
             bump_strength=0.3, double_sided=False, coat_rough=0.03, alpha=1.0,
             bump_scale=3.0, vcol_tint=False, tex_alpha=False):
    """Материал на Principled BSDF. color — sRGB 0..1."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    lin = srgb(*color)
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    for key, val in (("Specular IOR Level", spec), ("Subsurface Weight", sss),
                     ("Coat Weight", coat), ("Coat Roughness", coat_rough),
                     ("Sheen Weight", sheen), ("Sheen Roughness", 0.5),
                     ("Alpha", alpha)):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = val
    if emission is not None:
        ecol, estrength = emission
        elin = srgb(*ecol)
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*elin, 1.0)
            bsdf.inputs["Emission Strength"].default_value = estrength
    if vcol:
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    if vcol_tint:
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[6].default_value = (*lin, 1.0)
        nt.links.new(vc.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    if tex_path and os.path.exists(tex_path):
        img = bpy.data.images.load(tex_path)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if tex_alpha:
            nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
            try:
                m.surface_render_method = 'BLENDED'
            except Exception:
                pass
            try:
                m.blend_method = 'BLEND'
            except Exception:
                pass
            m.use_transparency_overlap = False
            m.use_transparent_shadow = True
    if bump_path and os.path.exists(bump_path):
        img = bpy.data.images.load(bump_path)
        img.colorspace_settings.name = 'Non-Color'
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.extension = 'REPEAT'
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        if isinstance(bump_scale, (int, float)):
            bump_scale = (bump_scale, bump_scale, bump_scale)
        mp.inputs["Scale"].default_value = bump_scale
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = bump_strength
        nt.links.new(tex.outputs["Color"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    m.use_backface_culling = not double_sided
    m.diffuse_color = (*lin, 1.0)
    return m


def empty(name, parent=None, loc=(0, 0, 0), rot=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.08
    bpy.context.scene.collection.objects.link(e)
    if parent is not None:
        e.parent = parent
    e.location = loc
    e.rotation_euler = rot
    return e


def quad_mesh(name, verts, quads, mats=None, face_mat=None, colors=None, uvs=None,
              parent=None, smooth=True):
    """Быстрый меш из массивов: verts (V,3), quads (F,4)."""
    verts = np.asarray(verts, dtype=np.float32)
    quads = np.asarray(quads, dtype=np.int32)
    V = len(verts)
    F = len(quads)
    me = bpy.data.meshes.new(name)
    me.vertices.add(V)
    me.vertices.foreach_set("co", verts.ravel())
    me.loops.add(F * 4)
    me.loops.foreach_set("vertex_index", quads.ravel())
    me.polygons.add(F)
    me.polygons.foreach_set("loop_start", np.arange(0, F * 4, 4, dtype=np.int32))
    me.polygons.foreach_set("loop_total", np.full(F, 4, dtype=np.int32))
    if smooth:
        me.polygons.foreach_set("use_smooth", np.ones(F, dtype=bool))
    if mats:
        for m in mats:
            me.materials.append(m)
    if face_mat is not None:
        me.polygons.foreach_set("material_index", np.asarray(face_mat, dtype=np.int32))
    if uvs is not None:
        uvl = me.uv_layers.new(name="UVMap")
        uvs = np.asarray(uvs, dtype=np.float32)
        loop_uv = np.zeros((F, 4, 2), dtype=np.float32)
        vuv = np.zeros((V, 2), dtype=np.float32)
        vuv[:] = uvs
        loop_uv[:] = vuv[quads]
        uvl.data.foreach_set("uv", loop_uv.ravel())
    me.update(calc_edges=True)
    me.validate(verbose=False)
    if colors is not None:
        ca = me.color_attributes.new(name="Col", type='FLOAT_COLOR', domain='POINT')
        ca.data.foreach_set("color", np.asarray(colors, dtype=np.float32).ravel())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    return ob


def grid_quads(R, C, wrap_c=False, flip=False):
    """Квадраты для сетки вершин (R строк, C столбцов), индексы i*C+j."""
    quads = []
    cols = C if wrap_c else C - 1
    for i in range(R - 1):
        for j in range(cols):
            a = i * C + j
            b = i * C + (j + 1) % C
            c = (i + 1) * C + (j + 1) % C
            d = (i + 1) * C + j
            quads.append((a, b, c, d) if not flip else (a, d, c, b))
    return np.array(quads, dtype=np.int32)


def norm3(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)


def catmull_np(pts, t):
    """Полиномиальный Кэтмулл-Ром для pts (M,3), t (N,) в [0,1] -> (N,3)."""
    pts = np.asarray(pts, dtype=np.float64)
    M = len(pts)
    n = M - 1
    t = np.clip(np.asarray(t, dtype=np.float64), 0.0, 1.0)
    fi = t * n
    seg = np.minimum(fi.astype(np.int64), n - 1)
    lt = (fi - seg)[:, None]
    p0 = pts[np.maximum(seg - 1, 0)]
    p1 = pts[seg]
    p2 = pts[seg + 1]
    p3 = pts[np.minimum(seg + 2, n)]
    t2 = lt * lt
    t3 = t2 * lt
    return 0.5 * ((2 * p1) + (-p0 + p2) * lt + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                  + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)


def strands_mesh(name, P, Nn, L, r0, curl_c, curl_turns, lift, comb, droop,
                 col_base, col_spread, rng, rings=6, sides=3, parent=None,
                 mat=None, tip_light=0.10, taper=0.86, uv_scale=None,
                 wave_amp=None, wave_k=None):
    """Пучок волосков: у каждого корень P, нормаль Nn, длина L, радиус r0.

    Ворсинка идёт вдоль нормали (+comb) и закручивается спиралью в плоскости,
    перпендикулярной нормали; droop — провисание по гравитации (0,0,-1).
    Возвращает объект меша с вершинными цветами 'Col' (линейные RGB).
    """
    P = np.asarray(P, dtype=np.float64)
    Nn = norm3(np.asarray(Nn, dtype=np.float64))
    N = len(P)
    L = np.broadcast_to(np.asarray(L, dtype=np.float64), (N,))
    r0 = np.broadcast_to(np.asarray(r0, dtype=np.float64), (N,))
    curl_c = np.broadcast_to(np.asarray(curl_c, dtype=np.float64), (N,))
    curl_turns = np.broadcast_to(np.asarray(curl_turns, dtype=np.float64), (N,))
    lift = np.broadcast_to(np.asarray(lift, dtype=np.float64), (N,))
    comb = np.asarray(comb, dtype=np.float64)
    if comb.ndim == 1:
        comb = np.broadcast_to(comb, (N, 3))
    droop = np.broadcast_to(np.asarray(droop, dtype=np.float64), (N,))
    t = np.linspace(0.0, 1.0, rings)[None, :]                       # (1,K)

    # базис вокруг нормали
    ref = np.zeros_like(Nn)
    vert = np.abs(Nn[:, 2]) > 0.92
    ref[~vert, 2] = 1.0
    ref[vert, 0] = 1.0
    T1 = norm3(np.cross(Nn, ref))
    T2 = norm3(np.cross(Nn, T1))
    a = rng.uniform(0.0, 2.0 * np.pi, N)
    ca, sa = np.cos(a)[:, None], np.sin(a)[:, None]
    T1r = T1 * ca + T2 * sa
    T2r = -T1 * sa + T2 * ca
    ph = rng.uniform(0.0, 2.0 * np.pi, N)

    base_dir = norm3(Nn * lift[:, None] + comb)
    ang = ph[:, None] + 2.0 * np.pi * curl_turns[:, None] * t            # (N,K)
    env = t ** 0.85 * (1.0 - 0.18 * t)
    off_c = curl_c[:, None] * env * (np.sin(ang) - np.sin(ph)[:, None])
    off_s = curl_c[:, None] * env * (np.cos(ang) - np.cos(ph)[:, None])
    Pc = (P[:, None, :] + (L[:, None] * t)[:, :, None] * base_dir[:, None, :]
          + off_c[:, :, None] * T1r[:, None, :] + off_s[:, :, None] * T2r[:, None, :]
          + (L[:, None] * (droop[:, None] * t * t))[:, :, None] * np.array([0.0, 0.0, -1.0]))
    if wave_amp is not None:
        wa = np.broadcast_to(np.asarray(wave_amp, dtype=np.float64), (N,))
        wk = np.broadcast_to(np.asarray(wave_k, dtype=np.float64), (N,))
        wph = rng.uniform(0.0, 2.0 * np.pi, N)
        wv = np.sin(2.0 * np.pi * wk[:, None] * t + wph[:, None]) * (t ** 0.7)
        Pc = Pc + (wa[:, None] * wv)[:, :, None] * T2r[:, None, :]

    # касательные вдоль пряди
    dP = np.gradient(Pc, axis=1)
    T = norm3(dP)
    side = np.cross(T, np.broadcast_to(Nn[:, None, :], T.shape))
    bad = np.linalg.norm(side, axis=-1) < 0.08
    if bad.any():
        alt = np.cross(T, np.broadcast_to(T1r[:, None, :], T.shape))
        side = np.where(bad[:, :, None], alt, side)
    side = norm3(side)
    up = norm3(np.cross(side, T))

    # радиус вдоль пряди
    rt = r0[:, None] * (1.0 - taper * t ** 1.5) + 1e-5                # (N,K)
    k_ang = 2.0 * np.pi * np.arange(sides) / sides
    ring = (np.cos(k_ang)[None, None, :, None] * side[:, :, None, :]
            + np.sin(k_ang)[None, None, :, None] * up[:, :, None, :])   # (N,K,S,3)
    V = Pc[:, :, None, :] + rt[:, :, None, None] * ring                 # (N,K,S,3)
    V = V.reshape(-1, 3)

    # грани
    ii = np.arange(N)[:, None, None]
    jj = np.arange(rings - 1)[None, :, None]
    kk = np.arange(sides)[None, None, :]
    base = ((ii * rings + jj) * sides + kk).ravel()
    quads = np.stack([base, ((ii * rings + jj) * sides + (kk + 1) % sides).ravel(),
                      ((ii * rings + jj + 1) * sides + (kk + 1) % sides).ravel(),
                      ((ii * rings + jj + 1) * sides + kk).ravel()], axis=1)

    # цвета
    cb = np.asarray(col_base, dtype=np.float64)
    if cb.ndim == 1:
        cb = np.broadcast_to(cb, (N, 3))
    cs = np.asarray(col_spread, dtype=np.float64)
    if cs.ndim == 1:
        cs = np.broadcast_to(cs, (N, 3))
    cols = cb + rng.uniform(-1.0, 1.0, (N, 1)) * cs
    cols = np.clip(cols, 0.0, 1.5)
    shade = (1.0 - 0.10 * t + tip_light * (t ** 2.5))[0][:, None, None]  # (K,1,1)
    colv = cols[:, None, None, :] * shade[None, :, :, :]                 # (N,K,1,3)
    colv = np.broadcast_to(colv, (N, rings, sides, 3)).reshape(-1, 3)
    colv = np.concatenate([colv, np.ones((len(colv), 1))], axis=1)

    ob = quad_mesh(name, V, quads, mats=[mat] if mat else None, colors=colv, parent=parent)
    return ob


def lock_strands(name, ctrl, n, rng, radius, spread_dir, spread_w, thick_dir, thick_w,
                 col_base, col_spread, mat, parent=None, rings=8, sides=3,
                 s0_range=(0.0, 0.06), s1_range=(0.90, 1.0), wave_amp=0.015,
                 wave_k=1.2, wave_dir=None, curl_tip=0.03, curl_turns=1.2,
                 radius_var=0.25, col_fn=None):
    """Прядь волос вдоль кривой Кэтмулла ctrl (M,3) из n волосков."""
    ctrl = np.asarray(ctrl, dtype=np.float64)
    spread_dir = norm3(np.asarray(spread_dir, dtype=np.float64))
    thick_dir = norm3(np.asarray(thick_dir, dtype=np.float64))
    # ортонормируем
    thick_dir = norm3(thick_dir - spread_dir * np.dot(thick_dir, spread_dir))
    if wave_dir is None:
        wave_dir = thick_dir
    else:
        wave_dir = norm3(np.asarray(wave_dir, dtype=np.float64))
        wave_dir = norm3(wave_dir - spread_dir * np.dot(wave_dir, spread_dir))
        wave_dir = norm3(wave_dir - thick_dir * np.dot(wave_dir, thick_dir))

    t = np.linspace(0.0, 1.0, rings)[None, :]                          # (1,K)
    s0 = rng.uniform(s0_range[0], s0_range[1], n)[:, None]
    s1 = rng.uniform(s1_range[0], s1_range[1], n)[:, None]
    tt = s0 + (s1 - s0) * t                                            # (n,K)
    C = catmull_np(ctrl, tt.ravel()).reshape(n, rings, 3)
    # рамка вдоль кривой
    dC = np.gradient(C, axis=1)
    Tn = norm3(dC)
    sp = np.broadcast_to(spread_dir[None, None, :], C.shape)
    sp = norm3(sp - Tn * np.sum(sp * Tn, axis=-1, keepdims=True))
    th = norm3(np.cross(Tn, sp))
    if np.dot(thick_dir, spread_dir) >= -2:
        # ориентируем th по thick_dir в среднем
        sgn = np.sign(np.sum(th[0, 0] * thick_dir)) or 1.0
        th = th * sgn

    # поперечные смещения (в диске)
    aa = rng.uniform(-1.0, 1.0, n)
    bb = rng.uniform(-1.0, 1.0, n)
    # ширина пряди плавно сужается к концу
    env = np.clip(np.sin(np.pi * np.clip(tt, 0, 1) ** 0.8), 0.0, 1.0) ** 0.35
    env = np.maximum(env, 0.25)
    Pc = C + (aa[:, None] * spread_w * env)[:, :, None] * sp + (bb[:, None] * thick_w * env)[:, :, None] * th

    # волна + завиток на кончике
    wph = rng.uniform(0.0, 2.0 * np.pi, n)
    wa = wave_amp * rng.uniform(0.4, 1.2, n)
    wv = np.sin(2.0 * np.pi * wave_k * tt + wph[:, None]) * (tt ** 1.2)
    Pc = Pc + (wa[:, None] * wv)[:, :, None] * wave_dir[None, None, :]
    ct = curl_tip * rng.uniform(0.5, 1.4, n)
    cph = rng.uniform(0.0, 2.0 * np.pi, n)
    cenv = np.clip((tt - 0.62) / 0.38, 0.0, 1.0)
    cenv = np.where(tt > 0.62, (cenv ** 1.4) * (s1 - s0), 0.0)
    ca_ = np.cos(cph[:, None] + 2.0 * np.pi * curl_turns * tt) - np.cos(cph[:, None] + 2.0 * np.pi * curl_turns * 0.62)
    sa_ = np.sin(cph[:, None] + 2.0 * np.pi * curl_turns * tt) - np.sin(cph[:, None] + 2.0 * np.pi * curl_turns * 0.62)
    Pc = Pc + (ct[:, None] * cenv * ca_)[:, :, None] * sp + (ct[:, None] * cenv * sa_)[:, :, None] * wave_dir[None, None, :]

    # радиус
    r0 = radius * (1.0 + rng.uniform(-radius_var, radius_var, n))
    rt = r0[:, None] * (1.0 - 0.80 * t ** 1.6) + 1e-5
    side = norm3(np.cross(Tn, sp))
    up = norm3(np.cross(side, Tn))
    k_ang = 2.0 * np.pi * np.arange(sides) / sides
    ring = (np.cos(k_ang)[None, None, :, None] * side[:, :, None, :]
            + np.sin(k_ang)[None, None, :, None] * up[:, :, None, :])
    V = (Pc[:, :, None, :] + rt[:, :, None, None] * ring).reshape(-1, 3)

    ii = np.arange(n)[:, None, None]
    jj = np.arange(rings - 1)[None, :, None]
    kk = np.arange(sides)[None, None, :]
    b0 = ((ii * rings + jj) * sides + kk).ravel()
    quads = np.stack([b0, ((ii * rings + jj) * sides + (kk + 1) % sides).ravel(),
                      ((ii * rings + jj + 1) * sides + (kk + 1) % sides).ravel(),
                      ((ii * rings + jj + 1) * sides + kk).ravel()], axis=1)

    if col_fn is not None:
        cols = col_fn(aa, bb, rng)
    else:
        cbb = np.asarray(col_base, dtype=np.float64)
        if cbb.ndim == 1:
            cbb = np.broadcast_to(cbb, (n, 3))
        cs = np.asarray(col_spread, dtype=np.float64)
        cols = cbb + rng.uniform(-1.0, 1.0, (n, 1)) * cs
    cols = np.clip(cols, 0.0, 1.5)
    shade = (1.0 - 0.06 * t + 0.06 * (t ** 2.5))[0][:, None, None]      # (K,1,1)
    colv = np.broadcast_to(cols[:, None, None, :] * shade[None, :, :, :], (n, rings, sides, 3)).reshape(-1, 3)
    colv = np.concatenate([colv, np.ones((len(colv), 1))], axis=1)
    return quad_mesh(name, V, quads, mats=[mat], colors=colv, parent=parent)
