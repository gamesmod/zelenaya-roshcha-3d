extends Node3D
## Точка входа игры «Зелёная Роща: Пасхальный отпор»: окружение, посёлок,
## герой с ракеткой, менеджер игры и HUD.

var world: Node3D
var detail: Node3D
var player: Node3D
var game: Node
var hud: CanvasLayer
var sfx: Node
var _sky: RoshchaSky
var _autostart := false
var _shots := false
var _sky_shot := false
var _bench := false
var _autoplay := false
var _bench_steps := Vector2(128, 72)
var _bench_coverage := -1.0
var _bench_lod := -1.0
var _shot_dir := "res://tmp/verify"

func _ready() -> void:
    DisplayServer.window_set_title("Зелёная Роща: Пасхальный отпор")
    var args := OS.get_cmdline_user_args()
    for a in args:
        if a == "--bench":
            _bench = true
        elif a.begins_with("--sky-steps="):
            var parts: PackedStringArray = a.get_slice("=", 1).split("x")
            if parts.size() == 2:
                _bench_steps = Vector2(float(parts[0]), float(parts[1]))
        elif a.begins_with("--sky-coverage="):
            _bench_coverage = float(a.get_slice("=", 1))
        elif a.begins_with("--sky-lod="):
            _bench_lod = float(a.get_slice("=", 1))
        elif a.begins_with("--sky-radiance="):
            RoshchaSky.default_radiance = Sky.RADIANCE_SIZE_128 \
                if int(a.get_slice("=", 1)) >= 128 else Sky.RADIANCE_SIZE_64
        elif a.begins_with("--shot-dir="):
            _shot_dir = a.get_slice("=", 1)
    _autostart = "--autostart" in args or "--shots" in args
    _shots = "--shots" in args
    _sky_shot = "--sky-shot" in args
    _autoplay = "--autoplay" in args
    if "--docs-shots" in args:
        _shot_dir = "res://docs/verify"
    _setup_environment()
    sfx = preload("res://scripts/sfx.gd").new()
    sfx.name = "Sfx"
    add_child(sfx)

    hud = preload("res://scripts/hud_game.gd").new()
    hud.name = "HUD"
    add_child(hud)
    hud.set_loading_text("Загрузка посёлка…")

    player = preload("res://scripts/player.gd").new()
    player.name = "Player"
    add_child(player)
    # Старт — на главной улице перед домом 5, лицом к дому.
    # Точка задана в координатах посёлка (центр OSM-контура), а не рамки:
    # рамка теперь — границы Яндекса, её центр южнее посёлка.
    var spawn := WorldConfig.village_point(Vector2(30, 63))
    spawn.y = 0.05
    player.set_spawn(spawn, 90.0)
    player.sfx = sfx

    game = preload("res://scripts/game.gd").new()
    game.name = "Game"
    add_child(game)
    game.player = player
    game.sfx = sfx
    player.game = game
    if not player.reflect_success.is_connected(game.on_reflect):
        player.reflect_success.connect(game.on_reflect)

    world = preload("res://scripts/world.gd").new()
    world.name = "World"
    world.use_ground_cache = false
    add_child(world)
    game.world = world
    world.build_finished.connect(_on_build_finished)
    world.build_failed.connect(_on_build_failed)
    hud.setup(game, player, world)
    var interact := preload("res://scripts/interact.gd").new()
    interact.name = "Interact"
    interact.setup(player, hud, game)
    player.add_child(interact)
    print("Main: старт | renderer=%s" % RenderingServer.get_video_adapter_name())
    world.build()

func _setup_environment() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    if RoshchaSky.is_supported():
        # Официальный шейдер Godot: физическое небо и объёмные облака.
        _sky = RoshchaSky.new()
        _sky.apply(_sky_day_params())
        sky.sky_material = _sky.material
    else:
        # Запасной путь для gl_compatibility: процедурное небо без объёма.
        var sky_mat := ProceduralSkyMaterial.new()
        sky_mat.sky_top_color = Color("#5f92bf")
        sky_mat.sky_horizon_color = Color("#dbe4d8")
        sky_mat.ground_bottom_color = Color("#4b5a44")
        sky_mat.ground_horizon_color = Color("#a9b7a2")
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
    env.ssao_enabled = true
    env.ssao_radius = 1.4
    env.ssao_intensity = 1.3
    env.adjustment_enabled = true
    env.adjustment_contrast = 1.08
    env.adjustment_saturation = 1.12
    var we := WorldEnvironment.new()
    we.name = "WorldEnvironment"
    we.environment = env
    add_child(we)

    var sun := DirectionalLight3D.new()
    sun.name = "Sun"
    sun.rotation_degrees = Vector3(-46, -38, 0)
    sun.light_color = Color(1.0, 0.95, 0.84)
    sun.light_energy = 0.95
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 380.0
    sun.directional_shadow_fade_start = 0.75
    sun.shadow_bias = 0.04
    sun.shadow_normal_bias = 1.0
    add_child(sun)

    # Тёплый заполняющий свет: убирает синие тени от неба.
    var fill := DirectionalLight3D.new()
    fill.name = "Fill"
    fill.rotation_degrees = Vector3(-18, 145, 0)
    fill.light_color = Color("#ffe6c4")
    fill.light_energy = 0.3
    fill.shadow_enabled = false
    add_child(fill)


func _sky_day_params() -> Dictionary:
    ## Дневное небо: те же параметры, что у пресета day в atmosphere.gd.
    var p := {
        "vol_cloud_coverage": 0.3,
        "vol_cloud_density": 0.05,
        "vol_cloud_steps_range": _bench_steps,
        "vol_clouds_screen_lod": 1.0,
        "vol_cloud_time_scale": 5.0,
        "vol_rayleigh": 2.0,
        "vol_mie": 0.05,
        "vol_turbidity": 6.0,
        "vol_exposure": 0.1,
        "vol_ground_color": Color(0.30, 0.35, 0.27, 1.0),
        "vol_space_emit_strength": 0.0,
    }
    if _bench_coverage >= 0.0:
        p["vol_cloud_coverage"] = _bench_coverage
    if _bench_lod >= 0.0:
        p["vol_clouds_screen_lod"] = _bench_lod
    # Фотомод: для статичных скриншотов FPS не важен, берём качество демо.
    if _shots and not _bench:
        p["vol_cloud_steps_range"] = Vector2(192, 108)
    return p


func _process(delta: float) -> void:
    if _sky == null:
        return
    _sky.update_time(delta)
    var cam := get_viewport().get_camera_3d()
    if cam != null:
        _sky.set_camera_height(cam.global_position.y)


func _run_bench() -> void:
    ## Отладочный замер: ждём, пока мир и детализация устоятся, затем считаем FPS.
    await get_tree().create_timer(5.0).timeout
    var frames := 0
    var start := Time.get_ticks_usec()
    while Time.get_ticks_usec() - start < 4_000_000:
        await get_tree().process_frame
        frames += 1
    var fps := float(frames) / 4.0
    print("BENCH_GAME fps=%.1f ms=%.1f steps=%s coverage=%s size=%s" % [
        fps, 1000.0 / maxf(fps, 0.01), str(_bench_steps), str(_bench_coverage),
        str(get_viewport().get_visible_rect().size),
    ])
    _save_shot("bench")
    get_tree().quit(0)


func _on_build_finished(stats: Dictionary) -> void:
    print("Main: мир собран | " + str(stats))
    hud.set_loading_text("Озеленение и заборы…")
    world.layers["labels"].visible = false
    world.layers["markers"].visible = false
    world.set_process_unhandled_input(false)
    detail = preload("res://scripts/village_detail.gd").new()
    detail.name = "VillageDetail"
    add_child(detail)
    detail.build(world)
    hud.on_world_ready()
    if _autostart:
        hud.start_game_debug()
        if _shots:
            _debug_shots()
        if _autoplay:
            _debug_autoplay()
    if _bench:
        _run_bench()

func _debug_autoplay() -> void:
    ## Автопрогон: машем ракеткой, пока игра идёт. Для headless-проверки волн.
    while true:
        await get_tree().create_timer(0.5).timeout
        if game == null or game.state == "gameover" or game.state == "victory":
            print("AUTOPLAY: конец | состояние=%s счёт=%d здоровье=%.0f" % [game.state, game.score, player.health])
            get_tree().quit(0)
            return
        if game.state == "playing":
            player._start_swing()

func _debug_shots() -> void:
    await get_tree().create_timer(1.6).timeout
    if _sky_shot:
        # Скриншот неба: поднимаем взгляд камеры вверх на ~35°.
        player.set("_pitch", 0.6)
        player.camera.rotation.x = 0.6
        await get_tree().create_timer(0.3).timeout
        _save_shot("game_sky")
        get_tree().quit(0)
        return
    await _save_shot("game_start")
    # Тестовое яйцо в метре от камеры: проверяем, что ракетка его отбивает.
    var test_egg: Node3D = preload("res://scripts/egg.gd").new()
    get_tree().current_scene.add_child(test_egg)
    var cam: Camera3D = player.camera
    var fwd := -cam.global_transform.basis.z
    test_egg.global_position = cam.global_position + fwd * 1.8 + Vector3.DOWN * 0.1
    test_egg.setup(Vector3.ZERO, Color("#d8452f"), null, game)
    await get_tree().create_timer(0.05).timeout
    player._start_swing()
    await get_tree().create_timer(0.18).timeout
    print("DEBUG: счёт после отбития = %d" % game.score)
    await _save_shot("game_swing")
    # Ближний метатель крупным планом: проверяем модель и заячьи ушки.
    var right := cam.global_transform.basis.x
    var demo: Node3D = preload("res://scripts/thrower.gd").new()
    demo.force_bunny = true
    get_tree().current_scene.add_child(demo)
    demo.global_position = cam.global_position + fwd * 4.2 - right * 1.2
    demo.setup(game, player, 2.0, 0.7)
    await get_tree().create_timer(0.45).timeout
    await _save_shot("game_npc")
    # Ловим момент броска и снимаем яйцо в полёте.
    var wait_start := Time.get_ticks_msec()
    while demo.throws == 0 and Time.get_ticks_msec() - wait_start < 4000:
        await get_tree().process_frame
    if demo.throws > 0:
        await get_tree().create_timer(0.22).timeout
        await _save_shot("game_egg_flight")
    # Полный цикл: отбитое яйцо летит в метателя и обезвреживает его.
    var target: Node3D = preload("res://scripts/thrower.gd").new()
    get_tree().current_scene.add_child(target)
    target.global_position = cam.global_position + fwd * 10.0
    target.setup(game, player, 4.0, 1.0)
    await get_tree().create_timer(0.3).timeout
    var reflect_egg: Node3D = preload("res://scripts/egg.gd").new()
    get_tree().current_scene.add_child(reflect_egg)
    reflect_egg.global_position = cam.global_position + fwd * 1.5 + Vector3.DOWN * 0.1
    reflect_egg.setup(Vector3.ZERO, Color("#e0b53a"), null, game)
    await get_tree().create_timer(0.05).timeout
    player._start_swing()
    await get_tree().create_timer(0.6).timeout
    print("DEBUG: цель поражена = %s, счёт = %d" % [str(target.defeated_flag), game.score])
    await _save_shot("game_defeat")
    await get_tree().create_timer(1.0).timeout
    await _save_shot("game_wave")
    await get_tree().create_timer(2.0).timeout
    await _save_shot("game_wave2")
    # Проверка экранов интерфейса.
    game.toggle_pause()
    await get_tree().create_timer(0.25).timeout
    await _save_shot("game_pause")
    game.toggle_pause()
    await get_tree().create_timer(0.2).timeout
    game.player_died()
    await get_tree().create_timer(0.4).timeout
    await _save_shot("game_over")
    hud._on_menu_pressed()
    await get_tree().create_timer(0.4).timeout
    await _save_shot("game_menu")
    get_tree().quit(0)

func _save_shot(shot_name: String) -> void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shot_dir))
    var img := get_viewport().get_texture().get_image()
    var path := "%s/%s.png" % [_shot_dir, shot_name]
    var err := img.save_png(path)
    if err != OK:
        # Файл мог быть занят другим процессом — пробуем ещё раз.
        await get_tree().process_frame
        img = get_viewport().get_texture().get_image()
        err = img.save_png(path)
    if err != OK:
        push_warning("SHOT: не удалось сохранить %s (код %d)" % [path, err])
        return
    print("SHOT: " + path)

func _on_build_failed(reason: String) -> void:
    push_error("Main: сборка не удалась: " + reason)
    hud.set_loading_text("Ошибка загрузки посёлка: " + reason)
