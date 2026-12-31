"""Шерсть: короткий бархатный пушок на теле и ушах, компактная радужная грива
на затылке и маленький закрученный хвостик (референс — модель из видео)."""
import math
import numpy as np
import bpy
from mathutils import Vector

from pig.common import (RNG, log, srgb_np, empty, quad_mesh, norm3, strands_mesh,
                        lock_strands, catmull_np)
from pig.body import (ear_local, ear_normal_local, ray_hit, _crease_field,
                      SNOUT_C, SNOUT_R, MUZZLE_C, MUZZLE_R, HORN_Y, EAR_X, EAR_Y)

RAINBOW_SRGB = [
    (1.00, 0.14, 0.48),   # насыщенный розовый / маджента
    (1.00, 0.44, 0.06),   # оранжевый
    (1.00, 0.80, 0.10),   # жёлтый
    (0.24, 0.80, 0.20),   # зелёный
    (0.08, 0.70, 1.00),   # голубой (циан)
    (0.20, 0.28, 1.00),   # синий
    (0.56, 0.18, 1.00),   # фиолетовый
]
RAINBOW = [srgb_np(c) * 0.82 for c in RAINBOW_SRGB]


def sample_surface(obj, n, rng, weight_fn):
    me = obj.data
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    tv = np.empty(nt * 3, dtype=np.int32)
    me.loop_triangles.foreach_get("vertices", tv)
    tv = tv.reshape(-1, 3)
    co = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3).astype(np.float64)
    vn = np.empty(len(me.vertices) * 3, dtype=np.float32)
    try:
        me.vertex_normals.foreach_get("vector", vn)
    except Exception:
        me.vertices.foreach_get("normal", vn)
    vn = vn.reshape(-1, 3).astype(np.float64)
    a = co[tv[:, 0]]
    b = co[tv[:, 1]]
    c = co[tv[:, 2]]
    areas = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
    cen = (a + b + c) / 3.0
    w = weight_fn(cen)
    prob = areas * w
    prob = prob / prob.sum()
    idx = rng.choice(nt, size=n, p=prob)
    u = rng.random(n)
    v = rng.random(n)
    flip = u + v > 1.0
    u[flip] = 1.0 - u[flip]
    v[flip] = 1.0 - v[flip]
    P = a[idx] + (b[idx] - a[idx]) * u[:, None] + (c[idx] - a[idx]) * v[:, None]
    N = (vn[tv[idx, 0]] * (1 - u - v)[:, None] + vn[tv[idx, 1]] * u[:, None]
         + vn[tv[idx, 2]] * v[:, None])
    return P, norm3(N)


def build_body_fur(body, eye_centers, mat, parent, n=17000, seed=101):
    """Очень короткий бархатный пушок, приглаженный по телу: не прячет складки."""
    rng = np.random.default_rng(seed)

    def weight(cen):
        x, y, z = cen[:, 0], cen[:, 1], cen[:, 2]
        w = np.ones(len(cen))
        # розовое «лицо» и зона пятачка — гладкая кожа без шерсти (плавный переход)
        rho_f = np.sqrt((x / (MUZZLE_R[0] + 0.012)) ** 2 + ((z - MUZZLE_C[1]) / (MUZZLE_R[1] + 0.012)) ** 2)
        face_m = (1.0 - np.clip((rho_f - 0.96) / 0.18, 0.0, 1.0)) * np.clip((-y - 0.24) / 0.14, 0.0, 1.0)
        face_m = face_m * face_m * (3.0 - 2.0 * face_m)
        w *= (1.0 - face_m)
        # вокруг маленьких глаз
        for C in eye_centers:
            d = np.linalg.norm(cen - np.array(C[:]), axis=1)
            w *= np.clip((d - 0.046) / 0.034, 0.0, 1.0)
        # основания рога и ушей
        w[(np.sqrt(x ** 2 + (y - HORN_Y) ** 2) < 0.075) & (z > 1.22)] = 0.0
        for sx in (-1, 1):
            w[(np.sqrt((x - sx * EAR_X) ** 2 + (y - EAR_Y) ** 2) < 0.065) & (z > 1.22)] = 0.0
        # низ лапок — без шерсти (там копытца)
        w[z < 0.085] = 0.0
        # в канавках складок щетины почти нет — жировые валики читаются
        _, groove = _crease_field(cen)
        w *= 1.0 - 0.95 * np.clip((groove - 0.04) / 0.30, 0.0, 1.0)
        return w

    P, N = sample_surface(body, n, rng, weight)
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    # ультракороткий прямой бархат, приглаженный вниз-назад
    L = rng.uniform(0.013, 0.022, n)
    r0 = np.full(n, 0.0024)
    curl = rng.uniform(0.0004, 0.0012, n)
    turns = rng.uniform(0.03, 0.10, n)
    lift = np.full(n, 0.20)
    comb = np.tile(np.array([0.0, 0.26, -0.60]), (n, 1))
    droop = np.full(n, 0.04)

    # лапки-пеньки — совсем короткая щётка вниз
    legs = z < 0.215
    m = int(legs.sum())
    L[legs] = rng.uniform(0.008, 0.014, m)
    r0[legs] = 0.0022
    lift[legs] = 0.22
    comb[legs] = np.array([0.0, 0.06, -0.92])
    droop[legs] = 0.0

    # темя и затылок — приглажено назад
    crown = (z > 1.16) & (~legs)
    m = int(crown.sum())
    L[crown] = rng.uniform(0.011, 0.017, m)
    comb[crown] = np.array([0.0, 0.62, -0.18])
    lift[crown] = 0.17

    # нижняя часть брюха — чуть длиннее и свисает
    belly = (z < 0.46) & (np.abs(x) < 0.46) & (~legs)
    m = int(belly.sum())
    L[belly] = rng.uniform(0.015, 0.023, m)
    comb[belly] = np.array([0.0, 0.08, -0.72])
    droop[belly] = 0.08

    # цвет: светлый сиренево-белый (как на видео)
    cols = np.tile(np.array([0.925, 0.885, 0.940]), (n, 1))
    cols += rng.uniform(-1.0, 1.0, (n, 1)) * np.array([0.030, 0.028, 0.026])
    warm = rng.uniform(-0.014, 0.014, (n, 1))
    cols[:, 0:1] += warm * 0.5
    cols[:, 2:3] -= warm * 0.4
    cols = np.clip(cols, 0.0, 1.2)

    log("body fur: %d strands" % n)
    ob = strands_mesh("Fur", P, N, L, r0, curl, turns, lift, comb, droop,
                      cols, np.zeros((n, 3)), rng, rings=4, sides=3, parent=parent,
                      mat=mat, tip_light=0.05, taper=0.82)
    return ob


def build_ear_fur(ears, mat, seed=202):
    rng = np.random.default_rng(seed)
    out = []
    for ear, sx, tag in ears:
        n = 420
        u = rng.uniform(-0.96, 0.96, n)
        v = rng.uniform(0.04, 0.97, n)
        Pl = ear_local(u, v)
        n_in = ear_normal_local(u, v)
        n_out = -n_in
        Pl = Pl + n_out * 0.016
        comb = np.tile(np.array([0.10 * sx, 0.30, 0.66]), (n, 1))
        L = rng.uniform(0.007, 0.013, n)
        r0 = np.full(n, 0.0020)
        curl = rng.uniform(0.0005, 0.0014, n)
        turns = rng.uniform(0.05, 0.15, n)
        lift = np.full(n, 0.28)
        droop = np.full(n, 0.03)
        cols = np.tile(np.array([0.930, 0.870, 0.940]), (n, 1)) + rng.uniform(-1, 1, (n, 1)) * 0.03
        ob = strands_mesh("Ear%s_Fur" % tag, Pl, n_out, L, r0, curl, turns, lift, comb, droop,
                          cols, np.zeros((n, 3)), rng, rings=4, sides=3, parent=ear,
                          mat=mat, tip_light=0.10, taper=0.86)
        out.append(ob)
    return out


# ----------------------------------------------------------------------------
#  Грива: короткая радужная полоса на затылке + маленькая чёлка у рога
# ----------------------------------------------------------------------------

def _surf_top(bvh, x, y, z_def=1.36):
    loc, _ = ray_hit(bvh, (x, y, 3.0), (0, 0, -1), 3.0)
    return float(loc.z) if loc is not None else z_def


def _back_y(bvh, x, z, y_def=0.45):
    loc, _ = ray_hit(bvh, (x, 3.0, z), (0, -1, 0), 4.0)
    return float(loc.y) if loc is not None else y_def


def _crest_ctrl(bvh, x0, y0, drop, n=7, off=0.014):
    """Контрольные точки пряди, стекающей по затылку вдоль поверхности."""
    z_top = _surf_top(bvh, x0, y0, 1.36)
    pts = [[x0, y0, z_top - 0.010]]
    for k in range(1, n):
        f = k / (n - 1)
        z = z_top - 0.018 - drop * f
        yb = _back_y(bvh, x0, z)
        y = max(yb + off, y0 + 0.012)
        pts.append([x0, y, z])
    return np.array(pts), z_top


def build_mane(bvh, mat, parent, seed=303):
    rng = np.random.default_rng(seed)
    mane = empty("Mane", parent)
    objs = []

    # короткая радужная полоса на затылке (занимает чуть-чуть места)
    # (x, y старта, длина спуска, цвет, кол-во волосков)
    specs = (
        (0.000, 0.005, 0.30, 0, 130),   # розовый центр
        (0.000, 0.130, 0.27, 0, 110),   # розовый центр ниже
        (0.062, 0.020, 0.27, 4, 95),    # циан справа
        (-0.062, 0.020, 0.27, 5, 95),   # синий слева
        (0.000, 0.250, 0.20, 2, 80),    # жёлтый кончик внизу
    )
    for i, (x0, y0, drop, ci, ns) in enumerate(specs):
        ctrl, z_top = _crest_ctrl(bvh, x0, y0, drop, n=7, off=0.016)
        col = RAINBOW[ci]

        def col_fn(aa, bb, r, base=col):
            k = 1.0 + 0.10 * bb[:, None] + r.uniform(-1.0, 1.0, (len(aa), 1)) * 0.07
            return np.clip(base[None, :] * k, 0.0, 1.5)

        ob = lock_strands("ManeHair_%d" % i, ctrl, ns, rng, 0.0044,
                          spread_dir=(1.0, 0.0, 0.0), spread_w=0.046,
                          thick_dir=(0.0, 1.0, 0.10), thick_w=0.020,
                          col_base=col, col_spread=np.zeros(3), mat=mat, parent=mane,
                          rings=8, sides=3, s0_range=(0.0, 0.05), s1_range=(0.90, 1.02),
                          wave_amp=0.008, wave_k=1.6, wave_dir=(0.3, 1.0, 0.1),
                          curl_tip=0.016, curl_turns=1.1, col_fn=col_fn)
        objs.append(ob)

    # маленькая чёлка из-под рога, зачёсанная на правый бок лба
    for j, (x0, y0, ci, ns) in enumerate(((0.025, -0.205, 0, 85), (0.050, -0.190, 4, 70))):
        xy = [(x0, y0), (x0 + 0.035, y0 - 0.035), (x0 + 0.080, y0 - 0.045),
              (x0 + 0.125, y0 - 0.030), (x0 + 0.160, y0 + 0.005), (x0 + 0.180, y0 + 0.050)]
        ctrl = np.array([[px, py, _surf_top(bvh, px, py, 1.30) + 0.012] for px, py in xy])
        col = RAINBOW[ci]

        def col_fn2(aa, bb, r, base=col):
            return np.clip(base[None, :] * (1.0 + r.uniform(-1.0, 1.0, (len(aa), 1)) * 0.07), 0.0, 1.5)

        ob = lock_strands("ManeForelock_%d" % j, ctrl, ns, rng, 0.0038,
                          spread_dir=(0.0, 0.75, 0.66), spread_w=0.036,
                          thick_dir=(0.35, -0.65, 0.68), thick_w=0.020,
                          col_base=col, col_spread=np.zeros(3), mat=mat, parent=mane,
                          rings=8, sides=3, s0_range=(0.0, 0.05), s1_range=(0.82, 1.0),
                          wave_amp=0.009, wave_k=1.8, wave_dir=(0.75, 0.0, -0.66),
                          curl_tip=0.020, curl_turns=1.15, col_fn=col_fn2)
        objs.append(ob)
    return mane, objs


# ----------------------------------------------------------------------------
#  Хвост: маленький закрученный «поросячий» хвостик-радуга
# ----------------------------------------------------------------------------

def build_tail(bvh, mat, parent, seed=404):
    rng = np.random.default_rng(seed)
    loc, _ = ray_hit(bvh, (0.0, 3.0, 0.66), (0, -1, 0), 4.0)
    ry = (loc.y - 0.02) if loc is not None else 0.48
    root = np.array([0.0, ry, 0.66])
    tail = empty("Tail", parent, loc=tuple(root))
    ctrl_rel = np.array([
        [0.000, 0.000, 0.000],
        [0.000, 0.065, 0.028],
        [0.004, 0.125, 0.052],
        [0.018, 0.170, 0.076],
        [0.055, 0.195, 0.094],
        [0.100, 0.195, 0.082],
        [0.124, 0.182, 0.052],
        [0.118, 0.170, 0.020],
        [0.090, 0.166, 0.004],
        [0.060, 0.168, 0.012],
        [0.050, 0.172, 0.036],
    ])
    ctrl = ctrl_rel + root
    band_cols = [RAINBOW[0], RAINBOW[1], RAINBOW[2], RAINBOW[3], RAINBOW[4], RAINBOW[6]]
    n = 230

    def col_fn(aa, bb, r, cols=band_cols):
        u = np.clip((aa + 1.0) * 0.5, 0.0, 0.9999)
        idx = (u * len(cols)).astype(np.int64)
        base = np.array([cols[k] for k in idx])
        return base + r.uniform(-1.0, 1.0, (n, 1)) * 0.045

    ob = lock_strands("TailHair", ctrl - root, n, rng, 0.0040,
                      spread_dir=(0.0, 0.0, 1.0), spread_w=0.040,
                      thick_dir=(1.0, -0.15, 0.05), thick_w=0.032,
                      col_base=RAINBOW[0], col_spread=np.zeros(3), mat=mat, parent=tail,
                      rings=9, sides=3, s0_range=(0.0, 0.04), s1_range=(0.90, 1.0),
                      wave_amp=0.008, wave_k=1.35, wave_dir=(0.9, -0.1, 0.2),
                      curl_tip=0.018, curl_turns=1.15, col_fn=col_fn)
    return tail, ob
