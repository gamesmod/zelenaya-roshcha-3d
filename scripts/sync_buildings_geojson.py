#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Синхронизация зданий Зелёной Рощи в единый GeoJSON.

Читает OSM footprints из data/area.osm (опционально Overpass по bbox [world]),
дополняет атрибуты из кэша Runet-паспортов (mkdbase/ГИС ЖКХ), панорамных
наблюдений и step0-дампа, пишет data/buildings.geojson (+ data/core.geojson)
с gap-флагами и osm_tags для OSM2World/BlenderGIS/Blosm.

Первичный источник паспортов — online Runet; локальный JSON — кэш
(scripts/fetch_passports.py). Пилот без API-ключей. Overpass — без auth.

Примеры:
    python3 scripts/sync_buildings_geojson.py
    python3 scripts/sync_buildings_geojson.py --overpass
    python3 scripts/sync_buildings_geojson.py -o data/buildings.geojson
"""
from __future__ import annotations

import argparse
import json
import math
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "project.godot"
OSM_PATH = ROOT / "data" / "area.osm"
PASSPORTS_PATH = ROOT / "data" / "houses_passport.json"
OBSERVATIONS_PATH = ROOT / "data" / "pano" / "building_observations.json"
PANORAMAS_PATH = ROOT / "data" / "pano" / "panoramas.json"
STEP0_RING = ROOT / "docs" / "step0" / "buildings_ring.json"
OUT_DEFAULT = ROOT / "data" / "buildings.geojson"
CORE_ALIAS = ROOT / "data" / "core.geojson"
BOUNDARY_PATH = ROOT / "data" / "world_boundary.geojson"

OVERPASS_URL = "https://overpass.openstreetmap.fr/api/interpreter"
FLOOR_HEIGHT_M = 3.0
PANO_LINK_RADIUS_M = 60.0
USER_AGENT = "ZelenayaRoshcha3D/1.0 (building-geojson-sync; local)"

# Special cases (caller overrides). Highest attribute priority.
SPECIAL_CASES: dict[str, dict[str, Any]] = {
    # Дом 5: мансарда + железная черепица (way 738456821).
    "738456821": {
        "addr_housenumber": "5",
        "addr_place": "посёлок Зелёная Роща",
        "roof_type": "mansard",
        "roof_material": "metal_tile",
        "roof_material_ru": "железная черепица",
        "facade_ref": "data/pano/house5_facade.png",
        "panorama_ref": "1302429661_653696860_23_1747309610",
        "note": "caller: мансарда + железная черепица; фасад house5_facade.png",
    },
}

WALL_RU_TO_CANON = {
    "кирпич": "brick",
    "панель": "panel",
    "железобетон": "concrete",
    "дерево": "wood",
    "блок": "block",
    "монолит": "concrete",
}

ROOF_MATERIAL_CANON = {
    "metal": "metal",
    "metal_tile": "metal_tile",
    "metal tiles": "metal_tile",
    "железная черепица": "metal_tile",
    "металлочерепица": "metal_tile",
    "tiles": "tiles",
    "tile": "tiles",
    "slate": "slate",
    "concrete": "concrete",
    "eternit": "eternit",
    "grass": "grass",
}

ROOF_MATERIAL_RU = {
    "metal_tile": "железная черепица",
    "metal": "металл",
    "tiles": "черепица",
    "slate": "шифер",
    "concrete": "бетон",
}


def parse_bbox() -> dict[str, float]:
    text = PROJECT.read_text(encoding="utf-8")
    out: dict[str, float] = {}
    for key in ("min_lat", "min_lon", "max_lat", "max_lon"):
        m = re.search(rf"bbox/{key}\s*=\s*([-0-9.]+)", text)
        if not m:
            raise SystemExit(f"project.godot: не найден bbox/{key}")
        out[key] = float(m.group(1))
    return out


def in_bbox(lat: float, lon: float, bbox: dict[str, float]) -> bool:
    return (
        bbox["min_lat"] <= lat <= bbox["max_lat"]
        and bbox["min_lon"] <= lon <= bbox["max_lon"]
    )


def _point_in_ring(lon: float, lat: float, ring: list[list[float]]) -> bool:
    inside = False
    n = len(ring)
    if n < 3:
        return False
    j = n - 1
    for i in range(n):
        xi, yi = ring[i][0], ring[i][1]
        xj, yj = ring[j][0], ring[j][1]
        intersect = ((yi > lat) != (yj > lat)) and (
            lon < (xj - xi) * (lat - yi) / ((yj - yi) or 1e-16) + xi
        )
        if intersect:
            inside = not inside
        j = i
    return inside


def load_boundary_rings(path: Path) -> list[list[list[float]]]:
    """Внешние кольца из data/world_boundary.geojson (lon,lat)."""
    data = json.loads(path.read_text(encoding="utf-8"))
    preferred: list[list[list[float]]] = []
    fallback: list[list[list[float]]] = []
    for feat in data.get("features") or []:
        props = feat.get("properties") or {}
        geom = feat.get("geometry") or {}
        rings: list[list[list[float]]] = []
        if geom.get("type") == "Polygon":
            rings.append(geom["coordinates"][0])
        elif geom.get("type") == "MultiPolygon":
            for poly in geom["coordinates"]:
                rings.append(poly[0])
        if props.get("layer") == "world_boundary" or props.get("name") == (
            "zelenaya-roshcha-world-boundary"
        ):
            preferred.extend(rings)
        else:
            fallback.extend(rings)
    return preferred or fallback


def in_frame(
    lat: float,
    lon: float,
    bbox: dict[str, float],
    boundary_rings: list[list[list[float]]] | None,
) -> bool:
    """world_boundary при наличии, иначе AABB [world]."""
    if boundary_rings:
        return any(_point_in_ring(lon, lat, ring) for ring in boundary_rings)
    return in_bbox(lat, lon, bbox)


def meters_per_deg_lon(lat: float) -> float:
    return 111320.0 * math.cos(math.radians(lat))


def dist_m(a: tuple[float, float], b: tuple[float, float]) -> float:
    """a/b = (lat, lon)."""
    dlat = (a[0] - b[0]) * 111320.0
    dlon = (a[1] - b[1]) * meters_per_deg_lon((a[0] + b[0]) * 0.5)
    return math.hypot(dlat, dlon)


def norm_house(value: str) -> str:
    s = str(value).strip().upper()
    s = s.replace("ЛИТ.", "").replace("ЛИТЕР", "").replace(" ", "")
    s = s.translate(str.maketrans("АВСЕНКМОРТХУ", "ABCEHKMOPTXY"))
    return re.sub(r"[^0-9A-Z]", "", s)


def canon_roof_material(value: str | None) -> tuple[str | None, str | None]:
    if not value:
        return None, None
    raw = str(value).strip()
    key = ROOF_MATERIAL_CANON.get(raw.lower(), raw.lower().replace(" ", "_"))
    ru = ROOF_MATERIAL_RU.get(key)
    if raw.lower() in ("железная черепица", "металлочерепица"):
        ru = "железная черепица"
    return key, ru


def canon_wall_material(value: str | None, ru_hint: str | None = None) -> tuple[str | None, str | None]:
    ru = ru_hint.strip() if ru_hint else None
    if value:
        v = str(value).strip().lower()
        if v in WALL_RU_TO_CANON:
            return WALL_RU_TO_CANON[v], ru or value
        return v, ru
    if ru:
        mapped = WALL_RU_TO_CANON.get(ru.lower())
        return mapped, ru
    return None, None


def fmt_num(value: float | int | None) -> float | None:
    if value is None:
        return None
    v = float(value)
    if abs(v - round(v)) < 1e-6:
        return float(int(round(v)))
    return round(v, 2)


def ring_centroid(ring: list[tuple[float, float]]) -> tuple[float, float] | None:
    """ring of (lat, lon)."""
    if len(ring) < 3:
        return None
    pts = ring[:-1] if ring[0] == ring[-1] else ring
    if not pts:
        return None
    return (
        sum(p[0] for p in pts) / len(pts),
        sum(p[1] for p in pts) / len(pts),
    )


def load_osm_buildings(path: Path) -> tuple[dict[str, tuple[float, float]], list[dict[str, Any]]]:
    nodes: dict[str, tuple[float, float]] = {}
    buildings: list[dict[str, Any]] = []
    for _event, elem in ET.iterparse(path, events=("end",)):
        if elem.tag == "node":
            nodes[elem.attrib["id"]] = (
                float(elem.attrib["lat"]),
                float(elem.attrib["lon"]),
            )
            elem.clear()
        elif elem.tag == "way":
            tags = {t.attrib["k"]: t.attrib["v"] for t in elem.findall("tag")}
            if "building" in tags:
                refs = [nd.attrib["ref"] for nd in elem.findall("nd")]
                ring: list[tuple[float, float]] = []
                for ref in refs:
                    if ref in nodes:
                        ring.append(nodes[ref])
                buildings.append(
                    {
                        "id": elem.attrib["id"],
                        "tags": tags,
                        "ring": ring,  # (lat, lon)
                        "source_file": "osm",
                    }
                )
            elem.clear()
        elif elem.tag == "relation":
            elem.clear()
    return nodes, buildings


def fetch_overpass_buildings(bbox: dict[str, float]) -> list[dict[str, Any]]:
    query = f"""[out:json][timeout:60];
(
  way["building"]({bbox['min_lat']},{bbox['min_lon']},{bbox['max_lat']},{bbox['max_lon']});
);
out body;
>;
out skel qt;
"""
    data = urllib.parse.urlencode({"data": query}).encode("utf-8")
    req = urllib.request.Request(
        OVERPASS_URL,
        data=data,
        headers={"User-Agent": USER_AGENT, "Content-Type": "application/x-www-form-urlencoded"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=90) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
        print(f"warn: Overpass недоступен ({exc}); продолжаем без него", file=sys.stderr)
        return []

    nodes: dict[str, tuple[float, float]] = {}
    ways: list[dict[str, Any]] = []
    for el in payload.get("elements", []):
        if el.get("type") == "node":
            nodes[str(el["id"])] = (float(el["lat"]), float(el["lon"]))
        elif el.get("type") == "way" and "building" in (el.get("tags") or {}):
            ways.append(el)

    out: list[dict[str, Any]] = []
    for way in ways:
        refs = [str(n) for n in way.get("nodes", [])]
        ring = [nodes[r] for r in refs if r in nodes]
        out.append(
            {
                "id": str(way["id"]),
                "tags": dict(way.get("tags") or {}),
                "ring": ring,
                "source_file": "overpass",
            }
        )
    return out


def load_passports() -> dict[str, dict[str, Any]]:
    if not PASSPORTS_PATH.exists():
        return {}
    data = json.loads(PASSPORTS_PATH.read_text(encoding="utf-8"))
    out: dict[str, dict[str, Any]] = {}
    for item in data:
        key = norm_house(item.get("house", ""))
        if key and key not in out:
            out[key] = item
    return out


def load_observations() -> dict[str, dict[str, Any]]:
    if not OBSERVATIONS_PATH.exists():
        return {}
    data = json.loads(OBSERVATIONS_PATH.read_text(encoding="utf-8"))
    out: dict[str, dict[str, Any]] = {}
    for obs in data.get("observations", []):
        wid = str(obs.get("way", "")).strip()
        if wid:
            out[wid] = obs
    return out


def load_panoramas() -> list[dict[str, Any]]:
    if not PANORAMAS_PATH.exists():
        return []
    data = json.loads(PANORAMAS_PATH.read_text(encoding="utf-8"))
    if isinstance(data, dict):
        return list(data.values())
    return list(data)


def load_step0_by_id() -> dict[str, dict[str, Any]]:
    if not STEP0_RING.exists():
        return {}
    data = json.loads(STEP0_RING.read_text(encoding="utf-8"))
    out: dict[str, dict[str, Any]] = {}
    for el in data.get("elements", []):
        if el.get("type") == "way":
            out[str(el["id"])] = el
    return out


def nearest_panorama(
    centroid: tuple[float, float] | None,
    panoramas: list[dict[str, Any]],
    radius_m: float = PANO_LINK_RADIUS_M,
) -> str | None:
    if centroid is None or not panoramas:
        return None
    best_oid = None
    best_d = radius_m
    for p in panoramas:
        try:
            lat = float(p["lat"])
            lon = float(p["lon"])
        except (KeyError, TypeError, ValueError):
            continue
        d = dist_m(centroid, (lat, lon))
        if d <= best_d:
            best_d = d
            best_oid = str(p.get("oid") or "")
    return best_oid or None


def parse_float(value: Any) -> float | None:
    if value is None or value == "":
        return None
    try:
        return float(str(value).replace(",", "."))
    except ValueError:
        return None


def build_addr(
    tags: dict[str, str],
    special: dict[str, Any] | None,
    obs: dict[str, Any] | None,
) -> dict[str, Any] | None:
    housenumber = tags.get("addr:housenumber", "") or ""
    place = tags.get("addr:place", "") or ""
    street = tags.get("addr:street", "") or ""

    if obs and obs.get("addr") and (obs.get("set_addr") or not housenumber):
        housenumber = str(obs["addr"])
        if not place and not street:
            place = "посёлок Зелёная Роща"

    if special:
        if special.get("addr_housenumber"):
            housenumber = str(special["addr_housenumber"])
        if special.get("addr_place"):
            place = str(special["addr_place"])

    if not housenumber and not place and not street:
        return None

    parts = []
    if place:
        parts.append(place)
    elif street:
        parts.append(street)
    if housenumber:
        parts.append(f"д. {housenumber}")
    return {
        "place": place or None,
        "street": street or None,
        "housenumber": housenumber or None,
        "label": ", ".join(parts) if parts else None,
    }


def merge_building(
    b: dict[str, Any],
    *,
    passports: dict[str, dict[str, Any]],
    observations: dict[str, dict[str, Any]],
    panoramas: list[dict[str, Any]],
    step0: dict[str, dict[str, Any]],
) -> dict[str, Any]:
    wid = str(b["id"])
    tags = dict(b.get("tags") or {})
    ring = list(b.get("ring") or [])
    sources: list[str] = ["osm"]
    source_primary = "osm"

    step = step0.get(wid)
    if step and step.get("tags"):
        # Только заполняем отсутствующие OSM-теги.
        for k, v in step["tags"].items():
            if k not in tags:
                tags[k] = v
                if "step0" not in sources:
                    sources.append("step0")

    obs = observations.get(wid)
    special = SPECIAL_CASES.get(wid)

    addr = build_addr(tags, special, obs)
    passport = None
    if addr and addr.get("housenumber"):
        passport = passports.get(norm_house(addr["housenumber"]))
        if passport and "passport" not in sources:
            sources.append("passport")

    levels = None
    levels_underground = None
    height_m = None
    roof_type = tags.get("roof:shape") or tags.get("roof:type")
    roof_mat_raw = tags.get("roof:material")
    wall_mat_raw = tags.get("building:material")
    wall_ru = None
    building_colour = tags.get("building:colour") or tags.get("building:color")
    roof_colour = tags.get("roof:colour") or tags.get("roof:color")
    confidence = None
    note = None
    facade_ref = None
    panorama_ref = None

    levels = parse_float(tags.get("building:levels"))
    levels_underground = parse_float(tags.get("building:levels:underground"))
    height_m = parse_float(tags.get("height"))

    if passport:
        above = parse_float(passport.get("floors_above"))
        floors = parse_float(passport.get("floors"))
        under = parse_float(passport.get("floors_underground"))
        if above and above >= 1:
            levels = above
            source_primary = "passport"
        elif floors and floors >= 1:
            levels = floors
            source_primary = "passport"
        if under is not None:
            levels_underground = under
        walls = (passport.get("walls") or "").strip()
        if walls:
            wall_ru = walls
            if not wall_mat_raw:
                wall_mat_raw = walls

    if obs:
        sources.append("observation")
        source_primary = "observation"
        confidence = obs.get("confidence")
        note = obs.get("note")
        if obs.get("levels") is not None:
            levels = parse_float(obs["levels"])
        if obs.get("underground") is not None:
            levels_underground = parse_float(obs["underground"])
        if obs.get("height") is not None:
            height_m = parse_float(obs["height"])
        otags = obs.get("tags") or {}
        if otags.get("building:material"):
            wall_mat_raw = otags["building:material"]
        if otags.get("roof:material"):
            roof_mat_raw = otags["roof:material"]
        if otags.get("building:colour"):
            building_colour = otags["building:colour"]
        if otags.get("roof:colour"):
            roof_colour = otags["roof:colour"]

    if special:
        sources.insert(0, "special_case")
        source_primary = "special_case"
        if special.get("roof_type"):
            roof_type = special["roof_type"]
        if special.get("roof_material"):
            roof_mat_raw = special["roof_material"]
        if special.get("facade_ref"):
            facade_ref = special["facade_ref"]
        if special.get("panorama_ref"):
            panorama_ref = special["panorama_ref"]
        if special.get("note"):
            note = special["note"] if not note else f"{note}; {special['note']}"
        if special.get("roof_material_ru"):
            # applied after canon below
            pass

    if height_m is None and levels is not None and levels >= 1:
        height_m = levels * FLOOR_HEIGHT_M

    roof_material, roof_material_ru = canon_roof_material(roof_mat_raw)
    if special and special.get("roof_material_ru"):
        roof_material_ru = special["roof_material_ru"]
        if special.get("roof_material"):
            roof_material, _ = canon_roof_material(special["roof_material"])

    wall_material, wall_material_ru = canon_wall_material(wall_mat_raw, wall_ru)

    centroid = ring_centroid(ring)
    if panorama_ref is None:
        panorama_ref = nearest_panorama(centroid, panoramas)
        if panorama_ref and "pano" not in sources:
            sources.append("pano")
    else:
        if "pano" not in sources:
            sources.append("pano")

    # Geometry GeoJSON: [lon, lat]
    geometry = None
    gap_footprint = True
    if len(ring) >= 4:
        coords = [[lon, lat] for lat, lon in ring]
        if coords[0] != coords[-1]:
            coords.append(coords[0][:])
        # Need ≥4 positions after close (≥3 unique + close)
        uniq = coords[:-1]
        if len(uniq) >= 3:
            geometry = {"type": "Polygon", "coordinates": [coords]}
            gap_footprint = False

    # Канон для OSM2World / BlenderGIS / Blosm (теги + удобные алиасы).
    building_tag = tags.get("building") or "yes"
    building_use = tags.get("building:use") or tags.get("building") or None
    if building_use in (None, "yes"):
        # МКД с паспортом → apartments; иначе оставляем OSM building=*
        if passport:
            building_use = "apartments"
        else:
            building_use = building_tag if building_tag != "yes" else "residential"

    osm_tags: dict[str, str] = {"building": str(building_tag)}
    if levels is not None:
        osm_tags["building:levels"] = str(fmt_num(levels))
    if levels_underground is not None:
        osm_tags["building:levels:underground"] = str(fmt_num(levels_underground))
    if height_m is not None:
        osm_tags["height"] = str(fmt_num(height_m))
    if roof_type:
        osm_tags["roof:shape"] = str(roof_type)
    if roof_material:
        osm_tags["roof:material"] = str(roof_material)
    if wall_material:
        osm_tags["building:material"] = str(wall_material)
    if building_colour:
        osm_tags["building:colour"] = str(building_colour)
    if roof_colour:
        osm_tags["roof:colour"] = str(roof_colour)
    if addr and addr.get("housenumber"):
        osm_tags["addr:housenumber"] = str(addr["housenumber"])
        if addr.get("place"):
            osm_tags["addr:place"] = str(addr["place"])
        if addr.get("street"):
            osm_tags["addr:street"] = str(addr["street"])

    props: dict[str, Any] = {
        "building_id": wid,
        "osm_type": "way",
        "building": building_tag,
        "building_use": building_use,
        "use": building_use,
        "height_m": fmt_num(height_m),
        "height": fmt_num(height_m),  # алиас для BlenderGIS / dem tools
        "levels": fmt_num(levels),
        "building_levels": fmt_num(levels),
        "levels_underground": fmt_num(levels_underground),
        "roof_type": roof_type,
        "roof_shape": roof_type,  # алиас OSM2World / Blosm
        "roof_material": roof_material,
        "roof_material_ru": roof_material_ru,
        "wall_material": wall_material,
        "wall_material_ru": wall_material_ru,
        "building_colour": building_colour,
        "roof_colour": roof_colour,
        "facade_ref": facade_ref,
        "panorama_ref": panorama_ref,
        "osm_tags": osm_tags,
        "source": source_primary,
        "sources": sources,
        "addr": addr,
        "passport_house": str(passport["house"]) if passport else None,
        "passport_url": (passport.get("url") if passport else None),
        "cadastre": (passport.get("cadastre") if passport else None),
        "confidence": confidence,
        "note": note,
    }

    gap_map = {
        "footprint": gap_footprint,
        "height": props["height_m"] is None,
        "levels": props["levels"] is None,
        "roof_type": not props["roof_type"],
        "roof_material": not props["roof_material"],
        "wall_material": not props["wall_material"],
        "addr": not (addr and addr.get("housenumber")),
        "facade": not props["facade_ref"],
        "panorama": not props["panorama_ref"],
    }
    for key, flag in gap_map.items():
        props[f"gap_{key}"] = bool(flag)
    props["gaps"] = [k for k, flag in gap_map.items() if flag]
    props["unresolved"] = bool(props["gaps"])

    return {
        "type": "Feature",
        "id": wid,
        "geometry": geometry,
        "properties": props,
    }


def merge_osm_and_overpass(
    osm_buildings: list[dict[str, Any]],
    overpass_buildings: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    by_id = {str(b["id"]): b for b in osm_buildings}
    for b in overpass_buildings:
        wid = str(b["id"])
        if wid not in by_id:
            by_id[wid] = b
        else:
            # Prefer longer ring / richer tags from whichever has more.
            cur = by_id[wid]
            if len(b.get("ring") or []) > len(cur.get("ring") or []):
                cur["ring"] = b["ring"]
            for k, v in (b.get("tags") or {}).items():
                if k not in cur["tags"]:
                    cur["tags"][k] = v
            if b.get("source_file") == "overpass" and "overpass" not in cur.get("extra_sources", []):
                cur.setdefault("extra_sources", []).append("overpass")
    return list(by_id.values())


def sync(bbox: dict[str, float], use_overpass: bool) -> dict[str, Any]:
    _nodes, osm_buildings = load_osm_buildings(OSM_PATH)
    overpass_buildings: list[dict[str, Any]] = []
    if use_overpass:
        overpass_buildings = fetch_overpass_buildings(bbox)

    buildings = merge_osm_and_overpass(osm_buildings, overpass_buildings)
    passports = load_passports()
    observations = load_observations()
    panoramas = load_panoramas()
    step0 = load_step0_by_id()
    boundary_rings = load_boundary_rings(BOUNDARY_PATH) if BOUNDARY_PATH.is_file() else None

    features: list[dict[str, Any]] = []
    for b in buildings:
        ring = b.get("ring") or []
        c = ring_centroid(ring)
        if c is None or not in_frame(c[0], c[1], bbox, boundary_rings):
            continue
        features.append(
            merge_building(
                b,
                passports=passports,
                observations=observations,
                panoramas=panoramas,
                step0=step0,
            )
        )

    features.sort(key=lambda f: int(f["properties"]["building_id"]))

    gap_counts: dict[str, int] = {}
    for f in features:
        for g in f["properties"]["gaps"]:
            gap_counts[g] = gap_counts.get(g, 0) + 1

    return {
        "type": "FeatureCollection",
        "name": "zelenaya-roshcha-buildings",
        "crs": {"type": "name", "properties": {"name": "EPSG:4326"}},
        "generated": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "bbox": [bbox["min_lon"], bbox["min_lat"], bbox["max_lon"], bbox["max_lat"]],
        "generator": "sync_buildings_geojson.py",
        "meta": {
            "osm_buildings_total": len(osm_buildings),
            "overpass_buildings": len(overpass_buildings),
            "features_in_bbox": len(features),
            "frame": "world_boundary" if boundary_rings else "aabb",
            "gap_counts": gap_counts,
            "special_cases": list(SPECIAL_CASES.keys()),
        },
        "features": features,
    }


def assert_house5(fc: dict[str, Any]) -> None:
    """Проверка special case дома 5."""
    found = None
    for f in fc["features"]:
        if str(f["properties"]["building_id"]) == "738456821":
            found = f
            break
    if found is None:
        raise SystemExit("fail: дом 5 (way 738456821) отсутствует в GeoJSON")
    p = found["properties"]
    errors = []
    if p.get("roof_type") != "mansard":
        errors.append(f"roof_type={p.get('roof_type')!r} (ожидалось mansard)")
    if p.get("roof_material") != "metal_tile":
        errors.append(f"roof_material={p.get('roof_material')!r} (ожидалось metal_tile)")
    if p.get("roof_material_ru") != "железная черепица":
        errors.append(f"roof_material_ru={p.get('roof_material_ru')!r}")
    if not (p.get("addr") or {}).get("housenumber") == "5":
        errors.append(f"addr={p.get('addr')!r}")
    if p.get("facade_ref") != "data/pano/house5_facade.png":
        errors.append(f"facade_ref={p.get('facade_ref')!r}")
    if found.get("geometry") is None:
        errors.append("geometry is null")
    if errors:
        raise SystemExit("fail house5: " + "; ".join(errors))


def main() -> int:
    ap = argparse.ArgumentParser(description="Sync buildings → GeoJSON")
    ap.add_argument(
        "-o",
        "--output",
        type=Path,
        default=OUT_DEFAULT,
        help="Путь выходного GeoJSON (по умолчанию data/buildings.geojson)",
    )
    ap.add_argument(
        "--overpass",
        action="store_true",
        help="Дополнительно запросить Overpass по bbox [world] (без ключа)",
    )
    ap.add_argument(
        "--no-overpass",
        action="store_true",
        help="Явно отключить Overpass (по умолчанию и так выключен)",
    )
    args = ap.parse_args()
    use_overpass = bool(args.overpass) and not args.no_overpass

    if not OSM_PATH.exists():
        raise SystemExit(f"нет файла {OSM_PATH}")

    bbox = parse_bbox()
    fc = sync(bbox, use_overpass=use_overpass)
    assert_house5(fc)

    out_path: Path = args.output
    out_path.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(fc, ensure_ascii=False, indent=2) + "\n"
    out_path.write_text(payload, encoding="utf-8")
    # Алиас для offline-пакета / внешних тулов (OSM2World, BlenderGIS, Blosm).
    if out_path.resolve() == OUT_DEFAULT.resolve():
        CORE_ALIAS.write_text(payload, encoding="utf-8")

    meta = fc["meta"]

    def _rel(path: Path) -> str:
        try:
            return str(path.resolve().relative_to(ROOT))
        except ValueError:
            return str(path)

    print(
        json.dumps(
            {
                "output": _rel(out_path),
                "core_alias": _rel(CORE_ALIAS)
                if out_path.resolve() == OUT_DEFAULT.resolve()
                else None,
                "features": meta["features_in_bbox"],
                "gap_counts": meta["gap_counts"],
                "house5": "ok",
                "overpass": use_overpass,
            },
            ensure_ascii=False,
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
