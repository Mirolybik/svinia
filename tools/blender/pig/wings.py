"""Крылья стрекозы: две пары длинных полупрозрачных перепончатых крыльев с сетью жилок.

Каждое крыло — тонкая изогнутая пластина (продольные и поперечные жилки, птеростигма
нарисованы на текстуре wing_membrane.png с альфа-каналом).
"""
import math
import numpy as np
import bpy
from mathutils import Vector, Matrix

from pig.common import log, empty, quad_mesh


def wing_mesh_arrays(length, width, n_s=36, n_c=10, bend=0.045, camber=0.020, sweep=0.0):
    """Пластина крыла в локальных координатах: x — вдоль размаха, y — поперёк (хорда),
    z — нормаль. UV: u — вдоль размаха, v — от передней кромки к задней."""
    S = np.linspace(0.0, 1.0, n_s + 1)
    U = np.linspace(-1.0, 1.0, n_c + 1)
    # профиль полуширины: узкий черешок у корня, максимум на ~62% размаха, округлый кончик
    f = (S + 0.03) ** 0.90 * (1.02 - S) ** 0.55
    f = f / f.max()
    tip = np.sqrt(np.clip(1.0 - np.clip((S - 0.86) / 0.14, 0.0, 1.0) ** 2.0, 0.0, 1.0))
    hw = width * f * tip
    hw[-1] = 0.0

    Sg = np.broadcast_to(S[:, None], (n_s + 1, n_c + 1))
    Ug = np.broadcast_to(U[None, :], (n_s + 1, n_c + 1))
    HW = np.broadcast_to(hw[:, None], (n_s + 1, n_c + 1))

    X = length * Sg
    Y = bend * length * Sg * Sg + sweep * length * Sg + Ug * HW
    # лёгкая выпуклость перепонки + слабый закрут по размаху
    Z = camber * np.sin(np.pi * np.clip(Sg, 0.0, 1.0)) * (1.0 - Ug * Ug)
    Z = Z + 0.10 * Ug * HW * Sg

    V = np.stack([X, Y, Z], axis=-1).reshape(-1, 3)
    rows, cols = n_s + 1, n_c + 1
    quads = []
    for i in range(n_s):
        for j in range(n_c):
            a = i * cols + j
            b = a + 1
            c = a + cols + 1
            d = a + cols
            quads.append((a, b, c, d))
    Q = np.array(quads, dtype=np.int32)
    UV = np.stack([Sg, (Ug + 1.0) * 0.5], axis=-1).reshape(-1, 2)
    return V, Q, UV


def build_dragonfly_wing(name, length, width, mat, parent, bend=0.045, camber=0.020, sweep=0.0):
    V, Q, UV = wing_mesh_arrays(length, width, bend=bend, camber=camber, sweep=sweep)
    return quad_mesh(name, V, Q, mats=[mat], uvs=UV, parent=parent)


def _basis(d, sx, roll_deg):
    """Базис крыла: x — вдоль крыла, z — нормаль к перепонке (наклонена к зрителю)."""
    Xw = Vector(d).normalized()
    up = Vector((0.0, 0.0, 1.0))
    n_raw = (up - Xw * up.dot(Xw)).normalized()
    roll = math.radians(roll_deg) * sx
    N = (n_raw * math.cos(roll) + Xw.cross(n_raw) * math.sin(roll)).normalized()
    Yw = N.cross(Xw).normalized()
    M = Matrix(((Xw.x, Yw.x, N.x), (Xw.y, Yw.y, N.y), (Xw.z, Yw.z, N.z)))
    return M


def build_wings(bvh, mats, parent, root_parent):
    """Строит 4 крыла стрекозы (передняя и задняя пара) на общем корне WingL/WingR."""
    from pig.body import ray_hit
    mat = mats[0] if isinstance(mats, (list, tuple)) else mats

    # точка на спине, откуда растут крылья
    loc, _ = ray_hit(bvh, (0.0, 0.18, 3.0), (0, 0, -1), 3.0)
    ztop = loc.z if loc is not None else 1.25

    specs = (
        # имя, направление (для sx=+1), длина, полуширина, наклон плоскости, изгиб, смещение корня
        ("Fore", (0.88, -0.26, 0.42), 0.98, 0.092, 44.0, 0.045, (0.0, 0.0, 0.005)),
        ("Hind", (0.82, 0.46, 0.36), 1.08, 0.104, 36.0, 0.038, (0.0, 0.0, -0.005)),
    )

    out = []
    for sx in (-1.0, 1.0):
        tag = "L" if sx < 0 else "R"
        root = Vector((sx * 0.095, 0.18, ztop - 0.020))
        wing_root = empty("Wing" + tag, root_parent, loc=root)
        for wname, d0, length, width, roll, bend, off in specs:
            d = Vector((sx * d0[0], d0[1], d0[2])).normalized()
            M = _basis(d, sx, roll)
            mesh = build_dragonfly_wing("Wing%s_%s" % (tag, wname), length, width, mat, wing_root,
                                        bend=bend, camber=0.020, sweep=0.01)
            mesh.location = off
            mesh.rotation_euler = M.to_euler()
            out.append((wing_root, mesh))
        log("dragonfly wings %s: 2 pairs" % tag)
    return out
