extends Node3D
## Точка входа: окружение, солнце, World, CameraRig, HUD. Сцена
## scenes/main.tscn содержит только этот узел; остальное создаётся здесь.

var world: Node3D
var camera_rig: Node3D
var hud: CanvasLayer

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    if "--offline" in args:
        TileService.set_offline(true)
    _setup_environment()
    camera_rig = preload("res://scripts/camera_rig.gd").new()
    camera_rig.name = "CameraRig"
    add_child(camera_rig)
    # Точка посёлка с Яндекс.Карт (sll=38.335434,57.555860); фокус — центр застройки,
    # а не геометрический центр рамки +1200 м.
    var focus := WorldConfig.project(57.555860, 38.335434)
    camera_rig.target = Vector3(focus.x, 0.0, -focus.y)
    camera_rig.position = camera_rig.target
    world = preload("res://scripts/world.gd").new()
    world.name = "World"
    add_child(world)
    world.camera_rig = camera_rig
    hud = preload("res://scripts/hud.gd").new()
    hud.name = "HUD"
    add_child(hud)
    hud.setup(world, camera_rig)
    world.build_finished.connect(_on_build_finished)
    world.build_failed.connect(_on_build_failed)
    print("Main: старт | args=%s | renderer=%s" % [str(args), RenderingServer.get_video_adapter_name()])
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
    sky_mat.sun_angle_max = 30.0
    sky_mat.sun_curve = 0.15
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 1.0
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.glow_enabled = true
    env.fog_enabled = true
    env.fog_light_color = Color(0.72, 0.78, 0.75)
    env.fog_density = 0.00035
    env.fog_sky_affect = 0.0
    env.adjustment_enabled = true
    env.adjustment_contrast = 1.05
    env.adjustment_saturation = 1.05
    var we := WorldEnvironment.new()
    we.name = "WorldEnvironment"
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.name = "Sun"
    sun.rotation_degrees = Vector3(-48, -35, 0)
    sun.light_color = Color(1.0, 0.96, 0.86)
    sun.light_energy = 1.25
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 900.0
    sun.directional_shadow_fade_start = 0.8
    sun.shadow_bias = 0.05
    sun.shadow_normal_bias = 1.0
    add_child(sun)

func _on_build_finished(stats: Dictionary) -> void:
    print("Main: мир собран | " + str(stats))

func _on_build_failed(reason: String) -> void:
    push_error("Main: сборка не удалась: " + reason)
