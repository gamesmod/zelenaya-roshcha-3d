extends RefCounted
class_name CharacterTypes
## Общие профили четырёх типов жителей Зелёной Рощи: сельская эстетика
## (Half-Life / S.T.A.L.K.E.R.), боевые параметры броска и пасхальные реплики;
## диалоговые правила яиц (тег ответа игрока → тип яйца).

enum Kind {
    WOMAN = 0,
    MAN = 1,
    CHILD = 2,
    ELDERLY = 3,
}

const KIND_IDS := ["woman", "man", "child", "elderly"]
const KIND_TITLES := ["Женщина", "Мужчина", "Ребёнок", "Старики"]
const DIALOG_PATH := "res://data/npc_dialog.json"

## Сцены-прототипы для волн и ручной расстановки.
const SCENE_PATHS := {
    Kind.WOMAN: "res://scenes/characters/woman.tscn",
    Kind.MAN: "res://scenes/characters/man.tscn",
    Kind.CHILD: "res://scenes/characters/child.tscn",
    Kind.ELDERLY: "res://scenes/characters/elderly.tscn",
}

## Краткие пасхальные поздравления — без ругани, под характер типа.
static var SPEECH := {
    Kind.WOMAN: PackedStringArray([
        "Светлой Пасхи!",
        "Христос воскресе!",
        "С праздником, родной!",
        "Прими яичко к Пасхе!",
        "Мира и добра в дом!",
    ]),
    Kind.MAN: PackedStringArray([
        "С Пасхой!",
        "Христос воскресе!",
        "На, держи пасхальное!",
        "Светлого праздника!",
        "Воистину воскресе!",
    ]),
    Kind.CHILD: PackedStringArray([
        "С Пааасхой!",
        "Лови яичко!",
        "Христос воскрес! Хи-хи!",
        "Яичко не бьётся!",
        "С праздничком!",
    ]),
    Kind.ELDERLY: PackedStringArray([
        "Христос воскресе!",
        "Христос воскресе, внучок!",
        "С Пасхой тебя!",
        "Крашеное — к счастью!",
        "Воистину воскресе!",
        "Бог в помощь на праздник!",
    ]),
}

static var _dialog_cache: Dictionary = {}

static func profile(kind: int) -> Dictionary:
    ## Базовые визуальные/темповые параметры. Урон яйца задаёт диалог
    ## (`resolve_egg`), а не случайный бросок: дети всегда 0; старики —
    ## тухлое 50 только после грубого/неверного ответа.
    match kind:
        Kind.WOMAN:
            return {
                "id": "woman",
                "title": "Женщина",
                "body_scale": 0.98,
                "capsule_height": 1.68,
                "capsule_radius": 0.30,
                "throw_interval_mul": 1.05,
                "aim_mul": 1.05,
                "strafe_speed": 1.15,
                "strafe_amp_mul": 1.0,
                "strafe_freq": 0.55,
                "aim_spread": 0.45,
                "egg_damage": 12.0,
                "egg_breaks_on_player": true,
                "egg_is_rotten": false,
                "bunny_chance": 0.65,
                "skin": Color("#e3b68f"),
                "coat_colors": [
                    Color("#c94f3d"), Color("#b04f7a"), Color("#d97a33"),
                    Color("#8a56b0"), Color("#e0b23c"),
                ],
                "pants_colors": [
                    Color("#5a3f55"), Color("#4a3f35"), Color("#6b4a5a"),
                ],
                "hat_colors": [
                    Color("#f0e6d8"), Color("#e8d4c0"), Color("#d8c4b0"),
                ],
                "boot_color": Color("#3a2a28"),
                "has_scarf": true,
                "has_apron": true,
                "has_skirt": true,
                "stoop": 0.0,
                "alert_y": 1.92,
                "speech_y": 2.15,
            }
        Kind.MAN:
            return {
                "id": "man",
                "title": "Мужчина",
                "body_scale": 1.02,
                "capsule_height": 1.78,
                "capsule_radius": 0.33,
                "throw_interval_mul": 0.92,
                "aim_mul": 0.92,
                "strafe_speed": 1.35,
                "strafe_amp_mul": 1.15,
                "strafe_freq": 0.6,
                "aim_spread": 0.4,
                "egg_damage": 12.0,
                "egg_breaks_on_player": true,
                "egg_is_rotten": false,
                "bunny_chance": 0.45,
                "skin": Color("#d4a574"),
                "coat_colors": [
                    Color("#3d6bb0"), Color("#4f9a5d"), Color("#4a3f35"),
                    Color("#37404f"), Color("#3f9a96"),
                ],
                "pants_colors": [
                    Color("#37404f"), Color("#2f3b33"), Color("#4a3f35"),
                ],
                "hat_colors": [
                    Color("#4a3f35"), Color("#37404f"), Color("#2f4a3a"),
                ],
                "boot_color": Color("#2a2622"),
                "has_ushanka": true,
                "has_vest": true,
                "stoop": 0.0,
                "alert_y": 2.02,
                "speech_y": 2.22,
            }
        Kind.CHILD:
            return {
                "id": "child",
                "title": "Ребёнок",
                "body_scale": 0.72,
                "capsule_height": 1.15,
                "capsule_radius": 0.24,
                "throw_interval_mul": 0.75,
                "aim_mul": 1.35,
                "strafe_speed": 1.7,
                "strafe_amp_mul": 1.45,
                "strafe_freq": 0.85,
                "aim_spread": 0.95,
                "egg_damage": 0.0,
                "egg_breaks_on_player": false,
                "egg_is_rotten": false,
                "bunny_chance": 0.85,
                "skin": Color("#f0c9a0"),
                "coat_colors": [
                    Color("#3d8fd0"), Color("#e85a6a"), Color("#5ecf7a"),
                    Color("#f0c040"), Color("#9a6fe0"),
                ],
                "pants_colors": [
                    Color("#3a5a8a"), Color("#5a3a4a"), Color("#2f5a45"),
                ],
                "hat_colors": [
                    Color("#e05a4a"), Color("#4a90d0"), Color("#f0d050"),
                ],
                "boot_color": Color("#4a3830"),
                "has_beanie": true,
                "stoop": 0.0,
                "alert_y": 1.45,
                "speech_y": 1.62,
            }
        Kind.ELDERLY:
            return {
                "id": "elderly",
                "title": "Старики",
                "body_scale": 0.94,
                "capsule_height": 1.58,
                "capsule_radius": 0.30,
                "throw_interval_mul": 1.35,
                "aim_mul": 1.25,
                "strafe_speed": 0.7,
                "strafe_amp_mul": 0.55,
                "strafe_freq": 0.35,
                "aim_spread": 0.7,
                # До диалога — безопасный профиль; тухлое 50 только после грубого ответа.
                "egg_damage": 0.0,
                "egg_breaks_on_player": true,
                "egg_is_rotten": false,
                "bunny_chance": 0.25,
                "skin": Color("#c9a888"),
                "coat_colors": [
                    Color("#6b5a48"), Color("#5a6a58"), Color("#7a5a4a"),
                    Color("#4a5560"), Color("#8a7048"),
                ],
                "pants_colors": [
                    Color("#3a3835"), Color("#4a4538"), Color("#2f3530"),
                ],
                "hat_colors": [
                    Color("#8a8a88"), Color("#6b5a48"), Color("#d8d0c0"),
                ],
                "boot_color": Color("#2a2420"),
                "has_shawl": true,
                "has_cane": true,
                "gray_hair": true,
                "stoop": 0.18,
                "alert_y": 1.78,
                "speech_y": 1.95,
            }
        _:
            return profile(Kind.MAN)

static func kind_from_id(id: String) -> int:
    var idx := KIND_IDS.find(id)
    return idx if idx >= 0 else Kind.MAN

static func random_kind() -> int:
    return pick_weighted_kind()

static func speech_line(kind: int) -> String:
    var lines: PackedStringArray = SPEECH.get(kind, SPEECH[Kind.MAN])
    if lines.is_empty():
        return "С Пасхой!"
    return lines[randi() % lines.size()]

static func scene_for(kind: int) -> PackedScene:
    return load(str(SCENE_PATHS[kind])) as PackedScene

static func dialog_data() -> Dictionary:
    if not _dialog_cache.is_empty():
        return _dialog_cache
    if not FileAccess.file_exists(DIALOG_PATH):
        push_warning("CharacterTypes: нет %s — встроенный запасной диалог" % DIALOG_PATH)
        _dialog_cache = _builtin_dialog_fallback()
        return _dialog_cache
    var f := FileAccess.open(DIALOG_PATH, FileAccess.READ)
    if f == null:
        _dialog_cache = _builtin_dialog_fallback()
        return _dialog_cache
    var parsed: Variant = JSON.parse_string(f.get_as_text())
    if typeof(parsed) != TYPE_DICTIONARY:
        _dialog_cache = _builtin_dialog_fallback()
        return _dialog_cache
    _dialog_cache = parsed
    return _dialog_cache

static func dialog_for(kind: int) -> Dictionary:
    var id: String = KIND_IDS[kind] if kind >= 0 and kind < KIND_IDS.size() else "man"
    var root := dialog_data()
    var dialogs: Dictionary = root.get("dialogs", {})
    var d: Variant = dialogs.get(id, {})
    return d if typeof(d) == TYPE_DICTIONARY else {}

static func tag_tone(tag: String) -> String:
    var tags: Dictionary = dialog_data().get("tags", {})
    var info: Variant = tags.get(tag, {})
    if typeof(info) == TYPE_DICTIONARY:
        return str(info.get("tone", "kind"))
    if tag in ["rude", "wrong_hello", "provoc"]:
        return "rude"
    return "kind"

static func resolve_egg(kind: int, reply_tag: String) -> Dictionary:
    ## Тип яйца от тега ответа игрока + типа NPC. Дети всегда без урона.
    var id: String = KIND_IDS[kind] if kind >= 0 and kind < KIND_IDS.size() else "man"
    var rules: Dictionary = dialog_data().get("egg_rules", {})
    var by_kind: Dictionary = rules.get(id, {})
    if id == "child":
        var any_rule: Dictionary = by_kind.get("any", {
            "damage": 0.0, "breaks_on_player": false, "rotten": false, "throw": true,
        })
        return _egg_dict(any_rule)
    var picked: Variant = by_kind.get(reply_tag, null)
    if picked == null and tag_tone(reply_tag) == "rude":
        picked = by_kind.get("default_rude", by_kind.get("rude", null))
    if picked == null and tag_tone(reply_tag) == "kind":
        picked = by_kind.get("kind", by_kind.get("neutral", null))
    if picked == null:
        # Запас: обычное яйцо взрослых / мягкое для стариков.
        if id == "elderly":
            picked = {"damage": 0.0, "breaks_on_player": true, "rotten": false, "throw": false}
        else:
            picked = {"damage": 12.0, "breaks_on_player": true, "rotten": false, "throw": true}
    return _egg_dict(picked)

static func _egg_dict(src: Variant) -> Dictionary:
    var d: Dictionary = src if typeof(src) == TYPE_DICTIONARY else {}
    return {
        "damage": float(d.get("damage", 12.0)),
        "breaks_on_player": bool(d.get("breaks_on_player", true)),
        "rotten": bool(d.get("rotten", false)),
        "throw": bool(d.get("throw", true)),
    }

static func spawn_weights() -> Dictionary:
    var w: Dictionary = dialog_data().get("spawn_weights", {})
    if w.is_empty():
        return {"woman": 3, "man": 3, "child": 2, "elderly": 1}
    return w

static func pick_weighted_kind() -> int:
    ## Стариков меньше: вес elderly ниже woman/man/child.
    var weights := spawn_weights()
    var total := 0
    var pairs: Array = []
    for i in range(KIND_IDS.size()):
        var wt := int(weights.get(KIND_IDS[i], 1))
        if wt < 1:
            wt = 1
        pairs.append([i, wt])
        total += wt
    var roll := randi() % maxi(total, 1)
    var acc := 0
    for pair in pairs:
        acc += int(pair[1])
        if roll < acc:
            return int(pair[0])
    return Kind.MAN

static func _builtin_dialog_fallback() -> Dictionary:
    return {
        "tags": {
            "paschal_correct": {"tone": "kind"},
            "kind": {"tone": "kind"},
            "neutral": {"tone": "kind"},
            "wrong_hello": {"tone": "rude"},
            "rude": {"tone": "rude"},
        },
        "egg_rules": {
            "child": {"any": {"damage": 0, "breaks_on_player": false, "rotten": false, "throw": true}},
            "elderly": {
                "paschal_correct": {"damage": 0, "breaks_on_player": true, "rotten": false, "throw": false},
                "kind": {"damage": 0, "breaks_on_player": true, "rotten": false, "throw": false},
                "neutral": {"damage": 0, "breaks_on_player": true, "rotten": false, "throw": false},
                "wrong_hello": {"damage": 50, "breaks_on_player": true, "rotten": true, "throw": true},
                "rude": {"damage": 50, "breaks_on_player": true, "rotten": true, "throw": true},
            },
            "woman": {
                "kind": {"damage": 12, "breaks_on_player": true, "rotten": false, "throw": true},
                "neutral": {"damage": 12, "breaks_on_player": true, "rotten": false, "throw": true},
                "rude": {"damage": 50, "breaks_on_player": true, "rotten": true, "throw": true},
                "wrong_hello": {"damage": 50, "breaks_on_player": true, "rotten": true, "throw": true},
            },
            "man": {
                "kind": {"damage": 12, "breaks_on_player": true, "rotten": false, "throw": true},
                "neutral": {"damage": 12, "breaks_on_player": true, "rotten": false, "throw": true},
                "rude": {"damage": 50, "breaks_on_player": true, "rotten": true, "throw": true},
                "wrong_hello": {"damage": 50, "breaks_on_player": true, "rotten": true, "throw": true},
            },
        },
        "dialogs": {
            "elderly": {
                "npc_line": "Христос воскресе!",
                "replies": [
                    {"text": "Воистину воскресе", "tag": "paschal_correct"},
                    {"text": "Здравствуйте", "tag": "wrong_hello"},
                    {"text": "Обойдётесь без яиц!", "tag": "rude"},
                ],
            },
            "woman": {
                "npc_line": "Светлой Пасхи!",
                "replies": [
                    {"text": "Спасибо, и вас!", "tag": "kind"},
                    {"text": "Доброго дня", "tag": "neutral"},
                    {"text": "Отстаньте", "tag": "rude"},
                ],
            },
            "man": {
                "npc_line": "С Пасхой!",
                "replies": [
                    {"text": "Воистину воскресе", "tag": "paschal_correct"},
                    {"text": "Нормально", "tag": "neutral"},
                    {"text": "Сам лови!", "tag": "rude"},
                ],
            },
            "child": {
                "npc_line": "С Пааасхой!",
                "replies": [
                    {"text": "Давай поиграем", "tag": "kind"},
                    {"text": "Ну давай", "tag": "neutral"},
                    {"text": "Некогда", "tag": "rude"},
                ],
            },
        },
        "spawn_weights": {"woman": 3, "man": 3, "child": 2, "elderly": 1},
    }
