extends Node3D
## Теннисная ракетка от первого лица: процедурная модель (рукоять, обод,
## струны, рука), анимация замаха и полупрозрачный след удара.

const REST_POS := Vector3(0.31, -0.27, -0.56)
const REST_ROT := Vector3(-8.0, -30.0, 12.0)

var _swinging := false
var _swing_time := 0.0
var _swing_dur := 0.36
var _time := 0.0
var _move_sway := Vector3.ZERO
var _trail: MeshInstance3D
var _trail_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _string_mat: StandardMaterial3D
var _grip_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D
var _sleeve_mat: StandardMaterial3D

func _ready() -> void:
    _make_materials()
    _build_racket()
    position = REST_POS
    rotation_degrees = REST_ROT
    _build_trail()

func _make_materials() -> void:
    _head_mat = StandardMaterial3D.new()
    _head_mat.albedo_color = Color("#d8452f")
    _head_mat.roughness = 0.35
    _head_mat.metallic = 0.25

    _string_mat = StandardMaterial3D.new()
    _string_mat.albedo_color = Color("#f4f1e6")
    _string_mat.roughness = 0.7

    _grip_mat = StandardMaterial3D.new()
    _grip_mat.albedo_color = Color("#1e1e22")
    _grip_mat.roughness = 0.95

    _skin_mat = StandardMaterial3D.new()
    _skin_mat.albedo_color = Color("#e2b48c")
    _skin_mat.roughness = 0.75

    _sleeve_mat = StandardMaterial3D.new()
    _sleeve_mat.albedo_color = Color("#3d6b9e")
    _sleeve_mat.roughness = 0.9

func _build_racket() -> void:
    # Рукоять и обмотка.
    _add_cylinder(Vector3(0, 0.02, 0), Vector3(0, 0.30, 0), 0.016, _grip_mat, 10)
    _add_cylinder(Vector3(0, 0.015, 0), Vector3(0, 0.125, 0), 0.022, _grip_mat, 10)
    # Горловина.
    _add_cylinder(Vector3(-0.004, 0.28, 0), Vector3(-0.077, 0.405, 0), 0.011, _head_mat, 8)
    _add_cylinder(Vector3(0.004, 0.28, 0), Vector3(0.077, 0.405, 0), 0.011, _head_mat, 8)
    # Обод: тор в плоскости XY.
    var torus := TorusMesh.new()
    torus.inner_radius = 0.118
    torus.outer_radius = 0.142
    torus.rings = 40
    torus.ring_segments = 10
    var frame := MeshInstance3D.new()
    frame.name = "Frame"
    frame.mesh = torus
    frame.material_override = _head_mat
    frame.position = Vector3(0, 0.52, 0)
    frame.rotation_degrees = Vector3(90, 0, 0)
    add_child(frame)
    # Струны.
    var a := 0.122
    for k in range(-4, 5):
        var x := 0.0275 * k
        var half := sqrt(maxf(a * a - x * x, 0.0))
        _add_cylinder(Vector3(x, 0.52 - half, 0), Vector3(x, 0.52 + half, 0), 0.0013, _string_mat, 4)
    for k in range(-4, 5):
        var dy := 0.0275 * k
        var half2 := sqrt(maxf(a * a - dy * dy, 0.0))
        _add_cylinder(Vector3(-half2, 0.52 + dy, 0), Vector3(half2, 0.52 + dy, 0), 0.0013, _string_mat, 4)
    # Кисть и предплечье.
    var fist := MeshInstance3D.new()
    var fist_mesh := SphereMesh.new()
    fist_mesh.radius = 0.052
    fist_mesh.height = 0.095
    fist_mesh.radial_segments = 12
    fist_mesh.rings = 6
    fist.mesh = fist_mesh
    fist.material_override = _skin_mat
    fist.position = Vector3(0, 0.015, 0.035)
    add_child(fist)
    _add_cylinder(Vector3(0, -0.01, 0.06), Vector3(0, -0.08, 0.40), 0.042, _skin_mat, 10)
    _add_cylinder(Vector3(0, -0.065, 0.30), Vector3(0, -0.10, 0.52), 0.055, _sleeve_mat, 10)

func _add_cylinder(a: Vector3, b: Vector3, radius: float, mat: Material, sides: int) -> MeshInstance3D:
    var dir := b - a
    var h := dir.length()
    if h < 0.001:
        return null
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = h
    mesh.radial_segments = sides
    mesh.rings = 1
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = (a + b) * 0.5
    var basis := Basis(Quaternion(Vector3.UP, dir.normalized()))
    mi.basis = basis
    add_child(mi)
    return mi

func _build_trail() -> void:
    _trail_mat = StandardMaterial3D.new()
    _trail_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
    _trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    _trail_mat.no_depth_test = true
    var mesh := ArrayMesh.new()
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var center := Vector3(0, 0.52, 0)
    var seg := 26
    var a0 := deg_to_rad(-75.0)
    var a1 := deg_to_rad(75.0)
    for i in range(seg):
        var t0 := a0 + (a1 - a0) * float(i) / float(seg)
        var t1 := a0 + (a1 - a0) * float(i + 1) / float(seg)
        var p00 := center + Vector3(cos(t0), sin(t0), 0) * 0.17
        var p01 := center + Vector3(cos(t0), sin(t0), 0) * 0.66
        var p10 := center + Vector3(cos(t1), sin(t1), 0) * 0.17
        var p11 := center + Vector3(cos(t1), sin(t1), 0) * 0.66
        _trail_vertex(st, p00)
        _trail_vertex(st, p10)
        _trail_vertex(st, p11)
        _trail_vertex(st, p00)
        _trail_vertex(st, p11)
        _trail_vertex(st, p01)
    st.generate_normals()
    mesh = st.commit()
    _trail = MeshInstance3D.new()
    _trail.name = "Trail"
    _trail.mesh = mesh
    _trail.material_override = _trail_mat
    _trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _trail.visible = false
    add_child(_trail)

func _trail_vertex(st: SurfaceTool, p: Vector3) -> void:
    st.set_color(Color(1, 1, 1, 1))
    st.add_vertex(p)

func swing() -> void:
    _swinging = true
    _swing_time = 0.0
    _trail.visible = true

func is_swinging() -> bool:
    return _swinging

func swing_progress() -> float:
    if not _swinging:
        return 0.0
    return clampf(_swing_time / _swing_dur, 0.0, 1.0)

func set_move_sway(v: Vector3) -> void:
    _move_sway = v

func _process(delta: float) -> void:
    _time += delta
    if _swinging:
        _swing_time += delta
        var t := clampf(_swing_time / _swing_dur, 0.0, 1.0)
        var keys := [
            {"t": 0.0, "p": REST_POS, "r": REST_ROT},
            {"t": 0.20, "p": Vector3(0.42, -0.19, -0.50), "r": Vector3(-18, -62, -26)},
            {"t": 0.48, "p": Vector3(-0.02, -0.10, -0.44), "r": Vector3(4, 26, 58)},
            {"t": 0.66, "p": Vector3(-0.24, -0.17, -0.54), "r": Vector3(10, 52, 78)},
            {"t": 1.0, "p": REST_POS, "r": REST_ROT},
        ]
        var pos := REST_POS
        var rot := REST_ROT
        for i in range(keys.size() - 1):
            var k0: Dictionary = keys[i]
            var k1: Dictionary = keys[i + 1]
            if t >= k0.t and t <= k1.t:
                var span: float = k1.t - k0.t
                var u := smoothstep(0.0, 1.0, (t - k0.t) / maxf(span, 0.001))
                pos = (k0.p as Vector3).lerp(k1.p, u)
                rot = (k0.r as Vector3).lerp(k1.r, u)
                break
        position = pos
        rotation_degrees = rot
        var alpha := 0.0
        if t > 0.18 and t < 0.75:
            alpha = sin(PI * clampf((t - 0.18) / 0.57, 0.0, 1.0)) * 0.45
        _trail_mat.albedo_color = Color(1.0, 1.0, 0.92, alpha)
        _trail.visible = alpha > 0.01
        if t >= 1.0:
            _swinging = false
            _trail.visible = false
    else:
        var sway := Vector3(
            sin(_time * 1.6) * 0.006,
            sin(_time * 2.2) * 0.006,
            0.0
        )
        var local := _move_sway * 0.0025
        local.z = 0.0
        position = position.lerp(REST_POS + sway - local, 1.0 - exp(-10.0 * delta))
        rotation_degrees = rotation_degrees.lerp(REST_ROT, 1.0 - exp(-8.0 * delta))
