extends Node3D
## Демо Road Generator: асфальтовая улица с бордюром и парковочный карман
## у дома. Нужно для визуальной оценки плагина перед интеграцией.
## Запуск: godot --path . tools/road_demo.tscn

const ROAD_MAT := preload("res://addons/road-generator/resources/road_texture.material")

var _cam: Camera3D


func _ready() -> void:
	_setup_environment()
	_add_ground()
	_add_house(Vector3(9.0, 0.0, -24.0))
	var manager := RoadManager.new()
	manager.name = "RoadManager"
	add_child(manager)
	_street(manager)
	_parking(manager, Vector3(6.5, 0.05, -30.0))

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.position = Vector3(0.0, 45.0, -40.0)
	add_child(_cam)
	_cam.rotation_degrees = Vector3(-90, 0, 0)
	_cam.current = true
	await get_tree().create_timer(1.0).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://docs/verify/road_demo.png")
	print("SHOT: res://docs/verify/road_demo.png")
	get_tree().quit(0)


func _street(manager: RoadManager) -> void:
	var rc := RoadContainer.new()
	rc.name = "Street"
	rc.material_resource = ROAD_MAT
	rc.density = 2.0
	rc.underside_thickness = -1.0
	manager.add_child(rc)
	rc._auto_refresh = false
	var pts: Array[RoadPoint] = []
	var count := 12
	var step := 8.0
	for i in range(count):
		var rp := RoadPoint.new()
		rp.name = "RP_%02d" % i
		rc.add_child(rp)
		var z := -float(i) * step
		var x := sin(float(i) * 0.12) * 2.5
		rp.transform = Transform3D(Basis(), Vector3(x, 0.05, z))
		rp.lane_width = 1.75
		rp.shoulder_width_l = 0.5
		rp.shoulder_width_r = 0.5
		rp.gutter_profile = Vector2(0.3, -0.04)
		rp.prior_mag = step / 3.0
		rp.next_mag = step / 3.0
		rp.auto_lanes = false
		rp.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
		rp.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
		pts.append(rp)
	for i in range(count - 1):
		pts[i].connect_roadpoint(RoadPoint.PointInit.NEXT, pts[i + 1], RoadPoint.PointInit.PRIOR)
	rc._auto_refresh = true
	rc.rebuild_segments(true)


func _parking(manager: RoadManager, pos: Vector3) -> void:
	var rc := RoadContainer.new()
	rc.name = "ParkingPad"
	rc.material_resource = ROAD_MAT
	rc.density = 1.0
	rc.underside_thickness = -1.0
	manager.add_child(rc)
	rc._auto_refresh = false
	var a := RoadPoint.new()
	a.name = "RP_A"
	rc.add_child(a)
	a.transform = Transform3D(Basis(), pos)
	a.lane_width = 2.6
	a.shoulder_width_l = 0.0
	a.shoulder_width_r = 0.0
	a.gutter_profile = Vector2(0.0, 0.0)
	a.prior_mag = 1.5
	a.next_mag = 1.5
	a.auto_lanes = false
	a.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
	a.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
	var b := RoadPoint.new()
	b.name = "RP_B"
	rc.add_child(b)
	b.transform = Transform3D(Basis(), pos + Vector3(3.4, 0, -7.0))
	b.lane_width = 2.6
	b.shoulder_width_l = 0.0
	b.shoulder_width_r = 0.0
	b.gutter_profile = Vector2(0.0, 0.0)
	b.prior_mag = 1.5
	b.next_mag = 1.5
	b.auto_lanes = false
	b.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
	b.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
	a.connect_roadpoint(RoadPoint.PointInit.NEXT, b, RoadPoint.PointInit.PRIOR)
	rc._auto_refresh = true
	rc.rebuild_segments(true)


func _add_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 160)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#6f8a4a")
	mat.roughness = 1.0
	mat.albedo_texture = _grass_texture()
	mat.uv1_scale = Vector3(24, 32, 1)
	mi.material_override = mat
	mi.position = Vector3(0, 0, -40)
	add_child(mi)


func _add_house(pos: Vector3) -> void:
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(8, 3.2, 7)
	body.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#d8ccb7")
	mat.roughness = 0.95
	body.material_override = mat
	body.position = pos + Vector3(0, 1.6, 0)
	add_child(body)
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(8.6, 2.2, 7.6)
	roof.mesh = prism
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color("#8a4a3a")
	rmat.roughness = 0.9
	roof.material_override = rmat
	roof.position = pos + Vector3(0, 4.3, 0)
	add_child(roof)


func _grass_texture() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for y in range(64):
		for x in range(64):
			var v := 0.45 + (rng.randf() - 0.5) * 0.18
			img.set_pixel(x, y, Color(0.42 + v * 0.1, 0.55 + v * 0.15, 0.28 + v * 0.08))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#6f9fc4")
	sky_mat.sky_horizon_color = Color("#d7dfd9")
	sky_mat.ground_bottom_color = Color("#4f5c47")
	sky_mat.ground_horizon_color = Color("#aab6a3")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.ambient_light_sky_contribution = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.75)
	env.fog_density = 0.0006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(1.0, 0.96, 0.86)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	add_child(sun)


