extends CharacterBody3D
## Житель посёлка, который кидает в игрока пасхальные яйца. Низкополигональная
## модель собирается процедурно по типу (женщина/мужчина/ребёнок/старики);
## у части персонажей — заячьи ушки. Перед броском — диалог: тег ответа
## игрока задаёт тип яйца (см. data/npc_dialog.json).

signal defeated(thrower: Node3D)
signal thrown(egg: Node)
signal dialog_requested(thrower: Node3D, prompt: Dictionary)
signal dialog_finished(thrower: Node3D, reply_tag: String)

const EGG_COLORS := [
    Color("#d8452f"), Color("#2f6fd0"), Color("#3f9e57"),
    Color("#e0b53a"), Color("#8a4fb5"), Color("#e07a2f"),
]
const ROTTEN_EGG_COLORS := [
    Color("#6b7a3a"), Color("#8a7a40"), Color("#5a6830"), Color("#9a8a4a"),
]

## Тип жителя: см. CharacterTypes.Kind. Задаётся сценой/скриптом варианта.
@export_enum("woman", "man", "child", "elderly") var character_id: String = "man"
@export var force_bunny := false

var character_kind: int = CharacterTypes.Kind.MAN
var game: Node = null
var player: Node3D = null
var defeated_flag := false
var throws := 0
var throw_interval := 3.0
var aim_time := 0.8
var egg_damage := 12.0
var egg_breaks_on_player := true
var egg_is_rotten := false
## Тег ответа игрока из диалога; яйцо выбирается по нему, не случайно.
var reply_tag := ""
var allow_throw := true
var dialog_done := false

var _profile: Dictionary = {}
var _state := "idle"
var _timer := 1.5
var _time := 0.0
var _anchor := Vector3.ZERO
var _strafe_dir := Vector3.RIGHT
var _strafe_amp := 1.4
var _strafe_speed := 1.2
var _strafe_freq := 0.55
var _aim_spread := 0.55
var _model: Node3D
var _right_arm: Node3D
var _left_arm: Node3D
var _hand: Node3D
var _alert: Label3D
var _speech: Label3D
var _arm_tween: Tween
var _speech_tween: Tween
var _coat := Color("#c94f3d")
var _pants := Color("#37404f")
var _hat := Color("#4a3f35")
var _bunny := false
var _sfx: Node = null
var _body_scale := 1.0
var _stoop := 0.0
var _dialog_prompt: Dictionary = {}

func _ready() -> void:
    add_to_group("throwers")
    set_meta("interact_kind", "talk")
    set_meta("interact_label", "житель")
    character_kind = CharacterTypes.kind_from_id(character_id)
    _apply_profile(CharacterTypes.profile(character_kind))
    _anchor = global_position
    _strafe_dir = Vector3.RIGHT.rotated(Vector3.UP, randf_range(-0.6, 0.6))
    _build_collision()
    _build_model()
    _build_alert()
    _build_speech()
    var target_scale := Vector3.ONE * _body_scale
    scale = Vector3(0.01, 0.01, 0.01)
    var tween := create_tween()
    tween.tween_property(self, "scale", target_scale * Vector3(1.08, 0.92, 1.08), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
    tween.tween_property(self, "scale", target_scale, 0.18).set_trans(Tween.TRANS_SINE)

func _apply_profile(p: Dictionary) -> void:
    _profile = p
    var coats: Array = p.get("coat_colors", [Color("#c94f3d")])
    var pants: Array = p.get("pants_colors", [Color("#37404f")])
    var hats: Array = p.get("hat_colors", [Color("#4a3f35")])
    _coat = coats[randi() % coats.size()]
    _pants = pants[randi() % pants.size()]
    _hat = hats[randi() % hats.size()]
    _bunny = force_bunny or randf() < float(p.get("bunny_chance", 0.55))
    _strafe_amp = randf_range(0.8, 2.0) * float(p.get("strafe_amp_mul", 1.0))
    _strafe_speed = float(p.get("strafe_speed", 1.2))
    _strafe_freq = float(p.get("strafe_freq", 0.55))
    _aim_spread = float(p.get("aim_spread", 0.55))
    _body_scale = float(p.get("body_scale", 1.0))
    _stoop = float(p.get("stoop", 0.0))
    egg_damage = float(p.get("egg_damage", 12.0))
    egg_breaks_on_player = bool(p.get("egg_breaks_on_player", true))
    egg_is_rotten = bool(p.get("egg_is_rotten", false))
    _dialog_prompt = CharacterTypes.dialog_for(character_kind)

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
    var imul := float(_profile.get("throw_interval_mul", 1.0)) if not _profile.is_empty() else 1.0
    var amul := float(_profile.get("aim_mul", 1.0)) if not _profile.is_empty() else 1.0
    throw_interval = interval * imul
    aim_time = aim * amul
    _sfx = game_node.sfx
    _anchor = global_position
    _timer = randf_range(0.8, 2.0)
    reply_tag = ""
    dialog_done = false
    allow_throw = true

func apply_player_reply(tag: String) -> void:
    ## Игрок ответил в диалоге — фиксируем тип яйца по тегу реплики.
    if defeated_flag:
        return
    reply_tag = tag
    dialog_done = true
    var egg_rule := CharacterTypes.resolve_egg(character_kind, tag)
    egg_damage = float(egg_rule.get("damage", egg_damage))
    egg_breaks_on_player = bool(egg_rule.get("breaks_on_player", egg_breaks_on_player))
    egg_is_rotten = bool(egg_rule.get("rotten", false))
    allow_throw = bool(egg_rule.get("throw", true))
    dialog_finished.emit(self, tag)
    if _state == "dialog":
        if allow_throw:
            _state = "aim"
            _timer = aim_time
            _alert.visible = true
            if _arm_tween:
                _arm_tween.kill()
            _arm_tween = create_tween()
            _arm_tween.tween_property(_right_arm, "rotation:x", -0.65, aim_time * 0.8).set_trans(Tween.TRANS_SINE)
        else:
            # Старики после «Воистину воскресе» — без броска (мирный исход).
            _show_speech_text("Воистину воскресе, родной…")
            _alert.visible = false
            _state = "peaceful"
            _timer = throw_interval * 1.4
    if game != null and game.has_method("on_npc_dialog_reply"):
        game.on_npc_dialog_reply(self, tag, egg_rule)

func _build_collision() -> void:
    collision_layer = 8
    collision_mask = 1 | 2 | 4
    var shape := CapsuleShape3D.new()
    shape.radius = float(_profile.get("capsule_radius", 0.32))
    shape.height = float(_profile.get("capsule_height", 1.75))
    var col := CollisionShape3D.new()
    col.shape = shape
    col.position = Vector3(0, shape.height * 0.5, 0)
    add_child(col)

func _build_model() -> void:
    _model = Node3D.new()
    _model.name = "Model"
    add_child(_model)
    if _stoop > 0.0:
        _model.rotation.x = _stoop

    var skin_col: Color = _profile.get("skin", Color("#e3b68f"))
    var skin := StandardMaterial3D.new()
    skin.albedo_color = skin_col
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
    boot_mat.albedo_color = _profile.get("boot_color", Color("#2a2622"))
    boot_mat.roughness = 1.0

    var is_child := character_kind == CharacterTypes.Kind.CHILD
    var leg_y := 0.38 if not is_child else 0.28
    var leg_h := 0.62 if not is_child else 0.42
    var torso_y := 1.02 if not is_child else 0.72
    var torso_h := 0.66 if not is_child else 0.48
    var belt_y := 0.76 if not is_child else 0.52
    var head_y := 1.47 if not is_child else 1.05
    var hat_y := 1.605 if not is_child else 1.16
    var brim_y := 1.565 if not is_child else 1.13
    var arm_y := 1.22 if not is_child else 0.88
    var eye_y := 1.50 if not is_child else 1.08
    var nose_y := 1.455 if not is_child else 1.04

    for sx in [-1.0, 1.0]:
        _add_capsule(_model, Vector3(0.115 * sx, leg_y, 0), 0.075 if not is_child else 0.055, leg_h, pants_mat)
        _add_box(_model, Vector3(0.115 * sx, 0.07, -0.04), Vector3(0.15, 0.12, 0.28) if not is_child else Vector3(0.12, 0.1, 0.22), boot_mat)

    if bool(_profile.get("has_skirt", false)):
        var skirt := StandardMaterial3D.new()
        skirt.albedo_color = _coat.darkened(0.08)
        skirt.roughness = 0.92
        _add_cylinder(_model, Vector3(0, 0.62, 0), 0.28, 0.55, skirt, 14)
    _add_capsule(_model, Vector3(0, torso_y, 0), 0.21 if not is_child else 0.16, torso_h, coat_mat)
    if bool(_profile.get("has_apron", false)):
        var apron := StandardMaterial3D.new()
        apron.albedo_color = Color("#efe6d4")
        apron.roughness = 0.95
        _add_box(_model, Vector3(0, 0.95, -0.16), Vector3(0.28, 0.42, 0.04), apron)
    if bool(_profile.get("has_vest", false)):
        var vest := StandardMaterial3D.new()
        vest.albedo_color = Color("#5a4a38")
        vest.roughness = 0.9
        _add_box(_model, Vector3(0, torso_y, -0.02), Vector3(0.38, torso_h * 0.7, 0.28), vest)
    _add_cylinder(_model, Vector3(0, belt_y, 0), 0.205 if not is_child else 0.15, 0.07, boot_mat, 14)
    _add_sphere(_model, Vector3(0, head_y, 0), 0.135 if not is_child else 0.11, skin)

    var eye_mat := StandardMaterial3D.new()
    eye_mat.albedo_color = Color("#151515")
    eye_mat.roughness = 0.4
    for sx in [-1.0, 1.0]:
        _add_sphere(_model, Vector3(0.048 * sx, eye_y, -0.122 if not is_child else -0.1), 0.018 if not is_child else 0.014, eye_mat)
    var nose_mat := StandardMaterial3D.new()
    nose_mat.albedo_color = skin_col.darkened(0.08)
    _add_sphere(_model, Vector3(0, nose_y, -0.135 if not is_child else -0.11), 0.023 if not is_child else 0.018, nose_mat)

    if bool(_profile.get("gray_hair", false)):
        var hair := StandardMaterial3D.new()
        hair.albedo_color = Color("#c8c4bc")
        hair.roughness = 0.85
        _add_sphere(_model, Vector3(0, head_y + 0.04, 0.02), 0.14, hair)

    if bool(_profile.get("has_ushanka", false)):
        _add_cylinder(_model, Vector3(0, hat_y, 0), 0.16, 0.12, hat_mat, 16)
        for sx in [-1.0, 1.0]:
            _add_box(_model, Vector3(0.16 * sx, hat_y - 0.02, 0), Vector3(0.08, 0.14, 0.12), hat_mat)
    elif bool(_profile.get("has_beanie", false)):
        _add_sphere(_model, Vector3(0, hat_y + 0.02, 0), 0.13, hat_mat)
    elif bool(_profile.get("has_shawl", false)):
        var shawl := StandardMaterial3D.new()
        shawl.albedo_color = _hat
        shawl.roughness = 0.95
        _add_cylinder(_model, Vector3(0, hat_y - 0.04, 0), 0.17, 0.06, shawl, 14)
        _add_box(_model, Vector3(0, torso_y - 0.05, 0.02), Vector3(0.42, 0.35, 0.32), shawl)
    else:
        _add_cylinder(_model, Vector3(0, hat_y, 0), 0.15, 0.085, hat_mat, 16)
        _add_cylinder(_model, Vector3(0, brim_y, 0), 0.205, 0.018, hat_mat, 18)

    if bool(_profile.get("has_scarf", false)):
        var scarf := StandardMaterial3D.new()
        scarf.albedo_color = Color("#c94545")
        scarf.roughness = 0.9
        _add_torus_approx(_model, Vector3(0, head_y - 0.12, 0), 0.12, 0.035, scarf)

    if _bunny:
        var fur := StandardMaterial3D.new()
        fur.albedo_color = Color("#f4f0e6")
        fur.roughness = 0.85
        var pink := StandardMaterial3D.new()
        pink.albedo_color = Color("#e8a3b3")
        pink.roughness = 0.8
        var ear_y := hat_y + 0.2
        for sx in [-1.0, 1.0]:
            var ear := _add_sphere(_model, Vector3(0.055 * sx, ear_y, 0.01), 0.05, fur)
            ear.scale = Vector3(0.85, 3.6, 0.55)
            ear.rotation_degrees.z = -8.0 * sx
            var inner := _add_sphere(_model, Vector3(0.055 * sx, ear_y, -0.026), 0.034, pink)
            inner.scale = Vector3(0.7, 3.1, 0.35)
            inner.rotation_degrees.z = -8.0 * sx

    _right_arm = Node3D.new()
    _right_arm.name = "RightArm"
    _right_arm.position = Vector3(0.25 if not is_child else 0.18, arm_y, 0)
    _model.add_child(_right_arm)
    var arm_h := 0.5 if not is_child else 0.36
    _add_capsule(_right_arm, Vector3(0, -arm_h * 0.54, 0), 0.062 if not is_child else 0.045, arm_h, coat_mat)
    _add_sphere(_right_arm, Vector3(0, -arm_h * 1.08, 0), 0.06 if not is_child else 0.045, skin)
    _hand = Node3D.new()
    _hand.name = "Hand"
    _hand.position = Vector3(0, -arm_h * 1.12, 0)
    _right_arm.add_child(_hand)

    _left_arm = Node3D.new()
    _left_arm.name = "LeftArm"
    _left_arm.position = Vector3(-0.25 if not is_child else -0.18, arm_y, 0)
    _model.add_child(_left_arm)
    _add_capsule(_left_arm, Vector3(0, -arm_h * 0.54, 0), 0.062 if not is_child else 0.045, arm_h, coat_mat)
    _add_sphere(_left_arm, Vector3(0, -arm_h * 1.08, 0), 0.06 if not is_child else 0.045, skin)
    _build_basket(_left_arm, Vector3(0, -arm_h * 1.24, 0.02))

    if bool(_profile.get("has_cane", false)):
        var cane_mat := StandardMaterial3D.new()
        cane_mat.albedo_color = Color("#6b4a2a")
        cane_mat.roughness = 0.85
        _add_cylinder(_left_arm, Vector3(-0.08, -0.85, 0.08), 0.02, 1.1, cane_mat, 8)

func _add_torus_approx(parent: Node3D, pos: Vector3, radius: float, thick: float, mat: Material) -> void:
    var mi := MeshInstance3D.new()
    var torus := TorusMesh.new()
    torus.inner_radius = radius - thick
    torus.outer_radius = radius
    torus.rings = 12
    torus.ring_segments = 8
    mi.mesh = torus
    mi.material_override = mat
    mi.position = pos
    mi.rotation_degrees.x = 90.0
    parent.add_child(mi)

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
    var colors := ROTTEN_EGG_COLORS if egg_is_rotten else EGG_COLORS
    for i in range(3):
        var em := StandardMaterial3D.new()
        em.albedo_color = colors[(i * 2 + 1) % colors.size()]
        em.roughness = 0.55 if egg_is_rotten else 0.35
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
    _alert.position = Vector3(0, float(_profile.get("alert_y", 1.98)), 0)
    _alert.visible = false
    add_child(_alert)

func _build_speech() -> void:
    ## Текстовый пузырь с пасхальным поздравлением (заглушка под будущий голос).
    _speech = Label3D.new()
    _speech.name = "SpeechBubble"
    _speech.font = load("res://fonts/DejaVuSans-Bold.ttf")
    _speech.font_size = 42
    _speech.pixel_size = 0.0036
    _speech.outline_size = 10
    _speech.modulate = Color("#fff6d8")
    _speech.outline_modulate = Color("#3a2a10")
    _speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    _speech.no_depth_test = true
    _speech.position = Vector3(0, float(_profile.get("speech_y", 2.15)), 0)
    _speech.visible = false
    add_child(_speech)

func say_easter_line() -> void:
    var line := CharacterTypes.speech_line(character_kind)
    if character_kind == CharacterTypes.Kind.ELDERLY and not dialog_done:
        line = str(_dialog_prompt.get("npc_line", "Христос воскресе!"))
    _show_speech_text(line)

func _show_speech_text(line: String) -> void:
    if _speech == null:
        return
    _speech.text = line
    _speech.visible = true
    _speech.modulate.a = 1.0
    if _speech_tween:
        _speech_tween.kill()
    _speech_tween = create_tween()
    _speech_tween.tween_interval(1.6)
    _speech_tween.tween_property(_speech, "modulate:a", 0.0, 0.45)
    _speech_tween.tween_callback(func() -> void: _speech.visible = false)
    _play_speech_audio(line)

func _play_speech_audio(_line: String) -> void:
    ## Заглушка под будущий голосовой оверлей (AudioStreamPlayer3D).
    pass

func _begin_dialog() -> void:
    var line := str(_dialog_prompt.get("npc_line", CharacterTypes.speech_line(character_kind)))
    var prompt := {
        "character_id": character_id,
        "title": str(_profile.get("title", "Житель")),
        "npc_line": line,
        "hint": str(_dialog_prompt.get("hint", "Выберите ответ")),
        "replies": _dialog_prompt.get("replies", []),
    }
    var opened := false
    if game != null and game.has_method("request_npc_dialog"):
        opened = bool(game.request_npc_dialog(self, prompt))
    if not opened:
        # Другой диалог занят — подождём в idle.
        _timer = randf_range(0.8, 1.6)
        return
    _state = "dialog"
    _timer = 90.0
    _alert.visible = true
    _show_speech_text(line)
    dialog_requested.emit(self, prompt)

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
    var strafe := _strafe_dir * sin(_time * _strafe_freq) * _strafe_amp
    var target := _anchor + strafe
    var move := target - global_position
    move.y = 0.0
    velocity.x = move.x * _strafe_speed
    velocity.z = move.z * _strafe_speed
    velocity.y -= 18.0 * delta
    move_and_slide()
    # Покачивание корпуса.
    _model.position.y = sin(_time * 2.1) * 0.012
    _left_arm.rotation.x = sin(_time * 1.7) * 0.08
    if _state != "aim" and _state != "throw" and _state != "dialog":
        _right_arm.rotation.x = sin(_time * 1.5 + 1.0) * 0.08
    _timer -= delta
    match _state:
        "idle":
            _alert.visible = false
            if _timer <= 0.0:
                if dist < 48.0 and dist > 2.0 and _line_of_sight():
                    if not dialog_done:
                        _begin_dialog()
                    elif allow_throw:
                        _state = "aim"
                        _timer = aim_time
                        _alert.visible = true
                        if _arm_tween:
                            _arm_tween.kill()
                        _arm_tween = create_tween()
                        _arm_tween.tween_property(_right_arm, "rotation:x", -0.65, aim_time * 0.8).set_trans(Tween.TRANS_SINE)
                    else:
                        _state = "peaceful"
                        _timer = throw_interval
                else:
                    _timer = randf_range(0.6, 1.2)
        "dialog":
            # Ждём ответа игрока в HUD; таймер только страховка.
            if _timer <= 0.0 and not dialog_done:
                # Без ответа — нейтральный исход (для стариков = без броска).
                apply_player_reply("neutral")
        "aim":
            if _timer <= 0.0:
                if allow_throw:
                    _throw()
                _state = "cooldown"
                _timer = throw_interval * randf_range(0.85, 1.15)
        "peaceful":
            # После правильного пасхального ответа старики больше не кидают.
            _alert.visible = false
            if _timer <= 0.0:
                _timer = throw_interval
        "cooldown":
            _alert.visible = false
            if _timer <= 0.0:
                if dialog_done and not allow_throw:
                    _state = "peaceful"
                    _timer = throw_interval
                else:
                    _state = "idle"
                    _timer = randf_range(0.6, 1.6)

func _line_of_sight() -> bool:
    var space := get_world_3d().direct_space_state
    var from := global_position + Vector3(0, 1.5 * _body_scale, 0)
    var to := player.global_position + Vector3(0, 1.2, 0)
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
    query.collide_with_areas = false
    var hit := space.intersect_ray(query)
    return hit.is_empty()

func _throw() -> void:
    if _hand == null or not allow_throw:
        return
    var spawn := _hand.global_position
    var spread := _aim_spread
    var target := player.global_position + Vector3(0, 1.15, 0)
    target += Vector3(randf_range(-spread, spread), randf_range(-spread * 0.45, spread * 0.55), randf_range(-spread, spread))
    var d := target - spawn
    var dist := d.length()
    var flight := clampf(dist / 18.0, 0.85, 1.75)
    var g := Vector3(0, -9.8, 0)
    var v := (d - 0.5 * g * flight * flight) / flight
    var egg := preload("res://scripts/egg.gd").new()
    get_tree().current_scene.add_child(egg)
    egg.global_position = spawn
    var col: Color = ROTTEN_EGG_COLORS[randi() % ROTTEN_EGG_COLORS.size()] if egg_is_rotten \
        else EGG_COLORS[randi() % EGG_COLORS.size()]
    egg.setup(v, col, self, game)
    egg.configure_combat(egg_damage, egg_breaks_on_player, egg_is_rotten)
    throws += 1
    thrown.emit(egg)
    say_easter_line()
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
    if game != null and game.active_dialog_thrower == self and game.has_method("submit_npc_dialog_reply"):
        # Закрыть диалог без применения ответа — нейтральный исход уже не нужен.
        game.active_dialog_thrower = null
        if game.has_signal("npc_dialog_closed"):
            game.npc_dialog_closed.emit()
        if game.state == "playing" and player != null:
            player.set_mouse_captured(true)
    if _speech:
        _speech.visible = false
    if _sfx:
        _sfx.play_at("defeat", global_position, player.global_position if player else global_position, -2.0, randf_range(0.9, 1.15))
    var tween := create_tween()
    tween.set_parallel(true)
    tween.tween_property(_model, "rotation:z", deg_to_rad(82.0), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
    tween.tween_property(_model, "position:y", -0.25, 0.45)
    tween.tween_property(self, "scale", Vector3(0.7, 0.7, 0.7) * _body_scale, 0.5)
    tween.chain().tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.35)
    tween.chain().tween_callback(queue_free)
    defeated.emit(self)

func is_defeated() -> bool:
    return defeated_flag
