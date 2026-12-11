#!/usr/bin/env python3
"""Сопоставление панорам посёлка с объектами и текстурами 3D-модели.

Читает data/pano/panoramas.json, data/area.osm, data/houses_passport.json и
docs/pano_tour/index.json. Для каждой точки считает ближайшие OSM-объекты,
раскладывает их по 12 секторам, вырезает фасады ключевых домов из панорам
и формирует docs/pano_tour/compare.md, objects.json и сравнительные листы.

Пример:
  python scripts/pano_compare.py
  python scripts/pano_compare.py --no-facades
"""
import argparse
import io
import json
import math
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from pano_render import render  # noqa: E402


def write_text_if_changed(path, text):
    old = path.read_text(encoding="utf-8") if path.exists() else None
    if old != text:
        path.write_text(text, encoding="utf-8")
        return True
    return False


def save_jpg_if_changed(path, img, **kwargs):
    buf = io.BytesIO()
    img.save(buf, format="JPEG", **kwargs)
    data = buf.getvalue()
    if not path.exists() or path.read_bytes() != data:
        path.write_bytes(data)
        return True
    return False

ROOT = Path(__file__).resolve().parent.parent
PANO_JSON = ROOT / "data" / "pano" / "panoramas.json"
OSM = ROOT / "data" / "area.osm"
PASSPORTS = ROOT / "data" / "houses_passport.json"
TOUR = ROOT / "docs" / "pano_tour"
INDEX = TOUR / "index.json"
OUT_MD = TOUR / "compare.md"
OUT_JSON = TOUR / "objects.json"
LAT0, LON0 = 57.556, 38.3355
HEADINGS = list(range(0, 360, 30))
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


def xy(lat, lon):
    return ((lon - LON0) * 111320 * math.cos(math.radians(LAT0)),
            (lat - LAT0) * 111320)


def load_osm():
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


def poly_of(way, nodes):
    pts = [xy(*nodes[r]) for r in way["refs"] if r in nodes]
    if len(pts) > 2 and pts[0] == pts[-1]:
        pts = pts[:-1]
    return pts


def area(poly):
    s = 0.0
    for a, b in zip(poly, poly[1:] + poly[:1]):
        s += a[0] * b[1] - b[0] * a[1]
    return abs(s) * 0.5


def centroid(poly):
    if not poly:
        return (0.0, 0.0)
    return (sum(p[0] for p in poly) / len(poly),
            sum(p[1] for p in poly) / len(poly))


def closest_on_seg(p, a, b):
    ab = (b[0] - a[0], b[1] - a[1])
    ap = (p[0] - a[0], p[1] - a[1])
    len2 = ab[0] * ab[0] + ab[1] * ab[1]
    t = 0.0 if len2 == 0 else max(0.0, min(1.0, (ap[0] * ab[0] + ap[1] * ab[1]) / len2))
    q = (a[0] + ab[0] * t, a[1] + ab[1] * t)
    return math.dist(p, q), q


def nearest_poly(p, poly, closed=True):
    if len(poly) < 2:
        if poly:
            return math.dist(p, poly[0]), poly[0]
        return float("inf"), p
    edges = list(zip(poly, poly[1:] + (poly[:1] if closed else [])))
    best = (float("inf"), p)
    for a, b in edges:
        d, q = closest_on_seg(p, a, b)
        if d < best[0]:
            best = (d, q)
    return best


def bearing(p, q):
    return math.degrees(math.atan2(q[0] - p[0], q[1] - p[1])) % 360.0


def sector(hdg):
    return int(round(hdg / 30.0) * 30) % 360


def dist_to_village(poly, p):
    d, _ = nearest_poly(p, poly)
    # Грубая проверка «внутри» по лучу.
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > p[1]) != (yj > p[1]) and p[0] < (xj - xi) * (p[1] - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return 0.0 if inside else d


def norm_house(s):
    return str(s).strip().upper().replace("А", "A").replace("Б", "B")


def load_passports():
    data = json.loads(PASSPORTS.read_text(encoding="utf-8"))
    out = {}
    for h in data:
        out[norm_house(h.get("house", ""))] = h
    return out


def build_inventory():
    nodes, ways = load_osm()
    village_way = next(w for w in ways if w["id"] == "15215439")
    village = poly_of(village_way, nodes)
    passports = load_passports()

    buildings, barriers, roads, amenities, trees, water = [], [], [], [], [], []
    for w in ways:
        tags = w["tags"]
        if "building" in tags:
            poly = poly_of(w, nodes)
            if len(poly) < 3:
                continue
            addr = tags.get("addr:housenumber", "")
            psp = passports.get(norm_house(addr)) if addr else None
            levels = None
            for key in ("building:levels", "levels"):
                if key in tags:
                    try:
                        levels = float(tags[key])
                        break
                    except ValueError:
                        pass
            height = None
            if "height" in tags:
                try:
                    height = float(tags["height"])
                except ValueError:
                    pass
            if height is None and levels is not None:
                height = levels * 3.0
            if height is None and psp and psp.get("floors_above"):
                height = float(psp["floors_above"]) * 3.0
            if height is None:
                height = 6.0
            if w["id"] == "738456821":
                # Дом 5 собран в world.gd отдельным узлом: 3 этажа, 9 м.
                levels = 3.0
                height = 9.0
            buildings.append({
                "id": w["id"],
                "poly": poly,
                "center": centroid(poly),
                "area": area(poly),
                "addr": addr,
                "street": tags.get("addr:street", tags.get("addr:place", "")),
                "levels": levels,
                "height": height,
                "color": tags.get("building:colour", tags.get("building:color", "")),
                "material": tags.get("building:material", ""),
                "roof_shape": tags.get("roof:shape", ""),
                "roof_color": tags.get("roof:colour", ""),
                "passport": psp,
                "village": dist_to_village(village, centroid(poly)) == 0.0,
            })
        if "barrier" in tags:
            poly = poly_of(w, nodes)
            if len(poly) >= 2:
                barriers.append({
                    "id": w["id"], "poly": poly, "center": centroid(poly),
                    "type": tags.get("barrier", ""),
                    "fence_type": tags.get("fence_type", ""),
                    "height": tags.get("height", ""),
                })
        if "highway" in tags:
            poly = poly_of(w, nodes)
            if len(poly) >= 2:
                roads.append({
                    "id": w["id"], "poly": poly, "center": centroid(poly),
                    "highway": tags.get("highway", ""),
                    "name": tags.get("name", ""),
                    "width": tags.get("width", ""),
                    "surface": tags.get("surface", ""),
                })
        if "amenity" in tags or "shop" in tags or "tourism" in tags:
            poly = poly_of(w, nodes)
            c = centroid(poly) if poly else (0, 0)
            amenities.append({
                "id": w["id"], "center": c,
                "type": tags.get("amenity") or tags.get("shop") or tags.get("tourism"),
                "name": tags.get("name", ""),
            })
        if "natural" in tags and tags["natural"] == "tree_row":
            poly = poly_of(w, nodes)
            for i in range(0, len(poly) - 1):
                a, b = poly[i], poly[i + 1]
                n = max(1, int(math.dist(a, b) // 10))
                for k in range(n):
                    t = k / n
                    trees.append({"id": w["id"], "center": (a[0] + (b[0] - a[0]) * t,
                                                            a[1] + (b[1] - a[1]) * t)})
        if "natural" in tags and tags["natural"] == "water" or "waterway" in tags:
            poly = poly_of(w, nodes)
            if len(poly) >= 2:
                water.append({"id": w["id"], "poly": poly, "center": centroid(poly),
                              "type": tags.get("natural") or tags.get("waterway")})

    for nid, (lat, lon) in nodes.items():
        # Узлы с amenity/natural=tree читаются из отдельного прохода.
        pass
    # Узлы: удобства и отдельные деревья.
    cur = None
    with open(OSM, encoding="utf-8") as f:
        for line in f:
            m = re.search(r'<node id="(\d+)" lat="([-\d.]+)" lon="([-\d.]+)"', line)
            if m:
                cur = {"id": m.group(1), "lat": float(m.group(2)), "lon": float(m.group(3)),
                       "tags": {}}
                if "/>" in line:
                    cur = None
                continue
            if cur is not None:
                m = re.search(r'<tag k="([^"]+)" v="([^"]*)"', line)
                if m:
                    cur["tags"][m.group(1)] = m.group(2)
                if "</node>" in line:
                    tags = cur["tags"]
                    c = xy(cur["lat"], cur["lon"])
                    if "amenity" in tags or "shop" in tags:
                        amenities.append({"id": cur["id"], "center": c,
                                          "type": tags.get("amenity") or tags.get("shop"),
                                          "name": tags.get("name", "")})
                    if tags.get("natural") == "tree":
                        trees.append({"id": cur["id"], "center": c})
                    cur = None
    return village, buildings, barriers, roads, amenities, trees, water


def current_texture(b):
    if b["id"] == "738456821":
        return ("панорамная текстура house5_facade.png (кирпич с окнами), "
                "UV 0.12×0.30, крыша #4a8f72")
    color = b["color"] or "#C0C0C0"
    return (f"процедурный фасад: цвет {color}, окна шейдера, цоколь; "
            f"крыша {b['roof_color'] or 'по типу'}")


def describe_obj(kind, o):
    if kind == "building":
        addr = f"дом {o['addr']}" if o["addr"] else f"здание {o['id']}"
        lv = f", {o['levels']:.0f} эт." if o["levels"] else ""
        return f"{addr}{lv}"
    if kind == "barrier":
        return f"забор {o['type']}"
    if kind == "road":
        return f"дорога {o['name'] or o['highway']}"
    if kind == "amenity":
        return f"{o['type']} {o['name']}".strip()
    if kind == "water":
        return "вода"
    return kind


def point_objects(p, buildings, barriers, roads, amenities, trees, water):
    secs = {h: [] for h in HEADINGS}
    nearest_buildings = []
    for b in buildings:
        d, q = nearest_poly(p, b["poly"])
        if d <= 120.0:
            h = bearing(p, q)
            item = {"kind": "building", "dist": round(d, 1), "bearing": round(h, 1),
                    "obj": b}
            secs[sector(h)].append(item)
            nearest_buildings.append((d, h, b))
    for b in barriers:
        d, q = nearest_poly(p, b["poly"], closed=False)
        if d <= 60.0:
            h = bearing(p, q)
            secs[sector(h)].append({"kind": "barrier", "dist": round(d, 1),
                                    "bearing": round(h, 1), "obj": b})
    for r in roads:
        d, q = nearest_poly(p, r["poly"], closed=False)
        if d <= 50.0:
            h = bearing(p, q)
            secs[sector(h)].append({"kind": "road", "dist": round(d, 1),
                                    "bearing": round(h, 1), "obj": r})
    for a in amenities:
        d = math.dist(p, a["center"])
        if d <= 100.0:
            h = bearing(p, a["center"])
            secs[sector(h)].append({"kind": "amenity", "dist": round(d, 1),
                                    "bearing": round(h, 1), "obj": a})
    tree_by_sector = {}
    for t in trees:
        d = math.dist(p, t["center"])
        if d <= 50.0:
            h = bearing(p, t["center"])
            s = sector(h)
            if s not in tree_by_sector or d < tree_by_sector[s][0]:
                tree_by_sector[s] = (d, h)
    for s, (d, h) in tree_by_sector.items():
        secs[s].append({"kind": "trees", "dist": round(d, 1), "bearing": round(h, 1),
                        "obj": {"count": 1}})
    for w in water:
        d, q = nearest_poly(p, w["poly"], closed=False)
        if d <= 100.0:
            h = bearing(p, q)
            secs[sector(h)].append({"kind": "water", "dist": round(d, 1),
                                    "bearing": round(h, 1), "obj": w})
    for s in secs:
        secs[s].sort(key=lambda x: x["dist"])
    return secs, nearest_buildings


def fmt_sector(items, max_items=5):
    if not items:
        return "—"
    parts = []
    for it in items[:max_items]:
        label = it.get("label") or describe_obj(it["kind"], it["obj"])
        parts.append(f"{label} ({it['dist']:.0f} м)")
    if len(items) > max_items:
        parts.append(f"ещё {len(items) - max_items}")
    return " · ".join(parts)


def make_report(points, buildings, barriers, roads, amenities, trees, water,
                village):
    lines = []
    lines.append("# Панорамный тур по п. Зелёная Роща: сопоставление с 3D-моделью\n")
    lines.append("Источник панорам: Яндекс.Карты (© Яндекс). Данные OSM: "
                 "© OpenStreetMap contributors, ODbL 1.0. "
                 "Дата сборки: см. `index.json`.\n")
    lines.append("## Как снят тур\n")
    lines.append(f"- Точек съёмки: **{len(points)}** (сетка 20 м + дороги, буфер 150 м "
                 "от контура посёлка).")
    lines.append("- Уровень 1 панорамы: 7168×2493; на точку — **12 ракурсов** через 30° "
                 "(0…330), FOV 90°, наклон −3°.")
    lines.append("- Азимут учитывает `EquirectangularProjection.Origin[0]`: центр "
                 "полотна не совпадает с севером.")
    lines.append("- Горизонт считается по `Origin[1]` и размеру полотна "
                 "(около 71–72 % высоты), а не по перепаду яркости.")
    lines.append("- Полные полосы 360°: `strips/`; контактные листы точек: `points/`; "
                 "общие листы: `sheets/`; карта: `map.jpg`.\n")
    lines.append("## Что уже есть в 3D-модели\n")
    lines.append("| Слой / объект | Реализация сейчас | Материал / текстура |")
    lines.append("|---|---|---|")
    lines.append("| Земля | спутниковая подложка z16/z17 по чанкам 256 м | реальные тайлы Яндекса |")
    lines.append("| Дороги | OSM-ленты, осевая и пунктир | процедурный асфальт 128×128, шум ±11 % |")
    lines.append("| Здания | 350 OSM-зданий, LOD 400 м | фасадный шейдер: цвет OSM, окна, цоколь, шум ±2 % |")
    lines.append("| Дом 5 | отдельный узел `House5` | панорамная текстура `house5_facade.png`, зелёная крыша |")
    lines.append("| Заборы | вокруг зданий ≤24 м, отступ 5,5 м, калитка к дороге | дерево #7b5a3a / #6a4c30, высота 1,16 м |")
    lines.append("| Деревья | вдоль дорог и случайно, ~3 варианта | ствол #6b4f35, кроны #4a7a3f/#3f6b3a/#5b8a4a, 1 вариант — ель |")
    lines.append("| Кусты | 90 шаров у дорог | зелёный, радиус 0,4–0,8 м |")
    lines.append("| Подъезды | козырьки, двери, ступени, таблички | #e4ddcd / #5a4030 / #5d6f52 |")
    lines.append("| Огороды, сараи | 16 огородов, ~70 % с сараями | земля #4a3626, сарай #7a5a3c |")
    lines.append("| Фонари | каждые 38 м по главной улице | металл #4c5257, тёплый плафон |")
    lines.append("| Скамейки, колодец, площадка | 6 скамеек, колодец (-8,58), площадка (-58,38) | дерево/металл/песок |")
    lines.append("| Столбы, машины, знаки, клумбы, дрова | процедурные | по функциям `village_detail.gd` |\n")

    lines.append("## Объекты у панорам\n")
    lines.append(f"- Зданий в контуре посёлка: **{sum(1 for b in buildings if b['village'])}**; "
                 f"всего в рамке: **{len(buildings)}**.")
    lines.append(f"- Барьеров (fence/wall/hedge/gate): **{len(barriers)}**.")
    lines.append(f"- Дорог: **{len(roads)}**; удобств/магазинов: **{len(amenities)}**; "
                 f"точек деревьев/рядов: **{len(trees)}**; водных объектов: **{len(water)}**.\n")

    lines.append("## Главные находки\n")
    lines.append("Панорамы сняты весной (15.05.2025), состояние дворов и зелени — "
                 "весеннее: газоны зелёные, деревья в листве, луж и снега нет.\n")
    lines.append("- **Дома 17 и 18 (way 738456830 и 738456827, точки 15–16).** "
                 "На панораме это розово-кирпичные дома с 4 жилыми этажами и "
                 "цоколем (5 рядов окон), зелёными крышами, белыми окнами, "
                 "арочными входами и пандусами. Паспорт дома 17 (4 этажа) "
                 "совпадает, а у дома 18 записано 3 этажа — поэтому в 3D он "
                 "высотой 9 м и серый (цвет OSM пуст). Нужно поднять дом 18 до "
                 "12–13 м и задать кирпичный фасад с окнами.\n")
    lines.append("- **Въезд с Рыбинского шоссе (точка 13).** Двухэтажное здание с "
                 "кремовым фасадом, красным цоколем и зелёной крышей, билборды, "
                 "берёзы; в 3D — обобщённый серый фасад без вывесок.\n")
    lines.append("- **Магазин «Пятёрочка» (точка 29).** Зелёно-красный павильон, "
                 "белый бетонный забор, знак пешеходного перехода, жёлтый автобус, "
                 "высокие сосны; в 3D магазин — обобщённый бокс без вывески и "
                 "ограждения.\n")
    lines.append("- **Дворовая площадка у домов 5А/9 (точка 32).** Большой двор с "
                 "лужами и заплатами, старые гаражи-ракушки, зелёный сарай, "
                 "сетчатый забор, прицеп; в 3D — ровная земля без луж и гаражей.\n")
    lines.append("- **Южный подъезд (точка 10).** Поля, лесополоса, длинное светлое "
                 "здание вдали; дорога с обочинами и неровностями. В 3D поля и лес "
                 "есть, дорога ровная, здания нет.\n")
    lines.append("- **Заборы.** На панорамах — сетка-рабица, профлист, крашеный "
                 "металл высотой 1,5–2 м; в 3D только коричневое дерево 1,16 м вокруг "
                 "малых зданий.\n")
    lines.append("- **Деревья.** Высокие берёзы, ивы и тополя 8–15 м; ели редки. "
                 "В 3D — низкие шары/конусы 4–6 м, треть — ели.\n")
    lines.append("- **Дороги.** Реальный асфальт с заплатами, трещинами, колеями и "
                 "мокрыми пятнами; обочины с гравием. В 3D — ровный процедурный асфальт.\n")
    lines.append("- **Дворовые детали, которых нет в 3D:** гаражи, теплицы, поленницы, "
                 "спутниковые тарелки, почтовые ящики, крашеные ворота, таблички с "
                 "номерами домов.\n")

    lines.append("## Сопоставление по точкам\n")
    lines.append("В таблице — объекты в радиусе 120 м (здания), 60 м (заборы), 50 м "
                 "(дороги), 100 м (удобства), 50 м (деревья). Сектор — ближайшее "
                 "направление из 12; кадр этого направления лежит в `views/NN_HHH.jpg`.\n")
    lines.append("| № | Точка | Что в кадре по секторам |")
    lines.append("|---|---|---|")
    for rec in points:
        secs = rec["sectors"]
        parts = []
        for h in HEADINGS:
            if secs.get(str(h)):
                parts.append(f"**{h:03d}°** {fmt_sector(secs[str(h)])}")
        lines.append(f"| [{rec['num']:02d}](points/{rec['num']:02d}.jpg) | "
                     f"{rec['lon']:.5f}, {rec['lat']:.5f} | "
                     + ("<br>".join(parts) if parts else "—") + " |")
    lines.append("")

    lines.append("## Ключевые дома: панорама против текущей текстуры\n")
    pano_notes = {
        "18": "4 жилых этажа + цоколь, розовый кирпич, белые окна, зелёная крыша, "
              "арка, пандусы; в модели 3 эт./9 м и серый фасад",
        "17": "4 жилых этажа + цоколь, розово-кирпичный, зелёная крыша, арочный "
              "вход, пандус; паспорт 4 этажа совпадает",
        "5": "3-эт. кирпичный дом; панорамная текстура уже подключена",
    }
    lines.append("| Way | Адрес | Этажи / высота | OSM цвет / материал | Текущая текстура | "
                 "Ближайшая точка | Кадр / что видно на панораме |")
    lines.append("|---|---|---|---|---|---|---|")
    near_ids = set()
    for b in buildings:
        for rec in points:
            d, _q = nearest_poly((rec["x_m"], rec["y_m"]), b["poly"])
            if d <= 150.0:
                near_ids.add(b["id"])
                break
    key = sorted([b for b in buildings if b["addr"] and
                  (b["village"] or b["id"] in near_ids)],
                 key=lambda b: (len(b["addr"]), b["addr"]))
    h5 = next((b for b in buildings if b["id"] == "738456821"), None)
    if h5 is not None:
        key.insert(0, h5)
    for b in key:
        # ближайшая точка тура
        best = None
        for rec in points:
            p = (rec["x_m"], rec["y_m"])
            d, q = nearest_poly(p, b["poly"])
            if best is None or d < best[0]:
                best = (d, rec, q)
        d, rec, q = best
        hdg = sector(bearing((rec["x_m"], rec["y_m"]), q))
        lv = f"{b['levels']:.0f}" if b["levels"] else (
            f"{b['passport']['floors_above']:.0f}" if b["passport"] else "—")
        addr = b["addr"] or ("5 (по панораме)" if b["id"] == "738456821" else "—")
        note_key = "5" if b["id"] == "738456821" else norm_house(b["addr"])
        lines.append(f"| {b['id']} | {addr} | {lv} / {b['height']:.0f} м | "
                     f"{b['color'] or '—'} / {b['material'] or '—'} | "
                     f"{current_texture(b)} | {rec['num']:02d} ({d:.0f} м) | "
                     f"{rec['num']:02d}_{hdg:03d}.jpg"
                     + (f" — {pano_notes[note_key]}"
                        if note_key in pano_notes else "") + " |")
    lines.append("")

    lines.append("## Текстуры: где панорама расходится с моделью\n")
    lines.append("| Объект | Сейчас в 3D | На панораме | Вывод / приоритет |")
    lines.append("|---|---|---|---|")
    lines.append("| Заборы | коричневое дерево, 1,16 м, только вокруг малых зданий | сетка-рабица, профлист, металл, крашеные секции; высота 1,5–2 м | **Высокий:** тип и цвет не совпадают, добавить `barrier=*` и материалы |")
    lines.append("| Деревья | шары/конусы 4–6 м, 1/3 — ели | высокие берёзы, ивы, тополя 8–15 м; ели редки | **Высокий:** силуэт и высота занижены, добавить берёзу/иву |")
    lines.append("| Фасады | обобщённые окна на цвете OSM | кирпич, панель, штукатурка, разные окна и балконы | **Высокий:** для ключевых домов вырезать фасады |")
    lines.append("| Крыши | цвет по типу, плоские/скатные боксы | металл, шифер, зелёная/коричневая окраска | **Средний:** уточнить `roof:colour` и скаты |")
    lines.append("| Дороги | ровный процедурный асфальт | заплаты, трещины, обочины, лужи | **Средний:** добавить пятна/заплаты |")
    lines.append("| Земля | реальный спутник | реальный спутник | **Совпадает** |")
    lines.append("| Подъезды | козырёк/дверь/ступени/табличка | реальные козырьки, двери, номера | **Низкий:** геометрия близка |")
    lines.append("| Фонари | 4,4 м, тёплый шар | бетонные/стальные опоры, ДКУ/светодиоды | **Низкий:** заменить плафон |")
    lines.append("| Сараи/огороды | 16 огородов, сараи 2,8×2,2 м | сараи разного размера, теплицы | **Средний:** добавить теплицы и разнообразие |")
    lines.append("| Машины | процедурные боксы | реальные легковые/грузовые | **Низкий:** декор |")
    lines.append("")

    lines.append("## Что делать дальше\n")
    lines.append("**Приоритет 1 — дом 18 и фасады ключевых домов.** Поднять дом 18 "
                 "до 12–13 м (4 жилых этажа + цоколь), задать розово-кирпичный "
                 "цвет, окна и лоджии; вырезанные фасады домов 5, 9, 17, 18, 18А, "
                 "19, 27, 32 подключить через `facade.gdshader` "
                 "(`panorama_enabled`), как уже сделано для дома 5. Кропы — в "
                 "`facades/`, сравнение — `compare_textures.jpg`.\n")
    lines.append("**Приоритет 2 — заборы.** Разобрать `barrier=fence/wall/hedge/gate`, "
                 "`fence_type`, `height`, цвет; заменить процедурные деревянные "
                 "заборы на рабицу/профлист/крашеный металл высотой 1,5–2 м, "
                 "сохранить калитки к дороге.\n")
    lines.append("**Приоритет 3 — деревья.** Добавить берёзы (белый ствол, плакучая "
                 "крона), ивы и тополя высотой 8–15 м; снизить долю елей; ставить "
                 "деревья по `natural=tree`/`tree_row`, а не только вдоль дорог.\n")
    lines.append("**Приоритет 4 — дороги.** Добавить заплаты, трещины, колеи и мокрые "
                 "пятна; обочины и гравий по краям, неровный край асфальта.\n")
    lines.append("**Приоритет 5 — дворовые детали.** Гаражи, теплицы, поленницы, "
                 "спутниковые тарелки, почтовые ящики, крашеные ворота, таблички с "
                 "номерами — всё это видно на панорамах и делает посёлок живым.\n")
    lines.append("")
    lines.append("## Атрибуция\n")
    lines.append("Панорамы: © Яндекс. Данные OSM: © OpenStreetMap contributors, ODbL 1.0. "
                 "Спутниковая подложка карты: © Яндекс.\n")
    return "\n".join(lines)


def make_facade_sheet(points, buildings, index):
    """Вырезает фасады ключевых домов и делает сравнительные листы."""
    fdir = TOUR / "facades"
    fdir.mkdir(parents=True, exist_ok=True)
    by_num = {r["num"]: r for r in index["points"]}
    keys = [("5", "738456821"), ("9", "738456823"), ("17", "738456830"),
            ("18", "738456827"), ("18A", "738456828"), ("19", "738456829"),
            ("27", "1380232724"), ("32", "1380232727")]
    chosen = []
    for key, wid in keys:
        b = next((x for x in buildings if x["id"] == wid), None)
        if b is None:
            print("нет здания", key, wid, flush=True)
            continue
        cands = []
        for rec in points:
            p = (rec["x_m"], rec["y_m"])
            d, q = nearest_poly(p, b["poly"])
            cands.append((d, rec, q))
        far = [c for c in cands if c[0] >= 8.0] or cands
        d, rec, q = min(far, key=lambda c: abs(c[0] - 25.0))
        ir = by_num.get(rec["num"])
        if not ir:
            continue
        hdg = bearing((rec["x_m"], rec["y_m"]), q)
        hdg_view = round(hdg / 5.0) * 5.0
        # Кадрирование: по высоте дома и дистанции, чтобы фасад занял кадр.
        vfov = math.degrees(2 * math.atan(0.7 * b["height"] / max(d, 5.0)))
        fov = math.degrees(2 * math.atan(
            math.tan(math.radians(vfov) / 2) * 4.0 / 3.0))
        fov = max(25.0, min(70.0, fov))
        pitch = math.degrees(math.atan(
            (0.45 * b["height"] - 2.0) / max(d, 5.0)))
        src = (ROOT / ".manus-logs" / "pano_l1" / ir["imageId"]
               / "equirect.jpg")
        if not src.exists():
            print("нет полотна для", rec["num"], src, flush=True)
            continue
        im = render(src, hdg_view, pitch, fov, ir["origin_heading"],
                    ir["horizon"], 1024, 768)
        out = fdir / f"house_{norm_house(key)}.jpg"
        save_jpg_if_changed(out, im, quality=90)
        chosen.append({"key": key, "house": b, "point": rec, "dist": d,
                       "heading": hdg_view, "path": out})
        print("фасад:", key, rec["num"], round(hdg_view, 1), out.name, flush=True)

    if not chosen:
        return []
    # Лист фасадов.
    tw, th = 512, 384
    cols = 3
    rows = math.ceil(len(chosen) / cols)
    sheet = Image.new("RGB", (cols * tw, rows * (th + 26)), (12, 20, 16))
    d = ImageDraw.Draw(sheet)
    fb = font("bold", 18)
    fs = font("regular", 13)
    for i, c in enumerate(chosen):
        r, col = divmod(i, cols)
        x, y = col * tw, r * (th + 26)
        im = Image.open(c["path"]).resize((tw, th), Image.LANCZOS)
        sheet.paste(im, (x, y + 26))
        b = c["house"]
        d.text((x + 4, y + 4), f"дом {c['key']} · точка {c['point']['num']:02d} · "
               f"{c['heading']:.0f}° · {c['dist']:.0f} м", font=fb,
               fill=(236, 244, 238))
    save_jpg_if_changed(TOUR / "facades" / "sheet.jpg", sheet, quality=86)
    print("лист фасадов:", TOUR / "facades" / "sheet.jpg", flush=True)

    # Сравнение «панорама / текущая текстура».
    cw, ch = 512, 384
    comp = Image.new("RGB", (2 * cw + 12, len(chosen) * (ch + 34)), (12, 20, 16))
    dc = ImageDraw.Draw(comp)
    for i, c in enumerate(chosen):
        y = i * (ch + 34)
        dc.text((6, y + 4), f"дом {c['key']} · панорама", font=fb, fill=(236, 244, 238))
        dc.text((cw + 18, y + 4), f"дом {c['key']} · сейчас в 3D", font=fb,
                fill=(236, 244, 238))
        pano = Image.open(c["path"]).resize((cw, ch), Image.LANCZOS)
        comp.paste(pano, (0, y + 30))
        b = c["house"]
        if b["id"] == "738456821":
            tex = Image.open(ROOT / "data" / "pano" / "house5_facade.png").convert("RGB")
        else:
            tex = procedural_facade(b, cw, ch)
        comp.paste(tex.resize((cw, ch), Image.LANCZOS), (cw + 12, y + 30))
        dc.text((cw + 18, y + ch + 8), current_texture(b)[:90], font=fs,
                fill=(170, 190, 178))
    save_jpg_if_changed(TOUR / "compare_textures.jpg", comp, quality=86)
    print("сравнение текстур:", TOUR / "compare_textures.jpg", flush=True)
    return chosen


def procedural_facade(b, w, h):
    """Аппроксимация текущего фасадного шейдера для сравнения."""
    color = b["color"] or "#C0C0C0"
    try:
        base = Image.new("RGB", (w, h), color)
    except ValueError:
        base = Image.new("RGB", (w, h), "#C0C0C0")
    px = np.asarray(base).astype(np.float32)
    rng = np.random.default_rng(7)
    px *= (1.0 + (rng.random((h, w, 1)) - 0.5) * 0.04)
    # Цоколь.
    px[int(h * 0.8):] *= 0.58
    im = Image.fromarray(np.clip(px, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    floors = int(round(b["height"] / 3.0)) or 2
    cols = max(2, int(w // 120))
    rows = max(1, floors)
    cw, chh = w / cols, h / (rows + 0.4)
    for r in range(rows):
        for c in range(cols):
            x0 = c * cw + cw * 0.3
            y0 = h - (r + 1) * chh + chh * 0.2
            x1 = x0 + cw * 0.4
            y1 = y0 + chh * 0.45
            d.rectangle([x0 - 5, y0 - 5, x1 + 5, y1 + 5], fill=(214, 207, 189))
            d.rectangle([x0, y0, x1, y1], fill=(33, 48, 59))
            d.line([x0, (y0 + y1) / 2, x1, (y0 + y1) / 2], fill=(190, 190, 180))
    d.text((8, 8), "процедурный фасад (аппроксимация)", font=font("regular", 16),
           fill=(40, 40, 40))
    return im


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-facades", action="store_true")
    args = ap.parse_args()

    panos = json.loads(PANO_JSON.read_text(encoding="utf-8"))
    index = json.loads(INDEX.read_text(encoding="utf-8")) if INDEX.exists() else None
    if index is None:
        raise SystemExit("нет docs/pano_tour/index.json — сначала запустите pano_tour_all.py")
    village, buildings, barriers, roads, amenities, trees, water = build_inventory()
    print(f"здания {len(buildings)} (в посёлке {sum(1 for b in buildings if b['village'])}), "
          f"заборы {len(barriers)}, дороги {len(roads)}, удобства {len(amenities)}, "
          f"деревья {len(trees)}, вода {len(water)}", flush=True)

    points = []
    for rec in index["points"]:
        p = (rec["x_m"], rec["y_m"])
        secs, near = point_objects(p, buildings, barriers, roads, amenities,
                                   trees, water)
        points.append({
            "num": rec["num"], "oid": rec["oid"], "lon": rec["lon"], "lat": rec["lat"],
            "x_m": rec["x_m"], "y_m": rec["y_m"],
            "date": rec.get("date", ""),
            "sectors": {str(h): [
                {"kind": it["kind"], "dist": it["dist"], "bearing": it["bearing"],
                 "id": it["obj"].get("id", ""),
                 "label": describe_obj(it["kind"], it["obj"]),
                 "height": it["obj"].get("height") if it["kind"] == "building" else None,
                 "color": it["obj"].get("color") if it["kind"] == "building" else None,
                 "texture": current_texture(it["obj"]) if it["kind"] == "building" else None,
                 }
                for it in secs[h]] for h in HEADINGS},
        })

    objects = {
        "summary": {
            "points": len(points), "buildings": len(buildings),
            "buildings_village": sum(1 for b in buildings if b["village"]),
            "barriers": len(barriers), "roads": len(roads),
            "amenities": len(amenities), "trees": len(trees), "water": len(water),
        },
        "points": points,
    }
    write_text_if_changed(OUT_JSON, json.dumps(objects, ensure_ascii=False, indent=1))
    print("objects:", OUT_JSON, flush=True)

    md = make_report(points, buildings, barriers, roads, amenities, trees, water,
                     village)
    write_text_if_changed(OUT_MD, md)
    print("отчёт:", OUT_MD, flush=True)

    if not args.no_facades:
        make_facade_sheet(points, buildings, index)


if __name__ == "__main__":
    sys.exit(main())
