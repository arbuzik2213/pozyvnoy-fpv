class_name Dial
extends Control
## Лицевая панель приёмника: шкала частот и две крутилки, настройка и громкость.

var t: Tuner
var _drag := -1
var _last := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(620, 330)
	t = Game.tuner

func _c(i: int) -> Vector2:
	return Vector2(size.x * (0.36 if i == 0 else 0.80), size.y * 0.66)

func _r(i: int) -> float:
	return 92.0 if i == 0 else 62.0

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		_drag = -1
		if e.pressed:
			for i in 2:
				if e.position.distance_to(_c(i)) < _r(i) + 30.0:
					_drag = i
					_last = (e.position - _c(i)).angle()
		else:
			Game.save()
	elif e is InputEventMouseMotion and _drag >= 0:
		var a: float = (e.position - _c(_drag)).angle()
		var d := angle_difference(_last, a)
		_last = a
		if _drag == 0:
			t.freq = clampf(t.freq + d * 1.3, 88.0, 108.0)
		else:
			t.vol = clampf(t.vol + d * 0.2, 0.0, 1.0)

func _process(_dt: float) -> void:
	queue_redraw()

func _knob(i: int, a: float, name_: String) -> void:
	var c := _c(i)
	var r := _r(i)
	draw_circle(c + Vector2(4, 7), r + 2.0, Color(0, 0, 0, 0.45))
	draw_circle(c, r, Color(0.085, 0.085, 0.08))
	for k in 40:
		var d := Vector2.from_angle(k * TAU / 40.0 + a)
		draw_line(c + d * (r - 8.0), c + d * r, Color(0.20, 0.20, 0.18), 3.0)
	draw_circle(c, r * 0.74, Color(0.16, 0.16, 0.145))
	draw_arc(c, r * 0.74, PI * 1.05, PI * 1.7, 30, Color(0.36, 0.35, 0.31), 2.0, true)
	var d0 := Vector2.from_angle(a - PI * 0.5)
	draw_line(c + d0 * r * 0.34, c + d0 * r * 0.68, Ui.ACC, 5.0)
	draw_string(get_theme_default_font(), c + Vector2(-80, r + 24.0), tr(name_), HORIZONTAL_ALIGNMENT_CENTER, 160, 15, Ui.DIM)

func _draw() -> void:
	var f := get_theme_default_font()
	var w := size.x - 20.0
	var lit := Color(0.95, 0.78, 0.42) if t.on else Color(0.36, 0.33, 0.26)
	draw_rect(Rect2(10, 4, w, 78), Color(0.10, 0.085, 0.05) if t.on else Color(0.05, 0.05, 0.045))
	for k in range(0, 101):
		var x := 24.0 + (w - 28.0) * k / 100.0
		var big := k % 10 == 0
		draw_line(Vector2(x, 72), Vector2(x, 54.0 if big else 63.0), lit * Color(1, 1, 1, 0.8 if big else 0.4), 2.0 if big else 1.0)
		if big:
			draw_string(f, Vector2(x - 20, 48), str(88 + int(k / 5.0)), HORIZONTAL_ALIGNMENT_CENTER, 40, 14, lit)
	var nx := 24.0 + (w - 28.0) * (t.freq - 88.0) / 20.0
	draw_line(Vector2(nx, 8), Vector2(nx, 80), Color(0.95, 0.25, 0.12), 3.0)
	draw_string(f, Vector2(24, 28), "%.1f МГц   %s" % [t.freq, tr(t.title()) if t.on else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, lit)
	_knob(0, (t.freq - 98.0) / 1.3, "НАСТРОЙКА")
	_knob(1, (t.vol - 0.5) * 5.0, "ГРОМКОСТЬ")
