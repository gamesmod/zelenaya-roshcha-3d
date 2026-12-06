extends SceneTree
## Проба одного сегмента Road Generator: печатает AABB меша и ширину
## первого/последнего поперечного ряда вершин.

const ROAD_MAT := preload("res://addons/road-generator/resources/road_texture.material")


func _init() -> void:
	print("PROBE INIT")
	call_deferred("_run")


func _run() -> void:
	print("PROBE RUN")
	var manager := RoadManager.new()
	root.add_child(manager)
	var rc := RoadContainer.new()
	rc.name = "Probe"
	rc.material_resource = ROAD_MAT
	rc.density = 2.0
	rc.underside_thickness = -1.0
	manager.add_child(rc)
	rc._auto_refresh = false
	var a := RoadPoint.new()
	a.name = "A"
	rc.add_child(a)
	a.transform = Transform3D(Basis(), Vector3(0, 0.05, 0))
	a.lane_width = 1.75
	a.shoulder_width_l = 0.5
	a.shoulder_width_r = 0.5
	a.gutter_profile = Vector2(0.3, -0.04)
	a.prior_mag = 2.666
	a.next_mag = 2.666
	a.auto_lanes = false
	a.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
	a.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
	var b := RoadPoint.new()
	b.name = "B"
	rc.add_child(b)
	b.transform = Transform3D(Basis(), Vector3(0, 0.05, -8))
	b.lane_width = 1.75
	b.shoulder_width_l = 0.5
	b.shoulder_width_r = 0.5
	b.gutter_profile = Vector2(0.3, -0.04)
	b.prior_mag = 2.666
	b.next_mag = 2.666
	b.auto_lanes = false
	b.traffic_dir = [RoadPoint.LaneDir.REVERSE, RoadPoint.LaneDir.FORWARD]
	b.lanes = [RoadPoint.LaneType.SLOW, RoadPoint.LaneType.SLOW]
	a.connect_roadpoint(RoadPoint.PointInit.NEXT, b, RoadPoint.PointInit.PRIOR)
	rc._auto_refresh = true
	await process_frame
	await process_frame
	rc.rebuild_segments(true)
	await process_frame
	await process_frame
	print("CHILDREN: %d" % rc.get_child_count())
	var seg_list: Array = rc.get_segments()
	print("SEGMENTS: %d" % seg_list.size())

	var segs: Array = seg_list
	for seg in segs:
		print("CHILD %s %s" % [seg.name, seg.get_class()])
		if not seg.has_method("do_roadmesh_creation"):
			continue
		var mi: MeshInstance3D = null
		for ch in seg.get_children():
			if ch is MeshInstance3D:
				mi = ch
				break
		if mi == null or mi.mesh == null:
			continue
		var arr: Array = mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var aabb: AABB = mi.mesh.get_aabb()
		print("SEG %s: verts=%d aabb=%s" % [seg.name, verts.size(), str(aabb)])
		# Первый и последний ряды: минимальный/максимальный Z, ширина по X.
		var min_z := INF
		var max_z := -INF
		for v in verts:
			min_z = min(min_z, v.z)
			max_z = max(max_z, v.z)
		var w_min := 0.0
		var w_max := 0.0
		var z_min := INF
		var z_max := -INF
		for v in verts:
			if abs(v.z - min_z) < 0.01:
				w_min = min(w_min, v.x)
				w_max = max(w_max, v.x)
				z_min = min(z_min, v.z)
				z_max = max(z_max, v.z)
		print("  z=%.3f: x=[%.3f..%.3f] width=%.3f" % [min_z, w_min, w_max, w_max - w_min])
		w_min = 0.0
		w_max = 0.0
		for v in verts:
			if abs(v.z - max_z) < 0.01:
				w_min = min(w_min, v.x)
				w_max = max(w_max, v.x)
		print("  z=%.3f: x=[%.3f..%.3f] width=%.3f" % [max_z, w_min, w_max, w_max - w_min])
		# Ширина в середине меша.
		var mid := (min_z + max_z) * 0.5
		w_min = 0.0
		w_max = 0.0
		var found := false
		for v in verts:
			if abs(v.z - mid) < 0.6:
				w_min = min(w_min, v.x)
				w_max = max(w_max, v.x)
				found = true
		if found:
			print("  z~%.3f: x=[%.3f..%.3f] width=%.3f" % [mid, w_min, w_max, w_max - w_min])
	quit(0)
