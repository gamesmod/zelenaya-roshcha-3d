## Единственный источник bbox/полигона мира. Числа AABB живут в [world] project.godot;
## точная граница — Polygon из data/world_boundary.geojson (река ∩ панорамы).
extends Node

const PROJ_ERROR := "WorldConfig: ключ [world]/%s отсутствует в project.godot. Шаг 0 должен был его создать; числа не выдумывать."
const BOUNDARY_PATH := "res://data/world_boundary.geojson"

var valid := false
var min_lat := 0.0
var min_lon := 0.0
var max_lat := 0.0
var max_lon := 0.0
var center_lat := 0.0
var center_lon := 0.0
var padding_m := 0.0
var origin_mercator := Vector2.ZERO  # Web Mercator в метрах от (0,0) глобуса
var extent_m := Vector2.ZERO         # AABB рамки: x = восток-запад, y = север-юг, метры
var project_scale := 1.0             # cos(center_lat): Меркатор -> наземные метры
## Игровая граница в локальных метрах (x восток, y север). Пусто = только AABB.
var boundary_local: PackedVector2Array = PackedVector2Array()
var has_boundary := false

func _ready() -> void:
    valid = _load_bbox()
    if not valid:
        push_error(PROJ_ERROR % "min_lat")
        return
    extent_m = Vector2(
        (max_lon - min_lon) * _meters_per_deg_lon(center_lat),
        (max_lat - min_lat) * _meters_per_deg_lat()
    )
    project_scale = cos(deg_to_rad(center_lat))
    _load_boundary_polygon()
    print("WorldConfig: bbox %.6f,%.6f,%.6f,%.6f | %.0f x %.0f м | origin %s" % [
        min_lat, min_lon, max_lat, max_lon, extent_m.x, extent_m.y,
        "web_mercator" if origin_mode_ok() else "НЕ web_mercator"
    ])
    if has_boundary:
        print("WorldConfig: boundary polygon %d вершин (point-in-polygon)" % boundary_local.size())
    print("WorldConfig: project_scale=%.6f (Меркатор x cos(широты) = наземные метры)" % project_scale)

func _load_bbox() -> bool:
    var get_s: Callable = func(key: String) -> Variant: return ProjectSettings.get_setting("world/bbox/" + key)
    var keys := ["min_lat", "min_lon", "max_lat", "max_lon", "center_lat", "center_lon", "padding_m"]
    for k in keys:
        if not ProjectSettings.has_setting("world/bbox/" + k):
            push_error(PROJ_ERROR % k)
            return false
    min_lat = get_s.call("min_lat") as float
    min_lon = get_s.call("min_lon") as float
    max_lat = get_s.call("max_lat") as float
    max_lon = get_s.call("max_lon") as float
    center_lat = get_s.call("center_lat") as float
    center_lon = get_s.call("center_lon") as float
    padding_m = get_s.call("padding_m") as float
    if not origin_mode_ok():
        return false
    var c_lat := (min_lat + max_lat) * 0.5
    var c_lon := (min_lon + max_lon) * 0.5
    if absf(c_lat - center_lat) > 1e-6 or absf(c_lon - center_lon) > 1e-6:
        push_warning("WorldConfig: center_* не среднее min/max; пересчитано. Править center_* в project.godot, не здесь.")
        center_lat = c_lat
        center_lon = c_lon
    origin_mercator = latlon_to_mercator(center_lat, center_lon)
    return true

func _load_boundary_polygon() -> void:
    has_boundary = false
    boundary_local = PackedVector2Array()
    var path := str(ProjectSettings.get_setting("world/boundary/geojson", BOUNDARY_PATH))
    if path.is_empty():
        path = BOUNDARY_PATH
    if not FileAccess.file_exists(path):
        push_warning("WorldConfig: нет %s — _in_frame по AABB" % path)
        return
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        push_warning("WorldConfig: не открыть %s" % path)
        return
    var data = JSON.parse_string(f.get_as_text())
    if typeof(data) != TYPE_DICTIONARY:
        push_warning("WorldConfig: битый GeoJSON границы")
        return
    var ring: Array = _extract_boundary_ring(data)
    if ring.size() < 3:
        push_warning("WorldConfig: в GeoJSON нет полигона world_boundary")
        return
    var local := PackedVector2Array()
    for pt in ring:
        if typeof(pt) != TYPE_ARRAY or pt.size() < 2:
            continue
        var lon := float(pt[0])
        var lat := float(pt[1])
        local.append(project(lat, lon))
    # Geometry2D: без дублирующей замыкающей точки
    while local.size() > 1 and local[0].is_equal_approx(local[local.size() - 1]):
        local.remove_at(local.size() - 1)
    if local.size() < 3:
        return
    boundary_local = local
    has_boundary = true

func _extract_boundary_ring(data: Dictionary) -> Array:
    var features: Array = data.get("features", [])
    for feat in features:
        if typeof(feat) != TYPE_DICTIONARY:
            continue
        var props: Dictionary = feat.get("properties", {})
        var layer := str(props.get("layer", ""))
        var geom: Dictionary = feat.get("geometry", {})
        if geom.get("type", "") != "Polygon":
            continue
        if layer != "" and layer != "world_boundary":
            continue
        var coords: Array = geom.get("coordinates", [])
        if coords.is_empty():
            continue
        return coords[0]
    # fallback: первый Polygon
    for feat in features:
        if typeof(feat) != TYPE_DICTIONARY:
            continue
        var geom: Dictionary = feat.get("geometry", {})
        if geom.get("type", "") == "Polygon":
            var coords2: Array = geom.get("coordinates", [])
            if not coords2.is_empty():
                return coords2[0]
    return []

func origin_mode_ok() -> bool:
    var mode: String = str(ProjectSettings.get_setting("world/origin/mode", ""))
    if mode != "web_mercator":
        push_error("WorldConfig: world/origin/mode='%s' не поддерживается, только web_mercator." % mode)
        return false
    return true

const _R := 6378137.0

static func latlon_to_mercator(lat: float, lon: float) -> Vector2:
    var x := _R * deg_to_rad(lon)
    var y := _R * log(tan(deg_to_rad(lat) * 0.5 + PI * 0.25))
    return Vector2(x, y)

static func unproject(local: Vector2) -> Vector2:
    var lon := rad_to_deg(local.x / _R)
    var lat := rad_to_deg(atan(sinh(local.y / _R)))
    return Vector2(lat, lon)

func project(lat: float, lon: float) -> Vector2:
    if not valid:
        return Vector2.ZERO
    return (latlon_to_mercator(lat, lon) - origin_mercator) * project_scale

## Точка в локальных метрах внутри игровой границы (полигон или AABB).
func contains_local(p: Vector2) -> bool:
    if not valid:
        return false
    if has_boundary and boundary_local.size() >= 3:
        return Geometry2D.is_point_in_polygon(p, boundary_local)
    return absf(p.x) <= extent_m.x * 0.5 and absf(p.y) <= extent_m.y * 0.5

func contains_latlon(lat: float, lon: float) -> bool:
    return contains_local(project(lat, lon))

## Центр OSM-контура place=village (way 15215439) — начало «координат посёлка».
const VILLAGE_ORIGIN_LAT := 57.5558662
const VILLAGE_ORIGIN_LON := 38.3362852

func village_point(p: Vector2) -> Vector3:
    var o := project(VILLAGE_ORIGIN_LAT, VILLAGE_ORIGIN_LON)
    return Vector3(p.x + o.x, 0.0, -p.y - o.y)

static func deg_to_rad(v: float) -> float: return v * PI / 180.0
static func rad_to_deg(v: float) -> float: return v * 180.0 / PI

func _meters_per_deg_lat() -> float: return 2.0 * PI * _R / 360.0
func _meters_per_deg_lon(lat: float) -> float: return _meters_per_deg_lat() * cos(deg_to_rad(lat))
