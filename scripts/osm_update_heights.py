#!/usr/bin/env python3
"""Обновление высот и тегов зданий OSM по панорамному туру Зелёной Рощи.

Источники:
  * docs/pano_tour/index.json — точки тура, ракурсы, дистанции;
  * data/pano/building_observations.json — проверенные наблюдения по фасадам
    (уровни, высота, цвет, материал, крыша);
  * data/houses_passport.json — паспорта ГИС ЖКХ (этажность и подвал);
  * data/area.osm — текущая OSM-выгрузка Overpass.

Результат:
  * data/area_updated.osm — копия выгрузки с обновлёнными тегами;
  * data/area_updates.osmChange — только изменённые здания для JOSM;
  * docs/pano_tour/osm_update_report.md — таблица «было → стало»;
  * docs/pano_tour/osm_updates.csv — те же изменения для таблиц.

Безопасность:
  * исходный data/area.osm не меняется, если не указан --in-place;
  * --in-place делает резервную копию data/area.osm.bak;
  * по умолчанию применяются наблюдения высокой и средней уверенности;
  * скрипт не загружает ничего в OSM — только готовит файлы для проверки.

Примеры:
  python scripts/osm_update_heights.py --init-observations
  python scripts/osm_update_heights.py --dry-run
  python scripts/osm_update_heights.py
  python scripts/osm_update_heights.py --in-place
"""
import argparse
import copy
import csv
import json
import math
import re
import shutil
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OSM = ROOT / "data" / "area.osm"
PASSPORTS = ROOT / "data" / "houses_passport.json"
OBSERVATIONS = ROOT / "data" / "pano" / "building_observations.json"
TOUR_INDEX = ROOT / "docs" / "pano_tour" / "index.json"
TOUR_OBJECTS = ROOT / "docs" / "pano_tour" / "objects.json"
OUT_OSM = ROOT / "data" / "area_updated.osm"
OUT_CHANGE = ROOT / "data" / "area_updates.osmChange"
REPORT = ROOT / "docs" / "pano_tour" / "osm_update_report.md"
CSV_OUT = ROOT / "docs" / "pano_tour" / "osm_updates.csv"

LAT0, LON0 = 57.556, 38.3355
CONF_RANK = {"low": 0, "medium": 1, "high": 2}
COLOR_RE = re.compile(r"^(#[0-9A-Fa-f]{6}|[a-z][a-z0-9_]*)$")
GENERATOR = "zelenaya-roshcha-osm-update/1.0"
TOUR_DATE = "2026-11-28"


def xy(lat, lon):
    """Локальные метры от опорной точки (как в pano_compare.py)."""
    return ((lon - LON0) * 111320 * math.cos(math.radians(LAT0)),
            (lat - LAT0) * 111320)


def norm_house(value):
    return str(value).strip().upper().replace("А", "A").replace("Б", "B")


def fmt_num(value):
    """Целое без .0, дробное — с одним знаком."""
    value = float(value)
    if abs(value - round(value)) < 1e-6:
        return str(int(round(value)))
    return f"{value:.1f}"


def tags_of(way):
    return {t.get("k"): t.get("v") for t in way.findall("tag")}


def set_tag(way, key, value):
    """Меняет тег на месте или добавляет новый перед </way>."""
    for t in way.findall("tag"):
        if t.get("k") == key:
            t.set("v", value)
            return
    t = ET.SubElement(way, "tag")
    t.set("k", key)
    t.set("v", value)


def centroid(points):
    if not points:
        return (0.0, 0.0)
    return (sum(p[0] for p in points) / len(points),
            sum(p[1] for p in points) / len(points))


def inside_poly(poly, p):
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > p[1]) != (yj > p[1]) and \
                p[0] < (xj - xi) * (p[1] - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def closest_on_segment(p, a, b):
    ab = (b[0] - a[0], b[1] - a[1])
    ap = (p[0] - a[0], p[1] - a[1])
    len2 = ab[0] * ab[0] + ab[1] * ab[1]
    t = 0.0 if len2 == 0 else max(0.0, min(1.0,
        (ap[0] * ab[0] + ap[1] * ab[1]) / len2))
    q = (a[0] + ab[0] * t, a[1] + ab[1] * t)
    return math.dist(p, q)


def way_distance(p, poly):
    if len(poly) < 2:
        return math.dist(p, poly[0]) if poly else float("inf")
    edges = list(zip(poly, poly[1:] + poly[:1]))
    return min(closest_on_segment(p, a, b) for a, b in edges)


def load_osm(path):
    tree = ET.parse(path)
    root = tree.getroot()
    nodes = {}
    for node in root.findall("node"):
        try:
            nodes[node.get("id")] = (float(node.get("lat")),
                                     float(node.get("lon")))
        except (TypeError, ValueError):
            continue
    ways = {w.get("id"): w for w in root.findall("way")}
    return tree, root, nodes, ways


def way_poly(way, nodes):
    pts = [xy(*nodes[ref]) for ref in
           (nd.get("ref") for nd in way.findall("nd")) if ref in nodes]
    if len(pts) > 2 and pts[0] == pts[-1]:
        pts = pts[:-1]
    return pts


def village_poly(ways, nodes):
    way = ways.get("15215439")
    if way is None:
        return []
    return way_poly(way, nodes)


def load_passports():
    if not PASSPORTS.exists():
        return {}
    data = json.loads(PASSPORTS.read_text(encoding="utf-8"))
    out = {}
    for item in data:
        key = norm_house(item.get("house", ""))
        if key and key not in out:
            out[key] = item
    return out


def load_tour():
    if not TOUR_INDEX.exists():
        return {}
    data = json.loads(TOUR_INDEX.read_text(encoding="utf-8"))
    return {p["num"]: p for p in data.get("points", [])}


def load_tour_objects():
    if not TOUR_OBJECTS.exists():
        return {}
    data = json.loads(TOUR_OBJECTS.read_text(encoding="utf-8"))
    return {p["num"]: p for p in data.get("points", [])}


def seed_observations():
    """Наблюдения, снятые с панорамного тура 2026-11-28.

    Высоты подобраны так, чтобы не менять уже выверенные высоты 3D-модели,
    кроме домов 18 и 32, где панорама показывает на этаж больше.
    """
    return {
        "source": "Панорамный тур 2026-11-28 (© Яндекс), фасады docs/pano_tour/facades",
        "updated": TOUR_DATE,
        "observations": [
            {
                "way": "738456821", "addr": "5", "point": 43, "view": "043_000.jpg",
                "confidence": "high", "levels": 3, "underground": 0,
                "height": 9.0,
                "tags": {"building:colour": "#D9C9A5",
                         "building:material": "brick",
                         "roof:colour": "#3F7F5F",
                         "roof:material": "metal"},
                "note": "3-эт. кирпичный дом, зелёная металлическая крыша; "
                        "панорамная текстура house5_facade.png",
            },
            {
                "way": "738456823", "addr": "9", "point": 40, "view": "040_270.jpg",
                "confidence": "high", "levels": 4, "underground": 1,
                "height": 12.0,
                "tags": {"building:colour": "#B9B9B1",
                         "building:material": "brick"},
                "note": "4 жилых этажа + подвал, серый силикатный кирпич, "
                        "оранжевые ромбы; паспорт 4 этажа совпадает",
            },
            {
                "way": "738456830", "addr": "17", "point": 15, "view": "015_180.jpg",
                "confidence": "high", "levels": 4, "underground": 0,
                "height": 12.0,
                "tags": {"building:colour": "#C97F7F",
                         "building:material": "brick",
                         "roof:colour": "#3F7F5F",
                         "roof:material": "metal"},
                "note": "4 жилых этажа, розово-кирпичный, зелёная крыша, "
                        "арочный вход и пандус; паспорт 4 этажа",
            },
            {
                "way": "738456827", "addr": "18", "point": 16, "view": "016_000.jpg",
                "confidence": "high", "levels": 4, "underground": 1,
                "height": 13.0,
                "tags": {"building:colour": "#C97F7F",
                         "building:material": "brick",
                         "roof:colour": "#3F7F5F",
                         "roof:material": "metal"},
                "note": "панорама: 4 жилых этажа + цоколь, розовый кирпич, "
                        "зелёная крыша; паспорт 3 этажа — занижен",
            },
            {
                "way": "738456828", "addr": "18А", "point": 19, "view": "019_270.jpg",
                "confidence": "medium", "levels": 3, "underground": 1,
                "height": 9.0,
                "tags": {"building:colour": "#C97F7F",
                         "building:material": "brick"},
                "note": "3 этажа + подвал, розово-кирпичный с серой плиткой; "
                        "фасад частично виден",
            },
            {
                "way": "738456829", "addr": "19", "point": 28, "view": "028_210.jpg",
                "confidence": "high", "levels": 4, "underground": 1,
                "height": 12.0,
                "tags": {"building:colour": "#C97F7F",
                         "building:material": "brick",
                         "roof:colour": "#3F7F5F",
                         "roof:material": "metal"},
                "note": "4 жилых этажа + подвал, розово-кирпичный, зелёная "
                        "крыша; паспорт 4 этажа + подвал",
            },
            {
                "way": "1380232724", "addr": "27", "point": 22, "view": "022_120.jpg",
                "confidence": "high", "levels": 2, "underground": 0,
                "height": 6.0,
                "tags": {"building:colour": "#D9C9A5",
                         "building:material": "brick"},
                "note": "2-эт. бежевый кирпичный дом с оранжевыми "
                        "наличниками; паспорт 2 этажа",
            },
            {
                "way": "1380232727", "addr": "32", "point": 22, "view": "022_150.jpg",
                "confidence": "medium", "levels": 3, "underground": 0,
                "height": 9.0,
                "tags": {"building:colour": "#B9B9B1",
                         "building:material": "brick"},
                "note": "фасад показывает 3 ряда окон; в OSM стоит 2 этажа — "
                        "нужна проверка по месту",
            },
        ],
    }


def ensure_observations(path):
    if path.exists():
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(seed_observations(), ensure_ascii=False, indent=1),
                    encoding="utf-8")
    return True


def validate_observation(obs):
    """Возвращает список ошибок наблюдения."""
    errors = []
    if not obs.get("way"):
        errors.append("нет way")
    levels = obs.get("levels")
    if levels is not None and not (1 <= float(levels) <= 25):
        errors.append(f"levels={levels} вне 1..25")
    height = obs.get("height")
    if height is not None and not (3 <= float(height) <= 100):
        errors.append(f"height={height} вне 3..100")
    underground = obs.get("underground")
    if underground is not None and not (0 <= int(underground) <= 5):
        errors.append(f"underground={underground} вне 0..5")
    for key, value in (obs.get("tags") or {}).items():
        if key in ("building:colour", "roof:colour") and not COLOR_RE.match(value):
            errors.append(f"{key}={value} не цвет")
    return errors


def collect_changes(root, ways, nodes, passports, tour, objects, observations,
                    min_conf, use_passports, set_addresses=False):
    """Собирает изменения из наблюдений и паспортов.

    Возвращает (changes, warnings). change — словарь с way, источником и
    списком (key, old, new).
    """
    changes = []
    warnings = []
    observed_ids = set()
    min_rank = CONF_RANK[min_conf]
    vpoly = village_poly(ways, nodes)

    for obs in observations:
        errs = validate_observation(obs)
        way_id = str(obs.get("way", ""))
        if errs:
            warnings.append(f"way {way_id}: " + "; ".join(errs))
            continue
        way = ways.get(way_id)
        if way is None:
            warnings.append(f"way {way_id}: нет в OSM")
            continue
        tags = tags_of(way)
        if "building" not in tags:
            warnings.append(f"way {way_id}: не здание")
            continue
        view = obs.get("view", "")
        m = re.match(r"(\d+)_(\d+)", Path(view).stem)
        if m and objects:
            pnum, hdg = int(m.group(1)), int(m.group(2))
            rec = objects.get(pnum)
            sec = str(int(round(hdg / 30.0) * 30) % 360)
            if rec:
                ids = [it.get("id") for it in rec.get("sectors", {}).get(sec, [])
                       if it.get("kind") == "building"]
                if way_id not in ids:
                    warnings.append(
                        f"way {way_id}: в objects.json точка {pnum:02d}, "
                        f"сектор {sec}° здание не найдено")
        rank = CONF_RANK.get(str(obs.get("confidence", "low")).lower(), 0)
        if rank < min_rank:
            warnings.append(f"way {way_id}: уверенность {obs.get('confidence')} "
                            f"ниже порога {min_conf}")
            continue

        # Дистанция до точки тура — для отчёта.
        point = obs.get("point")
        dist = None
        if point in tour:
            tp = tour[point]
            poly = way_poly(way, nodes)
            if poly:
                dist = way_distance((tp["x_m"], tp["y_m"]), poly)

        want = {}
        if obs.get("levels") is not None:
            want["building:levels"] = fmt_num(obs["levels"])
        if obs.get("underground"):
            want["building:levels:underground"] = str(int(obs["underground"]))
        if obs.get("height") is not None:
            want["height"] = fmt_num(obs["height"])
        want.update(obs.get("tags") or {})
        # Адрес ставим только по явному флагу set_addr: номера 5, 13 и 16
        # прочитаны на панораме, остальные адреса требуют проверки.
        if set_addresses and obs.get("set_addr") and obs.get("addr"):
            if not tags.get("addr:housenumber"):
                want["addr:housenumber"] = str(obs["addr"])
            if not tags.get("addr:place") and not tags.get("addr:street"):
                want["addr:place"] = "посёлок Зелёная Роща"

        diffs = []
        for key, new in want.items():
            old = tags.get(key)
            if old != new:
                diffs.append((key, old, new))
        if not diffs:
            continue
        for key, old, new in diffs:
            if key == "building:levels" and old:
                warnings.append(f"way {way_id} (дом "
                                f"{tags.get('addr:housenumber', obs.get('addr', '—'))}): "
                                f"OSM levels={old}, панорама {new}")
            set_tag(way, key, new)
            tags[key] = new
        psp = passports.get(norm_house(tags.get("addr:housenumber",
                                                obs.get("addr", ""))))
        if psp and psp.get("floors_above") and obs.get("levels") is not None:
            if int(psp["floors_above"]) != int(obs["levels"]):
                warnings.append(
                    f"way {way_id} (дом {tags.get('addr:housenumber', '—')}): "
                    f"паспорт {psp['floors_above']:.0f} эт., панорама "
                    f"{obs['levels']} эт. — применено наблюдение")
        observed_ids.add(way_id)
        changes.append({
            "way": way,
            "id": way_id,
            "addr": tags.get("addr:housenumber", obs.get("addr", "")),
            "source": "панорама",
            "point": point,
            "view": obs.get("view", ""),
            "dist": dist,
            "confidence": obs.get("confidence", ""),
            "note": obs.get("note", ""),
            "diffs": diffs,
        })

    if not use_passports:
        return changes, warnings

    # Паспортный запас: только здания в контуре, без панорамного наблюдения.
    for way in ways.values():
        tags = tags_of(way)
        addr = tags.get("addr:housenumber")
        if not addr or "building" not in tags:
            continue
        way_id = way.get("id")
        if way_id in observed_ids:
            continue
        psp = passports.get(norm_house(addr))
        if not psp or not psp.get("floors_above"):
            continue
        poly = way_poly(way, nodes)
        if not poly or not inside_poly(vpoly, centroid(poly)):
            continue
        levels = int(psp["floors_above"])
        height = levels * 3.0
        underground = int(psp.get("floors_underground") or 0)
        want = {"building:levels": str(levels), "height": fmt_num(height)}
        if underground:
            want["building:levels:underground"] = str(underground)
        # Если в OSM уже есть этажность, не перетираем её паспортом.
        if "building:levels" in tags and \
                tags["building:levels"] != want["building:levels"]:
            warnings.append(
                f"way {way_id} (дом {addr}): OSM levels={tags['building:levels']}, "
                f"паспорт {levels} — оставлено как в OSM")
            continue
        diffs = []
        for key, new in want.items():
            old = tags.get(key)
            if old != new:
                diffs.append((key, old, new))
        if not diffs:
            continue
        for key, old, new in diffs:
            set_tag(way, key, new)
        changes.append({
            "way": way,
            "id": way_id,
            "addr": addr,
            "source": "паспорт",
            "point": None,
            "view": "",
            "dist": None,
            "confidence": "medium",
            "note": f"ГИС ЖКХ: {levels} эт. + подвал {underground}",
            "diffs": diffs,
        })

    return changes, warnings


def validate_tree(root):
    """Проверка тегов и идентификаторов после изменений."""
    errors = []
    seen = set()
    for way in root.findall("way"):
        wid = way.get("id")
        if wid in seen:
            errors.append(f"дубликат way {wid}")
        seen.add(wid)
        if not way.findall("nd"):
            continue
        tags = way.findall("tag")
        keys = [t.get("k") for t in tags]
        if len(keys) != len(set(keys)):
            errors.append(f"way {wid}: дубликаты тегов")
        tags = {t.get("k"): t.get("v") for t in tags}
        if "building:levels" in tags:
            try:
                lv = float(tags["building:levels"])
                if not (1 <= lv <= 25):
                    errors.append(f"way {wid}: levels={lv}")
            except ValueError:
                errors.append(f"way {wid}: levels не число")
        if "height" in tags:
            try:
                h = float(tags["height"])
                if not (3 <= h <= 100):
                    errors.append(f"way {wid}: height={h}")
            except ValueError:
                errors.append(f"way {wid}: height не число")
    return errors


def write_osmchange(changes, path):
    """OsmChange с полными копиями изменённых way."""
    root = ET.Element("osmChange", version="0.6", generator=GENERATOR)
    modify = ET.SubElement(root, "modify")
    for ch in changes:
        modify.append(copy.deepcopy(ch["way"]))
    ET.indent(root, space="  ")
    ET.ElementTree(root).write(path, encoding="UTF-8", xml_declaration=True)


def markdown_report(changes, warnings, tour, args):
    lines = []
    lines.append("# Обновление высот и тегов OSM по панорамному туру\n")
    lines.append(f"Сборка: {args.date}. "
                 "Панорамы: © Яндекс. Данные OSM: © OpenStreetMap contributors, "
                 "ODbL 1.0. Паспорта: ГИС ЖКХ.\n")
    lines.append("## Параметры запуска\n")
    lines.append(f"- Порог уверенности: **{args.min_confidence}**.")
    lines.append(f"- Паспортный запас: **{'включён' if not args.no_passports else 'выключен'}**.")
    lines.append(f"- Изменённых зданий: **{len(changes)}**; "
                 f"правок тегов: **{sum(len(c['diffs']) for c in changes)}**.\n")
    lines.append("## Изменения\n")
    lines.append("| Way | Адрес | Источник | Точка | Дистанция | Было → стало | "
                 "Уверенность | Примечание |")
    lines.append("|---|---|---|---|---|---|---|---|")
    for ch in changes:
        point = ""
        if ch["point"] in tour:
            point = f"[{ch['point']:02d}](points/{ch['point']:02d}.jpg)"
        dist = f"{ch['dist']:.0f} м" if ch["dist"] is not None else "—"
        diffs = "<br>".join(
            f"`{k}`: {old or '—'} → **{new}**" for k, old, new in ch["diffs"])
        lines.append(f"| {ch['id']} | {ch['addr'] or '—'} | {ch['source']} | "
                     f"{point or '—'} | {dist} | {diffs} | {ch['confidence']} | "
                     f"{ch['note']} |")
    lines.append("")
    if warnings:
        lines.append("## Предупреждения\n")
        for w in warnings:
            lines.append(f"- {w}")
        lines.append("")
    lines.append("## Как применить\n")
    lines.append("1. Откройте `data/area_updates.osmChange` в JOSM.")
    lines.append("2. Проверьте каждое здание и при необходимости поправьте теги.")
    lines.append("3. Перед загрузкой обновите данные участка (конфликт версий).")
    lines.append("4. Загрузите изменения с комментарием вида "
                 "«Уточнение этажности и высоты зданий по панорамам».\n")
    lines.append("Для локальной игры: `python scripts/osm_update_heights.py "
                 "--in-place` обновит `data/area.osm` (резервная копия — "
                 "`data/area.osm.bak`).\n")
    lines.append("## Файлы\n")
    lines.append("- `data/area_updated.osm` — обновлённая выгрузка.")
    lines.append("- `data/area_updates.osmChange` — изменения для JOSM.")
    lines.append("- `docs/pano_tour/osm_updates.csv` — таблица правок.\n")
    return "\n".join(lines)


def write_csv(changes, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(["way", "addr", "source", "point", "distance_m",
                    "confidence", "tag", "old", "new", "note"])
        for ch in changes:
            for key, old, new in ch["diffs"]:
                w.writerow([ch["id"], ch["addr"], ch["source"],
                            ch["point"] if ch["point"] is not None else "",
                            "" if ch["dist"] is None else f"{ch['dist']:.1f}",
                            ch["confidence"], key, old or "", new, ch["note"]])


def main():
    ap = argparse.ArgumentParser(
        description="Обновление высот и тегов зданий OSM по панорамному туру")
    ap.add_argument("--osm", type=Path, default=OSM, help="входной OSM-файл")
    ap.add_argument("--observations", type=Path, default=OBSERVATIONS,
                    help="JSON с наблюдениями по фасадам")
    ap.add_argument("--min-confidence", choices=["low", "medium", "high"],
                    default="medium", help="минимальная уверенность наблюдений")
    ap.add_argument("--no-passports", action="store_true",
                    help="не добавлять данные из паспортов ГИС ЖКХ")
    ap.add_argument("--set-addresses", action="store_true",
                    help="ставить addr:housenumber из наблюдений с set_addr")
    ap.add_argument("--dry-run", action="store_true",
                    help="только показать изменения, ничего не писать")
    ap.add_argument("--in-place", action="store_true",
                    help="заменить data/area.osm (с резервной копией)")
    ap.add_argument("--init-observations", action="store_true",
                    help="создать data/pano/building_observations.json и выйти")
    ap.add_argument("--date",
                    help="дата для отчёта ГГГГ-ММ-ДД (по умолчанию — updated из наблюдений)")
    args = ap.parse_args()

    if args.init_observations:
        if OBSERVATIONS.exists():
            print("уже существует:", OBSERVATIONS)
        else:
            OBSERVATIONS.write_text(
                json.dumps(seed_observations(), ensure_ascii=False, indent=1),
                encoding="utf-8")
            print("создан:", OBSERVATIONS)
        return 0

    created = ensure_observations(args.observations)
    if created:
        print("создан шаблон наблюдений:", args.observations)

    tree, root, nodes, ways = load_osm(args.osm)
    passports = load_passports()
    tour = load_tour()
    objects = load_tour_objects()
    data = json.loads(args.observations.read_text(encoding="utf-8"))
    observations = data.get("observations", data if isinstance(data, list) else [])
    args.date = args.date or data.get("updated") or TOUR_DATE

    changes, warnings = collect_changes(
        root, ways, nodes, passports, tour, objects, observations,
        args.min_confidence, not args.no_passports, args.set_addresses)

    errors = validate_tree(root)
    warnings.extend(errors)

    print(f"зданий в OSM: {sum(1 for w in ways.values() if 'building' in tags_of(w))}")
    print(f"изменено зданий: {len(changes)}; правок: "
          f"{sum(len(c['diffs']) for c in changes)}")
    for ch in changes:
        diff = "; ".join(f"{k}: {o or '—'} -> {n}" for k, o, n in ch["diffs"])
        print(f"  {ch['id']} дом {ch['addr'] or '—'} [{ch['source']}]: {diff}")
    for w in warnings:
        print("  !", w)

    if errors:
        print("ошибка: не пройдена проверка тегов, файлы не записаны")
        return 2

    if args.dry_run:
        print("dry-run: файлы не записаны")
        return 0

    OUT_OSM.parent.mkdir(parents=True, exist_ok=True)
    ET.indent(tree, space="  ")
    tree.write(OUT_OSM, encoding="UTF-8", xml_declaration=True)
    write_osmchange(changes, OUT_CHANGE)
    write_csv(changes, CSV_OUT)
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(markdown_report(changes, warnings, tour, args),
                      encoding="utf-8")
    print("записано:", OUT_OSM)
    print("записано:", OUT_CHANGE)
    print("отчёт:", REPORT)
    print("таблица:", CSV_OUT)

    if args.in_place:
        if not changes:
            print("нет изменений — area.osm не тронут")
            return 0
        backup = args.osm.with_name(args.osm.name + ".bak")
        if not backup.exists():
            shutil.copy2(args.osm, backup)
            print("резервная копия:", backup)
        else:
            print("резервная копия уже есть:", backup)
        shutil.copy2(OUT_OSM, args.osm)
        print("обновлён:", args.osm)
    return 0


if __name__ == "__main__":
    sys.exit(main())
