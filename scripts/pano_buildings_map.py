#!/usr/bin/env python3
"""Карта зданий в контуре посёлка: way, адрес, статус сопоставления.

Зелёные — есть панорамное наблюдение, жёлтые — только адрес, красные — без
адреса. Белые точки — точки панорамного тура с номерами. Карта вырезается по
контуру посёлка и увеличивается вдвое для читаемости подписей.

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
SCALE = 2


def lonlat(p):
    return (LON0 + p[0] / (111320 * math.cos(math.radians(LAT0))),
            LAT0 + p[1] / 111320)


def short(way):
    """Короткая подпись way: w + последние 5 цифр."""
    return "w" + str(way)[-5:]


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

    z = 17
    lons = [p[0] for p in village_ll]
    lats = [p[1] for p in village_ll]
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

    def px(p):
        tx, ty = lonlat_to_tile_f(p[1], p[0], z)
        return ((tx - xs.start) * 256, (ty - ys.start) * 256)

    # Границы: контур посёлка + все здания + точки тура, с полями.
    pts = [px(p) for p in village_ll]
    for b in inside:
        pts += [px(lonlat(p)) for p in b["poly"]]
    for rec in points:
        pts.append(px((rec["lon"], rec["lat"])))
    pad = 55
    left = max(0, int(min(p[0] for p in pts)) - pad)
    top = max(0, int(min(p[1] for p in pts)) - pad)
    right = min(W, int(max(p[0] for p in pts)) + pad)
    bottom = min(H, int(max(p[1] for p in pts)) + pad)
    img = img.crop((left, top, right, bottom))
    img = img.resize((img.width * SCALE, img.height * SCALE), Image.LANCZOS)
    CW, CH = img.size

    overlay = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    label_font = pc.font("bold", 13)
    small_font = pc.font("regular", 12)
    title_font = pc.font("bold", 19)

    def P(p):
        x, y = px(p)
        return ((x - left) * SCALE, (y - top) * SCALE)

    d.line([P(p) for p in village_ll] + [P(village_ll[0])],
           fill=(255, 214, 0, 255), width=5)
    for b in inside:
        q = [P(lonlat(p)) for p in b["poly"]]
        if b["id"] in observed:
            color = (70, 225, 110, 230)
        elif b["addr"]:
            color = (255, 205, 70, 230)
        else:
            color = (255, 80, 70, 230)
        d.polygon(q, outline=color, fill=color[:3] + (60,), width=3)
        cx = sum(p[0] for p in q) / len(q)
        cy = sum(p[1] for p in q) / len(q)
        label = b["addr"] or short(b["id"])
        box = d.textbbox((cx, cy), label, font=label_font,
                         stroke_width=2)
        d.rectangle([box[0] - 3, box[1] - 2, box[2] + 3, box[3] + 2],
                    fill=(10, 18, 14, 215))
        d.text((cx, cy), label, font=label_font, anchor="mm",
               fill=(255, 255, 255, 255), stroke_width=1,
               stroke_fill=(10, 10, 10, 255))

    for rec in points:
        x, y = P((rec["lon"], rec["lat"]))
        d.ellipse([x - 7, y - 7, x + 7, y + 7], fill=(255, 255, 255, 240),
                  outline=(20, 20, 20, 255), width=2)
        d.text((x + 9, y - 8), str(rec["num"]), font=small_font,
               fill=(255, 255, 255, 255), stroke_width=2,
               stroke_fill=(10, 10, 10, 255))

    img = Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")
    d2 = ImageDraw.Draw(img)
    n_obs = len([b for b in inside if b["id"] in observed])
    n_addr = len([b for b in inside if b["id"] not in observed and b["addr"]])
    n_none = len(inside) - n_obs - n_addr
    d2.rectangle([12, 12, 640, 112], fill=(12, 24, 18))
    d2.text((24, 20), "Здания в контуре посёлка: %d" % len(inside),
            font=title_font, fill=(240, 248, 242))
    d2.text((24, 50), "■ наблюдение (%d)   ■ только адрес (%d)   "
            "■ без адреса (%d)" % (n_obs, n_addr, n_none),
            font=small_font, fill=(200, 215, 205))
    d2.text((24, 72), "Белые точки — точки панорамного тура; "
            "подписи — адрес или w-номер way", font=small_font,
            fill=(180, 198, 186))
    d2.rectangle([12, CH - 34, 360, CH - 10], fill=(12, 24, 18))
    d2.text((20, CH - 31), "© Яндекс (спутник) · © OpenStreetMap, ODbL",
            font=small_font, fill=(170, 190, 178))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT, quality=90)
    print("карта:", OUT, img.size)


if __name__ == "__main__":
    main()
