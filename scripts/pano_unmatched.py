#!/usr/bin/env python3
"""Анализ зданий в контуре посёлка, оставшихся без сопоставления.

Для каждого здания из контура (way 15215439) выбирает лучшую точку
панорамного тура, рендерит фасад и собирает контактный лист. Здания без
адреса/паспорта/наблюдения помечаются в отчёте как «оставшиеся».

Выход:
  docs/pano_tour/unmatched/way_<id>.jpg — фасады;
  docs/pano_tour/unmatched/sheet.jpg    — общий лист;
  docs/pano_tour/unmatched_buildings.json;
  docs/pano_tour/unmatched_buildings.md — заготовка отчёта.

Пример:
  python scripts/pano_unmatched.py
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pano_compare as pc  # noqa: E402
from pano_render import render  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
TOUR = ROOT / "docs" / "pano_tour"
OUT = TOUR / "unmatched"
INDEX = TOUR / "index.json"
OBS = ROOT / "data" / "pano" / "building_observations.json"
PASSPORTS = ROOT / "data" / "houses_passport.json"
W, H = 1024, 768
THUMB = (360, 270)


def font(kind, size):
    return pc.font(kind, size)


def best_point(points, poly):
    """Точка в 10–60 м, ближайшая к 30 м; иначе ближайшая."""
    cands = []
    for rec in points:
        d, q = pc.nearest_poly((rec["x_m"], rec["y_m"]), poly)
        cands.append((d, rec, q))
    good = [c for c in cands if 10.0 <= c[0] <= 60.0]
    if good:
        return min(good, key=lambda c: abs(c[0] - 30.0))
    return min(cands, key=lambda c: c[0])


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    index = json.loads(INDEX.read_text(encoding="utf-8"))
    points = index["points"]
    by_num = {p["num"]: p for p in points}
    passports = pc.load_passports()
    observed = set()
    if OBS.exists():
        data = json.loads(OBS.read_text(encoding="utf-8"))
        for obs in data.get("observations", []):
            observed.add(str(obs.get("way")))

    _village, buildings, *_ = pc.build_inventory()
    rows = []
    for b in sorted([x for x in buildings if x["village"]],
                    key=lambda x: (x["addr"] or "~", x["id"])):
        d, rec, q = best_point(points, b["poly"])
        hdg = round(pc.bearing((rec["x_m"], rec["y_m"]), q) / 5.0) * 5.0
        psp = passports.get(pc.norm_house(b["addr"])) if b["addr"] else None
        assumed = b["height"]
        if psp and psp.get("floors_above"):
            assumed = float(psp["floors_above"]) * 3.0
        if b["area"] < 300 and not psp:
            assumed = min(assumed, 8.0)
        vfov = math.degrees(2 * math.atan(0.7 * assumed / max(d, 5.0)))
        fov = math.degrees(2 * math.atan(
            math.tan(math.radians(vfov) / 2) * 4.0 / 3.0))
        fov = max(22.0, min(70.0, fov))
        pitch = math.degrees(math.atan((0.45 * assumed - 2.0) / max(d, 5.0)))
        src = (ROOT / ".manus-logs" / "pano_l1" / rec["imageId"]
               / "equirect.jpg")
        dst = OUT / f"way_{b['id']}.jpg"
        if src.exists():
            im = render(src, hdg, pitch, fov, rec["origin_heading"],
                        rec["horizon"], W, H)
            im.save(dst, quality=90)
        else:
            print("нет полотна:", rec["num"], src, flush=True)
            continue
        rows.append({
            "way": b["id"], "addr": b["addr"], "area": round(b["area"], 1),
            "osm_levels": b["levels"], "osm_height": b["height"],
            "passport": psp, "point": rec["num"], "dist": round(d, 1),
            "bearing": hdg, "view": f"{rec['num']:02d}_{int(hdg):03d}.jpg",
            "file": str(dst.relative_to(TOUR)).replace("\\", "/"),
            "observed": b["id"] in observed,
            "assumed_height": assumed, "fov": round(fov, 1),
        })
        print("фасад:", b["id"], b["addr"] or "—", rec["num"], round(d),
              round(hdg), flush=True)

    (TOUR / "unmatched_buildings.json").write_text(
        json.dumps(rows, ensure_ascii=False, indent=1), encoding="utf-8")

    # Контактный лист 5×5.
    cols = 5
    tw, th = THUMB
    lab = 34
    sheet = Image.new("RGB", (cols * tw, math.ceil(len(rows) / cols) * (th + lab)),
                      (12, 20, 16))
    d = ImageDraw.Draw(sheet)
    fb = font("bold", 15)
    fs = font("regular", 12)
    for i, r in enumerate(rows):
        row, col = divmod(i, cols)
        x, y = col * tw, row * (th + lab)
        im = Image.open(OUT / Path(r["file"]).name).resize(THUMB, Image.LANCZOS)
        sheet.paste(im, (x, y + lab))
        mark = "набл." if r["observed"] else ("адрес" if r["addr"] else "без адреса")
        color = (150, 230, 170) if r["observed"] else (
            (240, 210, 120) if r["addr"] else (240, 150, 140))
        d.text((x + 4, y + 2), f"{r['way']} · {r['addr'] or '—'} · "
               f"{r['area']:.0f} м²", font=fb, fill=color)
        d.text((x + 4, y + 18), f"точка {r['point']:02d} · {r['dist']:.0f} м · "
               f"{r['bearing']:.0f}° · {mark}", font=fs, fill=(200, 214, 205))
    sheet.save(OUT / "sheet.jpg", quality=88)
    print("лист:", OUT / "sheet.jpg", flush=True)

    # Заготовка отчёта: заполняется вручную по листу.
    lines = [
        "# Оставшиеся здания в контуре: заготовка анализа\n",
        "| Way | Адрес | Площадь | OSM | Паспорт | Точка | Дистанция | Ракурс | "
        "Наблюдение | Этажи | Высота | Цвет / крыша | Заметки |",
        "|---|---|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for r in rows:
        psp = r["passport"]
        psp_s = (f"{psp['floors_above']:.0f} эт." if psp and
                 psp.get("floors_above") else "—")
        osm_s = f"{r['osm_levels']:.0f} эт." if r["osm_levels"] else "—"
        lines.append(
            f"| {r['way']} | {r['addr'] or '—'} | {r['area']:.0f} | {osm_s} | "
            f"{psp_s} | {r['point']:02d} | {r['dist']:.0f} м | "
            f"[{r['view']}](views/{r['view']}) | "
            f"{'да' if r['observed'] else '—'} |  |  |  |  |")
    lines.append("")
    (TOUR / "unmatched_buildings.md").write_text("\n".join(lines),
                                                 encoding="utf-8")
    print("отчёт:", TOUR / "unmatched_buildings.md", flush=True)


if __name__ == "__main__":
    main()
