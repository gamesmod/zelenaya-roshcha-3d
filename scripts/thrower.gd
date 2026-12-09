extends CharacterBody3D
## Житель посёлка, который кидает в игрока пасхальные яйца. Низкополигональная
## модель собирается процедурно; у части персонажей — заячьи ушки.

signal defeated(thrower: Node3D)
signal thrown(egg: Node)

const COAT_COLORS := [
    Color("#c94f3d"), Color("#3d6bb0"), Color("#4f9a5d"), Color("#e0b23c"),
    Color("#8a56b0"), Color("#d97a33"), Color("#3f9a96"), Color("#b04f7a"),
]
const PANTS_COLORS := [
    Color("#37404f"), Color("#4a3f35"), Color("#2f3b33"), Color("#54485a"),
]
const HAT_COLORS := [
    Color("#4a3f35"), Color("#37404f"), Color("#6b4a3a"), Color("#2f4a3a"),
]
const EGG_COLORS := [
    Color("#d8452f"), Color("#2f6fd0"), Color("#3f9e57"),
    Color("#e0b53a"), Color("#8a4fb5"), Color("#e07a2f"),
]

var game: Node = null
var player: Node3D = null
var defeated_flag := false
var throws := 0
var throw_interval := 3.0
var aim_time := 0.8
var force_bunny := false

var _state := "idle"
var _timer := 1.5
var _time := 0.0
var _anchor := Vector3.ZERO
var _strafe_dir := Vector3.RIGHT
var _strafe_amp := 1.4
var _model: Node3D
var _right_arm: Node3D
var _left_arm: Node3D
var _hand: Node3D
var _alert: Label3D
var _arm_tween: Tween
var _coat := Color("#c94f3d")
var _pants := Color("#37404f")
var _hat := Color("#4a3f35")
var _bunny := false
var _sfx: Node = null

func _ready() -> void:
    add_to_group("throwers")
    set_meta("interact_kind", "talk")
    set_meta("interact_label", "житель")
    _anchor = global_position
    _coat = COAT_COLORS[randi() % COAT_COLORS.size()]
    _pants = PANTS_COLORS[randi() % PANTS_COLORS.size()]
    _hat = HAT_COLORS[randi() % HAT_COLORS.size()]
    _bunny = force_bunny or randf() < 0.55
    _strafe_dir = Vector3.RIGHT.rotated(Vector3.UP, randf_range(-0.6, 0.6))
    _strafe_amp = randf_range(0.8, 2.0)
    _build_collision()
    _build_model()
    _build_alert()
    scale = Vector3(0.01, 0.01, 0.01)
    var tween := create_tween()
    tween.tween_property(self, "scale", Vector3(1.08, 0.92, 1.08), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
    tween.tween_property(self, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_SINE)

func talk_line() -> String:
    var lines := [
        "Не подходи. Яйца у меня не для омлета.",
        "Отбивай ракеткой, если руки помнят.",
        "Это наш двор. Пасха ещё не кончилась.",
    ]
    var i := int(get_meta("talk_i", 0))
    set_meta("talk_i", (i + 1) % lines.size())
    return lines[i]

func setup(game_node: Node, player_node: Node3D, interval: float, aim: float) -> void:
    game = game_node
    player = player_node
    throw_interval = interval
    aim_time = aim
    _sfx = game_node.sfx
    _anchor = global_position
    _timer = randf_range(0.8, 2.0)

func _build_collision() -> void:
    collision_layer = 8
    collision_mask = 1 | 2 | 4
    var shape := CapsuleShape3D.new()
    shape.radius = 0.32
    shape.height = 1.75
    var col := CollisionShape3D.new()
    col.shape = shape
    col.position = Vector3(0, 0.875, 0)
    add_child(col)

func _build_model() -> void:
    _model = Node3D.new()
    _model.name = "Model"
    add_child(_model)

    var skin := StandardMaterial3D.new()
    skin.albedo_color = Color("#e3b68f")
    skin.roughness = 0.8
    var coat_mat := StandardMaterial3D.new()
    coat_mat.albedo_color = _coat
    coat_mat.roughness = 0.9
    var pants_mat := StandardMaterial3D.new()
    pants_mat.albedo_color = _pants
    pants_mat.roughness = 0.95
    var hat_mat := StandardMaterial3D.new()
    hat_mat.albedo_color = _hat
    hat_mat.roughness = 0.9
    var boot_mat := StandardMaterial3D.new()
    boot_mat.albedo_color = Color("#2a2622")
    boot_mat.roughness = 1.0

    for sx in [-1.0, 1.0]:
        _add_capsule(_model, Vector3(0.115 * sx, 0.38, 0), 0.075, 0.62, pants_mat)
        _add_box(_model, Vector3(0.115 * sx, 0.07, -0.04), Vector3(0.15, 0.12, 0.28), boot_mat)

    _add_capsule(_model, Vector3(0, 1.02, 0), 0.21, 0.66, coat_mat)
    _add_cylinder(_model, Vector3(0, 0.76, 0), 0.205, 0.07, boot_mat, 14)
    _add_sphere(_model, Vector3(0, 1.47, 0), 0.135, skin)

    var eye_mat := StandardMaterial3D.new()
    eye_mat.albedo_color = Color("#151515")
    eye_mat.roughness = 0.4
    for sx in [-1.0, 1.0]:
        _add_sphere(_model, Vector3(0.048 * sx, 1.50, -0.122), 0.018, eye_mat)
    var nose_mat := StandardMaterial3D.new()
    nose_mat.albedo_color = Color("#cf9d78")
    _add_sphere(_model, Vector3(0, 1.455, -0.135), 0.023, nose_mat)

    _add_cylinder(_model, Vector3(0, 1.605, 0), 0.15, 0.085, hat_mat, 16)
    _add_cylinder(_model, Vector3(0, 1.565, 0), 0.205, 0.018, hat_mat, 18)

    if _bunny:
        var fur := StandardMaterial3D.new()
        fur.albedo_color = Color("#f4f0e6")
        fur.roughness = 0.85
        var pink := StandardMaterial3D.new()
        pink.albedo_color = Color("#e8a3b3")
        pink.roughness = 0.8
        for sx in [-1.0, 1.0]:
            var ear := _add_sphere(_model, Vector3(0.055 * sx, 1.80, 0.01), 0.05, fur)
            ear.scale = Vector3(0.85, 3.6, 0.55)
            ear.rotation_degrees.z = -8.0 * sx
            var inner := _add_sphere(_model, Vector3(0.055 * sx, 1.80, -0.026), 0.034, pink)
            inner.scale = Vector3(0.7, 3.1, 0.35)
            inner.rotation_degrees.z = -8.0 * sx

    _right_arm = Node3D.new()
    _right_arm.name = "RightArm"
    _right_arm.position = Vector3(0.25, 1.22, 0)
    _model.add_child(_right_arm)
    _add_capsule(_right_arm, Vector3(0, -0.27, 0), 0.062, 0.5, coat_mat)
    _add_sphere(_right_arm, Vector3(0, -0.54, 0), 0.06, skin)
    _hand = Node3D.new()
    _hand.name = "Hand"
    _hand.position = Vector3(0, -0.56, 0)
    _right_arm.add_child(_hand)

    _left_arm = Node3D.new()
    _left_arm.name = "LeftArm"
    _left_arm.position = Vector3(-0.25, 1.22, 0)
    _model.add_child(_left_arm)
    _add_capsule(_left_arm, Vector3(0, -0.27, 0), 0.062, 0.5, coat_mat)
    _add_sphere(_left_arm, Vector3(0, -0.54, 0), 0.06, skin)
    _build_basket(_left_arm, Vector3(0, -0.62, 0.02))

func _build_basket(parent: Node3D, pos: Vector3) -> void:
    ## Плетёная корзинка с пасхальными яйцами в левой руке — примета праздника.
    var basket := Node3D.new()
    basket.name = "Basket"
    basket.position = pos
    parent.add_child(basket)
    var wicker := StandardMaterial3D.new()
    wicker.albedo_color = Color("#9a6b3f")
    wicker.roughness = 1.0
    var body := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = 0.115
    mesh.bottom_radius = 0.085
    mesh.height = 0.16
    mesh.radial_segments = 12
    body.mesh = mesh
    body.material_override = wicker
    basket.add_child(body)
    var handle := MeshInstance3D.new()
    var torus := TorusMesh.new()
    torus.inner_radius = 0.09
    torus.outer_radius = 0.115
    torus.rings = 14
    torus.ring_segments = 5
    handle.mesh = torus
    handle.material_override = wicker
    handle.rotation_degrees.x = 90.0
    handle.position = Vector3(0, 0.06, 0)
    basket.add_child(handle)
    for i in range(3):
        var em := StandardMaterial3D.new()
        em.albedo_color = EGG_COLORS[(i * 2 + 1) % EGG_COLORS.size()]
        em.roughness = 0.35
        var egg := MeshInstance3D.new()
        var sp := SphereMesh.new()
        sp.radius = 0.045
        sp.height = 0.065
        sp.radial_segments = 10
        sp.rings = 6
        egg.mesh = sp
        egg.material_override = em
        egg.position = Vector3(cos(i * 2.1) * 0.05, 0.075, sin(i * 2.1) * 0.05)
        egg.rotation_degrees.z = -12.0 + i * 12.0
        basket.add_child(egg)

func _build_alert() -> void:
    _alert = Label3D.new()
    _alert.text = "!"
    _alert.font = load("res://fonts/DejaVuSans-Bold.ttf")
    _alert.font_size = 64
    _alert.pixel_size = 0.0042
    _alert.outline_size = 12
    _alert.modulate = Color("#ffd54a")
    _alert.outline_modulate = Color("#3a2200")
    _alert.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    _alert.no_depth_test = true
    _alert.position = Vector3(0, 1.98, 0)
    _alert.visible = false
    add_child(_alert)

func _add_capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
    var mesh := CapsuleMesh.new()
    mesh.radius = radius
    mesh.height = height
    mesh.radial_segments = 10
    mesh.rings = 4
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = pos
    parent.add_child(mi)
    return mi

func _add_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mesh.radial_segments = 12
    mesh.rings = 6
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = pos
    parent.add_child(mi)
    return mi

func _add_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, sides: int) -> MeshInstance3D:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = sides
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = pos
    parent.add_child(mi)
    return mi

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = pos
    parent.add_child(mi)
    return mi

func _physics_process(delta: float) -> void:
    if game == null or player == null or game.state != "playing":
        return
    _time += delta
    if defeated_flag:
        return
    var to_player := player.global_position - global_position
    to_player.y = 0.0
    var dist := to_player.length()
    if dist > 0.01:
        var target_yaw := atan2(-to_player.x, -to_player.z)
        _model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, 1.0 - exp(-6.0 * delta))
    # Лёгкое переступание вбок.
    var strafe := _strafe_dir * sin(_time * 0.55) * _strafe_amp
    var target := _anchor + strafe
    var move := target - global_position
    move.y = 0.0
    velocity.x = move.x * 1.2
    velocity.z = move.z * 1.2
    velocity.y -= 18.0 * delta
    move_and_slide()
    # Покачивание корпуса.
    _model.position.y = sin(_time * 2.1) * 0.012
    _left_arm.rotation.x = sin(_time * 1.7) * 0.08
    if _state != "aim" and _state != "throw":
        _right_arm.rotation.x = sin(_time * 1.5 + 1.0) * 0.08
    _timer -= delta
    match _state:
        "idle":
            _alert.visible = false
            if _timer <= 0.0:
                if dist < 48.0 and dist > 2.0 and _line_of_sight():
                    _state = "aim"
                    _timer = aim_time
                    _alert.visible = true
                    if _arm_tween:
                        _arm_tween.kill()
                    _arm_tween = create_tween()
                    _arm_tween.tween_property(_right_arm, "rotation:x", -0.65, aim_time * 0.8).set_trans(Tween.TRANS_SINE)
                else:
                    _timer = randf_range(0.6, 1.2)
        "aim":
            if _timer <= 0.0:
                _state = "throw"
                _throw()
                _state = "cooldown"
                _timer = throw_interval * randf_range(0.85, 1.15)
        "cooldown":
            _alert.visible = false
            if _timer <= 0.0:
                _state = "idle"
                _timer = randf_range(0.6, 1.6)

func _line_of_sight() -> bool:
    var space := get_world_3d().direct_space_state
    var from := global_position + Vector3(0, 1.5, 0)
    var to := player.global_position + Vector3(0, 1.2, 0)
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
    query.collide_with_areas = false
    var hit := space.intersect_ray(query)
    return hit.is_empty()

func _throw() -> void:
    if _hand == null:
        return
    var spawn := _hand.global_position
    var target := player.global_position + Vector3(0, 1.15, 0)
    target += Vector3(randf_range(-0.55, 0.55), randf_range(-0.25, 0.35), randf_range(-0.55, 0.55))
    var d := target - spawn
    var dist := d.length()
    var flight := clampf(dist / 18.0, 0.85, 1.75)
    var g := Vector3(0, -9.8, 0)
    var v := (d - 0.5 * g * flight * flight) / flight
    var egg := preload("res://scripts/egg.gd").new()
    get_tree().current_scene.add_child(egg)
    egg.global_position = spawn
    egg.setup(v, EGG_COLORS[randi() % EGG_COLORS.size()], self, game)
    throws += 1
    thrown.emit(egg)
    if _sfx:
        _sfx.play_at("throw", spawn, player.global_position, -10.0, randf_range(0.9, 1.1))
    if _arm_tween:
        _arm_tween.kill()
    _right_arm.rotation.x = -0.65
    _arm_tween = create_tween()
    _arm_tween.tween_property(_right_arm, "rotation:x", 1.95, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
    _arm_tween.tween_property(_right_arm, "rotation:x", 0.0, 0.45).set_trans(Tween.TRANS_SINE)

func take_egg_hit(_egg: Node) -> void:
    if defeated_flag:
        return
    defeated_flag = true
    collision_layer = 0
    collision_mask = 0
    _alert.visible = false
    if _sfx:
        _sfx.play_at("defeat", global_position, player.global_position if player else global_position, -2.0, randf_range(0.9, 1.15))
    var tween := create_tween()
    tween.set_parallel(true)
    tween.tween_property(_model, "rotation:z", deg_to_rad(82.0), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
    tween.tween_property(_model, "position:y", -0.25, 0.45)
    tween.tween_property(self, "scale", Vector3(0.7, 0.7, 0.7), 0.5)
    tween.chain().tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.35)
    tween.chain().tween_callback(queue_free)
    defeated.emit(self)

func is_defeated() -> bool:
    return defeated_flag
