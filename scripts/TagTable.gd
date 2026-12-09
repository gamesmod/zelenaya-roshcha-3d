class_name TagTable
extends RefCounted

## Единая таблица "тег → слой → материал → дефолт". Используется OSMReader,
## FeatureBuilder, World и генератором docs/tags.md. Никаких других таблиц.

const BUILDING_DEFAULT_HEIGHT := 6.0
const FLOOR_HEIGHT := 3.0
const BUILDING_DEFAULT_COLOR := Color("#c0c0c0")

const BUILDING_PALETTE := [
    Color("#c0c0c0"), Color("#d8ccb7"), Color("#e7dcc6"),
    Color("#c9d3d5"), Color("#d7c1a5"), Color("#b9c3af"),
    Color("#e2d1b6"), Color("#cfc6b8"), Color("#c4d0c6")
]

const ROAD_WIDTHS := {
    "motorway": 8.0, "trunk": 7.5, "primary": 7.0,
    "secondary": 6.0, "tertiary": 5.0,
    "residential": 3.5, "living_street": 3.5, "unclassified": 3.5,
    "service": 3.0, "track": 3.0,
    "footway": 1.2, "path": 1.2, "steps": 1.2, "cycleway": 1.5,
    "pedestrian": 3.0, "road": 4.0
}

const ROAD_STYLES := {
    "motorway": "major", "trunk": "major", "primary": "major",
    "secondary": "major", "tertiary": "major",
    "residential": "residential", "living_street": "residential",
    "unclassified": "residential", "service": "service",
    "track": "track", "footway": "footway", "path": "path",
    "steps": "steps", "cycleway": "footway", "pedestrian": "footway",
    "road": "residential"
}

const WATER_VALUES := ["water", "reservoir", "basin", "river", "stream", "canal", "ditch"]
const FOREST_VALUES := ["wood", "scrub", "grassland", "wetland"]
const GREEN_LANDUSE := ["forest", "meadow", "grass", "farmland", "allotments", "cemetery", "industrial", "commercial", "garages", "residential"]

static func layer_for(tags: Dictionary) -> String:
    if tags.has("building") or tags.has("building:part"):
        return "buildings"
    if tags.has("highway"):
        return "roads"
    if tags.has("natural") and str(tags["natural"]) in WATER_VALUES:
        return "water"
    if tags.has("waterway"):
        return "water"
    if tags.has("landuse") and str(tags["landuse"]) in ["reservoir", "basin"]:
        return "water"
    if tags.has("natural") and str(tags["natural"]) in FOREST_VALUES:
        return "forest"
    if tags.has("landuse") and str(tags["landuse"]) in GREEN_LANDUSE:
        return "green"
    if tags.has("leisure"):
        return "green"
    if tags.has("amenity") or tags.has("shop"):
        return "markers"
    return ""

static func road_width(tags: Dictionary) -> float:
    var kind := str(tags.get("highway", "residential"))
    return float(ROAD_WIDTHS.get(kind, 3.0))

static func road_style(tags: Dictionary) -> String:
    var kind := str(tags.get("highway", "residential"))
    return str(ROAD_STYLES.get(kind, "residential"))

static func road_has_centerline(tags: Dictionary) -> bool:
    return road_style(tags) == "major"

static func road_color(style: String) -> Color:
    match style:
        "major":
            return Color("#4a4e52")
        "residential":
            return Color("#5b5e61")
        "service":
            return Color("#6a6c6d")
        "track":
            return Color("#8a7a62")
        "footway":
            return Color("#b9b09c")
        "path":
            return Color("#a99a80")
        "steps":
            return Color("#c2b8a5")
        _:
            return Color("#5b5e61")

static func building_levels(tags: Dictionary) -> float:
    if tags.has("building:levels"):
        var parsed := _parse_number(str(tags["building:levels"]))
        if parsed > 0.0:
            return parsed
    return 2.0

static func building_height(tags: Dictionary) -> float:
    if tags.has("height"):
        var h := _parse_number(str(tags["height"]))
        if h > 0.0:
            return clampf(h, 2.5, 40.0)
    var levels := building_levels(tags)
    return clampf(levels * FLOOR_HEIGHT, 2.5, 40.0)

static func building_color(tags: Dictionary) -> Color:
    if tags.has("building:colour"):
        var parsed := parse_color(str(tags["building:colour"]))
        if parsed.a > 0.0:
            return parsed
    if tags.has("building:color"):
        var parsed2 := parse_color(str(tags["building:color"]))
        if parsed2.a > 0.0:
            return parsed2
    var key := str(tags.get("addr:street", "")) + "|" + str(tags.get("addr:housenumber", "")) + "|" + str(tags.get("name", ""))
    var idx := absi(key.hash()) % BUILDING_PALETTE.size()
    return BUILDING_PALETTE[idx]

static func roof_color(tags: Dictionary, fallback: Color) -> Color:
    if tags.has("roof:colour"):
        var parsed := parse_color(str(tags["roof:colour"]))
        if parsed.a > 0.0:
            return parsed
    if tags.has("roof:color"):
        var parsed2 := parse_color(str(tags["roof:color"]))
        if parsed2.a > 0.0:
            return parsed2
    return fallback

static func building_type(tags: Dictionary) -> String:
    return str(tags.get("building", "yes"))

static func address_info(tags: Dictionary) -> Dictionary:
    var street := str(tags.get("addr:street", ""))
    var place := str(tags.get("addr:place", ""))
    # В OSM место записано по-разному («Зелёная Роща», «посёлок Зелёная Роща»),
    # приводим к официальному виду, чтобы адреса читались одинаково.
    if place.begins_with("Зелёная Роща") or place.begins_with("посёлок"):
        place = "посёлок Зелёная Роща"
    var number := str(tags.get("addr:housenumber", ""))
    var name := str(tags.get("name", ""))
    var levels := building_levels(tags)
    var height := building_height(tags)
    return {
        "street": street,
        "place": place,
        "housenumber": number,
        "name": name,
        "levels": levels,
        "height": height,
        "building_type": building_type(tags),
        "has_address": street != "" or place != "" or number != ""
    }

static func marker_color(tags: Dictionary) -> Color:
    if tags.has("shop"):
        match str(tags["shop"]):
            "supermarket", "convenience": return Color("#e9a23b")
            "alcohol": return Color("#b05a7a")
            "car_repair": return Color("#7a8a99")
            _: return Color("#e9a23b")
    var amenity := str(tags.get("amenity", ""))
    match amenity:
        "fuel": return Color("#d95f4b")
        "hospital": return Color("#d95f4b")
        "school", "college", "university": return Color("#e8c56a")
        "place_of_worship": return Color("#b58ac9")
        "parking": return Color("#5b8fb9")
        "cafe": return Color("#b9825a")
        "atm": return Color("#5fae86")
        "police": return Color("#5b8fb9")
        _: return Color("#5fae86")

static func marker_label(tags: Dictionary) -> String:
    return str(tags.get("name", tags.get("brand", tags.get("shop", tags.get("amenity", "")))))

static func marker_kind(tags: Dictionary) -> String:
    if tags.has("shop"):
        return "shop"
    return str(tags.get("amenity", "amenity"))

static func water_color(tags: Dictionary) -> Color:
    if tags.has("waterway") and str(tags["waterway"]) == "river":
        return Color("#3f7f9e")
    if tags.has("landuse") and str(tags["landuse"]) == "reservoir":
        return Color("#3e7f95")
    return Color("#4a90a8")

static func forest_color(tags: Dictionary) -> Color:
    match str(tags.get("natural", "")):
        "wood": return Color("#3e6b45")
        "scrub": return Color("#5f7d4b")
        "grassland": return Color("#7d9a5a")
        "wetland": return Color("#5e7f6c")
    return Color("#557a4f")

static func green_color(tags: Dictionary) -> Color:
    var lu := str(tags.get("landuse", ""))
    match lu:
        "residential": return Color("#b9b08f")
        "industrial": return Color("#8f8d84")
        "commercial": return Color("#a99c86")
        "garages": return Color("#9b968a")
        "cemetery": return Color("#7c8c72")
        "farmland": return Color("#b6ad72")
        "allotments": return Color("#9aa86a")
        "meadow", "grass": return Color("#8fa36a")
        "forest": return Color("#3e6b45")
    return Color("#8fa36a")

static func parse_color(value: String) -> Color:
    var v := value.strip_edges().to_lower()
    if v.begins_with("#"):
        return Color.html(v)
    var named := {
        "white": Color("#f2f0ea"), "black": Color("#2b2b2b"),
        "gray": Color("#b0b0b0"), "grey": Color("#b0b0b0"),
        "red": Color("#b45a4a"), "brown": Color("#8a6a4f"),
        "yellow": Color("#e2cf86"), "green": Color("#8aa87a"),
        "blue": Color("#8ba7bd"), "beige": Color("#d8cbb0"),
        "cream": Color("#efe4cb"), "orange": Color("#d79a5b")
    }
    if named.has(v):
        return named[v]
    return Color(0, 0, 0, 0)

static func _parse_number(value: String) -> float:
    var v := value.strip_edges().to_lower().replace(",", ".")
    var out := ""
    var seen_dot := false
    for i in range(v.length()):
        var c := v[i]
        if c >= "0" and c <= "9":
            out += c
        elif c == "." and not seen_dot:
            out += c
            seen_dot = true
        elif out != "":
            break
    if out == "":
        return 0.0
    return float(out)

static func describe() -> Array:
    return [
        {"tag": "building", "values": "yes, house, apartments, garages, school, church, retail", "layer": "buildings", "material": "facade + roof", "default": "2 этажа = 6.0 м, цвет #C0C0C0"},
        {"tag": "building:levels", "values": "1–6", "layer": "buildings", "material": "facade floors", "default": "2; высота = этажи × 3.0 м"},
        {"tag": "height", "values": "метры", "layer": "buildings", "material": "facade floors", "default": "пересчёт из building:levels"},
        {"tag": "building:colour", "values": "HEX / CSS name", "layer": "buildings", "material": "facade base", "default": "#C0C0C0"},
        {"tag": "addr:street / addr:housenumber / addr:place", "values": "строка", "layer": "buildings", "material": "HUD-адрес", "default": "«нет данных»"},
        {"tag": "highway=residential", "values": "21 путь", "layer": "roads", "material": "асфальт + осевая", "default": "3.5 м, осевая 0.12 м"},
        {"tag": "highway=service/track", "values": "87 / 7 путей", "layer": "roads", "material": "асфальт/грунт", "default": "3.0 м"},
        {"tag": "highway=primary/tertiary", "values": "5 / 2 пути", "layer": "roads", "material": "асфальт + осевая", "default": "7.0 / 5.0 м"},
        {"tag": "highway=footway/path/steps", "values": "3 / 3 / 2 пути", "layer": "roads", "material": "пунктир", "default": "1.2 м, штрих 1.0 м"},
        {"tag": "natural=water, waterway=river/stream", "values": "11 полигонов, 8 линий", "layer": "water", "material": "вода", "default": "−0.3 м"},
        {"tag": "natural=wood/scrub/wetland", "values": "22 полигона", "layer": "forest", "material": "лес", "default": "зелёный полупрозрачный"},
        {"tag": "landuse=industrial/commercial/residential/farmland", "values": "15/1/19/1", "layer": "green", "material": "подложка кварталов", "default": "полупрозрачный цвет"},
        {"tag": "leisure=stadium/pitch", "values": "1/1", "layer": "green", "material": "спортивная зона", "default": "зелёный"},
        {"tag": "amenity / shop", "values": "7 / 15", "layer": "markers", "material": "MultiMesh-маркер", "default": "2×2 м на высоте 1.5 м"}
    ]
