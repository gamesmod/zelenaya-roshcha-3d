extends Node3D
## Орбитальная камера: SpringArm3D + Camera3D. rig.position = фокус на земле,
## rig.rotation = (pitch, yaw, 0), длина пружины = дистанция.
## WASD двигает фокус, колесо — дистанцию, ПКМ — поворот, F11 — полный экран.

var target := Vector3.ZERO
var yaw := -20.0
var pitch := -45.0
var distance := 450.0
var min_distance := 25.0
var max_distance := 2400.0
var min_pitch := -85.0
var max_pitch := -8.0
var move_speed := 260.0
var _arm: SpringArm3D
var _camera: Camera3D
var _orbiting := false
var _zoom_level := 14.0

func _ready() -> void:
    _arm = SpringArm3D.new()
    _arm.name = "SpringArm"
    _arm.spring_length = distance
    _arm.margin = 0.6
    # Обзорная камера не должна «залипать» на здании, если фокус попал в пятно застройки.
    _arm.collision_mask = 0
    add_child(_arm)
    _camera = Camera3D.new()
    _camera.name = "Camera"
    _camera.current = true
    _camera.fov = 60.0
    _camera.near = 0.5
    _camera.far = 7000.0
    _arm.add_child(_camera)
    position = target
    rotation_degrees = Vector3(pitch, yaw, 0.0)
    _update_zoom_level()

func _process(delta: float) -> void:
    if _orbiting and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        _orbiting = false
    var input := Vector3.ZERO
    if Input.is_action_pressed("move_forward"):
        input.z -= 1.0
    if Input.is_action_pressed("move_back"):
        input.z += 1.0
    if Input.is_action_pressed("move_left"):
        input.x -= 1.0
    if Input.is_action_pressed("move_right"):
        input.x += 1.0
    var speed := move_speed * clampf(distance / 500.0, 0.15, 2.5)
    if Input.is_key_pressed(KEY_SHIFT):
        speed *= 3.0
    if input != Vector3.ZERO:
        input = input.normalized()
        var basis := Basis(Vector3.UP, deg_to_rad(yaw))
        target += basis * input * speed * delta
    var hx := WorldConfig.extent_m.x * 0.5 + 150.0
    var hz := WorldConfig.extent_m.y * 0.5 + 150.0
    target.x = clampf(target.x, -hx, hx)
    target.z = clampf(target.z, -hz, hz)
    var k := 1.0 - exp(-8.0 * delta)
    position = position.lerp(target, k)
    _arm.spring_length = lerpf(_arm.spring_length, distance, 1.0 - exp(-6.0 * delta))
    var rk := 1.0 - exp(-10.0 * delta)
    rotation_degrees = Vector3(
        lerpf(rotation_degrees.x, pitch, rk),
        lerpf(rotation_degrees.y, yaw, rk),
        0.0
    )
    _update_zoom_level()

func _update_zoom_level() -> void:
    # Непрерывный «зум» для LOD: 30 м -> 19, 240 м -> 16, 900 м -> 14.1.
    _zoom_level = clampf(20.0 - log(maxf(distance, 10.0) / 15.0) / log(2.0), 10.0, 20.0)

func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("orbit"):
        _orbiting = true
    elif event.is_action_released("orbit"):
        _orbiting = false
    if _orbiting and event is InputEventMouseMotion:
        var mm := event as InputEventMouseMotion
        yaw -= mm.relative.x * 0.25
        pitch = clampf(pitch - mm.relative.y * 0.25, min_pitch, max_pitch)
    if event is InputEventMouseButton:
        var mb := event as InputEventMouseButton
        if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
            distance = clampf(distance * 0.9, min_distance, max_distance)
        elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            distance = clampf(distance * 1.1, min_distance, max_distance)
    if event is InputEventKey:
        var key := event as InputEventKey
        if key.pressed and not key.echo and key.keycode == KEY_F11:
            var mode := DisplayServer.window_get_mode()
            if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
                DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
            else:
                DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func get_focus_point() -> Vector3:
    return target

func get_zoom_level() -> float:
    return _zoom_level

func get_camera() -> Camera3D:
    return _camera

func focus_on(p: Vector3) -> void:
    target = p

func set_view(new_yaw: float, new_pitch: float, new_distance: float) -> void:
    yaw = new_yaw
    pitch = clampf(new_pitch, min_pitch, max_pitch)
    distance = clampf(new_distance, min_distance, max_distance)
