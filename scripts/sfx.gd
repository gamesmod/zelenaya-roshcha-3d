extends Node
## Процедурные звуки игры: все эффекты синтезируются при запуске,
## сторонние аудиофайлы не нужны. Пул из 16 проигрывателей.

const RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _ambient: AudioStreamPlayer

func _ready() -> void:
    _build_streams()
    for i in range(16):
        var p := AudioStreamPlayer.new()
        p.name = "Voice%d" % i
        add_child(p)
        _players.append(p)
    _ambient = AudioStreamPlayer.new()
    _ambient.name = "Ambient"
    _ambient.stream = _streams["wind"]
    _ambient.volume_db = -22.0
    _ambient.autoplay = true
    add_child(_ambient)
    _ambient.play()

func _build_streams() -> void:
    _streams["swing"] = _wav(_gen_whoosh(0.24, 0.12, 0.7))
    _streams["throw"] = _wav(_gen_whoosh(0.18, 0.06, 0.35))
    _streams["hit"] = _wav(_gen_hit())
    _streams["splat"] = _wav(_gen_splat())
    _streams["damage"] = _wav(_gen_damage())
    _streams["defeat"] = _wav(_gen_defeat())
    _streams["wave"] = _wav(_gen_chime(0.9))
    _streams["victory"] = _wav(_gen_victory())
    _streams["click"] = _wav(_gen_click())
    _streams["step"] = _wav(_gen_step())
    _streams["bird"] = _wav(_gen_bird())
    _streams["wind"] = _wav(_gen_wind(), true)

func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
    if not _streams.has(sound):
        return
    for p in _players:
        if not p.playing:
            p.stream = _streams[sound]
            p.volume_db = volume_db
            p.pitch_scale = pitch
            p.play()
            return
    # Все заняты — берём первый.
    var p0 := _players[0]
    p0.stream = _streams[sound]
    p0.volume_db = volume_db
    p0.pitch_scale = pitch
    p0.play()

func play_at(sound: String, world_pos: Vector3, listener_pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
    var d := world_pos.distance_to(listener_pos)
    var atten := -20.0 * log(maxf(d, 1.0) / 6.0) / log(10.0)
    play(sound, volume_db + clampf(atten, -34.0, 6.0), pitch)

func _wav(samples: PackedFloat32Array, looped: bool = false) -> AudioStreamWAV:
    var bytes := PackedByteArray()
    bytes.resize(samples.size() * 2)
    for i in range(samples.size()):
        var v := int(clampf(samples[i], -1.0, 1.0) * 32000.0)
        bytes.encode_s16(i * 2, v)
    var s := AudioStreamWAV.new()
    s.format = AudioStreamWAV.FORMAT_16_BITS
    s.mix_rate = RATE
    s.stereo = false
    s.data = bytes
    if looped:
        s.loop_mode = AudioStreamWAV.LOOP_FORWARD
        s.loop_begin = 0
        s.loop_end = samples.size()
    return s

func _gen_whoosh(dur: float, attack: float, level: float) -> PackedFloat32Array:
    var n := int(dur * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var lp := 0.0
    var hp := 0.0
    var prev := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        var env := sin(PI * clampf(t / attack, 0.0, 1.0)) * pow(1.0 - t, 1.4)
        var noise := randf() * 2.0 - 1.0
        lp += 0.18 * (noise - lp)
        hp = lp - prev + 0.92 * hp
        prev = lp
        out[i] = hp * env * level
    return out

func _gen_hit() -> PackedFloat32Array:
    var n := int(0.11 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var phase := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        var freq := 1100.0 - 650.0 * t
        phase += TAU * freq / RATE
        var env := exp(-7.0 * t)
        out[i] = (sin(phase) * 0.55 + (randf() * 2.0 - 1.0) * 0.35 * (1.0 - t)) * env
    return out

func _gen_splat() -> PackedFloat32Array:
    var n := int(0.26 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var lp := 0.0
    var phase := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        lp += 0.12 * ((randf() * 2.0 - 1.0) - lp)
        phase += TAU * (190.0 - 90.0 * t) / RATE
        var env := exp(-6.5 * t)
        out[i] = (lp * 0.7 + sin(phase) * 0.35) * env
    return out

func _gen_damage() -> PackedFloat32Array:
    var n := int(0.34 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var phase := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        phase += TAU * (95.0 - 30.0 * t) / RATE
        var env := exp(-5.0 * t)
        var crunch := (randf() * 2.0 - 1.0) * 0.25 * exp(-14.0 * t)
        out[i] = (sin(phase) * 0.75 + crunch) * env
    return out

func _gen_defeat() -> PackedFloat32Array:
    var n := int(0.55 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var phase := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        var freq := 640.0 * pow(0.28, t)
        phase += TAU * freq / RATE
        var env := sin(PI * clampf(t * 1.15, 0.0, 1.0)) * (1.0 - t * 0.4)
        var sq := signf(sin(phase)) * 0.25
        out[i] = (sin(phase) * 0.5 + sq + (randf() * 2.0 - 1.0) * 0.08) * env
    return out

func _gen_chime(dur: float) -> PackedFloat32Array:
    var n := int(dur * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(n)
        var env := exp(-3.2 * t)
        out[i] = (sin(TAU * 660.0 * t * dur) * 0.35 + sin(TAU * 880.0 * t * dur) * 0.28) * env
    return out

func _gen_victory() -> PackedFloat32Array:
    var dur := 1.6
    var n := int(dur * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var notes := [523.25, 659.25, 783.99, 1046.5]
    for i in range(n):
        var t := float(i) / RATE
        var v := 0.0
        for k in range(notes.size()):
            var start := 0.16 * k
            if t < start:
                continue
            var lt := t - start
            var env := exp(-2.2 * lt) * minf(lt * 40.0, 1.0)
            v += sin(TAU * notes[k] * lt) * 0.16 * env
        out[i] = v
    return out

func _gen_click() -> PackedFloat32Array:
    var n := int(0.06 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(n)
        out[i] = sin(TAU * 1200.0 * t * 0.06) * exp(-20.0 * t) * 0.5
    return out

func _gen_step() -> PackedFloat32Array:
    var n := int(0.09 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        lp += 0.08 * ((randf() * 2.0 - 1.0) - lp)
        out[i] = lp * exp(-12.0 * t) * 0.7
    return out

func _gen_bird() -> PackedFloat32Array:
    var n := int(0.22 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var phase := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        var freq := 2300.0 + 900.0 * sin(TAU * 5.0 * t)
        phase += TAU * freq / RATE
        out[i] = sin(phase) * sin(PI * t) * 0.22
    return out

func _gen_wind() -> PackedFloat32Array:
    var n := int(4.0 * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var lp := 0.0
    var lp2 := 0.0
    for i in range(n):
        var t := float(i) / float(n)
        var noise := randf() * 2.0 - 1.0
        lp += 0.015 * (noise - lp)
        lp2 += 0.05 * (lp - lp2)
        var swell := 0.7 + 0.3 * sin(TAU * t * 2.0)
        out[i] = lp2 * 1.8 * swell
    return out
