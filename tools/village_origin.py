# -*- coding: utf-8 -*-
"""Центр OSM-контура place=village в координатах новой рамки."""
import math
import xml.etree.ElementTree as ET

R = 6378137.0
MIN_LAT, MIN_LON = 57.546781, 38.328535
MAX_LAT, MAX_LON = 57.557589, 38.342019
CLAT, CLON = (MIN_LAT + MAX_LAT) / 2, (MIN_LON + MAX_LON) / 2
SCALE = math.cos(math.radians(CLAT))


def mercator(lat, lon):
    return R * math.radians(lon), R * math.log(math.tan(math.radians(lat) * 0.5 + math.pi / 4))


OX, OY = mercator(CLAT, CLON)


def project(lat, lon):
    x, y = mercator(lat, lon)
    return (x - OX) * SCALE, (y - OY) * SCALE


def main():
    tree = ET.parse('data/area.osm')
    nodes, ways, rels = {}, {}, {}
    for el in tree.getroot():
        if el.tag == 'node':
            nodes[el.get('id')] = (float(el.get('lat')), float(el.get('lon')))
        elif el.tag == 'way':
            ways[el.get('id')] = (el.findall('nd'), {t.get('k'): t.get('v') for t in el.findall('tag')})
        elif el.tag == 'relation':
            rels[el.get('id')] = ({t.get('k'): t.get('v') for t in el.findall('tag')}, el.findall('member'))

    found = []
    for wid, (nds, tags) in ways.items():
        if tags.get('place') == 'village':
            pts = [project(*nodes[n.get('ref')]) for n in nds]
            found.append(('way', wid, tags.get('name'), pts))
    for rid, (tags, members) in rels.items():
        if tags.get('place') == 'village':
            pts = []
            for m in members:
                if m.get('type') == 'way' and m.get('role') != 'inner':
                    w = ways.get(m.get('ref'))
                    if w:
                        pts += [project(*nodes[n.get('ref')]) for n in w[0]]
            found.append(('relation', rid, tags.get('name'), pts))

    for kind, oid, name, pts in found:
        cx = sum(p[0] for p in pts) / len(pts)
        cy = sum(p[1] for p in pts) / len(pts)
        print('%s %s name=%s pts=%d center scene=(%.2f, %.2f) z=%.2f' % (kind, oid, name, len(pts), cx, cy, -cy))
        print('  bounds x %.1f..%.1f y %.1f..%.1f' % (min(p[0] for p in pts), max(p[0] for p in pts), min(p[1] for p in pts), max(p[1] for p in pts)))

    # Узлы place=village
    for nid, (lat, lon) in nodes.items():
        pass
    tree2 = tree.getroot()
    for el in tree2.findall('node'):
        tags = {t.get('k'): t.get('v') for t in el.findall('tag')}
        if tags.get('place') == 'village':
            x, y = project(float(el.get('lat')), float(el.get('lon')))
            print('node place=village id=%s name=%s scene=(%.2f,%.2f) z=%.2f' % (el.get('id'), tags.get('name'), x, y, -y))


if __name__ == '__main__':
    main()
