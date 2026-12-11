extends Node3D

## Небольшая тестовая сцена для проверки пресетов атмосферы.
## Запуск:
##   Godot_v4.7.2-stable_win64_console.exe --path . tools/atmosphere_test.tscn
## Скриншоты сохраняются в tmp/verify/atmosphere_*.png (по умолчанию) или в
## docs/verify/ при запуске с --docs-shots.

var _atm: Node
var _lamp: OmniLight3D
var _spot: SpotLight3D
var _shot_dir := "res://tmp/verify"


func _ready() -> void:
    for a in OS.get_cmdline_user_args():
        if a.begins_with("--shot-dir="):
            _shot_dir = a.get_slice("=", 1)
        elif a == "--docs-shots":
            _shot_dir = "res://docs/verify"
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
    DisplayServer.window_set_size(Vector2i(1280, 720))
    _build_scene()
    _atm = preload("res://scripts/atmosphere.gd").new()
    _atm.name = "Atmosphere"
    add_child(_atm)
    _atm.call("setup", self, "overcast")
    _set_night_lights(false)

    await get_tree().create_timer(1.2).timeout
    _shot("atmosphere_overcast")
    _atm.call("apply_preset", "zone_sunset", 0.6)
    _set_night_lights(false)
    await get_tree().create_timer(1.0).timeout
    _shot("atmosphere_sunset")
    _atm.call("apply_preset", "night", 0.6)
    _set_night_lights(true)
    await get_tree().create_timer(1.0).timeout
    _shot("atmosphere_night")
    _atm.call("apply_preset", "hl2", 0.6)
    _set_night_lights(false)
    await get_tree().create_timer(1.0).timeout
    _shot("atmosphere_hl2")
    get_tree().quit(0)


func _build_scene() -> void:
    var ground := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(80, 80)
    ground.mesh = plane
    var gm := StandardMaterial3D.new()
    gm.albedo_color = Color(0.36, 0.38, 0.33)
    gm.roughness = 0.95
    ground.material_override = gm
    add_child(ground)

    var positions: Array[Vector3] = [
        Vector3(-6, 1.5, -4), Vector3(0, 2.0, -8), Vector3(6, 1.2, -3),
        Vector3(-3, 0.8, 3), Vector3(4, 1.0, 4), Vector3(9, 2.5, -9),
    ]
    var colors: Array[Color] = [
        Color(0.45, 0.42, 0.35), Color(0.38, 0.40, 0.34), Color(0.52, 0.48, 0.40),
        Color(0.35, 0.38, 0.32), Color(0.48, 0.44, 0.38), Color(0.30, 0.32, 0.30),
    ]
    for i in positions.size():
        var box := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(2.0, positions[i].y * 2.0, 2.0)
        box.mesh = mesh
        box.position = positions[i]
        var mat := StandardMaterial3D.new()
        mat.albedo_color = colors[i]
        mat.roughness = 0.85
        box.material_override = mat
        add_child(box)

    var anomaly := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.6
    sphere.height = 1.2
    anomaly.mesh = sphere
    anomaly.position = Vector3(2.5, 0.8, -1.0)
    var am := StandardMaterial3D.new()
    am.albedo_color = Color(0.2, 0.8, 0.35)
    am.emission_enabled = true
    am.emission = Color(0.2, 1.0, 0.35)
    am.emission_energy_multiplier = 3.0
    anomaly.material_override = am
    add_child(anomaly)

    # Зелёный туман вокруг аномалии: показывает, что emission в FogMaterial
    # светится сам, но не освещает объекты.
    var anomaly_fog := FogVolume.new()
    anomaly_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
    anomaly_fog.size = Vector3(3.2, 3.2, 3.2)
    anomaly_fog.position = anomaly.position
    var afm := FogMaterial.new()
    afm.density = 0.5
    afm.albedo = Color(0.35, 0.85, 0.45)
    afm.emission = Color(0.15, 1.0, 0.30)
    afm.edge_fade = 0.45
    anomaly_fog.material = afm
    add_child(anomaly_fog)

    _lamp = OmniLight3D.new()
    _lamp.position = Vector3(-4, 3.5, 2)
    _lamp.light_color = Color(1.0, 0.65, 0.35)
    _lamp.light_energy = 2.0
    _lamp.omni_range = 14.0
    _lamp.light_volumetric_fog_energy = 2.0
    _lamp.shadow_enabled = true
    add_child(_lamp)

    _spot = SpotLight3D.new()
    _spot.position = Vector3(5, 7, 5)
    _spot.rotation_degrees = Vector3(-60, 25, 0)
    _spot.light_color = Color(0.65, 0.80, 1.0)
    _spot.light_energy = 4.0
    _spot.spot_range = 25.0
    _spot.spot_angle = 35.0
    _spot.light_volumetric_fog_energy = 4.0
    _spot.shadow_enabled = true
    add_child(_spot)

    # Свет внутри FogVolume: без него объём выглядит чёрным провалом.
    var fog_light := OmniLight3D.new()
    fog_light.position = Vector3(-8, 2.0, -2)
    fog_light.light_color = Color(1.0, 0.78, 0.50)
    fog_light.light_energy = 1.5
    fog_light.omni_range = 11.0
    fog_light.light_volumetric_fog_energy = 2.0
    add_child(fog_light)

    var fog := FogVolume.new()
    fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
    fog.size = Vector3(14, 5, 14)
    fog.position = Vector3(-8, 1.0, -2)
    var fm := FogMaterial.new()
    fm.density = 0.7
    fm.albedo = Color(0.85, 0.88, 0.85)
    fm.edge_fade = 0.3
    fog.material = fm
    add_child(fog)

    var cam := Camera3D.new()
    cam.position = Vector3(0, 7.0, 18)
    cam.fov = 62.0
    add_child(cam)
    cam.look_at(Vector3(0, 1.5, 0))


func _set_night_lights(on: bool) -> void:
    if _lamp != null:
        _lamp.light_energy = 2.0 if on else 0.0
    if _spot != null:
        _spot.light_energy = 4.0 if on else 0.0


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shot_dir))
    var img := get_viewport().get_texture().get_image()
    var path := "%s/%s.png" % [_shot_dir, name]
    img.save_png(path)
    print("SHOT: " + path)
