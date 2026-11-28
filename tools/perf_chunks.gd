extends Node3D
## Замер производительности сетки чанков: время сборки мира и детализации,
## затем FPS и счётчики рендера с четырёх точек (спавн, улица, аэро, юг).
## Vsync выключен, кадры не ограничены — числа сравнимые между прогонами.
## Запуск: godot --path . tools/perf_chunks.tscn
## Сравнение с прежней рамкой: godot --path . tools/perf_chunks.tscn -- --old-bbox
## Печатает строки PERF_BUILD и PERF_VIEW.

var world: Node3D

func _ready() -> void:
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    Engine.max_fps = 0
    if "--old-bbox" in OS.get_cmdline_user_args():
        # Прежняя рамка (контур OSM + запас 1200 м) — только для сравнения.
        ProjectSettings.set_setting("world/bbox/min_lat", 57.543505)
        ProjectSettings.set_setting("world/bbox/min_lon", 38.311275)
        ProjectSettings.set_setting("world/bbox/max_lat", 57.568227)
        ProjectSettings.set_setting("world/bbox/max_lon", 38.361295)
        ProjectSettings.set_setting("world/bbox/center_lat", 57.555866)
        ProjectSettings.set_setting("world/bbox/center_lon", 38.336285)
        ProjectSettings.set_setting("world/bbox/padding_m", 1200.0)
        WorldConfig._ready()
        print("PERF: рамка переопределена на прежнюю")
    _setup_environment()
    var t0 := Time.get_ticks_msec()
    world = load("res://scripts/world.gd").new()
    world.name = "World"
    # Как в игре (main.gd): процедурная трава вместо спутниковой подложки.
    world.use_ground_cache = false
    add_child(world)
    world.build_finished.connect(func(stats: Dictionary) -> void: _on_built(stats, Time.get_ticks_msec() - t0))
    world.build_failed.connect(func(r: String) -> void: print("PERF_FAIL " + r); get_tree().quit(1))
    world.build()

func _setup_environment() -> void:
    ## Окружение как в tools/shot.gd: процедурное небо, солнце, туман.
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color("#6f9fc4")
    sky_mat.sky_horizon_color = Color("#d7dfd9")
    sky_mat.ground_bottom_color = Color("#4f5c47")
    sky_mat.ground_horizon_color = Color("#aab6a3")
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 0.55
    env.ambient_light_color = Color("#e8e2cf")
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.fog_enabled = true
    env.fog_light_color = Color(0.72, 0.78, 0.75)
    env.fog_density = 0.00045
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
    add_child(sun)

func _on_built(stats: Dictionary, world_ms: int) -> void:
    var detail: Node3D = load("res://scripts/village_detail.gd").new()
    add_child(detail)
    var t1 := Time.get_ticks_msec()
    detail.build(world)
    var detail_ms := Time.get_ticks_msec() - t1
    print("PERF_BUILD world_ms=%d detail_ms=%d chunks=%d buildings=%d roads=%d forest=%d size=%s" % [
        world_ms, detail_ms, int(stats.get("chunks", 0)), int(stats.get("buildings", 0)),
        int(stats.get("roads", 0)), int(stats.get("forest", 0)), str(get_viewport().get_visible_rect().size),
    ])
    # Ракурсы заданы в координатах посёлка — одинаковы для любой рамки.
    var views := [
        {"name": "spawn", "pos": _v(30, 63, 1.7), "look": _v(-20, 156, 1.6)},
        {"name": "street", "pos": _v(290, 60, 1.8), "look": _v(-200, 80, 2.0)},
        {"name": "aerial", "pos": _v(460, -90, 640), "look": _v(-20, 30, 0)},
        {"name": "south", "pos": _v(-60, -110, 60), "look": _v(0, 10, 0)},
    ]
    for v in views:
        await _measure(v["name"], v["pos"], v["look"])
    get_tree().quit(0)

func _v(x: float, y: float, h: float) -> Vector3:
    var p := WorldConfig.village_point(Vector2(x, y))
    p.y = h
    return p

func _measure(view_name: String, pos: Vector3, look: Vector3) -> void:
    var cam := Camera3D.new()
    cam.fov = 70.0
    cam.near = 0.2
    cam.far = 4000.0
    add_child(cam)
    cam.global_position = pos
    cam.look_at(look, Vector3.UP)
    cam.current = true
    for i in range(12):
        await get_tree().process_frame
    var frames := 0
    var min_fps := 100000.0
    var start := Time.get_ticks_usec()
    while Time.get_ticks_usec() - start < 3_000_000:
        await get_tree().process_frame
        frames += 1
        min_fps = minf(min_fps, Performance.get_monitor(Performance.TIME_FPS))
    var secs := float(Time.get_ticks_usec() - start) / 1_000_000.0
    var fps := float(frames) / secs
    print("PERF_VIEW %s fps=%.1f min_fps=%.1f draw_calls=%d primitives=%d objects=%d nodes=%d vmem_mb=%.0f" % [
        view_name, fps, min_fps,
        int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
        int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
        int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
        int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
        Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
    ])
    cam.queue_free()
