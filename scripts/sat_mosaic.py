#!/usr/bin/env python3
"""Спутниковый мозаик посёлка Зелёная Роща (тайлы Яндекса, EPSG:3395)."""
import io
import math
import os
import re
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from PIL import Image, ImageDraw, ImageFont

OSM = "/home/ubuntu/roshcha3d/data/area.osm"
CACHE = "/tmp/sat_cache"
OUT = "/tmp/sat_village.jpg"
R = 6378137.0
E = 0.0818191908426
H = {"Referer": "https://yandex.ru/maps/", "User-Agent": "Mozilla/5.0"}
URL = ("https://core-sat.maps.yandex.net/tiles?l=sat&v=3.1502.0"
       "&x={x}&y={y}&z={z}&lang=ru_RU")


def merc(lat, lon):
    lat_rad = math.radians(lat)
    es = E * math.sin(lat_rad)
    my = math.log(math.tan(math.pi / 4 + lat_rad / 2) *
                  ((1 - es) / (1 + es)) ** (E / 2))
    return ((math.radians(lon) + math.pi) * R, (math.pi - my) * R)


def tile_xy(lat, lon, z):
    x, y = merc(lat, lon)
    n = 2 ** z
    return (x / (2 * math.pi * R) * n, y / (2 * math.pi * R) * n)


def load_poly():
    nodes, cur, refs = {}, None, None
    for line in open(OSM):
        m = re.search(r'<node id="(\d+)" lat="([-\d.]+)" lon="([-\d.]+)"', line)
        if m:
            nodes[m.group(1)] = (float(m.group(2)), float(m.group(3)))
            continue
        m = re.search(r'<way id="15215439"', line)
        if m:
            cur = []
            refs = cur
            continue
        if cur is not None:
            m = re.search(r'<nd ref="(\d+)"', line)
            if m:
                cur.append(m.group(1))
            if "</way>" in line:
                cur = None
    return [nodes[r] for r in refs if r in nodes]


def fetch(x, y, z):
    os.makedirs(CACHE, exist_ok=True)
    path = f"{CACHE}/{z}_{x}_{y}.jpg"
    if os.path.exists(path):
        return x, y, Image.open(path).convert("RGB")
    r = urllib.request.Request(URL.format(x=x, y=y, z=z), headers=H)
    data = urllib.request.urlopen(r, timeout=20).read()
    open(path, "wb").write(data)
    return x, y, Image.open(io.BytesIO(data)).convert("RGB")


def main():
    poly = load_poly()
    lats = [p[0] for p in poly]
    lons = [p[1] for p in poly]
    z = 17
    m = 120  # запас вокруг контура, м
    pad = m / (2 * math.pi * R / 2 ** z * 256)
    x0, y0 = tile_xy(max(lats), min(lons), z)
    x1, y1 = tile_xy(min(lats), max(lons), z)
    xs = range(int(x0) - 1, int(x1) + 2)
    ys = range(int(y0) - 1, int(y1) + 2)
    print(f"tiles {len(xs)}x{len(ys)} = {len(xs) * len(ys)}", flush=True)

    jobs = [(x, y, z) for y in ys for x in xs]
    tiles = {}
    with ThreadPoolExecutor(max_workers=8) as ex:
        for x, y, im in ex.map(lambda a: fetch(*a), jobs):
            tiles[(x, y)] = im
    W, Hh = len(xs) * 256, len(ys) * 256
    img = Image.new("RGB", (W, Hh))
    for (x, y), im in tiles.items():
        img.paste(im, ((x - xs.start) * 256, (y - ys.start) * 256))

    def px(lat, lon):
        tx, ty = tile_xy(lat, lon, z)
        return ((tx - xs.start) * 256, (ty - ys.start) * 256)

    pts = [px(*p) for p in poly]
    d = ImageDraw.Draw(img)
    d.line(pts + [pts[0]], fill=(255, 214, 0), width=6)
    img = img.resize((min(W, 2400), int(Hh * min(W, 2400) / W)), Image.LANCZOS)
    k = img.width / W
    d = ImageDraw.Draw(img)
    pts = [(x * k, y * k) for x, y in pts]
    d.line(pts + [pts[0]], fill=(255, 214, 0), width=4)
    fb = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
                            max(22, img.width // 55))
    fr = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
                            max(16, img.width // 90))
    cx = sum(p[0] for p in pts) / len(pts)
    top = min(p[1] for p in pts)
    t = "п. Зелёная Роща"
    tw = d.textlength(t, font=fb)
    d.rectangle([cx - tw / 2 - 12, top - 58, cx + tw / 2 + 12, top - 10],
                fill=(14, 26, 20))
    d.text((cx - tw / 2, top - 54), t, font=fb, fill=(236, 244, 238))
    d.rectangle([10, img.height - 40, 330, img.height - 8], fill=(14, 26, 20))
    d.text((18, img.height - 36), "© Яндекс (спутник) · z17", font=fr,
           fill=(170, 190, 178))
    # север
    nx, ny = img.width - 60, 70
    d.line([(nx, ny - 30), (nx, ny + 30)], fill=(236, 244, 238), width=4)
    d.polygon([(nx, ny - 44), (nx - 12, ny - 20), (nx + 12, ny - 20)],
              fill=(236, 244, 238))
    d.text((nx - 10, ny + 36), "С", font=fr, fill=(236, 244, 238))
    img.save(OUT, quality=88)
    print("saved", OUT, img.size, flush=True)


if __name__ == "__main__":
    main()
