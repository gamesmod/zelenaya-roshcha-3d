#!/usr/bin/env python3
"""Тур по панорамам посёлка: уровень 3 (1792x623) + 4 вида на каждую точку."""
import io
import json
import math
import os
import subprocess
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from PIL import Image

FOUND = "/tmp/pano_found.json"
L3 = "/tmp/pano_l3"
TOUR = "/home/ubuntu/roshcha3d/docs/verify/tour"
H = {"Referer": "https://yandex.ru/maps/", "User-Agent": "Mozilla/5.0"}
TW, TH = 256, 256
VIEW = "scripts/pano_view.py"


def tile_url(img, x, y):
    return f"https://pano.maps.yandex.net/{img}/3.{x}.{y}"


def get_tile(img, x, y):
    path = f"{L3}/t_{img}_{x}_{y}.jpg"
    if os.path.exists(path):
        return x, y, Image.open(path).convert("RGB")
    r = urllib.request.Request(tile_url(img, x, y), headers=H)
    data = urllib.request.urlopen(r, timeout=20).read()
    open(path, "wb").write(data)
    return x, y, Image.open(io.BytesIO(data)).convert("RGB")


def build(pano, info):
    img = info["imageId"]
    out = f"{L3}/{pano}.png"
    if os.path.exists(out):
        return pano, out
    nx, ny = 7, 3
    canvas = Image.new("RGB", (nx * TW, ny * TH))
    jobs = [(img, x, y) for y in range(ny) for x in range(nx)]
    with ThreadPoolExecutor(max_workers=8) as ex:
        for x, y, im in ex.map(lambda a: get_tile(*a), jobs):
            canvas.paste(im, (x * TW, y * TH))
    canvas = canvas.crop((0, 0, 1792, 623))
    canvas.save(out)
    return pano, out


def main():
    os.makedirs(L3, exist_ok=True)
    os.makedirs(TOUR, exist_ok=True)
    found = json.load(open(FOUND))
    order = sorted(found.items(), key=lambda kv: (kv[1]["lat"], kv[1]["lon"]))
    print("panos:", len(order), flush=True)
    paths = {}
    for i, (pano, info) in enumerate(order, 1):
        p, out = build(pano, info)
        paths[pano] = out
        print(i, pano, info["lon"], info["lat"], flush=True)
    # виды: 4 направления
    hz_file = f"{L3}/horizon.json"
    horizons = json.load(open(hz_file)) if os.path.exists(hz_file) else {}
    for i, (pano, info) in enumerate(order, 1):
        hz = horizons.get(pano) or horizon_row(paths[pano])
        horizons[pano] = hz
        for h in (0, 90, 180, 270):
            dst = f"{TOUR}/{i:02d}_{h:03d}.jpg"
            if os.path.exists(dst):
                continue
            subprocess.run(["python3", VIEW, paths[pano], str(h), "-3", "78", dst,
                            "0", str(hz * 2)], check=False,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print("views", i, flush=True)
    json.dump(horizons, open(hz_file, "w"))


def horizon_row(path):
    """Строка горизонта: максимальный перепад яркости «небо → земля»."""
    im = Image.open(path).convert("L")
    W, Hh = im.size
    px = im.load()
    step = 4
    means = []
    for y in range(0, Hh, step):
        xs = range(0, W, 16)
        means.append((y, sum(px[x, y] for x in xs) / len(xs)))
    best, best_d = Hh // 2, 0.0
    for k in range(3, len(means) - 3):
        d = (means[k - 3][1] - means[k + 3][1]) / 3.0
        y = means[k][0]
        if Hh * 0.35 < y < Hh * 0.9 and d > best_d:
            best, best_d = y, d
    return int(best)


if __name__ == "__main__":
    main()
