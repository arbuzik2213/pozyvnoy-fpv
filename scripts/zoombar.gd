class_name ZoomBar
extends Control
## Шкала приближения разведчика: от 0.5x до 200x. Плюс и минус держат, по шкале можно вести пальцем.

signal changed(z: float)
const LO := 0.5
const HI := 200.0
var z := 1.0
var _hold := 0
var _drag := false
var tilt := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

func set_z(v: float) -> void:
	z = clampf(v, LO, HI)
	changed.emit(z)
	queue_redraw()

func _k() -> float:
	return log(z / LO) / log(HI / LO)

func _process(dt: float) -> void:
	if _hold != 0:
		set_z(z * pow(3.2, dt * _hold))

func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		_hold = 0
		_drag = false
		if e.pressed:
			if e.position.y < 56.0:
				_hold = 1
			elif e.position.y > size.y - 56.0:
				_hold = -1
			else:
				_drag = true
				_to(e.position.y)
	elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag:
		_to(e.position.y)
	accept_event()

func _to(y: float) -> void:
	var k := clampf(1.0 - (y - 66.0) / (size.y - 132.0), 0.0, 1.0)
	set_z(LO * pow(HI / LO, k))

func _draw() -> void:
	var c := Color(0.95, 0.97, 0.94)
	var x := size.x - 30.0
	for k in 2:
		var y := 28.0 if k == 0 else size.y - 28.0
		draw_rect(Rect2(x - 24, y - 24, 48, 48), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(x - 24, y - 24, 48, 48), c, false, 1.6)
		draw_line(Vector2(x - 11, y), Vector2(x + 11, y), c, 2.4)
		if k == 0:
			draw_line(Vector2(x, y - 11), Vector2(x, y + 11), c, 2.4)
	var a := 66.0
	var h := size.y - 132.0
	draw_line(Vector2(x, a), Vector2(x, a + h), Color(0, 0, 0, 0.6), 4.0)
	draw_line(Vector2(x, a), Vector2(x, a + h), c, 1.6)
	var f := ThemeDB.fallback_font
	for q in [0.5, 1.0, 2.0, 5.0, 10.0, 25.0, 50.0, 100.0, 200.0]:
		var y: float = a + h * (1.0 - log(q / LO) / log(HI / LO))
		draw_line(Vector2(x - 9, y), Vector2(x, y), c, 1.4)
		draw_string_outline(f, Vector2(x - 54, y + 5), str(q).trim_suffix(".0"), HORIZONTAL_ALIGNMENT_RIGHT, 40, 13, 4, Color(0, 0, 0, 0.8))
		draw_string(f, Vector2(x - 54, y + 5), str(q).trim_suffix(".0"), HORIZONTAL_ALIGNMENT_RIGHT, 40, 13, c)
	var my := a + h * (1.0 - _k())
	draw_colored_polygon(PackedVector2Array([Vector2(x + 3, my), Vector2(x + 18, my - 9), Vector2(x + 18, my + 9)]), Color(1.0, 0.8, 0.25))
	var t := ("%.1fx" if z < 10.0 else "%.0fx") % z
	draw_string_outline(f, Vector2(x - 120, my + 8), t, HORIZONTAL_ALIGNMENT_RIGHT, 62, 22, 6, Color(0, 0, 0, 0.9))
	draw_string(f, Vector2(x - 120, my + 8), t, HORIZONTAL_ALIGNMENT_RIGHT, 62, 22, Color(1.0, 0.85, 0.35))
