extends Node3D
## Зонд Road Generator: строит дорогу и «парковочный карман» кодом и печатает
## время сборки, число мешей и вершин. Запуск:
##   godot --headless --path . tools/road_probe.tscn
## Нужен только для проверки совместимости и стоимости рантайм-генерации.

const ROAD_MAT := preload("res://addons/road-generator/resources/road_texture.material")


func _ready() -> void:
	var t0 := Time.get_ticks_usec()
	var manager := RoadManager.new()
	manager.name = "RoadManager"
	add_child(manager)

	var road := _make_container(manager, "Street", 60, 6.0, 1.75, 0.35)
	var t_road := Time.get_ticks_usec()
	var pad := _make_pad(manager, "ParkingPad", Vector3(14.0, 0.05, -120.0), 5.0, 8.0)
	var t_pad := Time.get_ticks_usec()
	await get_tree().process_frame
	await get_tree().process_frame
	var t_done := Time.get_ticks_usec()

	_report("Street", road)
	_report("ParkingPad", pad)
	print("PROBE: road_ms=%.1f pad_ms=%.1f frame_ms=%.1f" % [
		(t_road - t0) / 1000.0, (t_pad - t_road) / 1000.0, (t_done - t_pad) / 1000.0,
	])
	get_tree().quit(0)


func _make_container(manager: RoadManager, node_name: String, count: int, step: float,
		lane_width: float, shoulder: float) -> RoadContainer:
	var rc := RoadContainer.new()
	rc.name = node_name
	rc.material_resource = ROAD_MAT
	rc.density = 2.0
	rc.underside_thickness = 0.25
	manager.add_child(rc)
	rc._auto_refresh = false
	var pts: Array[RoadPoint] = []
	for i in range(count):
		var rp := RoadPoint.new()
		rp.name = "RP_%03d" % i
		rc.add_child(rp)
		var z := -float(i) * step
		var x := sin(float(i) * 0.09) * 7.0
		rp.transform = Transform3D(Basis(), Vector3(x, 0.05, z))
		rp.lane_width = lane_width
		rp.shoulder_width_l = shoulder
		rp.shoulder_width_r = shoulder
		# Ручки кривой не длиннее трети шага, иначе на коротких OSM-сегментах
		# кривая вырождается (ошибка Curve3D «Zero length interval»).
		rp.prior_mag = step / 3.0
		rp.next_mag = step / 3.0
		rp.auto_lanes = false
		rp.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
		rp.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
		pts.append(rp)
	for i in range(count - 1):
		if not pts[i].connect_roadpoint(RoadPoint.PointInit.NEXT, pts[i + 1], RoadPoint.PointInit.PRIOR):
			push_error("Не удалось соединить RP_%03d и RP_%03d" % [i, i + 1])
	rc._auto_refresh = true
	rc.rebuild_segments(true)
	return rc


func _make_pad(manager: RoadManager, node_name: String, pos: Vector3, width: float,
		length: float) -> RoadContainer:
	var rc := RoadContainer.new()
	rc.name = node_name
	rc.material_resource = ROAD_MAT
	rc.density = 2.0
	rc.underside_thickness = 0.25
	manager.add_child(rc)
	rc._auto_refresh = false
	var a := RoadPoint.new()
	a.name = "RP_A"
	rc.add_child(a)
	a.transform = Transform3D(Basis(), pos)
	a.lane_width = width * 0.5
	a.shoulder_width_l = 0.0
	a.shoulder_width_r = 0.0
	a.prior_mag = length / 3.0
	a.next_mag = length / 3.0
	a.auto_lanes = false
	a.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
	a.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
	var b := RoadPoint.new()
	b.name = "RP_B"
	rc.add_child(b)
	b.transform = Transform3D(Basis(), pos + Vector3(0, 0, -length))
	b.lane_width = width * 0.5
	b.shoulder_width_l = 0.0
	b.shoulder_width_r = 0.0
	b.prior_mag = length / 3.0
	b.next_mag = length / 3.0
	b.auto_lanes = false
	b.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
	b.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
	if not a.connect_roadpoint(RoadPoint.PointInit.NEXT, b, RoadPoint.PointInit.PRIOR):
		push_error("Не удалось соединить точки парковки")
	rc._auto_refresh = true
	rc.rebuild_segments(true)
	return rc


func _report(node_name: String, rc: RoadContainer) -> void:
	var meshes := 0
	var verts := 0
	var aabb := AABB()
	var first := true
	for ch in rc.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		meshes += 1
		for s in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			verts += v.size()
			for p in v:
				if first:
					aabb = AABB(p, Vector3.ZERO)
					first = false
				else:
					aabb = aabb.expand(p)
	var segs := rc.get_segments().size()
	print("PROBE: %s points=%d segs=%d meshes=%d verts=%d size=%.1fx%.1fx%.1f" % [
		node_name, rc.get_roadpoints().size(), segs, meshes, verts,
		aabb.size.x, aabb.size.y, aabb.size.z,
	])
	if segs != rc.get_roadpoints().size() - 1:
		var pairs := {}
		for s in rc.get_segments():
			var key := "%s|%s" % [s.start_point.name, s.end_point.name]
			pairs[key] = int(pairs.get(key, 0)) + 1
		print("PROBE: %s unique_pairs=%d first=%s" % [node_name, pairs.size(), str(pairs.keys().slice(0, 4))])
	for s in rc.get_segments().slice(0, 3):
		print("PROBE: SEG %s %s->%s gp=%s p0=%s p1=%s" % [
			s.name, s.start_point.name, s.end_point.name, str(s.global_position),
			str(s.curve.get_point_position(0)), str(s.curve.get_point_position(1)),
		])
		print("PROBE: lanes=%s dirs=%s auto=%s" % [
			str(s.start_point.lanes), str(s.start_point.traffic_dir), str(s.start_point.auto_lanes),
		])
		var mi := s.get_node_or_null("RoadMesh") as MeshInstance3D
		if mi != null and mi.mesh != null:
			var arr := mi.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var zmin := INF
			var zmax := -INF
			for v in verts:
				zmin = minf(zmin, v.z)
				zmax = maxf(zmax, v.z)
			var near_w := 0.0
			var far_w := 0.0
			for v in verts:
				if absf(v.z - zmax) < 0.05:
					near_w = maxf(near_w, absf(v.x))
				if absf(v.z - zmin) < 0.05:
					far_w = maxf(far_w, absf(v.x))
			print("PROBE: MESH z=[%.1f, %.1f] half_width_near=%.2f far=%.2f" % [zmin, zmax, near_w, far_w])

