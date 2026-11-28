class_name OSMReader
extends RefCounted

## Потоковый парсер OSM XML: одна строка за раз, без XML DOM.
## Геометрия хранится в WGS84; в локальные метры её переводит WorldConfig.project().

var nodes: Dictionary = {}       # id -> {lat, lon, tags}
var ways: Dictionary = {}        # id -> {nodes: Array[int], tags: Dictionary}
var relations: Dictionary = {}   # id -> {members: Array[Dictionary], tags: Dictionary}
var bounds := Rect2()
var stats := {"nodes": 0, "ways": 0, "relations": 0, "buildings": 0, "highways": 0}
var errors: Array[String] = []

var _re_attrs := RegEx.create_from_string('([A-Za-z_:][A-Za-z0-9_:.-]*)="([^"]*)"')

var _cur_type := ""
var _cur_id := 0
var _cur_lat := 0.0
var _cur_lon := 0.0
var _cur_tags: Dictionary = {}
var _cur_refs: Array = []
var _cur_members: Array = []

func parse_file(path: String) -> bool:
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        errors.append("Не удалось открыть %s" % path)
        return false
    var line_no := 0
    while not f.eof_reached():
        var raw := f.get_line()
        line_no += 1
        var line := raw.strip_edges()
        if line == "":
            continue
        if line.begins_with("<node "):
            _flush_current()
            var a := _attrs(line)
            _cur_type = "node"
            _cur_id = int(a.get("id", "0"))
            _cur_lat = float(a.get("lat", "0"))
            _cur_lon = float(a.get("lon", "0"))
            _cur_tags = {}
            if line.ends_with("/>"):
                _flush_node()
        elif line.begins_with("<way "):
            _flush_current()
            var a := _attrs(line)
            _cur_type = "way"
            _cur_id = int(a.get("id", "0"))
            _cur_refs = []
            _cur_tags = {}
        elif line.begins_with("<relation "):
            _flush_current()
            var a := _attrs(line)
            _cur_type = "relation"
            _cur_id = int(a.get("id", "0"))
            _cur_members = []
            _cur_tags = {}
        elif line.begins_with("<nd "):
            var a := _attrs(line)
            if a.has("ref"):
                _cur_refs.append(int(a["ref"]))
        elif line.begins_with("<member "):
            var a := _attrs(line)
            _cur_members.append({
                "type": str(a.get("type", "")),
                "ref": int(a.get("ref", "0")),
                "role": str(a.get("role", ""))
            })
        elif line.begins_with("<tag "):
            var a := _attrs(line)
            if a.has("k"):
                _cur_tags[str(a["k"])] = _xml_unescape(str(a.get("v", "")))
        elif line.begins_with("<bounds "):
            var a := _attrs(line)
            var minlat := float(a.get("minlat", "0"))
            var minlon := float(a.get("minlon", "0"))
            var maxlat := float(a.get("maxlat", "0"))
            var maxlon := float(a.get("maxlon", "0"))
            bounds = Rect2(minlon, minlat, maxlon - minlon, maxlat - minlat)
        elif line.begins_with("</node>"):
            _flush_node()
        elif line.begins_with("</way>"):
            _flush_way()
        elif line.begins_with("</relation>"):
            _flush_relation()
    _flush_current()
    f.close()
    _recount()
    if nodes.is_empty():
        errors.append("В файле нет узлов: %s" % path)
        return false
    return true

func _flush_current() -> void:
    if _cur_type == "node":
        _flush_node()
    elif _cur_type == "way":
        _flush_way()
    elif _cur_type == "relation":
        _flush_relation()

func _flush_node() -> void:
    if _cur_type != "node" or _cur_id == 0:
        return
    nodes[_cur_id] = {"lat": _cur_lat, "lon": _cur_lon, "tags": _cur_tags.duplicate(true)}
    stats.nodes += 1
    _cur_type = ""
    _cur_id = 0
    _cur_tags = {}

func _flush_way() -> void:
    if _cur_type != "way" or _cur_id == 0:
        return
    ways[_cur_id] = {"nodes": _cur_refs.duplicate(), "tags": _cur_tags.duplicate(true)}
    stats.ways += 1
    _cur_type = ""
    _cur_id = 0
    _cur_refs = []
    _cur_tags = {}

func _flush_relation() -> void:
    if _cur_type != "relation" or _cur_id == 0:
        return
    relations[_cur_id] = {"members": _cur_members.duplicate(true), "tags": _cur_tags.duplicate(true)}
    stats.relations += 1
    _cur_type = ""
    _cur_id = 0
    _cur_members = []
    _cur_tags = {}

func _recount() -> void:
    stats.buildings = 0
    stats.highways = 0
    for id in ways:
        var t: Dictionary = ways[id]["tags"]
        if t.has("building") or t.has("building:part"):
            stats.buildings += 1
        if t.has("highway"):
            stats.highways += 1

func _attrs(line: String) -> Dictionary:
    var out := {}
    for m in _re_attrs.search_all(line):
        out[m.get_string(1)] = m.get_string(2)
    return out

static func _xml_unescape(s: String) -> String:
    return s.replace("&amp;", "&").replace("&quot;", "\"").replace("&apos;", "'").replace("&lt;", "<").replace("&gt;", ">")

func node_latlon(id: int) -> Vector2:
    if not nodes.has(id):
        return Vector2.ZERO
    var n: Dictionary = nodes[id]
    return Vector2(float(n["lat"]), float(n["lon"]))

func node_tags(id: int) -> Dictionary:
    if not nodes.has(id):
        return {}
    return nodes[id]["tags"]

func way_latlon(id: int) -> PackedVector2Array:
    var out := PackedVector2Array()
    if not ways.has(id):
        return out
    for ref in ways[id]["nodes"]:
        if nodes.has(ref):
            out.append(node_latlon(ref))
    return out

func way_local(id: int) -> PackedVector2Array:
    var out := PackedVector2Array()
    if not ways.has(id):
        return out
    for ref in ways[id]["nodes"]:
        if nodes.has(ref):
            var ll := node_latlon(ref)
            out.append(WorldConfig.project(ll.x, ll.y))
    return out

func way_tags(id: int) -> Dictionary:
    if not ways.has(id):
        return {}
    return ways[id]["tags"]

func way_is_closed(id: int) -> bool:
    if not ways.has(id):
        return false
    var refs: Array = ways[id]["nodes"]
    return refs.size() >= 4 and refs[0] == refs[refs.size() - 1]

func relation_tags(id: int) -> Dictionary:
    if not relations.has(id):
        return {}
    return relations[id]["tags"]

func relation_members(id: int) -> Array:
    if not relations.has(id):
        return []
    return relations[id]["members"]

## Собирает кольца из набора путей, соединяя совпадающие концы.
## Возвращает локальные (Web Mercator, метры от центра) кольца.
func _rings_from_ways(way_ids: Array, local: bool) -> Array:
    var remaining: Array = way_ids.duplicate()
    var rings: Array = []
    while not remaining.is_empty():
        var first_id: int = remaining.pop_front()
        var ring: Array = _way_points(first_id, local)
        if ring.is_empty():
            continue
        while ring.size() > 1 and ring[0] != ring[ring.size() - 1]:
            var joined := false
            for i in range(remaining.size()):
                var wid: int = remaining[i]
                var pts: Array = _way_points(wid, local)
                if pts.is_empty():
                    continue
                if pts[0] == ring[ring.size() - 1]:
                    ring.append_array(pts.slice(1))
                    remaining.remove_at(i)
                    joined = true
                    break
                if pts[pts.size() - 1] == ring[ring.size() - 1]:
                    pts.reverse()
                    ring.append_array(pts.slice(1))
                    remaining.remove_at(i)
                    joined = true
                    break
                if pts[pts.size() - 1] == ring[0]:
                    ring = pts.slice(0, pts.size() - 1) + ring
                    remaining.remove_at(i)
                    joined = true
                    break
                if pts[0] == ring[0]:
                    pts.reverse()
                    ring = pts.slice(0, pts.size() - 1) + ring
                    remaining.remove_at(i)
                    joined = true
                    break
            if not joined:
                break
        if ring.size() >= 3:
            if ring[0] != ring[ring.size() - 1]:
                ring.append(ring[0])
            rings.append(PackedVector2Array(ring))
    return rings

func _way_points(id: int, local: bool) -> Array:
    var out: Array = []
    if not ways.has(id):
        return out
    for ref in ways[id]["nodes"]:
        if not nodes.has(ref):
            continue
        var ll := node_latlon(ref)
        out.append(WorldConfig.project(ll.x, ll.y) if local else ll)
    return out

## Возвращает {outer: Array[PackedVector2Array], inner: Array[PackedVector2Array]}
func relation_polygons_local(id: int) -> Dictionary:
    var outer_ids: Array = []
    var inner_ids: Array = []
    for m in relation_members(id):
        if str(m.get("type", "")) != "way":
            continue
        if str(m.get("role", "")) == "inner":
            inner_ids.append(int(m["ref"]))
        else:
            outer_ids.append(int(m["ref"]))
    return {
        "outer": _rings_from_ways(outer_ids, true),
        "inner": _rings_from_ways(inner_ids, true)
    }

func relation_polygons_latlon(id: int) -> Dictionary:
    var outer_ids: Array = []
    var inner_ids: Array = []
    for m in relation_members(id):
        if str(m.get("type", "")) != "way":
            continue
        if str(m.get("role", "")) == "inner":
            inner_ids.append(int(m["ref"]))
        else:
            outer_ids.append(int(m["ref"]))
    return {
        "outer": _rings_from_ways(outer_ids, false),
        "inner": _rings_from_ways(inner_ids, false)
    }
