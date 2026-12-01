class_name IconBtn
extends Control
## Круглая кнопка со значком. Ловит свой палец сама: можно стрелять, целиться и бежать одновременно.

signal down
signal up
signal drag(v: Vector2)
var icon := "fire"
var on := false
var hint := ""
var _id := -1

func make(i: String, s: float) -> IconBtn:
	icon = i
	custom_minimum_size = Vector2.ONE * s
	size = Vector2.ONE * s
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self

## Вызывает владелец. Возвращает true, если касание забрала кнопка.
func touch(e: InputEvent) -> bool:
	if not is_visible_in_tree():
		if _id >= 0:
			_id = -1
			up.emit()
		return false
	if e is InputEventScreenTouch:
		if e.pressed and _id < 0 and e.position.distance_to(global_position + size * 0.5) < size.x * 0.56:
			_id = e.index
			down.emit()
			queue_redraw()
			return true
		if not e.pressed and e.index == _id:
			_id = -1
			up.emit()
			queue_redraw()
			return true
	elif e is InputEventScreenDrag and e.index == _id:
		drag.emit(e.relative)
		return true
	return false

func _draw() -> void:
	var c := size * 0.5
	var r := size.x * 0.5
	var held := _id >= 0 or on
	draw_circle(c, r, Color(0.04, 0.045, 0.04, 0.42))
	draw_circle(c, r - 2.0, Color(1.0, 0.72, 0.25, 0.30) if held else Color(0.5, 0.52, 0.48, 0.14))
	draw_arc(c, r - 1.5, 0, TAU, 48, Color(1, 0.8, 0.4, 0.9) if held else Color(1, 1, 1, 0.5), 1.8, true)
	var w := Color(1, 1, 1, 0.94)
	var k := r * 0.5
	var t := maxf(r * 0.07, 2.0)
	var ln := func(a: Vector2, b: Vector2) -> void: draw_line(c + a * k, c + b * k, w, t, true)
	var pl := func(a: Array) -> void:
		var p := PackedVector2Array()
		for q: Vector2 in a:
			p.append(c + q * k)
		draw_colored_polygon(p, w)
	match icon:
		"fire":
			for i in 3:
				var x := -0.62 + i * 0.62
				pl.call([Vector2(x - 0.2, 0.8), Vector2(x - 0.2, -0.2), Vector2(x, -0.9), Vector2(x + 0.2, -0.2), Vector2(x + 0.2, 0.8)])
		"aim":
			draw_arc(c, k * 0.72, 0, TAU, 32, w, t, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				ln.call(d * 0.4, d * 1.1)
			draw_circle(c, t, w)
		"reload":
			pl.call([Vector2(-0.35, -0.9), Vector2(0.25, -0.9), Vector2(0.35, 0.0), Vector2(0.65, 0.85), Vector2(0.05, 1.0), Vector2(-0.28, 0.1)])
		"nade":
			draw_circle(c + Vector2(0, k * 0.25), k * 0.62, w)
			pl.call([Vector2(-0.2, -0.3), Vector2(-0.2, -0.75), Vector2(0.2, -0.75), Vector2(0.2, -0.3)])
			ln.call(Vector2(0.1, -0.75), Vector2(0.75, -0.5))
			ln.call(Vector2(0.75, -0.5), Vector2(0.8, 0.0))
		"crouch":
			draw_circle(c + Vector2(0.1, -0.6) * k, k * 0.25, w)
			ln.call(Vector2(0.05, -0.35), Vector2(-0.35, 0.25))
			ln.call(Vector2(-0.35, 0.25), Vector2(0.4, 0.25))
			ln.call(Vector2(0.4, 0.25), Vector2(0.3, 0.9))
			ln.call(Vector2(-0.35, 0.25), Vector2(-0.7, 0.85))
			ln.call(Vector2(0.0, -0.15), Vector2(0.7, -0.1))
		"radio":
			pl.call([Vector2(-0.4, -0.3), Vector2(0.4, -0.3), Vector2(0.4, 1.0), Vector2(-0.4, 1.0)])
			ln.call(Vector2(-0.3, -0.3), Vector2(-0.3, -1.1))
			draw_rect(Rect2(c + Vector2(-0.25, -0.1) * k, Vector2(0.5, 0.35) * k), Color(0.1, 0.12, 0.1))
		"mic":
			draw_circle(c + Vector2(0, -0.6) * k, k * 0.3, w)
			pl.call([Vector2(-0.3, -0.6), Vector2(0.3, -0.6), Vector2(0.3, 0.1), Vector2(-0.3, 0.1)])
			draw_circle(c + Vector2(0, 0.1) * k, k * 0.3, w)
			draw_arc(c + Vector2(0, 0.05) * k, k * 0.6, 0.0, PI, 20, w, t, true)
			ln.call(Vector2(0, 0.65), Vector2(0, 1.0))
		"map":
			for i in 3:
				var x := -0.9 + i * 0.6
				var d := 0.18 if i % 2 == 0 else -0.18
				pl.call([Vector2(x, -0.65 + d), Vector2(x + 0.52, -0.65 - d), Vector2(x + 0.52, 0.65 - d), Vector2(x, 0.65 + d)])
		"menu":
			for y in [-0.5, 0.0, 0.5]:
				ln.call(Vector2(-0.75, y), Vector2(0.75, y))
		"med":
			pl.call([Vector2(-0.25, -0.8), Vector2(0.25, -0.8), Vector2(0.25, 0.8), Vector2(-0.25, 0.8)])
			pl.call([Vector2(-0.8, -0.25), Vector2(0.8, -0.25), Vector2(0.8, 0.25), Vector2(-0.8, 0.25)])
		"cam":
			pl.call([Vector2(-0.8, -0.5), Vector2(0.8, -0.5), Vector2(0.8, 0.6), Vector2(-0.8, 0.6)])
			draw_circle(c + Vector2(0.15, 0.05) * k, k * 0.42, Color(0.1, 0.12, 0.1))
			draw_circle(c + Vector2(0.15, 0.05) * k, k * 0.22, w)
		"hand":
			pl.call([Vector2(-0.45, 0.0), Vector2(0.45, 0.0), Vector2(0.4, 0.9), Vector2(-0.3, 0.9)])
			for i in 4:
				var x := -0.36 + i * 0.24
				ln.call(Vector2(x, 0.0), Vector2(x, -0.75 + absf(i - 1.5) * 0.12))
			ln.call(Vector2(-0.4, 0.4), Vector2(-0.8, -0.05))
	if hint != "":
		var f := ThemeDB.fallback_font
		draw_string_outline(f, Vector2(size.x - 24, size.y - 2), hint, HORIZONTAL_ALIGNMENT_RIGHT, 24, 16, 5, Color.BLACK)
		draw_string(f, Vector2(size.x - 24, size.y - 2), hint, HORIZONTAL_ALIGNMENT_RIGHT, 24, 16, Color(1, 0.86, 0.5))
