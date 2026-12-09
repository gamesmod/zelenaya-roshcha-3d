extends Node
## Менеджер игры: состояния, волны метателей, счёт, здоровье, победа/поражение.

signal state_changed(new_state: String)
signal wave_started(index: int, total: int, count: int)
signal thrower_count_changed(alive: int, total: int)
signal score_changed(score: int, combo: int)
signal message(text: String, color: Color)
signal game_finished(victory: bool, score: int)
signal npc_dialog_opened(thrower: Node3D, prompt: Dictionary)
signal npc_dialog_closed()

const WAVES := [
    {"count": 3, "interval": 3.8, "aim": 1.0},
    {"count": 4, "interval": 3.2, "aim": 0.9},
    {"count": 5, "interval": 2.8, "aim": 0.8},
    {"count": 6, "interval": 2.4, "aim": 0.7},
    {"count": 7, "interval": 2.0, "aim": 0.6},
]
const SPAWNS := [
    Vector2(15, 64), Vector2(5, 64), Vector2(-5, 66), Vector2(-15, 68),
    Vector2(10, 66), Vector2(-10, 68), Vector2(-20, 72), Vector2(0, 40),
    Vector2(20, 40), Vector2(40, 20), Vector2(60, 30), Vector2(-5, 20),
    Vector2(70, 60), Vector2(30, 30),
    Vector2(-202, 84), Vector2(-97, 78), Vector2(-29, 73), Vector2(35, 63),
    Vector2(84, 96), Vector2(275, 47), Vector2(307, 30),
    Vector2(-165, -105), Vector2(-116, -20), Vector2(-49, -32), Vector2(7, -44),
    Vector2(58, -76), Vector2(111, -126), Vector2(134, -151), Vector2(157, -176),
    Vector2(-115, -14), Vector2(-170, -6), Vector2(30, -18), Vector2(38, 38),
    Vector2(149, -90), Vector2(96, -86), Vector2(124, -91), Vector2(152, -96),
    Vector2(-22, -29), Vector2(-85, -18), Vector2(73, -7), Vector2(100, 20),
    Vector2(-65, 48), Vector2(23, 88), Vector2(-49, 113), Vector2(160, 21),
    Vector2(186, 17), Vector2(206, -9), Vector2(230, -21), Vector2(162, -130),
    Vector2(-151, -23), Vector2(-232, 43), Vector2(287, 87), Vector2(280, -69),
]

var state := "menu"
var score := 0
var combo := 0
var wave_index := 0
var alive := 0
var total_in_wave := 0

var player: Node3D = null
var world: Node3D = null
var hud: CanvasLayer = null
var sfx: Node = null
var throwers_root: Node3D = null
var kulichi_root: Node3D = null

var _token := 0
var _damaged_this_wave := false
var active_dialog_thrower: Node3D = null

## Точки для куличей в координатах посёлка (рядом с улицами / спавнами).
const KULICH_SPOTS := [
    Vector2(30, 63), Vector2(15, 64), Vector2(5, 50), Vector2(-10, 68),
    Vector2(40, 20), Vector2(60, 30), Vector2(0, 40), Vector2(84, 90),
    Vector2(-49, -32), Vector2(7, -44), Vector2(58, -70), Vector2(100, 20),
    Vector2(-65, 48), Vector2(23, 88), Vector2(149, -90), Vector2(38, 38),
]

func _ready() -> void:
    throwers_root = Node3D.new()
    throwers_root.name = "Throwers"
    add_child(throwers_root)
    kulichi_root = Node3D.new()
    kulichi_root.name = "Kulichi"
    add_child(kulichi_root)

func start_game() -> void:
    _token += 1
    _clear_field()
    score = 0
    combo = 0
    wave_index = 0
    alive = 0
    total_in_wave = 0
    _damaged_this_wave = false
    player.reset_player()
    state = "playing"
    player.set_mouse_captured(true)
    state_changed.emit(state)
    score_changed.emit(score, combo)
    _spawn_kulichi()
    var token := _token
    await get_tree().create_timer(0.8).timeout
    if token != _token or state != "playing":
        return
    _spawn_wave()

func _clear_field() -> void:
    if active_dialog_thrower != null:
        active_dialog_thrower = null
        npc_dialog_closed.emit()
    for n in get_tree().get_nodes_in_group("throwers"):
        n.queue_free()
    for n in get_tree().get_nodes_in_group("eggs"):
        n.queue_free()
    for n in get_tree().get_nodes_in_group("splats"):
        n.queue_free()
    for n in get_tree().get_nodes_in_group("kulichi"):
        n.queue_free()

func _spawn_kulichi() -> void:
    ## Разбрасывает пасхальные куличи по посёлку — подбор лечит героя.
    var spots := KULICH_SPOTS.duplicate()
    spots.shuffle()
    var count := mini(10, spots.size())
    for i in range(count):
        var local := WorldConfig.village_point(spots[i])
        var k := preload("res://scripts/kulich.gd").new()
        kulichi_root.add_child(k)
        k.global_position = Vector3(local.x, 0.05, local.z)
        k.setup(self)

func on_kulich_collected(amount: float) -> void:
    if state != "playing":
        return
    score += 15
    score_changed.emit(score, combo)
    message.emit("Кулич! +%.0f здоровья" % amount, Color("#f0d080"))

func _spawn_wave() -> void:
    if wave_index >= WAVES.size():
        _victory()
        return
    var cfg: Dictionary = WAVES[wave_index]
    var count: int = int(cfg["count"])
    var points := _pick_spawns(count)
    alive = 0
    total_in_wave = points.size()
    _damaged_this_wave = false
    # Взвешенный микс типов: стариков меньше (см. data/npc_dialog.json spawn_weights).
    var kinds: Array[int] = []
    for i in range(points.size()):
        kinds.append(CharacterTypes.pick_weighted_kind())
    # Гарантируем хотя бы один не-elderly при count>=2, если все выпали старики.
    if points.size() >= 2:
        var all_elderly := true
        for k in kinds:
            if int(k) != CharacterTypes.Kind.ELDERLY:
                all_elderly = false
                break
        if all_elderly:
            kinds[0] = CharacterTypes.Kind.MAN
    for i in range(points.size()):
        var p: Vector3 = points[i]
        var kind: int = kinds[i]
        var packed := CharacterTypes.scene_for(kind)
        var t: Node3D = packed.instantiate() if packed != null else preload("res://scripts/thrower.gd").new()
        throwers_root.add_child(t)
        t.global_position = Vector3(p.x, 0.06, p.z)
        t.setup(self, player, float(cfg["interval"]), float(cfg["aim"]))
        t.defeated.connect(_on_thrower_defeated)
        alive += 1
    wave_started.emit(wave_index + 1, WAVES.size(), alive)
    thrower_count_changed.emit(alive, total_in_wave)
    print("WAVE: %d/%d | метателей %d | счёт %d | здоровье %.0f" % [wave_index + 1, WAVES.size(), alive, score, player.health])
    var titles := ["Пасхальный обстрел", "Яйца летят!", "Улица в яйцах", "Пасхальный ливень", "Решающий бой"]
    var title: String = titles[mini(wave_index, titles.size() - 1)]
    message.emit("Волна %d из %d — %s" % [wave_index + 1, WAVES.size(), title], Color("#ffd54a"))
    if sfx:
        sfx.play("wave", -4.0)

func request_npc_dialog(thrower: Node3D, prompt: Dictionary) -> bool:
    ## Один диалог за раз: открывает HUD и отпускает мышь для выбора реплики.
    if state != "playing":
        return false
    if active_dialog_thrower != null and is_instance_valid(active_dialog_thrower) \
            and active_dialog_thrower != thrower:
        return false
    active_dialog_thrower = thrower
    if player != null:
        player.set_mouse_captured(false)
    npc_dialog_opened.emit(thrower, prompt)
    return true

func submit_npc_dialog_reply(tag: String) -> void:
    var t := active_dialog_thrower
    active_dialog_thrower = null
    npc_dialog_closed.emit()
    if state == "playing" and player != null:
        player.set_mouse_captured(true)
    if t != null and is_instance_valid(t) and t.has_method("apply_player_reply"):
        t.apply_player_reply(tag)

func on_npc_dialog_reply(thrower: Node3D, tag: String, egg_rule: Dictionary) -> void:
    var title := str(thrower.character_id) if "character_id" in thrower else "npc"
    var dmg := float(egg_rule.get("damage", 0.0))
    var rotten := bool(egg_rule.get("rotten", false))
    var will_throw := bool(egg_rule.get("throw", true))
    if not will_throw:
        message.emit("Ответ принят — житель не кидает яйцо", Color("#8ee06a"))
    elif rotten:
        message.emit("Тухлое яйцо! Урон %.0f (%s, %s)" % [dmg, title, tag], Color("#c9a84a"))
    elif dmg <= 0.0:
        message.emit("Безопасное яичко (%s)" % title, Color("#9ad0ff"))
    else:
        message.emit("Обычное яйцо — урон %.0f" % dmg, Color("#ffd54a"))

func is_dialog_open() -> bool:
    return active_dialog_thrower != null and is_instance_valid(active_dialog_thrower)

func _pick_spawns(count: int) -> Array:
    var origin := player.global_position
    var visible_front: Array = []
    var visible_back: Array = []
    var hidden: Array = []
    var forward := -player.global_transform.basis.z
    for sp in SPAWNS:
        # SPAWNS заданы в координатах посёлка (центр OSM-контура), не рамки.
        var pos := WorldConfig.village_point(sp)
        var d := pos.distance_to(origin)
        if d < 10.0 or d > 60.0:
            continue
        var dir: Vector3 = pos - origin
        dir.y = 0.0
        var is_front: bool = dir.length() > 0.1 and dir.normalized().dot(forward) > 0.15
        if not _has_los(pos):
            hidden.append(pos)
        elif is_front:
            visible_front.append(pos)
        else:
            visible_back.append(pos)
    # Активные метатели важнее скрытых: сначала точки с прямой видимостью.
    visible_front.shuffle()
    visible_back.shuffle()
    hidden.shuffle()
    var candidates := visible_front + visible_back + hidden
    var result: Array = []
    for pos in candidates:
        if result.size() >= count:
            break
        result.append(pos)
    # Если вокруг игрока мало точек — добираем дальние.
    if result.size() < count:
        var rest: Array = []
        for sp in SPAWNS:
            var pos2 := WorldConfig.village_point(sp)
            if pos2.distance_to(origin) > 6.0:
                rest.append(pos2)
        rest.shuffle()
        for pos3 in rest:
            if result.size() >= count:
                break
            result.append(pos3)
    return result

func _has_los(pos: Vector3) -> bool:
    ## Прямая видимость от точки спавна до игрока (без учёта воды и мелочи).
    var space := player.get_world_3d().direct_space_state
    var q := PhysicsRayQueryParameters3D.create(
        pos + Vector3(0, 1.5, 0), player.global_position + Vector3(0, 1.2, 0), 1 | 2)
    q.collide_with_areas = false
    return space.intersect_ray(q).is_empty()

func _on_thrower_defeated(thrower: Node3D) -> void:
    if state != "playing":
        return
    alive = maxi(0, alive - 1)
    combo = mini(combo + 1, 9)
    var points := 150 + wave_index * 25
    score += points
    score_changed.emit(score, combo)
    thrower_count_changed.emit(alive, total_in_wave)
    message.emit("Метатель обезврежен! +%d" % points, Color("#8ee06a"))
    if alive <= 0:
        _wave_cleared()

func _wave_cleared() -> void:
    var bonus := 250 + wave_index * 50
    if not _damaged_this_wave:
        bonus += 200
    score += bonus
    combo = mini(combo + 1, 9)
    score_changed.emit(score, combo)
    var text := "Волна отбита! +%d" % bonus
    if not _damaged_this_wave:
        text += " (без единого попадания!)"
    message.emit(text, Color("#7fe0a8"))
    print("WAVE CLEARED: %d | бонус %d | счёт %d" % [wave_index + 1, bonus, score])
    player.heal(30.0)
    if sfx:
        sfx.play("wave", -2.0, 1.1)
    _token += 1
    var token := _token
    await get_tree().create_timer(3.2).timeout
    if token != _token or state != "playing":
        return
    wave_index += 1
    _spawn_wave()

func on_reflect(egg: Node, perfect: bool) -> void:
    if state != "playing":
        return
    combo = mini(combo + 1, 9)
    var pts := 10 + combo * 2
    if perfect:
        pts += 15
    score += pts
    score_changed.emit(score, combo)

func on_player_hit(_egg: Node) -> void:
    if state != "playing":
        return
    combo = 0
    _damaged_this_wave = true
    score_changed.emit(score, combo)

func player_died() -> void:
    if state != "playing":
        return
    state = "gameover"
    print("GAME OVER: счёт %d, волна %d" % [score, wave_index + 1])
    _token += 1
    player.set_mouse_captured(false)
    state_changed.emit(state)
    game_finished.emit(false, score)
    message.emit("Вас закидали яйцами…", Color("#ff7b6a"))
    if sfx:
        sfx.play("damage", 0.0, 0.8)

func _victory() -> void:
    state = "victory"
    _token += 1
    player.set_mouse_captured(false)
    state_changed.emit(state)
    score += 500
    score_changed.emit(score, combo)
    game_finished.emit(true, score)
    message.emit("Победа! Посёлок спасён от яиц!", Color("#ffd54a"))
    if sfx:
        sfx.play("victory", -2.0)

func toggle_pause() -> void:
    if state == "playing":
        state = "paused"
        player.set_mouse_captured(false)
        state_changed.emit(state)
    elif state == "paused":
        resume()

func resume() -> void:
    if state == "paused":
        state = "playing"
        player.set_mouse_captured(true)
        state_changed.emit(state)

func to_menu() -> void:
    state = "menu"
    _token += 1
    player.set_mouse_captured(false)
    state_changed.emit(state)

func egg_hits_player_enabled() -> bool:
    return state == "playing"
