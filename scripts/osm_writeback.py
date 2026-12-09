#!/usr/bin/env python3
"""Заглушка writeback: локально заполненные теги зданий → OSM Editing API.

Standing rule (store): docs/osm-primary-source-rule.md
GeoJSON sync + § writeback: store docs/geojson-building-sync.md

Назначение
----------
1. Прочитать план правок из osmChange или (опционально) из buildings.geojson.
2. По умолчанию --dry-run: показать changeset-план, НИЧЕГО не отправлять.
3. С --push: открыть changeset → upload osmChange → close — только если
   в окружении есть учётные данные. Секреты не выдумывать и не логировать.

Этот скрипт НЕ заменяет scripts/osm_update_heights.py (подготовка osmChange
из панорам/паспортов). Типичный поток:

  python3 scripts/osm_update_heights.py
  python3 scripts/osm_writeback.py --dry-run --osmchange data/area_updates.osmChange
  # после появления ключей у владельца:
  python3 scripts/osm_writeback.py --push --osmchange data/area_updates.osmChange

API (документация потока, реализация upload — за флагом и auth)
----------------------------------------------------------------
Production base:  https://api.openstreetmap.org/api/0.6
Dev/sandbox base: https://master.apis.dev.openstreetmap.org/api/0.6

  PUT  /changeset/create          XML <osm><changeset>…tags…</changeset></osm>
  POST /changeset/{id}/upload     тело: osmChange 0.6
  PUT  /changeset/{id}/close

Auth (имена переменных; значения только из владельца / .env)
-------------------------------------------------------------
OAuth2 (предпочтительно), scope write_api:
  OSM_OAUTH_ACCESS_TOKEN
  OSM_OAUTH_CLIENT_ID          (если нужен refresh / confidential client)
  OSM_OAUTH_CLIENT_SECRET

Basic (legacy):
  OSM_USER
  OSM_PASS

Опционально:
  OSM_API_URL   — переопределение base (по умолчанию production 0.6)

Безопасность
------------
* Без --push сеть записи не вызывается.
* --push без credentials → exit 2, без запросов.
* Пароли/токены не печатаются (только «present/absent»).
* Нерешённые gap_* из GeoJSON в OSM не пишутся.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OSMCHANGE = ROOT / "data" / "area_updates.osmChange"
DEFAULT_GEOJSON = ROOT / "data" / "buildings.geojson"
DEFAULT_API = "https://api.openstreetmap.org/api/0.6"
GENERATOR = "zelenaya-roshcha-osm-writeback/0.1"

# GeoJSON property → OSM tag (только заполненные, не gap)
GEOJSON_TO_OSM = {
    "levels": "building:levels",
    "levels_underground": "building:levels:underground",
    "height_m": "height",
    "roof_type": "roof:shape",
    "roof_material": "roof:material",
    "wall_material": "building:material",
    "building_colour": "building:colour",
    "roof_colour": "roof:colour",
}


def _env_present(*names: str) -> dict[str, bool]:
    return {n: bool(os.environ.get(n)) for n in names}


def auth_status() -> dict[str, Any]:
    """Только наличие имён — без значений."""
    oauth = _env_present(
        "OSM_OAUTH_ACCESS_TOKEN",
        "OSM_OAUTH_CLIENT_ID",
        "OSM_OAUTH_CLIENT_SECRET",
    )
    basic = _env_present("OSM_USER", "OSM_PASS", "OSM_TOKEN")
    mode = None
    if oauth["OSM_OAUTH_ACCESS_TOKEN"]:
        mode = "oauth2_bearer"
    elif basic["OSM_USER"] and basic["OSM_PASS"]:
        mode = "basic"
    elif basic["OSM_TOKEN"]:
        mode = "token_unspecified"
    return {
        "mode": mode,
        "oauth_present": oauth,
        "basic_present": basic,
        "api_url": os.environ.get("OSM_API_URL", DEFAULT_API),
        "ready_for_push": mode in ("oauth2_bearer", "basic"),
    }


def changeset_create_xml(comment: str) -> bytes:
    osm = ET.Element("osm")
    cs = ET.SubElement(osm, "changeset")
    for k, v in (
        ("created_by", GENERATOR),
        ("comment", comment),
        (
            "source",
            "Runet MKD passports (mkdbase.ru / ГИС ЖКХ) + pano observations + step0 cache",
        ),
    ):
        t = ET.SubElement(cs, "tag")
        t.set("k", k)
        t.set("v", v)
    return ET.tostring(osm, encoding="utf-8", xml_declaration=True)


def count_osmchange(path: Path) -> dict[str, int]:
    tree = ET.parse(path)
    root = tree.getroot()
    counts = {"modify": 0, "create": 0, "delete": 0, "ways": 0, "nodes": 0}
    for action in ("modify", "create", "delete"):
        for block in root.findall(action):
            counts[action] += 1
            counts["ways"] += len(block.findall("way"))
            counts["nodes"] += len(block.findall("node"))
    return counts


def plan_from_geojson(path: Path) -> list[dict[str, Any]]:
    """Черновой план тегов из FeatureCollection (без записи в API)."""
    data = json.loads(path.read_text(encoding="utf-8"))
    plans: list[dict[str, Any]] = []
    for feat in data.get("features") or []:
        props = feat.get("properties") or {}
        if props.get("unresolved") and not any(
            props.get(k) is not None for k in GEOJSON_TO_OSM
        ):
            continue
        bid = props.get("building_id") or feat.get("id")
        if bid is None:
            continue
        tags: dict[str, str] = {}
        for prop, osm_key in GEOJSON_TO_OSM.items():
            val = props.get(prop)
            if val is None or val == "":
                continue
            # Не пишем поля, которые всё ещё помечены как gap
            gap_name = {
                "levels": "levels",
                "height_m": "height",
                "roof_type": "roof_type",
                "roof_material": "roof_material",
                "wall_material": "wall_material",
            }.get(prop)
            if gap_name and props.get(f"gap_{gap_name}"):
                continue
            tags[osm_key] = str(val)
        addr = props.get("addr") or {}
        if addr.get("housenumber") and not props.get("gap_addr"):
            tags["addr:housenumber"] = str(addr["housenumber"])
            if addr.get("place"):
                tags["addr:place"] = str(addr["place"])
            if addr.get("street"):
                tags["addr:street"] = str(addr["street"])
        if not tags:
            continue
        plans.append(
            {
                "building_id": str(bid),
                "osm_type": props.get("osm_type", "way"),
                "tags": tags,
                "gaps": props.get("gaps") or [],
                "source": props.get("source"),
            }
        )
    return plans


def build_auth_header(status: dict[str, Any]) -> dict[str, str]:
    """Собрать Authorization. Значения берутся из env, в лог не попадают."""
    if status["mode"] == "oauth2_bearer":
        token = os.environ["OSM_OAUTH_ACCESS_TOKEN"]
        return {"Authorization": f"Bearer {token}"}
    if status["mode"] == "basic":
        import base64

        raw = f"{os.environ['OSM_USER']}:{os.environ['OSM_PASS']}".encode()
        return {"Authorization": "Basic " + base64.b64encode(raw).decode("ascii")}
    raise RuntimeError("no usable OSM auth in environment")


def api_request(
    method: str,
    url: str,
    headers: dict[str, str],
    body: bytes | None = None,
    timeout: float = 60.0,
) -> tuple[int, bytes]:
    req = Request(url, data=body, method=method)
    for k, v in headers.items():
        req.add_header(k, v)
    if body is not None and "Content-Type" not in headers:
        req.add_header("Content-Type", "text/xml")
    try:
        with urlopen(req, timeout=timeout) as resp:
            return resp.getcode(), resp.read()
    except HTTPError as e:
        return e.code, e.read() if e.fp else b""
    except URLError as e:
        raise SystemExit(f"network error talking to OSM API: {e}") from e


def push_osmchange(
    osmchange_path: Path,
    comment: str,
    status: dict[str, Any],
) -> int:
    """Реальный upload. Вызывать только после явного --push и auth_status.ready."""
    base = status["api_url"].rstrip("/")
    headers = build_auth_header(status)
    create_body = changeset_create_xml(comment)
    code, raw = api_request(
        "PUT", f"{base}/changeset/create", headers, create_body
    )
    if code != 200:
        print(f"changeset/create failed: HTTP {code}", file=sys.stderr)
        print(raw[:500].decode("utf-8", errors="replace"), file=sys.stderr)
        return 1
    changeset_id = raw.decode("utf-8").strip()
    print(f"opened changeset {changeset_id}")

    # osmChange upload expects changeset id on elements; caller should ensure
    # versions are current. Stub posts file as-is after a light notice.
    payload = osmchange_path.read_bytes()
    code, raw = api_request(
        "POST",
        f"{base}/changeset/{changeset_id}/upload",
        headers,
        payload,
    )
    if code != 200:
        print(f"changeset upload HTTP {code}", file=sys.stderr)
        print(raw[:800].decode("utf-8", errors="replace"), file=sys.stderr)
        api_request("PUT", f"{base}/changeset/{changeset_id}/close", headers, b"")
        return 1

    code_close, _ = api_request(
        "PUT", f"{base}/changeset/{changeset_id}/close", headers, b""
    )
    print(f"closed changeset {changeset_id} (HTTP {code_close})")
    print(
        "Next: refresh data/area.osm via Overpass; re-run GeoJSON sync; "
        "keep unresolved gap flags."
    )
    return 0 if code_close == 200 else 1


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(
        description="OSM writeback stub (dry-run by default; no invented secrets)."
    )
    p.add_argument(
        "--osmchange",
        type=Path,
        default=None,
        help="путь к osmChange (по умолчанию data/area_updates.osmChange если есть)",
    )
    p.add_argument(
        "--from-geojson",
        type=Path,
        default=None,
        help="опционально: план тегов из buildings.geojson (не пишет API сам)",
    )
    p.add_argument(
        "--comment",
        default=(
            "Zelenaya Roshcha: fill building levels/height/materials "
            "from passports + panoramas"
        ),
    )
    p.add_argument(
        "--dry-run",
        action="store_true",
        default=True,
        help="только план (по умолчанию)",
    )
    p.add_argument(
        "--push",
        action="store_true",
        help="отправить changeset на OSM API (нужны credentials)",
    )
    p.add_argument(
        "--fail-on-fillable-gaps",
        action="store_true",
        help=(
            "CI: exit 1 если в GeoJSON ещё есть критичные gap_*, "
            "которые уже закрыты в properties (план writeback неполный) "
            "или если writable plan пуст при наличии заполненных полей"
        ),
    )
    p.add_argument(
        "--write-changeset-draft",
        type=Path,
        default=None,
        help="записать черновик osmChange-плана (JSON) без upload",
    )
    args = p.parse_args(argv)

    status = auth_status()
    print("OSM auth status (names only):")
    print(json.dumps(status, ensure_ascii=False, indent=2))

    osmchange = args.osmchange
    if osmchange is None and DEFAULT_OSMCHANGE.is_file():
        osmchange = DEFAULT_OSMCHANGE

    plans: list[dict[str, Any]] = []
    gj = args.from_geojson
    if gj is None and DEFAULT_GEOJSON.is_file():
        gj = DEFAULT_GEOJSON
    if args.from_geojson or (
        args.from_geojson is None
        and (osmchange is None or args.fail_on_fillable_gaps or args.write_changeset_draft)
        and gj is not None
        and gj.is_file()
    ):
        if gj is not None and gj.is_file():
            plans = plan_from_geojson(gj)
            print(f"\nGeoJSON plan: {len(plans)} way(s) with writable tags from {gj}")
            for row in plans[:20]:
                print(
                    f"  way {row['building_id']}: {row['tags']} "
                    f"(remaining gaps={row['gaps']})"
                )
            if len(plans) > 20:
                print(f"  … +{len(plans) - 20} more")
        elif args.from_geojson is not None:
            print(f"GeoJSON not found: {args.from_geojson}", file=sys.stderr)

    if args.write_changeset_draft is not None:
        draft = {
            "generator": GENERATOR,
            "mode": "dry-run-draft",
            "auth": status,
            "comment": args.comment,
            "ways": plans,
        }
        args.write_changeset_draft.parent.mkdir(parents=True, exist_ok=True)
        args.write_changeset_draft.write_text(
            json.dumps(draft, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"wrote changeset draft: {args.write_changeset_draft}")

    if osmchange is not None:
        if not osmchange.is_file():
            print(f"osmChange not found: {osmchange}", file=sys.stderr)
            return 1
        counts = count_osmchange(osmchange)
        print(f"\nosmChange: {osmchange}")
        print(json.dumps(counts, ensure_ascii=False))
        print("changeset create XML preview (tags only):")
        print(changeset_create_xml(args.comment).decode("utf-8"))
    else:
        print(
            "\nNo osmChange path; generate one with "
            "scripts/osm_update_heights.py first "
            "или используйте --from-geojson / --write-changeset-draft.",
            file=sys.stderr,
        )

    if args.fail_on_fillable_gaps:
        # Критичные пробелы, которые sync уже мог закрыть из Runet-кэша,
        # не должны оставаться «пустыми» при наличии значения в properties.
        bad: list[str] = []
        if gj is not None and gj.is_file():
            data = json.loads(gj.read_text(encoding="utf-8"))
            for feat in data.get("features") or []:
                props = feat.get("properties") or {}
                wid = props.get("building_id")
                for gap_name, prop_name in (
                    ("height", "height_m"),
                    ("levels", "levels"),
                    ("roof_material", "roof_material"),
                    ("wall_material", "wall_material"),
                ):
                    if props.get(f"gap_{gap_name}") and props.get(prop_name) not in (
                        None,
                        "",
                    ):
                        bad.append(
                            f"way {wid}: gap_{gap_name}=true but {prop_name}="
                            f"{props.get(prop_name)!r}"
                        )
                if props.get("gap_addr") and (props.get("addr") or {}).get(
                    "housenumber"
                ):
                    bad.append(f"way {wid}: gap_addr=true but addr present")
            # Есть заполненные атрибуты → должен быть непустой writeback-план
            filled = [
                f
                for f in data.get("features") or []
                if any(
                    (f.get("properties") or {}).get(k) not in (None, "")
                    for k in ("height_m", "levels", "roof_type", "wall_material")
                )
            ]
            if filled and not plans:
                bad.append(
                    "fillable attributes present in GeoJSON but writeback plan is empty"
                )
        if bad:
            print("FAIL fillable gaps / writeback plan:", file=sys.stderr)
            for row in bad:
                print(f" - {row}", file=sys.stderr)
            return 1
        print("fillable-gap check: OK")

    if not args.push:
        print(
            "\nDry-run only. Pass --push after credentials exist "
            "(OSM_OAUTH_ACCESS_TOKEN or OSM_USER+OSM_PASS). "
            "Live upload will not run without them."
        )
        return 0

    # --push
    if not status["ready_for_push"]:
        print(
            "Refusing --push: no OSM credentials in environment. "
            "Need OAuth2 OSM_OAUTH_ACCESS_TOKEN (write_api) or "
            "OSM_USER+OSM_PASS. See store doc osm-primary-source-rule.md.",
            file=sys.stderr,
        )
        return 2
    if osmchange is None or not osmchange.is_file():
        print("--push requires an existing --osmchange file", file=sys.stderr)
        return 1

    print(
        "\nWARNING: about to upload to",
        status["api_url"],
        file=sys.stderr,
    )
    return push_osmchange(osmchange, args.comment, status)


if __name__ == "__main__":
    sys.exit(main())
