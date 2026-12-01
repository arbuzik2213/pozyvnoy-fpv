class_name Comms
extends Node
## Рация словами: написать или зажать «Говорить». Простые команды понимает сама игра, остальное нейросеть.
## Запись идёт только пока палец на кнопке; звук уходит на сервер за текстом и нигде не хранится.

var f: Node
var open := false
var log_: Array = []
var last_by := ""
var _http: HTTPRequest
var _vh: HTTPRequest
var _busy := false
var _layer: CanvasLayer
var _edit: LineEdit
var _list: Label
var _rec: AudioEffectRecord
var _mic: AudioStreamPlayer
var _t0 := 0
var _asked := ""

func start(flight: Node) -> void:
	f = flight
	_http = HTTPRequest.new()
	_vh = HTTPRequest.new()
	for h: HTTPRequest in [_http, _vh]:
		h.timeout = 14.0
		h.body_size_limit = 16384
		add_child(h)
	_http.request_completed.connect(_done)
	_vh.request_completed.connect(_heard)

# ---------- окно ----------
func toggle() -> void:
	if _layer == null:
		_build()
	open = not open
	_layer.visible = open
	if open:
		_show()
	else:
		_edit.release_focus()
	f.hold_still(open)
	if f._msg:
		f._msg.visible = not open

func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 7
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Ui.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(0.03, 0.04, 0.035, 0.9), Ui.ACC, 3))
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_left = -330
	p.offset_right = 330
	p.offset_top = 16
	p.offset_bottom = 300
	root.add_child(p)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 16
	v.offset_right = -16
	v.offset_top = 10
	v.offset_bottom = -12
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	_list = Ui.label("", 17)
	_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_list.clip_text = true
	v.add_child(_list)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	_edit = LineEdit.new()
	_edit.placeholder_text = tr("Скажи в рацию…")
	_edit.max_length = 200
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.custom_minimum_size = Vector2(0, 50)
	_edit.text_submitted.connect(func(_t: String) -> void: _send_edit())
	h.add_child(_edit)
	h.add_child(Ui.button("Отправить", _send_edit, true))
	var q := HBoxContainer.new()
	q.add_theme_constant_override("separation", 8)
	v.add_child(q)
	var sp := Ui.button("Говорить (держи)", func() -> void: pass)
	sp.button_down.connect(talk.bind(true))
	sp.button_up.connect(talk.bind(false))
	var cl := Ui.button("Закрыть", toggle)
	for b: Button in [sp, cl]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 50)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.add_child(b)

func _send_edit() -> void:
	var t := _edit.text.strip_edges()
	_edit.text = ""
	if t != "":
		say(t)

func _line(t: String) -> void:
	log_.append(t)
	if log_.size() > 6:
		log_.pop_front()
	_show()

func _show() -> void:
	if _list:
		_list.text = "\n".join(PackedStringArray(log_))

# ---------- голос ----------
## Микрофон включается при нажатии и выключается при отпускании.
func talk(on: bool) -> void:
	if on and not Game.ai:
		f._say("Включи «Нейросеть NPC» в настройках.")
		return
	if on:
		if OS.get_name() == "Android" and not "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
			OS.request_permission("RECORD_AUDIO")
			f._say("Разреши микрофон и нажми ещё раз.")
			return
		if _mic == null:
			var i := AudioServer.bus_count
			AudioServer.add_bus(i)
			AudioServer.set_bus_name(i, "Mic")
			AudioServer.set_bus_mute(i, true)
			_rec = AudioEffectRecord.new()
			AudioServer.add_bus_effect(i, _rec)
			_mic = AudioStreamPlayer.new()
			_mic.stream = AudioStreamMicrophone.new()
			_mic.bus = "Mic"
			add_child(_mic)
		_mic.play()
		_rec.set_recording_active(true)
		_t0 = Time.get_ticks_msec()
		f._say("Говори…")
	elif _rec and _rec.is_recording_active():
		var w := _rec.get_recording()
		_rec.set_recording_active(false)
		_mic.stop()
		if w == null or Time.get_ticks_msec() - _t0 < 350:
			f._say("Слишком коротко. Держи кнопку и говори.")
			return
		var lang: String = Game.lang
		_vh.cancel_request()
		if _vh.request_raw(Brain.URL + "/voice?lang=" + lang, ["content-type: audio/wav"], HTTPClient.METHOD_POST, pack(w)) != OK:
			f._say("Рация молчит. Напиши текстом.")
		else:
			f._say("Передаю…")

## Моно 16 кГц, не длиннее 12 секунд.
static func pack(w: AudioStreamWAV) -> PackedByteArray:
	var ch := 2 if w.stereo else 1
	var src := w.data
	var n := int(src.size() / (2.0 * ch))
	var step := w.mix_rate / 16000.0
	var m := mini(int(n / step), 16000 * 12)
	var pcm := PackedByteArray()
	pcm.resize(m * 2)
	for i in m:
		pcm.encode_s16(i * 2, src.decode_s16(int(i * step) * 2 * ch))
	var o := PackedByteArray()
	o.append_array("RIFF".to_ascii_buffer())
	o.resize(44)
	o.encode_u32(4, 36 + pcm.size())
	for a in [[8, "WAVE"], [12, "fmt "], [36, "data"]]:
		var b: PackedByteArray = str(a[1]).to_ascii_buffer()
		for k in 4:
			o[int(a[0]) + k] = b[k]
	o.encode_u32(16, 16)
	o.encode_u16(20, 1)
	o.encode_u16(22, 1)
	o.encode_u32(24, 16000)
	o.encode_u32(28, 32000)
	o.encode_u16(32, 2)
	o.encode_u16(34, 16)
	o.encode_u32(40, pcm.size())
	o.append_array(pcm)
	return o

func _heard(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var d: Variant = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		d = JSON.parse_string(body.get_string_from_utf8())
	if d is Dictionary and str(d.get("text", "")) != "":
		say(str(d["text"]))
	else:
		f._say("Не расслышал. Повтори или напиши текстом.")

# ---------- смысл ----------
const WORDS := {
	"drone": ["борт", "новый дрон", "дай дрон", "запрашиваю дрон", "request drone", "new drone"], "jam": ["рэб", "реб", "глуш", "jammer"], "arty": ["арт", "artillery"],
	"assault": ["где штурм", "where is the assault"], "target": ["где цель", "дай цель", "где враг", "где они", "target", "where are"], "home": ["домой", "закончить вылет", "go home"], "map": ["карт", "map"],
	"rear": ["с тыла", "сзади", "со спины", "за дом", "заходим с тыл", "в тыл", "from behind", "rear"], "turn": ["развор", "развернись", "обратно", "turn around", "назад идём"],
	"storm": ["в дом", "заход", "захожу", "штурм", "внутрь", "go in", "storm"], "grenade": ["гранат", "grenade"], "flank": ["обойд", "обход", "фланг", "сбоку", "слева", "справа", "flank"],
	"follow": ["за мной", "прикрой", "ко мне", "со мной", "иди сюда", "идите сюда", "пошли", "пойдём", "пойдем", "следуй", "follow", "cover me", "come here"],
	"push": ["вперёд", "вперед", "атак", "наступ", "давай", "push", "advance"], "back": ["назад", "отход", "отступ", "уходим", "fall back"], "hold": ["держ", "стоять", "стой", "жди", "на месте", "останов", "hold", "stay", "wait"],
	"medic": ["медик", "ранен", "помоги", "перевяж", "бинт", "medic", "help"], "support": ["поддерж", "дрон", "support"]}
const KINDS := {"fiber": ["оптовол", "нить", "fiber"], "fpv5": ["искр", "быстр", "fast"], "hunter": ["перехват", "ястреб", "hunter"], "fpv10": ["тяж", "молот", "heavy"], "bomber": ["сброс", "сова", "bomber"], "recon": ["развед", "око", "recon"], "fpv7": ["шершень", "обычн"]}
const PILOT := ["drone", "jam", "arty", "assault", "target", "home", "map", "storm", "flank", "push", "back", "hold"]
const STORM := ["medic", "target", "rear", "turn", "grenade", "follow", "flank", "back", "storm", "hold", "push", "arty", "support"]

static func parse(t: String, storm: bool) -> Array:
	var s := t.to_lower()
	var kind := ""
	for k: String in KINDS:
		for w: String in KINDS[k]:
			if kind == "" and s.contains(w):
				kind = k
	for a: String in (STORM if storm else PILOT):
		for w: String in WORDS[a]:
			if s.contains(w):
				return [a, kind]
	if not storm and kind != "" and s.contains("дрон"):
		return ["drone", kind]
	return ["none", ""]

var _who: Person             # с кем говорим; пусто — отряд или «Гнездо»
var _mode := "hq"            # hq командир, squad отряд, mate боец рядом
func say(t: String) -> void:
	_line(tr("Ты: ") + t)
	var p := parse(t, f.me != null)
	_asked = p[0]
	_who = null
	_mode = "hq"
	if f.me != null:
		f.me.feed(tr("Ты: ") + t)
		var s := t.to_lower()
		var all := false
		for w in ["всем", "все ", "отряд", "парни", "мужики", "клён", "клен", "ребят", "everyone", "squad"]:
			all = all or s.contains(w)
		if not (s.contains("гнездо") or s.contains("nest")):
			_who = null if all else f.mission.near_mate(9.0)
			_mode = "mate" if _who != null else "squad" if all or p[0] in Assault.ORDERS else "hq"
	if _mode == "mate":
		_to_mate(p[0], t)
		return
	if p[0] != "none":
		f.radio_act(p[0], p[1])
		if _mode == "squad":
			return
	ask(t, "storm" if f.me != null else "pilot")

## Один боец: поворачивается, отвечает и делает.
func _to_mate(a: String, t: String) -> void:
	_who.face_to(f.me.global_position)
	if a == "medic":
		if f.me.hp < 90.0 and f.me.alive:
			_who.speak("Сейчас перевяжу.")
			f.me._heal = 4.0
		else:
			_who.speak("Где раненый? Иду.")
	elif a in Assault.ORDERS:
		_who.order(a + "/free")
		_who.speak({"follow": "Иду за тобой.", "rear": "Понял, захожу с тыла.", "turn": "Разворачиваюсь, иду.", "hold": "Стою здесь.", "push": "Пошёл вперёд!", "flank": "Обхожу.", "back": "Отхожу.", "storm": "Захожу в дом!", "grenade": "Граната!"}[a])
	elif a == "target":
		_who.speak("Вон там, у дома." if f.assault.active else "Пока никого не вижу.")
	elif Game.ai and Game.autotest == "":
		ask(t, "mate")
	else:
		_who.speak(["Не понял, повтори.", "Потом поговорим.", "Угу."][randi() % 3])

func ask(t: String, role: String) -> void:
	if role == "cmd":
		if _busy:
			return
		_asked = ""
		_who = null
		_mode = "hq"
		f.brain.asked += 1
		if f.brain.asked > Brain.LIMIT:
			f.local_order()
			return
	if not Game.ai or Game.autotest != "" or _busy:
		if role != "cmd" and _asked == "none":
			reply("Гнездо: повтори короче.")
		return
	_busy = true
	var st: Dictionary = f.radio_state()
	if _http.request(Brain.URL, ["content-type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"v": 2, "role": {"cmd": "storm"}.get(role, role), "text": t.left(200), "state": st})) != OK:
		_busy = false

## Нейросеть иногда сбивается на иероглифы: такое не показываем.
static func clean(t: String) -> String:
	for i in t.length():
		var c := t.unicode_at(i)
		if (c >= 0x0590 and c < 0x1E00) or (c >= 0x2E80 and c < 0xFB00) or c >= 0xFF00:
			return ""
	return t.replace("\n", " ").replace("*", "").strip_edges().left(150)

func _done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	var d: Variant = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		d = JSON.parse_string(body.get_string_from_utf8())
	if not d is Dictionary:
		if _asked == "none":
			reply("Гнездо: связь рвётся, повтори.")
		elif _asked == "":
			f.local_order()
		return
	last_by = str(d.get("by", ""))
	var a := str(d.get("act", "none"))
	if _asked in ["none", ""] and a != "none" and _mode != "mate":
		f.radio_act(a, str(d.get("drone", "")))
	var s := clean(str(d.get("say", "")))
	if _mode == "mate":
		if is_instance_valid(_who):
			_who.speak(s if s != "" else "Угу.")
			if a in Assault.ORDERS:
				_who.order(a + "/free")
	elif s != "":
		reply(tr("Гнездо: ") + s)

func reply(t: String) -> void:
	_line(tr(t))
	f._say(t)
	f.sound.one("radio", -14.0)
	speak(tr(t).get_slice(":", 1))

static func speak(t: String) -> void:
	if Game.voice < 0.05 or Game.autotest != "" or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var v := DisplayServer.tts_get_voices_for_language(Game.lang)
	if v.size() > 0:
		DisplayServer.tts_speak(t, v[0], int(Game.voice * 70.0), 0.9, 1.1)
