extends Node
## Общие данные: стороны, бригады, дроны, карты, погода, задания, сохранение.

const SAVE := "user://save.json"

const SIDES := {
	"ua": {"name": "Украина", "unit": "Силы беспилотных систем", "enemy": "ru", "color": Color(0.36, 0.55, 0.78)},
	"ru": {"name": "РФ", "unit": "Войска беспилотных систем", "enemy": "ua", "color": Color(0.72, 0.33, 0.28)},
}

# Бригады вымышлены: номера и названия изменены.
const BRIGADES := {
	"ua": [
		{"name": "193-я ОМБр «Чёрный Лес»", "about": "Больше дронов на вылет.", "drones": 2, "link": 1.0, "cap": 1.0},
		{"name": "441-й полк БПС «Стрижи»", "about": "Связь держится дальше.", "drones": 0, "link": 1.25, "cap": 1.0},
		{"name": "147-я ОМБр «Говерла»", "about": "Дольше живёт батарея.", "drones": 0, "link": 1.0, "cap": 1.25},
		{"name": "13-я ОШБр «Азимут»", "about": "Всего понемногу.", "drones": 1, "link": 1.1, "cap": 1.1},
	],
	"ru": [
		{"name": "105-я МСБр «Рубеж»", "about": "Больше дронов на вылет.", "drones": 2, "link": 1.0, "cap": 1.0},
		{"name": "Центр БПС «Меридиан»", "about": "Связь держится дальше.", "drones": 0, "link": 1.25, "cap": 1.0},
		{"name": "180-я ОБрМП «Прибой»", "about": "Дольше живёт батарея.", "drones": 0, "link": 1.0, "cap": 1.25},
		{"name": "176-я гв. ДШБр", "about": "Всего понемногу.", "drones": 1, "link": 1.1, "cap": 1.1},
	],
}

# mass кг, twr — тяга/вес, cap мА·ч, hover_a А в висении, cda м² (бок, верх, лоб), tau с, rate °/с
const DRONES := {
	"fpv7": {"name": "Шершень-7", "osd": "SHERSHEN7", "kind": "strike", "about": "Ударный FPV, 7 дюймов. Быстрый и вёрткий.",
		"mass": 1.75, "twr": 4.2, "cells": 6, "cap": 2600.0, "hover_a": 17.0, "cda": Vector3(0.020, 0.034, 0.017), "tau": 0.045, "rate": 560.0, "tilt": 26.0, "power": 1.0, "count": 4},
	"fpv10": {"name": "Молот-10", "osd": "MOLOT10", "kind": "strike", "about": "Тяжёлый ударный. Медленнее, бьёт сильнее.",
		"mass": 4.1, "twr": 3.0, "cells": 6, "cap": 6000.0, "hover_a": 34.0, "cda": Vector3(0.040, 0.070, 0.036), "tau": 0.085, "rate": 340.0, "tilt": 20.0, "power": 1.9, "count": 3},
	"bomber": {"name": "Сова-9", "osd": "SOVA9", "kind": "bomber", "about": "Сбросник: три заряда, камера вниз, возвращается.",
		"mass": 3.4, "twr": 2.8, "cells": 6, "cap": 7000.0, "hover_a": 27.0, "cda": Vector3(0.038, 0.060, 0.036), "tau": 0.08, "rate": 260.0, "tilt": -55.0, "power": 0.8, "count": 2},
	"recon": {"name": "Око-3", "osd": "OKO3", "kind": "recon", "about": "Разведчик: зум, метки, сам держит место.",
		"mass": 0.92, "twr": 2.2, "cells": 4, "cap": 5000.0, "hover_a": 9.0, "cda": Vector3(0.016, 0.026, 0.014), "tau": 0.05, "rate": 220.0, "tilt": -15.0, "power": 0.0, "count": 2},
}

const MAPS := {
	"fields": {"name": "Поля под Вербовым", "about": "Посадки, окопы, опорник в чистом поле.", "seed": 7, "relief": 16.0},
	"village": {"name": "Хутор Терновый", "about": "Разбитые хаты, дворы, куры. За хутором база.", "seed": 23, "relief": 20.0},
	"city": {"name": "Микрорайон Южный", "about": "Хрущёвки после боёв. Связь рвётся за домами.", "seed": 41, "relief": 8.0},
}

const WEATHER := {
	"clear": {"name": "Ясно", "wind": 2.0, "gust": 1.0, "rain": 0.0, "fog": 0.0006, "sun": 1.5, "sky": 1.0},
	"windy": {"name": "Ветер, облачно", "wind": 8.0, "gust": 5.0, "rain": 0.0, "fog": 0.0011, "sun": 0.75, "sky": 0.8},
	"rain": {"name": "Дождь", "wind": 6.0, "gust": 4.0, "rain": 1.0, "fog": 0.0026, "sun": 0.3, "sky": 0.5},
	"fog": {"name": "Туман", "wind": 1.0, "gust": 0.6, "rain": 0.0, "fog": 0.0075, "sun": 0.4, "sky": 0.6},
	"dusk": {"name": "Закат", "wind": 3.0, "gust": 2.0, "rain": 0.0, "fog": 0.0015, "sun": 0.9, "sky": 0.45},
}

const TASKS := {
	"hunt": {"name": "Охота на колонну", "about": "Сожги технику на марше."},
	"base": {"name": "Удар по базе", "about": "Уничтожь РЭБ и технику на опорнике."},
	"recon": {"name": "Разведка", "about": "Найди и отметь технику у базы."},
	"free": {"name": "Свободный вылет", "about": "Без задания. Летай и привыкай."},
}

var side := "ua"
var brigade := 0
var drone := "fpv7"
var map := "fields"
var weather := "clear"
var task := "hunt"
var acro := false
var quality := 1
var volume := 0.8
var xp := 0
var wins := 0
var sorties := 0
var last_result := {}
var autotest := ""

func _ready() -> void:
	load_save()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			autotest = a.substr(7)
		if a.begins_with("--map="):
			map = a.substr(6)
			task = {"fields": "hunt", "village": "base", "city": "hunt"}[map]
			weather = {"fields": "clear", "village": "dusk", "city": "rain"}[map]
	apply_volume()

func brig() -> Dictionary:
	return BRIGADES[side][brigade]

func enemy() -> String:
	return SIDES[side]["enemy"]

func rank() -> String:
	var r := ["Солдат", "Старший солдат", "Младший сержант", "Сержант", "Старшина", "Лейтенант", "Капитан"]
	return r[clampi(int(xp / 400.0), 0, r.size() - 1)]

func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))

func save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"side": side, "brigade": brigade, "drone": drone, "map": map,
			"weather": weather, "task": task, "acro": acro, "quality": quality, "volume": volume,
			"xp": xp, "wins": wins, "sorties": sorties}))

func load_save() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary:
		return
	side = d["side"] if SIDES.has(d.get("side", "")) else side
	brigade = clampi(int(d.get("brigade", 0)), 0, BRIGADES[side].size() - 1)
	drone = d["drone"] if DRONES.has(d.get("drone", "")) else drone
	map = d["map"] if MAPS.has(d.get("map", "")) else map
	weather = d["weather"] if WEATHER.has(d.get("weather", "")) else weather
	task = d["task"] if TASKS.has(d.get("task", "")) else task
	acro = bool(d.get("acro", acro))
	quality = int(d.get("quality", quality))
	volume = float(d.get("volume", volume))
	xp = int(d.get("xp", 0))
	wins = int(d.get("wins", 0))
	sorties = int(d.get("sorties", 0))
