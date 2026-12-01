extends Node
## Общие данные: стороны, бригады, дроны, карты, погода, задания, сохранение.

const SAVE := "user://save.json"

# Стороны и бригады вымышлены. Внутренние имена a и b.
const SIDES := {
	"ua": {"name": "Ардения", "enemy": "ru", "band": "Свои: зелёные и голубые повязки"},
	"ru": {"name": "Велгрот", "enemy": "ua", "band": "Свои: оранжевые и белые повязки"},
}

const BRIGADES := {
	"ua": [
		{"name": "5-я бригада «Чёрный лес»", "about": "Дроны: больше бортов на вылет.", "drones": 2, "link": 1.0, "cap": 1.0},
		{"name": "Полк дронов «Стрижи»", "about": "Разведка: связь дальше, метки ценнее.", "drones": 0, "link": 1.25, "cap": 1.0},
		{"name": "12-я горная «Перевал»", "about": "Дальние вылеты: батарея живёт дольше.", "drones": 0, "link": 1.0, "cap": 1.25},
		{"name": "Штурмовая «Азимут»", "about": "Штурм: больше бойцов и жизней.", "drones": 1, "link": 1.1, "cap": 1.1},
	],
	"ru": [
		{"name": "8-я бригада «Рубеж»", "about": "Дроны: больше бортов на вылет.", "drones": 2, "link": 1.0, "cap": 1.0},
		{"name": "Центр «Меридиан»", "about": "Разведка: связь дальше, метки ценнее.", "drones": 0, "link": 1.25, "cap": 1.0},
		{"name": "Морской полк «Прибой»", "about": "Дальние вылеты: батарея живёт дольше.", "drones": 0, "link": 1.0, "cap": 1.25},
		{"name": "Десантная «Гроза»", "about": "Штурм: больше бойцов и жизней.", "drones": 1, "link": 1.1, "cap": 1.1},
	],
}

# fx, fz — зеркало дорог и баз; ground/season — вид земли; pines — доля елей
const MAPS := {
	"delta": {"name": "Дельта полей", "about": "Поля, село, микрорайон", "seed": 23, "relief": 18.0, "fx": 1.0, "fz": 1.0, "snow": 0.0, "dry": 0.0, "pines": 0.2, "rows": 3, "groves": 12},
	"ridge": {"name": "Лесной хребет", "about": "Холмы и еловые леса", "seed": 71, "relief": 52.0, "fx": -1.0, "fz": 1.0, "snow": 0.0, "dry": 0.0, "pines": 0.8, "rows": 2, "groves": 46},
	"steppe": {"name": "Сухая степь", "about": "Открыто и жарко, укрытий мало", "seed": 133, "relief": 10.0, "fx": 1.0, "fz": -1.0, "snow": 0.0, "dry": 1.0, "pines": 0.0, "rows": 3, "groves": 4},
	"winter": {"name": "Белая зима", "about": "Снег, большой город", "seed": 207, "relief": 24.0, "fx": -1.0, "fz": -1.0, "snow": 1.0, "dry": 0.0, "pines": 0.65, "rows": 4, "groves": 24},
}

# mass кг, twr — тяга/вес, cap мА·ч, hover_a А в висении, cda м² (бок, верх, лоб), tau с, rate °/с
const DRONES := {
	"fpv7": {"name": "Шершень-7", "osd": "SHERSHEN7", "kind": "strike", "about": "Ударный FPV, 7 дюймов. Быстрый и вёрткий.",
		"mass": 1.75, "twr": 4.2, "cells": 6, "cap": 2600.0, "hover_a": 17.0, "cda": Vector3(0.020, 0.034, 0.017), "tau": 0.045, "rate": 560.0, "tilt": 26.0, "power": 1.0, "count": 8},
	"fpv5": {"name": "Искра-5", "osd": "ISKRA5", "kind": "strike", "about": "Лёгкий и самый быстрый. Заряд слабый.",
		"mass": 0.82, "twr": 6.2, "cells": 6, "cap": 1500.0, "hover_a": 8.5, "cda": Vector3(0.010, 0.018, 0.0085), "tau": 0.032, "rate": 720.0, "tilt": 32.0, "power": 0.6, "count": 8},
	"fiber": {"name": "Нить-8", "osd": "NIT8", "kind": "strike", "about": "На оптоволокне: помех и РЭБ не боится, катушка 2 км.", "fiber": 2000.0,
		"mass": 2.6, "twr": 3.4, "cells": 6, "cap": 4200.0, "hover_a": 24.0, "cda": Vector3(0.028, 0.046, 0.024), "tau": 0.06, "rate": 420.0, "tilt": 20.0, "power": 1.2, "count": 5},
	"hunter": {"name": "Ястреб", "osd": "YASTREB", "kind": "strike", "about": "Перехватчик: догоняет чужие дроны, подрывается рядом.", "prox": 3.0,
		"mass": 1.2, "twr": 5.4, "cells": 6, "cap": 2100.0, "hover_a": 12.0, "cda": Vector3(0.012, 0.022, 0.010), "tau": 0.036, "rate": 620.0, "tilt": 30.0, "power": 0.7, "count": 6},
	"fpv10": {"name": "Молот-10", "osd": "MOLOT10", "kind": "strike", "about": "Тяжёлый ударный. Медленнее, бьёт сильнее.",
		"mass": 4.1, "twr": 3.0, "cells": 6, "cap": 6000.0, "hover_a": 34.0, "cda": Vector3(0.040, 0.070, 0.036), "tau": 0.085, "rate": 340.0, "tilt": 20.0, "power": 1.9, "count": 6},
	"bomber": {"name": "Сова-9", "osd": "SOVA9", "kind": "bomber", "about": "Сбросник: три заряда, камера вниз, возвращается.",
		"mass": 3.4, "twr": 2.8, "cells": 6, "cap": 7000.0, "hover_a": 27.0, "cda": Vector3(0.038, 0.060, 0.036), "tau": 0.08, "rate": 260.0, "tilt": -55.0, "power": 0.8, "count": 4},
	"recon": {"name": "Око-3", "osd": "OKO3", "kind": "recon", "about": "Разведчик: зум, метки, сам держит место.",
		"mass": 0.92, "twr": 2.2, "cells": 4, "cap": 5000.0, "hover_a": 9.0, "cda": Vector3(0.016, 0.026, 0.014), "tau": 0.05, "rate": 220.0, "tilt": -15.0, "power": 0.0, "count": 4},
}


const WEATHER := {
	"clear": {"name": "Ясно", "wind": 2.0, "gust": 1.0, "rain": 0.0, "fog": 0.0006, "sun": 1.5, "sky": 1.0},
	"windy": {"name": "Ветер, облачно", "wind": 8.0, "gust": 5.0, "rain": 0.0, "fog": 0.0011, "sun": 0.75, "sky": 0.8},
	"rain": {"name": "Дождь", "wind": 6.0, "gust": 4.0, "rain": 1.0, "fog": 0.0026, "sun": 0.3, "sky": 0.5},
	"fog": {"name": "Туман", "wind": 1.0, "gust": 0.6, "rain": 0.0, "fog": 0.0075, "sun": 0.4, "sky": 0.6},
	"dusk": {"name": "Закат", "wind": 3.0, "gust": 2.0, "rain": 0.0, "fog": 0.0015, "sun": 0.9, "sky": 0.45},
}


var side := "ua"
var brigade := 0
var drone := "fpv7"
var weather := "clear"
var map := "delta"
var tuner: Tuner
var mode := 0            # 0 лёгкое, 1 угол, 2 акро
var tutorial_done := false
var tutorial_now := false
var quality := 1
var volume := 0.8
var voice := 1.0
var sens := 1.0
var stick_size := 1.0
var noise := 1.0
var lang := "ru"
var fps_cap := 1          # 0 30, 1 45, 2 60
var show_fps := true
var xp := 0
var wins := 0
var sorties := 0
var ai := true
var role := "pilot"      # pilot оператор, storm штурмовик
var rc := {}              # калибровка пульта
var last_result := {}
var autotest := ""

func _ready() -> void:
	tuner = Tuner.new()
	add_child(tuner)
	get_tree().quit_on_go_back = false
	if not FileAccess.file_exists(SAVE):
		_first_run()
	load_save()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			autotest = a.substr(7)
			lang = "ru"
			map = {"dusk": "ridge", "rain": "steppe", "windy": "winter"}.get(autotest, "delta")
			if autotest == "soak_ru":
				side = "ru"
			if autotest.begins_with("map_"):
				map = autotest.substr(4)
			weather = {"dusk": "dusk", "rain": "clear", "windy": "windy"}.get(autotest, "clear")
	apply_volume()
	Lang.apply(lang)
	apply_video(true)

## Первый запуск: графика по памяти и ядрам, язык по телефону.
func _first_run() -> void:
	var gb := float(OS.get_memory_info().get("physical", 0)) / 1073741824.0
	quality = 0 if (gb > 0.5 and gb < 5.0) or OS.get_processor_count() < 6 else 1
	fps_cap = 0 if quality == 0 else 1
	show_fps = false
	lang = "ru" if OS.get_locale_language() in ["ru", "uk", "be", "kk"] else "en"

func brig() -> Dictionary:
	return BRIGADES[side][brigade]

func enemy() -> String:
	return SIDES[side]["enemy"]

## Понижение: на звание ниже, опыт на начало этого звания.
func demote() -> void:
	xp = maxi(int(mini(xp, 2799) / 400.0) - 1, 0) * 400

func rank() -> String:
	var r := ["Солдат", "Старший солдат", "Младший сержант", "Сержант", "Старшина", "Лейтенант", "Капитан"]
	return r[clampi(int(xp / 400.0), 0, r.size() - 1)]

func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))

func save() -> void:
	var f := FileAccess.open(SAVE + ".tmp", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"side": side, "brigade": brigade, "drone": drone,
			"weather": weather, "map": map, "rf": tuner.freq, "rv": tuner.vol, "ron": tuner.on, "mode": mode, "tut": tutorial_done, "quality": quality, "volume": volume, "voice": voice, "sens": sens, "stick": stick_size, "noise": noise, "lang": lang, "fps": fps_cap, "showfps": show_fps,
			"ai": ai, "role": role, "rc": rc, "xp": xp, "wins": wins, "sorties": sorties}))
		f.close()
		DirAccess.rename_absolute(SAVE + ".tmp", SAVE)

func load_save() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary:
		return
	side = d["side"] if SIDES.has(d.get("side", "")) else side
	brigade = clampi(int(d.get("brigade", 0)), 0, BRIGADES[side].size() - 1)
	drone = d["drone"] if DRONES.has(d.get("drone", "")) else drone
	weather = d["weather"] if WEATHER.has(d.get("weather", "")) else weather
	mode = clampi(int(d.get("mode", 0)), 0, 2)
	tutorial_done = bool(d.get("tut", false))
	quality = clampi(int(d.get("quality", quality)), 0, 2)
	volume = float(d.get("volume", volume))
	fps_cap = clampi(int(d.get("fps", 1)), 0, 2)
	show_fps = bool(d.get("showfps", true))
	map = d["map"] if MAPS.has(d.get("map", "")) else map
	tuner.freq = clampf(float(d.get("rf", 90.4)), 88, 108)
	tuner.vol = clampf(float(d.get("rv", 0.6)), 0, 1)
	if bool(d.get("ron", false)):
		tuner.set_on.call_deferred(true)
	voice = float(d.get("voice", 1.0))
	sens = float(d.get("sens", 1.0))
	stick_size = float(d.get("stick", 1.0))
	noise = float(d.get("noise", 1.0))
	lang = "en" if d.get("lang", "ru") == "en" else "ru"
	role = "storm" if d.get("role", "") == "storm" else "pilot"
	ai = bool(d.get("ai", true))
	rc = d["rc"] if d.get("rc") is Dictionary and Rc.ok(d["rc"]) else {}
	xp = int(d.get("xp", 0))
	wins = int(d.get("wins", 0))
	sorties = int(d.get("sorties", 0))

## Частота и разрешение 3D. В меню всегда 30 кадров: батарея важнее.
func apply_video(menu: bool) -> void:
	Engine.max_fps = 30 if menu else [30, 45, 60][fps_cap]
	var v := get_tree().root
	v.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if quality == 0 and not menu else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = scale3d([900.0, 1080.0, 1200.0][quality] if menu else [620.0, 900.0, 1200.0][quality])
	v.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality] if not menu else Viewport.MSAA_4X
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality == 0 and not menu else Viewport.SCREEN_SPACE_AA_DISABLED
	v.mesh_lod_threshold = [6.0, 3.5, 2.0][quality]

## Доля от экрана, чтобы 3D рисовалось примерно в h строк.
func scale3d(h: float) -> float:
	var w := get_tree().root
	var real := float(w.size.y) if w.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS else 720.0
	return clampf(h / maxf(real, 1.0), 0.3, 1.0)

var _lo: Loading
## Экран загрузки живёт над сценами: появляется сразу по нажатию и держится до готовности.
func show_loading() -> void:
	_lo = Loading.new()
	get_tree().root.add_child(_lo)
	_lo.step("Гружу модели", 0.0)

func take_loading() -> Loading:
	if not is_instance_valid(_lo):
		_lo = Loading.new()
		get_tree().root.add_child.call_deferred(_lo)
	return _lo
