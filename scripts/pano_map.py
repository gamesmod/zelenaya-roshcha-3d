#!/usr/bin/env python3
"""Карта съёмки: спутниковый мозаик посёлка с пронумерованными точками
панорам из /tmp/pano_found.json (нумерация совпадает с docs/verify/tour).

Тайлы берутся из кэша /tmp/sat_cache (скачивает scripts/sat_mosaic.py);
отсутствующие заменяются серым фоном, чтобы скрипт не зависел от сети."""
import json
import os

from PIL import Image, ImageDraw, ImageFont

import sat_mosaic as sm

FOUND = "/tmp/pano_found.json"
OUT = "/tmp/sat_pano_map.jpg"
OUT2 = "/home/ubuntu/roshcha3d/docs/verify/pano_map.jpg"


def tile_cached(x, y, z):
    path = f"{sm.CACHE}/{z}_{x}_{y}.jpg"
    if os.path.exists(path):
        return Image.open(path).convert("RGB")
    return Image.new("RGB", (256, 256), (52, 62, 56))


def main():
    poly = sm.load_poly()
    lats = [p[0] for p in poly]
    lons = [p[1] for p in poly]
    z = 17
    x0, y0 = sm.tile_xy(max(lats), min(lons), z)
    x1, y1 = sm.tile_xy(min(lats), max(lons), z)
    xs = range(int(x0) - 1, int(x1) + 2)
    ys = range(int(y0) - 1, int(y1) + 2)
    W, H = len(xs) * 256, len(ys) * 256
    img = Image.new("RGB", (W, H), (52, 62, 56))
    for y in ys:
        for x in xs:
            img.paste(tile_cached(x, y, z), ((x - xs.start) * 256,
                                             (y - ys.start) * 256))
    print("mosaic", img.size, flush=True)

    def px(lat, lon):
        tx, ty = sm.tile_xy(lat, lon, z)
        return ((tx - xs.start) * 256, (ty - ys.start) * 256)

    d = ImageDraw.Draw(img)
    pts = [px(*p) for p in poly]
    d.line(pts + [pts[0]], fill=(255, 214, 0), width=5)

    found = json.load(open(FOUND))
    order = sorted(found.items(), key=lambda kv: (kv[1]["lat"], kv[1]["lon"]))
    fnum = ImageFont.truetype(
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 15)
    for i, (_pano, info) in enumerate(order, 1):
        x, y = px(info["lat"], info["lon"])
        d.ellipse([x - 9, y - 9, x + 9, y + 9], fill=(255, 80, 60),
                  outline=(20, 20, 20), width=2)
        d.text((x + 10, y - 8), str(i), font=fnum, fill=(255, 255, 255),
               stroke_width=3, stroke_fill=(20, 20, 20))

    fb = ImageFont.truetype(
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26)
    fr = ImageFont.truetype(
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 17)
    d.rectangle([10, 10, 640, 64], fill=(14, 26, 20))
    d.text((20, 16), "Точки съёмки панорам: %d" % len(order), font=fb,
           fill=(236, 244, 238))
    d.rectangle([10, H - 40, 430, H - 8], fill=(14, 26, 20))
    d.text((18, H - 36), "© Яндекс (спутник) · © OpenStreetMap, ODbL",
           font=fr, fill=(170, 190, 178))
    img.save(OUT, quality=88)
    img.save(OUT2, quality=88)
    print("saved", OUT, img.size, flush=True)


if __name__ == "__main__":
    main()
