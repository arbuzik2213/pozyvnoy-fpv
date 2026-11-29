class_name Tuner
extends Node
## Радиоприёмник: частота 88–108, между станциями шипение. Играет и в меню, и в полёте.

const STATIONS := [[89.6, "После боя", "ruins"], [93.8, "Костёр", "guitar"], [97.6, "Ночная смена", "lofi"], [101.4, "Тишина", "piano"], [105.6, "Мои песни", "mine"]]
const DIR := "user://music"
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
	for c in ["ruins", "guitar", "lofi", "piano"]:
		for i in 8:
			var p := "res://assets/music/%s_%d.ogg" % [c, i]
			if ResourceLoader.exists(p):
				_files[c].append(p)
	rescan()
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

## Свои песни лежат в папке игры; добавляются кнопкой «+ MP3» на приёмнике.
func rescan() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_files["mine"] = []
	for f in DirAccess.get_files_at(DIR):
		if f.get_extension().to_lower() in ["mp3", "ogg"]:
			_files["mine"].append(DIR + "/" + f)

func open_track(p: String) -> AudioStream:
	if p.begins_with("res://"):
		return load(p)
	return AudioStreamOggVorbis.load_from_file(p) if p.get_extension().to_lower() == "ogg" else AudioStreamMP3.load_from_file(p)

## Копирует выбранный файл к себе. Возвращает, сколько песен добавлено.
func add_files(paths: PackedStringArray) -> int:
	var n := 0
	for p in paths:
		var d := FileAccess.get_file_as_bytes(p)
		if d.size() < 2000:
			continue
		# формат по содержимому: имя из проводника Android бывает без расширения
		var ext := ""
		if d.slice(0, 4).get_string_from_ascii() == "OggS":
			ext = "ogg"
		elif d.slice(0, 3).get_string_from_ascii() == "ID3" or (d[0] == 0xFF and (d[1] & 0xE0) == 0xE0):
			ext = "mp3"
		else:
			continue
		var name_ := p.uri_decode().get_file().get_basename().validate_filename().right(48)
		var f := FileAccess.open("%s/%s_%d.%s" % [DIR, name_, Time.get_ticks_msec() % 100000, ext], FileAccess.WRITE)
		if f:
			f.store_buffer(d)
			f.close()
			n += 1
	rescan()
	if n > 0:
		freq = 105.6
		set_on(true)
	return n

func remove(p: String) -> void:
	if _music.playing and _cur >= 0 and STATIONS[_cur][2] == "mine":
		_music.stop()
		_cur = -1
	DirAccess.remove_absolute(p)
	rescan()

func mine() -> Array:
	return _files["mine"]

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
		_music.stop()
		return
	_pos[_cur] = posmod(int(_pos.get(_cur, randi())) + step, list.size())
	var st := open_track(list[_pos[_cur]])
	if st:
		if st is AudioStreamOggVorbis or st is AudioStreamMP3:
			st.loop = false
		_music.stream = st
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
	_music.volume_db = linear_to_db(maxf(vol * vol * c, 0.0001))
	_hiss.volume_db = linear_to_db(maxf(vol * (1.0 - c) * 0.35, 0.0001))
