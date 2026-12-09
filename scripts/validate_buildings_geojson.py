#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""CI-валидация core GeoJSON, границы, пакета данных и fillable gaps.

Без Godot и без сторонних пакетов (stdlib only).

Проверки:
  1) наличие data package + ключевых docs;
  2) schema / geometry buildings.geojson (или data/core.geojson);
  3) центроиды внутри data/world_boundary.geojson (fallback — AABB [world]);
  4) fillable gaps: Runet-паспорт/pano/step0-кэш может заполнить поле, а gap_* ещё true;
  5) опционально --check-drift: sync --no-overpass в tmp и сравнение feature ids/props;
  6) house 5 special-case assertions.

Примеры:
  python3 scripts/validate_buildings_geojson.py
  python3 scripts/validate_buildings_geojson.py --check-drift
  python3 scripts/validate_buildings_geojson.py --require-dem
"""
from __future__ import annotations

import argparse
import json
import math
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "project.godot"
BUILDINGS = ROOT / "data" / "buildings.geojson"
CORE = ROOT / "data" / "core.geojson"
BOUNDARY = ROOT / "data" / "world_boundary.geojson"
AREA_OSM = ROOT / "data" / "area.osm"
PASSPORTS = ROOT / "data" / "houses_passport.json"
PANO_INDEX = ROOT / "data" / "pano" / "panoramas.json"
PANO_OBS = ROOT / "data" / "pano" / "building_observations.json"
STEP0 = ROOT / "docs" / "step0" / "buildings_ring.json"
DEM_DIR = ROOT / "vendor" / "dem"
DEM_README = DEM_DIR / "README.md"

REQUIRED_DOCS = [
    ROOT / "docs" / "data-package.md",
    ROOT / "docs" / "ci.md",
    ROOT / "docs" / "passports.md",
    ROOT / "README.md",
]

REQUIRED_PROPS = [
    "building_id",
    "height_m",
    "levels",
    "roof_type",
    "roof_material",
    "wall_material",
    "facade_ref",
    "panorama_ref",
    "addr",
    "source",
    "sources",
    "building",
    "building_use",
    "osm_tags",
    "gap_footprint",
    "gap_height",
    "gap_levels",
    "gap_roof_type",
    "gap_roof_material",
    "gap_wall_material",
    "gaps",
    "geometry",  # checked on Feature, not props — see validate_feature
]

GAP_BOOLS = [
    "gap_footprint",
    "gap_height",
    "gap_levels",
    "gap_roof_type",
    "gap_roof_material",
    "gap_wall_material",
    "gap_addr",
    "gap_facade",
    "gap_panorama",
]

CRITICAL_FILLABLE = ("height", "levels", "roof_material", "wall_material", "addr")


def parse_bbox() -> dict[str, float]:
    text = PROJECT.read_text(encoding="utf-8")
    out: dict[str, float] = {}
    for key in ("min_lat", "min_lon", "max_lat", "max_lon"):
        m = re.search(rf"bbox/{key}\s*=\s*([-0-9.]+)", text)
        if not m:
            raise SystemExit(f"project.godot: нет bbox/{key}")
        out[key] = float(m.group(1))
    return out


def load_core_path() -> Path:
    if BUILDINGS.is_file():
        return BUILDINGS
    if CORE.is_file():
        return CORE
    raise SystemExit("нет data/buildings.geojson и data/core.geojson")


def ring_centroid_lonlat(coords: list[list[float]]) -> tuple[float, float] | None:
    """coords = [[lon,lat],…] → (lon, lat)."""
    if len(coords) < 3:
        return None
    pts = coords[:-1] if coords[0] == coords[-1] else coords
    if not pts:
        return None
    return (
        sum(p[0] for p in pts) / len(pts),
        sum(p[1] for p in pts) / len(pts),
    )


def point_in_ring(lon: float, lat: float, ring: list[list[float]]) -> bool:
    """Ray casting; ring = [[lon,lat],…] closed or open."""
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
    """Вернуть внешние кольца Polygon/MultiPolygon из world_boundary."""
    data = json.loads(path.read_text(encoding="utf-8"))
    rings: list[list[list[float]]] = []
    for feat in data.get("features") or []:
        props = feat.get("properties") or {}
        layer = props.get("layer") or props.get("name") or ""
        # Основной контур — feature с layer/name world_boundary.
        if "world_boundary" not in str(layer) and props.get("name") not in (
            "zelenaya-roshcha-world-boundary",
            None,
            "",
        ):
            # всё равно возьмём первый Polygon с большим числом вершин ниже
            pass
        geom = feat.get("geometry") or {}
        gtype = geom.get("type")
        coords = geom.get("coordinates")
        if gtype == "Polygon" and coords:
            rings.append(coords[0])
        elif gtype == "MultiPolygon" and coords:
            for poly in coords:
                if poly:
                    rings.append(poly[0])
    if not rings:
        raise SystemExit(f"{path}: нет полигональных колец")
    # Предпочитаем кольцо с меткой world_boundary, иначе самое длинное.
    preferred: list[list[list[float]]] = []
    for feat in data.get("features") or []:
        props = feat.get("properties") or {}
        if props.get("layer") == "world_boundary" or props.get("name") == (
            "zelenaya-roshcha-world-boundary"
        ):
            geom = feat.get("geometry") or {}
            if geom.get("type") == "Polygon":
                preferred.append(geom["coordinates"][0])
            elif geom.get("type") == "MultiPolygon":
                for poly in geom["coordinates"]:
                    preferred.append(poly[0])
    return preferred or [max(rings, key=len)]


def in_aabb(lon: float, lat: float, bbox: dict[str, float]) -> bool:
    return (
        bbox["min_lon"] <= lon <= bbox["max_lon"]
        and bbox["min_lat"] <= lat <= bbox["max_lat"]
    )


def norm_house(value: str) -> str:
    s = str(value).strip().upper().replace(" ", "")
    return re.sub(r"[^0-9A-ZА-Я]", "", s)


def check_package(require_dem: bool) -> list[str]:
    errors: list[str] = []
    required_files = [
        AREA_OSM,
        PASSPORTS,
        PANO_INDEX,
        PANO_OBS,
        STEP0,
        BOUNDARY if BOUNDARY.is_file() else None,
    ]
    # boundary optional file-wise (AABB fallback), but preferred
    for path in (AREA_OSM, PASSPORTS, PANO_INDEX, PANO_OBS, STEP0):
        if not path.is_file():
            errors.append(f"package missing: {path.relative_to(ROOT)}")
    if not BUILDINGS.is_file() and not CORE.is_file():
        errors.append("package missing: data/buildings.geojson (or data/core.geojson)")
    if BUILDINGS.is_file() and CORE.is_file():
        # consistency: same feature count / name
        a = json.loads(BUILDINGS.read_text(encoding="utf-8"))
        b = json.loads(CORE.read_text(encoding="utf-8"))
        if len(a.get("features") or []) != len(b.get("features") or []):
            errors.append(
                "data/core.geojson feature count != data/buildings.geojson "
                f"({len(b.get('features') or [])} vs {len(a.get('features') or [])})"
            )
    for doc in REQUIRED_DOCS:
        if not doc.is_file():
            errors.append(f"doc missing: {doc.relative_to(ROOT)}")
        else:
            text = doc.read_text(encoding="utf-8")
            if doc.name == "README.md" and "OSM2World" not in text:
                errors.append("README.md: нет секции offline pipeline (OSM2World)")
            if doc.name == "data-package.md" and "mkdbase.ru" not in text:
                errors.append("docs/data-package.md: нет URL первичного источника mkdbase.ru")
    if require_dem:
        dem_files = list(DEM_DIR.glob("*.tif")) + list(DEM_DIR.glob("*.hgt"))
        if not dem_files:
            errors.append("DEM required but vendor/dem has no .tif/.hgt")
    elif not DEM_README.is_file():
        errors.append("package missing: vendor/dem/README.md (DEM layout stub)")
    # docs must mention primary online sources
    passport_doc = (ROOT / "docs" / "passports.md").read_text(encoding="utf-8")
    if "mkdbase.ru" not in passport_doc:
        errors.append("docs/passports.md: ожидается ссылка на mkdbase.ru")
    return errors


def validate_feature(
    feat: dict[str, Any],
    idx: int,
    boundary_rings: list[list[list[float]]] | None,
    bbox: dict[str, float],
) -> list[str]:
    errors: list[str] = []
    if feat.get("type") != "Feature":
        errors.append(f"features[{idx}]: type != Feature")
        return errors
    props = feat.get("properties")
    if not isinstance(props, dict):
        errors.append(f"features[{idx}]: нет properties")
        return errors
    for key in (
        "building_id",
        "height_m",
        "levels",
        "roof_type",
        "roof_material",
        "wall_material",
        "facade_ref",
        "panorama_ref",
        "addr",
        "source",
        "sources",
        "building",
        "building_use",
        "osm_tags",
        "gaps",
    ):
        if key not in props:
            errors.append(f"features[{idx}] id={props.get('building_id')}: нет {key}")
    for g in GAP_BOOLS:
        if g in props and not isinstance(props[g], bool):
            errors.append(f"features[{idx}]: {g} не bool")
    if not isinstance(props.get("sources"), list):
        errors.append(f"features[{idx}]: sources не list")
    if not isinstance(props.get("osm_tags"), dict):
        errors.append(f"features[{idx}]: osm_tags не object")

    geom = feat.get("geometry")
    centroid = None
    if geom is None:
        if not props.get("gap_footprint"):
            errors.append(f"features[{idx}]: geometry null без gap_footprint")
    elif geom.get("type") != "Polygon":
        errors.append(f"features[{idx}]: geometry.type != Polygon")
    else:
        coords = geom.get("coordinates") or []
        if not coords or len(coords[0]) < 4:
            errors.append(f"features[{idx}]: кольцо < 4 точек")
        else:
            ring = coords[0]
            if ring[0] != ring[-1]:
                errors.append(f"features[{idx}]: кольцо не замкнуто")
            for pt in ring:
                if not (isinstance(pt, list) and len(pt) >= 2):
                    errors.append(f"features[{idx}]: плохая вершина {pt!r}")
                    break
                lon, lat = float(pt[0]), float(pt[1])
                if not (-180 <= lon <= 180 and -90 <= lat <= 90):
                    errors.append(f"features[{idx}]: lon/lat вне диапазона")
            centroid = ring_centroid_lonlat(ring)

    if centroid is not None:
        lon, lat = centroid
        if boundary_rings:
            if not any(point_in_ring(lon, lat, r) for r in boundary_rings):
                # допускаем AABB как мягкий fallback только если граница есть,
                # но точка близко к краю — всё же ошибка: строго граница.
                errors.append(
                    f"features[{idx}] id={props.get('building_id')}: "
                    f"центроид ({lon:.6f},{lat:.6f}) вне world_boundary"
                )
        elif not in_aabb(lon, lat, bbox):
            errors.append(
                f"features[{idx}] id={props.get('building_id')}: "
                f"центроид вне AABB [world]"
            )
    return errors


def assert_house5(fc: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    found = None
    for f in fc.get("features") or []:
        if str((f.get("properties") or {}).get("building_id")) == "738456821":
            found = f
            break
    if found is None:
        return ["дом 5 (way 738456821) отсутствует"]
    p = found["properties"]
    if p.get("roof_type") != "mansard":
        errors.append(f"house5 roof_type={p.get('roof_type')!r}")
    if p.get("roof_material") != "metal_tile":
        errors.append(f"house5 roof_material={p.get('roof_material')!r}")
    if (p.get("addr") or {}).get("housenumber") != "5":
        errors.append(f"house5 addr={p.get('addr')!r}")
    if p.get("facade_ref") != "data/pano/house5_facade.png":
        errors.append(f"house5 facade_ref={p.get('facade_ref')!r}")
    if found.get("geometry") is None:
        errors.append("house5 geometry null")
    osm_tags = p.get("osm_tags") or {}
    if osm_tags.get("roof:shape") != "mansard":
        errors.append("house5 osm_tags[roof:shape] != mansard")
    return errors


def find_fillable_gaps(fc: dict[str, Any]) -> list[str]:
    """Gap, который можно закрыть из кэша Runet-паспортов / pano / step0."""
    passports_raw = json.loads(PASSPORTS.read_text(encoding="utf-8")) if PASSPORTS.is_file() else []
    passports = {norm_house(p.get("house", "")): p for p in passports_raw if p.get("house")}
    observations: dict[str, Any] = {}
    if PANO_OBS.is_file():
        for obs in json.loads(PANO_OBS.read_text(encoding="utf-8")).get("observations", []):
            wid = str(obs.get("way", "")).strip()
            if wid:
                observations[wid] = obs
    step0: dict[str, Any] = {}
    if STEP0.is_file():
        for el in json.loads(STEP0.read_text(encoding="utf-8")).get("elements", []):
            if el.get("type") == "way":
                step0[str(el["id"])] = el.get("tags") or {}

    problems: list[str] = []
    for f in fc.get("features") or []:
        p = f.get("properties") or {}
        wid = str(p.get("building_id"))
        gaps = set(p.get("gaps") or [])
        critical = gaps & set(CRITICAL_FILLABLE)
        if not critical:
            continue
        reasons: list[str] = []
        addr = (p.get("addr") or {}).get("housenumber")
        passport = passports.get(norm_house(addr)) if addr else None
        if not passport and p.get("passport_house"):
            passport = passports.get(norm_house(str(p["passport_house"])))
        if passport:
            if "levels" in critical and (passport.get("floors_above") or passport.get("floors")):
                reasons.append("passport→levels")
            if "height" in critical and (passport.get("floors_above") or passport.get("floors")):
                reasons.append("passport→height")
            if "wall_material" in critical and passport.get("walls"):
                reasons.append("passport→wall_material")
            if "addr" in critical and passport.get("house"):
                reasons.append("passport→addr")
        obs = observations.get(wid)
        if obs:
            if "levels" in critical and obs.get("levels") is not None:
                reasons.append("pano_obs→levels")
            if "height" in critical and obs.get("height") is not None:
                reasons.append("pano_obs→height")
            tags = obs.get("tags") or {}
            if "wall_material" in critical and tags.get("building:material"):
                reasons.append("pano_obs→wall_material")
            if "roof_material" in critical and tags.get("roof:material"):
                reasons.append("pano_obs→roof_material")
            if "addr" in critical and (obs.get("addr") or obs.get("set_addr")):
                reasons.append("pano_obs→addr")
        st = step0.get(wid) or {}
        if "levels" in critical and st.get("building:levels"):
            reasons.append("step0→levels")
        if "height" in critical and st.get("height"):
            reasons.append("step0→height")
        if "roof_material" in critical and st.get("roof:material"):
            reasons.append("step0→roof_material")
        if "wall_material" in critical and st.get("building:material"):
            reasons.append("step0→wall_material")
        if "roof_type" in gaps and (obs or st.get("roof:shape") or (passport and False)):
            # roof_type from step0/obs only
            if st.get("roof:shape") or (obs and (obs.get("tags") or {}).get("roof:shape")):
                reasons.append("step0/obs→roof_type")
        if reasons:
            problems.append(
                f"way {wid}: fillable gaps {sorted(critical)} via {reasons}"
            )
    return problems


def check_drift(core_path: Path) -> list[str]:
    """Пересобрать sync в tmp и сравнить стабильные поля."""
    script = ROOT / "scripts" / "sync_buildings_geojson.py"
    if not script.is_file():
        return ["нет scripts/sync_buildings_geojson.py для --check-drift"]
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "buildings.geojson"
        proc = subprocess.run(
            [sys.executable, str(script), "--no-overpass", "-o", str(out)],
            cwd=str(ROOT),
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            return [
                f"sync dry-run failed ({proc.returncode}): {proc.stderr[-500:]}"
            ]
        committed = json.loads(core_path.read_text(encoding="utf-8"))
        fresh = json.loads(out.read_text(encoding="utf-8"))
        errors: list[str] = []
        c_feats = {
            str(f["properties"]["building_id"]): f["properties"]
            for f in committed.get("features") or []
        }
        f_feats = {
            str(f["properties"]["building_id"]): f["properties"]
            for f in fresh.get("features") or []
        }
        if set(c_feats) != set(f_feats):
            only_c = sorted(set(c_feats) - set(f_feats))
            only_f = sorted(set(f_feats) - set(c_feats))
            errors.append(
                f"drift: feature id set differs only_committed={only_c[:10]} "
                f"only_fresh={only_f[:10]}"
            )
        stable_keys = (
            "height_m",
            "levels",
            "roof_type",
            "roof_material",
            "wall_material",
            "building_use",
            "facade_ref",
            "panorama_ref",
            "gaps",
        )
        drift_n = 0
        for bid in sorted(set(c_feats) & set(f_feats)):
            for key in stable_keys:
                if c_feats[bid].get(key) != f_feats[bid].get(key):
                    drift_n += 1
                    if drift_n <= 12:
                        errors.append(
                            f"drift way {bid}.{key}: "
                            f"committed={c_feats[bid].get(key)!r} "
                            f"fresh={f_feats[bid].get(key)!r}"
                        )
                    break
        if drift_n > 12:
            errors.append(f"drift: … +{drift_n - 12} more features")
        return errors


def main() -> int:
    ap = argparse.ArgumentParser(description="Validate core buildings GeoJSON + package")
    ap.add_argument("--check-drift", action="store_true", help="fail if sync output drifts")
    ap.add_argument(
        "--require-dem",
        action="store_true",
        help="require vendor/dem/*.tif|*.hgt (по умолчанию только README stub)",
    )
    ap.add_argument(
        "--skip-fillable",
        action="store_true",
        help="не падать на fillable gaps (отладка)",
    )
    args = ap.parse_args()

    errors: list[str] = []
    errors.extend(check_package(require_dem=args.require_dem))

    bbox = parse_bbox()
    boundary_rings = None
    if BOUNDARY.is_file():
        try:
            boundary_rings = load_boundary_rings(BOUNDARY)
        except SystemExit as exc:
            errors.append(str(exc))
    else:
        print("warn: data/world_boundary.geojson отсутствует — AABB fallback", file=sys.stderr)

    try:
        core_path = load_core_path()
    except SystemExit as exc:
        print(exc, file=sys.stderr)
        return 1

    fc = json.loads(core_path.read_text(encoding="utf-8"))
    if fc.get("type") != "FeatureCollection":
        errors.append("root.type != FeatureCollection")
    if "features" not in fc or not isinstance(fc["features"], list):
        errors.append("нет features[]")
        print("FAIL")
        for e in errors:
            print(f" - {e}", file=sys.stderr)
        return 1
    if not fc["features"]:
        errors.append("features пуст")

    for i, feat in enumerate(fc["features"]):
        errors.extend(validate_feature(feat, i, boundary_rings, bbox))

    errors.extend(assert_house5(fc))

    if not args.skip_fillable:
        fillable = find_fillable_gaps(fc)
        for row in fillable:
            errors.append(f"fillable gap remains: {row}")

    if args.check_drift:
        errors.extend(check_drift(core_path))

    summary = {
        "core": str(core_path.relative_to(ROOT)),
        "features": len(fc["features"]),
        "boundary": "world_boundary" if boundary_rings else "aabb",
        "errors": len(errors),
    }
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    if errors:
        print("FAIL", file=sys.stderr)
        for e in errors:
            print(f" - {e}", file=sys.stderr)
        return 1
    print("OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
