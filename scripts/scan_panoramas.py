#!/usr/bin/env python3
"""Поиск всех панорам Яндекса в пределах контура посёлка (place=village).

Сэмплирует сетку и дороги внутри полигона, опрашивает сервис панорам
параллельно и сохраняет уникальные точки в /tmp/pano_found.json.
"""
import json
import math
import re
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

OSM = "/home/ubuntu/roshcha3d/data/area.osm"
BASE = ("https://api-maps.yandex.ru/services/panoramas/1.x/?l=stv&lang=ru_RU"
        "&origin=userAction&provider=streetview")
H = {"Referer": "https://yandex.ru/maps/", "User-Agent": "Mozilla/5.0"}
LAT0, LON0 = 57.556, 38.3355


def load_osm():
    nodes, ways, cur = {}, [], None
    for line in open(OSM):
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
    return (LAT0 + y / 111320, LON0 + x / (111320 * math.cos(math.radians(LAT0))))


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


def main():
    nodes, ways = load_osm()
    village = next(w for w in ways if w["id"] == "15215439")
    poly = [xy(*nodes[r]) for r in village["refs"] if r in nodes]
    xs = [p[0] for p in poly]
    ys = [p[1] for p in poly]
    print(f"polygon: {len(poly)} pts, bbox {min(xs):.0f}..{max(xs):.0f} x "
          f"{min(ys):.0f}..{max(ys):.0f}", flush=True)

    step = 25.0
    samples = []
    y = min(ys)
    while y <= max(ys):
        x = min(xs)
        while x <= max(xs):
            if inside(poly, (x, y)):
                samples.append((x, y))
            x += step
        y += step
    # дороги внутри контура
    for w in ways:
        if "highway" not in w["tags"] or not w["refs"]:
            continue
        pts = [xy(*nodes[r]) for r in w["refs"] if r in nodes]
        for a, b in zip(pts, pts[1:]):
            d = math.dist(a, b)
            n = max(1, int(d // 20))
            for i in range(n):
                t = i / n
                p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                if inside(poly, p):
                    samples.append(p)
    print("samples:", len(samples), flush=True)

    def query(p):
        lat, lon = ll(*p)
        url = f"{BASE}&ll={lon:.6f},{lat:.6f}&z=17"
        try:
            r = urllib.request.Request(url, headers=H)
            j = json.load(urllib.request.urlopen(r, timeout=10))
            d = j.get("data", {}).get("Data")
            if d and "panoramaId" in d:
                c = d["Point"]["coordinates"]
                return (d["panoramaId"], c[0], c[1], d["Images"]["imageId"])
        except Exception:
            return None
        return None

    t0 = time.time()
    found = {}
    done = 0
    with ThreadPoolExecutor(max_workers=10) as ex:
        for res in ex.map(query, samples):
            done += 1
            if res:
                found[res[0]] = res[1:]
            if done % 50 == 0:
                print(f"{done}/{len(samples)} panos={len(found)} "
                      f"{time.time() - t0:.0f}s", flush=True)

    out = {pid: {"lon": v[0], "lat": v[1], "imageId": v[2]}
           for pid, v in found.items()}
    json.dump(out, open("/tmp/pano_found.json", "w"), indent=1)
    print(f"unique: {len(found)} in {time.time() - t0:.0f}s", flush=True)
    for pid, v in sorted(out.items(), key=lambda kv: (kv[1]["lat"], kv[1]["lon"])):
        print(pid, f"{v['lon']:.6f},{v['lat']:.6f}", v["imageId"], flush=True)


if __name__ == "__main__":
    main()
