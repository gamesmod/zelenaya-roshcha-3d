extends RefCounted
class_name CharacterTypes
## Общие профили четырёх типов жителей Зелёной Рощи: сельская эстетика
## (Half-Life / S.T.A.L.K.E.R.), боевые параметры броска и пасхальные реплики.

enum Kind {
    WOMAN = 0,
    MAN = 1,
    CHILD = 2,
    ELDERLY = 3,
}

const KIND_IDS := ["woman", "man", "child", "elderly"]
const KIND_TITLES := ["Женщина", "Мужчина", "Ребёнок", "Старики"]

## Сцены-прототипы для волн и ручной расстановки.
const SCENE_PATHS := {
    Kind.WOMAN: "res://scenes/characters/woman.tscn",
    Kind.MAN: "res://scenes/characters/man.tscn",
    Kind.CHILD: "res://scenes/characters/child.tscn",
    Kind.ELDERLY: "res://scenes/characters/elderly.tscn",
}

## Краткие пасхальные поздравления — без ругани, под характер типа.
const SPEECH := {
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
        "Христос воскресе, внучок!",
        "С Пасхой тебя!",
        "Крашеное — к счастью!",
        "Воистину воскресе!",
        "Бог в помощь на праздник!",
    ]),
}

static func profile(kind: int) -> Dictionary:
    ## Боевые и визуальные параметры. Яйца детей не ломаются и не ранят;
    ## у стариков — тухлые яйца с повышенным уроном.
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
                "egg_damage": 22.0,
                "egg_breaks_on_player": true,
                "egg_is_rotten": true,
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
    return randi() % KIND_IDS.size()

static func speech_line(kind: int) -> String:
    var lines: PackedStringArray = SPEECH.get(kind, SPEECH[Kind.MAN])
    if lines.is_empty():
        return "С Пасхой!"
    return lines[randi() % lines.size()]

static func scene_for(kind: int) -> PackedScene:
    return load(str(SCENE_PATHS[kind])) as PackedScene
