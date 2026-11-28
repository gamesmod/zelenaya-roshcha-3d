## Единственный источник bbox во всём проекте. ЧЕТЫРЕ числа живут только в
## [world] project.godot (Шаг 0 правит их там и нигде больше). Скрипты читают
## этот класс, а не свои константы. Дублирование bbox где-либо ещё — дефект.
extends Node

const PROJ_ERROR := "WorldConfig: ключ [world]/%s отсутствует в project.godot. Шаг 0 должен был его создать; числа не выдумывать."

var valid := false
var min_lat := 0.0
var min_lon := 0.0
var max_lat := 0.0
var max_lon := 0.0
var center_lat := 0.0
var center_lon := 0.0
var padding_m := 0.0
var origin_mercator := Vector2.ZERO  # Web Mercator в метрах от (0,0) глобуса
var extent_m := Vector2.ZERO         # размер рамки: x = восток-запад, y = север-юг, метры
var project_scale := 1.0             # cos(center_lat): Меркатор -> наземные метры

func _ready() -> void:
    valid = _load_bbox()
    if not valid:
        push_error(PROJ_ERROR % "min_lat")  # первого ключа достаточно, остальные проверяются ниже
        return
    # Самопроверка на старте: печатает протяжённость рамки в метрах — это число
    # идёт в docs/bbox.md колонку "extent_m" на Шаге 0 и должно совпасть с
    # расчётом scripts/fetch_tiles.py (та же формула, констант руками нет) в 0.5 м.
    extent_m = Vector2(
        (max_lon - min_lon) * _meters_per_deg_lon(center_lat),
        (max_lat - min_lat) * _meters_per_deg_lat()
    )
    project_scale = cos(deg_to_rad(center_lat))
    print("WorldConfig: bbox %.6f,%.6f,%.6f,%.6f | %.0f x %.0f м | origin %s" % [
        min_lat, min_lon, max_lat, max_lon, extent_m.x, extent_m.y,
        "web_mercator" if origin_mode_ok() else "НЕ web_mercator"
    ])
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
    # center_* должны быть средним min/max; если Шаг 0 записал руками иначе —
    # считаем среднее сами и печатаем предупреждение, не доверяем числу.
    var c_lat := (min_lat + max_lat) * 0.5
    var c_lon := (min_lon + max_lon) * 0.5
    if absf(c_lat - center_lat) > 1e-6 or absf(c_lon - center_lon) > 1e-6:
        push_warning("WorldConfig: center_* не среднее min/max; пересчитано. Править center_* в project.godot, не здесь.")
        center_lat = c_lat
        center_lon = c_lon
    origin_mercator = latlon_to_mercator(center_lat, center_lon)
    return true

func origin_mode_ok() -> bool:
    var mode: String = str(ProjectSettings.get_setting("world/origin/mode", ""))
    if mode != "web_mercator":
        push_error("WorldConfig: world/origin/mode='%s' не поддерживается, только web_mercator." % mode)
        return false
    return true

## Проекция — закрытая формула без ручных констант (111368.8 и т.п. запрещены:
## fetch_tiles.py реализует ту же формулу, расхождение на Шаге 0 — дефект).
const _R := 6378137.0

static func latlon_to_mercator(lat: float, lon: float) -> Vector2:
    var x := _R * deg_to_rad(lon)
    var y := _R * log(tan(deg_to_rad(lat) * 0.5 + PI * 0.25))
    return Vector2(x, y)

static func unproject(local: Vector2) -> Vector2:
    var lon := rad_to_deg(local.x / _R)
    var lat := rad_to_deg(atan(sinh(local.y / _R)))
    return Vector2(lat, lon)

## Точка сцены в метрах от origin (центр рамки). Весь код работает только с этим.
func project(lat: float, lon: float) -> Vector2:
    if not valid:
        return Vector2.ZERO
    # Единый масштаб по осям: Меркатор сжимается на cos(широты), чтобы
    # локальные метры совпали с extent_m, шириной дорог и высотами зданий.
    return (latlon_to_mercator(lat, lon) - origin_mercator) * project_scale

## Центр OSM-контура place=village (way 15215439) — начало «координат посёлка».
## В этих координатах заданы точки спавна героя и метателей яиц; раньше центр
## контура совпадал с центром рамки, теперь рамка — границы Яндекса и сдвинута.
const VILLAGE_ORIGIN_LAT := 57.5558662
const VILLAGE_ORIGIN_LON := 38.3362852

## Точка в «координатах посёлка» (x — восток, y — север, метры) -> локальные
## координаты сцены (x — восток, y — высота 0, z — юг).
func village_point(p: Vector2) -> Vector3:
    var o := project(VILLAGE_ORIGIN_LAT, VILLAGE_ORIGIN_LON)
    return Vector3(p.x + o.x, 0.0, -p.y - o.y)

static func deg_to_rad(v: float) -> float: return v * PI / 180.0
static func rad_to_deg(v: float) -> float: return v * 180.0 / PI

## Метры на градус в центре рамки — только для диагностик и Шага 0, не для проекции.
func _meters_per_deg_lat() -> float: return 2.0 * PI * _R / 360.0
func _meters_per_deg_lon(lat: float) -> float: return _meters_per_deg_lat() * cos(deg_to_rad(lat))
