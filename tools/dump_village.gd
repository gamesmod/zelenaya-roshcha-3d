extends Node
## Диагностика: выгружает здания, маркеры и дороги посёлка в текстовом виде.
## Запуск: godot --headless --path . tools/dump_village.tscn

func _ready() -> void:
    var center := WorldConfig.project(57.5566903, 38.3360887)
    print("VILLAGE_CENTER world=(%.1f, %.1f) -> scene=(%.1f, %.1f)" % [center.x, center.y, center.x, -center.y])
    print("EXTENT %.0f x %.0f" % [WorldConfig.extent_m.x, WorldConfig.extent_m.y])
    var reader := OSMReader.new()
    if not reader.parse_file("res://data/area.osm"):
        print("ERROR: " + "; ".join(reader.errors))
        get_tree().quit(1)
        return
    var poly := PackedVector2Array()
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if str(tags.get("place", "")) == "village":
            poly = reader.way_local(id)
            break
    var mn := Vector2(1e9, 1e9)
    var mx := Vector2(-1e9, -1e9)
    for p in poly:
        mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
        mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
    print("VILLAGE_POLY points=%d bounds=(%.1f, %.1f)-(%.1f, %.1f) center=(%.1f, %.1f)" % [poly.size(), mn.x, mn.y, mx.x, mx.y, (mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5])
    var rows: Array = []
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if not (tags.has("building") or tags.has("building:part")):
            continue
        if not reader.way_is_closed(id):
            continue
        var pts := reader.way_local(id)
        if pts.size() < 4:
            continue
        var c := Vector2.ZERO
        for p in pts:
            c += p
        c /= float(pts.size())
        var d := c.distance_to(center)
        var addr := "%s %s" % [str(tags.get("addr:street", tags.get("addr:place", ""))), str(tags.get("addr:housenumber", ""))]
        rows.append({"id": id, "c": c, "d": d, "addr": addr.strip_edges(), "h": float(tags.get("height", "0").to_float()), "type": str(tags.get("building", "")), "levels": str(tags.get("building:levels", ""))})
    rows.sort_custom(func(a, b): return a.d < b.d)
    print("BUILDINGS total=%d" % rows.size())
    var near := 0
    for r in rows:
        if r.d > 700.0:
            continue
        near += 1
        print("B id=%d d=%.0f c=(%.1f, %.1f) h=%.1f lvl=%s type=%s addr=%s" % [r.id, r.d, r.c.x, r.c.y, r.h, r.levels, r.type, r.addr])
    print("BUILDINGS within 700m = %d" % near)
    for id in reader.nodes:
        var tags := reader.node_tags(id)
        if not (tags.has("amenity") or tags.has("shop")):
            continue
        var ll := reader.node_latlon(id)
        var p := WorldConfig.project(ll.x, ll.y)
        if p.distance_to(center) > 800.0:
            continue
        print("M d=%.0f p=(%.1f, %.1f) %s" % [p.distance_to(center), p.x, p.y, str(tags)])
    var road_count := 0
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if not tags.has("highway"):
            continue
        var pts := reader.way_local(id)
        var best := 1e9
        for p in pts:
            best = minf(best, p.distance_to(center))
        if best > 500.0:
            continue
        road_count += 1
        var line := ""
        for i in range(mini(pts.size(), 12)):
            line += "(%.0f,%.0f) " % [pts[i].x, pts[i].y]
        print("R id=%d hw=%s name=%s pts=%d near=%s" % [id, str(tags.get("highway", "")), str(tags.get("name", "")), pts.size(), line])
    print("ROADS near = %d" % road_count)
    # Полигоны, покрывающие точку старта (0, 60).
    var probe := Vector2(0, 60)
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if not reader.way_is_closed(id):
            continue
        var pts := reader.way_local(id)
        if pts.size() < 4:
            continue
        if not Geometry2D.is_point_in_polygon(probe, pts):
            continue
        print("COVER id=%d tags=%s" % [id, str(tags)])
    # Вода и зоны с bbox, накрывающим старт.
    for id in reader.ways:
        var tags := reader.way_tags(id)
        var natural := str(tags.get("natural", ""))
        var landuse := str(tags.get("landuse", ""))
        var waterway := str(tags.get("waterway", ""))
        if not (natural in ["water", "wetland"] or landuse in ["reservoir", "basin", "residential", "farmland", "meadow"] or waterway != "" or tags.has("leisure")):
            continue
        var pts := reader.way_local(id)
        if pts.size() < 3:
            continue
        var wmn := pts[0]
        var wmx := pts[0]
        for p in pts:
            wmn = Vector2(minf(wmn.x, p.x), minf(wmn.y, p.y))
            wmx = Vector2(maxf(wmx.x, p.x), maxf(wmx.y, p.y))
        if probe.x >= wmn.x - 20.0 and probe.x <= wmx.x + 20.0 and probe.y >= wmn.y - 20.0 and probe.y <= wmx.y + 20.0:
            print("NEAR id=%d tags=%s bbox=(%.0f,%.0f)-(%.0f,%.0f)" % [id, str(tags), wmn.x, wmn.y, wmx.x, wmx.y])
    get_tree().quit(0)
