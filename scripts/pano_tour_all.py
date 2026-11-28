#!/usr/bin/env python3
"""Полный тур по панорамам посёлка Зелёная Роща.

Для каждой точки из data/pano/panoramas.json:
  * качает уровень 1 (7168x2493) и сшивает полотно;
  * рендерит 12 ракурсов через 30° (0…330) с учётом Origin панорамы;
  * сохраняет полосу 360°, контактный лист точки и общий лист;
  * пишет docs/pano_tour/index.json и карту точек map.jpg.

Пример:
  python scripts/pano_tour_all.py --limit 3
  python scripts/pano_tour_all.py
"""
import argparse
import datetime as dt
import io
import json
import math
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from pano_render import render  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data" / "pano" / "panoramas.json"
CACHE = ROOT / ".manus-logs" / "pano_l1"
OUT = ROOT / "docs" / "pano_tour"
HEADERS = {
    "Referer": "https://yandex.ru/maps/",
    "User-Agent": ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
                   "AppleWebKit/537.36 (KHTML, like Gecko) "
                   "Chrome/124.0 Safari/537.36"),
}
TILE = "https://pano.maps.yandex.net/{img}/1.{x}.{y}"
HEADINGS = list(range(0, 360, 30))
VW, VH = 1024, 576
FOV, PITCH, HORIZON = 90.0, -3.0, 0.69
THUMB = (320, 180)
SHEET_THUMB = (240, 135)

FONT_DIRS = [Path("C:/Windows/Fonts"), Path("/usr/share/fonts/truetype/dejavu")]
FONT_FILES = {
    "regular": ["DejaVuSans.ttf", "arial.ttf", "segoeui.ttf"],
    "bold": ["DejaVuSans-Bold.ttf", "arialbd.ttf", "segoeuib.ttf"],
}


def font(kind, size):
    for d in FONT_DIRS:
        for name in FONT_FILES[kind]:
            p = d / name
            if p.exists():
                return ImageFont.truetype(str(p), size)
    return ImageFont.load_default()


def tile_path(img, x, y):
    return CACHE / img / "tiles" / f"1.{x}.{y}.jpg"


def get_tile(img, x, y):
    p = tile_path(img, x, y)
    if p.exists() and p.stat().st_size > 0:
        return p
    p.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(4):
        try:
            req = urllib.request.Request(TILE.format(img=img, x=x, y=y),
                                         headers=HEADERS)
            with urllib.request.urlopen(req, timeout=20) as r:
                data = r.read()
            p.write_bytes(data)
            return p
        except Exception:  # noqa: BLE001 — повтор запроса
            time.sleep(0.6 * (attempt + 1))
    return p


def stitch(pano):
    """Сшитое полотно уровня 1 (7168x2493), кэш в .manus-logs."""
    img_id = pano["imageId"]
    out = CACHE / img_id / "equirect.jpg"
    if out.exists() and out.stat().st_size > 0:
        return out
    zoom = next(z for z in pano["zooms"] if z["level"] == 1)
    cols = math.ceil(zoom["width"] / 256)
    rows = math.ceil(zoom["height"] / 256)
    jobs = [(x, y) for y in range(rows) for x in range(cols)]
    with ThreadPoolExecutor(max_workers=12) as ex:
        list(ex.map(lambda j: get_tile(img_id, j[0], j[1]), jobs))
    canvas = Image.new("RGB", (cols * 256, rows * 256), (0, 0, 0))
    for x, y in jobs:
        p = tile_path(img_id, x, y)
        if p.exists() and p.stat().st_size > 0:
            canvas.paste(Image.open(p).convert("RGB"), (x * 256, y * 256))
    canvas = canvas.crop((0, 0, zoom["width"], zoom["height"]))
    canvas.save(out, quality=92)
    return out


def origin_heading(pano):
    o = pano.get("origin") or [0, 0]
    return (float(o[0]) + 180.0) % 360.0


def pano_date(pano):
    ts = pano.get("timestamp") or 0
    if not ts:
        return "—"
    return dt.datetime.fromtimestamp(ts).strftime("%d.%m.%Y")


def pano_horizon(pano):
    """Доля высоты полотна, где горизонт, из Origin[1] и размера уровня 1."""
    zoom = next(z for z in pano["zooms"] if z["level"] == 1)
    pitch = float((pano.get("origin") or [0, 0])[1])
    return 0.5 + pitch * zoom["width"] / (360.0 * zoom["height"])


def render_point(num, pano):
    src = stitch(pano)
    org = origin_heading(pano)
    hz = pano_horizon(pano)
    vdir = OUT / "views"
    vdir.mkdir(parents=True, exist_ok=True)
    files = {}
    for h in HEADINGS:
        dst = vdir / f"{num:02d}_{h:03d}.jpg"
        if not dst.exists():
            im = render(src, h, PITCH, FOV, org, hz, VW, VH)
            im.save(dst, quality=82)
        files[f"{h:03d}"] = str(dst.relative_to(OUT)).replace("\\", "/")
    return src, org, hz, files


def make_strip(num, pano, src, org):
    sdir = OUT / "strips"
    sdir.mkdir(parents=True, exist_ok=True)
    dst = sdir / f"{num:02d}.jpg"
    im = Image.open(src).convert("RGB")
    w = 2048
    h = round(im.height * w / im.width)
    im = im.resize((w, h), Image.LANCZOS)
    # Поворот полотна: x=0 — север (0°), а не левый край съёмки.
    shift = int(round(((180.0 - org) % 360.0) / 360.0 * w))
    im = Image.fromarray(np.roll(np.asarray(im), -shift, axis=1))
    header = 46
    canvas = Image.new("RGB", (w, h + header), (12, 20, 16))
    canvas.paste(im, (0, header))
    d = ImageDraw.Draw(canvas)
    fb = font("bold", 22)
    fs = font("regular", 15)
    d.text((12, 8), f"Точка {num:02d} · 360° · {pano['oid']}", font=fb,
           fill=(236, 244, 238))
    d.text((w - 430, 12), f"{pano['lon']:.6f}, {pano['lat']:.6f} · "
           f"{pano_date(pano)}", font=fs, fill=(170, 190, 178))
    for hdg in HEADINGS:
        x = hdg / 360.0 * w
        d.line([(x, header), (x, header + 18)], fill=(255, 214, 0), width=2)
        d.text((x + 3, header + 2), f"{hdg}", font=fs, fill=(255, 240, 180),
               stroke_width=2, stroke_fill=(20, 20, 20))
    canvas.save(dst, quality=85)
    return dst


def make_point_sheet(num, pano, org, files):
    pdir = OUT / "points"
    pdir.mkdir(parents=True, exist_ok=True)
    dst = pdir / f"{num:02d}.jpg"
    cols, rows = 4, 3
    tw, th = THUMB
    lab = 20
    header = 58
    W = cols * tw
    H = header + rows * (th + lab)
    canvas = Image.new("RGB", (W, H), (12, 20, 16))
    d = ImageDraw.Draw(canvas)
    fb = font("bold", 24)
    fs = font("regular", 15)
    d.text((10, 6), f"Точка {num:02d} · {pano['oid']}", font=fb,
           fill=(236, 244, 238))
    d.text((10, 34), f"{pano['lon']:.6f}, {pano['lat']:.6f} · "
           f"{pano_date(pano)} · imageId {pano['imageId']} · "
           f"центр полотна {org:.1f}°", font=fs, fill=(170, 190, 178))
    for i, hdg in enumerate(HEADINGS):
        r, c = divmod(i, cols)
        y = header + r * (th + lab)
        d.text((c * tw + 6, y + 2), f"{hdg:03d}°", font=fs,
               fill=(255, 240, 180))
        p = OUT / files[f"{hdg:03d}"]
        im = Image.open(p).resize(THUMB, Image.LANCZOS)
        canvas.paste(im, (c * tw, y + lab))
    canvas.save(dst, quality=85)
    return dst


def make_global_sheets(records, per_sheet=4):
    sdir = OUT / "sheets"
    sdir.mkdir(parents=True, exist_ok=True)
    cols, rows = 6, 2
    tw, th = SHEET_THUMB
    lab = 17
    block = 24 + rows * (th + lab)
    W = cols * tw
    H = per_sheet * block
    fb = font("bold", 17)
    fs = font("regular", 12)
    for start in range(0, len(records), per_sheet):
        part = records[start:start + per_sheet]
        canvas = Image.new("RGB", (W, H), (12, 20, 16))
        d = ImageDraw.Draw(canvas)
        for k, rec in enumerate(part):
            y0 = k * block
            d.text((6, y0 + 3), f"Точка {rec['num']:02d} · {rec['oid']} · "
                   f"{rec['lon']:.5f}, {rec['lat']:.5f}", font=fb,
                   fill=(236, 244, 238))
            for i, hdg in enumerate(HEADINGS):
                r, c = divmod(i, cols)
                y = y0 + 24 + r * (th + lab)
                d.text((c * tw + 3, y), f"{hdg:03d}°", font=fs,
                       fill=(255, 240, 180))
                p = OUT / rec["views"][f"{hdg:03d}"]
                im = Image.open(p).resize(SHEET_THUMB, Image.LANCZOS)
                canvas.paste(im, (c * tw, y + lab))
        dst = sdir / f"sheet_{start // per_sheet + 1:02d}.jpg"
        canvas.save(dst, quality=82)
        print("лист:", dst.name, flush=True)


def load_osm_poly():
    """Полигон посёлка из data/area.osm (way 15215439) в lon/lat."""
    import re
    text = (ROOT / "data" / "area.osm").read_text(encoding="utf-8")
    nodes = {}
    for m in re.finditer(r'<node id="(\d+)" lat="([-\d.]+)" lon="([-\d.]+)"', text):
        nodes[m.group(1)] = (float(m.group(2)), float(m.group(3)))
    m = re.search(r'<way id="15215439".*?</way>', text, re.S)
    refs = re.findall(r'<nd ref="(\d+)"', m.group(0))
    return [nodes[r] for r in refs if r in nodes]


def make_map(points):
    """Спутниковая карта z17 с контуром и номерами точек."""
    from fetch_tiles import lonlat_to_tile_f
    z = 17
    poly = load_osm_poly()
    lats = [p[0] for p in poly]
    lons = [p[1] for p in poly]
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

    def px(lat, lon):
        tx, ty = lonlat_to_tile_f(lat, lon, z)
        return ((tx - xs.start) * 256, (ty - ys.start) * 256)

    d = ImageDraw.Draw(img)
    pts = [px(*p) for p in poly]
    d.line(pts + [pts[0]], fill=(255, 214, 0), width=4)
    fnum = font("bold", 15)
    for rec in points:
        x, y = px(rec["lat"], rec["lon"])
        d.ellipse([x - 8, y - 8, x + 8, y + 8], fill=(255, 80, 60),
                  outline=(20, 20, 20), width=2)
        d.text((x + 9, y - 8), str(rec["num"]), font=fnum,
               fill=(255, 255, 255), stroke_width=3, stroke_fill=(20, 20, 20))
    fb = font("bold", 24)
    fr = font("regular", 15)
    d.rectangle([10, 10, 520, 56], fill=(14, 26, 20))
    d.text((20, 16), f"Точки съёмки панорам: {len(points)}", font=fb,
           fill=(236, 244, 238))
    d.rectangle([10, H - 36, 430, H - 8], fill=(14, 26, 20))
    d.text((18, H - 33), "© Яндекс (спутник) · © OpenStreetMap, ODbL",
           font=fr, fill=(170, 190, 178))
    dst = OUT / "map.jpg"
    img.save(dst, quality=88)
    print("карта:", dst, img.size, flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--only", type=str, default="")
    args = ap.parse_args()

    panos = json.loads(DATA.read_text(encoding="utf-8"))
    items = sorted(panos.items(), key=lambda kv: kv[1]["num"])
    if args.only:
        wanted = {int(s) for s in args.only.split(",") if s.strip()}
        items = [(k, v) for k, v in items if v["num"] in wanted]
    if args.limit:
        items = items[:args.limit]

    OUT.mkdir(parents=True, exist_ok=True)
    records = []
    t0 = time.time()
    for k, pano in items:
        num = pano["num"]
        print(f"[{num:02d}/{len(panos)}] {pano['oid']} …", flush=True)
        src, org, hz, files = render_point(num, pano)
        make_strip(num, pano, src, org)
        make_point_sheet(num, pano, org, files)
        records.append({
            "num": num,
            "oid": k,
            "lon": pano["lon"],
            "lat": pano["lat"],
            "x_m": pano.get("x_m"),
            "y_m": pano.get("y_m"),
            "dist_m": pano.get("dist_m"),
            "imageId": pano["imageId"],
            "timestamp": pano.get("timestamp", 0),
            "date": pano_date(pano),
            "origin": pano.get("origin"),
            "origin_heading": round(org, 2),
            "horizon": round(hz, 4),
            "views": files,
        })
        print(f"    готово, {time.time() - t0:.0f} с", flush=True)

    if not args.limit and not args.only:
        make_global_sheets(records)
        make_map(records)

    index = {
        "generated": dt.datetime.now().strftime("%Y-%m-%d %H:%M"),
        "source": "Yandex Panoramas API (© Яндекс)",
        "count": len(records),
        "view": {"width": VW, "height": VH, "fov": FOV, "pitch": PITCH,
                 "horizon": HORIZON, "headings": HEADINGS},
        "points": records,
    }
    path = OUT / "index.json"
    if args.limit or args.only:
        path = OUT / "index_part.json"
    path.write_text(json.dumps(index, ensure_ascii=False, indent=1),
                    encoding="utf-8")
    print("индекс:", path, flush=True)


if __name__ == "__main__":
    sys.exit(main())
