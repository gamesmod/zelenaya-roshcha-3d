extends RefCounted
## Загрузчик high-detail (lod0→lod1→lod2) ассетов из assets/models/shared/<key>/.
## Читает meta.json; не выдумывает пути. Кэш сцен на процесс.
## tevy GLB для runtime Godot: без EXT_meshopt_compression / KHR_mesh_quantization
## (см. scripts/dequantize_tevy_glb.sh).
class_name SharedProp

const ROOT := "res://assets/models/shared/"

static var _scene_cache: Dictionary = {}
static var _meta_cache: Dictionary = {}


static func meta_for(key: String) -> Dictionary:
	if _meta_cache.has(key):
		return _meta_cache[key]
	var path := ROOT + key + "/meta.json"
	if not FileAccess.file_exists(path):
		_meta_cache[key] = {}
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_meta_cache[key] = {}
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	var meta: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	_meta_cache[key] = meta
	return meta


static func _path_for_lod(key: String, lod: int) -> String:
	var meta := meta_for(key)
	var files: Dictionary = meta.get("files", {})
	var rel: Variant = files.get("lod%d" % lod, null)
	if rel != null:
		var full := ROOT + key + "/" + str(rel)
		if FileAccess.file_exists(full):
			return full
	if lod == 0:
		var dir_path: String = ROOT + key + "/lod0/"
		var dir := DirAccess.open(dir_path)
		if dir != null:
			dir.list_dir_begin()
			var fname := dir.get_next()
			while fname != "":
				if not dir.current_is_dir() and (fname.ends_with(".glb") or fname.ends_with(".gltf")):
					return dir_path + fname
				fname = dir.get_next()
	return ""


## Предпочитает lod0 (максимальная детализация), затем lod1, lod2.
static func resolve_path(key: String, prefer_lod: int = 0) -> String:
	var order: Array[int] = []
	if prefer_lod >= 0:
		order.append(prefer_lod)
	for lod in [0, 1, 2]:
		if lod not in order:
			order.append(lod)
	for lod in order:
		var full := _path_for_lod(key, lod)
		if not full.is_empty():
			return full
	return ""


static func instantiate(key: String, prefer_lod: int = 0) -> Node3D:
	var cache_key := "%s|%d" % [key, prefer_lod]
	if _scene_cache.has(cache_key):
		var cached: Node = (_scene_cache[cache_key] as Node).duplicate()
		return cached as Node3D
	var order: Array[int] = [prefer_lod]
	for lod_i in [0, 1, 2]:
		if lod_i not in order:
			order.append(lod_i)
	var tried: Dictionary = {}
	for lod in order:
		var path := _path_for_lod(key, lod)
		if path.is_empty() or tried.has(path):
			continue
		tried[path] = true
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(path, state)
		if err != OK:
			push_warning("SharedProp: GLTF ошибка %s path=%s — следующий LOD" % [err, path])
			continue
		var root := doc.generate_scene(state)
		if root == null:
			continue
		var node := root as Node3D
		if node == null:
			node = Node3D.new()
			node.add_child(root)
		_scene_cache[cache_key] = node.duplicate()
		return node
	push_warning("SharedProp: не удалось загрузить key=%s" % key)
	return null


static func place(parent: Node, key: String, pos: Vector3, yaw: float = 0.0, scale := Vector3.ONE, prefer_lod: int = 0) -> Node3D:
	var inst: Node3D = instantiate(key, prefer_lod)
	if inst == null:
		return null
	inst.name = "Prop_%s" % key
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = scale
	parent.add_child(inst)
	return inst
