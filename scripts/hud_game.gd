extends CanvasLayer
## Игровой HUD: прицел, здоровье, счёт, волны, подсказки, меню и эффекты
## попаданий. Весь интерфейс собирается кодом.

var game: Node = null
var player: Node3D = null
var world: Node3D = null

var _root: Control
var _overlay: Control
var _health_bar: ProgressBar
var _health_label: Label
var _score_label: Label
var _combo_label: Label
var _wave_label: Label
var _enemies_label: Label
var _message: Label
var _hint: Label
var _interact_hint: Label
var _passport_panel: PanelContainer
var _passport_title: Label
var _passport_body: RichTextLabel
var _dialog_panel: PanelContainer
var _dialog_title: Label
var _dialog_npc: Label
var _dialog_hint: Label
var _dialog_buttons: VBoxContainer
var _dialog_replies: Array = []
var _damage: TextureRect
var _loading: ColorRect
var _loading_label: Label
var _menu: Control
var _pause: Control
var _end: Control
var _end_title: Label
var _end_score: Label
var _splats: Array[TextureRect] = []
var _font: Font
var _font_bold: Font
var _message_tween: Tween
var _hit_marker := 0.0
var _hit_color := Color.WHITE
var _world_ready := false
var _swing_pulse := 0.0
var _end_victory := false

func _ready() -> void:
    layer = 10
    _font = load("res://fonts/DejaVuSans.ttf")
    _font_bold = load("res://fonts/DejaVuSans-Bold.ttf")
    _build_ui()

func setup(game_node: Node, player_node: Node3D, world_node: Node3D) -> void:
    game = game_node
    player = player_node
    world = world_node
    game.state_changed.connect(_on_state_changed)
    game.wave_started.connect(_on_wave_started)
    game.thrower_count_changed.connect(_on_thrower_count)
    game.score_changed.connect(_on_score_changed)
    game.message.connect(show_message)
    game.game_finished.connect(_on_game_finished)
    player.health_changed.connect(_on_health_changed)
    player.hit_taken.connect(_on_player_hit)
    player.reflect_success.connect(_on_reflect)
    if player.has_signal("address_hover_changed"):
        player.address_hover_changed.connect(_on_address_hover)
    if player.has_signal("address_opened"):
        player.address_opened.connect(_on_address_opened)
    if game.has_signal("npc_dialog_opened"):
        game.npc_dialog_opened.connect(_on_npc_dialog_opened)
    if game.has_signal("npc_dialog_closed"):
        game.npc_dialog_closed.connect(_on_npc_dialog_closed)
    _on_health_changed(player.health, player.max_health)
    _on_score_changed(0, 0)
    _show_play_hud(false)

func _build_ui() -> void:
    _root = Control.new()
    _root.name = "Root"
    _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)

    _overlay = Control.new()
    _overlay.name = "Overlay"
    _overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _overlay.draw.connect(_draw_overlay)
    _root.add_child(_overlay)

    _build_health()
    _build_score()
    _build_wave()
    _build_message()
    _build_hint()
    _build_passport_panel()
    _build_dialog_panel()
    _build_damage()
    _build_splats()
    _build_menus()
    _build_loading()

func _panel_style(alpha: float = 0.72) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = Color(0.06, 0.10, 0.07, alpha)
    s.border_color = Color(0.45, 0.65, 0.40, 0.55)
    s.set_border_width_all(1)
    s.set_corner_radius_all(10)
    s.set_content_margin_all(12)
    return s

func _make_label(text: String, size: int, color: Color = Color.WHITE, bold: bool = false) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_override("font", _font_bold if bold else _font)
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    l.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.04, 0.9))
    l.add_theme_constant_override("outline_size", 6)
    return l

func _build_health() -> void:
    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel", _panel_style())
    panel.position = Vector2(24, 20)
    panel.custom_minimum_size = Vector2(260, 0)
    _root.add_child(panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 6)
    panel.add_child(box)
    var title := _make_label("ЗДОРОВЬЕ", 14, Color("#cfe6c0"), true)
    box.add_child(title)
    _health_bar = ProgressBar.new()
    _health_bar.min_value = 0
    _health_bar.max_value = 100
    _health_bar.value = 100
    _health_bar.show_percentage = false
    _health_bar.custom_minimum_size = Vector2(236, 20)
    var bg := StyleBoxFlat.new()
    bg.bg_color = Color(0, 0, 0, 0.5)
    bg.set_corner_radius_all(6)
    _health_bar.add_theme_stylebox_override("background", bg)
    var fill := StyleBoxFlat.new()
    fill.bg_color = Color("#5fd47a")
    fill.set_corner_radius_all(6)
    _health_bar.add_theme_stylebox_override("fill", fill)
    box.add_child(_health_bar)
    _health_label = _make_label("100 / 100", 13, Color("#dff0d4"))
    box.add_child(_health_label)

func _build_score() -> void:
    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel", _panel_style())
    panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    panel.position = Vector2(-284, 20)
    panel.custom_minimum_size = Vector2(260, 0)
    _root.add_child(panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 2)
    box.alignment = BoxContainer.ALIGNMENT_END
    panel.add_child(box)
    var title := _make_label("СЧЁТ", 14, Color("#cfe6c0"), true)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    box.add_child(title)
    _score_label = _make_label("0", 38, Color("#ffd54a"), true)
    _score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    box.add_child(_score_label)
    _combo_label = _make_label("КОМБО x1", 15, Color("#8ee06a"), true)
    _combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _combo_label.visible = false
    box.add_child(_combo_label)

func _build_wave() -> void:
    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel", _panel_style())
    panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
    panel.position = Vector2(-170, 20)
    panel.custom_minimum_size = Vector2(340, 0)
    _root.add_child(panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 2)
    box.alignment = BoxContainer.ALIGNMENT_CENTER
    panel.add_child(box)
    _wave_label = _make_label("ВОЛНА 1 / 5", 22, Color("#ffd54a"), true)
    _wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(_wave_label)
    _enemies_label = _make_label("Метателей: 0", 15, Color("#f2e9d4"))
    _enemies_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(_enemies_label)

func _build_message() -> void:
    _message = _make_label("", 34, Color("#ffd54a"), true)
    _message.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    _message.position = Vector2(-500, -170)
    _message.custom_minimum_size = Vector2(1000, 80)
    _message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _message.modulate.a = 0.0
    _root.add_child(_message)

func _build_hint() -> void:
    _hint = _make_label("WASD — ходьба   •   Мышь — обзор   •   ЛКМ — удар   •   E — действие   •   Shift — бег   •   Пробел — прыжок   •   Esc — пауза", 14, Color(0.9, 0.95, 0.88, 0.8))
    _hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
    _hint.position = Vector2(-700, -40)
    _hint.custom_minimum_size = Vector2(1400, 24)
    _hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _root.add_child(_hint)
    _interact_hint = _make_label("E — действие", 20, Color("#ffd54a"), true)
    _interact_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
    _interact_hint.position = Vector2(-280, -78)
    _interact_hint.custom_minimum_size = Vector2(560, 28)
    _interact_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _interact_hint.visible = false
    _root.add_child(_interact_hint)

func _build_passport_panel() -> void:
    ## Полноэкранная карточка паспорта МКД по табличке у подъезда.
    _passport_panel = PanelContainer.new()
    _passport_panel.visible = false
    _passport_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    _passport_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
    _passport_panel.set_anchors_preset(Control.PRESET_CENTER)
    _passport_panel.offset_left = -360
    _passport_panel.offset_top = -280
    _passport_panel.offset_right = 360
    _passport_panel.offset_bottom = 280
    _root.add_child(_passport_panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 10)
    _passport_panel.add_child(box)
    var head := HBoxContainer.new()
    box.add_child(head)
    _passport_title = _make_label("Паспорт дома", 24, Color("#ffd54a"), true)
    _passport_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    head.add_child(_passport_title)
    var close := Button.new()
    close.text = "Закрыть"
    close.add_theme_font_override("font", _font)
    close.pressed.connect(hide_passport)
    head.add_child(close)
    _passport_body = RichTextLabel.new()
    _passport_body.bbcode_enabled = true
    _passport_body.fit_content = false
    _passport_body.scroll_active = true
    _passport_body.custom_minimum_size = Vector2(680, 460)
    _passport_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _passport_body.add_theme_font_override("normal_font", _font)
    _passport_body.add_theme_font_override("bold_font", _font_bold)
    _passport_body.add_theme_font_size_override("normal_font_size", 16)
    _passport_body.add_theme_color_override("default_color", Color(0.88, 0.93, 0.86))
    box.add_child(_passport_body)

func _build_dialog_panel() -> void:
    ## Выбор реплики игрока: тег ответа задаёт тип яйца (см. data/npc_dialog.json).
    _dialog_panel = PanelContainer.new()
    _dialog_panel.name = "NpcDialog"
    _dialog_panel.visible = false
    _dialog_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    _dialog_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
    _dialog_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    _dialog_panel.offset_left = -320
    _dialog_panel.offset_top = -280
    _dialog_panel.offset_right = 320
    _dialog_panel.offset_bottom = -36
    _root.add_child(_dialog_panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 10)
    _dialog_panel.add_child(box)
    _dialog_title = _make_label("Разговор", 22, Color("#ffd54a"), true)
    box.add_child(_dialog_title)
    _dialog_npc = _make_label("…", 18, Color("#fff6d8"))
    _dialog_npc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    box.add_child(_dialog_npc)
    _dialog_hint = _make_label("1–3 — выбрать ответ", 14, Color(0.7, 0.82, 0.72))
    box.add_child(_dialog_hint)
    _dialog_buttons = VBoxContainer.new()
    _dialog_buttons.add_theme_constant_override("separation", 8)
    box.add_child(_dialog_buttons)

func _on_npc_dialog_opened(_thrower: Node3D, prompt: Dictionary) -> void:
    show_npc_dialog(prompt)

func _on_npc_dialog_closed() -> void:
    hide_npc_dialog()

func show_npc_dialog(prompt: Dictionary) -> void:
    if _dialog_panel == null:
        return
    hide_passport()
    var title := str(prompt.get("title", "Житель"))
    _dialog_title.text = title
    _dialog_npc.text = "«%s»" % str(prompt.get("npc_line", "…"))
    _dialog_hint.text = "%s  ·  клавиши 1–3" % str(prompt.get("hint", "Выберите ответ"))
    for child in _dialog_buttons.get_children():
        child.queue_free()
    _dialog_replies = []
    var replies: Array = prompt.get("replies", [])
    var idx := 0
    for item in replies:
        if typeof(item) != TYPE_DICTIONARY:
            continue
        var tag := str(item.get("tag", "neutral"))
        var text := str(item.get("text", "…"))
        _dialog_replies.append({"tag": tag, "text": text})
        var b := Button.new()
        b.text = "%d. %s" % [idx + 1, text]
        b.add_theme_font_override("font", _font)
        b.add_theme_font_size_override("font_size", 16)
        var captured_tag := tag
        b.pressed.connect(func() -> void: _choose_dialog_reply(captured_tag))
        _dialog_buttons.add_child(b)
        idx += 1
    _dialog_panel.visible = true
    if player != null:
        player.set_mouse_captured(false)

func hide_npc_dialog() -> void:
    if _dialog_panel:
        _dialog_panel.visible = false
    _dialog_replies = []

func is_dialog_open() -> bool:
    return _dialog_panel != null and _dialog_panel.visible

func choose_dialog_by_index(index: int) -> bool:
    if index < 0 or index >= _dialog_replies.size():
        return false
    var reply: Dictionary = _dialog_replies[index]
    _choose_dialog_reply(str(reply.get("tag", "neutral")))
    return true

func _choose_dialog_reply(tag: String) -> void:
    hide_npc_dialog()
    if game != null and game.has_method("submit_npc_dialog_reply"):
        game.submit_npc_dialog_reply(tag)

func _build_damage() -> void:
    var grad := Gradient.new()
    grad.set_color(0, Color(1.0, 0.1, 0.05, 0.0))
    grad.set_color(1, Color(0.8, 0.05, 0.02, 0.85))
    var tex := GradientTexture2D.new()
    tex.gradient = grad
    tex.fill = GradientTexture2D.FILL_RADIAL
    tex.fill_from = Vector2(0.5, 0.5)
    tex.fill_to = Vector2(1.05, 0.5)
    tex.width = 512
    tex.height = 512
    _damage = TextureRect.new()
    _damage.texture = tex
    _damage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    _damage.stretch_mode = TextureRect.STRETCH_SCALE
    _damage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _damage.modulate.a = 0.0
    _damage.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(_damage)

func _build_splats() -> void:
    var tex: Texture2D = preload("res://scripts/egg.gd")._get_splat_texture()
    for i in range(3):
        var tr := TextureRect.new()
        tr.texture = tex
        tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        tr.size = Vector2(420, 420)
        tr.pivot_offset = Vector2(210, 210)
        tr.modulate.a = 0.0
        tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _root.add_child(tr)
        _splats.append(tr)

func _make_button(text: String, width: float = 340.0) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(width, 58)
    b.add_theme_font_override("font", _font_bold)
    b.add_theme_font_size_override("font_size", 26)
    b.add_theme_color_override("font_color", Color("#f6f2e4"))
    b.add_theme_color_override("font_hover_color", Color("#fff8c9"))
    var normal := StyleBoxFlat.new()
    normal.bg_color = Color("#2f6b46")
    normal.set_corner_radius_all(10)
    normal.set_border_width_all(2)
    normal.border_color = Color("#6fbf82")
    var hover := normal.duplicate() as StyleBoxFlat
    hover.bg_color = Color("#3d8557")
    var pressed := normal.duplicate() as StyleBoxFlat
    pressed.bg_color = Color("#245238")
    b.add_theme_stylebox_override("normal", normal)
    b.add_theme_stylebox_override("hover", hover)
    b.add_theme_stylebox_override("pressed", pressed)
    b.add_theme_stylebox_override("focus", normal)
    return b

func _build_menus() -> void:
    _menu = _make_overlay_panel()
    var v := VBoxContainer.new()
    v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    v.position = Vector2(-420, -300)
    v.custom_minimum_size = Vector2(840, 600)
    v.add_theme_constant_override("separation", 14)
    v.alignment = BoxContainer.ALIGNMENT_CENTER
    _menu.add_child(v)
    var title := _make_label("ЗЕЛЁНАЯ РОЩА", 64, Color("#f5edd6"), true)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_constant_override("outline_size", 14)
    v.add_child(title)
    var sub := _make_label("Пасхальный отпор", 40, Color("#ffd54a"), true)
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(sub)
    var desc := _make_label("Жители посёлка закидывают вас пасхальными яйцами.\nОтбивайте их теннисной ракеткой и возвращайте отправителям!", 20, Color("#e8f0df"))
    desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(desc)
    var spacer := Control.new()
    spacer.custom_minimum_size = Vector2(0, 8)
    v.add_child(spacer)
    var controls := _make_label("WASD — ходьба     Мышь — обзор     ЛКМ — удар ракеткой\nE — действие     Shift — бег     Пробел — прыжок     Esc — пауза\nПодбирайте куличи — они восстанавливают здоровье", 17, Color(0.85, 0.92, 0.82, 0.95))
    controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(controls)
    var b := _make_button("ИГРАТЬ", 360)
    b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    b.pressed.connect(_on_play_pressed)
    v.add_child(b)
    var qb := _make_button("ВЫЙТИ", 360)
    qb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    qb.pressed.connect(_on_quit_pressed)
    v.add_child(qb)
    var note := _make_label("5 волн • 25 метателей • одно большое пасхальное яйцо", 14, Color(0.8, 0.86, 0.75, 0.7))
    note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(note)

    _pause = _make_overlay_panel()
    var pv := VBoxContainer.new()
    pv.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    pv.position = Vector2(-220, -220)
    pv.custom_minimum_size = Vector2(440, 440)
    pv.add_theme_constant_override("separation", 18)
    pv.alignment = BoxContainer.ALIGNMENT_CENTER
    _pause.add_child(pv)
    var pt := _make_label("ПАУЗА", 54, Color("#f5edd6"), true)
    pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    pv.add_child(pt)
    var rb := _make_button("Продолжить")
    rb.pressed.connect(_on_resume_pressed)
    pv.add_child(rb)
    var sb := _make_button("Начать заново")
    sb.pressed.connect(_on_restart_pressed)
    pv.add_child(sb)
    var mb := _make_button("В меню")
    mb.pressed.connect(_on_menu_pressed)
    pv.add_child(mb)
    var qp := _make_button("Выйти из игры")
    qp.pressed.connect(_on_quit_pressed)
    pv.add_child(qp)

    _end = _make_overlay_panel()
    var ev := VBoxContainer.new()
    ev.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    ev.position = Vector2(-300, -260)
    ev.custom_minimum_size = Vector2(600, 520)
    ev.add_theme_constant_override("separation", 16)
    ev.alignment = BoxContainer.ALIGNMENT_CENTER
    _end.add_child(ev)
    _end_title = _make_label("ПОБЕДА!", 58, Color("#ffd54a"), true)
    _end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    ev.add_child(_end_title)
    _end_score = _make_label("Счёт: 0", 34, Color("#f5edd6"), true)
    _end_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    ev.add_child(_end_score)
    var eb := _make_button("Играть снова")
    eb.pressed.connect(_on_restart_pressed)
    ev.add_child(eb)
    var emb := _make_button("В меню")
    emb.pressed.connect(_on_menu_pressed)
    ev.add_child(emb)
    var eq := _make_button("Выйти из игры")
    eq.pressed.connect(_on_quit_pressed)
    ev.add_child(eq)

    _menu.visible = false
    _pause.visible = false
    _end.visible = false

func _make_overlay_panel() -> ColorRect:
    var rect := ColorRect.new()
    rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    rect.color = Color(0.02, 0.05, 0.03, 0.62)
    rect.mouse_filter = Control.MOUSE_FILTER_STOP
    _root.add_child(rect)
    return rect

func _build_loading() -> void:
    _loading = ColorRect.new()
    _loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _loading.color = Color("#0c1a12")
    _root.add_child(_loading)
    _loading_label = _make_label("Загрузка посёлка…", 28, Color("#e8f0df"), true)
    _loading_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    _loading_label.position = Vector2(-300, -20)
    _loading_label.custom_minimum_size = Vector2(600, 40)
    _loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _loading.add_child(_loading_label)

func set_loading_text(text: String) -> void:
    if _loading_label:
        _loading_label.text = text

func on_world_ready() -> void:
    _world_ready = true
    _loading.visible = false
    _menu.visible = true
    _show_play_hud(false)
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func start_game_debug() -> void:
    _world_ready = true
    _loading.visible = false
    _menu.visible = false
    _show_play_hud(true)
    game.start_game()

func _show_play_hud(on: bool) -> void:
    _health_bar.get_parent().get_parent().visible = on
    _score_label.get_parent().get_parent().visible = on
    _wave_label.get_parent().get_parent().visible = on
    _hint.visible = on
    _overlay.visible = on
    if not on:
        _interact_hint.visible = false
        hide_passport()
        hide_npc_dialog()

func _on_address_hover(card: Dictionary, active: bool) -> void:
    if _interact_hint == null:
        return
    if active and not card.is_empty():
        var num := str(card.get("housenumber", card.get("house", "")))
        _interact_hint.text = "E — паспорт дома %s" % num if num != "" else "E — открыть паспорт дома"
        _interact_hint.visible = _hint.visible
    else:
        # Не гасим подсказку, если её выставил универсальный Interact (дверь/житель).
        if _interact_hint.text.begins_with("E — паспорт"):
            _interact_hint.visible = false

func set_interact_prompt(text: String) -> void:
    ## Подсказка от scripts/interact.gd (дверь, житель, предмет, дом).
    if _interact_hint == null:
        return
    if text == "":
        if _interact_hint.visible and not _interact_hint.text.begins_with("E — паспорт"):
            _interact_hint.visible = false
        return
    _interact_hint.text = text
    _interact_hint.visible = game != null and str(game.state) == "playing"

func show_interact_card(title: String, body: String) -> void:
    ## Простая карточка для Interact: переиспользуем панель паспорта.
    if _passport_panel == null:
        return
    hide_npc_dialog()
    _passport_title.text = title
    _passport_body.text = body
    _passport_panel.visible = true

func hide_interact_card() -> void:
    hide_passport()

func _on_address_opened(card: Dictionary) -> void:
    show_passport(card)

func show_passport(card: Dictionary) -> void:
    if _passport_panel == null:
        return
    var num := str(card.get("housenumber", card.get("house", "")))
    var addr := str(card.get("address", ""))
    if addr == "":
        addr = "посёлок Зелёная Роща" + (", д. %s" % num if num != "" else "")
    _passport_title.text = "Паспорт: %s" % addr
    var lines: PackedStringArray = []
    var preferred := [
        ["building_id", "ID здания (OSM)"],
        ["house", "Номер дома"],
        ["housenumber", "Номер"],
        ["height", "Высота, м"],
        ["roof_type", "Тип крыши"],
        ["material", "Материал"],
        ["walls", "Стены"],
        ["facade_ref", "Фасад"],
        ["panorama_ref", "Панорама"],
        ["source", "Источник"],
        ["year_built", "Год постройки"],
        ["floors", "Этажей (ГИС)"],
        ["floors_above", "Надземных этажей"],
        ["floors_underground", "Подземных этажей"],
        ["rooms", "Помещений"],
        ["entrances", "Подъездов"],
        ["elevators", "Лифтов"],
        ["area_total", "Общая площадь, м²"],
        ["area_living", "Жилая площадь, м²"],
        ["series", "Серия"],
        ["heating", "Отопление"],
        ["wear", "Износ, %"],
        ["cadastre", "Кадастр"],
        ["residents", "Жителей"],
        ["url", "Ссылка"],
        ["note", "Заметка"],
    ]
    var used := {}
    for pair in preferred:
        var key: String = pair[0]
        var title: String = pair[1]
        if not card.has(key):
            continue
        var val = card[key]
        if val == null:
            continue
        var text := str(val).strip_edges()
        if text == "" or text == "0" or text == "0.0":
            continue
        if key == "height":
            text = "%.1f" % float(val)
        elif typeof(val) == TYPE_FLOAT and key.begins_with("area"):
            text = "%.1f" % float(val)
        lines.append("[b]%s:[/b] %s" % [title, text])
        used[key] = true
    for key in card.keys():
        if used.has(key) or key in ["address", "year_built_alt", "floors_alt", "rooms_alt", "area_total_alt"]:
            continue
        var val2 = card[key]
        if val2 == null:
            continue
        var text2 := str(val2).strip_edges()
        if text2 == "" or text2 == "0" or text2 == "0.0":
            continue
        lines.append("[b]%s:[/b] %s" % [str(key), text2])
        used[key] = true
    if lines.is_empty():
        lines.append("Нет данных паспорта для этого дома.")
    _passport_body.text = "\n".join(lines)
    _passport_panel.visible = true
    # Курсор для кнопки «Закрыть»; игра остаётся в playing, яйца на паузе не нужны.
    if player != null:
        player.set_mouse_captured(false)

func hide_passport() -> void:
    if _passport_panel:
        _passport_panel.visible = false
    if game != null and game.state == "playing" and player != null:
        player.set_mouse_captured(true)

func is_passport_open() -> bool:
    return _passport_panel != null and _passport_panel.visible

func _on_play_pressed() -> void:
    _menu.visible = false
    _end.visible = false
    _pause.visible = false
    _show_play_hud(true)
    game.start_game()

func _on_resume_pressed() -> void:
    game.resume()

func _on_restart_pressed() -> void:
    _pause.visible = false
    _end.visible = false
    _menu.visible = false
    _show_play_hud(true)
    game.start_game()

func _on_quit_pressed() -> void:
    get_tree().quit()

func _on_menu_pressed() -> void:
    _pause.visible = false
    _end.visible = false
    _show_play_hud(false)
    game.to_menu()
    _menu.visible = true

func _on_state_changed(new_state: String) -> void:
    if not _world_ready:
        return
    match new_state:
        "playing":
            _menu.visible = false
            _pause.visible = false
            _end.visible = false
            _show_play_hud(true)
        "paused":
            _pause.visible = true
        "gameover", "victory":
            _end.visible = true
            _pause.visible = false
        "menu":
            _menu.visible = true
            _show_play_hud(false)

func _on_wave_started(index: int, total: int, count: int) -> void:
    _wave_label.text = "ВОЛНА %d / %d" % [index, total]
    _enemies_label.text = "Метателей: %d" % count
    _swing_pulse = 0.6

func _on_thrower_count(alive: int, total: int) -> void:
    _enemies_label.text = "Метателей: %d / %d" % [alive, total]

func _on_score_changed(score: int, combo: int) -> void:
    _score_label.text = str(score)
    if combo > 1:
        _combo_label.visible = true
        _combo_label.text = "КОМБО x%d" % combo
    else:
        _combo_label.visible = false

func _on_health_changed(hp: float, max_hp: float) -> void:
    if _health_bar == null:
        return
    _health_bar.max_value = max_hp
    _health_bar.value = hp
    _health_label.text = "%d / %d" % [int(hp), int(max_hp)]
    var fill := _health_bar.get_theme_stylebox("fill") as StyleBoxFlat
    if fill:
        if hp > 60.0:
            fill.bg_color = Color("#5fd47a")
        elif hp > 30.0:
            fill.bg_color = Color("#e0c04a")
        else:
            fill.bg_color = Color("#e05a4a")

func _on_player_hit(_egg: Node) -> void:
    _damage.modulate.a = 1.0
    var tween := create_tween()
    tween.tween_property(_damage, "modulate:a", 0.0, 0.6)
    var tr := _splats[randi() % _splats.size()]
    var vp := _root.get_viewport_rect().size
    tr.position = Vector2(
        randf_range(vp.x * 0.18, vp.x * 0.55),
        randf_range(vp.y * 0.12, vp.y * 0.55)
    )
    tr.rotation = randf_range(-0.8, 0.8)
    tr.modulate.a = 0.92
    var tw := create_tween()
    tw.tween_interval(1.0)
    tw.tween_property(tr, "modulate:a", 0.0, 2.2)

func _on_reflect(_egg: Node, perfect: bool) -> void:
    _hit_marker = 0.16
    _hit_color = Color("#ffe37a") if perfect else Color.WHITE

func show_message(text: String, color: Color) -> void:
    if _message == null:
        return
    # На финальных экранах текст уже есть в заголовке — не дублируем.
    if game != null and game.state in ["gameover", "victory"]:
        return
    _message.text = text
    _message.add_theme_color_override("font_color", color)
    _message.modulate.a = 1.0
    if _message_tween:
        _message_tween.kill()
    _message_tween = create_tween()
    _message_tween.tween_interval(1.8)
    _message_tween.tween_property(_message, "modulate:a", 0.0, 0.8)

func _on_game_finished(victory: bool, score: int) -> void:
    if _message_tween:
        _message_tween.kill()
    _message.modulate.a = 0.0
    _end_victory = victory
    _end_title.text = "ПОБЕДА!" if victory else "ВАС ЗАКИДАЛИ"
    _end_title.add_theme_color_override("font_color", Color("#ffd54a") if victory else Color("#ff7b6a"))
    _end_score.text = "Счёт: %d" % score
    _end.visible = true

func _process(delta: float) -> void:
    _hit_marker = maxf(0.0, _hit_marker - delta)
    _swing_pulse = maxf(0.0, _swing_pulse - delta)
    if _overlay:
        _overlay.queue_redraw()

func _draw_overlay() -> void:
    if game == null or player == null:
        return
    if game.state != "playing" and game.state != "paused":
        return
    var vp := _overlay.size
    var center := vp * 0.5
    # Прицел.
    var spread := 7.0 + (3.0 if player.racket and player.racket.is_swinging() else 0.0)
    var col := Color(1, 1, 1, 0.88)
    _overlay.draw_circle(center, 2.2, col)
    for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
        _overlay.draw_line(center + d * spread, center + d * (spread + 8.0), col, 2.0)
    # Метка попадания.
    if _hit_marker > 0.0:
        var a := _hit_marker / 0.16
        var hc := Color(_hit_color.r, _hit_color.g, _hit_color.b, a)
        for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
            _overlay.draw_line(center + d * 7.0, center + d * 16.0, hc, 3.0)
    # Стрелки на метателей.
    var cam: Camera3D = player.camera
    for t in get_tree().get_nodes_in_group("throwers"):
        if t.is_defeated():
            continue
        var wp: Vector3 = t.global_position + Vector3(0, 1.6, 0)
        var local: Vector3 = cam.to_local(wp)
        var screen: Vector2 = cam.unproject_position(wp)
        var behind := local.z > 0.0
        var margin := 58.0
        var inner := Vector2(maxf(vp.x - margin * 2.0, 1.0), maxf(vp.y - margin * 2.0, 1.0))
        var rect := Rect2(Vector2(margin, margin), inner)
        var on_screen := not behind and rect.has_point(screen)
        if on_screen:
            # Маленький ромбик над метателем.
            var p := Vector2(screen.x, screen.y)
            var pts := PackedVector2Array([p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0)])
            _overlay.draw_colored_polygon(pts, Color(1.0, 0.35, 0.22, 0.85))
            continue
        var dir := (screen - center)
        if behind:
            dir = -dir
        if dir.length() < 0.01:
            dir = Vector2.UP
        dir = dir.normalized()
        var half := vp * 0.5
        var t_edge := INF
        if absf(dir.x) > 0.001:
            t_edge = minf(t_edge, (half.x - margin) / absf(dir.x))
        if absf(dir.y) > 0.001:
            t_edge = minf(t_edge, (half.y - margin) / absf(dir.y))
        var edge := center + dir * t_edge
        var perp := Vector2(-dir.y, dir.x)
        var tip := edge + dir * 14.0
        var pts2 := PackedVector2Array([tip, edge + perp * 10.0, edge - perp * 10.0])
        _overlay.draw_colored_polygon(pts2, Color(1.0, 0.32, 0.2, 0.9))
