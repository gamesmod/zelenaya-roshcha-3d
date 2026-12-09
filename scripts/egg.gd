extends Node3D
## Пасхальное яйцо-снаряд: летит по баллистике, врезается в игрока,
## здания и NPC. Отбитое ракеткой яйцо становится «золотым» и опасным
## для метателей.

const MASK_FLY := 1 | 2 | 4
const MASK_REFLECTED := 1 | 2 | 8
const COLORS := [
    Color("#d8452f"), Color("#2f6fd0"), Color("#3f9e57"),
    Color("#e0b53a"), Color("#8a4fb5"), Color("#e07a2f"),
]

var velocity := Vector3.ZERO
var gravity := 9.8
var reflected := false
var damage := 12.0
## Детские яйца не бьются о героя и не наносят урон — их можно отбить ракеткой.
var breaks_on_player := true
## Тухлые яйца стариков: выше урон и «грязный» вид.
var is_rotten := false
var thrower: Node3D = null
var game: Node = null
var egg_color := Color("#d8452f")

var _mask := MASK_FLY
var _life := 0.0
var _visual: Node3D
var _trail: MeshInstance3D
var _trail_mat: StandardMaterial3D
var _egg_mat: StandardMaterial3D
var _spin_axis := Vector3.UP
var _spin_speed := 5.0
var _player_bounce_cool := 0.0

static var _splat_texture: Texture2D = null

func _ready() -> void:
    add_to_group("eggs")
    _build_visual()
    _build_trail()

func _build_visual() -> void:
    _visual = Node3D.new()
    _visual.name = "Visual"
    _visual.scale = Vector3(1.7, 1.7, 1.7)
    add_child(_visual)

    _egg_mat = StandardMaterial3D.new()
    _egg_mat.albedo_color = egg_color
    _egg_mat.roughness = 0.32
    _egg_mat.metallic = 0.05
    var egg := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.052
    sphere.height = 0.078
    sphere.radial_segments = 14
    sphere.rings = 8
    egg.mesh = sphere
    egg.material_override = _egg_mat
    egg.scale = Vector3(1.0, 1.32, 1.0)
    egg.name = "Egg"
    _visual.add_child(egg)

    var band_mat := StandardMaterial3D.new()
    band_mat.albedo_color = Color("#f5eddc")
    band_mat.roughness = 0.5
    for dy in [-0.022, 0.022]:
        var band := MeshInstance3D.new()
        var torus := TorusMesh.new()
        torus.inner_radius = 0.043
        torus.outer_radius = 0.052
        torus.rings = 20
        torus.ring_segments = 6
        band.mesh = torus
        band.material_override = band_mat
        band.position = Vector3(0, dy, 0)
        band.scale = Vector3(1.0, 1.0, 1.0)
        _visual.add_child(band)

func _build_trail() -> void:
    _trail_mat = StandardMaterial3D.new()
    _trail_mat.albedo_color = Color(1, 1, 1, 0.28)
    _trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    var mesh := CylinderMesh.new()
    mesh.top_radius = 0.014
    mesh.bottom_radius = 0.006
    mesh.height = 0.3
    mesh.radial_segments = 6
    mesh.rings = 1
    _trail = MeshInstance3D.new()
    _trail.name = "Trail"
    _trail.mesh = mesh
    _trail.material_override = _trail_mat
    _trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_trail)

func setup(vel: Vector3, col: Color, owner_thrower: Node3D, game_node: Node) -> void:
    velocity = vel
    egg_color = col
    thrower = owner_thrower
    game = game_node
    if _egg_mat:
        _egg_mat.albedo_color = col
    _spin_axis = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized()
    _spin_speed = randf_range(3.0, 8.0)

func configure_combat(dmg: float, breaks: bool, rotten: bool) -> void:
    damage = dmg
    breaks_on_player = breaks
    is_rotten = rotten
    if _egg_mat == null:
        return
    if rotten:
        _egg_mat.albedo_color = egg_color
        _egg_mat.roughness = 0.85
        _egg_mat.emission_enabled = true
        _egg_mat.emission = Color("#4a5a20")
        _egg_mat.emission_energy_multiplier = 0.35
        if _trail_mat:
            _trail_mat.albedo_color = Color(0.45, 0.55, 0.2, 0.35)
    elif not breaks:
        # Детское «небьющееся» яичко — чуть ярче и плотнее.
        _egg_mat.metallic = 0.15
        _egg_mat.roughness = 0.22
        if _trail_mat:
            _trail_mat.albedo_color = Color(1.0, 0.95, 0.75, 0.32)

func reflect(dir: Vector3) -> void:
    reflected = true
    gravity = 2.5
    _mask = MASK_REFLECTED
    velocity = dir.normalized() * 48.0 + Vector3.UP * 1.2
    damage = 0.0
    if _egg_mat:
        _egg_mat.emission_enabled = true
        _egg_mat.emission = Color("#ffd45a")
        _egg_mat.emission_energy_multiplier = 1.6
    _trail_mat.albedo_color = Color(1.0, 0.82, 0.25, 0.55)
    _spin_speed = 14.0
    var mesh := _trail.mesh as CylinderMesh
    if mesh:
        mesh.top_radius = 0.02
        mesh.bottom_radius = 0.004

func _physics_process(delta: float) -> void:
    if game != null and game.state != "playing":
        return
    _life += delta
    _player_bounce_cool = maxf(0.0, _player_bounce_cool - delta)
    if _life > 9.0:
        queue_free()
        return
    velocity.y -= gravity * delta
    var from := global_position
    var to := from + velocity * delta
    var space := get_world_3d().direct_space_state
    var query := PhysicsRayQueryParameters3D.create(from, to, _mask)
    query.collide_with_areas = false
    var hit := space.intersect_ray(query)
    if not hit.is_empty():
        _on_hit(hit)
        return
    global_position = to
    _visual.rotate(_spin_axis, _spin_speed * delta)
    _update_trail()

func _update_trail() -> void:
    var speed := velocity.length()
    var dir := velocity.normalized()
    var length := clampf(speed * 0.022, 0.12, 0.9)
    var mesh := _trail.mesh as CylinderMesh
    if mesh:
        mesh.height = length
    _trail.position = -dir * length * 0.5
    _trail.basis = Basis(Quaternion(Vector3.UP, dir))
    var alpha := 0.28
    if reflected:
        alpha = 0.55
    _trail_mat.albedo_color.a = alpha

func _on_hit(hit: Dictionary) -> void:
    var col: Object = hit.get("collider")
    var point: Vector3 = hit.get("position", global_position)
    var normal: Vector3 = hit.get("normal", Vector3.UP)
    if col != null and col.is_in_group("player") and not reflected:
        if not breaks_on_player:
            # Детское яйцо: отскакивает от героя без урона и не разбивается.
            if _player_bounce_cool > 0.0:
                global_position = point + normal * 0.1
                return
            _player_bounce_cool = 0.12
            velocity = velocity.bounce(normal) * 0.72 + normal * 1.8
            if velocity.length() < 2.5:
                velocity = normal * 3.5 + Vector3.UP * 1.2
            global_position = point + normal * 0.12
            return
        if col.has_method("take_egg_hit"):
            col.take_egg_hit(self)
        # На игрока 3D-пятно не лепим: оно закрывает весь экран.
        # Попадание показывает HUD (вспышка и красная рамка).
        queue_free()
        return
    if col != null and col.is_in_group("throwers") and reflected:
        if col.has_method("take_egg_hit"):
            col.take_egg_hit(self)
        _confetti(point)
        queue_free()
        return
    _splat(point, normal)
    queue_free()

func _splat(pos: Vector3, normal: Vector3) -> void:
    var splat := MeshInstance3D.new()
    var quad := QuadMesh.new()
    quad.size = Vector2(0.42, 0.42)
    splat.mesh = quad
    var mat := StandardMaterial3D.new()
    mat.albedo_texture = _get_splat_texture()
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    mat.no_depth_test = false
    splat.material_override = mat
    splat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    splat.add_to_group("splats")
    get_tree().current_scene.add_child(splat)
    var up := Vector3.UP
    if absf(normal.dot(Vector3.UP)) > 0.98:
        up = Vector3.FORWARD
    var basis := Basis.looking_at(-normal, up)
    splat.global_transform = Transform3D(basis, pos + normal * 0.012)
    splat.rotation.z += randf_range(0.0, TAU)
    splat.set_meta("interact_kind", "pickup")
    splat.set_meta("interact_label", "яйцо")
    var body := StaticBody3D.new()
    body.collision_layer = 16
    body.collision_mask = 0
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.28
    shape.shape = sphere
    body.add_child(shape)
    splat.add_child(body)
    var tween := splat.create_tween()
    tween.tween_interval(6.0)
    tween.tween_property(mat, "albedo_color:a", 0.0, 4.0)
    tween.tween_callback(splat.queue_free)
    var all := get_tree().get_nodes_in_group("splats")
    if all.size() > 45:
        all[0].queue_free()

func _confetti(pos: Vector3) -> void:
    var p := GPUParticles3D.new()
    p.amount = 18
    p.lifetime = 0.9
    p.one_shot = true
    p.explosiveness = 0.95
    var pm := ParticleProcessMaterial.new()
    pm.direction = Vector3.UP
    pm.spread = 70.0
    pm.initial_velocity_min = 2.0
    pm.initial_velocity_max = 5.0
    pm.gravity = Vector3(0, -9.8, 0)
    pm.scale_min = 0.4
    pm.scale_max = 1.2
    pm.color = egg_color.lightened(0.2)
    p.process_material = pm
    var mesh := SphereMesh.new()
    mesh.radius = 0.035
    mesh.height = 0.06
    var mat := StandardMaterial3D.new()
    mat.albedo_color = egg_color
    mat.emission_enabled = true
    mat.emission = egg_color
    mat.emission_energy_multiplier = 0.6
    mesh.material = mat
    p.draw_pass_1 = mesh
    get_tree().current_scene.add_child(p)
    p.global_position = pos
    p.emitting = true
    var timer := get_tree().create_timer(2.0)
    timer.timeout.connect(p.queue_free)

static func _get_splat_texture() -> Texture2D:
    if _splat_texture != null:
        return _splat_texture
    var size := 64
    var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
    var center := Vector2(size * 0.5, size * 0.5)
    for y in range(size):
        for x in range(size):
            var p := Vector2(x + 0.5, y + 0.5)
            var d := p.distance_to(center) / (size * 0.5)
            var wobble := 0.10 * sin(atan2(p.y - center.y, p.x - center.x) * 5.0)
            var edge := 0.78 + wobble + (randf() - 0.5) * 0.08
            if d > edge:
                img.set_pixel(x, y, Color(0, 0, 0, 0))
                continue
            var a := clampf((edge - d) * 6.0, 0.0, 1.0)
            var col := Color(0.96, 0.94, 0.86, a)
            if d < 0.30:
                col = Color(0.98, 0.72, 0.16, a)
            elif d < 0.36:
                col = Color(0.99, 0.86, 0.35, a)
            img.set_pixel(x, y, col)
    img.generate_mipmaps()
    _splat_texture = ImageTexture.create_from_image(img)
    return _splat_texture
