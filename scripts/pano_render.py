#!/usr/bin/env python3
"""Перспективный вид из равнопромежуточной панорамы Яндекса (numpy).

Панорама Яндекса — полоса сферы: сверху зенит (+90°), горизонт на доле
horizon (по умолчанию 0,69 высоты), низ около −40°. Горизонтальный центр
полотна соответствует азимуту (Origin[0] + 180)°, поэтому при рендере
учитывается origin_heading.

Пример:
  python scripts/pano_render.py equirect.jpg 343 0 90 out.jpg \
      --origin 279.93 --horizon 0.69 --width 1024 --height 576
"""
import argparse
import math
import sys

import numpy as np
from PIL import Image


def render(src, heading, pitch, fov, origin_heading=0.0, horizon=0.69,
           width=1024, height=576):
    img = Image.open(src).convert("RGB")
    # Нижняя часть сшитого полотна — чёрный запас тайлов; отрезаем его,
    # иначе горизонт уезжает вверх.
    arr0 = np.asarray(img.convert("L"))
    rows = np.where(arr0.mean(axis=1) > 8)[0]
    if len(rows) and rows[-1] + 1 < img.height:
        img = img.crop((0, 0, img.width, int(rows[-1]) + 1))
    W, H = img.size
    arr = np.asarray(img)

    hfov = math.radians(fov)
    vfov = 2 * math.atan(math.tan(hfov / 2) * height / width)
    pitch = math.radians(pitch)

    # Сетка лучей камеры (центр кадра — heading/pitch).
    u = (np.arange(width, dtype=np.float32) / width - 0.5) * hfov
    v = (0.5 - np.arange(height, dtype=np.float32) / height) * vfov + pitch
    uu, vv = np.meshgrid(u, v)

    lon_rel = np.arctan2(np.sin(uu), np.cos(uu) * np.cos(vv))
    lat = np.arctan2(np.sin(vv), np.cos(uu) * np.cos(vv))

    # Азимут с учётом поворота полотна: x=0 — это origin_heading − 180°.
    az = np.degrees(lon_rel) + heading
    x = ((az - origin_heading + 180.0) % 360.0) / 360.0 * W

    horizon_row = horizon * H
    y = horizon_row - lat / (math.pi / 2.0) * horizon_row

    # Билинейная выборка.
    x0 = np.floor(x).astype(np.int32) % W
    x1 = (x0 + 1) % W
    y0 = np.clip(np.floor(y).astype(np.int32), 0, H - 1)
    y1 = np.clip(y0 + 1, 0, H - 1)
    fx = (x - np.floor(x)).astype(np.float32)[..., None]
    fy = (y - np.floor(y)).astype(np.float32)[..., None]

    c00 = arr[y0, x0].astype(np.float32)
    c10 = arr[y0, x1].astype(np.float32)
    c01 = arr[y1, x0].astype(np.float32)
    c11 = arr[y1, x1].astype(np.float32)
    out = (c00 * (1 - fx) * (1 - fy) + c10 * fx * (1 - fy)
           + c01 * (1 - fx) * fy + c11 * fx * fy)

    # Ниже нижней границы полотна — тёмный фон, как у старого pano_view.
    out[(y < 0) | (y >= H)] = 30
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("heading", type=float)
    ap.add_argument("pitch", type=float)
    ap.add_argument("fov", type=float)
    ap.add_argument("out")
    ap.add_argument("--origin", type=float, default=0.0,
                    help="азимут центра полотна, ° (Origin[0]+180)")
    ap.add_argument("--horizon", type=float, default=0.69,
                    help="доля высоты полотна, где горизонт")
    ap.add_argument("--width", type=int, default=1024)
    ap.add_argument("--height", type=int, default=576)
    a = ap.parse_args()
    im = render(a.src, a.heading, a.pitch, a.fov, a.origin, a.horizon,
                a.width, a.height)
    im.save(a.out, quality=86)
    print("saved", a.out, im.size, flush=True)


if __name__ == "__main__":
    sys.exit(main())
