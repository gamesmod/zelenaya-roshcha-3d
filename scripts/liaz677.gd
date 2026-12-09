extends Node3D
## Городской ЛиАЗ-677 конца 1980-х / 1990-х: процедурный кузов, открытые
## складные двери по левому борту, салон с проходом и пандусом у входа.
## Нос смотрит по локальной −Z (как камера Godot). Двери — локальный −X,
## наружу от проезжей части, если автобус поставлен левым бортом к обочине.
## Габариты близки к заводским (10.5 × 2.5 м), пол приподнят, но проём и
## потолок выше капсулы игрока (1.8 м), иначе в салон не зайти.

const TEX_DIR := "res://assets/models/vehicles/liaz-677/textures/"

const LENGTH := 10.50
const WIDTH := 2.50
const FLOOR_Y := 0.52
const CEIL_Y := 2.62
const DOOR_W := 1.22
## Проёмы по Z: передняя дверь за передней осью, средняя — перед задней.
const DOOR_FRONT := Vector2(-2.35, -1.13)
const DOOR_MID := Vector2(0.55, 1.77)

var _mats: Dictionary = {}


func _ready() -> void:
    if get_child_count() == 0:
        build()


## Ставит автобус: nose_forward — мировой вектор носа (горизонталь).
func park(world_pos: Vector3, nose_forward: Vector3) -> void:
    if get_child_count() == 0:
        build()
    global_position = world_pos
    var fwd := Vector3(nose_forward.x, 0.0, nose_forward.z)
    if fwd.length_squared() < 0.001:
        fwd = Vector3(0, 0, -1)
    look_at(global_position + fwd.normalized(), Vector3.UP)


func build() -> void:
    _make_materials()
    _build_shell()
    _build_doors_open()
    _build_wheels()
    _build_cabin()
    _build_seats()
    _build_rails_and_lamps()
    _build_entry_ramps()
    _build_signs()


func _make_materials() -> void:
    _mats["paint"] = _tex_mat("paint_cream.png", 0.62, 0.0)
    _mats["red"] = _tex_mat("paint_red.png", 0.55, 0.0)
    _mats["roof"] = _tex_mat("roof.png", 0.85, 0.05)
    _mats["plastic"] = _tex_mat("plastic_beige.png", 0.78, 0.0)
    _mats["floor"] = _tex_mat("linoleum.png", 0.92, 0.0)
    _mats["seat"] = _tex_mat("vinyl_seat.png", 0.7, 0.0)
    _mats["rubber"] = _tex_mat("rubber.png", 0.95, 0.0)
    _mats["metal"] = _tex_mat("metal.png", 0.42, 0.72)
    _mats["glass"] = _tex_mat("glass.png", 0.06, 0.15, true)
    _mats["lamp"] = _tex_mat("lamp.png", 0.4, 0.0)
    _mats["lamp"].emission_enabled = true
    _mats["lamp"].emission = Color(1.0, 0.94, 0.78)
    _mats["lamp"].emission_energy_multiplier = 1.4
    _mats["dest"] = _tex_mat("destination.png", 0.7, 0.0)
    var dark := StandardMaterial3D.new()
    dark.albedo_color = Color(0.08, 0.08, 0.09)
    dark.roughness = 0.8
    _mats["dark"] = dark
    var orange := StandardMaterial3D.new()
    orange.albedo_color = Color(0.95, 0.45, 0.08)
    orange.emission_enabled = true
    orange.emission = Color(0.95, 0.35, 0.05)
    orange.emission_energy_multiplier = 0.8
    _mats["orange"] = orange


func _tex_mat(file: String, rough: float, metal: float, glass := false) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    var path := TEX_DIR + file
    if ResourceLoader.exists(path):
        var tex := load(path)
        if tex is Texture2D:
            mat.albedo_texture = tex
    mat.roughness = rough
    mat.metallic = metal
    if glass:
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.albedo_color = Color(0.75, 0.85, 0.9, 0.45)
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    return mat


func _part(size: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO, collide := false) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mi.mesh = box
    mi.material_override = mat
    mi.position = pos
    mi.rotation_degrees = rot_deg
    add_child(mi)
    if collide:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        var shape := BoxShape3D.new()
        shape.size = size
        var col := CollisionShape3D.new()
        col.shape = shape
        body.add_child(col)
        body.position = pos
        body.rotation_degrees = rot_deg
        add_child(body)
    return mi


func _cyl(radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3) -> void:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 16
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = pos
    mi.rotation_degrees = rot_deg
    add_child(mi)


func _build_shell() -> void:
    var half_l := LENGTH * 0.5
    # Пол салона и крыша — сплошные, борта с вырезами под двери.
    _part(Vector3(WIDTH - 0.12, 0.08, LENGTH - 0.2), Vector3(0, FLOOR_Y, 0), _mats["floor"], Vector3.ZERO, true)
    _part(Vector3(WIDTH, 0.08, LENGTH), Vector3(0, CEIL_Y, 0), _mats["plastic"], Vector3.ZERO, true)
    _part(Vector3(WIDTH - 0.15, 0.07, LENGTH - 0.4), Vector3(0, CEIL_Y + 0.08, 0), _mats["roof"])
    _part(Vector3(1.6, 0.06, 2.2), Vector3(0, CEIL_Y + 0.14, -0.4), _mats["roof"])
    _part(Vector3(1.6, 0.06, 2.2), Vector3(0, CEIL_Y + 0.14, 2.4), _mats["roof"])
    # Юбка и подоконный пояс.
    _belt(1.25, false)
    _belt(-1.25, true)
    # Лоб, корма, бамперы.
    _part(Vector3(WIDTH, 1.15, 0.08), Vector3(0, 1.05, -half_l), _mats["paint"], Vector3.ZERO, true)
    _part(Vector3(WIDTH - 0.2, 0.85, 0.04), Vector3(0, 1.85, -half_l + 0.02), _mats["glass"])
    _part(Vector3(WIDTH, 0.42, 0.06), Vector3(0, 2.42, -half_l), _mats["paint"], Vector3.ZERO, true)
    _part(Vector3(WIDTH, 2.15, 0.08), Vector3(0, 1.45, half_l), _mats["paint"], Vector3.ZERO, true)
    _part(Vector3(1.5, 0.55, 0.04), Vector3(0, 1.9, half_l - 0.02), _mats["glass"])
    _part(Vector3(WIDTH + 0.04, 0.28, 0.16), Vector3(0, 0.42, -half_l - 0.02), _mats["dark"])
    _part(Vector3(WIDTH + 0.04, 0.28, 0.16), Vector3(0, 0.42, half_l + 0.02), _mats["dark"])
    # Поручневая полоса по борту.
    _part(Vector3(0.06, 0.16, LENGTH - 0.3), Vector3(1.27, 1.32, 0), _mats["red"])
    _part(Vector3(0.06, 0.16, 2.4), Vector3(-1.27, 1.32, -3.7), _mats["red"])
    _part(Vector3(0.06, 0.16, 1.5), Vector3(-1.27, 1.32, -0.25), _mats["red"])
    _part(Vector3(0.06, 0.16, 3.2), Vector3(-1.27, 1.32, 3.4), _mats["red"])
    # Фары и поворотники.
    _part(Vector3(0.28, 0.16, 0.06), Vector3(-0.85, 0.72, -half_l - 0.02), _mats["lamp"])
    _part(Vector3(0.28, 0.16, 0.06), Vector3(0.85, 0.72, -half_l - 0.02), _mats["lamp"])
    _part(Vector3(0.18, 0.12, 0.05), Vector3(-1.15, 0.7, -half_l), _mats["orange"])
    _part(Vector3(0.18, 0.12, 0.05), Vector3(1.15, 0.7, -half_l), _mats["orange"])
    # Зеркала.
    _part(Vector3(0.28, 0.05, 0.16), Vector3(-1.48, 2.05, -4.55), _mats["dark"])
    _part(Vector3(0.08, 0.28, 0.06), Vector3(-1.32, 1.9, -4.55), _mats["dark"])


## Подоконный борт, стойки и надоконный пояс. С дверным бортом — разрывы.
func _belt(x: float, with_doors: bool) -> void:
    var z0 := -LENGTH * 0.5 + 0.08
    var z1 := LENGTH * 0.5 - 0.08
    var gaps: Array[Vector2] = []
    if with_doors:
        gaps = [DOOR_FRONT, DOOR_MID]
    var seams: Array[float] = [z0]
    for g in gaps:
        seams.append(g.x)
        seams.append(g.y)
    seams.append(z1)
    var i := 0
    while i < seams.size() - 1:
        var a: float = seams[i]
        var b: float = seams[i + 1]
        var skip := false
        for g in gaps:
            if absf(a - g.x) < 0.02 and absf(b - g.y) < 0.02:
                skip = true
        if not skip and b - a > 0.08:
            var mid := (a + b) * 0.5
            var span := b - a
            _part(Vector3(0.08, 0.78, span), Vector3(x, 0.88, mid), _mats["paint"], Vector3.ZERO, true)
            _part(Vector3(0.08, 0.36, span), Vector3(x, 2.42, mid), _mats["paint"], Vector3.ZERO, true)
            # Окна между стойками.
            var win := a + 0.12
            while win + 0.7 < b:
                _part(Vector3(0.04, 0.72, 0.62), Vector3(x - signf(x) * 0.02, 1.78, win + 0.31), _mats["glass"])
                _part(Vector3(0.07, 0.86, 0.08), Vector3(x, 1.78, win + 0.66), _mats["paint"], Vector3.ZERO, true)
                win += 0.78
        i += 1
    # Стойки по краям проёмов.
    if with_doors:
        for g in gaps:
            _part(Vector3(0.1, 2.05, 0.1), Vector3(x, 1.55, g.x), _mats["paint"], Vector3.ZERO, true)
            _part(Vector3(0.1, 2.05, 0.1), Vector3(x, 1.55, g.y), _mats["paint"], Vector3.ZERO, true)


func _build_doors_open() -> void:
    # Четырёхстворчатые двери сложены к стойкам и не перекрывают проём.
    var gaps: Array[Vector2] = [DOOR_FRONT, DOOR_MID]
    for g in gaps:
        _door_leaf(g.x + 0.06, -1)
        _door_leaf(g.y - 0.06, 1)


func _door_leaf(z_hinge: float, side: int) -> void:
    # Две створки, раскрытые наружу (~75°), петля у стойки.
    var yaw := 75.0 * float(side)
    for i in 2:
        var leaf := MeshInstance3D.new()
        var box := BoxMesh.new()
        box.size = Vector3(0.02, 1.85, 0.28)
        leaf.mesh = box
        leaf.material_override = _mats["glass"]
        var hinge := Node3D.new()
        hinge.position = Vector3(-1.32, 1.48, z_hinge)
        hinge.rotation_degrees = Vector3(0, yaw + float(i) * 8.0 * float(side), 0)
        leaf.position = Vector3(-0.12, 0, 0.14 + float(i) * 0.02)
        hinge.add_child(leaf)
        var frame := MeshInstance3D.new()
        var fb := BoxMesh.new()
        fb.size = Vector3(0.025, 1.88, 0.04)
        frame.mesh = fb
        frame.material_override = _mats["metal"]
        frame.position = Vector3(-0.12, 0, 0.0)
        hinge.add_child(frame)
        add_child(hinge)


func _build_wheels() -> void:
    # База 5.15 м, передний свес ~2.4 м: оси z = -2.85 и +2.30.
    var axles: Array[float] = [-2.85, 2.30]
    var sides: Array[float] = [-1.05, 1.05]
    for z in axles:
        for x in sides:
            _cyl(0.46, 0.28, Vector3(x, 0.46, z), _mats["rubber"], Vector3(0, 0, 90))
            _cyl(0.22, 0.30, Vector3(x, 0.46, z), _mats["metal"], Vector3(0, 0, 90))


func _build_cabin() -> void:
    # Перегородка кабины справа, слева проход к водительскому месту остаётся узким.
    _part(Vector3(1.05, 1.15, 0.06), Vector3(0.55, 1.15, -3.55), _mats["plastic"], Vector3.ZERO, true)
    _part(Vector3(0.9, 0.35, 0.45), Vector3(0.55, 0.95, -4.35), _mats["dark"], Vector3.ZERO, true)
    _part(Vector3(0.46, 0.1, 0.46), Vector3(0.72, 0.78, -3.85), _mats["seat"], Vector3.ZERO, true)
    _part(Vector3(0.46, 0.55, 0.08), Vector3(0.72, 1.1, -3.62), _mats["seat"], Vector3.ZERO, true)
    _cyl(0.18, 0.04, Vector3(0.35, 1.15, -4.2), _mats["dark"], Vector3(70, 0, 0))
    _cyl(0.03, 0.35, Vector3(0.48, 0.95, -4.15), _mats["metal"], Vector3(20, 0, 0))
    # Моторный подиум в корме (у 677 двигатель сзади).
    _part(Vector3(WIDTH - 0.35, 0.42, 1.35), Vector3(0, 0.78, 4.35), _mats["floor"], Vector3.ZERO, true)


func _build_seats() -> void:
    # Ряды по бортам. Проём дверей и кабина без сидений.
    var rows: Array[float] = [-2.85, -0.55, 0.15, 2.15, 2.85, 3.55]
    for z in rows:
        if _in_door(z):
            continue
        _seat(-0.88, z)
        if z < 3.2:
            _seat(0.88, z)


func _in_door(z: float) -> bool:
    return (z > DOOR_FRONT.x - 0.15 and z < DOOR_FRONT.y + 0.15) or (z > DOOR_MID.x - 0.15 and z < DOOR_MID.y + 0.15)


func _seat(x: float, z: float) -> void:
    _part(Vector3(0.46, 0.1, 0.42), Vector3(x, FLOOR_Y + 0.42, z), _mats["seat"], Vector3.ZERO, true)
    _part(Vector3(0.46, 0.48, 0.08), Vector3(x, FLOOR_Y + 0.72, z + 0.18), _mats["seat"], Vector3.ZERO, true)


func _build_rails_and_lamps() -> void:
    var poles: Array[float] = [-1.6, 0.2, 2.0]
    for z in poles:
        _cyl(0.025, 1.7, Vector3(-0.35, 1.55, z), _mats["metal"], Vector3.ZERO)
        _cyl(0.025, 1.7, Vector3(0.35, 1.55, z), _mats["metal"], Vector3.ZERO)
    _cyl(0.02, 7.2, Vector3(-0.35, 2.35, 0.3), _mats["metal"], Vector3(90, 0, 0))
    _cyl(0.02, 7.2, Vector3(0.35, 2.35, 0.3), _mats["metal"], Vector3(90, 0, 0))
    var lamps: Array[float] = [-2.2, 0.4, 2.6]
    for z in lamps:
        _part(Vector3(0.55, 0.06, 0.22), Vector3(0, CEIL_Y - 0.08, z), _mats["lamp"])
        var light := OmniLight3D.new()
        light.position = Vector3(0, CEIL_Y - 0.16, z)
        light.light_color = Color(1.0, 0.93, 0.8)
        light.light_energy = 0.35
        light.omni_range = 3.2
        add_child(light)


func _build_entry_ramps() -> void:
    # Пандус вместо вертикальных ступенек: капсула игрока не шагает по ступени.
    # Уклон ~32°, ниже floor_max_angle. Визуально — накладной трап у открытой двери.
    var gaps: Array[Vector2] = [DOOR_FRONT, DOOR_MID]
    for g in gaps:
        var z := (g.x + g.y) * 0.5
        _part(Vector3(0.95, 0.06, DOOR_W - 0.12), Vector3(-1.45, 0.30, z), _mats["metal"], Vector3(0, 0, 32), true)
        _part(Vector3(0.35, 0.08, DOOR_W - 0.16), Vector3(-1.15, FLOOR_Y + 0.02, z), _mats["metal"], Vector3.ZERO, true)


func _build_signs() -> void:
    _part(Vector3(1.15, 0.28, 0.04), Vector3(0, 2.55, -LENGTH * 0.5 - 0.03), _mats["dest"])
    var route := _label("12", 0.22)
    route.position = Vector3(-0.38, 2.55, -LENGTH * 0.5 - 0.06)
    var dest := _label("Зелёная Роща", 0.1)
    dest.position = Vector3(0.22, 2.55, -LENGTH * 0.5 - 0.06)
    var fleet := _label("677", 0.16)
    fleet.position = Vector3(-1.32, 2.15, -4.15)
    fleet.rotation_degrees = Vector3(0, 90, 0)
    var side := _label("Зелёная Роща", 0.09)
    side.position = Vector3(1.32, 2.15, 0.2)
    side.rotation_degrees = Vector3(0, -90, 0)


func _label(text: String, size: float) -> Label3D:
    var label := Label3D.new()
    label.text = text
    label.font_size = 48
    label.pixel_size = size / 48.0
    label.modulate = Color(0.12, 0.08, 0.05)
    label.outline_modulate = Color(0, 0, 0, 0)
    label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    label.double_sided = false
    add_child(label)
    return label
