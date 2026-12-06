extends SceneTree
## Проба цепочки Road Generator: печатает трансформы и AABB всех сегментов,
## чтобы понять, почему на виде сверху сегменты выглядят шестиугольниками.

const ROAD_MAT := preload("res://addons/road-generator/resources/road_texture.material")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var manager := RoadManager.new()
	root.add_child(manager)
	var rc := RoadContainer.new()
	rc.name = "Street"
	rc.material_resource = ROAD_MAT
	rc.density = 2.0
	rc.underside_thickness = -1.0
	manager.add_child(rc)
	await process_frame
	await process_frame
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
	await process_frame
	await process_frame
	await process_frame
	var segs: Array = rc.get_segments()
	print("SEGMENTS: %d" % segs.size())
	for seg in segs:
		var mi: MeshInstance3D = null
		for ch in seg.get_children():
			if ch is MeshInstance3D:
				mi = ch
				break
		if mi == null or mi.mesh == null:
			print("SEG %s: no mesh" % seg.name)
			continue
		var aabb: AABB = mi.mesh.get_aabb()
		var gp: Vector3 = seg.global_position
		print("SEG %s: pos=(%.2f,%.2f,%.2f) aabb_pos=(%.2f,%.2f,%.2f) size=(%.2f,%.2f,%.2f)" % [
			seg.name, gp.x, gp.y, gp.z, aabb.position.x, aabb.position.y, aabb.position.z,
			aabb.size.x, aabb.size.y, aabb.size.z])
	quit(0)
