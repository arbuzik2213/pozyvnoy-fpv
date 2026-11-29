class_name Sound
extends Node
## Синтезированные звуки: моторы, ветер, взрыв, выстрел, шипение связи, пищалка, рация.

const RATE := 22050
var _motor: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _hiss: AudioStreamPlayer
var _beep := 0.0

func _ready() -> void:
	_motor = _loop(_gen(1.0, func(t: float) -> float:
		var v := 0.0
		for i in 4:
			var f: float = [180.0, 183.0, 187.0, 178.0][i]
			v += sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.35 + sin(TAU * f * 4.0 * t) * 0.18 + sin(TAU * f * 7.0 * t) * 0.07
		return v * 0.16 + randf_range(-0.04, 0.04)))
	_wind = _loop(_noise(2.0, 0.06))
	_hiss = _loop(_noise(1.0, 0.9))

func _noise(sec: float, k: float) -> AudioStreamWAV:
	var s := [0.0]
	return _gen(sec, func(_t: float) -> float:
		s[0] += (randf_range(-1, 1) - s[0]) * k
		return s[0] * (2.2 if k < 0.2 else 0.4))

func _gen(sec: float, f: Callable) -> AudioStreamWAV:
	var n := int(sec * RATE)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		d.encode_s16(i * 2, int(clampf(f.call(float(i) / RATE), -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = d
	w.loop_end = n
	return w

func _loop(w: AudioStreamWAV) -> AudioStreamPlayer:
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = -80
	add_child(p)
	p.play()
	return p

static var _cache := {}
func one(id: String, db := 0.0, pitch := 1.0) -> void:
	if not _cache.has(id):
		var lp := [0.0]
		match id:
			"boom": _cache[id] = _gen(2.2, func(t: float) -> float:
				lp[0] += (randf_range(-1, 1) - lp[0]) * (0.5 * exp(-t * 3.0) + 0.02)
				return lp[0] * 3.0 * exp(-t * 2.0))
			"shot": _cache[id] = _gen(0.35, func(t: float) -> float:
				lp[0] += (randf_range(-1, 1) - lp[0]) * (0.7 * exp(-t * 18.0) + 0.05)
				return lp[0] * 1.6 * exp(-t * 14.0))
			"beep": _cache[id] = _gen(0.12, func(t: float) -> float: return signf(sin(TAU * 2700.0 * t)) * 0.22)
			"click": _cache[id] = _gen(0.05, func(t: float) -> float: return randf_range(-1, 1) * exp(-t * 130.0) * 0.5)
			"radio": _cache[id] = _gen(0.28, func(t: float) -> float: return randf_range(-1, 1) * 0.16 * (1.0 if t < 0.2 else 0.4) + sin(TAU * 1350.0 * t) * 0.10 * float(t < 0.08))
			_: _cache[id] = _gen(0.15, func(t: float) -> float: return randf_range(-1, 1) * exp(-t * 40.0))
	var p := AudioStreamPlayer.new()
	p.stream = _cache[id]
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

var _q: Array = []
var _vp: AudioStreamPlayer
## Реплика из кусочков: слова рации играют подряд.
func say(ids: Array, clear := true) -> void:
	if clear:
		_q.clear()
	elif not _q.is_empty() or (_vp and _vp.playing):
		return
	if _vp == null:
		_vp = AudioStreamPlayer.new()
		_vp.finished.connect(_voice)
		add_child(_vp)
	one("radio", -8.0)
	_q.append_array(ids)
	if clear or not _vp.playing:
		_voice()

func _voice() -> void:
	while not _q.is_empty():
		var p := "res://assets/voice/%s.ogg" % _q.pop_front()
		if ResourceLoader.exists(p):
			_vp.stream = load(p)
			_vp.volume_db = linear_to_db(maxf(Game.voice, 0.001)) + 3.0
			_vp.play()
			return

static func num(n: int) -> Array:
	var o := []
	if n >= 1000:
		o.append("k%d" % clampi(int(n / 1000.0), 1, 2))
	if n % 1000 >= 100:
		o.append("h%d" % int((n % 1000) / 100.0))
	return o if not o.is_empty() else ["near"]

func update(dt: float, d: Drone, loss: float, on: bool) -> void:
	var t := d.throttle_now() if d else 0.0
	_motor.volume_db = linear_to_db(clampf(t * 1.1, 0.0001, 0.8)) - 6.0 if on else -80.0
	_motor.pitch_scale = 0.55 + 1.5 * sqrt(maxf(t, 0.0)) + randf_range(-0.012, 0.012)
	var sp := d.linear_velocity.length() if d else 0.0
	_wind.volume_db = linear_to_db(clampf(sp / 45.0, 0.0001, 1.0)) - 8.0 if on else -80.0
	_hiss.volume_db = linear_to_db(clampf(loss * loss, 0.0001, 1.0)) - 10.0 if on else -80.0
	_beep -= dt
	if on and d and d.alive and d.cell_volts() < 3.35 and _beep <= 0.0:
		_beep = 0.6
		one("beep", -8.0)
