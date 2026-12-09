extends Node
## Клавиша E: луч из камеры решает действие.
## Дверь — открыть или закрыть, житель — реплика, предмет — подобрать,
## здание — табличка с паспортом. Клавиша не привязана к одному типу объекта.

const REACH := 3.2
const MASK := 2 | 8 | 16

var player: Node3D
var hud: CanvasLayer
var game: Node
var _focus: Node = null

func setup(player_node: Node3D, hud_node: CanvasLayer, game_node: Node) -> void:
    player = player_node
    hud = hud_node
    game = game_node

func _physics_process(_delta: float) -> void:
    if game == null or str(game.state) != "playing":
        _focus = null
        if hud != null:
            hud.set_interact_prompt("")
        return
    _focus = _find_target()
    if hud != null:
        hud.set_interact_prompt(_prompt(_focus))

func _unhandled_input(event: InputEvent) -> void:
    if not event.is_action_pressed("interact"):
        return
    if game == null or str(game.state) != "playing":
        return
    get_viewport().set_input_as_handled()
    if _focus == null:
        if hud != null:
            hud.hide_interact_card()
        return
    _act(_focus)

func _find_target() -> Node:
    var cam := player.get("camera") as Camera3D
    if cam == null:
        return null
    var from := cam.global_position
    var to := from + (-cam.global_basis.z) * REACH
    var query := PhysicsRayQueryParameters3D.create(from, to, MASK)
    query.collide_with_areas = false
    var body := player as CollisionObject3D
    if body != null:
        query.exclude = [body.get_rid()]
    var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return null
    return _host(hit.get("collider") as Node)

func _host(node: Node) -> Node:
    var current := node
    while current != null:
        if current.has_meta("interact_kind") or current.has_meta("address") or current.is_in_group("throwers"):
            return current
        current = current.get_parent()
    return null

func _kind(node: Node) -> String:
    if node.has_meta("interact_kind"):
        return str(node.get_meta("interact_kind"))
    if node.is_in_group("throwers"):
        return "talk"
    if node.has_meta("address"):
        return "building"
    return ""

func _prompt(node: Node) -> String:
    if node == null:
        return ""
    match _kind(node):
        "door":
            return "E — закрыть дверь" if bool(node.get_meta("door_open", false)) else "E — открыть дверь"
        "talk":
            return "E — говорить"
        "pickup":
            return "E — подобрать %s" % str(node.get_meta("interact_label", "предмет"))
        "building":
            return "E — сведения о доме"
        _:
            return ""

func _act(node: Node) -> void:
    match _kind(node):
        "door":
            _toggle_door(node)
        "talk":
            var who := str(node.get_meta("interact_label", "Житель"))
            var line := "…"
            if node.has_method("talk_line"):
                line = str(node.talk_line())
            if hud != null:
                hud.show_interact_card(who.capitalize(), line)
        "pickup":
            var label := str(node.get_meta("interact_label", "предмет"))
            node.queue_free()
            _focus = null
            if hud != null:
                hud.set_interact_prompt("")
                hud.show_interact_card("Подобрано", label.capitalize())
        "building":
            if hud != null:
                var card := _building_card(node.get_meta("address"))
                hud.show_interact_card(card["title"], card["body"])

func _toggle_door(hinge: Node3D) -> void:
    var open := bool(hinge.get_meta("door_open", false))
    hinge.set_meta("door_open", not open)
    var prev: Variant = hinge.get_meta("door_tween", null)
    if prev is Tween and (prev as Tween).is_valid():
        (prev as Tween).kill()
    var tween := hinge.create_tween()
    hinge.set_meta("door_tween", tween)
    var target := 0.0 if open else deg_to_rad(-100.0)
    tween.tween_property(hinge, "rotation:y", target, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _building_card(info: Dictionary) -> Dictionary:
    var place := str(info.get("place", ""))
    var street := str(info.get("street", ""))
    var number := str(info.get("housenumber", ""))
    var title := street if street != "" else place
    if title == "":
        title = "Дом"
    if number != "":
        title += ", " + number
    var lines: PackedStringArray = []
    var kind := str(info.get("building_type", ""))
    if kind != "":
        lines.append("Тип: " + _type_ru(kind))
    lines.append("Этажей: %d" % int(info.get("levels", 0)))
    lines.append("Высота: %.1f м" % float(info.get("height", 0.0)))
    var pp: Dictionary = info.get("passport", {})
    if not pp.is_empty():
        var year := str(pp.get("year_built", ""))
        if year != "":
            lines.append("Год постройки: " + year)
        var walls := str(pp.get("walls", ""))
        if walls != "":
            lines.append("Стены: " + walls)
        var rooms := int(pp.get("rooms", 0))
        if rooms > 0:
            lines.append("Квартир: %d" % rooms)
        var people := int(pp.get("residents", 0))
        if people > 0:
            lines.append("Жильцов: %d" % people)
        var cad := str(pp.get("cadastre", ""))
        if cad != "":
            lines.append("Кадастр: " + cad)
    if not bool(info.get("has_address", false)):
        lines.append("В OSM нет адреса.")
    return {"title": title, "body": "\n".join(lines)}

func _type_ru(value: String) -> String:
    match value:
        "yes", "house", "detached":
            return "жилой дом"
        "apartments":
            return "многоквартирный дом"
        "garages", "garage":
            return "гараж"
        "school":
            return "школа"
        "retail", "commercial":
            return "магазин"
        "shed":
            return "сарай"
        _:
            return value
