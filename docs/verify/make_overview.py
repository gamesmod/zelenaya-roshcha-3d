#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Быстрая 2D-карта OSM для проверки геометрии и подсчёта зданий."""
import math
import re
from collections import Counter
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MplPolygon
from matplotlib.lines import Line2D

ROOT = Path(__file__).resolve().parents[2]
nodes = {}
ways = {}
relations = {}
cur = None
refs = []
tags = {}
members = []
for line in (ROOT / "data/area.osm").read_text(encoding="utf-8").splitlines():
    s = line.strip()
    if s.startswith("<node "):
        a = dict(re.findall(r'([\w:]+)="([^"]*)"', s))
        nodes[int(a["id"])] = (float(a["lat"]), float(a["lon"]))
    elif s.startswith("<way "):
        cur = int(re.search(r'id="(\d+)"', s).group(1))
        refs, tags = [], {}
    elif s.startswith("<nd ") and cur is not None:
        refs.append(int(re.search(r'ref="(\d+)"', s).group(1)))
    elif s.startswith("<relation "):
        cur = int(re.search(r'id="(\d+)"', s).group(1))
        members, tags = [], {}
    elif s.startswith("<member ") and cur is not None:
        a = dict(re.findall(r'([\w:]+)="([^"]*)"', s))
        members.append((a.get("type"), int(a.get("ref", 0)), a.get("role", "")))
    elif s.startswith("<tag ") and cur is not None:
        k = re.search(r'k="([^"]*)"', s)
        v = re.search(r'v="([^"]*)"', s)
        if k and v:
            tags[k.group(1)] = v.group(1)
    elif s.startswith("</way>") and cur is not None:
        ways[cur] = {"refs": refs, "tags": tags}
        cur = None
    elif s.startswith("</relation>") and cur is not None:
        relations[cur] = {"members": members, "tags": tags}
        cur = None

lat0 = (57.543505 + 57.568227) / 2
lon0 = (38.311275 + 38.361295) / 2
K = 111320.0

def xy(lat, lon):
    return ((lon - lon0) * K * math.cos(math.radians(lat0)), (lat - lat0) * K)

def way_xy(wid):
    return [xy(*nodes[r]) for r in ways[wid]["refs"] if r in nodes]

def point_in(x, y, poly):
    c = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if ((yi > y) != (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi):
            c = not c
        j = i
    return c

def segdist(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    if dx == 0 and dy == 0:
        return math.hypot(p[0] - a[0], p[1] - a[1])
    t = max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)))
    return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy))

village = way_xy(15215439)
buildings = []
for wid, w in ways.items():
    t = w["tags"]
    if not ("building" in t or "building:part" in t):
        continue
    if len(w["refs"]) < 4 or w["refs"][0] != w["refs"][-1]:
        continue
    pts = way_xy(wid)[:-1]
    if len(pts) < 3:
        continue
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    d = min(segdist((cx, cy), village[i], village[i + 1]) for i in range(len(village) - 1))
    buildings.append({"id": wid, "pts": pts, "c": (cx, cy), "t": t, "d": d, "inside": point_in(cx, cy, village)})

near = [b for b in buildings if b["d"] <= 500]
inside = [b for b in buildings if b["inside"]]
types = Counter(b["t"].get("building", "yes") for b in buildings)
addr = Counter(b["t"].get("addr:place", "—") for b in buildings)
print("buildings_total", len(buildings))
print("inside_village_polygon", len(inside), "village_area_m2", abs(sum(village[i][0] * village[i + 1][1] - village[i + 1][0] * village[i][1] for i in range(len(village) - 1))) / 2)
print("within_500m_of_boundary", len(near))
print("types", types.most_common(12))
print("inside_types", Counter(b["t"].get("building", "yes") for b in inside).most_common(12))
print("near_types", Counter(b["t"].get("building", "yes") for b in near).most_common(12))
print("addr_place", addr.most_common(8))
print("with_housenumber", sum(1 for b in buildings if b["t"].get("addr:housenumber")))

fig, ax = plt.subplots(figsize=(12, 10), dpi=150)
ax.set_facecolor("#eef1e8")
# лес и вода
for wid, w in ways.items():
    t = w["tags"]
    if len(w["refs"]) >= 4 and w["refs"][0] == w["refs"][-1]:
        pts = way_xy(wid)
        if "natural" in t and t["natural"] in ("wood", "scrub", "wetland") and len(pts) >= 3:
            ax.add_patch(MplPolygon(pts, closed=True, facecolor="#9dbb8e", edgecolor="none", alpha=0.55, zorder=1))
        if ("natural" in t and t["natural"] == "water") or t.get("landuse") in ("reservoir", "basin"):
            ax.add_patch(MplPolygon(pts, closed=True, facecolor="#8fc3d6", edgecolor="#6aa5bb", lw=0.4, alpha=0.8, zorder=2))
# дороги
for wid, w in ways.items():
    if "highway" in w["tags"] and len(w["refs"]) >= 2:
        pts = way_xy(wid)
        if len(pts) >= 2:
            hw = w["tags"]["highway"]
            lw = 2.2 if hw in ("primary", "secondary", "tertiary") else 1.2 if hw in ("residential", "unclassified", "living_street") else 0.6
            ax.plot([p[0] for p in pts], [p[1] for p in pts], color="#6d6d6d", lw=lw, alpha=0.8, zorder=3, solid_capstyle="round")
# здания
for b in buildings:
    if b["d"] <= 500:
        fc = "#e3a24b" if b["t"].get("addr:housenumber") else "#b9b2a6"
        ec = "#8a5a22" if b["t"].get("addr:housenumber") else "#7d786f"
    else:
        fc = "#cfc9bd"
        ec = "#9a958b"
    ax.add_patch(MplPolygon(b["pts"], closed=True, facecolor=fc, edgecolor=ec, lw=0.25, zorder=4))
# граница посёлка
ax.add_patch(MplPolygon(village, closed=True, fill=False, edgecolor="#c23b2e", lw=2.0, zorder=6))
# рамка +1200 м
half_x = 2987.2 / 2
half_y = 2752.0 / 2
ax.add_patch(plt.Rectangle((-half_x, -half_y), 2 * half_x, 2 * half_y, fill=False, edgecolor="#2e5d45", lw=1.2, ls="--", zorder=7))
ax.set_xlim(-half_x - 60, half_x + 60)
ax.set_ylim(-half_y - 60, half_y + 60)
ax.set_aspect("equal")
ax.set_title("Зелёная Роща: OSM-геометрия (рамка +1200 м)", fontsize=15, color="#1f3a2c")
ax.text(0.01, 0.01, f"Зданий в рамке: {len(buildings)} · в 500 м от границы: {len(near)} · с номером: {sum(1 for b in buildings if b['t'].get('addr:housenumber'))} · гаражей: {types.get('garages', 0)}",
        transform=ax.transAxes, fontsize=9.5, color="#1f3a2c",
        bbox=dict(boxstyle="round,pad=0.4", facecolor="white", edgecolor="#b9c9b8", alpha=0.9))
ax.legend(handles=[
    Line2D([0], [0], color="#c23b2e", lw=2, label="граница place=village"),
    Line2D([0], [0], color="#2e5d45", lw=1.2, ls="--", label="рамка +1200 м"),
    MplPolygon([(0, 0)], closed=True, facecolor="#e3a24b", edgecolor="#8a5a22", label="здание с номером"),
    MplPolygon([(0, 0)], closed=True, facecolor="#b9b2a6", edgecolor="#7d786f", label="здание без номера"),
], loc="lower right", fontsize=8, framealpha=0.9)
ax.set_xlabel("восток, м")
ax.set_ylabel("север, м")
ax.grid(color="#c9d4c4", lw=0.3, alpha=0.5)
plt.tight_layout()
out = ROOT / "docs/verify/overview_osm.png"
plt.savefig(out, bbox_inches="tight", facecolor="#f7f8f2")
print("saved", out)
