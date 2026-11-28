extends RefCounted
class_name RoshchaSky

## Небо Зелёной Рощи на официальном шейдере Godot (MIT):
## физическая атмосфера (Рэлей + Ми) и объёмные облака реймарчингом.
## Источник: godot-demo-projects/3d/sky_shaders, версия 4.7-6ad6167.
## Параметры пресетов лежат в scripts/atmosphere.gd с префиксом vol_.

const SHADER_PATH := "res://shaders/sky_volumetric_clouds.gdshader"
const TEX_PERLIN := "res://textures/sky/perlworlnoise.png"
const TEX_WORL := "res://textures/sky/worlnoise.webp"
const TEX_WEATHER := "res://textures/sky/weather.webp"
const TEX_SPACE := "res://textures/sky/space.webp"

## Радианс-карта 128 даёт более гладкий свет неба и почти не стоит FPS.
const RADIANCE := Sky.RADIANCE_SIZE_128
## Переопределяется из main.gd до создания неба (--sky-radiance=128).
static var default_radiance := RADIANCE
## Скорость жизни облаков: смещение шума в секунду.
const DEFAULT_TIME_SPEED := 0.008

var material: ShaderMaterial
var sky: Sky
var time_speed := DEFAULT_TIME_SPEED

var _time := 0.0
var _last := {}


func _init() -> void:
    material = ShaderMaterial.new()
    material.shader = load(SHADER_PATH) as Shader
    material.set_shader_parameter("perlworlnoise", load(TEX_PERLIN))
    material.set_shader_parameter("worlnoise", load(TEX_WORL))
    material.set_shader_parameter("cloud_map", load(TEX_WEATHER))
    material.set_shader_parameter("space_emit", load(TEX_SPACE))
    sky = Sky.new()
    sky.sky_material = material
    # Небо пересчитывается частями: полный купол каждый кадр на GTX 1060 слишком дорог.
    sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
    sky.radiance_size = default_radiance


static func is_supported() -> bool:
    ## Шейдер требует Forward+: проходы в половину и четверть разрешения
    ## и textureLod по 3D-шумам не работают в gl_compatibility.
    return RenderingServer.get_current_rendering_method() == "forward_plus" \
        and RenderingServer.get_rendering_device() != null


## Применить пресет: ключи vol_* превращаются в параметры шейдера.
func apply(p: Dictionary) -> void:
    for key in p:
        if key.begins_with("vol_"):
            var param: String = key.substr(4)
            material.set_shader_parameter(param, p[key])
            _last[param] = p[key]


## Только параметры неба из пресета — для твина между двумя пресетами.
func params(p: Dictionary) -> Dictionary:
    var out := {}
    for key in p:
        if key.begins_with("vol_"):
            out[key.substr(4)] = p[key]
    return out


## Текущие параметры шейдера: точка отсчёта для плавного перехода.
func current() -> Dictionary:
    return _last.duplicate()


## Интерполяция для Tween: blend(t, from, to).
func blend(t: float, from: Dictionary, to: Dictionary) -> void:
    for key in to:
        var b = to[key]
        var a = from.get(key, b)
        if a is Color and b is Color:
            material.set_shader_parameter(key, (a as Color).lerp(b, t))
        elif a is Vector2 and b is Vector2:
            material.set_shader_parameter(key, (a as Vector2).lerp(b, t))
        elif (a is float or a is int) and (b is float or b is int):
            material.set_shader_parameter(key, lerpf(float(a), float(b), t))
        _last[key] = material.get_shader_parameter(key)


## Движение облаков во времени.
func update_time(delta: float) -> void:
    _time += delta * time_speed
    material.set_shader_parameter("cloud_time_offset", _time)


## Высота камеры: слой облаков стоит на месте, а не едет за игроком.
func set_camera_height(y: float) -> void:
    material.set_shader_parameter("cloud_camera_height", y)
