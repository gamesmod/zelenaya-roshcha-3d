extends CharacterBody3D
## Контроллер героя от первого лица: ходьба, бег, прыжок, обзор мышью,
## теннисная ракетка и отбивание пасхальных яиц.

signal health_changed(hp: float, max_hp: float)
signal hit_taken(egg: Node)
signal reflect_success(egg: Node, perfect: bool)
signal address_hover_changed(card: Dictionary, active: bool)
signal address_opened(card: Dictionary)

const WALK_SPEED := 4.4
const SPRINT_SPEED := 6.9
const ACCEL := 14.0
const AIR_ACCEL := 3.5
const JUMP_SPEED := 5.0
const GRAVITY := 16.0
const MOUSE_SENS := 0.0022
const SWING_COOLDOWN := 0.42
const HIT_RADIUS := 2.1
const INTERACT_DIST := 4.5
const ADDRESS_SIGN_MASK := 16

var game: Node = null
var sfx: Node = null
var health := 100.0
var max_health := 100.0
var camera: Camera3D
var racket: Node3D
var hovered_sign: Node3D = null

var _pitch := 0.0
var _yaw := 0.0
var _bob := 0.0
var _step_timer := 0.0
var _swing_cooldown := 0.0
var _i_frames := 0.0
var _shake := 0.0
var _swing_checked := false
var _spawn_pos := Vector3.ZERO
var _spawn_yaw := 0.0

func _ready() -> void:
    add_to_group("player")
    if _spawn_pos == Vector3.ZERO:
        # Запасная точка — та же улица, что в main.gd, в координатах посёлка.
        _spawn_pos = WorldConfig.village_point(Vector2(30, 63))
        _spawn_pos.y = 0.05
    collision_layer = 4
    collision_mask = 1 | 2 | 8
    var shape := CapsuleShape3D.new()
    shape.radius = 0.38
    shape.height = 1.8
    var col := CollisionShape3D.new()
    col.shape = shape
    col.position = Vector3(0, 0.9, 0)
    add_child(col)

    camera = Camera3D.new()
    camera.name = "Camera"
    camera.fov = 78.0
    camera.near = 0.05
    camera.far = 4000.0
    camera.position = Vector3(0, 1.62, 0)
    add_child(camera)
    camera.current = true

    racket = preload("res://scripts/racket.gd").new()
    racket.name = "Racket"
    camera.add_child(racket)

func set_spawn(pos: Vector3, yaw_deg: float) -> void:
    _spawn_pos = pos
    _spawn_yaw = yaw_deg
    global_position = pos
    _yaw = deg_to_rad(yaw_deg)
    _pitch = -0.02
    rotation.y = _yaw
    camera.rotation.x = _pitch

func reset_player() -> void:
    global_position = _spawn_pos
    velocity = Vector3.ZERO
    _yaw = deg_to_rad(_spawn_yaw)
    _pitch = -0.02
    rotation.y = _yaw
    camera.rotation.x = _pitch
    health = max_health
    _i_frames = 0.0
    _shake = 0.0
    _swing_cooldown = 0.0
    health_changed.emit(health, max_health)

func set_mouse_captured(captured: bool) -> void:
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
    if game == null:
        return
    if event is InputEventKey:
        var key := event as InputEventKey
        if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
            var hud := get_tree().current_scene.get_node_or_null("HUD") if get_tree().current_scene else null
            if hud != null and hud.has_method("is_dialog_open") and hud.is_dialog_open():
                return
            if hud != null and hud.has_method("is_passport_open") and hud.is_passport_open():
                hud.hide_passport()
            elif game.state == "playing":
                game.toggle_pause()
            elif game.state == "paused":
                game.resume()
        if key.pressed and not key.echo and key.keycode == KEY_F11:
            var mode := DisplayServer.window_get_mode()
            if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
                DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
            else:
                DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
        if game.state == "playing" and key.pressed and not key.echo:
            var hud2 := get_tree().current_scene.get_node_or_null("HUD") if get_tree().current_scene else null
            if hud2 != null and hud2.has_method("is_dialog_open") and hud2.is_dialog_open():
                var num := -1
                if key.keycode >= KEY_1 and key.keycode <= KEY_3:
                    num = key.keycode - KEY_1
                elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_3:
                    num = key.physical_keycode - KEY_1
                if num >= 0 and hud2.has_method("choose_dialog_by_index"):
                    hud2.choose_dialog_by_index(num)
                return
            if key.keycode == KEY_E or key.physical_keycode == KEY_E \
                    or Input.is_action_just_pressed("interact"):
                _try_open_address_sign()
        return
    if game.state != "playing":
        return
    if game.has_method("is_dialog_open") and game.is_dialog_open():
        return
    if event is InputEventMouseMotion:
        var mm := event as InputEventMouseMotion
        _yaw -= mm.relative.x * MOUSE_SENS
        _pitch = clampf(_pitch - mm.relative.y * MOUSE_SENS, deg_to_rad(-85.0), deg_to_rad(85.0))
        rotation.y = _yaw
        camera.rotation.x = _pitch
    elif event is InputEventMouseButton:
        var mb := event as InputEventMouseButton
        if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
            _start_swing()

func _start_swing() -> void:
    if _swing_cooldown > 0.0 or game == null or game.state != "playing":
        return
    _swing_cooldown = SWING_COOLDOWN
    _swing_checked = false
    racket.swing()
    if sfx:
        sfx.play("swing", -4.0, randf_range(0.92, 1.08))

func _physics_process(delta: float) -> void:
    _swing_cooldown = maxf(0.0, _swing_cooldown - delta)
    _i_frames = maxf(0.0, _i_frames - delta)
    if game == null:
        return
    if game.state != "playing":
        velocity = Vector3.ZERO
        _set_hovered_sign(null)
        return
    _update_address_hover()
    var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    var basis := Basis(Vector3.UP, _yaw)
    var wish := basis * Vector3(input.x, 0.0, input.y)
    if wish.length() > 1.0:
        wish = wish.normalized()
    var sprinting := Input.is_key_pressed(KEY_SHIFT) and input.y < -0.1
    var speed := SPRINT_SPEED if sprinting else WALK_SPEED
    var target := wish * speed
    var accel := ACCEL if is_on_floor() else AIR_ACCEL
    var k := 1.0 - exp(-accel * delta)
    velocity.x = lerpf(velocity.x, target.x, k)
    velocity.z = lerpf(velocity.z, target.z, k)
    if is_on_floor():
        if velocity.y < 0.0:
            velocity.y = -0.5
        if Input.is_key_pressed(KEY_SPACE):
            velocity.y = JUMP_SPEED
    else:
        velocity.y -= GRAVITY * delta
    move_and_slide()
    # Границы посёлка: те же ±315/±215 м в «координатах посёлка»,
    # переведённые в локальные координаты рамки.
    var o := WorldConfig.village_point(Vector2.ZERO)
    var hx := 315.0
    var hz := 215.0
    var pos := global_position
    pos.x = clampf(pos.x, o.x - hx, o.x + hx)
    pos.z = clampf(pos.z, o.z - hz, o.z + hz)
    if pos != global_position:
        global_position = pos
    # Шаги.
    var planar := Vector2(velocity.x, velocity.z).length()
    if is_on_floor() and planar > 0.6:
        _step_timer -= delta * planar
        if _step_timer <= 0.0:
            _step_timer = 2.2
            if sfx:
                sfx.play("step", -20.0, randf_range(0.85, 1.15))
    else:
        _step_timer = minf(_step_timer, 0.4)

func _process(delta: float) -> void:
    if game == null:
        return
    # Покачивание камеры.
    var planar := Vector2(velocity.x, velocity.z).length()
    if game.state == "playing" and is_on_floor() and planar > 0.5:
        _bob += delta * planar * 1.7
        camera.position.y = 1.62 + sin(_bob) * 0.032
        camera.position.x = sin(_bob * 0.5) * 0.018
    else:
        camera.position.y = lerpf(camera.position.y, 1.62, 1.0 - exp(-8.0 * delta))
        camera.position.x = lerpf(camera.position.x, 0.0, 1.0 - exp(-8.0 * delta))
    _shake = maxf(0.0, _shake - delta * 2.2)
    if _shake > 0.0:
        var s := _shake * 0.06
        camera.position += Vector3(randf_range(-s, s), randf_range(-s, s), 0)
        camera.rotation.z = randf_range(-s, s) * 0.6
    else:
        camera.rotation.z = lerpf(camera.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))
    racket.set_move_sway(Vector3(velocity.x, 0.0, velocity.z))
    # Окно удара ракеткой.
    if racket.is_swinging():
        var p: float = racket.swing_progress()
        if p >= 0.25 and p <= 0.72:
            _check_hit()

func _check_hit() -> void:
    var forward := -camera.global_transform.basis.z
    var center := camera.global_position + forward * 1.15 + Vector3.DOWN * 0.05
    var best_thrower := _aimed_thrower(forward)
    var eggs := get_tree().get_nodes_in_group("eggs")
    for egg in eggs:
        if egg.reflected:
            continue
        var d: float = egg.global_position.distance_to(center)
        if d > HIT_RADIUS:
            continue
        var dir := forward
        if best_thrower != null:
            dir = (best_thrower.global_position + Vector3(0, 1.15, 0) - egg.global_position).normalized()
        egg.reflect(dir)
        var perfect: bool = egg.global_position.distance_to(camera.global_position) < 1.05
        if sfx:
            sfx.play("hit", -1.0, randf_range(0.95, 1.1))
        reflect_success.emit(egg, perfect)

func _aimed_thrower(forward: Vector3) -> Node3D:
    var best: Node3D = null
    var best_angle := deg_to_rad(7.0)
    for t in get_tree().get_nodes_in_group("throwers"):
        if t.is_defeated():
            continue
        var chest: Vector3 = t.global_position + Vector3(0, 1.15, 0)
        var dir := (chest - camera.global_position)
        var dist := dir.length()
        if dist > 55.0:
            continue
        var angle := forward.angle_to(dir.normalized())
        if angle < best_angle:
            best_angle = angle
            best = t
    return best

func take_egg_hit(egg: Node) -> void:
    if game == null or game.state != "playing":
        return
    if _i_frames > 0.0:
        return
    var dmg := float(egg.damage) if egg != null else 12.0
    if dmg <= 0.0:
        return
    _i_frames = 0.75
    health = maxf(0.0, health - dmg)
    _shake = 1.0
    if sfx:
        sfx.play("damage", -2.0, randf_range(0.9, 1.1))
    health_changed.emit(health, max_health)
    hit_taken.emit(egg)
    if game.has_method("on_player_hit"):
        game.on_player_hit(egg)
    if health <= 0.0:
        game.player_died()

func heal(amount: float) -> void:
    health = clampf(health + amount, 0.0, max_health)
    health_changed.emit(health, max_health)

func is_alive() -> bool:
    return health > 0.0

func _update_address_hover() -> void:
    if camera == null:
        _set_hovered_sign(null)
        return
    var from := camera.global_position
    var to := from - camera.global_transform.basis.z * INTERACT_DIST
    var space := get_world_3d().direct_space_state
    var query := PhysicsRayQueryParameters3D.create(from, to, ADDRESS_SIGN_MASK)
    query.collide_with_areas = false
    var hit := space.intersect_ray(query)
    if hit.is_empty():
        _set_hovered_sign(null)
        return
    var col: Object = hit.get("collider")
    if col is Node3D and (col as Node3D).is_in_group("address_signs"):
        _set_hovered_sign(col as Node3D)
    else:
        _set_hovered_sign(null)

func _set_hovered_sign(sign: Node3D) -> void:
    if hovered_sign == sign:
        return
    hovered_sign = sign
    if sign != null and sign.has_meta("passport_card"):
        address_hover_changed.emit(sign.get_meta("passport_card"), true)
    else:
        address_hover_changed.emit({}, false)

func _try_open_address_sign() -> void:
    if hovered_sign == null or not hovered_sign.has_meta("passport_card"):
        return
    var card: Dictionary = hovered_sign.get_meta("passport_card")
    address_opened.emit(card)
