extends Node3D
## Детализация посёлка: деревья, заборы, фонари, скамейки, колодец,
## детская площадка, дровяники, клумбы, трава, машины, вывеска и
## пасхальный стол. Всё строится процедурно и с коллизиями.

var world: Node3D = null
var _rng := RandomNumberGenerator.new()
## Детализация считается в «координатах посёлка»: (0,0) — центр OSM-контура
## place=village, а не центр рамки мира. Рамка теперь задана границами Яндекса,
## и посёлок стоит в её северной части (при старом центре все детали уезжали
## в пустое поле). _origin — центр контура в локальных координатах мира.
var _origin := Vector2.ZERO
var _roads: Array[PackedVector2Array] = []
var _main_street := PackedVector2Array()
var _buildings: Array[Dictionary] = []
var _raw_buildings: Array[Dictionary] = []
var _garden_spots: Array[Vector2] = []
var _village := PackedVector2Array()
var _tree_points: Array[Vector2] = []
var _colliders: Node3D
var _wood_mat: StandardMaterial3D
var _stone_mat: StandardMaterial3D
var _metal_mat: StandardMaterial3D
var _leaf_mats: Array[StandardMaterial3D] = []
var _trunk_mat: StandardMaterial3D
var _bark_mats: Array[StandardMaterial3D] = []
var _fence_mesh: ArrayMesh
var _fence_st: SurfaceTool

func build(world_node: Node3D) -> void:
    world = world_node
    _rng.seed = 20261128
    _make_materials()
    _gather()
    _colliders = Node3D.new()
    _colliders.name = "DetailColliders"
    add_child(_colliders)
    _build_ground_collider()
    _build_trees()
    _build_bushes()
    _build_fences()
    _build_entrances()
    _build_lamps()
    _build_mailboxes()
    _build_benches()
    _build_well()
    _build_playground()
    _build_woodpiles()
    _build_gardens()
    _build_sheds()
    _build_flowerbeds()
    _build_grass()
    _build_cars()
    _build_signs()
    _build_easter_table()
    print("Detail: детализация готова | деревьев %d" % _tree_points.size())

func _make_materials() -> void:
    _wood_mat = StandardMaterial3D.new()
    _wood_mat.vertex_color_use_as_albedo = true
    _wood_mat.roughness = 0.95
    _wood_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

    _stone_mat = StandardMaterial3D.new()
    _stone_mat.albedo_color = Color("#9b9587")
    _stone_mat.roughness = 1.0

    _metal_mat = StandardMaterial3D.new()
    _metal_mat.albedo_color = Color("#4c5257")
    _metal_mat.metallic = 0.6
    _metal_mat.roughness = 0.5

    _trunk_mat = StandardMaterial3D.new()
    _trunk_mat.albedo_color = Color("#6b4f35")
    _trunk_mat.roughness = 1.0

    var leaf_colors := [Color("#4a7a3f"), Color("#3f6b3a"), Color("#5b8a4a")]
    for c in leaf_colors:
        var m := StandardMaterial3D.new()
        m.albedo_color = c
        m.roughness = 1.0
        _leaf_mats.append(m)
    var bark_colors := [Color("#6b4f35"), Color("#5a4632"), Color("#d8d2c4")]
    for bc in bark_colors:
        var bm := StandardMaterial3D.new()
        bm.albedo_color = bc
        bm.roughness = 1.0
        _bark_mats.append(bm)

func _gather() -> void:
    _village = world._village_poly
    # Начало «координат посёлка» — центр старой рамки: в них заданы зашитые
    # точки деталей (стол, колодец, клумбы) и точки спавна игры.
    _origin = WorldConfig.project(WorldConfig.VILLAGE_ORIGIN_LAT, WorldConfig.VILLAGE_ORIGIN_LON)
    for key in world.chunks:
        var chunk: Dictionary = world.chunks[key]
        for b in chunk.buildings:
            var rect := _poly_rect(b.poly)
            var center: Vector2 = b.centroid - _origin
            if center.distance_to(Vector2.ZERO) > 360.0:
                continue
            _buildings.append({"rect": Rect2(rect.position - _origin, rect.size), "center": center, "height": b.height, "id": b.id})
    for id in world.reader.ways:
        var tags: Dictionary = world.reader.way_tags(id)
        if tags.has("building") or tags.has("building:part"):
            var bpoly: PackedVector2Array = world.reader.way_local(id)
            if bpoly.size() >= 4:
                var bcenter := Vector2.ZERO
                for bp in bpoly:
                    bcenter += bp
                bcenter /= float(bpoly.size())
                bcenter -= _origin
                if bcenter.distance_to(Vector2.ZERO) < 420.0:
                    _raw_buildings.append({"poly": _shift_poly(bpoly), "tags": tags, "center": bcenter})
    for id in world.reader.relations:
        var rtags: Dictionary = world.reader.relation_tags(id)
        if not rtags.has("building"):
            continue
        var rp: Dictionary = world.reader.relation_polygons_local(id)
        for outer in rp["outer"]:
            var opoly: PackedVector2Array = outer
            if opoly.size() < 4:
                continue
            var ocenter := Vector2.ZERO
            for op in opoly:
                ocenter += op
            ocenter /= float(opoly.size())
            ocenter -= _origin
            if ocenter.distance_to(Vector2.ZERO) < 420.0:
                _raw_buildings.append({"poly": _shift_poly(opoly), "tags": rtags, "center": ocenter})
    for id in world.reader.ways:
        var tags: Dictionary = world.reader.way_tags(id)
        if not tags.has("highway"):
            continue
        var pts: PackedVector2Array = _shift_poly(world.reader.way_local(id))
        if pts.size() < 2:
            continue
        var near := false
        for p in pts:
            if p.distance_to(Vector2.ZERO) < 430.0:
                near = true
                break
        if not near:
            continue
        _roads.append(pts)
        if id == 108120483:
            _main_street = pts
    print("Detail: полных зданий %d, дорог %d" % [_raw_buildings.size(), _roads.size()])

## Центр полигона (среднее по вершинам) — начало координат детализации.
func _poly_center(poly: PackedVector2Array) -> Vector2:
    if poly.is_empty():
        return Vector2.ZERO
    var c := Vector2.ZERO
    for p in poly:
        c += p
    return c / float(poly.size())

## Перевод мировых локальных координат в «координаты посёлка».
func _shift_poly(poly: PackedVector2Array) -> PackedVector2Array:
    var out := PackedVector2Array()
    for p in poly:
        out.append(p - _origin)
    return out

func _poly_rect(poly: PackedVector2Array) -> Rect2:
    var mn := poly[0]
    var mx := poly[0]
    for p in poly:
        mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
        mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
    return Rect2(mn, mx - mn)

func _v3(p: Vector2, y: float = 0.0) -> Vector3:
    var q := p + _origin
    return Vector3(q.x, y, -q.y)

func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
    var ab := b - a
    var len2 := ab.length_squared()
    if len2 < 0.0001:
        return p.distance_to(a)
    var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
    return p.distance_to(a + ab * t)

func _near_road(p: Vector2, radius: float) -> bool:
    for poly in _roads:
        for i in range(poly.size() - 1):
            if _dist_seg(p, poly[i], poly[i + 1]) < radius:
                return true
    return false

func _inside_building(p: Vector2, margin: float) -> bool:
    for b in _buildings:
        var r: Rect2 = b.rect
        if r.grow(margin).has_point(p):
            return true
    return false

func _inside_other_building(p: Vector2, margin: float, self_center: Vector2) -> bool:
    for b in _buildings:
        var bc: Vector2 = b.center
        if bc.distance_to(self_center) < 1.0:
            continue
        var r: Rect2 = b.rect
        if r.grow(margin).has_point(p):
            return true
    return false

func _inside_water(p: Vector2) -> bool:
    var q := p + _origin
    for key in world.chunks:
        var chunk: Dictionary = world.chunks[key]
        for w in chunk.water:
            var outer: PackedVector2Array = w.get("outer", PackedVector2Array())
            if outer.size() >= 3 and Geometry2D.is_point_in_polygon(q, outer):
                return true
    return false

func _in_bounds(p: Vector2) -> bool:
    if absf(p.x) >= 318.0 or absf(p.y) >= 218.0:
        return false
    # Детали не выходят за рамку мира (границы Яндекса).
    var q := p + _origin
    return absf(q.x) <= WorldConfig.extent_m.x * 0.5 - 2.0 and absf(q.y) <= WorldConfig.extent_m.y * 0.5 - 2.0

func _can_place_tree(p: Vector2) -> bool:
    if not _in_bounds(p):
        return false
    if _near_road(p, 4.2):
        return false
    if _inside_building(p, 3.0):
        return false
    if _inside_water(p):
        return false
    for tp in _tree_points:
        if tp.distance_to(p) < 4.0:
            return false
    return true

func _build_ground_collider() -> void:
    var body := StaticBody3D.new()
    body.name = "GroundCollider"
    body.collision_layer = 1
    body.collision_mask = 0
    var shape := BoxShape3D.new()
    shape.size = Vector3(WorldConfig.extent_m.x, 1.0, WorldConfig.extent_m.y)
    var col := CollisionShape3D.new()
    col.shape = shape
    body.add_child(col)
    body.position = Vector3(0, -0.5, 0)
    add_child(body)

func _add_static_box(center: Vector3, size: Vector3, rot_y: float = 0.0) -> void:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    var shape := BoxShape3D.new()
    shape.size = size
    var col := CollisionShape3D.new()
    col.shape = shape
    body.add_child(col)
    body.position = center
    body.rotation.y = rot_y
    _colliders.add_child(body)

func _add_static_cylinder(center: Vector3, radius: float, height: float) -> void:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    var shape := CylinderShape3D.new()
    shape.radius = radius
    shape.height = height
    var col := CollisionShape3D.new()
    col.shape = shape
    body.add_child(col)
    body.position = center
    _colliders.add_child(body)

# ---------------------------------------------------------------- деревья

func _build_trees() -> void:
    # Вдоль дорог.
    for poly in _roads:
        for i in range(poly.size() - 1):
            var a := poly[i]
            var b := poly[i + 1]
            var seg := a.distance_to(b)
            var steps := maxi(1, int(seg / 10.0))
            for s in range(steps):
                if _rng.randf() < 0.18:
                    continue
                var t := (float(s) + 0.5) / float(steps)
                var p := a.lerp(b, t)
                var dir := (b - a).normalized()
                var n := Vector2(-dir.y, dir.x)
                for side_v in [-1.0, 1.0]:
                    if _rng.randf() < 0.18:
                        continue
                    var side := float(side_v)
                    var tp: Vector2 = p + n * side * _rng.randf_range(4.5, 8.0)
                    if _can_place_tree(tp):
                        _add_tree(tp)
    # Свободные места в посёлке и по краю.
    for i in range(420):
        var p := Vector2(_rng.randf_range(-320, 320), _rng.randf_range(-220, 220))
        if _can_place_tree(p):
            _add_tree(p)
    # Дополнительные деревья ближе к домам, чтобы посёлок утопал в зелени.
    for i in range(200):
        var p := Vector2(_rng.randf_range(-270, 270), _rng.randf_range(-190, 190))
        if _can_place_tree(p) and not _near_tree(p, 4.5):
            _add_tree(p)
    print("Detail: деревьев %d" % _tree_points.size())

func _near_tree(p: Vector2, radius: float) -> bool:
    for t in _tree_points:
        if p.distance_to(t) < radius:
            return true
    return false

func _add_tree(p: Vector2) -> void:
    _tree_points.append(p)
    var node := Node3D.new()
    node.position = _v3(p)
    node.rotation.y = _rng.randf_range(0.0, TAU)
    add_child(node)
    var variant := _rng.randi() % 3
    var scale := _rng.randf_range(0.75, 1.35)
    node.scale = Vector3(scale, scale * _rng.randf_range(0.9, 1.2), scale)
    var trunk := MeshInstance3D.new()
    var tm := CylinderMesh.new()
    tm.top_radius = 0.14
    tm.bottom_radius = 0.22
    tm.height = 2.4
    tm.radial_segments = 6
    trunk.mesh = tm
    trunk.material_override = _bark_mats[variant]
    trunk.position.y = 1.2
    node.add_child(trunk)
    var leaf: StandardMaterial3D = _leaf_mats[variant]
    if variant == 0:
        _crown(node, Vector3(0, 2.9, 0), 1.35, leaf)
        _crown(node, Vector3(0.55, 3.7, 0.2), 0.95, leaf)
        _crown(node, Vector3(-0.5, 3.9, -0.3), 0.85, leaf)
    elif variant == 1:
        var cone := MeshInstance3D.new()
        var cm := CylinderMesh.new()
        cm.top_radius = 0.0
        cm.bottom_radius = 1.35
        cm.height = 2.8
        cm.radial_segments = 7
        cone.mesh = cm
        cone.material_override = leaf
        cone.position.y = 3.2
        node.add_child(cone)
        var cone2 := MeshInstance3D.new()
        var cm2 := CylinderMesh.new()
        cm2.top_radius = 0.0
        cm2.bottom_radius = 0.95
        cm2.height = 2.2
        cm2.radial_segments = 7
        cone2.mesh = cm2
        cone2.material_override = leaf
        cone2.position.y = 4.4
        node.add_child(cone2)
    else:
        _crown(node, Vector3(0, 2.8, 0), 1.05, leaf)
        _crown(node, Vector3(0.35, 3.5, 0.1), 0.75, leaf)
    if p.distance_to(Vector2.ZERO) < 285.0:
        _add_static_cylinder(_v3(p, 1.3), 0.32, 2.6)

func _crown(parent: Node3D, pos: Vector3, radius: float, mat: StandardMaterial3D) -> void:
    var mi := MeshInstance3D.new()
    var sm := SphereMesh.new()
    sm.radius = radius
    sm.height = radius * 1.7
    sm.radial_segments = 8
    sm.rings = 5
    mi.mesh = sm
    mi.material_override = mat
    mi.position = pos
    parent.add_child(mi)

# ---------------------------------------------------------------- заборы

func _build_fences() -> void:
    _fence_st = SurfaceTool.new()
    _fence_st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for b in _buildings:
        var rect: Rect2 = b.rect
        if rect.size.x > 24.0 or rect.size.y > 24.0:
            continue
        if rect.size.x < 3.0 or rect.size.y < 3.0:
            continue
        var fr := rect.grow(5.5)
        if fr.position.x < -305.0 or fr.position.y < -205.0 or fr.end.x > 305.0 or fr.end.y > 205.0:
            continue
        var sides := [
            [Vector2(fr.position.x, fr.position.y), Vector2(fr.end.x, fr.position.y)],
            [Vector2(fr.end.x, fr.position.y), Vector2(fr.end.x, fr.end.y)],
            [Vector2(fr.end.x, fr.end.y), Vector2(fr.position.x, fr.end.y)],
            [Vector2(fr.position.x, fr.end.y), Vector2(fr.position.x, fr.position.y)],
        ]
        var gate_side := _nearest_road_side(sides)
        for i in range(4):
            var a: Vector2 = sides[i][0]
            var c: Vector2 = sides[i][1]
            var mid := (a + c) * 0.5
            if _near_road(mid, 2.6):
                continue
            if _fence_overlaps_building(a, c, b):
                continue
            var gate := -1.0
            if i == gate_side:
                gate = mid.distance_to(a)
            _add_fence_line(a, c, gate)
    var mesh := _fence_st.commit()
    if mesh.get_surface_count() > 0:
        var mi := MeshInstance3D.new()
        mi.name = "Fences"
        mi.mesh = mesh
        mi.material_override = _wood_mat
        add_child(mi)

func _nearest_road_side(sides: Array) -> int:
    var best := 0
    var best_d := INF
    for i in range(4):
        var mid: Vector2 = (sides[i][0] + sides[i][1]) * 0.5
        var d := _road_distance(mid)
        if d < best_d:
            best_d = d
            best = i
    return best

func _road_distance(p: Vector2) -> float:
    var best := INF
    for poly in _roads:
        for i in range(poly.size() - 1):
            best = minf(best, _dist_seg(p, poly[i], poly[i + 1]))
    return best

func _fence_overlaps_building(a: Vector2, b: Vector2, own: Dictionary) -> bool:
    var mid := (a + b) * 0.5
    for other in _buildings:
        if other == own:
            continue
        var r: Rect2 = other.rect
        if r.grow(1.0).has_point(mid):
            return true
        if r.grow(1.0).has_point(a) or r.grow(1.0).has_point(b):
            return true
    return false

func _add_fence_line(a: Vector2, b: Vector2, gate_at: float) -> void:
    var length := a.distance_to(b)
    var dir := (b - a).normalized()
    var angle := atan2(-dir.y, dir.x)
    var wood := Color("#7b5a3a")
    var wood2 := Color("#6a4c30")
    var post_count := maxi(2, int(length / 2.0))
    for i in range(post_count + 1):
        var t := float(i) / float(post_count)
        var p := a + (b - a) * t
        if gate_at >= 0.0 and absf(t * length - gate_at) < 1.3:
            continue
        var center := _v3(p, 0.58)
        var basis := Basis(Vector3.UP, angle)
        _st_box(_fence_st, center, Vector3(0.09, 1.16, 0.09), basis, wood2)
    # Перекладины, при воротах — две части.
    if gate_at >= 0.0:
        var g0 := maxf(0.0, gate_at - 1.2)
        var g1 := minf(length, gate_at + 1.2)
        _fence_rails(a, dir, angle, 0.0, g0, wood)
        _fence_rails(a, dir, angle, g1, length, wood)
        _add_fence_collision(a, dir, angle, 0.0, g0)
        _add_fence_collision(a, dir, angle, g1, length)
    else:
        _fence_rails(a, dir, angle, 0.0, length, wood)
        _add_fence_collision(a, dir, angle, 0.0, length)

func _fence_rails(a: Vector2, dir: Vector2, angle: float, t0: float, t1: float, color: Color) -> void:
    var length := t1 - t0
    if length < 0.3:
        return
    var mid := a + dir * (t0 + length * 0.5)
    var basis := Basis(Vector3.UP, angle)
    for y in [0.42, 0.95]:
        _st_box(_fence_st, _v3(mid, y), Vector3(length, 0.07, 0.05), basis, color)

func _add_fence_collision(a: Vector2, dir: Vector2, angle: float, t0: float, t1: float) -> void:
    var length := t1 - t0
    if length < 0.4:
        return
    var mid := a + dir * (t0 + length * 0.5)
    _add_static_box(_v3(mid, 0.6), Vector3(length, 1.2, 0.12), angle)

func _st_box(st: SurfaceTool, center: Vector3, size: Vector3, basis: Basis, color: Color) -> void:
    var h := size * 0.5
    var pts := [
        center + basis * Vector3(-h.x, -h.y, -h.z),
        center + basis * Vector3(h.x, -h.y, -h.z),
        center + basis * Vector3(h.x, h.y, -h.z),
        center + basis * Vector3(-h.x, h.y, -h.z),
        center + basis * Vector3(-h.x, -h.y, h.z),
        center + basis * Vector3(h.x, -h.y, h.z),
        center + basis * Vector3(h.x, h.y, h.z),
        center + basis * Vector3(-h.x, h.y, h.z),
    ]
    var faces := [
        [0, 1, 2, 3, Vector3(0, 0, -1)],
        [5, 4, 7, 6, Vector3(0, 0, 1)],
        [4, 0, 3, 7, Vector3(-1, 0, 0)],
        [1, 5, 6, 2, Vector3(1, 0, 0)],
        [3, 2, 6, 7, Vector3(0, 1, 0)],
        [4, 5, 1, 0, Vector3(0, -1, 0)],
    ]
    for f in faces:
        var n: Vector3 = basis * (f[4] as Vector3)
        var p0: Vector3 = pts[f[0]]
        var p1: Vector3 = pts[f[1]]
        var p2: Vector3 = pts[f[2]]
        var p3: Vector3 = pts[f[3]]
        _st_vertex(st, p0, n, color)
        _st_vertex(st, p1, n, color)
        _st_vertex(st, p2, n, color)
        _st_vertex(st, p0, n, color)
        _st_vertex(st, p2, n, color)
        _st_vertex(st, p3, n, color)

func _st_vertex(st: SurfaceTool, p: Vector3, n: Vector3, c: Color) -> void:
    st.set_color(c)
    st.set_normal(n)
    st.add_vertex(p)

# ---------------------------------------------------------------- кусты

func _build_bushes() -> void:
    var bush_mesh := SphereMesh.new()
    bush_mesh.radius = 0.55
    bush_mesh.height = 0.9
    bush_mesh.radial_segments = 8
    bush_mesh.rings = 4
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.roughness = 1.0
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_colors = true
    mm.mesh = bush_mesh
    var placed := 0
    var target := 90
    mm.instance_count = target
    var tries := 0
    while placed < target and tries < 900:
        tries += 1
        var poly: PackedVector2Array = _roads[_rng.randi() % _roads.size()]
        if poly.size() < 2:
            continue
        var i := _rng.randi() % (poly.size() - 1)
        var a := poly[i]
        var b := poly[i + 1]
        if a.distance_to(b) < 3.0:
            continue
        var t := _rng.randf()
        var p := a.lerp(b, t)
        var dir := (b - a).normalized()
        var n := Vector2(-dir.y, dir.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
        p += n * _rng.randf_range(7.0, 10.0)
        if not _in_bounds(p) or _inside_building(p, 1.2) or _inside_water(p) or _near_road(p, 5.0):
            continue
        var s := _rng.randf_range(0.7, 1.35)
        var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * _rng.randf_range(0.7, 1.1), s))
        mm.set_instance_transform(placed, Transform3D(basis, _v3(p, 0.35)))
        mm.set_instance_color(placed, Color("#4f7a3c").lerp(Color("#6f9a4e"), _rng.randf()))
        placed += 1
    mm.instance_count = placed
    var mmi := MultiMeshInstance3D.new()
    mmi.multimesh = mm
    mmi.material_override = mat
    mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mmi)
    print("Detail: кустов %d" % placed)

# ---------------------------------------------------------------- подъезды

func _ccw_poly(poly: PackedVector2Array) -> PackedVector2Array:
    var pts := PackedVector2Array(poly)
    if pts.size() > 1 and pts[0].is_equal_approx(pts[pts.size() - 1]):
        pts.remove_at(pts.size() - 1)
    var area := 0.0
    for i in range(pts.size()):
        var a := pts[i]
        var b := pts[(i + 1) % pts.size()]
        area += a.x * b.y - b.x * a.y
    if area < 0.0:
        pts.reverse()
    return pts

func _dist_to_roads(p: Vector2) -> float:
    var best := 1.0e9
    for poly in _roads:
        for i in range(poly.size() - 1):
            best = minf(best, _dist_seg(p, poly[i], poly[i + 1]))
    return best

func _build_entrances() -> void:
    var frame_st := SurfaceTool.new()
    var door_st := SurfaceTool.new()
    var canopy_st := SurfaceTool.new()
    var step_st := SurfaceTool.new()
    var plate_st := SurfaceTool.new()
    for st in [frame_st, door_st, canopy_st, step_st, plate_st]:
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var frame_col := Color("#e4ddcd")
    var door_col := Color("#5a4030")
    var canopy_col := Color("#5d6f52")
    var step_col := Color("#8d8678")
    var plate_col := Color("#f4f0e4")
    var door_count := 0
    var label_count := 0
    for b in _raw_buildings:
        var tags: Dictionary = b.tags
        if not tags.has("building"):
            continue
        var poly := _ccw_poly(b.poly)
        if poly.size() < 3:
            continue
        var best_score := 1.0e9
        var best_a := Vector2.ZERO
        var best_b := Vector2.ZERO
        var best_dir := Vector2.RIGHT
        var best_n := Vector2.DOWN
        for i in range(poly.size()):
            var a := poly[i]
            var c := poly[(i + 1) % poly.size()]
            var length := a.distance_to(c)
            if length < 7.0:
                continue
            var dir := (c - a).normalized()
            var n := Vector2(dir.y, -dir.x)
            var mid := (a + c) * 0.5 + n * 4.0
            var score := _dist_to_roads(mid)
            if score < best_score:
                best_score = score
                best_a = a
                best_b = c
                best_dir = dir
                best_n = n
        if best_score > 35.0:
            continue
        var length := best_a.distance_to(best_b)
        var positions: Array[float] = [0.5]
        if length > 14.0:
            positions = [0.3, 0.7]
        if length > 30.0:
            positions = [0.22, 0.5, 0.78]
        if length > 55.0:
            positions = [0.15, 0.38, 0.62, 0.85]
        var number := str(tags.get("addr:housenumber", ""))
        var label_placed := false
        for t in positions:
            var p := best_a.lerp(best_b, t)
            var probe := p + best_n * 2.5
            if _inside_other_building(probe, 0.3, b.center) or _inside_water(probe):
                continue
            if not _in_bounds(p):
                continue
            var ang := atan2(best_dir.y, best_dir.x)
            var basis := Basis(Vector3.UP, ang)
            var origin := _v3(p)
            var xf := Transform3D(basis, origin)
            # Козырёк, стойки и ступень.
            _st_box(canopy_st, xf * Vector3(0, 2.55, 0.62), Vector3(2.5, 0.14, 1.25), xf.basis, canopy_col)
            _st_box(canopy_st, xf * Vector3(-1.1, 1.28, 1.05), Vector3(0.09, 2.55, 0.09), xf.basis, Color("#6a4c30"))
            _st_box(canopy_st, xf * Vector3(1.1, 1.28, 1.05), Vector3(0.09, 2.55, 0.09), xf.basis, Color("#6a4c30"))
            _st_box(step_st, xf * Vector3(0, 0.07, 0.62), Vector3(2.5, 0.14, 1.05), xf.basis, step_col)
            # Рама остаётся общей сеткой, створка — отдельный узел: её открывает E.
            _st_box(frame_st, xf * Vector3(0, 1.25, 0.06), Vector3(1.95, 2.5, 0.12), xf.basis, frame_col)
            _spawn_door(xf)
            # Табличка с номером дома — на среднем подъезде.
            if number != "" and not label_placed:
                label_placed = true
                _st_box(plate_st, xf * Vector3(0, 3.0, 0.08), Vector3(0.95, 0.62, 0.06), xf.basis, plate_col)
                var label := Label3D.new()
                label.text = number
                label.font_size = 64
                label.pixel_size = 0.006
                label.outline_size = 16
                label.modulate = Color("#2b2b2b")
                label.outline_modulate = Color("#f4f0e4")
                label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
                label.no_depth_test = false
                label.position = origin + basis * Vector3(0, 3.0, 0.2)
                add_child(label)
                label_count += 1
            door_count += 1
    var mats := [
        [frame_st, Color("#e4ddcd"), "EntranceFrames"],
        [door_st, door_col, "EntranceDoors"],
        [canopy_st, canopy_col, "EntranceCanopies"],
        [step_st, step_col, "EntranceSteps"],
        [plate_st, plate_col, "EntrancePlates"],
    ]
    for entry in mats:
        var st: SurfaceTool = entry[0]
        var col: Color = entry[1]
        var mesh := st.commit()
        if mesh.get_surface_count() == 0:
            continue
        var mat := StandardMaterial3D.new()
        mat.albedo_color = col
        mat.roughness = 0.9
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        var mi := MeshInstance3D.new()
        mi.mesh = mesh
        mi.material_override = mat
        mi.name = str(entry[2])
        add_child(mi)
    print("Detail: подъездов %d, номеров %d" % [door_count, label_count])

func _spawn_door(xf: Transform3D) -> void:
    var root := Node3D.new()
    root.name = "Door"
    root.transform = xf
    add_child(root)
    var hinge := Node3D.new()
    hinge.name = "Hinge"
    hinge.position = Vector3(-0.75, 0.0, 0.12)
    root.add_child(hinge)
    var leaf := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(1.5, 2.2, 0.10)
    leaf.mesh = box
    leaf.position = Vector3(0.75, 1.1, 0.0)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("#5a4030")
    mat.roughness = 0.9
    leaf.material_override = mat
    hinge.add_child(leaf)
    var knob := MeshInstance3D.new()
    var knob_box := BoxMesh.new()
    knob_box.size = Vector3(0.06, 0.06, 0.05)
    knob.mesh = knob_box
    knob.position = Vector3(1.27, 1.05, 0.07)
    var knob_mat := StandardMaterial3D.new()
    knob_mat.albedo_color = Color("#c9b26a")
    knob_mat.metallic = 0.4
    knob_mat.roughness = 0.35
    knob.material_override = knob_mat
    hinge.add_child(knob)
    var body := AnimatableBody3D.new()
    body.collision_layer = 2
    body.collision_mask = 0
    body.position = Vector3(0.75, 1.1, 0.0)
    var shape := CollisionShape3D.new()
    var sh := BoxShape3D.new()
    sh.size = Vector3(1.5, 2.2, 0.12)
    shape.shape = sh
    body.add_child(shape)
    hinge.add_child(body)
    hinge.set_meta("interact_kind", "door")
    hinge.set_meta("door_open", false)

# ---------------------------------------------------------------- огороды и сараи

func _build_gardens() -> void:
    var soil_mat := StandardMaterial3D.new()
    soil_mat.albedo_color = Color("#4a3626")
    soil_mat.roughness = 1.0
    var plant_mat := StandardMaterial3D.new()
    plant_mat.vertex_color_use_as_albedo = true
    plant_mat.roughness = 1.0
    var plant_mesh := SphereMesh.new()
    plant_mesh.radius = 0.22
    plant_mesh.height = 0.32
    plant_mesh.radial_segments = 6
    plant_mesh.rings = 3
    var plants := MultiMesh.new()
    plants.transform_format = MultiMesh.TRANSFORM_3D
    plants.use_colors = true
    plants.mesh = plant_mesh
    plants.instance_count = 16 * 4 * 7
    var plant_i := 0
    var tries := 0
    _garden_spots.clear()
    while _garden_spots.size() < 16 and tries < 700:
        tries += 1
        var p := Vector2(_rng.randf_range(-270, 270), _rng.randf_range(-185, 185))
        if not _in_bounds(p) or _near_road(p, 4.0) or _inside_building(p, 3.0) or _inside_water(p):
            continue
        var ok := true
        for s in _garden_spots:
            if p.distance_to(s) < 14.0:
                ok = false
                break
        if not ok:
            continue
        _garden_spots.append(p)
        var soil := MeshInstance3D.new()
        var sm := BoxMesh.new()
        sm.size = Vector3(4.2, 0.1, 3.2)
        soil.mesh = sm
        soil.material_override = soil_mat
        soil.position = _v3(p, 0.05)
        soil.rotation.y = _rng.randf_range(-0.2, 0.2)
        add_child(soil)
        for row in range(4):
            for k in range(7):
                var x := -1.65 + float(k) * 0.55
                var z := -1.05 + float(row) * 0.7
                var s := _rng.randf_range(0.75, 1.25)
                var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
                plants.set_instance_transform(plant_i, Transform3D(basis, Vector3(p.x + x, 0.28, -p.y + z)))
                plants.set_instance_color(plant_i, Color("#4f7a3a").lerp(Color("#7aa35a"), _rng.randf()))
                plant_i += 1
    plants.instance_count = plant_i
    var pmi := MultiMeshInstance3D.new()
    pmi.multimesh = plants
    pmi.material_override = plant_mat
    pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(pmi)
    print("Detail: огородов %d" % _garden_spots.size())

func _build_sheds() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var shed_count := 0
    for g in _garden_spots:
        if _rng.randf() < 0.3:
            continue
        var ang := _rng.randf_range(0.0, TAU)
        var p := g + Vector2(cos(ang), sin(ang)) * _rng.randf_range(5.0, 7.0)
        if not _in_bounds(p) or _near_road(p, 2.5) or _inside_building(p, 2.0) or _inside_water(p):
            continue
        var basis := Basis(Vector3.UP, ang + 0.3)
        var xf := Transform3D(basis, _v3(p))
        _st_box(st, xf * Vector3(0, 1.05, 0), Vector3(2.8, 2.1, 2.2), basis, Color("#7a5a3c"))
        var roof_basis := basis * Basis(Vector3.RIGHT, deg_to_rad(22.0))
        _st_box(st, _v3(p) + basis * Vector3(0, 2.3, -0.55), Vector3(3.2, 0.12, 1.35), roof_basis, Color("#6a4c30"))
        var roof_basis2 := basis * Basis(Vector3.RIGHT, deg_to_rad(-22.0))
        _st_box(st, _v3(p) + basis * Vector3(0, 2.3, 0.55), Vector3(3.2, 0.12, 1.35), roof_basis2, Color("#6a4c30"))
        _st_box(st, xf * Vector3(0, 0.95, 1.13), Vector3(0.95, 1.85, 0.08), basis, Color("#4a3626"))
        _st_box(st, xf * Vector3(0.8, 1.55, 1.14), Vector3(0.5, 0.45, 0.06), basis, Color("#9fc0d0"))
        _add_static_box(_v3(p, 1.05), Vector3(2.8, 2.1, 2.2), ang + 0.3)
        shed_count += 1
    var mesh := st.commit()
    if mesh.get_surface_count() > 0:
        var mat := StandardMaterial3D.new()
        mat.vertex_color_use_as_albedo = true
        mat.roughness = 0.95
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        var mi := MeshInstance3D.new()
        mi.mesh = mesh
        mi.material_override = mat
        mi.name = "Sheds"
        add_child(mi)
    print("Detail: сараев %d" % shed_count)

# ---------------------------------------------------------------- фонари

func _build_lamps() -> void:
    if _main_street.size() < 2:
        return
    var total := 0.0
    var next := 16.0
    var side := 1.0
    for i in range(_main_street.size() - 1):
        var a := _main_street[i]
        var b := _main_street[i + 1]
        var seg := a.distance_to(b)
        if seg < 0.01:
            continue
        var dir := (b - a).normalized()
        while next <= total + seg:
            var t := next - total
            var p := a + dir * t
            var n := Vector2(-dir.y, dir.x) * side
            _add_lamp(p + n * 2.4, atan2(-dir.y, dir.x))
            side = -side
            next += 38.0
        total += seg

func _add_lamp(p: Vector2, angle: float) -> void:
    var node := Node3D.new()
    node.position = _v3(p)
    node.rotation.y = angle
    add_child(node)
    var pole := MeshInstance3D.new()
    var pm := CylinderMesh.new()
    pm.top_radius = 0.055
    pm.bottom_radius = 0.08
    pm.height = 4.4
    pm.radial_segments = 8
    pole.mesh = pm
    pole.material_override = _metal_mat
    pole.position.y = 2.2
    node.add_child(pole)
    var arm := MeshInstance3D.new()
    var am := CylinderMesh.new()
    am.top_radius = 0.045
    am.bottom_radius = 0.045
    am.height = 0.8
    am.radial_segments = 6
    arm.mesh = am
    arm.material_override = _metal_mat
    arm.position = Vector3(0.4, 4.35, 0)
    arm.rotation_degrees.z = 90
    node.add_child(arm)
    var head := MeshInstance3D.new()
    var hm := SphereMesh.new()
    hm.radius = 0.17
    hm.height = 0.26
    head.mesh = hm
    var hmat := StandardMaterial3D.new()
    hmat.albedo_color = Color("#fff3c4")
    hmat.emission_enabled = true
    hmat.emission = Color("#ffe9a8")
    hmat.emission_energy_multiplier = 1.6
    head.material_override = hmat
    head.position = Vector3(0.8, 4.28, 0)
    node.add_child(head)
    _add_static_cylinder(_v3(p, 2.2), 0.12, 4.4)

# ---------------------------------------------------------------- скамейки

func _build_benches() -> void:
    if _main_street.size() < 2:
        return
    var total := 0.0
    var next := 10.0
    var side := 1.0
    var placed := 0
    for i in range(_main_street.size() - 1):
        var a := _main_street[i]
        var b := _main_street[i + 1]
        var seg := a.distance_to(b)
        if seg < 0.01:
            continue
        var dir := (b - a).normalized()
        while next <= total + seg and placed < 9:
            var t := next - total
            var p := a + dir * t
            var n := Vector2(-dir.y, dir.x) * side
            var bp := p + n * 3.6
            if _inside_building(bp, 2.0):
                bp = p - n * 3.6
            if not _inside_building(bp, 2.0):
                _add_bench(bp, atan2(-dir.y, dir.x))
                _add_trash_bin(bp + dir * 1.35)
                placed += 1
            side = -side
            next += 22.0
        total += seg

func _add_trash_bin(p: Vector2) -> void:
    var body := MeshInstance3D.new()
    var cm := CylinderMesh.new()
    cm.top_radius = 0.24
    cm.bottom_radius = 0.2
    cm.height = 0.72
    cm.radial_segments = 10
    body.mesh = cm
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("#3d5a43")
    mat.roughness = 0.85
    body.material_override = mat
    body.position = _v3(p, 0.36)
    add_child(body)
    var lid := MeshInstance3D.new()
    var lm := CylinderMesh.new()
    lm.top_radius = 0.26
    lm.bottom_radius = 0.26
    lm.height = 0.06
    lm.radial_segments = 10
    lid.mesh = lm
    lid.material_override = mat
    lid.position = _v3(p, 0.75)
    add_child(lid)

func _build_mailboxes() -> void:
    if _main_street.size() < 2:
        return
    var total := 0.0
    var next := 18.0
    var side := -1.0
    var placed := 0
    for i in range(_main_street.size() - 1):
        var a := _main_street[i]
        var b := _main_street[i + 1]
        var seg := a.distance_to(b)
        if seg < 0.01:
            continue
        var dir := (b - a).normalized()
        while next <= total + seg and placed < 10:
            var t := next - total
            var p := a + dir * t
            var n := Vector2(-dir.y, dir.x) * side
            var mp := p + n * 2.9
            if not _inside_building(mp, 1.2):
                _add_mailbox(mp, atan2(-dir.y, dir.x))
                placed += 1
            side = -side
            next += 34.0
        total += seg

func _add_mailbox(p: Vector2, angle: float) -> void:
    var node := Node3D.new()
    node.position = _v3(p)
    node.rotation.y = angle
    add_child(node)
    var metal := StandardMaterial3D.new()
    metal.albedo_color = Color("#3a4046")
    metal.metallic = 0.5
    metal.roughness = 0.5
    var post := MeshInstance3D.new()
    var pm := CylinderMesh.new()
    pm.top_radius = 0.035
    pm.bottom_radius = 0.045
    pm.height = 1.1
    pm.radial_segments = 6
    post.mesh = pm
    post.material_override = metal
    post.position.y = 0.55
    node.add_child(post)
    var box := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(0.36, 0.42, 0.28)
    box.mesh = bm
    var blue := StandardMaterial3D.new()
    blue.albedo_color = Color("#2f5f9a")
    blue.roughness = 0.55
    box.material_override = blue
    box.position.y = 1.3
    node.add_child(box)
    var slot := MeshInstance3D.new()
    var sm := BoxMesh.new()
    sm.size = Vector3(0.24, 0.05, 0.02)
    slot.mesh = sm
    var white := StandardMaterial3D.new()
    white.albedo_color = Color("#e8e4d8")
    slot.material_override = white
    slot.position = Vector3(0, 1.36, 0.15)
    node.add_child(slot)

func _add_bench(p: Vector2, angle: float) -> void:
    var node := Node3D.new()
    node.position = _v3(p)
    node.rotation.y = angle
    add_child(node)
    var wood := StandardMaterial3D.new()
    wood.albedo_color = Color("#8a6238")
    wood.roughness = 0.9
    var dark := StandardMaterial3D.new()
    dark.albedo_color = Color("#3a3f42")
    dark.metallic = 0.4
    dark.roughness = 0.6
    for sx in [-0.72, 0.72]:
        var leg := MeshInstance3D.new()
        var lm := BoxMesh.new()
        lm.size = Vector3(0.08, 0.45, 0.45)
        leg.mesh = lm
        leg.material_override = dark
        leg.position = Vector3(sx, 0.225, 0)
        node.add_child(leg)
    var seat := MeshInstance3D.new()
    var sm := BoxMesh.new()
    sm.size = Vector3(1.9, 0.08, 0.48)
    seat.mesh = sm
    seat.material_override = wood
    seat.position = Vector3(0, 0.47, 0)
    node.add_child(seat)
    var back := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(1.9, 0.5, 0.07)
    back.mesh = bm
    back.material_override = wood
    back.position = Vector3(0, 0.78, 0.24)
    back.rotation_degrees.x = -10
    node.add_child(back)
    _add_static_box(_v3(p, 0.5), Vector3(1.9, 1.0, 0.55), angle)

# ---------------------------------------------------------------- колодец

func _build_well() -> void:
    var p := Vector2(-8, 58)
    var node := Node3D.new()
    node.position = _v3(p)
    add_child(node)
    var base := MeshInstance3D.new()
    var cm := CylinderMesh.new()
    cm.top_radius = 1.05
    cm.bottom_radius = 1.15
    cm.height = 0.95
    cm.radial_segments = 14
    base.mesh = cm
    base.material_override = _stone_mat
    base.position.y = 0.475
    node.add_child(base)
    var water := MeshInstance3D.new()
    var wm := CylinderMesh.new()
    wm.top_radius = 0.86
    wm.bottom_radius = 0.86
    wm.height = 0.05
    wm.radial_segments = 14
    water.mesh = wm
    var wmat := StandardMaterial3D.new()
    wmat.albedo_color = Color("#3a6f86")
    wmat.roughness = 0.1
    water.material_override = wmat
    water.position.y = 0.9
    node.add_child(water)
    var post_mat := StandardMaterial3D.new()
    post_mat.albedo_color = Color("#6b4c32")
    post_mat.roughness = 0.9
    for sx in [-0.9, 0.9]:
        var post := MeshInstance3D.new()
        var pm := BoxMesh.new()
        pm.size = Vector3(0.12, 2.4, 0.12)
        post.mesh = pm
        post.material_override = post_mat
        post.position = Vector3(sx, 1.2, 0)
        node.add_child(post)
    var roof := MeshInstance3D.new()
    var rm := BoxMesh.new()
    rm.size = Vector3(2.3, 0.1, 1.1)
    roof.mesh = rm
    roof.material_override = post_mat
    roof.position = Vector3(0, 2.5, 0)
    roof.rotation_degrees.z = 8
    node.add_child(roof)
    var roof2 := MeshInstance3D.new()
    var rm2 := BoxMesh.new()
    rm2.size = Vector3(2.3, 0.1, 1.1)
    roof2.mesh = rm2
    roof2.material_override = post_mat
    roof2.position = Vector3(0, 2.5, 0)
    roof2.rotation_degrees.z = -8
    node.add_child(roof2)
    var bucket := MeshInstance3D.new()
    var bkm := CylinderMesh.new()
    bkm.top_radius = 0.22
    bkm.bottom_radius = 0.18
    bkm.height = 0.3
    bkm.radial_segments = 10
    bucket.mesh = bkm
    var bmat := StandardMaterial3D.new()
    bmat.albedo_color = Color("#6a4c30")
    bucket.material_override = bmat
    bucket.position = Vector3(0, 1.45, 0)
    node.add_child(bucket)
    _add_static_cylinder(_v3(p, 0.5), 1.1, 1.0)

# ---------------------------------------------------------------- площадка

func _build_playground() -> void:
    var p := Vector2(-58, 38)
    var node := Node3D.new()
    node.position = _v3(p)
    add_child(node)
    var sand := StandardMaterial3D.new()
    sand.albedo_color = Color("#d8c48f")
    sand.roughness = 1.0
    var wood := StandardMaterial3D.new()
    wood.albedo_color = Color("#8a6238")
    wood.roughness = 0.9
    # Песочница.
    var sb := MeshInstance3D.new()
    var sbm := BoxMesh.new()
    sbm.size = Vector3(3.6, 0.25, 3.6)
    sb.mesh = sbm
    sb.material_override = sand
    sb.position.y = 0.12
    node.add_child(sb)
    for sx in [-1.85, 1.85]:
        var side := MeshInstance3D.new()
        var sm := BoxMesh.new()
        sm.size = Vector3(0.1, 0.32, 3.8)
        side.mesh = sm
        side.material_override = wood
        side.position = Vector3(sx, 0.16, 0)
        node.add_child(side)
    for sz in [-1.85, 1.85]:
        var side2 := MeshInstance3D.new()
        var sm2 := BoxMesh.new()
        sm2.size = Vector3(3.8, 0.32, 0.1)
        side2.mesh = sm2
        side2.material_override = wood
        side2.position = Vector3(0, 0.16, sz)
        node.add_child(side2)
    _add_static_box(_v3(p, 0.2), Vector3(3.8, 0.4, 3.8))
    # Качели.
    var sp := p + Vector2(4.2, 0)
    for sx in [-1.4, 1.4]:
        for sz in [-1.0, 1.0]:
            var leg := MeshInstance3D.new()
            var lm := CylinderMesh.new()
            lm.top_radius = 0.06
            lm.bottom_radius = 0.07
            lm.height = 3.2
            lm.radial_segments = 6
            leg.mesh = lm
            leg.material_override = _metal_mat
            leg.position = Vector3(sp.x + sx, 1.55, -sp.y + sz)
            leg.rotation_degrees.x = 12.0 * signf(float(sz))
            add_child(leg)
    var bar := MeshInstance3D.new()
    var bm := CylinderMesh.new()
    bm.top_radius = 0.07
    bm.bottom_radius = 0.07
    bm.height = 3.1
    bm.radial_segments = 8
    bar.mesh = bm
    bar.material_override = _metal_mat
    bar.position = Vector3(sp.x, 3.1, -sp.y)
    bar.rotation_degrees.z = 90
    add_child(bar)
    for sx2 in [-0.6, 0.6]:
        for sz2 in [-0.28, 0.28]:
            var rope := MeshInstance3D.new()
            var rm := CylinderMesh.new()
            rm.top_radius = 0.015
            rm.bottom_radius = 0.015
            rm.height = 2.3
            rm.radial_segments = 4
            rope.mesh = rm
            rope.material_override = _metal_mat
            rope.position = Vector3(sp.x + sx2, 1.95, -sp.y + sz2)
            add_child(rope)
        var seat := MeshInstance3D.new()
        var sm3 := BoxMesh.new()
        sm3.size = Vector3(0.55, 0.06, 0.24)
        seat.mesh = sm3
        seat.material_override = wood
        seat.position = Vector3(sp.x + sx2, 0.8, -sp.y)
        add_child(seat)
    _add_static_cylinder(Vector3(sp.x - 1.4, 1.5, -sp.y), 0.12, 3.0)
    _add_static_cylinder(Vector3(sp.x + 1.4, 1.5, -sp.y), 0.12, 3.0)
    # Горка.
    var slide := MeshInstance3D.new()
    var slm := BoxMesh.new()
    slm.size = Vector3(0.7, 0.08, 3.2)
    slide.mesh = slm
    var slide_mat := StandardMaterial3D.new()
    slide_mat.albedo_color = Color("#d04a3a")
    slide_mat.roughness = 0.4
    slide.material_override = slide_mat
    slide.position = Vector3(p.x - 4.0, 0.9, -p.y + 1.0)
    slide.rotation_degrees.x = 32
    add_child(slide)
    var ladder := MeshInstance3D.new()
    var lm2 := BoxMesh.new()
    lm2.size = Vector3(0.7, 0.08, 0.08)
    ladder.mesh = lm2
    ladder.material_override = _metal_mat
    ladder.position = Vector3(p.x - 4.0, 1.2, -p.y - 0.8)
    add_child(ladder)

# ---------------------------------------------------------------- дровяники

func _build_woodpiles() -> void:
    var spots := [
        Vector2(12, 78), Vector2(-40, 120), Vector2(-75, 62),
        Vector2(-12, -20), Vector2(70, -12), Vector2(105, -52),
    ]
    var log_mat := StandardMaterial3D.new()
    log_mat.albedo_color = Color("#7a5a3c")
    log_mat.roughness = 1.0
    var end_mat := StandardMaterial3D.new()
    end_mat.albedo_color = Color("#c9a978")
    end_mat.roughness = 1.0
    for p in spots:
        var node := Node3D.new()
        node.position = _v3(p)
        node.rotation.y = _rng.randf_range(0.0, TAU)
        add_child(node)
        for row in range(3):
            for col in range(4):
                var log := MeshInstance3D.new()
                var lm := CylinderMesh.new()
                lm.top_radius = 0.17
                lm.bottom_radius = 0.17
                lm.height = 2.6
                lm.radial_segments = 7
                log.mesh = lm
                log.material_override = log_mat
                log.position = Vector3(-0.6 + col * 0.38, 0.2 + row * 0.36, 0)
                log.rotation_degrees.z = 90
                node.add_child(log)
                var cap := MeshInstance3D.new()
                var cm := CylinderMesh.new()
                cm.top_radius = 0.17
                cm.bottom_radius = 0.17
                cm.height = 0.02
                cm.radial_segments = 7
                cap.mesh = cm
                cap.material_override = end_mat
                cap.position = Vector3(-0.6 + col * 0.38, 0.2 + row * 0.36, -1.31)
                cap.rotation_degrees.x = 90
                node.add_child(cap)
        _add_static_box(_v3(p, 0.6), Vector3(1.6, 1.2, 2.7), node.rotation.y)

# ---------------------------------------------------------------- клумбы

func _build_flowerbeds() -> void:
    var beds := [
        Vector2(18, 76), Vector2(-12, 66), Vector2(48, 50),
        Vector2(-52, 42), Vector2(-2, 28), Vector2(62, -2),
    ]
    if _main_street.size() >= 2:
        var total := 0.0
        var next := 14.0
        var side := 1.0
        for i in range(_main_street.size() - 1):
            var a := _main_street[i]
            var b := _main_street[i + 1]
            var seg := a.distance_to(b)
            if seg < 0.01:
                continue
            var dir := (b - a).normalized()
            var n := Vector2(-dir.y, dir.x) * side
            while next <= total + seg and beds.size() < 11:
                var bp := a + dir * (next - total) + n * 3.1
                if not _inside_building(bp, 1.0):
                    beds.append(bp)
                side = -side
                next += 36.0
            total += seg
    var soil := StandardMaterial3D.new()
    soil.albedo_color = Color("#4a3626")
    soil.roughness = 1.0
    var flower_colors := [Color("#e85a4a"), Color("#f2c84b"), Color("#d86aa8"), Color("#f4f0e6"), Color("#7a8fe0")]
    var flower_mesh := SphereMesh.new()
    flower_mesh.radius = 0.04
    flower_mesh.height = 0.065
    flower_mesh.radial_segments = 6
    flower_mesh.rings = 3
    var flower_mat := StandardMaterial3D.new()
    flower_mat.vertex_color_use_as_albedo = true
    flower_mat.roughness = 0.8
    for p in beds:
        var bed := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = Vector3(2.4, 0.2, 1.2)
        bed.mesh = bm
        bed.material_override = soil
        bed.position = _v3(p, 0.06)
        add_child(bed)
        var mm := MultiMesh.new()
        mm.transform_format = MultiMesh.TRANSFORM_3D
        mm.use_colors = true
        mm.mesh = flower_mesh
        mm.instance_count = 40
        for i in range(40):
            var x := _rng.randf_range(-1.0, 1.0)
            var z := _rng.randf_range(-0.45, 0.45)
            var s := _rng.randf_range(0.7, 1.3)
            var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
            var tr := Transform3D(basis, Vector3(p.x + x, 0.24 + _rng.randf_range(0.0, 0.12), -p.y + z))
            mm.set_instance_transform(i, tr)
            mm.set_instance_color(i, flower_colors[_rng.randi() % flower_colors.size()])
        var mmi := MultiMeshInstance3D.new()
        mmi.multimesh = mm
        mmi.material_override = flower_mat
        mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(mmi)

# ---------------------------------------------------------------- трава

func _build_grass() -> void:
    var mesh := ArrayMesh.new()
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var blades := 5
    for i in range(blades):
        var ang := TAU * float(i) / float(blades) + 0.4
        var dx := cos(ang)
        var dz := sin(ang)
        var w := 0.025
        var h := 0.30 + 0.08 * float(i % 2)
        var tip := Vector3(dx * 0.06, h, dz * 0.06)
        var left := Vector3(-dz * w, 0.0, dx * w)
        var right := Vector3(dz * w, 0.0, -dx * w)
        _st_vertex(st, left, Vector3.UP, Color("#4e7137"))
        _st_vertex(st, right, Vector3.UP, Color("#4e7137"))
        _st_vertex(st, tip, Vector3.UP, Color("#8fb35a"))
    mesh = st.commit()
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.roughness = 1.0
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_colors = true
    mm.mesh = mesh
    var count := 9000
    mm.instance_count = count
    var placed := 0
    var tries := 0
    while placed < count and tries < count * 4:
        tries += 1
        var p: Vector2
        if _rng.randf() < 0.38:
            p = Vector2(32, -60) + Vector2(_rng.randf_range(-65, 65), _rng.randf_range(-55, 55))
        else:
            p = Vector2(_rng.randf_range(-300, 300), _rng.randf_range(-200, 200))
        if not _in_bounds(p):
            continue
        if _near_road(p, 2.0) or _inside_building(p, 0.8) or _inside_water(p):
            continue
        var s := _rng.randf_range(0.7, 1.6)
        var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.4), s))
        var tr := Transform3D(basis, Vector3(p.x, 0.0, -p.y))
        mm.set_instance_transform(placed, tr)
        mm.set_instance_color(placed, Color(1, 1, 1, 1).lerp(Color("#b8cf8a"), _rng.randf_range(0.0, 0.5)))
        placed += 1
    mm.instance_count = placed
    var mmi := MultiMeshInstance3D.new()
    mmi.name = "Grass"
    mmi.multimesh = mm
    mmi.material_override = mat
    mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mmi)
    print("Detail: трава %d" % placed)

# ---------------------------------------------------------------- машины

func _build_cars() -> void:
    var spots := [
        [Vector2(6, 84), 0.2], [Vector2(-32, 70), -0.1], [Vector2(70, 98), 0.15],
        [Vector2(-46, -36), 1.4], [Vector2(88, -18), 1.5],
    ]
    var colors := [Color("#d8d5cc"), Color("#3f5f8a"), Color("#8a3f3a"), Color("#4a4f55"), Color("#6a7a4a")]
    var tire := StandardMaterial3D.new()
    tire.albedo_color = Color("#1c1c1c")
    tire.roughness = 0.9
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color("#2a3a44")
    glass.metallic = 0.4
    glass.roughness = 0.2
    for i in range(spots.size()):
        var p: Vector2 = spots[i][0]
        var ang: float = spots[i][1]
        if _inside_building(p, 1.5):
            continue
        var node := Node3D.new()
        node.position = _v3(p)
        node.rotation.y = ang
        add_child(node)
        var body_mat := StandardMaterial3D.new()
        body_mat.albedo_color = colors[i % colors.size()]
        body_mat.roughness = 0.35
        body_mat.metallic = 0.2
        var body := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = Vector3(1.75, 0.6, 3.9)
        body.mesh = bm
        body.material_override = body_mat
        body.position.y = 0.62
        node.add_child(body)
        var cabin := MeshInstance3D.new()
        var cm := BoxMesh.new()
        cm.size = Vector3(1.6, 0.55, 1.9)
        cabin.mesh = cm
        cabin.material_override = glass
        cabin.position = Vector3(0, 1.12, 0.1)
        node.add_child(cabin)
        for sx in [-0.88, 0.88]:
            for sz in [-1.25, 1.25]:
                var wheel := MeshInstance3D.new()
                var wm := CylinderMesh.new()
                wm.top_radius = 0.32
                wm.bottom_radius = 0.32
                wm.height = 0.2
                wm.radial_segments = 12
                wheel.mesh = wm
                wheel.material_override = tire
                wheel.position = Vector3(sx, 0.32, sz)
                wheel.rotation_degrees.z = 90
                node.add_child(wheel)
        _add_static_box(_v3(p, 0.8), Vector3(1.8, 1.6, 4.0), ang)

# ---------------------------------------------------------------- вывеска

func _build_signs() -> void:
    var p := Vector2(300, 32)
    var node := Node3D.new()
    node.position = _v3(p)
    node.rotation.y = deg_to_rad(90)
    add_child(node)
    var wood := StandardMaterial3D.new()
    wood.albedo_color = Color("#6b4c30")
    wood.roughness = 0.9
    for sx in [-2.1, 2.1]:
        var post := MeshInstance3D.new()
        var pm := BoxMesh.new()
        pm.size = Vector3(0.18, 3.0, 0.18)
        post.mesh = pm
        post.material_override = wood
        post.position = Vector3(sx, 1.5, 0)
        node.add_child(post)
    var board := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(4.6, 1.1, 0.12)
    board.mesh = bm
    var board_mat := StandardMaterial3D.new()
    board_mat.albedo_color = Color("#2f5c3f")
    board_mat.roughness = 0.8
    board.material_override = board_mat
    board.position = Vector3(0, 2.55, 0)
    node.add_child(board)
    var label := Label3D.new()
    label.text = "ЗЕЛЁНАЯ РОЩА"
    label.font = load("res://fonts/DejaVuSans-Bold.ttf")
    label.font_size = 64
    label.pixel_size = 0.011
    label.modulate = Color("#f5edd6")
    label.outline_size = 10
    label.outline_modulate = Color("#1e2b20")
    label.position = Vector3(0, 2.62, -0.08)
    label.rotation_degrees.y = 180
    node.add_child(label)
    var sub := Label3D.new()
    sub.text = "пасхальный отпор"
    sub.font = load("res://fonts/DejaVuSans.ttf")
    sub.font_size = 40
    sub.pixel_size = 0.008
    sub.modulate = Color("#ffd54a")
    sub.outline_size = 8
    sub.outline_modulate = Color("#1e2b20")
    sub.position = Vector3(0, 2.22, -0.08)
    sub.rotation_degrees.y = 180
    node.add_child(sub)
    _add_static_box(_v3(p, 1.5), Vector3(4.6, 3.0, 0.2), deg_to_rad(90))

# ---------------------------------------------------------------- пасхальный стол

func _build_easter_table() -> void:
    var p := Vector2(-4, 54)
    var node := Node3D.new()
    node.position = _v3(p)
    print("Detail: пасхальный стол в ", node.position)
    add_child(node)
    var wood := StandardMaterial3D.new()
    wood.albedo_color = Color("#7a5a3c")
    wood.roughness = 0.9
    var cloth := StandardMaterial3D.new()
    cloth.albedo_color = Color("#f0e6d2")
    cloth.roughness = 0.9
    var top := MeshInstance3D.new()
    var tm := BoxMesh.new()
    tm.size = Vector3(2.4, 0.08, 1.1)
    top.mesh = tm
    top.material_override = cloth
    top.position.y = 0.82
    node.add_child(top)
    for sx in [-1.0, 1.0]:
        for sz in [-0.4, 0.4]:
            var leg := MeshInstance3D.new()
            var lm := BoxMesh.new()
            lm.size = Vector3(0.08, 0.82, 0.08)
            leg.mesh = lm
            leg.material_override = wood
            leg.position = Vector3(sx, 0.41, sz)
            node.add_child(leg)
    var colors := [Color("#d8452f"), Color("#2f6fd0"), Color("#e0b53a")]
    for i in range(3):
        var egg := MeshInstance3D.new()
        var em := SphereMesh.new()
        em.radius = 0.16
        em.height = 0.24
        em.radial_segments = 12
        em.rings = 7
        egg.mesh = em
        var emat := StandardMaterial3D.new()
        emat.albedo_color = colors[i]
        emat.roughness = 0.35
        egg.material_override = emat
        egg.position = Vector3(-0.7 + i * 0.7, 1.0, 0)
        egg.scale = Vector3(1.0, 1.3, 1.0)
        node.add_child(egg)
        var band := MeshInstance3D.new()
        var bm := TorusMesh.new()
        bm.inner_radius = 0.13
        bm.outer_radius = 0.165
        bm.rings = 16
        bm.ring_segments = 6
        band.mesh = bm
        var band_mat := StandardMaterial3D.new()
        band_mat.albedo_color = Color("#f5eddc")
        band.material_override = band_mat
        band.position = Vector3(-0.7 + i * 0.7, 1.0, 0)
        node.add_child(band)
    _add_static_box(_v3(p, 0.4), Vector3(2.4, 0.8, 1.1))
