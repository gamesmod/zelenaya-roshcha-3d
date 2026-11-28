#!/usr/bin/env python3
"""Скачивание панорамы Яндекса по oid: тайлы уровня N и сшивка полотна.

Пример:
  python3 scripts/fetch_pano.py 1302429661_653696860_23_1747309610
  python3 scripts/fetch_pano.py <oid> --y0 8 --y1 16 --level 0

Тайлы кэшируются в /tmp/pano_work/<oid>/tiles/, полотно — equirect.png.
Referer обязателен: без него pano.maps.yandex.net отдаёт 403.
"""
import argparse
import json
import os
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor

API = ("https://api-maps.yandex.ru/services/panoramas/1.x/"
       "?l=stv&lang=ru_RU&oid={oid}&origin=userAction&provider=streetview")
TILE = "https://pano.maps.yandex.net/{img}/{lvl}.{x}.{y}"
UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/124.0 Safari/537.36")


def fetch(url, referer=None, timeout=30):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    if referer:
        req.add_header("Referer", referer)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("oid")
    ap.add_argument("--level", type=int, default=0)
    ap.add_argument("--y0", type=int, default=8)
    ap.add_argument("--y1", type=int, default=16)
    ap.add_argument("--work", default="/tmp/pano_work")
    args = ap.parse_args()

    meta = json.loads(fetch(API.format(oid=args.oid)))["data"]["Data"]
    img = meta["Images"]["imageId"]
    zoom = [z for z in meta["Images"]["Zooms"] if z["level"] == args.level][0]
    cols = (zoom["width"] + 255) // 256
    rows = (zoom["height"] + 255) // 256
    y0, y1 = max(0, args.y0), min(rows - 1, args.y1)
    print(f"oid={args.oid} imageId={img} level={args.level} "
          f"{zoom['width']}x{zoom['height']} tiles={cols}x{rows} band y{y0}..{y1}")

    tdir = os.path.join(args.work, args.oid, "tiles")
    os.makedirs(tdir, exist_ok=True)

    def grab(job):
        x, y = job
        path = os.path.join(tdir, f"{args.level}.{x}.{y}.jpg")
        if os.path.exists(path) and os.path.getsize(path) > 0:
            return path
        import time
        for attempt in range(4):
            try:
                data = fetch(TILE.format(img=img, lvl=args.level, x=x, y=y),
                             referer="https://yandex.ru/maps/")
                with open(path, "wb") as f:
                    f.write(data)
                return path
            except Exception as exc:  # noqa: BLE001
                print(f"tile {x}.{y} attempt {attempt}: {exc}", flush=True)
                time.sleep(1.5 * (attempt + 1))
        return path

    jobs = [(x, y) for y in range(y0, y1 + 1) for x in range(cols)]
    with ThreadPoolExecutor(max_workers=8) as ex:
        paths = list(ex.map(grab, jobs))
    missing = [p for p in paths if not os.path.exists(p) or os.path.getsize(p) == 0]
    print(f"tiles: {len(paths)} total, missing {len(missing)}")

    from PIL import Image
    W = cols * 256
    H = (y1 - y0 + 1) * 256
    canvas = Image.new("RGB", (W, H))
    for x, y in jobs:
        p = os.path.join(tdir, f"{args.level}.{x}.{y}.jpg")
        if os.path.exists(p) and os.path.getsize(p) > 0:
            canvas.paste(Image.open(p).convert("RGB"), (x * 256, (y - y0) * 256))
    out = os.path.join(args.work, args.oid, "equirect.png")
    canvas.save(out)
    prev = os.path.join(args.work, args.oid, "preview.jpg")
    canvas.resize((2048, max(1, int(H * 2048 / W)))).save(prev, quality=85)
    print("equirect:", out, canvas.size)
    print("preview:", prev)


if __name__ == "__main__":
    sys.exit(main())
