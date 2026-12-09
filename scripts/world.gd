extends Node3D
## Сборка мира из data/area.osm: чанки 256 м, слои Ground/Roads/Buildings/
## Water/Forest/Green/Markers/Labels. Здания кликабельны через StaticBody3D
## на слое 2; LOD переключает детальные меши и боксы по расстоянию/зуму.

signal build_started
signal build_progress(step: String, done: int, total: int)
signal build_finished(stats: Dictionary)
signal build_failed(reason: String)
signal address_selected(info: Dictionary)
signal address_cleared

const CHUNK := 256.0
const GRID_CELLS := 16
const BUILDING_MASK := 2
const OSM_PATH := "res://data/area.osm"
const GROUND_DIR := "res://ground_cache"
const VILLAGE_LAT := 57.5566903
const VILLAGE_LON := 38.3360887
const WATER_LEVEL := -0.3

var camera_rig: Node3D = null
var reader: OSMReader = null
var nx := 0
var ny := 0
var origin := Vector2.ZERO
var chunks: Dictionary = {}
var layers: Dictionary = {}
var stats: Dictionary = {}
var _building := false
var _lod_timer := 0.0
var _missing_ground := 0
var use_ground_cache := true
var _markers: Array = []
var _marker_multi: MultiMeshInstance3D = null
var _group_multi: MultiMeshInstance3D = null
var _selection_box: MeshInstance3D = null
var _selection_label: Label3D = null
var _font: Font = null
var _font_bold: Font = null
var _fallback_tex: Texture2D = null
var _pano_tex: Texture2D = null
var _village_poly := PackedVector2Array()
var _passports := {}

var _facade_shader: Shader = preload("res://shaders/facade.gdshader")
var _roof_mat: StandardMaterial3D
var _box_mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _mark_mat: StandardMaterial3D
var _water_mat: StandardMaterial3D
var _bank_mat: StandardMaterial3D
var _green_mat: Material
var _forest_mat: Material
var _marker_mat: StandardMaterial3D
var _cross_mat: StandardMaterial3D

func _ready() -> void:
    _font = load("res://fonts/DejaVuSans.ttf")
    _font_bold = load("res://fonts/DejaVuSans-Bold.ttf")
    _create_materials()
    _create_layers()
    _create_selection()
    set_process(true)

func _create_materials() -> void:
    _roof_mat = StandardMaterial3D.new()
    _roof_mat.vertex_color_use_as_albedo = true
    _roof_mat.roughness = 0.92

    _box_mat = StandardMaterial3D.new()
    _box_mat.vertex_color_use_as_albedo = true
    _box_mat.roughness = 1.0

    _road_mat = StandardMaterial3D.new()
    _road_mat.vertex_color_use_as_albedo = true
    _road_mat.roughness = 0.95
    _road_mat.albedo_texture = _asphalt_texture()
    _road_mat.uv1_triplanar = true
    _road_mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
    _road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

    _mark_mat = StandardMaterial3D.new()
    _mark_mat.vertex_color_use_as_albedo = true
    _mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

    _water_mat = StandardMaterial3D.new()
    _water_mat.vertex_color_use_as_albedo = true
    _water_mat.albedo_color = Color(1, 1, 1, 0.88)
    _water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _water_mat.roughness = 0.12
    _water_mat.metallic = 0.15

    _bank_mat = StandardMaterial3D.new()
    _bank_mat.vertex_color_use_as_albedo = true
    _bank_mat.roughness = 1.0

    _green_mat = _overlay_material()
    _forest_mat = _overlay_material()

    _marker_mat = StandardMaterial3D.new()
    _marker_mat.vertex_color_use_as_albedo = true
    _marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _marker_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED

    _cross_mat = StandardMaterial3D.new()
    _cross_mat.vertex_color_use_as_albedo = true
    _cross_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _cross_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED

func _overlay_material() -> ShaderMaterial:
    # Полупрозрачные подложки кварталов и леса: вершинный ALPHA надёжно
    # смешивается с землёй (StandardMaterial3D игнорировал альфу вершин).
    var sh := Shader.new()
    sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;
void fragment() {
    ALBEDO = COLOR.rgb;
    ALPHA = COLOR.a;
    ROUGHNESS = 1.0;
}
"""
    var m := ShaderMaterial.new()
    m.shader = sh
    return m

func _asphalt_texture() -> Texture2D:
    var size := 128
    var img := Image.create(size, size, false, Image.FORMAT_RGB8)
    var rng := RandomNumberGenerator.new()
    rng.seed = 998877
    for y in range(size):
        for x in range(size):
            var v := 0.80 + (rng.randf() - 0.5) * 0.22
            if rng.randf() < 0.05:
                v -= 0.16
            elif rng.randf() < 0.02:
                v += 0.10
            v = clampf(v, 0.35, 1.0)
            img.set_pixel(x, y, Color(v, v, v))
    img.generate_mipmaps()
    return ImageTexture.create_from_image(img)

func _create_layers() -> void:
    for layer_name in ["Ground", "Roads", "Buildings", "Water", "Forest", "Green", "Markers", "Labels"]:
        var n := Node3D.new()
        n.name = layer_name
        add_child(n)
        layers[layer_name.to_lower()] = n

func _create_selection() -> void:
    _selection_box = MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3.ONE
    _selection_box.mesh = box
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.albedo_color = Color(1.0, 0.82, 0.18, 0.26)
    _selection_box.material_override = mat
    _selection_box.visible = false
    _selection_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_selection_box)

    _selection_label = Label3D.new()
    _selection_label.font = _font
    _selection_label.font_size = 30
    _selection_label.pixel_size = 0.05
    _selection_label.outline_size = 9
    _selection_label.modulate = Color(1.0, 0.95, 0.72)
    _selection_label.outline_modulate = Color(0.04, 0.08, 0.06)
    _selection_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    _selection_label.fixed_size = false
    _selection_label.no_depth_test = true
    _selection_label.visible = false
    add_child(_selection_label)

func _set_progress(step: String, done: int, total: int) -> void:
    build_progress.emit(step, done, maxi(total, 1))

func build() -> void:
    if _building:
        return
    _building = true
    build_started.emit()
    if not WorldConfig.valid:
        _building = false
        build_failed.emit("bbox не сконфигурирован: Шаг 0 не пройден")
        return
    await get_tree().process_frame
    var t0 := Time.get_ticks_msec()
    _set_progress("Чтение OSM…", 0, 1)
    reader = OSMReader.new()
    if not reader.parse_file(OSM_PATH):
        _building = false
        build_failed.emit("Не удалось прочитать data/area.osm: " + "; ".join(reader.errors))
        return
    print("World: OSM прочитан за %.2f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
    nx = ceili(WorldConfig.extent_m.x / CHUNK)
    ny = ceili(WorldConfig.extent_m.y / CHUNK)
    origin = Vector2(-nx * CHUNK, -ny * CHUNK) * 0.5
    _create_chunks()
    _set_progress("Здания…", 0, 1)
    _village_poly = _load_village_polygon()
    _load_passports()
    _collect_buildings()
    print("World: здания %d за %.2f s" % [int(stats.get("buildings", 0)), (Time.get_ticks_msec() - t0) / 1000.0])
    await get_tree().process_frame
    _set_progress("Дороги…", 0, 1)
    await _collect_roads()
    print("World: дороги %d за %.2f s" % [int(stats.get("roads", 0)), (Time.get_ticks_msec() - t0) / 1000.0])
    _set_progress("Вода…", 0, 1)
    _collect_water()
    print("World: вода %d за %.2f s" % [int(stats.get("water", 0)), (Time.get_ticks_msec() - t0) / 1000.0])
    await get_tree().process_frame
    _set_progress("Лес и зоны…", 0, 1)
    _collect_forest_green()
    print("World: лес %d, зоны %d за %.2f s" % [int(stats.get("forest", 0)), int(stats.get("green", 0)), (Time.get_ticks_msec() - t0) / 1000.0])
    _set_progress("Маркеры…", 0, 1)
    _collect_markers()
    print("World: маркеры %d за %.2f s" % [_markers.size(), (Time.get_ticks_msec() - t0) / 1000.0])
    await get_tree().process_frame
    await _build_chunks()
    print("World: чанки за %.2f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
    _build_markers()
    _build_labels()
    print("World: маркеры/подписи за %.2f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
    stats["nx"] = nx
    stats["ny"] = ny
    stats["chunks"] = nx * ny
    stats["missing_ground"] = _missing_ground
    stats["markers"] = _markers.size()
    print("World: готово | " + str(stats))
    _building = false
    build_finished.emit(stats)

func _create_chunks() -> void:
    for y in range(ny):
        for x in range(nx):
            var rect := Rect2(origin + Vector2(x, y) * CHUNK, Vector2(CHUNK, CHUNK))
            chunks[Vector2i(x, y)] = {
                "x": x, "y": y, "rect": rect,
                "center": origin + Vector2(x + 0.5, y + 0.5) * CHUNK,
                "buildings": [], "roads": [], "water": [], "forest": [], "green": []
            }

func _chunk_of(p: Vector2) -> Vector2i:
    var x := clampi(int(floor((p.x - origin.x) / CHUNK)), 0, nx - 1)
    var y := clampi(int(floor((p.y - origin.y) / CHUNK)), 0, ny - 1)
    return Vector2i(x, y)

## Рамка мира — прямоугольник [world] project.godot (границы Яндекса, см.
## docs/bbox.md). Объекты за рамкой не строим: подложка и чанки кончаются на
## границе, и здания Углича/соседних деревень висели бы в пустоте.
func _in_frame(p: Vector2) -> bool:
    return absf(p.x) <= WorldConfig.extent_m.x * 0.5 and absf(p.y) <= WorldConfig.extent_m.y * 0.5

func _chunks_for_rect(rect: Rect2) -> Array:
    var out: Array = []
    var x0 := clampi(int(floor((rect.position.x - origin.x) / CHUNK)), 0, nx - 1)
    var x1 := clampi(int(floor((rect.end.x - origin.x) / CHUNK)), 0, nx - 1)
    var y0 := clampi(int(floor((rect.position.y - origin.y) / CHUNK)), 0, ny - 1)
    var y1 := clampi(int(floor((rect.end.y - origin.y) / CHUNK)), 0, ny - 1)
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            out.append(Vector2i(x, y))
    return out

func _closed(poly: PackedVector2Array) -> PackedVector2Array:
    var p := poly.duplicate()
    while p.size() > 1 and p[0].is_equal_approx(p[p.size() - 1]):
        p.remove_at(p.size() - 1)
    if p.size() >= 3:
        p.append(p[0])
    return p

func _open(poly: PackedVector2Array) -> PackedVector2Array:
    var p := poly.duplicate()
    while p.size() > 1 and p[0].is_equal_approx(p[p.size() - 1]):
        p.remove_at(p.size() - 1)
    return p

func _simplify_ring(poly: PackedVector2Array, tolerance: float) -> PackedVector2Array:
    var p := _open(poly)
    var n := p.size()
    if n < 6:
        return _closed(poly)
    var keep := PackedByteArray()
    keep.resize(n)
    keep.fill(0)
    keep[0] = 1
    keep[n - 1] = 1
    var stack: Array = [[0, n - 1]]
    while not stack.is_empty():
        var seg: Array = stack.pop_back()
        var a: int = seg[0]
        var b: int = seg[1]
        if b <= a + 1:
            continue
        var pa := p[a]
        var pb := p[b]
        var ab := pb - pa
        var length := ab.length()
        var maxd := -1.0
        var idx := -1
        for i in range(a + 1, b):
            var d := p[i].distance_to(pa)
            if length > 1e-6:
                d = absf((p[i] - pa).cross(ab)) / length
            if d > maxd:
                maxd = d
                idx = i
        if maxd > tolerance and idx > 0:
            keep[idx] = 1
            stack.append([a, idx])
            stack.append([idx, b])
    var out := PackedVector2Array()
    for i in range(n):
        if keep[i] == 1:
            out.append(p[i])
    if out.size() < 3:
        return _closed(poly)
    out.append(out[0])
    return out

func _centroid(poly: PackedVector2Array) -> Vector2:
    var p := _open(poly)
    if p.is_empty():
        return Vector2.ZERO
    var sum := Vector2.ZERO
    for v in p:
        sum += v
    return sum / float(p.size())

func _points_rect(points: PackedVector2Array) -> Rect2:
    if points.is_empty():
        return Rect2()
    var mn := points[0]
    var mx := points[0]
    for p in points:
        mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
        mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
    return Rect2(mn, mx - mn)

func _clip_polygon(poly: PackedVector2Array, rect: Rect2) -> Array:
    var rp := PackedVector2Array([
        rect.position,
        Vector2(rect.end.x, rect.position.y),
        rect.end,
        Vector2(rect.position.x, rect.end.y),
        rect.position
    ])
    return Geometry2D.intersect_polygons(_closed(poly), rp)

func _clip_polygon_with_holes(outer: PackedVector2Array, holes: Array, rect: Rect2) -> Array:
    var parts: Array = _clip_polygon(outer, rect)
    for h in holes:
        var hc := _clip_polygon(h, rect)
        for hp in hc:
            var next: Array = []
            for part in parts:
                var clipped := Geometry2D.clip_polygons(part, hp)
                for c in clipped:
                    next.append(c)
            parts = next
    return parts

func _clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> Array:
    var t0 := 0.0
    var t1 := 1.0
    var dx := b.x - a.x
    var dy := b.y - a.y
    var p := [-dx, dx, -dy, dy]
    var q := [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y]
    for i in range(4):
        if absf(p[i]) < 1e-9:
            if q[i] < 0.0:
                return []
        else:
            var r: float = q[i] / p[i]
            if p[i] < 0.0:
                if r > t1:
                    return []
                if r > t0:
                    t0 = r
            else:
                if r < t0:
                    return []
                if r < t1:
                    t1 = r
    return [a + (b - a) * t0, a + (b - a) * t1]

func _clip_polyline(points: PackedVector2Array, rect: Rect2) -> Array:
    var out: Array = []
    var current := PackedVector2Array()
    for i in range(points.size() - 1):
        var seg := _clip_segment(points[i], points[i + 1], rect)
        if seg.is_empty():
            if current.size() >= 2:
                out.append(current)
            current = PackedVector2Array()
            continue
        var s: Vector2 = seg[0]
        var e: Vector2 = seg[1]
        if current.is_empty():
            current.append(s)
        elif not current[current.size() - 1].is_equal_approx(s):
            if current.size() >= 2:
                out.append(current)
            current = PackedVector2Array([s])
        current.append(e)
    if current.size() >= 2:
        out.append(current)
    return out

func _collect_buildings() -> void:
    var count := 0
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if not (tags.has("building") or tags.has("building:part")):
            continue
        if not reader.way_is_closed(id):
            continue
        var pts := reader.way_local(id)
        if pts.size() < 4:
            continue
        var poly := _closed(pts)
        var c := _centroid(poly)
        if not _in_frame(c):
            continue
        var key := _chunk_of(c)
        var info := TagTable.address_info(tags)
        # Здания внутри контура place=village без addr:place получают адрес
        # посёлка: «посёлок Зелёная Роща, 18А» вместо «Нет адреса в OSM».
        if _village_poly.size() >= 4 and Geometry2D.is_point_in_polygon(c, _village_poly):
            if str(info["place"]) == "" and str(info["street"]) == "" and str(info["housenumber"]) != "":
                info["place"] = "посёлок Зелёная Роща"
                info["has_address"] = true
        if id == 738456821 and not info.has_address:
            # Панорама Яндекс.Карт: кирпичный дом 5 с зелёной мансардой;
            # в OSM адрес у здания не проставлен.
            info["place"] = "посёлок Зелёная Роща"
            info["housenumber"] = "5"
            info["has_address"] = true
        var passport: Dictionary = _passports.get(_passport_key(str(info["housenumber"])), {})
        var b := {
            "id": id, "poly": poly, "holes": [],
            "height": TagTable.building_height(tags),
            "color": TagTable.building_color(tags),
            "info": info, "centroid": c
        }
        # Палитра посёлка: у большинства домов нет building:colour в OSM,
        # поэтому цвет стен и крыши выбирается детерминированно по id.
        if not tags.has("building:colour") and not tags.has("building:color"):
            b["color"] = _palette_color(id)
        # Цвет крыши из OSM (roof:colour), если панорамы его подтвердили.
        b["roof_color"] = TagTable.roof_color(tags, _roof_color(id))
        if not passport.is_empty():
            # Домовой паспорт ГИС ЖКХ точнее OSM: этажность и высота по факту.
            var floors := float(passport.get("floors", 0.0))
            # У домов 12, 15 и 19 ГИС ЖКХ включает цокольный этаж в общее
            # число этажей; высота считается по надземным (floors_above).
            var above := float(passport.get("floors_above", 0.0))
            if above >= 1.0:
                floors = above
            if floors >= 1.0:
                b["height"] = clampf(floors * TagTable.FLOOR_HEIGHT, 2.5, 40.0)
                info["levels"] = floors
                info["height"] = b["height"]
            info["passport"] = passport
        chunks[key]["buildings"].append(b)
        count += 1
    stats["buildings"] = count

func _passport_key(number: String) -> String:
    var s := number.to_upper()
    s = s.replace("ЛИТ.", "").replace("ЛИТЕР", "").replace(" ", "")
    return s

func _load_passports() -> void:
    _passports.clear()
    var path := "res://data/houses_passport.json"
    if not FileAccess.file_exists(path):
        return
    var data = JSON.parse_string(FileAccess.get_file_as_string(path))
    if typeof(data) != TYPE_ARRAY:
        return
    for row in data:
        if typeof(row) != TYPE_DICTIONARY:
            continue
        var key := _passport_key(str(row.get("house", "")))
        if key != "":
            _passports[key] = row
    stats["passports"] = _passports.size()

func get_passport_card(housenumber: String, building_id: int = 0, tags: Dictionary = {}) -> Dictionary:
    ## Карточка для UI: паспорт ГИС + поля OSM/панорам (крыша, материал, ссылки).
    var key := _passport_key(housenumber)
    var pp: Dictionary = _passports.get(key, {}).duplicate(true)
    var card := {
        "building_id": building_id,
        "housenumber": housenumber,
        "height": TagTable.building_height(tags) if not tags.is_empty() else 0.0,
        "roof_type": str(tags.get("roof:shape", "")),
        "material": str(tags.get("building:material", pp.get("walls", ""))),
        "facade_ref": "",
        "panorama_ref": "",
        "source": "ГИС ЖКХ / mkdbase.ru",
    }
    if not pp.is_empty():
        for k in pp.keys():
            card[k] = pp[k]
        if str(pp.get("walls", "")) != "" and str(card.get("material", "")) == "":
            card["material"] = str(pp["walls"])
        var floors := float(pp.get("floors_above", pp.get("floors", 0.0)))
        if floors >= 1.0:
            card["height"] = clampf(floors * TagTable.FLOOR_HEIGHT, 2.5, 40.0)
        if str(pp.get("url", "")) != "":
            card["source"] = "ГИС ЖКХ / mkdbase.ru"
    var obs := _observation_for(housenumber, building_id)
    if not obs.is_empty():
        var otags: Dictionary = obs.get("tags", {})
        if str(card.get("roof_type", "")) == "" and otags.has("roof:shape"):
            card["roof_type"] = str(otags["roof:shape"])
        if str(card.get("material", "")) == "" and otags.has("building:material"):
            card["material"] = str(otags["building:material"])
        elif otags.has("building:material") and str(card.get("material", "")) == str(pp.get("walls", "")):
            card["material"] = str(otags["building:material"])
        if otags.has("roof:material") and str(card.get("roof_type", "")) == "":
            card["roof_type"] = str(otags["roof:material"])
        if float(obs.get("height", 0.0)) > 0.0:
            card["height"] = float(obs["height"])
        var view := str(obs.get("view", ""))
        if view != "":
            card["panorama_ref"] = view
        if housenumber == "5" or str(obs.get("addr", "")) == "5":
            card["facade_ref"] = "res://data/pano/house5_facade.png"
        var note := str(obs.get("note", ""))
        if note.find("house5_facade") >= 0:
            card["facade_ref"] = "res://data/pano/house5_facade.png"
        card["source"] = str(obs.get("source", card.get("source", "")))
        if card["source"] == "" or card["source"] == "ГИС ЖКХ / mkdbase.ru":
            card["source"] = "ГИС ЖКХ + панорамы Яндекса"
    if building_id != 0:
        card["building_id"] = building_id
    return card

func _observation_for(housenumber: String, building_id: int) -> Dictionary:
    var path := "res://data/pano/building_observations.json"
    if not FileAccess.file_exists(path):
        return {}
    var data = JSON.parse_string(FileAccess.get_file_as_string(path))
    if typeof(data) != TYPE_DICTIONARY:
        return {}
    var rows = data.get("observations", [])
    if typeof(rows) != TYPE_ARRAY:
        return {}
    var source := str(data.get("source", ""))
    var want := _passport_key(housenumber)
    for row in rows:
        if typeof(row) != TYPE_DICTIONARY:
            continue
        var addr_key := _passport_key(str(row.get("addr", "")))
        var way_id := int(str(row.get("way", "0")))
        if (want != "" and addr_key == want) or (building_id != 0 and way_id == building_id):
            var out: Dictionary = row.duplicate(true)
            out["source"] = source
            return out
    return {}

func _load_village_polygon() -> PackedVector2Array:
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if str(tags.get("place", "")) == "village":
            var pts := reader.way_local(id)
            if pts.size() >= 4:
                return _closed(pts)
    return PackedVector2Array()

func _collect_roads() -> void:
    var count := 0
    var i := 0
    for id in reader.ways:
        i += 1
        if i % 120 == 0:
            await get_tree().process_frame
        var tags := reader.way_tags(id)
        if not tags.has("highway"):
            continue
        var pts := reader.way_local(id)
        if pts.size() < 2:
            continue
        var style := TagTable.road_style(tags)
        var width := TagTable.road_width(tags)
        var color := TagTable.road_color(style)
        var center := TagTable.road_has_centerline(tags)
        var dashed := style in ["footway", "path", "steps"]
        for key in _chunks_for_rect(_points_rect(pts)):
            var parts := _clip_polyline(pts, chunks[key]["rect"])
            for part in parts:
                if part.size() < 2:
                    continue
                chunks[key]["roads"].append({
                    "points": part, "width": width, "style": style,
                    "color": color, "centerline": center, "dashed": dashed
                })
                count += 1
    stats["roads"] = count

func _polyline_polygon(points: PackedVector2Array, width: float) -> PackedVector2Array:
    var left := PackedVector2Array()
    var right := PackedVector2Array()
    var n := points.size()
    for i in range(n):
        var dir: Vector2
        if i == 0:
            dir = points[1] - points[0]
        elif i == n - 1:
            dir = points[n - 1] - points[n - 2]
        else:
            dir = points[i + 1] - points[i - 1]
        if dir.length() < 1e-6:
            dir = Vector2.RIGHT
        var off := dir.normalized().orthogonal() * (width * 0.5)
        left.append(points[i] + off)
        right.append(points[i] - off)
    var poly := left
    for i in range(right.size() - 1, -1, -1):
        poly.append(right[i])
    if poly.size() >= 3:
        poly.append(poly[0])
    return poly

func _inside_water(p: Vector2, water: Array) -> bool:
    for w in water:
        if Geometry2D.is_point_in_polygon(p, w.outer):
            var in_hole := false
            for h in w.get("holes", []):
                if Geometry2D.is_point_in_polygon(p, h):
                    in_hole = true
                    break
            if not in_hole:
                return true
    return false

func _collect_water() -> void:
    var polys: Array = []
    var lines: Array = []
    for id in reader.ways:
        var tags := reader.way_tags(id)
        var natural := str(tags.get("natural", ""))
        var landuse := str(tags.get("landuse", ""))
        var waterway := str(tags.get("waterway", ""))
        var closed := reader.way_is_closed(id)
        if closed and (natural in ["water", "wetland"] or landuse in ["reservoir", "basin"] or waterway == "riverbank"):
            var pts := reader.way_local(id)
            if pts.size() >= 4:
                polys.append({
                    "outer": _closed(pts), "holes": [],
                    "color": TagTable.water_color(tags), "tags": tags
                })
        elif tags.has("waterway") and waterway in ["river", "stream", "canal", "drain", "ditch"]:
            var pts2 := reader.way_local(id)
            if pts2.size() < 2:
                continue
            var width := 2.0
            if waterway == "river":
                width = 12.0
            elif waterway == "canal":
                width = 6.0
            elif waterway == "stream":
                width = 4.0
            var poly := _polyline_polygon(pts2, width)
            if poly.size() >= 4:
                lines.append({
                    "outer": poly, "holes": [],
                    "color": TagTable.water_color(tags), "tags": tags,
                    "mid": pts2[pts2.size() / 2]
                })
    for id in reader.relations:
        var tags := reader.relation_tags(id)
        var natural := str(tags.get("natural", ""))
        var landuse := str(tags.get("landuse", ""))
        var waterway := str(tags.get("waterway", ""))
        if natural in ["water", "wetland"] or landuse in ["reservoir", "basin"] or waterway == "riverbank":
            var rp := reader.relation_polygons_local(id)
            for outer in rp["outer"]:
                if outer.size() < 4:
                    continue
                var holes: Array = []
                for inner in rp["inner"]:
                    if inner.size() >= 4 and Geometry2D.is_point_in_polygon(inner[0], outer):
                        holes.append(_closed(inner))
                polys.append({
                    "outer": _closed(outer), "holes": holes,
                    "color": TagTable.water_color(tags), "tags": tags
                })
    for line in lines:
        if not _inside_water(line["mid"], polys):
            polys.append(line)
    var count := 0
    for p in polys:
        for key in _chunks_for_rect(_points_rect(p["outer"])):
            var parts := _clip_polygon_with_holes(p["outer"], p.get("holes", []), chunks[key]["rect"])
            for part in parts:
                if part.size() < 3:
                    continue
                var simp := _simplify_ring(part, 0.6)
                if simp.size() < 3:
                    continue
                chunks[key]["water"].append({
                    "outer": simp, "holes": [], "color": p["color"],
                    "rect": chunks[key]["rect"]
                })
                count += 1
    stats["water"] = count

func _collect_forest_green() -> void:
    var forest_count := 0
    var green_count := 0
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if not reader.way_is_closed(id):
            continue
        var pts := reader.way_local(id)
        if pts.size() < 4:
            continue
        var natural := str(tags.get("natural", ""))
        var landuse := str(tags.get("landuse", ""))
        if natural in TagTable.FOREST_VALUES:
            forest_count += _add_area_polygon("forest", _closed(pts), [], tags, pts)
        elif landuse in TagTable.GREEN_LANDUSE or tags.has("leisure"):
            green_count += _add_area_polygon("green", _closed(pts), [], tags, pts)
    for id in reader.relations:
        var tags := reader.relation_tags(id)
        var natural := str(tags.get("natural", ""))
        var landuse := str(tags.get("landuse", ""))
        var is_forest := natural in TagTable.FOREST_VALUES
        var is_green := landuse in TagTable.GREEN_LANDUSE or tags.has("leisure")
        if not (is_forest or is_green):
            continue
        var rp := reader.relation_polygons_local(id)
        for outer in rp["outer"]:
            if outer.size() < 4:
                continue
            var holes: Array = []
            for inner in rp["inner"]:
                if inner.size() >= 4 and Geometry2D.is_point_in_polygon(inner[0], outer):
                    holes.append(_closed(inner))
            if is_forest:
                forest_count += _add_area_polygon("forest", _closed(outer), holes, tags, outer)
            else:
                green_count += _add_area_polygon("green", _closed(outer), holes, tags, outer)
    stats["forest"] = forest_count
    stats["green"] = green_count

func _add_area_polygon(layer: String, outer: PackedVector2Array, holes: Array, tags: Dictionary, points: PackedVector2Array) -> int:
    var count := 0
    var color: Color
    var alpha := 0.55
    var y := 0.02
    if layer == "forest":
        color = TagTable.forest_color(tags)
    else:
        color = TagTable.green_color(tags)
        alpha = 0.10
        y = 0.015
        var lu := str(tags.get("landuse", ""))
        if lu == "residential":
            alpha = 0.07
        elif lu in ["industrial", "commercial"]:
            alpha = 0.25
    for key in _chunks_for_rect(_points_rect(points)):
        var parts := _clip_polygon_with_holes(outer, holes, chunks[key]["rect"])
        for part in parts:
            if part.size() < 3:
                continue
            var simp := _simplify_ring(part, 1.0)
            if simp.size() < 3:
                continue
            chunks[key][layer].append({
                "outer": simp, "holes": [], "color": color,
                "alpha": alpha, "y": y
            })
            count += 1
    return count

func _collect_markers() -> void:
    for id in reader.nodes:
        var tags := reader.node_tags(id)
        if not (tags.has("amenity") or tags.has("shop")):
            continue
        var ll := reader.node_latlon(id)
        var p := WorldConfig.project(ll.x, ll.y)
        if not _in_frame(p):
            continue
        _markers.append({
            "pos": p, "color": TagTable.marker_color(tags),
            "label": TagTable.marker_label(tags), "kind": TagTable.marker_kind(tags)
        })
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if not (tags.has("amenity") or tags.has("shop")):
            continue
        if not reader.way_is_closed(id):
            continue
        var pts := reader.way_local(id)
        if pts.size() < 4:
            continue
        var c := _centroid(_closed(pts))
        _markers.append({
            "pos": c, "color": TagTable.marker_color(tags),
            "label": TagTable.marker_label(tags), "kind": TagTable.marker_kind(tags)
        })

func _load_ground_texture(x: int, y: int) -> Texture2D:
    if not use_ground_cache:
        if _fallback_tex == null:
            _fallback_tex = _grass_texture()
        return _fallback_tex
    var path := "%s/chunk_%d_%d.png" % [GROUND_DIR, x, y]
    # Импортированный PNG грузим как ресурс: Image.load даёт варнинг
    # «this will not work on export» и ломается в собранной игре.
    if ResourceLoader.exists(path):
        var tex := load(path) as Texture2D
        if tex != null:
            return tex
    if FileAccess.file_exists(path):
        var img := Image.new()
        if img.load(path) == OK:
            img.generate_mipmaps()
            return ImageTexture.create_from_image(img)
    _missing_ground += 1
    if _fallback_tex == null:
        _fallback_tex = _grass_texture()
    return _fallback_tex

func _grass_texture() -> Texture2D:
    # Бесшовная процедурная трава: фрактальный шум + мелкие травинки.
    var size := 256
    var img := Image.create(size, size, false, Image.FORMAT_RGB8)
    var noise := FastNoiseLite.new()
    noise.seed = 424242
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    noise.frequency = 0.035
    noise.fractal_type = FastNoiseLite.FRACTAL_FBM
    noise.fractal_octaves = 4
    noise.fractal_gain = 0.55
    var nimg := noise.get_seamless_image(size, size)
    var rng := RandomNumberGenerator.new()
    rng.seed = 424242
    var dark := Color("#3f5a2a")
    var light := Color("#86a356")
    for y in range(size):
        for x in range(size):
            var n := nimg.get_pixel(x, y).r
            var c := dark.lerp(light, clampf(n * 1.35, 0.0, 1.0))
            var r := rng.randf()
            if r < 0.09:
                c = c.darkened(0.24)
            elif r < 0.14:
                c = c.lightened(0.12)
            if rng.randf() < 0.025:
                c = c.darkened(0.3)
            img.set_pixel(x, y, c)
    img.generate_mipmaps()
    return ImageTexture.create_from_image(img)

func _palette_color(id: int) -> Color:
    var palette := [
        Color("#d9c08c"), Color("#e2cf9e"), Color("#bccb9d"),
        Color("#b3c4c9"), Color("#d9b69e"), Color("#e6ddc8"),
        Color("#cdb2c6"), Color("#c7bea9"),
    ]
    return palette[absi(id) % palette.size()]

func _roof_color(id: int) -> Color:
    var palette := [
        Color("#8a4a3a"), Color("#6b5240"), Color("#4a6b4f"),
        Color("#5a5a5a"), Color("#3f4d63"), Color("#7a4a44"),
    ]
    return palette[(absi(id) / 7) % palette.size()]

func _build_chunks() -> void:
    var total := nx * ny
    var done := 0
    for y in range(ny):
        for x in range(nx):
            var chunk: Dictionary = chunks[Vector2i(x, y)]
            _build_ground_chunk(chunk)
            _build_roads_chunk(chunk)
            _build_buildings_chunk(chunk)
            _build_water_chunk(chunk)
            _build_area_chunk(chunk, "forest", _forest_mat)
            _build_area_chunk(chunk, "green", _green_mat)
            done += 1
            if done % 16 == 0:
                print("World: чанк %d / %d" % [done, total])
            if done % 3 == 0:
                _set_progress("Сборка чанков…", done, total)
                await get_tree().process_frame
    _set_progress("Готово", total, total)

func _build_ground_chunk(chunk: Dictionary) -> void:
    var tex := _load_ground_texture(chunk.x, chunk.y)
    var mat := StandardMaterial3D.new()
    mat.albedo_texture = tex
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    mat.roughness = 1.0
    mat.metallic = 0.0
    var has_cache := use_ground_cache and FileAccess.file_exists("%s/chunk_%d_%d.png" % [GROUND_DIR, chunk.x, chunk.y])
    var tiles := 1.0 if has_cache else 56.0
    var mesh := FeatureBuilder.build_ground_mesh(chunk.rect, tex, chunk.water, mat, GRID_CELLS, tiles)
    if mesh.get_surface_count() == 0:
        return
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.name = "Ground_%d_%d" % [chunk.x, chunk.y]
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    layers.ground.add_child(mi)

func _build_roads_chunk(chunk: Dictionary) -> void:
    if chunk.roads.is_empty():
        return
    var mesh := FeatureBuilder.build_road_mesh(chunk.roads, _road_mat, _mark_mat)
    if mesh.get_surface_count() == 0:
        return
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.name = "Roads_%d_%d" % [chunk.x, chunk.y]
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    layers.roads.add_child(mi)

func _build_buildings_chunk(chunk: Dictionary) -> void:
    if chunk.buildings.is_empty():
        return
    var wall_mat := ShaderMaterial.new()
    wall_mat.shader = _facade_shader
    wall_mat.set_shader_parameter("windows_enabled", true)
    var pano_tex := _panorama_texture()
    if pano_tex != null:
        wall_mat.set_shader_parameter("panorama_texture", pano_tex)
    var others: Array = []
    for b in chunk.buildings:
        if b.id != 738456821:
            others.append(b)
    var detail_mesh := FeatureBuilder.build_building_mesh(others, wall_mat, _roof_mat)
    if detail_mesh.get_surface_count() > 0:
        var detail := MeshInstance3D.new()
        detail.mesh = detail_mesh
        detail.name = "BuildingsDetail_%d_%d" % [chunk.x, chunk.y]
        layers.buildings.add_child(detail)
        chunk["detail"] = detail
    var box_mesh := FeatureBuilder.build_box_mesh(others, _box_mat)
    if box_mesh.get_surface_count() > 0:
        var box := MeshInstance3D.new()
        box.mesh = box_mesh
        box.name = "BuildingsBox_%d_%d" % [chunk.x, chunk.y]
        box.visible = false
        layers.buildings.add_child(box)
        chunk["box"] = box
    for b in chunk.buildings:
        if b.id == 738456821 and pano_tex != null:
            var house_mat := wall_mat.duplicate() as ShaderMaterial
            house_mat.set_shader_parameter("panorama_enabled", false)
            house_mat.set_shader_parameter("brick_enabled", true)
            var roof5 := StandardMaterial3D.new()
            roof5.albedo_color = Color("#4a8f72")
            roof5.roughness = 0.92
            var hm := FeatureBuilder.build_building_mesh([b], house_mat, roof5)
            if hm.get_surface_count() > 0:
                var hmi := MeshInstance3D.new()
                hmi.mesh = hm
                hmi.name = "House5"
                layers.buildings.add_child(hmi)
            var hfaces := hm.get_faces()
            if not hfaces.is_empty():
                var hshape := ConcavePolygonShape3D.new()
                hshape.set_faces(hfaces)
                var hbody := StaticBody3D.new()
                hbody.collision_layer = BUILDING_MASK
                hbody.collision_mask = 0
                hbody.input_ray_pickable = true
                var hcol := CollisionShape3D.new()
                hcol.shape = hshape
                hbody.add_child(hcol)
                hbody.set_meta("address", b.info)
                hbody.set_meta("building_id", b.id)
                hbody.set_meta("aabb", _building_aabb(b))
                layers.buildings.add_child(hbody)
            continue
        var one := FeatureBuilder.build_building_mesh([b], wall_mat, _roof_mat)
        var faces := one.get_faces()
        if faces.is_empty():
            continue
        var shape := ConcavePolygonShape3D.new()
        shape.set_faces(faces)
        var body := StaticBody3D.new()
        body.collision_layer = BUILDING_MASK
        body.collision_mask = 0
        body.input_ray_pickable = true
        var col := CollisionShape3D.new()
        col.shape = shape
        body.add_child(col)
        body.set_meta("address", b.info)
        body.set_meta("building_id", b.id)
        body.set_meta("aabb", _building_aabb(b))
        layers.buildings.add_child(body)

func _panorama_texture() -> Texture2D:
    if _pano_tex != null:
        return _pano_tex
    var path := "res://data/pano/house5_facade.png"
    if not ResourceLoader.exists(path):
        return null
    _pano_tex = load(path) as Texture2D
    return _pano_tex

func _building_aabb(b: Dictionary) -> AABB:
    var pts := _open(b.poly)
    var mn := pts[0]
    var mx := pts[0]
    for p in pts:
        mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
        mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
    var h: float = b.height
    return AABB(Vector3(mn.x, FeatureBuilder.BUILDING_Y, -mx.y), Vector3(mx.x - mn.x, h, mx.y - mn.y))

func _build_water_chunk(chunk: Dictionary) -> void:
    if chunk.water.is_empty():
        return
    var mesh := FeatureBuilder.build_water_mesh(chunk.water, _water_mat, _bank_mat)
    if mesh.get_surface_count() == 0:
        return
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.name = "Water_%d_%d" % [chunk.x, chunk.y]
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    layers.water.add_child(mi)

func _build_area_chunk(chunk: Dictionary, layer: String, mat: Material) -> void:
    if chunk[layer].is_empty():
        return
    var mesh := FeatureBuilder.build_polygon_mesh(chunk[layer], mat)
    if mesh.get_surface_count() == 0:
        return
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.name = "%s_%d_%d" % [layer.capitalize(), chunk.x, chunk.y]
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    layers[layer].add_child(mi)

func _build_markers() -> void:
    if _markers.is_empty():
        return
    var mesh := FeatureBuilder.build_marker_mesh()
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_colors = true
    mm.mesh = mesh
    mm.instance_count = _markers.size()
    for i in range(_markers.size()):
        var m: Dictionary = _markers[i]
        mm.set_instance_transform(i, Transform3D(Basis(), Vector3(m.pos.x, 0.0, -m.pos.y)))
        mm.set_instance_color(i, m.color)
    _marker_multi = MultiMeshInstance3D.new()
    _marker_multi.name = "MarkerMulti"
    _marker_multi.multimesh = mm
    _marker_multi.material_override = _marker_mat
    _marker_multi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    layers.markers.add_child(_marker_multi)

    var groups := {}
    for m in _markers:
        var key := _chunk_of(m.pos)
        if not groups.has(key):
            groups[key] = {"sum": Vector2.ZERO, "n": 0, "color": m.color}
        groups[key]["sum"] += m.pos
        groups[key]["n"] += 1
    var gm := MultiMesh.new()
    gm.transform_format = MultiMesh.TRANSFORM_3D
    gm.use_colors = true
    gm.mesh = FeatureBuilder.build_group_cross_mesh()
    gm.instance_count = groups.size()
    var gi := 0
    for key in groups:
        var g: Dictionary = groups[key]
        var p: Vector2 = g["sum"] / float(g["n"])
        gm.set_instance_transform(gi, Transform3D(Basis(), Vector3(p.x, 0.0, -p.y)))
        gm.set_instance_color(gi, g["color"])
        gi += 1
    _group_multi = MultiMeshInstance3D.new()
    _group_multi.name = "MarkerGroups"
    _group_multi.multimesh = gm
    _group_multi.material_override = _cross_mat
    _group_multi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _group_multi.visible = false
    layers.markers.add_child(_group_multi)
    stats["marker_groups"] = groups.size()

func _make_label(text: String, pos: Vector3, size: int, color: Color, bold: bool = false) -> Label3D:
    var label := Label3D.new()
    label.text = text
    label.font = _font_bold if bold else _font
    label.font_size = size
    label.pixel_size = 0.18
    label.modulate = color
    label.outline_size = 8
    label.outline_modulate = Color(0.03, 0.07, 0.05)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.fixed_size = false
    label.no_depth_test = true
    label.position = pos
    layers.labels.add_child(label)
    return label

func _build_labels() -> void:
    var vp := WorldConfig.project(VILLAGE_LAT, VILLAGE_LON)
    _make_label("Зелёная Роща", Vector3(vp.x, 9.0, -vp.y), 42, Color(1.0, 0.97, 0.84), true)
    var streets := {}
    for id in reader.ways:
        var tags := reader.way_tags(id)
        if not tags.has("highway"):
            continue
        var name := str(tags.get("name", ""))
        if name == "":
            continue
        var pts := reader.way_local(id)
        if pts.size() < 2:
            continue
        var length := 0.0
        for i in range(pts.size() - 1):
            length += pts[i].distance_to(pts[i + 1])
        if not streets.has(name) or length > float(streets[name]["length"]):
            streets[name] = {"points": pts, "length": length}
    for name in streets:
        var pts: PackedVector2Array = streets[name]["points"]
        var target: float = float(streets[name]["length"]) * 0.5
        var acc := 0.0
        var mid := pts[0]
        for i in range(pts.size() - 1):
            var seg := pts[i].distance_to(pts[i + 1])
            if acc + seg >= target:
                var t: float = (target - acc) / maxf(seg, 0.001)
                mid = pts[i].lerp(pts[i + 1], t)
                break
            acc += seg
        _make_label(name, Vector3(mid.x, 3.0, -mid.y), 24, Color(1.0, 0.94, 0.8))

func _process(delta: float) -> void:
    if camera_rig == null or chunks.is_empty():
        return
    _lod_timer += delta
    if _lod_timer < 0.25:
        return
    _lod_timer = 0.0
    var focus: Vector3 = camera_rig.get_focus_point()
    var zoom: float = camera_rig.get_zoom_level()
    var f2 := Vector2(focus.x, -focus.z)
    for key in chunks:
        var c: Dictionary = chunks[key]
        if not c.has("detail"):
            continue
        var d: float = f2.distance_to(c.center)
        var show_box := d > 400.0 or zoom < 14.5
        c.box.visible = show_box
        c.detail.visible = not show_box
        if not show_box:
            var mat := c.detail.mesh.surface_get_material(0) as ShaderMaterial
            if mat != null:
                mat.set_shader_parameter("windows_enabled", zoom >= 16.0)
    _update_marker_lod(f2)

func _update_marker_lod(focus: Vector2) -> void:
    if _marker_multi == null or _group_multi == null:
        return
    var near: Array = []
    var groups := {}
    for m in _markers:
        if m.pos.distance_to(focus) <= 200.0:
            near.append(m)
        else:
            var key := _chunk_of(m.pos)
            if not groups.has(key):
                groups[key] = {"sum": Vector2.ZERO, "n": 0, "color": m.color}
            groups[key]["sum"] += m.pos
            groups[key]["n"] += 1
    var mm := _marker_multi.multimesh
    mm.instance_count = near.size()
    for i in range(near.size()):
        var m: Dictionary = near[i]
        mm.set_instance_transform(i, Transform3D(Basis(), Vector3(m.pos.x, 0.0, -m.pos.y)))
        mm.set_instance_color(i, m.color)
    _marker_multi.visible = near.size() > 0
    var gm := _group_multi.multimesh
    gm.instance_count = groups.size()
    var gi := 0
    for key in groups:
        var g: Dictionary = groups[key]
        var p: Vector2 = g["sum"] / float(g["n"])
        gm.set_instance_transform(gi, Transform3D(Basis(), Vector3(p.x, 0.0, -p.y)))
        gm.set_instance_color(gi, g["color"])
        gi += 1
    _group_multi.visible = groups.size() > 0

func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("select") and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        _try_select(event.position)

func _try_select(screen_pos: Vector2) -> void:
    var cam := get_viewport().get_camera_3d()
    if cam == null:
        return
    var from := cam.project_ray_origin(screen_pos)
    var dir := cam.project_ray_normal(screen_pos)
    var query := PhysicsRayQueryParameters3D.create(from, from + dir * 6000.0, BUILDING_MASK)
    query.collide_with_areas = false
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        _clear_selection()
        return
    var body = hit.get("collider")
    if body == null or not body.has_meta("address"):
        _clear_selection()
        return
    var info: Dictionary = body.get_meta("address")
    var aabb: AABB = body.get_meta("aabb")
    _show_selection(aabb, info)
    address_selected.emit(info)

func _show_selection(aabb: AABB, info: Dictionary) -> void:
    _selection_box.visible = true
    _selection_box.position = aabb.position + aabb.size * 0.5
    _selection_box.scale = aabb.size + Vector3(0.8, 0.8, 0.8)
    _selection_label.font_size = 36
    _selection_label.pixel_size = 0.02
    _selection_label.text = _short_address(info)
    _selection_label.position = Vector3(aabb.position.x + aabb.size.x * 0.5, aabb.position.y + aabb.size.y + 4.0, aabb.position.z + aabb.size.z * 0.5)
    _selection_label.visible = true

func _clear_selection() -> void:
    _selection_box.visible = false
    _selection_label.visible = false
    address_cleared.emit()

func clear_selection() -> void:
    _clear_selection()

func _short_address(info: Dictionary) -> String:
    var street := str(info.get("street", ""))
    var place := str(info.get("place", ""))
    var number := str(info.get("housenumber", ""))
    var name := str(info.get("name", ""))
    var base := street
    if base == "":
        base = place
    if base == "":
        base = name
    if base == "":
        return "Нет адреса в OSM"
    if number != "":
        return base + ", " + number
    return base

func set_layer_visible(layer: String, visible: bool) -> void:
    if layers.has(layer):
        layers[layer].visible = visible

func get_layer_visible(layer: String) -> bool:
    if layers.has(layer):
        return layers[layer].visible
    return false
