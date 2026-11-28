extends SceneTree
## Проверка поведения Curve3D в Godot 4.7: сэмплирование ровно на конце кривой.
## Запуск: godot --headless --path . --script tools/curve_probe.gd


func _initialize() -> void:
	var c := Curve3D.new()
	c.bake_interval = 2.0
	c.add_point(Vector3.ZERO, Vector3(0, 0, -2), Vector3(0, 0, 2))
	c.add_point(Vector3(0, 0, -6), Vector3(0, 0, 2), Vector3(0, 0, -2))
	var length := c.get_baked_length()
	print("CURVE: points=%d length=%.2f baked_points=%d" % [c.point_count, length, c.get_baked_points().size()])
	for t in [0.0, 0.5, 0.999, 1.0]:
		print("CURVE: sample(%.3f) = %s" % [t, str(c.sample_baked(length * t))])
	quit(0)
