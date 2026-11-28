extends Node
## Рантайм-кэш спутниковых тайлов Яндекса. 4 параллельных HTTPRequest
## (use_threads=true на десктопе), файлы user://tiles/<sha256("sat:z:x:y")>.jpg,
## не более 200 текстур в памяти. После первого запуска работает без сети.
## URL читается из docs/network.md — второй копии адреса в коде нет.

signal tile_ready(coord: Vector3i, texture: Texture2D)
signal status_changed

const CACHE_DIR := "user://tiles"
const MAX_MEMORY := 200
const MAX_QUEUE := 96
const MAX_PARALLEL := 4
const TILE_SIZE := 256
const DEFAULT_ZOOM := 16

var enabled := false
var offline := false
var tile_url := ""
var _queue: Array[Vector3i] = []
var _queued: Dictionary = {}
var _memory: Dictionary = {}
var _lru: Array[String] = []
var _requests: Array[HTTPRequest] = []
var _busy: Array[bool] = []
var _in_flight: Array[Vector3i] = []
var _downloaded := 0
var _failed := 0
var _cached_files := 0
var _cache_ok := false

func _ready() -> void:
    if not WorldConfig.valid:
        print("TileService: WorldConfig невалиден — тайлы отключены")
        return
    tile_url = _read_tile_url()
    if tile_url == "":
        push_warning("TileService: URL тайлов не найден в docs/network.md — работаем без сети")
        return
    DirAccess.make_dir_recursive_absolute(CACHE_DIR)
    _cache_ok = DirAccess.dir_exists_absolute(CACHE_DIR)
    _count_cache()
    if not OS.has_feature("web"):
        _copy_bundled_cache()
        _count_cache()
    _create_requests()
    enabled = true
    print("TileService: url=%s | cache=%s | files=%d | parallel=%d" % [tile_url, CACHE_DIR, _cached_files, MAX_PARALLEL])
    call_deferred("_startup")

func _startup() -> void:
    await get_tree().create_timer(0.6).timeout
    if enabled and not offline:
        prefetch_bbox(DEFAULT_ZOOM)

func _read_tile_url() -> String:
    var f := FileAccess.open("res://docs/network.md", FileAccess.READ)
    if f == null:
        return ""
    var text := f.get_as_text()
    var re := RegEx.create_from_string("https://[^\\s`]+\\{x\\}[^\\s`]*")
    var m := re.search(text)
    if m != null:
        return m.get_string(0)
    return ""

func _create_requests() -> void:
    for i in range(MAX_PARALLEL):
        var r := HTTPRequest.new()
        r.timeout = 25.0
        r.use_threads = not OS.has_feature("web")
        r.request_completed.connect(_on_request_completed.bind(i))
        add_child(r)
        _requests.append(r)
        _busy.append(false)
        _in_flight.append(Vector3i.ZERO)

func _key(z: int, x: int, y: int) -> String:
    return "sat:%d:%d:%d" % [z, x, y]

func _path(z: int, x: int, y: int) -> String:
    return CACHE_DIR.path_join(_key(z, x, y).sha256_text() + ".jpg")

func get_tile(z: int, x: int, y: int) -> Texture2D:
    var key := _key(z, x, y)
    if _memory.has(key):
        _touch(key)
        return _memory[key]
    var path := _path(z, x, y)
    if FileAccess.file_exists(path):
        var img := Image.new()
        var err := img.load(path)
        if err == OK:
            img.generate_mipmaps()
            var tex := ImageTexture.create_from_image(img)
            _put_memory(key, tex)
            return tex
    queue_tile(z, x, y)
    return null

func queue_tile(z: int, x: int, y: int) -> void:
    if not enabled or offline or not _cache_ok:
        return
    var key := _key(z, x, y)
    if _queued.has(key) or _memory.has(key) or FileAccess.file_exists(_path(z, x, y)):
        return
    if _queue.size() >= MAX_QUEUE:
        return
    _queue.append(Vector3i(x, y, z))
    _queued[key] = true
    status_changed.emit()
    _pump()

func _pump() -> void:
    if not enabled or offline:
        return
    for i in range(_requests.size()):
        if _busy[i] or _queue.is_empty():
            continue
        var coord: Vector3i = _queue.pop_front()
        _queued.erase(_key(coord.z, coord.x, coord.y))
        if FileAccess.file_exists(_path(coord.z, coord.x, coord.y)):
            continue
        _busy[i] = true
        _in_flight[i] = coord
        var url := _format_url(coord)
        var err := _requests[i].request(url)
        if err != OK:
            _busy[i] = false
            _failed += 1
            push_warning("TileService: не удалось начать запрос %s (код %d)" % [url, err])
            status_changed.emit()

func _format_url(coord: Vector3i) -> String:
    return tile_url.replace("{x}", str(coord.x)).replace("{y}", str(coord.y)).replace("{z}", str(coord.z))

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, slot: int) -> void:
    _busy[slot] = false
    var coord := _in_flight[slot]
    if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and body.size() > 100:
        var path := _path(coord.z, coord.x, coord.y)
        var f := FileAccess.open(path, FileAccess.WRITE)
        if f != null:
            f.store_buffer(body)
            f.close()
            _cached_files += 1
        var img := Image.new()
        var err := img.load_jpg_from_buffer(body)
        if err == OK:
            img.generate_mipmaps()
            var tex := ImageTexture.create_from_image(img)
            _put_memory(_key(coord.z, coord.x, coord.y), tex)
            _downloaded += 1
            tile_ready.emit(coord, tex)
        else:
            _failed += 1
    else:
        _failed += 1
    status_changed.emit()
    _pump()

func _put_memory(key: String, tex: Texture2D) -> void:
    _memory[key] = tex
    _touch(key)
    while _lru.size() > MAX_MEMORY:
        var old: String = _lru.pop_front()
        _memory.erase(old)

func _touch(key: String) -> void:
    var idx := _lru.find(key)
    if idx >= 0:
        _lru.remove_at(idx)
    _lru.append(key)

func _count_cache() -> void:
    _cached_files = 0
    if not DirAccess.dir_exists_absolute(CACHE_DIR):
        return
    var d := DirAccess.open(CACHE_DIR)
    if d == null:
        return
    for name in d.get_files():
        if name.ends_with(".jpg"):
            _cached_files += 1

func _copy_bundled_cache() -> void:
    var root := DirAccess.open("res://tile_cache")
    if root == null:
        return
    for zdir in root.get_directories():
        var zd := DirAccess.open("res://tile_cache".path_join(zdir))
        if zd == null:
            continue
        for xdir in zd.get_directories():
            var xd := DirAccess.open("res://tile_cache".path_join(zdir).path_join(xdir))
            if xd == null:
                continue
            for file in xd.get_files():
                if not file.ends_with(".jpg"):
                    continue
                var y := int(file.get_basename())
                var z := int(zdir)
                var x := int(xdir)
                var dst := _path(z, x, y)
                if FileAccess.file_exists(dst):
                    continue
                var data := FileAccess.get_file_as_bytes("res://tile_cache".path_join(zdir).path_join(xdir).path_join(file))
                if data.is_empty():
                    continue
                var f := FileAccess.open(dst, FileAccess.WRITE)
                if f != null:
                    f.store_buffer(data)
                    f.close()

func latlon_to_tile(lat: float, lon: float, z: int) -> Vector3i:
    # Тайлы Яндекса — эллиптический Меркатор EPSG:3395 (не 3857!).
    # Со сферической формулой картинка сдвигается на ~19 км к северу.
    var n := pow(2.0, z)
    var x := int(floor((lon + 180.0) / 360.0 * n))
    var lat_rad := deg_to_rad(lat)
    var e := 0.0818191908426
    var es := e * sin(lat_rad)
    var merc_y := log(tan(PI * 0.25 + lat_rad * 0.5) * pow((1.0 - es) / (1.0 + es), e * 0.5))
    var y := int(floor((1.0 - merc_y / PI) / 2.0 * n))
    return Vector3i(clampi(x, 0, int(n) - 1), clampi(y, 0, int(n) - 1), z)

func prefetch_bbox(z: int = DEFAULT_ZOOM) -> void:
    if not enabled or offline:
        return
    var a := latlon_to_tile(WorldConfig.max_lat, WorldConfig.min_lon, z)
    var b := latlon_to_tile(WorldConfig.min_lat, WorldConfig.max_lon, z)
    for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
        for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
            queue_tile(z, x, y)

func set_offline(value: bool) -> void:
    offline = value
    if offline:
        _queue.clear()
        _queued.clear()
    status_changed.emit()
    print("TileService: offline=%s" % offline)

func get_status_text() -> String:
    if not enabled:
        return "Тайлы: офлайн-подложка (сеть отключена)"
    if offline:
        return "Тайлы: офлайн | в кэше %d" % _cached_files
    return "Тайлы: кэш %d | очередь %d | ошибок %d" % [_cached_files, _queue.size(), _failed]

func get_stats() -> Dictionary:
    return {
        "enabled": enabled,
        "offline": offline,
        "cached": _cached_files,
        "downloaded": _downloaded,
        "failed": _failed,
        "pending": _queue.size(),
        "memory": _memory.size()
    }
