class_name FeatureBuilder
extends RefCounted

## Преобразование OSM-геометрии в меши. Локальные координаты: x = восток,
## y = север (Web Mercator, метры от центра). В 3D: x = восток, z = -север.
## Все вершины — в абсолютных локальных метрах чанка/мира; узлы MeshInstance3D
## стоят в нуле, поэтому меши можно склеивать по чанкам без трансформаций.

const WATER_Y := -0.3
const ROAD_Y := 0.05
const MARKING_Y := 0.053
const GREEN_Y := 0.02
const BUILDING_Y := 0.05
const WALL_UV_METERS := 3.0

static func _open_ring(poly: PackedVector2Array) -> PackedVector2Array:
    var p := poly.duplicate()
    while p.size() > 1 and p[0].is_equal_approx(p[p.size() - 1]):
        p.remove_at(p.size() - 1)
    return p

static func _closed_ring(poly: PackedVector2Array) -> PackedVector2Array:
    var p := _open_ring(poly)
    if p.size() >= 3:
        p.append(p[0])
    return p

static func _ccw(poly: PackedVector2Array) -> PackedVector2Array:
    var p := _open_ring(poly)
    if p.size() >= 3 and Geometry2D.is_polygon_clockwise(p):
        p.reverse()
    return p

static func _v(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, c: Color) -> void:
    st.set_normal(n)
    st.set_uv(uv)
    st.set_color(c)
    st.add_vertex(p)

static func _commit(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
    var arrays := st.commit_to_arrays()
    if arrays.is_empty():
        return
    var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
    if verts == null:
        return
    if verts is PackedVector3Array and (verts as PackedVector3Array).is_empty():
        return
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var idx := mesh.get_surface_count() - 1
    if mat != null:
        mesh.surface_set_material(idx, mat)

static func _wall_surface(st: SurfaceTool, ring: PackedVector2Array, y0: float, y1: float, color: Color, flip: bool) -> void:
    var pts := _open_ring(ring)
    var n := pts.size()
    if n < 3:
        return
    var cum := 0.0
    for i in range(n):
        var a := pts[i]
        var b := pts[(i + 1) % n]
        cum += _wall_quad(st, a, b, y0, y1, color, flip, cum)

static func _wall_quad(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, color: Color, flip: bool, cum: float) -> float:
    var e := b - a
    var length := e.length()
    if length < 0.02:
        return 0.0
    var outward := Vector2(e.y, -e.x).normalized()
    if flip:
        outward = -outward
    var n3 := Vector3(outward.x, 0.0, -outward.y)
    var a0 := Vector3(a.x, y0, -a.y)
    var b0 := Vector3(b.x, y0, -b.y)
    var a1 := Vector3(a.x, y1, -a.y)
    var b1 := Vector3(b.x, y1, -b.y)
    var u0 := cum / WALL_UV_METERS
    var u1 := (cum + length) / WALL_UV_METERS
    var v1 := (y1 - y0) / WALL_UV_METERS
    if flip:
        _v(st, a0, n3, Vector2(u0, 0.0), color)
        _v(st, b1, n3, Vector2(u1, v1), color)
        _v(st, b0, n3, Vector2(u1, 0.0), color)
        _v(st, a0, n3, Vector2(u0, 0.0), color)
        _v(st, a1, n3, Vector2(u0, v1), color)
        _v(st, b1, n3, Vector2(u1, v1), color)
    else:
        _v(st, a0, n3, Vector2(u0, 0.0), color)
        _v(st, b0, n3, Vector2(u1, 0.0), color)
        _v(st, b1, n3, Vector2(u1, v1), color)
        _v(st, a0, n3, Vector2(u0, 0.0), color)
        _v(st, b1, n3, Vector2(u1, v1), color)
        _v(st, a1, n3, Vector2(u0, v1), color)
    return length

static func _bank_surface(st: SurfaceTool, ring: PackedVector2Array, y0: float, y1: float, color: Color, rect: Rect2) -> void:
    var pts := _open_ring(ring)
    var n := pts.size()
    if n < 3:
        return
    var cum := 0.0
    var eps := 0.05
    for i in range(n):
        var a := pts[i]
        var b := pts[(i + 1) % n]
        var on_left := absf(a.x - rect.position.x) < eps and absf(b.x - rect.position.x) < eps
        var on_right := absf(a.x - rect.end.x) < eps and absf(b.x - rect.end.x) < eps
        var on_bottom := absf(a.y - rect.position.y) < eps and absf(b.y - rect.position.y) < eps
        var on_top := absf(a.y - rect.end.y) < eps and absf(b.y - rect.end.y) < eps
        if on_left or on_right or on_bottom or on_top:
            continue
        cum += _wall_quad(st, a, b, y0, y1, color, false, cum)

static func _subtract_holes(outer: PackedVector2Array, holes: Array) -> Array:
    var parts: Array = [_closed_ring(outer)]
    for hole in holes:
        var h := _closed_ring(hole)
        if h.size() < 4:
            continue
        var next: Array = []
        for part in parts:
            var clipped := Geometry2D.clip_polygons(part, h)
            for c in clipped:
                if c.size() >= 3:
                    next.append(c)
        parts = next
        if parts.is_empty():
            break
    return parts

static func _flat_surface(st: SurfaceTool, outer: PackedVector2Array, holes: Array, y: float, color: Color) -> void:
    var parts := _subtract_holes(outer, holes)
    for part in parts:
        var poly := _ccw(part)
        if poly.size() < 3:
            continue
        var indices := Geometry2D.triangulate_polygon(poly)
        if indices.is_empty():
            continue
        for i in range(0, indices.size(), 3):
            var p0 := poly[indices[i]]
            var p1 := poly[indices[i + 1]]
            var p2 := poly[indices[i + 2]]
            # Координата z = -y зеркалит полигон: чтобы крыша смотрела вверх,
            # треугольники обходим в обратном порядке.
            _v(st, Vector3(p0.x, y, -p0.y), Vector3.UP, Vector2(p0.x / 6.0, p0.y / 6.0), color)
            _v(st, Vector3(p2.x, y, -p2.y), Vector3.UP, Vector2(p2.x / 6.0, p2.y / 6.0), color)
            _v(st, Vector3(p1.x, y, -p1.y), Vector3.UP, Vector2(p1.x / 6.0, p1.y / 6.0), color)

static func build_building_mesh(buildings: Array, wall_material: Material, roof_material: Material) -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var walls := SurfaceTool.new()
    var roofs := SurfaceTool.new()
    walls.begin(Mesh.PRIMITIVE_TRIANGLES)
    roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
    for b in buildings:
        var outer := _ccw(b["poly"])
        if outer.size() < 3:
            continue
        var holes: Array = b.get("holes", [])
        var y0: float = BUILDING_Y
        var y1: float = y0 + float(b.get("height", 6.0))
        var color: Color = b.get("color", TagTable.BUILDING_DEFAULT_COLOR)
        _wall_surface(walls, outer, y0, y1, color, false)
        for h in holes:
            _wall_surface(walls, _ccw(h), y0, y1, color.darkened(0.18), true)
        _flat_surface(roofs, outer, holes, y1, b.get("roof_color", color.darkened(0.28)))
    _commit(mesh, walls, wall_material)
    _commit(mesh, roofs, roof_material)
    return mesh

static func _add_box(st: SurfaceTool, mn: Vector2, mx: Vector2, y0: float, y1: float, color: Color) -> void:
    var x0 := mn.x
    var x1 := mx.x
    var z0 := -mx.y
    var z1 := -mn.y
    var faces := [
        [Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3.LEFT],
        [Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3.RIGHT],
        [Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3.FORWARD],
        [Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK],
        [Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3.UP],
        [Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.DOWN]
    ]
    for f in faces:
        var a: Vector3 = f[0]
        var b: Vector3 = f[1]
        var c: Vector3 = f[2]
        var d: Vector3 = f[3]
        var n: Vector3 = f[4]
        _v(st, a, n, Vector2(0, 0), color)
        _v(st, b, n, Vector2(1, 0), color)
        _v(st, c, n, Vector2(1, 1), color)
        _v(st, a, n, Vector2(0, 0), color)
        _v(st, c, n, Vector2(1, 1), color)
        _v(st, d, n, Vector2(0, 1), color)

static func build_box_mesh(buildings: Array, material: Material) -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for b in buildings:
        var outer := _open_ring(b["poly"])
        if outer.size() < 3:
            continue
        var mn := outer[0]
        var mx := outer[0]
        for p in outer:
            mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
            mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
        var y0: float = BUILDING_Y
        var y1: float = y0 + float(b.get("height", 6.0))
        _add_box(st, mn, mx, y0, y1, b.get("color", TagTable.BUILDING_DEFAULT_COLOR).darkened(0.08))
    _commit(mesh, st, material)
    return mesh

static func _ribbon(st: SurfaceTool, a: Vector2, b: Vector2, width: float, y: float, color: Color) -> void:
    var e := b - a
    if e.length() < 0.01:
        return
    var n := e.normalized().orthogonal() * (width * 0.5)
    var r0 := a - n
    var l0 := a + n
    var r1 := b - n
    var l1 := b + n
    var normal := Vector3.UP
    var v0 := Vector3(r0.x, y, -r0.y)
    var v1 := Vector3(r1.x, y, -r1.y)
    var v2 := Vector3(l1.x, y, -l1.y)
    var v3 := Vector3(l0.x, y, -l0.y)
    _v(st, v0, normal, Vector2(0, 0), color)
    _v(st, v1, normal, Vector2(1, 0), color)
    _v(st, v2, normal, Vector2(1, 1), color)
    _v(st, v0, normal, Vector2(0, 0), color)
    _v(st, v2, normal, Vector2(1, 1), color)
    _v(st, v3, normal, Vector2(0, 1), color)

static func _disc(st: SurfaceTool, center: Vector2, radius: float, y: float, color: Color, segments: int = 8) -> void:
    for i in range(segments):
        var a0 := TAU * float(i) / float(segments)
        var a1 := TAU * float(i + 1) / float(segments)
        var p0 := center + Vector2(cos(a0), sin(a0)) * radius
        var p1 := center + Vector2(cos(a1), sin(a1)) * radius
        var c := Vector3(center.x, y, -center.y)
        var v0 := Vector3(p0.x, y, -p0.y)
        var v1 := Vector3(p1.x, y, -p1.y)
        _v(st, c, Vector3.UP, Vector2(0, 0), color)
        _v(st, v0, Vector3.UP, Vector2(1, 0), color)
        _v(st, v1, Vector3.UP, Vector2(1, 1), color)

static func _dashed_ribbon(st: SurfaceTool, points: PackedVector2Array, width: float, y: float, color: Color, dash: float, gap: float) -> void:
    if points.size() < 2:
        return
    var pattern := dash + gap
    var cursor := 0.0
    for i in range(points.size() - 1):
        var a := points[i]
        var b := points[i + 1]
        var seg := b - a
        var length := seg.length()
        if length < 0.01:
            continue
        var dir := seg / length
        var t := 0.0
        while t < length:
            var phase := fmod(cursor + t, pattern)
            if phase < dash:
                var s := t
                var e := minf(length, t + dash - phase)
                _ribbon(st, a + dir * s, a + dir * e, width, y, color)
                t = maxf(e, t + 0.001)
            else:
                t += maxf(gap - phase, 0.001)
        cursor = fmod(cursor + length, pattern)

static func build_road_mesh(segments: Array, base_material: Material, marking_material: Material) -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var base := SurfaceTool.new()
    var marks := SurfaceTool.new()
    base.begin(Mesh.PRIMITIVE_TRIANGLES)
    marks.begin(Mesh.PRIMITIVE_TRIANGLES)
    for s in segments:
        var pts: PackedVector2Array = s.get("points", PackedVector2Array())
        if pts.size() < 2:
            continue
        var width: float = float(s.get("width", 3.0))
        var style: String = str(s.get("style", "residential"))
        var color: Color = s.get("color", TagTable.road_color(style))
        var dashed: bool = bool(s.get("dashed", false))
        var centerline: bool = bool(s.get("centerline", false))
        if dashed:
            var dash := 1.0
            var gap := 1.0
            if style == "steps":
                dash = 0.6
                gap = 0.6
            _dashed_ribbon(base, pts, width, ROAD_Y, color, dash, gap)
        else:
            for i in range(pts.size() - 1):
                _ribbon(base, pts[i], pts[i + 1], width, ROAD_Y, color)
            for i in range(1, pts.size() - 1):
                _disc(base, pts[i], width * 0.5, ROAD_Y, color)
        if centerline and not dashed:
            var mark_color := Color("#f3e7c9")
            if style == "major":
                mark_color = Color("#f5f1e6")
            _dashed_ribbon(marks, pts, 0.12, MARKING_Y, mark_color, 6.0, 4.0)
    _commit(mesh, base, base_material)
    _commit(mesh, marks, marking_material)
    return mesh

static func build_polygon_mesh(polygons: Array, material: Material) -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for p in polygons:
        var outer: PackedVector2Array = p.get("outer", PackedVector2Array())
        if outer.size() < 3:
            continue
        var y: float = float(p.get("y", GREEN_Y))
        var color: Color = p.get("color", Color("#8fa36a"))
        color.a = float(p.get("alpha", 1.0))
        _flat_surface(st, outer, p.get("holes", []), y, color)
    _commit(mesh, st, material)
    return mesh

static func build_water_mesh(polygons: Array, water_material: Material, bank_material: Material) -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var water := SurfaceTool.new()
    var banks := SurfaceTool.new()
    water.begin(Mesh.PRIMITIVE_TRIANGLES)
    banks.begin(Mesh.PRIMITIVE_TRIANGLES)
    for p in polygons:
        var outer: PackedVector2Array = p.get("outer", PackedVector2Array())
        if outer.size() < 3:
            continue
        var color: Color = p.get("color", Color("#4a90a8"))
        color.a = 0.92
        _flat_surface(water, outer, p.get("holes", []), WATER_Y, color)
        var ring := _ccw(outer)
        var rect: Rect2 = p.get("rect", Rect2())
        _bank_surface(banks, ring, WATER_Y, 0.0, Color("#5b4a36"), rect)
    _commit(mesh, water, water_material)
    _commit(mesh, banks, bank_material)
    return mesh

static func build_ground_mesh(rect: Rect2, _texture: Texture2D, water_polys: Array, material: Material, cells: int = 16, uv_tiles: float = 1.0) -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var step := rect.size / float(cells)
    for ix in range(cells):
        for iy in range(cells):
            var x0 := rect.position.x + step.x * ix
            var y0 := rect.position.y + step.y * iy
            var x1 := x0 + step.x
            var y1 := y0 + step.y
            var cx := (x0 + x1) * 0.5
            var cy := (y0 + y1) * 0.5
            if _inside_water(Vector2(cx, cy), water_polys):
                continue
            # 258 px = 256 px чанка + 1 px поля; верх изображения — север.
            var px0 := 1.0 + float(ix) * 256.0 / float(cells)
            var px1 := 1.0 + float(ix + 1) * 256.0 / float(cells)
            var v_south := (1.0 + float(cells - iy - 1) * 256.0 / float(cells)) / 258.0
            var v_north := (1.0 + float(cells - iy) * 256.0 / float(cells)) / 258.0
            var uv00: Vector2
            var uv10: Vector2
            var uv11: Vector2
            var uv01: Vector2
            if uv_tiles > 1.5:
                # Процедурная трава: UV от мировых координат, чтобы швы
                # между чанками не были видны (256 / 56 — целое число плиток).
                var s := uv_tiles / rect.size.x
                uv00 = Vector2(x0, -y0) * s
                uv10 = Vector2(x1, -y0) * s
                uv11 = Vector2(x1, -y1) * s
                uv01 = Vector2(x0, -y1) * s
            else:
                uv00 = Vector2(px0 / 258.0, v_south) * uv_tiles
                uv11 = Vector2(px1 / 258.0, v_north) * uv_tiles
                uv10 = Vector2(uv11.x, uv00.y)
                uv01 = Vector2(uv00.x, uv11.y)
            var v00 := Vector3(x0, 0.0, -y0)
            var v10 := Vector3(x1, 0.0, -y0)
            var v11 := Vector3(x1, 0.0, -y1)
            var v01 := Vector3(x0, 0.0, -y1)
            # z = -y зеркалит сетку: Godot считает лицевыми грани по часовой
            # стрелке, поэтому обходим вершины в обратном порядке (как в
            # _flat_surface), иначе подложка отсекается при взгляде сверху.
            _v(st, v00, Vector3.UP, uv00, Color.WHITE)
            _v(st, v11, Vector3.UP, uv11, Color.WHITE)
            _v(st, v10, Vector3.UP, uv10, Color.WHITE)
            _v(st, v00, Vector3.UP, uv00, Color.WHITE)
            _v(st, v01, Vector3.UP, uv01, Color.WHITE)
            _v(st, v11, Vector3.UP, uv11, Color.WHITE)
    _commit(mesh, st, material)
    return mesh

static func _inside_water(p: Vector2, water_polys: Array) -> bool:
    for w in water_polys:
        var outer: PackedVector2Array = w.get("outer", PackedVector2Array())
        if outer.size() < 3 or not Geometry2D.is_point_in_polygon(p, outer):
            continue
        var in_hole := false
        for h in w.get("holes", []):
            if h.size() >= 3 and Geometry2D.is_point_in_polygon(p, h):
                in_hole = true
                break
        if not in_hole:
            return true
    return false

static func build_marker_mesh() -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    # квадрат 2×2 м на высоте 1.5 м
    var y := 1.5
    var c := Vector3(0, y, 0)
    var p0 := Vector3(-1, y, -1)
    var p1 := Vector3(1, y, -1)
    var p2 := Vector3(1, y, 1)
    var p3 := Vector3(-1, y, 1)
    _v(st, c, Vector3.UP, Vector2(0.5, 0.5), Color.WHITE)
    _v(st, p0, Vector3.UP, Vector2(0, 0), Color(0.15, 0.15, 0.15))
    _v(st, p1, Vector3.UP, Vector2(1, 0), Color(0.15, 0.15, 0.15))
    _v(st, c, Vector3.UP, Vector2(0.5, 0.5), Color.WHITE)
    _v(st, p1, Vector3.UP, Vector2(1, 0), Color(0.15, 0.15, 0.15))
    _v(st, p2, Vector3.UP, Vector2(1, 1), Color(0.15, 0.15, 0.15))
    _v(st, c, Vector3.UP, Vector2(0.5, 0.5), Color.WHITE)
    _v(st, p2, Vector3.UP, Vector2(1, 1), Color(0.15, 0.15, 0.15))
    _v(st, p3, Vector3.UP, Vector2(0, 1), Color(0.15, 0.15, 0.15))
    _v(st, c, Vector3.UP, Vector2(0.5, 0.5), Color.WHITE)
    _v(st, p3, Vector3.UP, Vector2(0, 1), Color(0.15, 0.15, 0.15))
    _v(st, p0, Vector3.UP, Vector2(0, 0), Color(0.15, 0.15, 0.15))
    # стойка 0.12 м
    _add_box(st, Vector2(-0.06, -0.06), Vector2(0.06, 0.06), 0.0, y, Color(0.18, 0.2, 0.2))
    _commit(mesh, st, null)
    return mesh

static func build_group_cross_mesh() -> ArrayMesh:
    var mesh := ArrayMesh.new()
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var y0 := 1.0
    var y1 := 7.0
    var a := Vector3(-3, y0, 0)
    var b := Vector3(3, y0, 0)
    var c := Vector3(3, y1, 0)
    var d := Vector3(-3, y1, 0)
    var n := Vector3(0, 0, 1)
    _v(st, a, n, Vector2(0, 0), Color.WHITE)
    _v(st, b, n, Vector2(1, 0), Color.WHITE)
    _v(st, c, n, Vector2(1, 1), Color.WHITE)
    _v(st, a, n, Vector2(0, 0), Color.WHITE)
    _v(st, c, n, Vector2(1, 1), Color.WHITE)
    _v(st, d, n, Vector2(0, 1), Color.WHITE)
    var a2 := Vector3(0, y0, -3)
    var b2 := Vector3(0, y0, 3)
    var c2 := Vector3(0, y1, 3)
    var d2 := Vector3(0, y1, -3)
    var n2 := Vector3(1, 0, 0)
    _v(st, a2, n2, Vector2(0, 0), Color.WHITE)
    _v(st, b2, n2, Vector2(1, 0), Color.WHITE)
    _v(st, c2, n2, Vector2(1, 1), Color.WHITE)
    _v(st, a2, n2, Vector2(0, 0), Color.WHITE)
    _v(st, c2, n2, Vector2(1, 1), Color.WHITE)
    _v(st, d2, n2, Vector2(0, 1), Color.WHITE)
    _commit(mesh, st, null)
    return mesh
