extends Area3D
## Пасхальный кулич — подбираемый предмет. Восстанавливает здоровье героя.
## Модель процедурная (цилиндр + глазурь + посыпка); сторонние ассеты не нужны.

signal collected(amount: float)

const HEAL_AMOUNT := 25.0

var game: Node = null
var _taken := false
var _visual: Node3D
var _bob := 0.0

func _ready() -> void:
    add_to_group("kulichi")
    monitoring = true
    monitorable = false
    collision_layer = 0
    collision_mask = 4  # игрок
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.55
    shape.shape = sphere
    shape.position = Vector3(0, 0.35, 0)
    add_child(shape)
    _build_visual()
    body_entered.connect(_on_body_entered)

func setup(game_node: Node) -> void:
    game = game_node

func _build_visual() -> void:
    _visual = Node3D.new()
    _visual.name = "Visual"
    add_child(_visual)

    var dough := StandardMaterial3D.new()
    dough.albedo_color = Color("#d4a05a")
    dough.roughness = 0.85
    var glaze := StandardMaterial3D.new()
    glaze.albedo_color = Color("#f7f2e8")
    glaze.roughness = 0.45
    var sprinkle_cols := [
        Color("#e05a4a"), Color("#4a90d0"), Color("#5ecf7a"), Color("#f0c040"),
    ]

    var body := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 0.16
    cyl.bottom_radius = 0.2
    cyl.height = 0.38
    cyl.radial_segments = 14
    body.mesh = cyl
    body.material_override = dough
    body.position = Vector3(0, 0.22, 0)
    _visual.add_child(body)

    var top := MeshInstance3D.new()
    var cap := SphereMesh.new()
    cap.radius = 0.17
    cap.height = 0.16
    cap.radial_segments = 12
    cap.rings = 6
    top.mesh = cap
    top.material_override = glaze
    top.position = Vector3(0, 0.42, 0)
    top.scale = Vector3(1.0, 0.55, 1.0)
    _visual.add_child(top)

    for i in range(8):
        var sm := StandardMaterial3D.new()
        sm.albedo_color = sprinkle_cols[i % sprinkle_cols.size()]
        sm.roughness = 0.4
        var bit := MeshInstance3D.new()
        var box := BoxMesh.new()
        box.size = Vector3(0.025, 0.012, 0.04)
        bit.mesh = box
        bit.material_override = sm
        var a := float(i) * TAU / 8.0
        bit.position = Vector3(cos(a) * 0.1, 0.48, sin(a) * 0.1)
        bit.rotation_degrees = Vector3(randf_range(-20, 20), a * 57.3, randf_range(-30, 30))
        _visual.add_child(bit)

    var label := Label3D.new()
    label.text = "Кулич"
    label.font = load("res://fonts/DejaVuSans-Bold.ttf")
    label.font_size = 36
    label.pixel_size = 0.0032
    label.outline_size = 8
    label.modulate = Color("#fff4d0")
    label.outline_modulate = Color("#3a2a10")
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.position = Vector3(0, 0.72, 0)
    _visual.add_child(label)

func _process(delta: float) -> void:
    if _taken or _visual == null:
        return
    _bob += delta
    _visual.position.y = sin(_bob * 2.4) * 0.04
    _visual.rotation.y += delta * 0.8

func _on_body_entered(body: Node) -> void:
    if _taken or body == null or not body.is_in_group("player"):
        return
    if game != null and game.state != "playing":
        return
    if not body.has_method("heal"):
        return
    _taken = true
    body.heal(HEAL_AMOUNT)
    collected.emit(HEAL_AMOUNT)
    if game != null and game.has_method("on_kulich_collected"):
        game.on_kulich_collected(HEAL_AMOUNT)
    var tween := create_tween()
    tween.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.2)
    tween.tween_callback(queue_free)
