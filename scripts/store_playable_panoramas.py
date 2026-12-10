#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Постоянное хранилище панорам игровой зоны + GeoJSON-манифест.

Копирует equirect уровня 1 для панорам внутри data/world_boundary.geojson
в assets/panoramas/equirect/, имена: {lon}_{lat}_{oid}.jpg.
Манифест data/pano/playable_panoramas.geojson: pano ↔ coords ↔ OSM building ↔
сторона фасада. При отсутствии файла — докачка тайлов (Referer; опционально
YANDEX_PANORAMA_KEY, значение не печатается).

Пример:
  python scripts/store_playable_panoramas.py
  python scripts/store_playable_panoramas.py --download-missing
"""
from __future__ import annotations

import argparse
import json
import math
import os
import re
import shutil
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
from osm_writeback import load_dotenv  # noqa: E402

PANO_JSON = ROOT / "data" / "pano" / "panoramas.json"
BOUNDARY = ROOT / "data" / "world_boundary.geojson"
OSM = ROOT / "data" / "area.osm"
OBS = ROOT / "data" / "pano" / "building_observations.json"
CACHE_L1 = ROOT / ".manus-logs" / "pano_l1"
OUT_DIR = ROOT / "assets" / "panoramas" / "equirect"
MANIFEST = ROOT / "data" / "pano" / "playable_panoramas.geojson"
INDEX_OUT = ROOT / "assets" / "panoramas" / "index.json"

API = (
    "https://api-maps.yandex.ru/services/panoramas/1.x/"
    "?l=stv&lang=ru_RU&oid={oid}&origin=userAction&provider=streetview"
)
TILE = "https://pano.maps.yandex.net/{img}/{lvl}.{x}.{y}"
UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0 Safari/537.36"
)
LAT0, LON0 = 57.556, 38.3355
MAX_BUILDING_M = 80.0


def xy(lat: float, lon: float) -> tuple[float, float]:
    return (
        (lon - LON0) * 111320 * math.cos(math.radians(LAT0)),
        (lat - LAT0) * 111320,
    )


def point_in_poly(lon: float, lat: float, ring: list[list[float]]) -> bool:
    inside = False
    j = len(ring) - 1
    for i in range(len(ring)):
        xi, yi = ring[i][0], ring[i][1]
        xj, yj = ring[j][0], ring[j][1]
        if ((yi > lat) != (yj > lat)) and (
            lon < (xj - xi) * (lat - yi) / (yj - yi + 1e-18) + xi
        ):
            inside = not inside
        j = i
    return inside


def load_boundary_ring() -> list[list[float]]:
    data = json.loads(BOUNDARY.read_text(encoding="utf-8"))
    for feat in data["features"]:
        props = feat.get("properties") or {}
        if props.get("layer") == "world_boundary" or props.get("name") == (
            "zelenaya-roshcha-world-boundary"
        ):
            return feat["geometry"]["coordinates"][0]
    # fallback: largest polygon
    best = None
    best_n = 0
    for feat in data["features"]:
        if feat["geometry"]["type"] != "Polygon":
            continue
        ring = feat["geometry"]["coordinates"][0]
        if len(ring) > best_n:
            best, best_n = ring, len(ring)
    if not best:
        raise RuntimeError("world_boundary polygon not found")
    return best


def load_osm_buildings() -> list[dict]:
    nodes: dict[str, tuple[float, float]] = {}
    buildings: list[dict] = []
    cur = None
    with OSM.open(encoding="utf-8") as f:
        for line in f:
            m = re.search(
                r'<node id="(\d+)" lat="([-\d.]+)" lon="([-\d.]+)"', line
            )
            if m:
                nodes[m.group(1)] = (float(m.group(2)), float(m.group(3)))
                continue
            m = re.search(r'<way id="(\d+)"', line)
            if m:
                cur = {"id": m.group(1), "refs": [], "tags": {}}
                continue
            m = re.search(r'<nd ref="(\d+)"', line)
            if m and cur is not None:
                cur["refs"].append(m.group(1))
                continue
            m = re.search(r'<tag k="([^"]+)" v="([^"]*)"', line)
            if m and cur is not None:
                cur["tags"][m.group(1)] = m.group(2)
            if "</way>" in line and cur is not None:
                if "building" in cur["tags"]:
                    pts_ll = [
                        (nodes[r][0], nodes[r][1])
                        for r in cur["refs"]
                        if r in nodes
                    ]
                    if len(pts_ll) >= 3:
                        if pts_ll[0] == pts_ll[-1]:
                            pts_ll = pts_ll[:-1]
                        poly = [xy(lat, lon) for lat, lon in pts_ll]
                        cx = sum(p[0] for p in poly) / len(poly)
                        cy = sum(p[1] for p in poly) / len(poly)
                        buildings.append(
                            {
                                "id": cur["id"],
                                "addr": cur["tags"].get("addr:housenumber", ""),
                                "tags": cur["tags"],
                                "poly": poly,
                                "center": (cx, cy),
                                "pts_ll": pts_ll,
                            }
                        )
                cur = None
    return buildings


def nearest_point_on_segment(
    p: tuple[float, float], a: tuple[float, float], b: tuple[float, float]
) -> tuple[float, float, float]:
    ab = (b[0] - a[0], b[1] - a[1])
    ap = (p[0] - a[0], p[1] - a[1])
    len2 = ab[0] * ab[0] + ab[1] * ab[1]
    t = 0.0 if len2 == 0 else max(0.0, min(1.0, (ap[0] * ab[0] + ap[1] * ab[1]) / len2))
    q = (a[0] + ab[0] * t, a[1] + ab[1] * t)
    d = math.hypot(p[0] - q[0], p[1] - q[1])
    return d, q[0], q[1]


def nearest_on_poly(
    p: tuple[float, float], poly: list[tuple[float, float]]
) -> tuple[float, tuple[float, float], int]:
    best_d = float("inf")
    best_q = poly[0]
    best_edge = 0
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        d, qx, qy = nearest_point_on_segment(p, a, b)
        if d < best_d:
            best_d, best_q, best_edge = d, (qx, qy), i
    return best_d, best_q, best_edge


def bearing_deg(from_xy: tuple[float, float], to_xy: tuple[float, float]) -> float:
    dx = to_xy[0] - from_xy[0]
    dy = to_xy[1] - from_xy[1]
    return (math.degrees(math.atan2(dx, dy)) + 360.0) % 360.0


def cardinal8(deg: float) -> str:
    names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    return names[int((deg + 22.5) % 360) // 45]


def facade_side_for(pano_xy: tuple[float, float], building: dict) -> dict:
    """Сторона фасада здания, видимая с точки панорамы (наружная нормаль ребра)."""
    poly = building["poly"]
    d, q, edge_i = nearest_on_poly(pano_xy, poly)
    a = poly[edge_i]
    b = poly[(edge_i + 1) % len(poly)]
    # edge direction a→b; outward normal ≈ rotate 90° away from centroid
    ex, ey = b[0] - a[0], b[1] - a[1]
    # two normals
    n1 = (-ey, ex)
    n2 = (ey, -ex)
    cx, cy = building["center"]
    mid = ((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5)
    # pick normal pointing away from centroid
    to_c = (cx - mid[0], cy - mid[1])
    if n1[0] * to_c[0] + n1[1] * to_c[1] > 0:
        outward = n2
    else:
        outward = n1
    face_bearing = (math.degrees(math.atan2(outward[0], outward[1])) + 360.0) % 360.0
    view_bearing = bearing_deg(pano_xy, q)
    return {
        "facade_side": cardinal8(face_bearing),
        "facade_bearing_deg": round(face_bearing, 1),
        "view_bearing_deg": round(view_bearing, 1),
        "dist_m": round(d, 2),
        "edge_index": edge_i,
    }


def http_get(url: str, referer: str | None = None, api_key: str | None = None) -> bytes:
    if api_key:
        sep = "&" if "?" in url else "?"
        url = f"{url}{sep}apikey=REDACTED_PLACEHOLDER"
        # rebuild without printing: inject real key only into request URL locally
        url = url.replace("apikey=REDACTED_PLACEHOLDER", f"apikey={api_key}")
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    if referer:
        req.add_header("Referer", referer)
    with urllib.request.urlopen(req, timeout=45) as r:
        return r.read()


def download_equirect(oid: str, image_id: str, dest: Path, api_key: str | None) -> bool:
    """Скачать уровень 1 и сшить equirect.jpg. Возвращает True при успехе."""
    try:
        from PIL import Image
    except ImportError:
        print("Pillow required for download", file=sys.stderr)
        return False

    meta_raw = http_get(API.format(oid=oid), api_key=api_key)
    meta = json.loads(meta_raw)["data"]["Data"]
    img = meta["Images"]["imageId"]
    zoom = [z for z in meta["Images"]["Zooms"] if z["level"] == 1][0]
    cols = (zoom["width"] + 255) // 256
    rows = (zoom["height"] + 255) // 256
    work = ROOT / ".manus-logs" / "pano_l1" / img
    tdir = work / "tiles"
    tdir.mkdir(parents=True, exist_ok=True)

    def grab(job: tuple[int, int]) -> Path:
        x, y = job
        path = tdir / f"1.{x}.{y}.jpg"
        if path.exists() and path.stat().st_size > 0:
            return path
        for attempt in range(4):
            try:
                data = http_get(
                    TILE.format(img=img, lvl=1, x=x, y=y),
                    referer="https://yandex.ru/maps/",
                    api_key=api_key,
                )
                path.write_bytes(data)
                return path
            except Exception as exc:  # noqa: BLE001
                print(f"tile {img} {x}.{y} attempt {attempt}: {type(exc).__name__}", flush=True)
                time.sleep(1.5 * (attempt + 1))
        return path

    jobs = [(x, y) for y in range(rows) for x in range(cols)]
    with ThreadPoolExecutor(max_workers=8) as ex:
        paths = list(ex.map(grab, jobs))
    missing = [p for p in paths if not p.exists() or p.stat().st_size == 0]
    if missing:
        print(f"download incomplete for {oid}: missing {len(missing)} tiles", file=sys.stderr)
        return False

    W = cols * 256
    H = rows * 256
    canvas = Image.new("RGB", (W, H))
    for y in range(rows):
        for x in range(cols):
            tile = Image.open(tdir / f"1.{x}.{y}.jpg")
            canvas.paste(tile, (x * 256, y * 256))
    # crop to true zoom height
    canvas = canvas.crop((0, 0, zoom["width"], zoom["height"]))
    work.mkdir(parents=True, exist_ok=True)
    equirect = work / "equirect.jpg"
    canvas.save(equirect, quality=92, optimize=True)
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(equirect, dest)
    return True


def file_name(lon: float, lat: float, oid: str) -> str:
    return f"{lon:.6f}_{lat:.6f}_{oid}.jpg"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument(
        "--download-missing",
        action="store_true",
        help="докачать отсутствующие equirect (тайлы / API)",
    )
    args = ap.parse_args()
    load_dotenv()

    api_key = (
        os.environ.get("YANDEX_PANORAMA_KEY")
        or os.environ.get("YANDEX_JS_API_KEY")
        or None
    )
    # никогда не печатать ключ; только факт наличия
    print(f"YANDEX_PANORAMA_KEY: {'present' if api_key else 'absent'}")

    ring = load_boundary_ring()
    panos = json.loads(PANO_JSON.read_text(encoding="utf-8"))
    buildings = load_osm_buildings()
    obs_by_point: dict[int, list[dict]] = {}
    if OBS.exists():
        obs_data = json.loads(OBS.read_text(encoding="utf-8"))
        for o in obs_data.get("observations", []):
            obs_by_point.setdefault(int(o["point"]), []).append(o)

    OUT_DIR.mkdir(parents=True, exist_ok=True)

    features = []
    stored = 0
    copied = 0
    downloaded = 0
    missing = []
    total_bytes = 0

    items = sorted(panos.values(), key=lambda p: int(p.get("num", 0)))
    for p in items:
        lon = float(p["lon"])
        lat = float(p["lat"])
        if not point_in_poly(lon, lat, ring):
            continue
        oid = p["oid"]
        image_id = p["imageId"]
        num = int(p.get("num", 0))
        name = file_name(lon, lat, oid)
        dest = OUT_DIR / name
        src = CACHE_L1 / image_id / "equirect.jpg"

        if dest.exists() and dest.stat().st_size > 0:
            pass
        elif src.exists() and src.stat().st_size > 0:
            shutil.copy2(src, dest)
            copied += 1
        elif args.download_missing:
            ok = download_equirect(oid, image_id, dest, api_key)
            if ok:
                downloaded += 1
            else:
                missing.append(oid)
                continue
        else:
            missing.append(oid)
            continue

        size = dest.stat().st_size
        total_bytes += size
        stored += 1

        pano_xy = xy(lat, lon)
        nearest = None
        nearest_d = float("inf")
        for b in buildings:
            d, _, _ = nearest_on_poly(pano_xy, b["poly"])
            if d < nearest_d:
                nearest_d = d
                nearest = b

        facade = None
        osm_way = None
        osm_addr = None
        if nearest and nearest_d <= MAX_BUILDING_M:
            facade = facade_side_for(pano_xy, nearest)
            osm_way = nearest["id"]
            osm_addr = nearest["addr"] or None

        # наблюдения заказчика перекрывают автосопоставление
        linked_obs = obs_by_point.get(num, [])
        if linked_obs:
            # берём ближайшее по way к авто-выбору или первое
            chosen = linked_obs[0]
            for o in linked_obs:
                if osm_way and o.get("way") == osm_way:
                    chosen = o
                    break
            osm_way = chosen.get("way") or osm_way
            osm_addr = chosen.get("addr") or osm_addr
            # пересчитать сторону для выбранного здания
            match_b = next((b for b in buildings if b["id"] == osm_way), None)
            if match_b:
                facade = facade_side_for(pano_xy, match_b)

        props = {
            "num": num,
            "oid": oid,
            "imageId": image_id,
            "lon": lon,
            "lat": lat,
            "file": f"assets/panoramas/equirect/{name}",
            "bytes": size,
            "origin": p.get("origin"),
            "timestamp": p.get("timestamp"),
            "osm_building_way": osm_way,
            "osm_addr": osm_addr,
            "facade_side": (facade or {}).get("facade_side"),
            "facade_bearing_deg": (facade or {}).get("facade_bearing_deg"),
            "view_bearing_deg": (facade or {}).get("view_bearing_deg"),
            "building_dist_m": (facade or {}).get("dist_m"),
            "observations": [
                {"way": o.get("way"), "addr": o.get("addr"), "view": o.get("view")}
                for o in linked_obs
            ],
            "license": "© Яндекс; see assets/licenses/yandex-panoramas.md",
        }
        features.append(
            {
                "type": "Feature",
                "geometry": {"type": "Point", "coordinates": [lon, lat]},
                "properties": props,
            }
        )

    manifest = {
        "type": "FeatureCollection",
        "name": "zelenaya-roshcha-playable-panoramas",
        "crs": {"type": "name", "properties": {"name": "EPSG:4326"}},
        "properties": {
            "description": (
                "Панорамы внутри world_boundary: файл ↔ координаты ↔ "
                "OSM building ↔ сторона фасада"
            ),
            "source_canon": "data/pano/panoramas.json",
            "boundary": "data/world_boundary.geojson",
            "equirect_dir": "assets/panoramas/equirect",
            "level": 1,
            "count": len(features),
            "bytes_total": total_bytes,
            "copied_from_cache": copied,
            "downloaded": downloaded,
            "missing": missing,
            "generated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        },
        "features": features,
    }
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    # обновить индекс assets: все playable точки
    index = {
        "version": 2,
        "source_canon": "data/pano/panoramas.json",
        "manifest": "data/pano/playable_panoramas.geojson",
        "equirect_dir": "assets/panoramas/equirect",
        "projection": {
            "method": "WorldConfig.project(lat, lon)",
            "scene_xyz": "Vector3(local.x, eye_height_m, -local.y)",
            "do_not_use_directly": ["x_m", "y_m"],
            "yaw_from": "fposmod(origin[0] + 180.0, 360.0)",
        },
        "license": "© Яндекс; see assets/licenses/yandex-panoramas.md",
        "count": len(features),
        "points": [
            {
                "num": f["properties"]["num"],
                "oid": f["properties"]["oid"],
                "lat": f["properties"]["lat"],
                "lon": f["properties"]["lon"],
                "imageId": f["properties"]["imageId"],
                "origin": f["properties"]["origin"],
                "file": f["properties"]["file"],
                "osm_building_way": f["properties"]["osm_building_way"],
                "osm_addr": f["properties"]["osm_addr"],
                "facade_side": f["properties"]["facade_side"],
            }
            for f in features
        ],
    }
    INDEX_OUT.write_text(
        json.dumps(index, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(
        f"stored={stored} copied={copied} downloaded={downloaded} "
        f"missing={len(missing)} bytes={total_bytes} "
        f"dir={OUT_DIR} manifest={MANIFEST}"
    )
    if missing:
        print("missing oids:", ", ".join(missing[:10]), ("…" if len(missing) > 10 else ""))
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
