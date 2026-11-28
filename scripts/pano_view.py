#!/usr/bin/env python3
"""Перспективный вид из полосы равнопромежуточной панорамы (equirect.png).

Пример:
  python3 scripts/pano_view.py /tmp/pano_work/<oid>/equirect.png 341.5 2 60 out.jpg 2048 6222

heading — азимут центра кадра (0 = север, по часовой), pitch — наклон,
fov — горизонтальный угол обзора, band_top — номер строки полной панорамы,
с которой начинается сохранённая полоса, full_h — полная высота панорамы.
"""
import math
import sys

from PIL import Image


def render(src, heading, pitch, fov, out, band_top=2048, full_h=6222, w=1280, h=720):
    img = Image.open(src).convert("RGB")
    W, H = img.size
    px = img.load()
    horizon_full = full_h * 0.5
    hfov = math.radians(fov)
    vfov = 2 * math.atan(math.tan(hfov / 2) * h / w)
    out_img = Image.new("RGB", (w, h))
    o = out_img.load()
    for j in range(h):
        v = (0.5 - j / h) * vfov + math.radians(pitch)
        for i in range(w):
            u = (i / w - 0.5) * hfov
            lon = math.radians(heading) + math.atan2(math.sin(u), math.cos(u) * math.cos(v))
            lat = math.atan2(math.sin(v), math.cos(u) * math.cos(v))
            x = (lon / (2 * math.pi) + 0.5) % 1.0 * W
            y = horizon_full - lat / (math.pi / 2) * (full_h / 2) - band_top
            if y < 0 or y >= H:
                o[i, j] = (30, 30, 30)
                continue
            o[i, j] = px[int(x) % W, int(y)]
    out_img.save(out)
    print("saved", out, out_img.size)


if __name__ == "__main__":
    a = sys.argv[1:]
    render(a[0], float(a[1]), float(a[2]), float(a[3]), a[4],
           int(a[5]) if len(a) > 5 else 2048,
           int(a[6]) if len(a) > 6 else 6222)
