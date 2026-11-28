#!/usr/bin/env python3
"""Адреса зданий внутри контура place=village (way 15215439).

Сопоставляет OSM (addr:place/street/housenumber) с домовыми паспортами
data/houses_passport.json и пишет docs/addresses.md.
"""
import json
import re
import xml.etree.ElementTree as ET

OSM = "data/area.osm"
PASS = "data/houses_passport.json"
OUT = "docs/addresses.md"
VILLAGE_WAY = "15215439"
CYR = str.maketrans("АВСЕНКМОРТХУ", "ABCEHKMOPTXY")


def key_of(number):
    s = number.upper().replace("ЛИТ.", "").replace("ЛИТЕР", "")
    s = s.translate(CYR)
    return re.sub(r"[^0-9A-Z]", "", s)


def place_norm(place):
    p = place.strip()
    if p.lower().replace(".", "").startswith(("посёлок зелёная", "поселок зеленая",
                                              "зелёная", "зеленая", "п зелёная")):
        return "посёлок Зелёная Роща"
    return p


def main():
    root = ET.parse(OSM).getroot()
    nodes = {}
    for n in root.findall("node"):
        nodes[n.get("id")] = (float(n.get("lat")), float(n.get("lon")))

    ways = []
    village = []
    for w in root.findall("way"):
        tags = {t.get("k"): t.get("v") for t in w.findall("tag")}
        refs = [nd.get("ref") for nd in w.findall("nd")]
        if w.get("id") == VILLAGE_WAY:
            village = [nodes[r] for r in refs if r in nodes]
        ways.append((w.get("id"), tags, refs))

    def inside(lat, lon):
        c = False
        j = len(village) - 1
        for i in range(len(village)):
            yi, xi = village[i]
            yj, xj = village[j]
            if (yi > lat) != (yj > lat):
                if lon < (xj - xi) * (lat - yi) / (yj - yi) + xi:
                    c = not c
            j = i
        return c

    passports = {}
    for p in json.load(open(PASS)):
        passports[key_of(p["house"])] = p

    rows = []
    for wid, tags, refs in ways:
        if "building" not in tags or len(refs) < 4:
            continue
        pts = [nodes[r] for r in refs if r in nodes]
        if len(pts) < 4:
            continue
        uniq = pts[:-1] if pts[0] == pts[-1] else pts
        lat = sum(p[0] for p in uniq) / len(uniq)
        lon = sum(p[1] for p in uniq) / len(uniq)
        if not inside(lat, lon):
            continue
        num = tags.get("addr:housenumber", "")
        place = place_norm(tags.get("addr:place", "") or tags.get("addr:street", ""))
        if wid == "738456821" and not num:
            num = "5"
            place = "посёлок Зелёная Роща"
        p = passports.get(key_of(num))
        rows.append({
            "way": wid, "num": num, "place": place,
            "levels": tags.get("building:levels", ""),
            "height": tags.get("height", ""),
            "type": tags.get("building", ""),
            "passport": p,
        })
    rows.sort(key=lambda r: (not r["num"], r["num"]))

    with open(OUT, "w", encoding="utf-8") as f:
        f.write("# Адреса зданий в контуре п. Зелёная Роща\n\n")
        f.write("Контур: `way %s` (place=village). Всего зданий: %d, "
                "с номером дома: %d.\n\n" % (
                    VILLAGE_WAY, len(rows), sum(1 for r in rows if r["num"])))
        f.write("| Way | Адрес в OSM | Тип | Этажи OSM | Паспорт ГИС ЖКХ |\n")
        f.write("|---|---|---|---|---|\n")
        for r in rows:
            addr = (r["place"] + ", " + r["num"]).strip(", ") or "—"
            if r["place"] == "" and r["num"]:
                addr = "посёлок Зелёная Роща, " + r["num"]
            if r["way"] == "738456821":
                addr += " (номер — по панораме)"
            p = r["passport"]
            pas = "—"
            if p:
                pas = "%s: %s г., %d эт." % (
                    p["house"].translate(str.maketrans("AB", "АВ")),
                    p["year_built"] or "?", int(p["floors"] or 0))
                if p["rooms"]:
                    pas += ", %d кв." % int(p["rooms"])
            f.write("| %s | %s | %s | %s | %s |\n" % (
                r["way"], addr, r["type"], r["levels"] or "—", pas))
        f.write("\nВысоты в модели: этажность паспорта × 3 м (дом 5 — 3 этажа, "
                "9 м); без паспорта — `building:levels` OSM или 2 этажа по "
                "умолчанию.\n")
    print("rows", len(rows), "with number", sum(1 for r in rows if r["num"]))


if __name__ == "__main__":
    main()
