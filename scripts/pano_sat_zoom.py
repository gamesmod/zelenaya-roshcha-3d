#!/usr/bin/env python3
"""Крупная спутниковая карта посёлка (z19) с контурами зданий.

Нужна для мелких домов, которые на панораме закрыты деревьями: видны
крыши, дворы и пристройки. Тайлы Яндекса кэшируются в tile_cache/z19.

Выход: docs/pano_tour/unmatched/sat_z19.jpg
"""
import json
import math
import sys
from pathlib import Path

import requests
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pano_compare as pc  # noqa: E402
import fetch_tiles as ft  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
TOUR = ROOT / "docs" / "pano_tour"
OUT = TOUR / "unmatched" / "sat_z19.jpg"
OBS = ROOT / "data" / "pano" / "building_observations.json"
LAT0, LON0 = 57.556, 38.3355
Z = 19


def lonlat(p):
    return (LON0 + p[0] / (111320 * math.cos(math.radians(LAT0))),
            LAT0 + p[1] / 111320)


def main():
    index = json.loads((TOUR / "index.json").read_text(encoding="utf-8"))
    points = index["points"]
    observed = set()
    if OBS.exists():
        data = json.loads(OBS.read_text(encoding="utf-8"))
        observed = {str(o.get("way")) for o in data.get("observations", [])}
    village, buildings, *_ = pc.build_inventory()
    inside = [b for b in buildings if b["village"]]
    village_ll = [lonlat(p) for p in village]

    lons = [p[0] for p in village_ll]
    lats = [p[1] for p in village_ll]
    x0f, y0f = ft.lonlat_to_tile_f(max(lats), min(lons), Z)
    x1f, y1f = ft.lonlat_to_tile_f(min(lats), max(lons), Z)
    xs = range(int(x0f) - 1, int(x1f) + 2)
    ys = range(int(y0f) - 1, int(y1f) + 2)
    W, H = len(xs) * 256, len(ys) * 256
    url = ft.read_tile_url()
    session = requests.Session()
    session.headers.update({"User-Agent": ft.USER_AGENT,
                            "Accept": "image/jpeg,image/*"})
    img = Image.new("RGB", (W, H), (52, 62, 56))
    missing = 0
    for y in ys:
        for x in xs:
            ok, _ = ft.download_one(session, url, Z, x, y)
            p = ft.tile_path(Z, x, y)
            if ok and p.exists():
                img.paste(Image.open(p).convert("RGB"),
                          ((x - xs.start) * 256, (y - ys.start) * 256))
            else:
                missing += 1

    def px(p):
        tx, ty = ft.lonlat_to_tile_f(p[1], p[0], Z)
        return ((tx - xs.start) * 256, (ty - ys.start) * 256)

    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    fb = pc.font("bold", 15)
    d.line([px(p) for p in village_ll] + [px(village_ll[0])],
           fill=(255, 214, 0, 255), width=4)
    for b in inside:
        q = [px(lonlat(p)) for p in b["poly"]]
        if b["id"] in observed:
            color = (70, 225, 110, 230)
        elif b["addr"]:
            color = (255, 205, 70, 230)
        else:
            color = (255, 80, 70, 230)
        d.polygon(q, outline=color, fill=color[:3] + (40,), width=2)
        cx = sum(p[0] for p in q) / len(q)
        cy = sum(p[1] for p in q) / len(q)
        label = b["addr"] or ("w" + b["id"][-5:])
        d.text((cx, cy), label, font=fb, anchor="mm",
               fill=(255, 255, 255, 255), stroke_width=2,
               stroke_fill=(10, 10, 10, 255))
    for rec in points:
        x, y = px((rec["lon"], rec["lat"]))
        d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(255, 255, 255, 230),
                  outline=(20, 20, 20, 255))
    img = Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")
    img.save(OUT, quality=90)
    print("sat:", OUT, img.size, "missing", missing)


if __name__ == "__main__":
    main()
