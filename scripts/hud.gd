extends CanvasLayer
## Интерфейс: заголовок, статус, счётчик тайлов, подсказки, меню слоёв,
## карточка адреса по клику, атрибуция и загрузочный оверлей.

var world: Node3D = null
var camera_rig: Node3D = null
var _root: Control
var _loading: ColorRect
var _loading_bar: ProgressBar
var _loading_status: Label
var _status_label: Label
var _tiles_label: Label
var _zoom_label: Label
var _address_panel: PanelContainer
var _address_title: Label
var _address_details: Label
var _layer_panel: PanelContainer
var _checks: Dictionary = {}
var _tile_timer := 0.0
var _font: Font
var _font_bold: Font

func _ready() -> void:
    _font = load("res://fonts/DejaVuSans.ttf")
    _font_bold = load("res://fonts/DejaVuSans-Bold.ttf")
    _build_ui()
    TileService.status_changed.connect(_update_tiles)
    set_process(true)

func _panel_style(alpha: float = 0.88) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = Color(0.055, 0.12, 0.09, alpha)
    s.border_width_left = 1
    s.border_width_top = 1
    s.border_width_right = 1
    s.border_width_bottom = 1
    s.border_color = Color(0.31, 0.48, 0.37, 0.85)
    s.corner_radius_top_left = 10
    s.corner_radius_top_right = 10
    s.corner_radius_bottom_left = 10
    s.corner_radius_bottom_right = 10
    s.content_margin_left = 14
    s.content_margin_right = 14
    s.content_margin_top = 10
    s.content_margin_bottom = 10
    s.shadow_color = Color(0, 0, 0, 0.25)
    s.shadow_size = 6
    return s

func _make_label(text: String, size: int, color: Color = Color.WHITE) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    return l

func _build_ui() -> void:
    _root = Control.new()
    _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)

    # Заголовок и статус, верхний левый угол.
    var top := PanelContainer.new()
    top.set_anchors_preset(Control.PRESET_TOP_LEFT)
    top.position = Vector2(18, 18)
    top.custom_minimum_size = Vector2(380, 0)
    top.add_theme_stylebox_override("panel", _panel_style())
    _root.add_child(top)
    var tv := VBoxContainer.new()
    tv.add_theme_constant_override("separation", 4)
    top.add_child(tv)
    var title := _make_label("Зелёная Роща 3D", 26, Color(0.95, 0.98, 0.9))
    title.add_theme_font_override("font", _font_bold)
    tv.add_child(title)
    tv.add_child(_make_label("Угличский район · Ярославская область", 14, Color(0.7, 0.82, 0.72)))
    _status_label = _make_label("Инициализация…", 14, Color(0.9, 0.93, 0.85))
    _status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    tv.add_child(_status_label)
    _tiles_label = _make_label(TileService.get_status_text(), 13, Color(0.65, 0.78, 0.7))
    tv.add_child(_tiles_label)
    _zoom_label = _make_label("Масштаб: z≈14.0", 13, Color(0.65, 0.78, 0.7))
    tv.add_child(_zoom_label)

    # Подсказки, нижний левый угол.
    var hint := PanelContainer.new()
    hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    hint.offset_left = 18
    hint.offset_top = -84
    hint.offset_right = 560
    hint.offset_bottom = -18
    hint.add_theme_stylebox_override("panel", _panel_style(0.78))
    _root.add_child(hint)
    var hint_label := _make_label("ЛКМ — адрес здания · ПКМ — поворот · колесо — масштаб\nWASD — движение · Shift — быстрее · L — слои · F11 — полный экран", 13, Color(0.82, 0.88, 0.8))
    hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    hint.add_child(hint_label)

    # Атрибуция, нижний правый угол.
    var attr := PanelContainer.new()
    attr.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    attr.offset_left = -470
    attr.offset_top = -44
    attr.offset_right = -18
    attr.offset_bottom = -14
    attr.add_theme_stylebox_override("panel", _panel_style(0.72))
    _root.add_child(attr)
    var attr_label := _make_label("© Яндекс (спутник) · © OpenStreetMap contributors, ODbL", 12, Color(0.78, 0.85, 0.78))
    attr_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    attr.add_child(attr_label)

    # Меню слоёв, верхний правый угол.
    _layer_panel = PanelContainer.new()
    _layer_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    _layer_panel.offset_left = -250
    _layer_panel.offset_top = 18
    _layer_panel.offset_right = -18
    _layer_panel.offset_bottom = 340
    _layer_panel.add_theme_stylebox_override("panel", _panel_style())
    _root.add_child(_layer_panel)
    var lv := VBoxContainer.new()
    lv.add_theme_constant_override("separation", 2)
    _layer_panel.add_child(lv)
    var lt := _make_label("Слои", 20, Color(0.95, 0.98, 0.9))
    lt.add_theme_font_override("font", _font_bold)
    lv.add_child(lt)
    lv.add_child(_make_label("L — скрыть/показать меню", 12, Color(0.65, 0.78, 0.7)))
    var layer_defs := [
        ["buildings", "Здания"],
        ["roads", "Дороги"],
        ["water", "Вода"],
        ["forest", "Лес"],
        ["green", "Зелёные зоны"],
        ["markers", "Маркеры"],
        ["labels", "Подписи"],
        ["ground", "Спутниковая подложка"]
    ]
    for d in layer_defs:
        var cb := CheckBox.new()
        cb.text = d[1]
        cb.button_pressed = true
        cb.add_theme_font_size_override("font_size", 14)
        cb.toggled.connect(_on_layer_toggled.bind(d[0]))
        lv.add_child(cb)
        _checks[d[0]] = cb

    # Карточка адреса, нижний центр.
    _address_panel = PanelContainer.new()
    _address_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    _address_panel.offset_left = -330
    _address_panel.offset_top = -250
    _address_panel.offset_right = 330
    _address_panel.offset_bottom = -18
    _address_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
    _address_panel.visible = false
    _root.add_child(_address_panel)
    var av := VBoxContainer.new()
    av.add_theme_constant_override("separation", 4)
    _address_panel.add_child(av)
    var ah := HBoxContainer.new()
    av.add_child(ah)
    var at := _make_label("Выбранное здание", 13, Color(0.65, 0.78, 0.7))
    at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    ah.add_child(at)
    var close := Button.new()
    close.text = "×"
    close.custom_minimum_size = Vector2(28, 24)
    close.pressed.connect(_on_close_address)
    ah.add_child(close)
    _address_title = _make_label("—", 21, Color(1.0, 0.95, 0.78))
    _address_title.add_theme_font_override("font", _font_bold)
    _address_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    av.add_child(_address_title)
    _address_details = _make_label("", 13, Color(0.82, 0.88, 0.8))
    _address_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    av.add_child(_address_details)

    # Загрузочный оверлей, последним — поверх всего.
    _loading = ColorRect.new()
    _loading.color = Color(0.043, 0.105, 0.082)
    _loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _loading.mouse_filter = Control.MOUSE_FILTER_STOP
    _root.add_child(_loading)
    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _loading.add_child(center)
    var lc := VBoxContainer.new()
    lc.custom_minimum_size = Vector2(560, 0)
    lc.alignment = BoxContainer.ALIGNMENT_CENTER
    lc.add_theme_constant_override("separation", 10)
    center.add_child(lc)
    var big := _make_label("Зелёная Роща 3D", 42, Color(0.93, 0.97, 0.88))
    big.add_theme_font_override("font", _font_bold)
    big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lc.add_child(big)
    var sub := _make_label("Загрузка геометрии OSM и спутниковой подложки", 16, Color(0.68, 0.8, 0.7))
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lc.add_child(sub)
    _loading_bar = ProgressBar.new()
    _loading_bar.custom_minimum_size = Vector2(520, 10)
    _loading_bar.show_percentage = false
    _loading_bar.max_value = 1
    _loading_bar.value = 0
    var bg := StyleBoxFlat.new()
    bg.bg_color = Color(0.03, 0.07, 0.055)
    bg.corner_radius_top_left = 5
    bg.corner_radius_top_right = 5
    bg.corner_radius_bottom_left = 5
    bg.corner_radius_bottom_right = 5
    var fill := StyleBoxFlat.new()
    fill.bg_color = Color(0.42, 0.68, 0.46)
    fill.corner_radius_top_left = 5
    fill.corner_radius_top_right = 5
    fill.corner_radius_bottom_left = 5
    fill.corner_radius_bottom_right = 5
    _loading_bar.add_theme_stylebox_override("background", bg)
    _loading_bar.add_theme_stylebox_override("fill", fill)
    lc.add_child(_loading_bar)
    _loading_status = _make_label("Чтение data/area.osm…", 14, Color(0.82, 0.88, 0.8))
    _loading_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _loading_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    lc.add_child(_loading_status)
    var foot := _make_label("© Яндекс · © OpenStreetMap contributors, ODbL", 12, Color(0.5, 0.62, 0.55))
    foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lc.add_child(foot)

func setup(world_node: Node3D, camera_node: Node3D) -> void:
    world = world_node
    camera_rig = camera_node
    world.build_started.connect(_on_build_started)
    world.build_progress.connect(_on_build_progress)
    world.build_finished.connect(_on_build_finished)
    world.build_failed.connect(_on_build_failed)
    world.address_selected.connect(_on_address_selected)
    world.address_cleared.connect(_on_address_cleared)

func _on_build_started() -> void:
    _loading.show()
    _loading.modulate.a = 1.0
    _status_label.text = "Сборка мира…"

func _on_build_progress(step: String, done: int, total: int) -> void:
    _loading_status.text = "%s  %d / %d" % [step, done, total]
    _loading_bar.max_value = total
    _loading_bar.value = done

func _on_build_finished(stats: Dictionary) -> void:
    var text := "Готово: %d зданий · %d участков дорог · %d маркеров" % [
        int(stats.get("buildings", 0)), int(stats.get("roads", 0)), int(stats.get("markers", 0))
    ]
    if int(stats.get("missing_ground", 0)) > 0:
        text += "\nПодложка: %d чанков без текстуры — запустите scripts/fetch_tiles.py" % int(stats["missing_ground"])
        _status_label.add_theme_color_override("font_color", Color(0.95, 0.8, 0.5))
    _status_label.text = text
    _loading_status.text = "Мир готов"
    _loading_bar.value = _loading_bar.max_value
    var tw := create_tween()
    tw.tween_interval(0.25)
    tw.tween_property(_loading, "modulate:a", 0.0, 0.7)
    tw.tween_callback(_loading.hide)

func _on_build_failed(reason: String) -> void:
    _status_label.text = "Ошибка: " + reason
    _status_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
    _loading_status.text = reason
    _loading_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
    _loading_bar.visible = false

func _on_address_selected(info: Dictionary) -> void:
    var street := str(info.get("street", ""))
    var place := str(info.get("place", ""))
    var number := str(info.get("housenumber", ""))
    var name := str(info.get("name", ""))
    var base := street
    if base == "":
        base = place
    if base == "":
        base = name
    if base == "":
        base = "Нет адреса в OSM"
    if number != "":
        base += ", " + number
    _address_title.text = base
    var lines: Array[String] = []
    if name != "" and name != base:
        lines.append("Название: " + name)
    var bt := str(info.get("building_type", ""))
    if bt != "":
        lines.append("Тип: " + _type_ru(bt))
    lines.append("Этажей: %d" % int(info.get("levels", 0)))
    lines.append("Высота: %.1f м" % float(info.get("height", 0.0)))
    var pp: Dictionary = info.get("passport", {})
    if not pp.is_empty():
        var bits: Array[String] = []
        var year := str(pp.get("year_built", ""))
        if year != "":
            bits.append(year + " г.")
        var floors := int(pp.get("floors_above", pp.get("floors", 0.0)))
        if floors > 0:
            bits.append("%d эт." % floors)
        var under := int(pp.get("floors_underground", 0.0))
        if under > 0:
            bits.append("+%d подз." % under)
        var rooms := int(pp.get("rooms", 0.0))
        if rooms > 0:
            bits.append("%d кв." % rooms)
        var area := float(pp.get("area_total", 0.0))
        if area > 0.0:
            bits.append("%.0f м²" % area)
        var walls := str(pp.get("walls", ""))
        if walls != "":
            bits.append(walls.to_lower())
        if not bits.is_empty():
            lines.append("Паспорт: " + ", ".join(bits))
        var cad := str(pp.get("cadastre", ""))
        if cad != "":
            lines.append("Кадастр: " + cad)
    if not bool(info.get("has_address", false)):
        lines.append("В OSM нет addr:* — показано только название/тип")
    _address_details.text = "\n".join(lines)
    _address_panel.visible = true

func _on_address_cleared() -> void:
    _address_panel.visible = false

func _on_close_address() -> void:
    if world != null:
        world.clear_selection()

func _on_layer_toggled(pressed: bool, layer: String) -> void:
    if world != null:
        world.set_layer_visible(layer, pressed)

func _type_ru(value: String) -> String:
    var map := {
        "yes": "здание", "house": "жилой дом", "detached": "жилой дом",
        "apartments": "многоквартирный дом", "garages": "гаражи",
        "garage": "гараж", "school": "школа", "college": "колледж",
        "church": "церковь", "retail": "магазин", "commercial": "коммерческое",
        "industrial": "производственное", "shed": "сарай", "barn": "амбар",
        "roof": "навес", "construction": "строится", "hut": "хижина"
    }
    return str(map.get(value, value))

func _update_tiles() -> void:
    if _tiles_label != null:
        _tiles_label.text = TileService.get_status_text()

func _process(delta: float) -> void:
    _tile_timer += delta
    if _tile_timer >= 0.5:
        _tile_timer = 0.0
        _update_tiles()
    if camera_rig != null and _zoom_label != null:
        _zoom_label.text = "Масштаб: z≈%.1f" % camera_rig.get_zoom_level()

func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("toggle_layers"):
        _layer_panel.visible = not _layer_panel.visible
