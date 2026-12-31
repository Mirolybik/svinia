"""Генерация текстур для модели свиньи-единорога (запуск системным python3 с PIL).

  python3 tools/blender/make_textures.py assets/model_src/textures
"""
import os
import sys
import math
import random
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/model_src/textures"
os.makedirs(OUT, exist_ok=True)


def make_eye(size=512):
    random.seed(7)
    img = Image.new("RGB", (size, size), (14, 9, 8))
    px = img.load()
    cx = cy = size / 2.0
    r_pupil = size * 0.175
    r_iris = size * 0.430
    r_limb = size * 0.462
    # iris gradient + radial fibers analytically
    for y in range(size):
        for x in range(size):
            dx = x - cx
            dy = y - cy
            r = math.hypot(dx, dy)
            if r < r_pupil:
                v = 6 + 6 * (r / r_pupil)
                px[x, y] = (int(v), int(v * 0.85), int(v * 0.8))
            elif r < r_iris:
                t = (r - r_pupil) / (r_iris - r_pupil)
                ang = math.atan2(dy, dx)
                # radial fiber streaks
                fib = (math.sin(ang * 37.0 + 0.6 * math.sin(ang * 11.0)) * 0.5 +
                       math.sin(ang * 61.0 + 1.3) * 0.3 + math.sin(ang * 97.0 + r * 0.05) * 0.2)
                base_r = 0.90 * (1 - t) ** 1.15 + 0.22
                base_g = 0.58 * (1 - t) ** 1.45 + 0.10
                base_b = 0.24 * (1 - t) ** 1.8 + 0.04
                k = 1.0 + 0.24 * fib * (0.35 + 0.65 * t)
                # dark limbal ring
                lim = 1.0 - 0.72 * max(0.0, (t - 0.80) / 0.20) ** 1.4
                # lighter collarette around pupil
                col = 0.15 * max(0.0, 1.0 - t / 0.22)
                rr = (base_r * k * lim + col) * (0.55 + 0.45 * (1 - t) ** 0.5)
                gg = (base_g * k * lim + col * 0.75) * (0.55 + 0.45 * (1 - t) ** 0.5)
                bb = (base_b * k * lim + col * 0.45) * (0.55 + 0.45 * (1 - t) ** 0.5)
                px[x, y] = (max(0, min(255, int(rr * 255))), max(0, min(255, int(gg * 255))), max(0, min(255, int(bb * 255))))
            elif r < r_limb:
                t = (r - r_iris) / (r_limb - r_iris)
                v = 0.10 * (1 - t)
                px[x, y] = (int(v * 90), int(v * 70), int(v * 55))
            else:
                # sclera: dark with a hint of warm brown, slightly lighter far from iris
                t = min(1.0, (r - r_limb) / (size * 0.15))
                px[x, y] = (int(30 * (1 - t) + 18), int(18 * (1 - t) + 11), int(14 * (1 - t) + 10))
    # soft highlight ring on iris top-left (corneal reflection baked slightly)
    ov = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    d.ellipse([cx - size * 0.28, cy - size * 0.30, cx - size * 0.14, cy - size * 0.16], fill=(255, 255, 255, 70))
    ov = ov.filter(ImageFilter.GaussianBlur(6))
    img = Image.alpha_composite(img.convert("RGBA"), ov).convert("RGB")
    img.save(os.path.join(OUT, "eye_iris.png"))
    print("eye_iris.png", img.size)


def make_snout_bump(size=512):
    # кожа пятачка: бугристая карта высоты (используется как bump в Blender)
    random.seed(3)
    from PIL import ImageChops
    img = Image.new("L", (size, size), 128)
    px = img.load()
    # cellular-ish noise: random blobs via many soft spots
    acc = [[0.0] * size for _ in range(size)]
    n = 900
    for _ in range(n):
        bx = random.uniform(0, size)
        by = random.uniform(0, size)
        rad = random.uniform(4, 11)
        amp = random.uniform(-1, 1)
        x0, x1 = int(bx - rad * 3), int(bx + rad * 3)
        y0, y1 = int(by - rad * 3), int(by + rad * 3)
        for yy in range(max(0, y0), min(size, y1)):
            for xx in range(max(0, x0), min(size, x1)):
                # wrap
                d2 = ((xx - bx) ** 2 + (yy - by) ** 2) / (rad * rad)
                acc[yy][xx] += amp * math.exp(-d2)
    for y in range(size):
        row = acc[y]
        for x in range(size):
            px[x, y] = max(0, min(255, int(128 + row[x] * 18)))
    img = img.filter(ImageFilter.GaussianBlur(1.2))
    img.save(os.path.join(OUT, "snout_bump.png"))
    print("snout_bump.png", img.size)


def make_fur_grain(size=512):
    # тайловая карта «ворса» для материала тела (bump + лёгкая вариация цвета)
    random.seed(11)
    from PIL import ImageChops
    base = Image.new("L", (size, size), 118)
    d = ImageDraw.Draw(base)
    for _ in range(7000):
        x = random.uniform(0, size)
        y = random.uniform(0, size)
        ln = random.uniform(10, 26)
        ang = random.gauss(-math.pi / 2, 0.55)
        dx = math.cos(ang) * ln
        dy = math.sin(ang) * ln
        v = random.randint(60, 220)
        for ox in (-size, 0, size):
            for oy in (-size, 0, size):
                d.line([x + ox, y + oy, x + dx + ox, y + dy + oy], fill=v, width=random.choice((1, 2)))
    base = base.filter(ImageFilter.GaussianBlur(0.7))
    base.save(os.path.join(OUT, "fur_grain.png"))
    print("fur_grain.png", base.size)




def make_wing_membrane(W=1024, H=512):
    """Полупрозрачная перепонка крыла стрекозы: перламутровый градиент + сеть жилок."""
    import numpy as np
    rng = np.random.default_rng(21)
    u = np.linspace(0.0, 1.0, W)[None, :]
    v = np.linspace(0.0, 1.0, H)[:, None]
    # перламутр: тёплый розовый у корня -> сиреневый -> прохладный голубоватый к кончику
    sheen = 0.5 + 0.5 * np.sin(2.0 * np.pi * (v * 2.2 - u * 0.6) + 0.7)
    r = 1.00 - 0.48 * u + 0.04 * np.sin(2.0 * np.pi * (v * 1.5 + u * 1.2)) + 0.05 * sheen * (1.0 - u)
    g = 0.50 + 0.16 * np.sin(np.pi * u * 0.9) - 0.04 * v + 0.03 * np.sin(2.0 * np.pi * (v * 2.0 - u * 1.0)) + 0.06 * sheen * (1.0 - v)
    b = 0.78 + 0.22 * u + 0.05 * np.sin(np.pi * u) + 0.02 * np.sin(2.0 * np.pi * (v * 2.5 + u * 0.8)) + 0.06 * sheen
    alpha = (0.42 + 0.07 * np.exp(-((v - 0.42) / 0.20) ** 2) + 0.05 * sheen
             - 0.04 * u + 0.04 * np.exp(-((u - 0.5) / 0.5) ** 2))
    arr = np.zeros((H, W, 4), dtype=np.float32)
    arr[..., 0] = np.clip(r, 0, 1)
    arr[..., 1] = np.clip(g, 0, 1)
    arr[..., 2] = np.clip(b, 0, 1)
    arr[..., 3] = np.clip(alpha, 0.30, 0.66)
    img = Image.fromarray((arr * 255).astype(np.uint8), "RGBA")

    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    VEIN = (52, 8, 34)
    VEIN_D = (34, 4, 22)

    def px(uu, vv):
        return (uu * (W - 1), vv * (H - 1))

    def draw_poly(pts, width, fill):
        d.line([px(a, b) for a, b in pts], fill=fill, width=width, joint="curve")

    # --- продольные жилки (сходятся к кончику)
    offs = [-0.44, -0.33, -0.21, -0.08, 0.05, 0.18, 0.31, 0.44]
    us = np.linspace(0.0, 0.985, 140)

    def long_v(k, uu):
        f = 0.92 - 0.44 * uu ** 1.6
        wob = 0.014 * np.sin(2.0 * np.pi * (0.8 * uu + 0.17 * k)) * (1.0 - 0.4 * uu)
        return 0.5 + offs[k] * f + wob

    def costa_v(uu):
        return 0.050 + 0.020 * uu + 0.010 * np.sin(np.pi * uu)

    # передняя (костальная) жилка — самая толстая
    draw_poly([(uu, costa_v(uu)) for uu in us], 7, (*VEIN_D, 250))
    draw_poly([(uu, costa_v(uu) + 0.004) for uu in us], 1, (235, 170, 200, 150))
    # продольные
    for k in range(len(offs)):
        w = 6 if k in (0, len(offs) - 1) else 5
        draw_poly([(uu, long_v(k, uu)) for uu in us], w, (*VEIN, 240))
    # промежуточные (вставочные) жилки, отходящие на второй половине крыла
    for k, u0 in ((1, 0.46), (2, 0.40), (3, 0.36), (4, 0.42), (5, 0.48), (6, 0.52)):
        uu = np.linspace(u0, 0.975, 80)
        t = (uu - u0) / (0.975 - u0)
        va = long_v(k, uu)
        vb = long_v(k + 1, uu)
        vv = vb * (0.35 * t) + (0.5 * (va + vb)) * (1.0 - 0.35 * t)
        draw_poly([(a, b) for a, b in zip(uu, vv)], 4, (*VEIN, 235))

    # --- поперечные жилки: ячеистая сетка
    cross_us = []
    uu = 0.045
    while uu < 0.965:
        cross_us.append(uu)
        uu += rng.uniform(0.024, 0.034)
    for ci, uu in enumerate(cross_us):
        # все продольные в этой точке + костальная
        vals = [costa_v(uu)] + [long_v(k, uu) for k in range(len(offs))]
        for j in range(len(vals) - 1):
            gap = vals[j + 1] - vals[j]
            if gap > 0.23:
                continue
            if gap < 0.045 and rng.random() < 0.45:
                continue
            if rng.random() < 0.08:
                continue
            slant = rng.uniform(-0.005, 0.005)
            a = (uu + slant, vals[j] + 0.003)
            b = (uu + slant * 0.4 + rng.uniform(-0.004, 0.004), vals[j + 1] - 0.003)
            d.line([px(*a), px(*b)], fill=(*VEIN, 240), width=3)
        # дополнительные короткие жилки в крупных ячейках
        if 0.12 < uu < 0.86 and ci % 2 == 0:
            for j in range(len(vals) - 1):
                if vals[j + 1] - vals[j] > 0.085 and rng.random() < 0.55:
                    um = uu + 0.012
                    v0 = long_v(j, um) if j > 0 else costa_v(um)
                    v1 = long_v(j + 1, um) if j + 1 < len(offs) else long_v(len(offs) - 1, um)
                    if j == 0:
                        v0 = costa_v(um); v1 = long_v(0, um)
                    else:
                        v0 = long_v(j - 1, um); v1 = long_v(j, um)
                    if v1 - v0 > 0.04:
                        d.line([px(um, v0 + 0.004), px(um + rng.uniform(-0.004, 0.004), v1 - 0.004)],
                               fill=(*VEIN, 150), width=1)

    # --- птеростигма (плотное цветное пятнышко у переднего края)
    u0, u1 = 0.79, 0.88
    pts_top = [(u, costa_v(u) + 0.016) for u in np.linspace(u0, u1, 16)]
    pts_bot = [(u, costa_v(u) + 0.072) for u in np.linspace(u1, u0, 16)]
    d.polygon([px(a, b) for a, b in pts_top + pts_bot], fill=(255, 92, 142, 248), outline=(90, 18, 56, 250))
    for u in np.linspace(u0 + 0.02, u1 - 0.01, 3):
        d.line([px(u, costa_v(u) + 0.020), px(u + 0.012, costa_v(u) + 0.066)], fill=(150, 50, 90, 170), width=1)

    ov = ov.filter(ImageFilter.GaussianBlur(0.45))
    img = Image.alpha_composite(img, ov)
    img.save(os.path.join(OUT, "wing_membrane.png"))
    print("wing_membrane.png", img.size)


if __name__ == "__main__":
    make_eye()
    make_snout_bump()
    make_fur_grain()
    make_wing_membrane()
