#!/usr/bin/env python3
"""Поиск всех панорам Яндекса внутри границы посёлка Зелёная Роща.

Сэмплирует сетку и дороги внутри полигона OSM (way 15215439), опрашивает
сервис панорам и сохраняет уникальные точки в data/pano/panoramas.json.
Работает на Windows и Linux: пути считаются от корня репозитория.

Пример:
  python scripts/pano_scan.py
  python scripts/pano_scan.py --step 15 --road-step 8
"""
import argparse
import json
import math
import re
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OSM = ROOT / "data" / "area.osm"
OUT = ROOT / "data" / "pano" / "panoramas.json"
BASE = ("https://api-maps.yandex.ru/services/panoramas/1.x/?l=stv&lang=ru_RU"
        "&origin=userAction&provider=streetview")
HEADERS = {
    "Referer": "https://yandex.ru/maps/",
    "User-Agent": ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
                   "AppleWebKit/537.36 (KHTML, like Gecko) "
                   "Chrome/124.0 Safari/537.36"),
}
LAT0, LON0 = 57.556, 38.3355


def load_osm():
    """Потоковый разбор OSM: узлы и пути с тегами."""
    nodes, ways, cur = {}, [], None
    with open(OSM, encoding="utf-8") as f:
        for line in f:
            m = re.search(r'<node id="(\d+)" lat="([-\d.]+)" lon="([-\d.]+)"', line)
            if m:
                nodes[m.group(1)] = (float(m.group(2)), float(m.group(3)))
                continue
            m = re.search(r'<way id="(\d+)"', line)
            if m:
                cur = {"id": m.group(1), "refs": [], "tags": {}}
                ways.append(cur)
                continue
            m = re.search(r'<nd ref="(\d+)"', line)
            if m and cur:
                cur["refs"].append(m.group(1))
                continue
            m = re.search(r'<tag k="([^"]+)" v="([^"]*)"', line)
            if m and cur:
                cur["tags"][m.group(1)] = m.group(2)
            if "</way>" in line:
                cur = None
    return nodes, ways


def xy(lat, lon):
    return ((lon - LON0) * 111320 * math.cos(math.radians(LAT0)),
            (lat - LAT0) * 111320)


def ll(x, y):
    return (LAT0 + y / 111320,
            LON0 + x / (111320 * math.cos(math.radians(LAT0))))


def inside(poly, p):
    x, y = p
    res = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            res = not res
        j = i
    return res


def dist_to_poly(poly, p):
    """Расстояние от точки до замкнутого полигона, м."""
    if inside(poly, p):
        return 0.0
    best = float("inf")
    for a, b in zip(poly, poly[1:] + poly[:1]):
        ab = (b[0] - a[0], b[1] - a[1])
        ap = (p[0] - a[0], p[1] - a[1])
        len2 = ab[0] * ab[0] + ab[1] * ab[1]
        t = 0.0 if len2 == 0 else max(0.0, min(1.0, (ap[0] * ab[0] + ap[1] * ab[1]) / len2))
        q = (a[0] + ab[0] * t, a[1] + ab[1] * t)
        best = min(best, math.dist(p, q))
    return best


def query(p):
    """Ближайшая панорама к точке сетки (lon, lat)."""
    lat, lon = ll(*p)
    url = f"{BASE}&ll={lon:.6f},{lat:.6f}&z=17"
    try:
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=12) as r:
            data = json.load(r).get("data", {}).get("Data")
        if data and "panoramaId" in data:
            c = data["Point"]["coordinates"]
            return {
                "oid": data["panoramaId"],
                "lon": float(c[0]),
                "lat": float(c[1]),
                "imageId": data["Images"]["imageId"],
                "timestamp": data.get("timestamp", 0),
                "origin": data.get("EquirectangularProjection", {}).get("Origin", [0, 0]),
                "view": data.get("View", {}),
                "zooms": data["Images"].get("Zooms", []),
            }
    except Exception:  # noqa: BLE001 — сеть нестабильна, точку просто пропускаем
        return None
    return None


def query_oid(oid):
    """Метаданные панорамы по её oid (точки, присланные заказчиком)."""
    for attempt in range(4):
        try:
            req = urllib.request.Request(f"{BASE}&oid={oid}", headers=HEADERS)
            with urllib.request.urlopen(req, timeout=15) as r:
                data = json.load(r).get("data", {}).get("Data")
            if data and "panoramaId" in data:
                c = data["Point"]["coordinates"]
                return {
                    "oid": data["panoramaId"],
                    "lon": float(c[0]),
                    "lat": float(c[1]),
                    "imageId": data["Images"]["imageId"],
                    "timestamp": data.get("timestamp", 0),
                    "origin": data.get("EquirectangularProjection", {}).get("Origin", [0, 0]),
                    "view": data.get("View", {}),
                    "zooms": data["Images"].get("Zooms", []),
                }
        except Exception:  # noqa: BLE001 — повторяем запрос
            time.sleep(0.8 * (attempt + 1))
    print("не удалось получить oid:", oid, flush=True)
    return None


def known_oids():
    """oid из таблицы docs/pano.md — точки, присланные заказчиком."""
    path = ROOT / "docs" / "pano.md"
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8")
    return sorted(set(re.findall(r"`(1\d{9}_\d+_\d+_\d+)`", text)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--step", type=float, default=20.0, help="шаг сетки, м")
    ap.add_argument("--road-step", type=float, default=10.0, help="шаг по дорогам, м")
    ap.add_argument("--buffer", type=float, default=150.0,
                    help="буфер вокруг границы посёлка, м (0 — только внутри)")
    ap.add_argument("--threads", type=int, default=12)
    ap.add_argument("--out", default=str(OUT))
    args = ap.parse_args()

    nodes, ways = load_osm()
    village = next(w for w in ways if w["id"] == "15215439")
    poly = [xy(*nodes[r]) for r in village["refs"] if r in nodes]
    xs = [p[0] for p in poly]
    ys = [p[1] for p in poly]
    print(f"полигон: {len(poly)} точек, bbox {min(xs):.0f}..{max(xs):.0f} x "
          f"{min(ys):.0f}..{max(ys):.0f} м", flush=True)

    buf = args.buffer
    xmin, xmax = min(xs) - buf, max(xs) + buf
    ymin, ymax = min(ys) - buf, max(ys) + buf

    samples = []
    y = ymin
    while y <= ymax:
        x = xmin
        while x <= xmax:
            if dist_to_poly(poly, (x, y)) <= buf:
                samples.append((x, y))
            x += args.step
        y += args.step
    grid_count = len(samples)

    # Дороги в пределах буфера: панорамы сняты с проезжей части.
    for w in ways:
        if "highway" not in w["tags"] or not w["refs"]:
            continue
        pts = [xy(*nodes[r]) for r in w["refs"] if r in nodes]
        for a, b in zip(pts, pts[1:]):
            d = math.dist(a, b)
            n = max(1, int(d // args.road_step))
            for i in range(n):
                t = i / n
                p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                if dist_to_poly(poly, p) <= buf:
                    samples.append(p)
    print(f"точек опроса: {len(samples)} (сетка {grid_count}, дороги "
          f"{len(samples) - grid_count})", flush=True)

    known = known_oids()
    if known:
        print(f"известных oid из docs/pano.md: {len(known)}", flush=True)

    t0 = time.time()
    found = {}
    done = 0
    with ThreadPoolExecutor(max_workers=args.threads) as ex:
        for res in ex.map(query, samples):
            done += 1
            if res:
                found[res["oid"]] = res
            if done % 100 == 0:
                print(f"{done}/{len(samples)} панорам={len(found)} "
                      f"{time.time() - t0:.0f} с", flush=True)
        for res in ex.map(query_oid, known):
            if res:
                found[res["oid"]] = res

    # Оставляем точки в пределах буфера (сервис отдаёт и дальние панорамы).
    result = {}
    for oid, info in found.items():
        p = xy(info["lat"], info["lon"])
        d = dist_to_poly(poly, p)
        if d <= buf:
            info["x_m"] = round(p[0], 2)
            info["y_m"] = round(p[1], 2)
            info["dist_m"] = round(d, 1)
            result[oid] = info

    ordered = dict(sorted(result.items(), key=lambda kv: (kv[1]["lat"], kv[1]["lon"])))
    for i, (oid, info) in enumerate(ordered.items(), 1):
        info["num"] = i
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(ordered, f, ensure_ascii=False, indent=1)

    print(f"внутри контура: {len(ordered)} из {len(found)} "
          f"за {time.time() - t0:.0f} с", flush=True)
    for oid, v in ordered.items():
        print(f"{v['num']:02d} {oid} {v['lon']:.6f},{v['lat']:.6f} "
              f"{v['imageId']}", flush=True)
    print("сохранено:", out, flush=True)


if __name__ == "__main__":
    sys.exit(main())
