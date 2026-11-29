class_name Tuner
extends Node
## Радиоприёмник: частота 88–108, между станциями шипение. Играет и в меню, и в полёте.

const STATIONS := [[90.4, "Тихая волна", "calm"], [95.8, "Радио Дорога", "beat"], [101.6, "Классика", "classic"], [106.2, "Ночной эфир", "mix"]]
var freq := 90.4
var vol := 0.6
var on := false
var _music: AudioStreamPlayer
var _hiss: AudioStreamPlayer
var _files := {}
var _cur := -1
var _pos := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for s in STATIONS:
		_files[s[2]] = []
	for c in ["calm", "beat", "classic"]:
		for i in 6:
			var p := "res://assets/music/%s_%d.ogg" % [c, i]
			if ResourceLoader.exists(p):
				_files[c].append(p)
				_files["mix"].append(p)
	_files["mix"].reverse()
	_music = AudioStreamPlayer.new()
	_music.finished.connect(func() -> void: _play(1))
	add_child(_music)
	var d := PackedByteArray()
	d.resize(22050 * 2)
	for i in 22050:
		d.encode_s16(i * 2, randi_range(-9000, 9000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = d
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = 22050
	_hiss = AudioStreamPlayer.new()
	_hiss.stream = w
	add_child(_hiss)

func nearest() -> int:
	var b := 0
	for i in STATIONS.size():
		if absf(float(STATIONS[i][0]) - freq) < absf(float(STATIONS[b][0]) - freq):
			b = i
	return b

func clarity() -> float:
	return clampf(1.25 - absf(float(STATIONS[nearest()][0]) - freq) * 1.6, 0.0, 1.0)

func title() -> String:
	return str(STATIONS[nearest()][1]) if clarity() > 0.6 else "· · ·"

func _play(step: int) -> void:
	var list: Array = _files[STATIONS[_cur][2]]
	if list.is_empty():
		return
	_pos[_cur] = posmod(int(_pos.get(_cur, randi())) + step, list.size())
	_music.stream = load(list[_pos[_cur]])
	_music.play()

func set_on(v: bool) -> void:
	on = v
	if on:
		_hiss.play()
		_cur = -1
	else:
		_hiss.stop()
		_music.stop()

func _process(_dt: float) -> void:
	if not on:
		return
	var n := nearest()
	var c := clarity()
	if n != _cur and c > 0.0:
		_cur = n
		_play(0)
	_music.volume_db = linear_to_db(maxf(vol * c, 0.0001))
	_hiss.volume_db = linear_to_db(maxf(vol * (1.0 - c) * 0.35, 0.0001))
