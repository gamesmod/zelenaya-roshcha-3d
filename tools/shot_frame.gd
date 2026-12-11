extends Node3D
## Инструмент проверки рамки: собирает мир в границах Яндекса и делает снимки
## (аэро над всей рамкой, вид со спавна, главная улица, южная граница).
## Запуск: godot --path . tools/shot_frame.tscn

var world: Node3D
var _shot_dir := "res://tmp/verify"

func _ready() -> void:
    for a in OS.get_cmdline_user_args():
        if a.begins_with("--shot-dir="):
            _shot_dir = a.get_slice("=", 1)
        elif a == "--docs-shots":
            _shot_dir = "res://docs/verify"
    _setup_environment()
    world = load("res://scripts/world.gd").new()
    world.name = "World"
    # Как в игре (main.gd): процедурная трава вместо спутниковой подложки.
    world.use_ground_cache = false
    add_child(world)
    world.build_finished.connect(_on_built)
    world.build_failed.connect(func(r): print("FAIL: " + r); get_tree().quit(1))
    world.build()

func _setup_environment() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color("#6f9fc4")
    sky_mat.sky_horizon_color = Color("#d7dfd9")
    sky_mat.ground_bottom_color = Color("#4f5c47")
    sky_mat.ground_horizon_color = Color("#aab6a3")
    sky_mat.sun_angle_max = 8.0
    sky_mat.sun_curve = 0.08
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 0.55
    env.ambient_light_sky_contribution = 0.62
    env.ambient_light_color = Color("#e8e2cf")
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 0.92
    env.glow_enabled = true
    env.glow_intensity = 0.5
    env.fog_enabled = true
    env.fog_light_color = Color(0.72, 0.78, 0.75)
    env.fog_density = 0.00045
    env.fog_sky_affect = 0.0
    var we := WorldEnvironment.new()
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -35, 0)
    sun.light_color = Color(1.0, 0.96, 0.86)
    sun.light_energy = 0.95
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 500.0
    sun.shadow_bias = 0.05
    add_child(sun)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-18, 145, 0)
    fill.light_color = Color("#ffe6c4")
    fill.light_energy = 0.3
    fill.shadow_enabled = false
    add_child(fill)

func _on_built(_stats: Dictionary) -> void:
    print("SHOT: мир собран, делаю снимки")
    if world.has_node("Labels"):
        world.get_node("Labels").visible = false
    if world.has_node("Markers"):
        world.get_node("Markers").visible = false
    var detail: Node3D = load("res://scripts/village_detail.gd").new()
    add_child(detail)
    detail.build(world)
    var shots := [
        # Вся рамка Яндекса с юго-востока сверху; посёлок — в северной части.
        {"name": "yandex_frame_aerial", "pos": Vector3(520, 640, 520), "look": Vector3(40, 0, -380)},
        # Спавн игры: главная улица у дома 5, взгляд на юг по улице.
        {"name": "yandex_frame_spawn", "pos": Vector3(90, 1.7, -473), "look": Vector3(40, 1.6, -380)},
        # Главная улица посёлка (way 108120483) с востока на запад.
        {"name": "yandex_frame_street", "pos": Vector3(350, 1.8, -470), "look": Vector3(-140, 2.0, -490)},
        # Южная граница рамки: за ней мир заканчивается.
        {"name": "yandex_frame_south_edge", "pos": Vector3(0, 200, 700), "look": Vector3(0, 0, -200)},
        # Северная граница от спавна: насколько виден край мира.
        {"name": "yandex_frame_north_edge", "pos": Vector3(90, 1.7, -473), "look": Vector3(90, 1.6, -640)},
    ]
    for s in shots:
        await _take(s.name, s.pos, s.look)
    get_tree().quit(0)

func _take(shot_name: String, pos: Vector3, look: Vector3) -> void:
    print("SHOT: %s камера %s -> %s" % [shot_name, str(pos), str(look)])
    var cam := Camera3D.new()
    cam.fov = 70.0
    cam.near = 0.2
    cam.far = 4000.0
    add_child(cam)
    cam.global_position = pos
    cam.look_at(look, Vector3.UP)
    cam.current = true
    for i in range(8):
        await get_tree().process_frame
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shot_dir))
    var img := get_viewport().get_texture().get_image()
    var path := "%s/%s.png" % [_shot_dir, shot_name]
    img.save_png(path)
    print("SHOT: сохранён " + path)
    cam.queue_free()
