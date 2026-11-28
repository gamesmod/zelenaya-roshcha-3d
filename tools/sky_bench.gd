extends Node3D
## Стенд производительности неба: меряет FPS для разных наборов шагов облаков.
## Запуск:
##   Godot_v4.7.2-stable_win64_console.exe --path . tools/sky_bench.tscn \
##       --rendering-method forward_plus --resolution 1280x720

var _sky: RoshchaSky
var _sun: DirectionalLight3D


func _process(delta: float) -> void:
    # Без этого шейдер кэшируется и замер показывает не реальную цену.
    if _sky != null:
        _sky.update_time(delta)


func _ready() -> void:
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    Engine.max_fps = 0
    _build_scene()
    print("BENCH: GPU=%s renderer=%s size=%s" % [
        RenderingServer.get_video_adapter_name(),
        RenderingServer.get_current_rendering_method(),
        str(get_viewport().get_visible_rect().size),
    ])
    var configs := [
        {"name": "32x24 lod 0.5", "steps": Vector2(32, 24), "lod": 0.5},
        {"name": "48x32 lod 0.6", "steps": Vector2(48, 32), "lod": 0.6},
        {"name": "64x40 lod 0.75", "steps": Vector2(64, 40), "lod": 0.75},
        {"name": "96x64 lod 0.75", "steps": Vector2(96, 64), "lod": 0.75},
        {"name": "192x108 lod 1.0", "steps": Vector2(192, 108), "lod": 1.0},
        {"name": "no clouds 96x64", "steps": Vector2(96, 64), "lod": 0.75, "coverage": 0.0},
    ]
    for c in configs:
        var p := {
            "vol_cloud_steps_range": c["steps"],
            "vol_clouds_screen_lod": c["lod"],
        }
        if c.has("coverage"):
            p["vol_cloud_coverage"] = c["coverage"]
        _sky.apply(p)
        await _measure(c["name"])
    await _measure_procedural()
    get_tree().quit(0)


func _build_scene() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    _sky = RoshchaSky.new()
    _sky.apply({
        "vol_cloud_coverage": 0.3,
        "vol_cloud_density": 0.05,
        "vol_cloud_time_scale": 5.0,
        "vol_rayleigh": 2.0,
        "vol_mie": 0.05,
        "vol_turbidity": 6.0,
        "vol_exposure": 0.1,
        "vol_ground_color": Color(0.30, 0.35, 0.27, 1.0),
    })
    env.sky = _sky.sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 0.55
    env.ambient_light_sky_contribution = 0.62
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 0.92
    env.fog_enabled = false
    env.ssao_enabled = false
    env.glow_enabled = false
    var we := WorldEnvironment.new()
    we.environment = env
    add_child(we)

    _sun = DirectionalLight3D.new()
    _sun.rotation_degrees = Vector3(-46, -38, 0)
    _sun.light_color = Color(1.0, 0.95, 0.84)
    _sun.light_energy = 0.95
    _sun.shadow_enabled = true
    _sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    _sun.directional_shadow_max_distance = 200.0
    add_child(_sun)

    var ground := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(400, 400)
    ground.mesh = plane
    var gm := StandardMaterial3D.new()
    gm.albedo_color = Color(0.36, 0.38, 0.33)
    gm.roughness = 0.95
    ground.material_override = gm
    add_child(ground)

    for i in 24:
        var box := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(3.0, 2.0 + float(i % 5), 3.0)
        box.mesh = mesh
        box.position = Vector3(-60.0 + float(i) * 5.0, mesh.size.y * 0.5, -25.0 - float(i % 4) * 6.0)
        add_child(box)

    var cam := Camera3D.new()
    cam.position = Vector3(0, 1.7, 0)
    cam.fov = 70.0
    cam.far = 2000.0
    add_child(cam)
    cam.look_at(Vector3(0, 3.0, -60.0))
    cam.current = true


func _measure(label: String) -> void:
    print("BENCH window=%s viewport=%s" % [
        str(DisplayServer.window_get_size()),
        str(get_viewport().get_visible_rect().size),
    ])
    # Прогрев: шейдер и радианс-карта должны устояться.
    for i in 90:
        await get_tree().process_frame
    var frames := 0
    var start := Time.get_ticks_usec()
    while Time.get_ticks_usec() - start < 2_000_000:
        await get_tree().process_frame
        frames += 1
    var fps := float(frames) / 2.0
    print("BENCH %s: %.1f FPS (%.1f ms)" % [label, fps, 1000.0 / maxf(fps, 0.01)])


func _measure_procedural() -> void:
    var mat := ProceduralSkyMaterial.new()
    mat.sky_top_color = Color("#5f92bf")
    mat.sky_horizon_color = Color("#dbe4d8")
    mat.ground_bottom_color = Color("#4b5a44")
    mat.ground_horizon_color = Color("#a9b7a2")
    _sky.sky.sky_material = mat
    await _measure("procedural baseline")
