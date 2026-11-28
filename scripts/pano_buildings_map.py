#!/usr/bin/env python3
"""Карта зданий в контуре посёлка: way, адрес, статус сопоставления.

Зелёные — есть панорамное наблюдение, жёлтые — только адрес, красные — без
адреса. Белые точки — точки панорамного тура с номерами.

Выход: docs/pano_tour/unmatched/map.jpg
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pano_compare as pc  # noqa: E402
from fetch_tiles import lonlat_to_tile_f  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
TOUR = ROOT / "docs" / "pano_tour"
OUT = TOUR / "unmatched" / "map.jpg"
OBS = ROOT / "data" / "pano" / "building_observations.json"
LAT0, LON0 = 57.556, 38.3355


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
    village_ll = [lonlat(p) for p in village]

    z = 17
    lats = [p[0] for p in village_ll]
    lons = [p[1] for p in village_ll]
    x0f, y0f = lonlat_to_tile_f(max(lats), min(lons), z)
    x1f, y1f = lonlat_to_tile_f(min(lats), max(lons), z)
    xs = range(int(x0f) - 1, int(x1f) + 2)
    ys = range(int(y0f) - 1, int(y1f) + 2)
    W, H = len(xs) * 256, len(ys) * 256
    img = Image.new("RGB", (W, H), (52, 62, 56))
    for y in ys:
        for x in xs:
            p = ROOT / "tile_cache" / str(z) / str(x) / f"{y}.jpg"
            if p.exists():
                img.paste(Image.open(p).convert("RGB"),
                          ((x - xs.start) * 256, (y - ys.start) * 256))
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)

    def px(p):
        tx, ty = lonlat_to_tile_f(p[1], p[0], z)
        return ((tx - xs.start) * 256, (ty - ys.start) * 256)

    d.ellipse([W // 2 - 30, H // 2 - 30, W // 2 + 30, H // 2 + 30],
              outline=(255, 0, 0, 255), width=6)
    print("канвас", W, H, "точек тура", len(points))
    d.line([px(p) for p in village_ll] + [px(village_ll[0])],
           fill=(255, 214, 0, 255), width=4)
    for b in buildings:
        if not b["village"]:
            continue
        pts = [px(lonlat(p)) for p in b["poly"]]
        if b["id"] == "738456826":
            print("пример", b["id"], pts[:2])
        if b["id"] in observed:
            color = (80, 220, 120, 210)
        elif b["addr"]:
            color = (255, 210, 90, 210)
        else:
            color = (255, 90, 80, 210)
        d.polygon(pts, outline=color, fill=color[:3] + (55,))
        cx = sum(p[0] for p in pts) / len(pts)
        cy = sum(p[1] for p in pts) / len(pts)
        label = b["addr"] or b["id"]
        d.text((cx + 2, cy - 6), label, fill=(255, 255, 255, 255),
               stroke_width=2, stroke_fill=(10, 10, 10, 255))

    # Точки тура.
    for rec in points:
        x, y = px((rec["lon"], rec["lat"]))
        d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(255, 255, 255, 230),
                  outline=(20, 20, 20, 255))
        d.text((x + 5, y - 5), str(rec["num"]), fill=(255, 255, 255, 255),
               stroke_width=2, stroke_fill=(10, 10, 10, 255))

    img = Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")
    d2 = ImageDraw.Draw(img)
    d2.rectangle([10, 10, 720, 86], fill=(14, 26, 20))
    d2.text((20, 16), "Здания в контуре: 25 · зелёные — наблюдения, "
            "жёлтые — адрес, красные — без адреса", fill=(236, 244, 238))
    d2.text((20, 38), "Белые точки — точки панорамного тура; "
            "подписи — адрес или way id", fill=(180, 200, 188))
    d2.rectangle([10, H - 36, 430, H - 8], fill=(14, 26, 20))
    d2.text((18, H - 33), "© Яндекс (спутник) · © OpenStreetMap, ODbL",
            fill=(170, 190, 178))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT, quality=88)
    print("карта:", OUT, img.size)


if __name__ == "__main__":
    main()
