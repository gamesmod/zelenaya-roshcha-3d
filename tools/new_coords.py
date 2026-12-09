# -*- coding: utf-8 -*-
"""Пересчёт OSM-объектов в координаты сцены новой рамки (Web Mercator x cos(lat))."""
import math
import xml.etree.ElementTree as ET

R = 6378137.0


def mercator(lat, lon):
    x = R * math.radians(lon)
    y = R * math.log(math.tan(math.radians(lat) * 0.5 + math.pi / 4))
    return x, y


def main():
    min_lat, min_lon = 57.553974, 38.333319
    max_lat, max_lon = 57.557513, 38.342019
    clat = (min_lat + max_lat) / 2
    clon = (min_lon + max_lon) / 2
    scale = math.cos(math.radians(clat))
    ox, oy = mercator(clat, clon)

    def project(lat, lon):
        x, y = mercator(lat, lon)
        return (x - ox) * scale, (y - oy) * scale

    nodes = {}
    ways = {}
    rels = {}
    tree = ET.parse('data/area.osm')
    for el in tree.getroot():
        if el.tag == 'node':
            nodes[el.get('id')] = (float(el.get('lat')), float(el.get('lon')))
        elif el.tag == 'way':
            ways[el.get('id')] = (el.findall('nd'), {t.get('k'): t.get('v') for t in el.findall('tag')})
        elif el.tag == 'relation':
            rels[el.get('id')] = ({t.get('k'): t.get('v') for t in el.findall('tag')}, el.findall('member'))

    print('street 108120483:')
    for nd in ways['108120483'][0]:
        lat, lon = nodes[nd.get('ref')]
        x, y = project(lat, lon)
        print('  osm=(%.1f,%.1f) scene=(%.1f,%.1f) z=%.1f' % (lon, lat, x, y, -y))

    print('house 738456821:')
    nds = ways['738456821'][0]
    pts = [project(*nodes[n.get('ref')]) for n in nds]
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    print('  center scene=(%.1f,%.1f) z=%.1f, n=%d' % (cx, cy, -cy, len(pts)))

    # Место посёлка (place=village) — узел 15215439?
    for nid, (lat, lon) in nodes.items():
        pass
    print('village center bbox = (0,0)')


if __name__ == '__main__':
    main()
