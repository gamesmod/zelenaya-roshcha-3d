#!/usr/bin/env python3
"""Широкие ракурсы крупных корпусов без адреса.

Для каждого way задан список точек тура; рендер идёт в центр полигона с
широким FOV, чтобы в кадр попал весь фасад, а не угол. Результат —
docs/pano_tour/unmatched/wide/<way>_p<точка>.jpg и контактные листы
wide_<way>.jpg (2×2).
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pano_compare as pc  # noqa: E402
from pano_render import render  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
TOUR = ROOT / "docs" / "pano_tour"
OUT = TOUR / "unmatched" / "wide"
W, H = 1280, 720

# way: (высота для наклона, [(точка, FOV), ...])
PLAN = {
    "738456820": (15.0, [(55, 48), (53, 48), (41, 50), (22, 50)]),
    "738456824": (12.0, [(22, 50), (55, 50), (40, 45), (45, 45)]),
    "738456825": (15.0, [(46, 48), (15, 48), (41, 48), (20, 50)]),
    "738456826": (12.0, [(32, 50), (16, 50), (31, 50), (24, 50)]),
}


def centroid(poly):
    return (sum(p[0] for p in poly) / len(poly),
            sum(p[1] for p in poly) / len(poly))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    index = json.loads((TOUR / "index.json").read_text(encoding="utf-8"))
    by_num = {p["num"]: p for p in index["points"]}
    _v, buildings, *_ = pc.build_inventory()
    by_id = {b["id"]: b for b in buildings}
    for way, (height, views) in PLAN.items():
        b = by_id[way]
        cx, cy = centroid(b["poly"])
        tiles = []
        for num, fov in views:
            rec = by_num[num]
            d = math.hypot(rec["x_m"] - cx, rec["y_m"] - cy)
            hdg = round(pc.bearing((rec["x_m"], rec["y_m"]), (cx, cy)) / 5) * 5
            pitch = math.degrees(math.atan((0.45 * height - 2.0) / max(d, 5)))
            src = (ROOT / ".manus-logs" / "pano_l1" / rec["imageId"]
                   / "equirect.jpg")
            if not src.exists():
                print("нет полотна", way, num, flush=True)
                continue
            im = render(src, hdg, pitch, fov, rec["origin_heading"],
                        rec["horizon"], W, H)
            dst = OUT / f"{way}_p{num:02d}.jpg"
            im.save(dst, quality=90)
            tiles.append((dst, num, hdg, d))
            print("вид", way, num, f"d={d:.0f}", f"hdg={hdg:.0f}",
                  flush=True)
        if not tiles:
            continue
        tw, th, lab = 800, 450, 28
        sheet = Image.new("RGB", (2 * tw, 2 * (th + lab)), (12, 20, 16))
        d = ImageDraw.Draw(sheet)
        fb = pc.font("bold", 17)
        for i, (path, num, hdg, dist) in enumerate(tiles[:4]):
            r, col = divmod(i, 2)
            x, y = col * tw, r * (th + lab)
            sheet.paste(Image.open(path).resize((tw, th), Image.LANCZOS),
                        (x, y + lab))
            d.text((x + 5, y + 4), f"{way} · точка {num:02d} · "
                   f"{hdg:.0f}° · {dist:.0f} м", font=fb,
                   fill=(236, 244, 238))
        sheet.save(OUT / f"wide_{way}.jpg", quality=88)
        print("лист", way, flush=True)


if __name__ == "__main__":
    main()
