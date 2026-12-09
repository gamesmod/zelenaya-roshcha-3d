extends SceneTree
## Проверка, что ЛиАЗ собирается из текстур и имеет коллизию салона.

func _init() -> void:
    var bus: Node3D = load("res://scripts/liaz677.gd").new()
    root.add_child(bus)
    bus.build()
    var bodies := 0
    var meshes := 0
    for c in bus.get_children():
        if c is StaticBody3D:
            bodies += 1
        elif c is MeshInstance3D:
            meshes += 1
    var paint: Texture2D = load("res://assets/models/vehicles/liaz-677/textures/paint_cream.png")
    var floor: Texture2D = load("res://assets/models/vehicles/liaz-677/textures/linoleum.png")
    print("LIAZ_CHECK meshes=%d bodies=%d paint=%s floor=%s" % [meshes, bodies, paint != null, floor != null])
    quit(0 if bodies > 8 and meshes > 20 and paint != null and floor != null else 1)
