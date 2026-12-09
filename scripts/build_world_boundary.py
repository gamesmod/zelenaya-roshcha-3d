#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Собрать data/world_boundary.geojson: ручей (Золотой / Говнетечка) ∩ панорамы.

Использует безымянный OSM waterway=stream (790970474+790970473+738456812),
обрезает legacy-AABB Яндекса с севера от ручья, пересекает с convex hull
панорам + буфер. Пишет GeoJSON (boundary, stream, pano_coverage, legacy_bbox).
"""
from __future__ import annotations

import json
import math
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path

from shapely.geometry import LineString, MultiPoint, Point, Polygon, box, mapping
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parent.parent
LEGACY_MIN_LAT, LEGACY_MIN_LON = 57.546781, 38.328535
LEGACY_MAX_LAT, LEGACY_MAX_LON = 57.557589, 38.342019
PANO_BUFFER_M = 70.0
R = 6378137.0
STREAM_WAYS = ("790970474", "790970473", "738456812")
OUT = ROOT / "data" / "world_boundary.geojson"


def m_per_deg(lat: float) -> tuple[float, float]:
    mlat = 2.0 * math.pi * R / 360.0
    return mlat, mlat * math.cos(math.radians(lat))


def buffer_lonlat_polygon(poly: Polygon, meters: float, lat0: float) -> Polygon:
    mlat, mlon = m_per_deg(lat0)
    origin_lon, origin_lat = LEGACY_MIN_LON, LEGACY_MIN_LAT

    def to_m(lon: float, lat: float) -> tuple[float, float]:
        return (lon - origin_lon) * mlon, (lat - origin_lat) * mlat

    def to_ll(x: float, y: float) -> tuple[float, float]:
        return x / mlon + origin_lon, y / mlat + origin_lat

    scaled = Polygon([to_m(lon, lat) for lon, lat in poly.exterior.coords]).buffer(meters)
    if scaled.geom_type == "MultiPolygon":
        scaled = max(scaled.geoms, key=lambda g: g.area)
    return Polygon([to_ll(x, y) for x, y in scaled.exterior.coords])


def load_stream_chain(root: ET.Element) -> LineString:
    nodes = {
        n.get("id"): (float(n.get("lon")), float(n.get("lat")))
        for n in root.findall("node")
    }

    def way_ll(wid: str) -> list[tuple[float, float]]:
        for w in root.findall("way"):
            if w.get("id") == wid:
                return [
                    nodes[nd.get("ref")]
                    for nd in w.findall("nd")
                    if nd.get("ref") in nodes
                ]
        raise KeyError(wid)

    c474, c473, c812 = way_ll("790970474"), way_ll("790970473"), way_ll("738456812")
    # W→E: reverse 474 (west→junction), to 473[0]=812 end, then reverse 812
    chain = list(reversed(c474))
    chain.append(c473[0])
    chain += list(reversed(c812[:-1]))
    clean = [chain[0]]
    for p in chain[1:]:
        if abs(p[0] - clean[-1][0]) > 1e-12 or abs(p[1] - clean[-1][1]) > 1e-12:
            clean.append(p)
    return LineString(clean)


def stream_edge_in_bbox(stream: LineString) -> list[tuple[float, float]]:
    bbox_poly = box(LEGACY_MIN_LON, LEGACY_MIN_LAT, LEGACY_MAX_LON, LEGACY_MAX_LAT)
    clipped = stream.intersection(bbox_poly)
    if clipped.geom_type == "MultiLineString":
        clipped = max(clipped.geoms, key=lambda g: g.length)
    elif clipped.geom_type == "GeometryCollection":
        lines = [g for g in clipped.geoms if g.geom_type == "LineString"]
        clipped = max(lines, key=lambda g: g.length)
    coords = list(clipped.coords)
    if coords[0][0] > coords[-1][0]:
        coords = list(reversed(coords))
    if coords[0][0] > LEGACY_MIN_LON + 1e-9:
        coords = [(LEGACY_MIN_LON, coords[0][1])] + coords
    if coords[-1][0] < LEGACY_MAX_LON - 1e-9:
        coords = coords + [(LEGACY_MAX_LON, coords[-1][1])]
    return coords


def river_trimmed_polygon(stream_edge: list[tuple[float, float]]) -> Polygon:
    ring = stream_edge + [
        (LEGACY_MAX_LON, LEGACY_MAX_LAT),
        (LEGACY_MIN_LON, LEGACY_MAX_LAT),
        (LEGACY_MIN_LON, stream_edge[0][1]),
        stream_edge[0],
    ]
    poly = Polygon(ring)
    if not poly.is_valid:
        poly = poly.buffer(0)
    return poly


def pano_coverage(panos: dict) -> Polygon:
    pts = [(v["lon"], v["lat"]) for v in panos.values()]
    hull = MultiPoint(pts).convex_hull
    lat0 = (LEGACY_MIN_LAT + LEGACY_MAX_LAT) * 0.5
    if hull.geom_type != "Polygon":
        mlat, mlon = m_per_deg(lat0)
        rad = PANO_BUFFER_M / ((mlat + mlon) * 0.5)
        return unary_union([Point(lon, lat).buffer(rad) for lon, lat in pts])
    return buffer_lonlat_polygon(hull, PANO_BUFFER_M, lat0)


def pick_component(geom, house: Point):
    if geom.geom_type == "Polygon":
        return geom
    parts = [g for g in geom.geoms if g.geom_type == "Polygon"]
    containing = [g for g in parts if g.contains(house)]
    return max(containing or parts, key=lambda g: g.area)


def main() -> None:
    osm = ET.parse(ROOT / "data" / "area.osm").getroot()
    stream = load_stream_chain(osm)
    edge = stream_edge_in_bbox(stream)
    river = river_trimmed_polygon(edge)
    panos = json.loads((ROOT / "data" / "pano" / "panoramas.json").read_text(encoding="utf-8"))
    cov = pano_coverage(panos)
    house = Point(38.336664, 57.556659)
    final = pick_component(river.intersection(cov), house).simplify(0.00002, preserve_topology=True)
    if final.is_empty:
        raise SystemExit("пустой полигон границы")

    # building / pano counts
    nodes = {
        n.get("id"): (float(n.get("lon")), float(n.get("lat")))
        for n in osm.findall("node")
    }
    b_count = hn = 0
    for w in osm.findall("way"):
        tags = {t.get("k"): t.get("v") for t in w.findall("tag")}
        if "building" not in tags:
            continue
        ring = [nodes[r.get("ref")] for r in w.findall("nd") if r.get("ref") in nodes]
        if not ring:
            continue
        clon = sum(p[0] for p in ring) / len(ring)
        clat = sum(p[1] for p in ring) / len(ring)
        if final.contains(Point(clon, clat)):
            b_count += 1
            if tags.get("addr:housenumber"):
                hn += 1
    pano_pts = [(v["lon"], v["lat"]) for v in panos.values()]
    panos_in = sum(1 for lon, lat in pano_pts if final.contains(Point(lon, lat)))

    cov_poly = cov if cov.geom_type == "Polygon" else max(list(cov.geoms), key=lambda g: g.area)
    props = {
        "name": "zelenaya-roshcha-world-boundary",
        "description": "River-trimmed (Золотой ручей / Говнетечка) ∩ panorama coverage",
        "stream_alias_caller": "Говнетечка",
        "stream_alias_osm_note": "Золотой ручей; OSM ways "
        + "+".join(STREAM_WAYS)
        + " (unnamed waterway=stream)",
        "pano_buffer_m": PANO_BUFFER_M,
        "buildings_inside": b_count,
        "buildings_with_housenumber": hn,
        "panoramas_inside": panos_in,
        "panoramas_total": len(pano_pts),
        "generated": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    fc = {
        "type": "FeatureCollection",
        "name": "zelenaya-roshcha-world-boundary",
        "crs": {"type": "name", "properties": {"name": "EPSG:4326"}},
        "features": [
            {
                "type": "Feature",
                "properties": {**props, "layer": "world_boundary"},
                "geometry": mapping(final),
            },
            {
                "type": "Feature",
                "properties": {
                    "layer": "stream",
                    "name": "Золотой ручей",
                    "caller_name": "Говнетечка",
                    "osm_ways": list(STREAM_WAYS),
                },
                "geometry": mapping(LineString(edge)),
            },
            {
                "type": "Feature",
                "properties": {"layer": "pano_coverage", "buffer_m": PANO_BUFFER_M},
                "geometry": mapping(cov_poly),
            },
            {
                "type": "Feature",
                "properties": {"layer": "legacy_bbox"},
                "geometry": mapping(
                    box(LEGACY_MIN_LON, LEGACY_MIN_LAT, LEGACY_MAX_LON, LEGACY_MAX_LAT)
                ),
            },
        ],
    }
    OUT.write_text(json.dumps(fc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    minx, miny, maxx, maxy = final.bounds
    print(
        json.dumps(
            {
                "output": str(OUT.relative_to(ROOT)),
                "aabb": [miny, minx, maxy, maxx],
                "buildings": b_count,
                "panoramas_inside": panos_in,
                "vertices": len(list(final.exterior.coords)) - 1,
            },
            ensure_ascii=False,
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
