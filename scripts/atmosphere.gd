extends Node
class_name RoshchaAtmosphere

## Контроллер атмосферы для Godot 4.7 (Forward+).
## Создаёт WorldEnvironment, солнце, заполняющий свет и слой постобработки.
## Пресеты: day (текущий вид), overcast (STALKER), zone_sunset, night,
## hl2 (Half-Life 2) и indoor (Black Mesa).
##
## Подключение в main.gd:
##   var atmosphere := preload("res://scripts/atmosphere.gd").new()
##   add_child(atmosphere)
##   atmosphere.setup(self, "overcast")
## Старый _setup_environment() при этом нужно убрать, иначе будет два солнца.

signal preset_changed(preset_name: String)

const PRESET_NAMES := ["day", "overcast", "zone_sunset", "night", "hl2", "indoor"]

var _root: Node3D
var _env: Environment
var _sky_res: Sky
var _sky_proc: ProceduralSkyMaterial
var _sky_vol: RoshchaSky
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _post: CanvasLayer
var _post_rect: ColorRect
var _post_mat: ShaderMaterial
var _tween: Tween
var _presets: Dictionary
var _current := ""


func setup(root: Node3D, preset_name: String = "day") -> void:
    _root = root
    _create_nodes()
    _presets = {
        "day": _preset_day(),
        "overcast": _preset_overcast(),
        "zone_sunset": _preset_zone_sunset(),
        "night": _preset_night(),
        "hl2": _preset_hl2(),
        "indoor": _preset_indoor(),
    }
    apply_preset(preset_name, 0.0)


func get_current_preset() -> String:
    return _current


func cycle_preset(duration: float = 1.5) -> void:
    var idx := PRESET_NAMES.find(_current)
    var next: String = PRESET_NAMES[(idx + 1) % PRESET_NAMES.size()]
    apply_preset(next, duration)


func apply_preset(preset_name: String, duration: float = -1.0) -> void:
    if not _presets.has(preset_name):
        push_warning("RoshchaAtmosphere: неизвестный пресет " + preset_name)
        return
    var p: Dictionary = _presets[preset_name]
    var d: float = 1.5 if duration < 0.0 else duration
    _current = preset_name

    if _tween != null and _tween.is_valid():
        _tween.kill()

    _apply_flags(p)
    if d <= 0.0:
        _apply_environment(p)
        _apply_sky(p)
        _apply_lights(p)
    else:
        _tween = create_tween().set_parallel(true)
        _tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
        _tween_environment(p, d)
        _tween_sky(p, d)
        _tween_lights(p, d)

    _apply_post(p)
    preset_changed.emit(preset_name)


func _create_nodes() -> void:
    var we := WorldEnvironment.new()
    we.name = "WorldEnvironment"
    _env = Environment.new()
    _env.background_mode = Environment.BG_SKY
    _sky_res = Sky.new()
    _env.sky = _sky_res
    if RoshchaSky.is_supported():
        # Официальный шейдер Godot: физическое небо и объёмные облака.
        _sky_vol = RoshchaSky.new()
        _sky_res.sky_material = _sky_vol.material
    else:
        # Запасной путь для gl_compatibility: процедурное небо без объёма.
        _sky_proc = ProceduralSkyMaterial.new()
        _sky_res.sky_material = _sky_proc
    we.environment = _env
    _root.add_child(we)

    _sun = DirectionalLight3D.new()
    _sun.name = "Sun"
    _sun.shadow_enabled = true
    _sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    _sun.directional_shadow_max_distance = 380.0
    _sun.directional_shadow_fade_start = 0.75
    _sun.shadow_bias = 0.04
    _sun.shadow_normal_bias = 1.0
    _sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
    _root.add_child(_sun)

    _fill = DirectionalLight3D.new()
    _fill.name = "Fill"
    _fill.shadow_enabled = false
    _root.add_child(_fill)

    _post = CanvasLayer.new()
    _post.name = "AtmospherePostFX"
    _post.layer = 1
    _post.visible = false
    _post_rect = ColorRect.new()
    _post_rect.name = "ColorRect"
    _post_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _post_mat = ShaderMaterial.new()
    var shader := load("res://shaders/post_process.gdshader") as Shader
    if shader != null:
        _post_mat.shader = shader
        _post_rect.material = _post_mat
    else:
        push_warning("RoshchaAtmosphere: не найден shaders/post_process.gdshader")
    _post.add_child(_post_rect)
    _root.add_child(_post)


func _apply_flags(p: Dictionary) -> void:
    _env.background_mode = Environment.BG_SKY if p["use_sky"] else Environment.BG_COLOR
    _env.background_color = p["bg_color"]
    _env.fog_mode = Environment.FOG_MODE_DEPTH if p["fog_mode"] == "depth" else Environment.FOG_MODE_EXPONENTIAL
    _env.tonemap_mode = Environment.TONE_MAPPER_ACES if p["tonemap"] == "aces" else Environment.TONE_MAPPER_FILMIC
    _env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if p["ambient_source"] == "sky" else Environment.AMBIENT_SOURCE_COLOR
    _env.volumetric_fog_enabled = p["volumetric_enabled"]
    _env.glow_enabled = p["glow_enabled"]
    _env.ssao_enabled = p["ssao_enabled"]
    _env.ssil_enabled = p["ssil_enabled"]
    _env.ssr_enabled = p["ssr_enabled"]
    _env.adjustment_enabled = true
    _sun.visible = p["sun_energy"] > 0.01
    _fill.visible = p["fill_energy"] > 0.01
    _post.visible = p["post_enabled"]


func _apply_environment(p: Dictionary) -> void:
    _env.fog_density = p["fog_density"]
    _env.fog_light_color = p["fog_color"]
    _env.fog_light_energy = p["fog_energy"]
    _env.fog_depth_begin = p["fog_begin"]
    _env.fog_depth_end = p["fog_end"]
    _env.fog_depth_curve = p["fog_curve"]
    _env.fog_height = p["fog_height"]
    _env.fog_height_density = p["fog_height_density"]
    _env.fog_sun_scatter = p["fog_sun_scatter"]
    _env.fog_aerial_perspective = p["fog_aerial"]
    _env.fog_sky_affect = p["fog_sky_affect"]
    _env.volumetric_fog_density = p["volumetric_density"]
    _env.volumetric_fog_anisotropy = p["volumetric_anisotropy"]
    _env.volumetric_fog_length = p["volumetric_length"]
    _env.volumetric_fog_ambient_inject = p["volumetric_ambient"]
    _env.volumetric_fog_emission = p["volumetric_emission"]
    _env.volumetric_fog_emission_energy = p["volumetric_emission_energy"]
    _env.ambient_light_color = p["ambient_color"]
    _env.ambient_light_energy = p["ambient_energy"]
    _env.ambient_light_sky_contribution = p["ambient_sky_contribution"]
    _env.tonemap_exposure = p["tonemap_exposure"]
    _env.tonemap_white = p["tonemap_white"]
    _env.glow_intensity = p["glow_intensity"]
    _env.glow_strength = p["glow_strength"]
    _env.glow_bloom = p["glow_bloom"]
    _env.ssao_radius = p["ssao_radius"]
    _env.ssao_intensity = p["ssao_intensity"]
    _env.ssao_power = p["ssao_power"]
    _env.adjustment_brightness = p["adjustment_brightness"]
    _env.adjustment_contrast = p["adjustment_contrast"]
    _env.adjustment_saturation = p["adjustment_saturation"]


func _apply_sky(p: Dictionary) -> void:
    if _sky_vol != null:
        _sky_vol.apply(p)
        return
    _sky_proc.sky_top_color = p["sky_top"]
    _sky_proc.sky_horizon_color = p["sky_horizon"]
    _sky_proc.sky_energy_multiplier = p["sky_energy"]
    _sky_proc.ground_bottom_color = p["ground_bottom"]
    _sky_proc.ground_horizon_color = p["ground_horizon"]
    _sky_proc.sky_curve = p["sky_curve"]
    _sky_proc.ground_curve = p["ground_curve"]
    _sky_proc.sun_angle_max = p["sky_sun_angle_max"]
    _sky_proc.sun_curve = p["sky_sun_curve"]
    _sky_proc.use_debanding = true


func _apply_lights(p: Dictionary) -> void:
    _sun.light_color = p["sun_color"]
    _sun.light_energy = p["sun_energy"]
    _sun.rotation_degrees = p["sun_rotation"]
    _sun.light_angular_distance = p["sun_angular"]
    _sun.shadow_blur = p["shadow_blur"]
    _sun.directional_shadow_max_distance = p["shadow_distance"]
    _fill.light_color = p["fill_color"]
    _fill.light_energy = p["fill_energy"]
    _fill.rotation_degrees = p["fill_rotation"]


func _tween_environment(p: Dictionary, d: float) -> void:
    _tween.tween_property(_env, "fog_density", p["fog_density"], d)
    _tween.tween_property(_env, "fog_light_color", p["fog_color"], d)
    _tween.tween_property(_env, "fog_light_energy", p["fog_energy"], d)
    _tween.tween_property(_env, "fog_depth_begin", p["fog_begin"], d)
    _tween.tween_property(_env, "fog_depth_end", p["fog_end"], d)
    _tween.tween_property(_env, "fog_depth_curve", p["fog_curve"], d)
    _tween.tween_property(_env, "fog_height", p["fog_height"], d)
    _tween.tween_property(_env, "fog_height_density", p["fog_height_density"], d)
    _tween.tween_property(_env, "fog_sun_scatter", p["fog_sun_scatter"], d)
    _tween.tween_property(_env, "fog_aerial_perspective", p["fog_aerial"], d)
    _tween.tween_property(_env, "fog_sky_affect", p["fog_sky_affect"], d)
    _tween.tween_property(_env, "volumetric_fog_density", p["volumetric_density"], d)
    _tween.tween_property(_env, "volumetric_fog_anisotropy", p["volumetric_anisotropy"], d)
    _tween.tween_property(_env, "volumetric_fog_length", p["volumetric_length"], d)
    _tween.tween_property(_env, "volumetric_fog_ambient_inject", p["volumetric_ambient"], d)
    _tween.tween_property(_env, "volumetric_fog_emission", p["volumetric_emission"], d)
    _tween.tween_property(_env, "volumetric_fog_emission_energy", p["volumetric_emission_energy"], d)
    _tween.tween_property(_env, "ambient_light_color", p["ambient_color"], d)
    _tween.tween_property(_env, "ambient_light_energy", p["ambient_energy"], d)
    _tween.tween_property(_env, "ambient_light_sky_contribution", p["ambient_sky_contribution"], d)
    _tween.tween_property(_env, "tonemap_exposure", p["tonemap_exposure"], d)
    _tween.tween_property(_env, "tonemap_white", p["tonemap_white"], d)
    _tween.tween_property(_env, "glow_intensity", p["glow_intensity"], d)
    _tween.tween_property(_env, "glow_strength", p["glow_strength"], d)
    _tween.tween_property(_env, "glow_bloom", p["glow_bloom"], d)
    _tween.tween_property(_env, "ssao_radius", p["ssao_radius"], d)
    _tween.tween_property(_env, "ssao_intensity", p["ssao_intensity"], d)
    _tween.tween_property(_env, "ssao_power", p["ssao_power"], d)
    _tween.tween_property(_env, "adjustment_brightness", p["adjustment_brightness"], d)
    _tween.tween_property(_env, "adjustment_contrast", p["adjustment_contrast"], d)
    _tween.tween_property(_env, "adjustment_saturation", p["adjustment_saturation"], d)


func _tween_sky(p: Dictionary, d: float) -> void:
    if _sky_vol != null:
        var from := _sky_vol.current()
        var to := _sky_vol.params(p)
        _tween.tween_method(_sky_vol.blend.bind(from, to), 0.0, 1.0, d)
        return
    _tween.tween_property(_sky_proc, "sky_top_color", p["sky_top"], d)
    _tween.tween_property(_sky_proc, "sky_horizon_color", p["sky_horizon"], d)
    _tween.tween_property(_sky_proc, "sky_energy_multiplier", p["sky_energy"], d)
    _tween.tween_property(_sky_proc, "ground_bottom_color", p["ground_bottom"], d)
    _tween.tween_property(_sky_proc, "ground_horizon_color", p["ground_horizon"], d)
    _tween.tween_property(_sky_proc, "sky_curve", p["sky_curve"], d)
    _tween.tween_property(_sky_proc, "ground_curve", p["ground_curve"], d)
    _tween.tween_property(_sky_proc, "sun_angle_max", p["sky_sun_angle_max"], d)
    _tween.tween_property(_sky_proc, "sun_curve", p["sky_sun_curve"], d)


func _tween_lights(p: Dictionary, d: float) -> void:
    _tween.tween_property(_sun, "light_color", p["sun_color"], d)
    _tween.tween_property(_sun, "light_energy", p["sun_energy"], d)
    _tween.tween_property(_sun, "rotation_degrees", p["sun_rotation"], d)
    _tween.tween_property(_sun, "light_angular_distance", p["sun_angular"], d)
    _tween.tween_property(_sun, "shadow_blur", p["shadow_blur"], d)
    _tween.tween_property(_sun, "directional_shadow_max_distance", p["shadow_distance"], d)
    _tween.tween_property(_fill, "light_color", p["fill_color"], d)
    _tween.tween_property(_fill, "light_energy", p["fill_energy"], d)
    _tween.tween_property(_fill, "rotation_degrees", p["fill_rotation"], d)


func _apply_post(p: Dictionary) -> void:
    _post.visible = p["post_enabled"]
    if _post_mat == null or _post_mat.shader == null:
        return
    var style: Dictionary = _post_styles().get(p["post_style"], _post_styles()["clean"])
    for key in style:
        _post_mat.set_shader_parameter(key, style[key])


func _post_styles() -> Dictionary:
    return {
        "clean": {
            "grain_amount": 0.0,
            "grain_speed": 0.0,
            "vignette_strength": 0.18,
            "vignette_softness": 0.55,
            "aberration": 0.0,
            "scanline_strength": 0.0,
            "scanline_count": 540.0,
            "saturation": 1.0,
            "contrast": 1.0,
            "lift": 0.0,
            "tint": Color(1.0, 1.0, 1.0),
        },
        "stalker_overcast": {
            "grain_amount": 0.040,
            "grain_speed": 1.0,
            "vignette_strength": 0.45,
            "vignette_softness": 0.55,
            "aberration": 0.0015,
            "scanline_strength": 0.0,
            "scanline_count": 540.0,
            "saturation": 1.0,
            "contrast": 1.0,
            "lift": 0.0,
            "tint": Color(0.97, 1.0, 0.97),
        },
        "stalker_sunset": {
            "grain_amount": 0.035,
            "grain_speed": 1.0,
            "vignette_strength": 0.50,
            "vignette_softness": 0.55,
            "aberration": 0.0020,
            "scanline_strength": 0.0,
            "scanline_count": 540.0,
            "saturation": 1.0,
            "contrast": 1.0,
            "lift": 0.0,
            "tint": Color(1.0, 0.96, 0.90),
        },
        "stalker_night": {
            "grain_amount": 0.050,
            "grain_speed": 1.0,
            "vignette_strength": 0.55,
            "vignette_softness": 0.55,
            "aberration": 0.0025,
            "scanline_strength": 0.0,
            "scanline_count": 540.0,
            "saturation": 0.95,
            "contrast": 1.02,
            "lift": 0.0,
            "tint": Color(0.90, 0.95, 1.0),
        },
        "hl2": {
            "grain_amount": 0.020,
            "grain_speed": 1.0,
            "vignette_strength": 0.35,
            "vignette_softness": 0.55,
            "aberration": 0.0010,
            "scanline_strength": 0.0,
            "scanline_count": 540.0,
            "saturation": 1.0,
            "contrast": 1.0,
            "lift": 0.0,
            "tint": Color(0.95, 0.98, 1.0),
        },
        "black_mesa": {
            "grain_amount": 0.030,
            "grain_speed": 1.0,
            "vignette_strength": 0.40,
            "vignette_softness": 0.55,
            "aberration": 0.0015,
            "scanline_strength": 0.03,
            "scanline_count": 720.0,
            "saturation": 1.0,
            "contrast": 1.0,
            "lift": 0.0,
            "tint": Color(0.92, 1.0, 0.95),
        },
    }


func _base_preset() -> Dictionary:
    return {
        "use_sky": true,
        "bg_color": Color(0.18, 0.20, 0.22),
        "sky_top": Color(0.34, 0.38, 0.40),
        "sky_horizon": Color(0.62, 0.63, 0.60),
        "sky_energy": 0.75,
        "ground_bottom": Color(0.15, 0.14, 0.12),
        "ground_horizon": Color(0.40, 0.39, 0.34),
        "sky_curve": 0.15,
        "ground_curve": 0.1,
        "sky_sun_angle_max": 24.0,
        "sky_sun_curve": 0.12,
        "sun_color": Color(0.80, 0.84, 0.88),
        "sun_energy": 0.65,
        "sun_rotation": Vector3(-38.0, -35.0, 0.0),
        "sun_angular": 2.0,
        "shadow_blur": 2.0,
        "shadow_distance": 380.0,
        "fill_color": Color(1.0, 0.90, 0.77),
        "fill_energy": 0.0,
        "fill_rotation": Vector3(-18.0, 145.0, 0.0),
        "ambient_source": "sky",
        "ambient_color": Color(0.55, 0.60, 0.62),
        "ambient_energy": 0.85,
        "ambient_sky_contribution": 0.9,
        "tonemap": "aces",
        "tonemap_exposure": 1.0,
        "tonemap_white": 3.0,
        "fog_mode": "depth",
        "fog_density": 0.45,
        "fog_color": Color(0.58, 0.61, 0.60),
        "fog_energy": 0.8,
        "fog_begin": 10.0,
        "fog_end": 180.0,
        "fog_curve": 1.4,
        "fog_height": 0.0,
        "fog_height_density": 0.12,
        "fog_sun_scatter": 0.15,
        "fog_aerial": 0.65,
        "fog_sky_affect": 0.85,
        "volumetric_enabled": true,
        "volumetric_density": 0.012,
        "volumetric_anisotropy": 0.55,
        "volumetric_length": 96.0,
        "volumetric_ambient": 0.1,
        "volumetric_emission": Color(0.0, 0.0, 0.0),
        "volumetric_emission_energy": 1.0,
        "glow_enabled": true,
        "glow_intensity": 0.45,
        "glow_strength": 0.9,
        "glow_bloom": 0.0,
        "ssao_enabled": true,
        "ssao_radius": 1.4,
        "ssao_intensity": 2.0,
        "ssao_power": 1.5,
        "ssil_enabled": false,
        "ssr_enabled": false,
        "adjustment_brightness": 1.0,
        "adjustment_contrast": 1.06,
        "adjustment_saturation": 0.76,
        "post_enabled": true,
        "post_style": "stalker_overcast",
        # Небо: официальный шейдер Godot, ключи vol_* идут в uniform без префикса.
        "vol_cloud_coverage": 0.35,
        "vol_cloud_density": 0.05,
        "vol_cloud_steps_range": Vector2(96, 64),
        "vol_clouds_screen_lod": 0.75,
        "vol_cloud_time_scale": 5.0,
        "vol_cloud_direction": Vector2(0.9, 1.0),
        "vol_cloud_modulate": Color(1.0, 1.0, 1.0, 1.0),
        "vol_rayleigh": 1.6,
        "vol_rayleigh_color": Color(0.26, 0.41, 0.58, 1.0),
        "vol_mie": 0.06,
        "vol_mie_eccentricity": 0.7,
        "vol_mie_color": Color(0.92, 0.55, 0.57, 1.0),
        "vol_turbidity": 3.0,
        "vol_sun_disk_scale": 1.0,
        "vol_ground_color": Color(0.40, 0.44, 0.38, 1.0),
        "vol_exposure": 0.1,
        "vol_space_emit_color": Color(0.66, 0.85, 1.0, 1.0),
        "vol_space_emit_angle": 0.0,
        "vol_space_emit_strength": 0.0,
        "vol_cloud_camera_position_mult": Vector2(0.1, 0.2),
    }


func _preset_day() -> Dictionary:
    var p := _base_preset()
    p["sky_top"] = Color(0.373, 0.573, 0.749)
    p["sky_horizon"] = Color(0.859, 0.894, 0.847)
    p["sky_energy"] = 1.0
    p["ground_bottom"] = Color(0.294, 0.353, 0.267)
    p["ground_horizon"] = Color(0.663, 0.718, 0.635)
    p["sky_sun_angle_max"] = 8.0
    p["sky_sun_curve"] = 0.08
    p["sun_color"] = Color(1.0, 0.95, 0.84)
    p["sun_energy"] = 0.95
    p["sun_rotation"] = Vector3(-46.0, -38.0, 0.0)
    p["sun_angular"] = 0.5
    p["shadow_blur"] = 1.0
    p["shadow_distance"] = 380.0
    p["fill_energy"] = 0.3
    p["ambient_source"] = "sky"
    p["ambient_energy"] = 0.55
    p["ambient_sky_contribution"] = 0.62
    p["ambient_color"] = Color(0.910, 0.886, 0.812)
    p["tonemap"] = "filmic"
    p["tonemap_exposure"] = 0.92
    p["tonemap_white"] = 1.0
    p["fog_mode"] = "exponential"
    p["fog_density"] = 0.00045
    p["fog_color"] = Color(0.72, 0.78, 0.75)
    p["fog_energy"] = 1.0
    p["fog_sky_affect"] = 0.0
    p["fog_sun_scatter"] = 0.0
    p["fog_aerial"] = 0.0
    p["fog_height_density"] = 0.0
    p["volumetric_enabled"] = false
    p["volumetric_density"] = 0.0
    p["glow_intensity"] = 0.5
    p["ssao_radius"] = 1.4
    p["ssao_intensity"] = 1.3
    p["adjustment_contrast"] = 1.08
    p["adjustment_saturation"] = 1.12
    p["post_enabled"] = false
    p["post_style"] = "clean"
    p["vol_cloud_coverage"] = 0.3
    p["vol_cloud_density"] = 0.05
    p["vol_turbidity"] = 6.0
    p["vol_rayleigh"] = 2.0
    p["vol_mie"] = 0.05
    p["vol_exposure"] = 0.1
    p["vol_ground_color"] = Color(0.30, 0.35, 0.27, 1.0)
    return p


func _preset_overcast() -> Dictionary:
    var p := _base_preset()
    p["sky_top"] = Color(0.48, 0.53, 0.56)
    p["sky_horizon"] = Color(0.70, 0.72, 0.70)
    p["sky_energy"] = 0.9
    p["ground_bottom"] = Color(0.20, 0.19, 0.17)
    p["ground_horizon"] = Color(0.45, 0.44, 0.40)
    p["sun_color"] = Color(0.80, 0.84, 0.88)
    p["sun_energy"] = 0.85
    p["sun_rotation"] = Vector3(-38.0, -35.0, 0.0)
    p["sun_angular"] = 2.0
    p["shadow_blur"] = 2.0
    p["fill_energy"] = 0.0
    p["ambient_energy"] = 1.0
    p["ambient_sky_contribution"] = 0.9
    p["tonemap"] = "aces"
    p["tonemap_exposure"] = 1.6
    p["tonemap_white"] = 1.8
    p["fog_mode"] = "depth"
    p["fog_density"] = 0.4
    p["fog_color"] = Color(0.68, 0.71, 0.70)
    p["fog_energy"] = 0.9
    p["fog_begin"] = 10.0
    p["fog_end"] = 180.0
    p["fog_curve"] = 1.4
    p["fog_height_density"] = 0.12
    p["fog_sun_scatter"] = 0.15
    p["fog_aerial"] = 0.65
    p["fog_sky_affect"] = 0.85
    p["volumetric_enabled"] = true
    p["volumetric_density"] = 0.012
    p["volumetric_anisotropy"] = 0.55
    p["volumetric_length"] = 96.0
    p["volumetric_ambient"] = 0.15
    p["glow_intensity"] = 0.45
    p["ssao_intensity"] = 2.2
    p["adjustment_contrast"] = 1.06
    p["adjustment_saturation"] = 0.76
    p["post_enabled"] = true
    p["post_style"] = "stalker_overcast"
    p["vol_cloud_coverage"] = 0.85
    p["vol_cloud_density"] = 0.16
    p["vol_turbidity"] = 18.0
    p["vol_rayleigh"] = 3.0
    p["vol_mie"] = 0.12
    p["vol_exposure"] = 0.12
    p["vol_ground_color"] = Color(0.42, 0.43, 0.41, 1.0)
    return p


func _preset_zone_sunset() -> Dictionary:
    var p := _preset_overcast()
    p["sky_top"] = Color(0.16, 0.20, 0.28)
    p["sky_horizon"] = Color(0.85, 0.52, 0.28)
    p["sky_energy"] = 1.1
    p["ground_bottom"] = Color(0.10, 0.09, 0.08)
    p["ground_horizon"] = Color(0.40, 0.30, 0.22)
    p["sun_color"] = Color(1.0, 0.62, 0.32)
    p["sun_energy"] = 2.0
    p["sun_rotation"] = Vector3(-7.0, 125.0, 0.0)
    p["sun_angular"] = 1.2
    p["shadow_blur"] = 1.2
    p["fill_energy"] = 0.0
    p["ambient_energy"] = 0.6
    p["ambient_color"] = Color(0.50, 0.42, 0.36)
    p["fog_density"] = 0.5
    p["fog_color"] = Color(0.62, 0.45, 0.32)
    p["fog_energy"] = 1.0
    p["fog_begin"] = 8.0
    p["fog_end"] = 150.0
    p["fog_curve"] = 1.6
    p["fog_height_density"] = 0.15
    p["fog_sun_scatter"] = 0.9
    p["fog_aerial"] = 0.75
    p["fog_sky_affect"] = 0.7
    p["volumetric_density"] = 0.018
    p["volumetric_anisotropy"] = 0.72
    p["volumetric_length"] = 128.0
    p["volumetric_ambient"] = 0.05
    p["tonemap_exposure"] = 1.5
    p["tonemap_white"] = 2.5
    p["glow_intensity"] = 0.65
    p["glow_strength"] = 1.0
    p["glow_bloom"] = 0.03
    p["adjustment_contrast"] = 1.08
    p["adjustment_saturation"] = 0.85
    p["ssao_intensity"] = 2.4
    p["ssil_enabled"] = true
    p["ssr_enabled"] = true
    p["post_style"] = "stalker_sunset"
    p["vol_cloud_coverage"] = 0.5
    p["vol_cloud_density"] = 0.08
    p["vol_turbidity"] = 30.0
    p["vol_rayleigh"] = 2.4
    p["vol_mie"] = 0.1
    p["vol_exposure"] = 0.1
    p["vol_ground_color"] = Color(0.30, 0.26, 0.21, 1.0)
    return p


func _preset_night() -> Dictionary:
    var p := _preset_overcast()
    p["sky_top"] = Color(0.020, 0.030, 0.060)
    p["sky_horizon"] = Color(0.070, 0.090, 0.130)
    p["sky_energy"] = 0.6
    p["ground_bottom"] = Color(0.010, 0.012, 0.016)
    p["ground_horizon"] = Color(0.035, 0.040, 0.055)
    p["sun_color"] = Color(0.60, 0.70, 1.0)
    p["sun_energy"] = 0.25
    p["sun_rotation"] = Vector3(-55.0, 140.0, 0.0)
    p["sun_angular"] = 0.6
    p["shadow_blur"] = 1.0
    p["fill_energy"] = 0.0
    p["ambient_source"] = "color"
    p["ambient_color"] = Color(0.12, 0.15, 0.21)
    p["ambient_energy"] = 0.6
    p["fog_density"] = 0.5
    p["fog_color"] = Color(0.10, 0.12, 0.17)
    p["fog_energy"] = 0.8
    p["fog_begin"] = 6.0
    p["fog_end"] = 100.0
    p["fog_curve"] = 1.8
    p["fog_height_density"] = 0.18
    p["fog_sun_scatter"] = 0.1
    p["fog_aerial"] = 0.45
    p["fog_sky_affect"] = 0.55
    p["volumetric_density"] = 0.022
    p["volumetric_anisotropy"] = 0.6
    p["volumetric_length"] = 64.0
    p["volumetric_ambient"] = 0.02
    p["tonemap_exposure"] = 1.4
    p["tonemap_white"] = 1.8
    p["glow_intensity"] = 1.0
    p["glow_strength"] = 1.2
    p["glow_bloom"] = 0.08
    p["adjustment_contrast"] = 1.1
    p["adjustment_saturation"] = 0.7
    p["ssao_intensity"] = 2.5
    p["ssil_enabled"] = true
    p["ssr_enabled"] = true
    p["post_style"] = "stalker_night"
    p["vol_cloud_coverage"] = 0.25
    p["vol_cloud_density"] = 0.04
    p["vol_turbidity"] = 3.0
    p["vol_rayleigh"] = 1.2
    p["vol_mie"] = 0.03
    p["vol_exposure"] = 0.03
    p["vol_space_emit_strength"] = 0.6
    return p


func _preset_hl2() -> Dictionary:
    var p := _base_preset()
    p["sky_top"] = Color(0.28, 0.38, 0.50)
    p["sky_horizon"] = Color(0.65, 0.72, 0.78)
    p["sky_energy"] = 0.9
    p["ground_bottom"] = Color(0.12, 0.13, 0.14)
    p["ground_horizon"] = Color(0.40, 0.42, 0.42)
    p["sun_color"] = Color(1.0, 0.95, 0.85)
    p["sun_energy"] = 1.6
    p["sun_rotation"] = Vector3(-35.0, -25.0, 0.0)
    p["sun_angular"] = 0.6
    p["shadow_blur"] = 1.0
    p["shadow_distance"] = 380.0
    p["fill_color"] = Color(0.65, 0.75, 0.90)
    p["fill_energy"] = 0.25
    p["ambient_energy"] = 0.5
    p["ambient_sky_contribution"] = 0.6
    p["tonemap"] = "aces"
    p["tonemap_exposure"] = 1.05
    p["tonemap_white"] = 4.0
    p["fog_mode"] = "depth"
    p["fog_density"] = 0.25
    p["fog_color"] = Color(0.55, 0.62, 0.68)
    p["fog_energy"] = 1.0
    p["fog_begin"] = 20.0
    p["fog_end"] = 300.0
    p["fog_curve"] = 1.2
    p["fog_height_density"] = 0.05
    p["fog_sun_scatter"] = 0.25
    p["fog_aerial"] = 0.6
    p["fog_sky_affect"] = 0.7
    p["volumetric_enabled"] = true
    p["volumetric_density"] = 0.008
    p["volumetric_anisotropy"] = 0.5
    p["volumetric_length"] = 96.0
    p["volumetric_ambient"] = 0.05
    p["glow_intensity"] = 0.6
    p["glow_strength"] = 1.0
    p["glow_bloom"] = 0.05
    p["ssao_radius"] = 1.0
    p["ssao_intensity"] = 2.0
    p["ssil_enabled"] = false
    p["ssr_enabled"] = true
    p["adjustment_contrast"] = 1.1
    p["adjustment_saturation"] = 0.9
    p["post_enabled"] = true
    p["post_style"] = "hl2"
    p["vol_cloud_coverage"] = 0.3
    p["vol_cloud_density"] = 0.04
    p["vol_turbidity"] = 5.0
    p["vol_rayleigh"] = 1.8
    p["vol_mie"] = 0.03
    p["vol_exposure"] = 0.1
    return p


func _preset_indoor() -> Dictionary:
    var p := _preset_overcast()
    p["use_sky"] = false
    p["bg_color"] = Color(0.015, 0.018, 0.016)
    p["sun_energy"] = 0.0
    p["fill_energy"] = 0.0
    p["ambient_source"] = "color"
    p["ambient_color"] = Color(0.10, 0.13, 0.11)
    p["ambient_energy"] = 0.25
    p["fog_density"] = 0.25
    p["fog_color"] = Color(0.10, 0.14, 0.11)
    p["fog_energy"] = 0.6
    p["fog_begin"] = 2.0
    p["fog_end"] = 35.0
    p["fog_curve"] = 1.2
    p["fog_height_density"] = 0.0
    p["fog_sun_scatter"] = 0.0
    p["fog_aerial"] = 0.0
    p["fog_sky_affect"] = 0.0
    p["volumetric_density"] = 0.035
    p["volumetric_anisotropy"] = 0.25
    p["volumetric_length"] = 32.0
    p["volumetric_ambient"] = 0.05
    p["tonemap_exposure"] = 1.1
    p["tonemap_white"] = 2.5
    p["glow_intensity"] = 0.8
    p["glow_strength"] = 1.1
    p["glow_bloom"] = 0.05
    p["adjustment_contrast"] = 1.1
    p["adjustment_saturation"] = 0.85
    p["ssao_intensity"] = 2.8
    p["ssil_enabled"] = true
    p["ssr_enabled"] = false
    p["shadow_distance"] = 30.0
    p["post_style"] = "black_mesa"
    return p


func _process(delta: float) -> void:
    if _sky_vol == null:
        return
    _sky_vol.update_time(delta)
    var cam := get_viewport().get_camera_3d()
    if cam != null:
        _sky_vol.set_camera_height(cam.global_position.y)
