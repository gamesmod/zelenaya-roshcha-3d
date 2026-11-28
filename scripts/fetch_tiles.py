#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Загрузка тайлов Яндекса и генерация ground_cache для «Зелёной Рощи 3D».

Скрипт читает ЧЕТЫРЕ числа bbox из project.godot (единственный источник),
считает extent_m той же формулой, что WorldConfig, скачивает тайлы z=14..17
в tile_cache/z/x/y.jpg и собирает ground_cache/chunk_x_y.png 258x258
(256 м чанка + 1 px поля). Локальные координаты — наземные метры:
(Web Mercator - origin_mercator) * cos(center_lat), как в world_config.gd.

Примеры:
    python3 scripts/fetch_tiles.py --verify
    python3 scripts/fetch_tiles.py --skip-download --check
    python3 scripts/fetch_tiles.py --skip-ground
"""
from __future__ import annotations

import argparse
import json
import math
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

import numpy as np
import requests
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "project.godot"
NETWORK = ROOT / "docs" / "network.md"
TILE_DIR = ROOT / "tile_cache"
GROUND_DIR = ROOT / "ground_cache"
CHUNK = 256
GROUND_ZOOM = 17
TILE_PX = 256
R = 6378137.0
TILE_SIZE_MERC = 2.0 * math.pi * R / (2 ** GROUND_ZOOM)
USER_AGENT = "ZelenayaRoshcha3D/1.0 (offline map build; +https://github.com/)"
OVERPASS = "https://overpass.openstreetmap.fr/api/interpreter"


def parse_bbox() -> dict:
    text = PROJECT.read_text(encoding="utf-8")
    out = {}
    for key in ("min_lat", "min_lon", "max_lat", "max_lon", "center_lat", "center_lon", "padding_m"):
        m = re.search(rf"bbox/{key}\s*=\s*([-0-9.]+)", text)
        if not m:
            raise SystemExit(f"project.godot: не найден bbox/{key}")
        out[key] = float(m.group(1))
    return out


def meters_per_deg_lat() -> float:
    return 2.0 * math.pi * R / 360.0


def meters_per_deg_lon(lat: float) -> float:
    return meters_per_deg_lat() * math.cos(math.radians(lat))


def extent_m(b: dict) -> tuple[float, float]:
    center_lat = (b["min_lat"] + b["max_lat"]) * 0.5
    return (
        (b["max_lon"] - b["min_lon"]) * meters_per_deg_lon(center_lat),
        (b["max_lat"] - b["min_lat"]) * meters_per_deg_lat(),
    )


def latlon_to_mercator(lat: float, lon: float) -> tuple[float, float]:
    x = R * math.radians(lon)
    y = R * math.log(math.tan(math.radians(lat) * 0.5 + math.pi * 0.25))
    return x, y


def tile_origin_merc(tx: int, ty: int, z: int) -> tuple[float, float]:
    n = 2 ** z
    x = (tx / n) * 2.0 * math.pi * R - math.pi * R
    y = math.pi * R * (1.0 - 2.0 * ty / n)
    return x, y


E_WGS84 = 0.0818191908426  # эксцентриситет WGS84: тайлы Яндекса — EPSG:3395


def ellipsoidal_merc_y(lat: float) -> float:
    """Северная координата эллиптического Меркатора (EPSG:3395), метры."""
    phi = math.radians(lat)
    es = E_WGS84 * math.sin(phi)
    return R * math.log(math.tan(math.pi * 0.25 + phi * 0.5) * ((1.0 - es) / (1.0 + es)) ** (E_WGS84 * 0.5))


def mercator_y_to_lat(y: float) -> float:
    """Обратный сферический Меркатор (EPSG:3857) — проекция мира в Godot."""
    return math.degrees(2.0 * math.atan(math.exp(y / R)) - math.pi * 0.5)


def lonlat_to_tile_f(lat: float, lon: float, z: int) -> tuple[float, float]:
    """Дробный номер тайла Яндекса. Сетка как у XYZ, но по эллипсоиду (EPSG:3395)."""
    n = 2 ** z
    x = (lon + 180.0) / 360.0 * n
    y = (1.0 - ellipsoidal_merc_y(lat) / (math.pi * R)) / 2.0 * n
    return x, y


def read_tile_url() -> str:
    text = NETWORK.read_text(encoding="utf-8")
    m = re.search(r"https://[^\s`]+\{x\}[^\s`]*", text)
    if not m:
        raise SystemExit("docs/network.md: не найден URL с {x}/{y}/{z}")
    return m.group(0)


def tile_path(z: int, x: int, y: int) -> Path:
    return TILE_DIR / str(z) / str(x) / f"{y}.jpg"


def download_one(session: requests.Session, url: str, z: int, x: int, y: int) -> tuple[bool, str]:
    path = tile_path(z, x, y)
    if path.exists() and path.stat().st_size > 1000:
        return True, "cached"
    path.parent.mkdir(parents=True, exist_ok=True)
    full = url.replace("{x}", str(x)).replace("{y}", str(y)).replace("{z}", str(z))
    last = ""
    for attempt in range(3):
        try:
            r = session.get(full, timeout=25)
            if r.status_code != 200:
                last = f"HTTP {r.status_code}"
                time.sleep(0.8 + attempt)
                continue
            if "image" not in r.headers.get("content-type", ""):
                last = "не image/*"
                time.sleep(0.8)
                continue
            tmp = path.with_suffix(".tmp")
            tmp.write_bytes(r.content)
            img = Image.open(tmp)
            img.verify()
            if img.size != (TILE_PX, TILE_PX):
                last = f"размер {img.size}"
                tmp.unlink(missing_ok=True)
                continue
            tmp.replace(path)
            return True, "ok"
        except Exception as exc:  # noqa: BLE001 - диагностика сети важнее типа
            last = str(exc)
            time.sleep(0.8 + attempt)
    return False, last


def download_tiles(url: str, zooms: list[int], margin: int = 1) -> int:
    b = parse_bbox()
    jobs = []
    for z in zooms:
        if z >= 17:
            # По ТЗ z17 — только центр (радиус 700 м), z14–16 — вся область.
            center_lat = (b["min_lat"] + b["max_lat"]) * 0.5
            center_lon = (b["min_lon"] + b["max_lon"]) * 0.5
            dlat = 700.0 / meters_per_deg_lat()
            dlon = 700.0 / meters_per_deg_lon(center_lat)
            x0f, y0f = lonlat_to_tile_f(center_lat + dlat, center_lon - dlon, z)
            x1f, y1f = lonlat_to_tile_f(center_lat - dlat, center_lon + dlon, z)
        else:
            x0f, y0f = lonlat_to_tile_f(b["max_lat"], b["min_lon"], z)
            x1f, y1f = lonlat_to_tile_f(b["min_lat"], b["max_lon"], z)
        x0 = max(0, int(math.floor(x0f)) - margin)
        x1 = min(2 ** z - 1, int(math.floor(x1f)) + margin)
        y0 = max(0, int(math.floor(y0f)) - margin)
        y1 = min(2 ** z - 1, int(math.floor(y1f)) + margin)
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                if not tile_path(z, x, y).exists():
                    jobs.append((z, x, y))
    print(f"tile_url={url}")
    print(f"tiles_to_download={len(jobs)} zooms={zooms}")
    if not jobs:
        return 0
    session = requests.Session()
    session.headers.update({"User-Agent": USER_AGENT, "Accept": "image/jpeg,image/*"})
    ok = 0
    failed = 0
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(download_one, session, url, z, x, y) for z, x, y in jobs]
        for i, fut in enumerate(as_completed(futures), 1):
            good, note = fut.result()
            if good:
                ok += 1
            else:
                failed += 1
                if failed <= 8:
                    print(f"  FAIL {note}", file=sys.stderr)
            if i % 40 == 0 or i == len(futures):
                print(f"  tiles {i}/{len(futures)} ok={ok} fail={failed}")
    print(f"tiles_downloaded={ok} failed={failed}")
    return failed


def build_mosaic(tx0: int, ty0: int, tx1: int, ty1: int, zoom: int = GROUND_ZOOM) -> Image.Image:
    w = (tx1 - tx0 + 1) * TILE_PX
    h = (ty1 - ty0 + 1) * TILE_PX
    mosaic = Image.new("RGB", (w, h), (60, 70, 55))
    for tx in range(tx0, tx1 + 1):
        for ty in range(ty0, ty1 + 1):
            p = tile_path(zoom, tx, ty)
            if not p.exists():
                continue
            img = Image.open(p).convert("RGB")
            mosaic.paste(img, ((tx - tx0) * TILE_PX, (ty - ty0) * TILE_PX))
    return mosaic


def generate_ground() -> int:
    b = parse_bbox()
    ex, ey = extent_m(b)
    nx = int(math.ceil(ex / CHUNK))
    ny = int(math.ceil(ey / CHUNK))
    scale = math.cos(math.radians((b["min_lat"] + b["max_lat"]) * 0.5))
    origin_merc = latlon_to_mercator((b["min_lat"] + b["max_lat"]) * 0.5,
                                     (b["min_lon"] + b["max_lon"]) * 0.5)
    origin = (-nx * CHUNK / 2.0, -ny * CHUNK / 2.0)
    GROUND_DIR.mkdir(parents=True, exist_ok=True)
    missing = 0
    for cy in range(ny):
        for cx in range(nx):
            west = origin[0] + cx * CHUNK
            south = origin[1] + cy * CHUNK
            center_x = west + CHUNK * 0.5
            center_y = south + CHUNK * 0.5
            zoom = 17 if math.hypot(center_x, center_y) <= 700.0 else 16
            # локальные границы 258x258 с 1 px поля; верх изображения — север
            local_x0 = west - 1.0
            local_y_top = south + 257.0
            # Меркатор -> пиксель тайла z=17
            mx0 = origin_merc[0] + local_x0 / scale
            my_top = origin_merc[1] + local_y_top / scale
            mx1 = origin_merc[0] + (local_x0 + 258.0) / scale
            my_bottom = origin_merc[1] + (local_y_top - 258.0) / scale
            # Мир — сферический Меркатор ×cos(φ0); тайлы — EPSG:3395.
            # Долгота линейна в обоих, широту пересчитываем построчно.
            cols = np.arange(258, dtype=np.float64) + 0.5
            rows = np.arange(258, dtype=np.float64) + 0.5
            lon = np.degrees((origin_merc[0] + (local_x0 + cols) / scale) / R)
            lat = np.array([mercator_y_to_lat(origin_merc[1] + (local_y_top - r) / scale) for r in rows])
            n = 2 ** zoom
            gx = (lon + 180.0) / 360.0 * n
            gy = np.array([(1.0 - ellipsoidal_merc_y(v) / (math.pi * R)) / 2.0 * n for v in lat])
            tx0 = int(math.floor(gx.min())) - 1
            tx1 = int(math.floor(gx.max())) + 1
            ty0 = int(math.floor(gy.min())) - 1
            ty1 = int(math.floor(gy.max())) + 1
            mosaic = np.asarray(build_mosaic(tx0, ty0, tx1, ty1, zoom), dtype=np.float32)
            px = (gx - tx0) * TILE_PX - 0.5
            py = (gy - ty0) * TILE_PX - 0.5
            X, Y = np.meshgrid(px, py)
            x0 = np.clip(np.floor(X).astype(int), 0, mosaic.shape[1] - 2)
            y0 = np.clip(np.floor(Y).astype(int), 0, mosaic.shape[0] - 2)
            fx = (X - x0)[..., None]
            fy = (Y - y0)[..., None]
            top = mosaic[y0, x0] * (1 - fx) + mosaic[y0, x0 + 1] * fx
            bot = mosaic[y0 + 1, x0] * (1 - fx) + mosaic[y0 + 1, x0 + 1] * fx
            out = Image.fromarray(np.clip(top * (1 - fy) + bot * fy, 0, 255).astype(np.uint8), "RGB")
            out.save(GROUND_DIR / f"chunk_{cx}_{cy}.png", optimize=True)
            if not tile_path(zoom, tx0 + 1, ty0 + 1).exists():
                missing += 1
        print(f"  ground {cy + 1}/{ny}")
    index = {
        "chunk_size": CHUNK,
        "nx": nx,
        "ny": ny,
        "origin": [origin[0], origin[1]],
        "extent_m": [round(ex, 3), round(ey, 3)],
        "project_scale": round(scale, 8),
        "ground_zoom": GROUND_ZOOM,
        "ground_zoom_center": 17,
        "ground_zoom_outer": 16,
        "center_radius_m": 700,
        "tile_projection": "EPSG:3395",
        "tile_size": TILE_PX,
        "generated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    }
    (GROUND_DIR / "index.json").write_text(json.dumps(index, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"ground_chunks={nx * ny} missing_tiles_estimate={missing}")
    return 0


def local_object_bbox() -> tuple[float, float, float, float] | None:
    text = (ROOT / "data" / "area.osm").read_text(encoding="utf-8", errors="ignore")
    m = re.search(r'<way id="15215439"[^>]*>(.*?)</way>', text, re.S)
    if not m:
        return None
    refs = [int(x) for x in re.findall(r'<nd ref="(\d+)"', m.group(1))]
    nodes = {}
    for nm in re.finditer(r'<node id="(\d+)"[^>]*lat="([-0-9.]+)"[^>]*lon="([-0-9.]+)"', text):
        nodes[int(nm.group(1))] = (float(nm.group(2)), float(nm.group(3)))
    pts = [nodes[r] for r in refs if r in nodes]
    if not pts:
        return None
    lats = [p[0] for p in pts]
    lons = [p[1] for p in pts]
    return min(lats), min(lons), max(lats), max(lons)


def verify_bbox() -> int:
    b = parse_bbox()
    local = local_object_bbox()
    if local:
        print("object_bbox_local=%.7f,%.7f,%.7f,%.7f" % local)
    query = '[out:json][timeout:30];way(15215439);out geom;'
    try:
        r = requests.post(OVERPASS, data={"data": query}, timeout=45,
                          headers={"User-Agent": USER_AGENT})
        r.raise_for_status()
        data = r.json()
        geom = data["elements"][0]["geometry"]
        lats = [p["lat"] for p in geom]
        lons = [p["lon"] for p in geom]
        ob = (min(lats), min(lons), max(lats), max(lons))
    except Exception as exc:  # noqa: BLE001
        print(f"Overpass недоступен: {exc}", file=sys.stderr)
        print(f"verified=failed-{time.strftime('%Y-%m-%d')}")
        print("bbox не сверен")
        return 1
    mlat = meters_per_deg_lat()
    mlon = meters_per_deg_lon((b["min_lat"] + b["max_lat"]) * 0.5)
    margins = {
        "S": (ob[0] - b["min_lat"]) * mlat,
        "W": (ob[1] - b["min_lon"]) * mlon,
        "N": (b["max_lat"] - ob[2]) * mlat,
        "E": (b["max_lon"] - ob[3]) * mlon,
    }
    print("object_bbox=%.7f,%.7f,%.7f,%.7f" % ob)
    print("margins_m=" + ",".join(f"{k}:{v:.1f}" for k, v in margins.items()))
    ok = all(v >= b["padding_m"] - 2.0 for v in margins.values())
    if ok:
        print(f"verified={time.strftime('%Y-%m-%d')}")
        return 0
    print(f"verified=failed-{time.strftime('%Y-%m-%d')}")
    print("bbox не сверен: запас меньше padding_m")
    return 1


def check_extent() -> int:
    b = parse_bbox()
    ex, ey = extent_m(b)
    print("extent_m=%.2f x %.2f" % (ex, ey))
    md = ROOT / "docs" / "bbox.md"
    engine = None
    if md.exists():
        m = re.search(r"engine_extent_m\s*=\s*([0-9.]+)\s*x\s*([0-9.]+)", md.read_text(encoding="utf-8"))
        if m:
            engine = (float(m.group(1)), float(m.group(2)))
    if engine is None:
        print("engine_extent_m=не найден в docs/bbox.md; проверка пропущена")
        return 0
    dx = abs(engine[0] - ex)
    dy = abs(engine[1] - ey)
    print("engine_extent_m=%.2f x %.2f | deviation=%.3f x %.3f м" % (engine[0], engine[1], dx, dy))
    if dx <= 0.5 and dy <= 0.5:
        print("extent_check=ok")
        return 0
    print("extent_check=FAIL (>0.5 м)")
    return 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Тайлы и ground_cache «Зелёной Рощи 3D»")
    parser.add_argument("--verify", action="store_true", help="повторная сверка bbox через Overpass")
    parser.add_argument("--check", action="store_true", help="сверить extent_m с docs/bbox.md")
    parser.add_argument("--skip-download", action="store_true")
    parser.add_argument("--skip-ground", action="store_true")
    parser.add_argument("--zooms", default="14,15,16,17")
    args = parser.parse_args()
    b = parse_bbox()
    ex, ey = extent_m(b)
    print("bbox=%.6f,%.6f,%.6f,%.6f" % (b["min_lat"], b["min_lon"], b["max_lat"], b["max_lon"]))
    print("extent_m=%.2f x %.2f" % (ex, ey))
    rc = 0
    if args.verify:
        rc |= verify_bbox()
    if args.check:
        rc |= check_extent()
    if not args.skip_download:
        rc |= 1 if download_tiles(read_tile_url(), [int(z) for z in args.zooms.split(",")]) else 0
    if not args.skip_ground:
        rc |= generate_ground()
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
