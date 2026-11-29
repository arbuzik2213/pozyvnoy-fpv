class_name Sticks
extends Control
## Два стика как на пульте: левый газ/курс, правый тангаж/крен. Плюс геймпад и клавиатура.

const R := 92.0
var out := Vector4.ZERO
var spring_throttle := false
var show_pads := true
var _thr := 0.0
var _id := [-1, -1]
var _c := [Vector2.ZERO, Vector2.ZERO]
var _v := [Vector2.ZERO, Vector2.ZERO]
var _t0 := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func reset() -> void:
	_thr = 0.5 if spring_throttle else 0.0
	_v = [Vector2.ZERO, Vector2.ZERO]
	_id = [-1, -1]

func _home(i: int) -> Vector2:
	return Vector2(R + 48.0, size.y - R - 60.0) if i == 0 else Vector2(size.x - R - 48.0, size.y - R - 60.0)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position
		if e.pressed:
			var i := 0 if p.x < size.x * 0.5 else 1
			if _id[i] == -1 and p.y > size.y * 0.28:
				_id[i] = e.index
				_c[i] = p
				_t0 = _thr
				if i == 0 and not spring_throttle:
					# палец не сбивает уже выставленный газ
					_c[0] = p + Vector2(0, (_thr - 0.5) * 2.0 * R)
		else:
			for i in 2:
				if _id[i] == e.index:
					_id[i] = -1
					_v[i] = Vector2.ZERO
					if i == 0 and spring_throttle:
						_thr = 0.5
	elif e is InputEventScreenDrag:
		for i in 2:
			if _id[i] == e.index:
				_v[i] = ((e.position - _c[i]) / R).clamp(-Vector2.ONE, Vector2.ONE)
				if i == 0:
					_thr = clampf(0.5 - _v[0].y * 0.5, 0.0, 1.0)

func _dead(x: float) -> float:
	return 0.0 if absf(x) < 0.06 else (x - signf(x) * 0.06) / 0.94

func _process(dt: float) -> void:
	var o := Vector4(_dead(_v[1].x), _dead(-_v[1].y), _dead(_v[0].x), _thr)
	for j in Input.get_connected_joypads():
		o.x += _dead(Input.get_joy_axis(j, JOY_AXIS_RIGHT_X))
		o.y -= _dead(Input.get_joy_axis(j, JOY_AXIS_RIGHT_Y))
		o.z += _dead(Input.get_joy_axis(j, JOY_AXIS_LEFT_X))
		var ly := _dead(Input.get_joy_axis(j, JOY_AXIS_LEFT_Y))
		if spring_throttle:
			if ly != 0.0:
				o.w = 0.5 - ly * 0.5
		else:
			_thr = clampf(_thr - ly * dt * 1.2, 0.0, 1.0)
	var k := func(a: Key, b: Key) -> float: return float(Input.is_key_pressed(b)) - float(Input.is_key_pressed(a))
	o.x += k.call(KEY_LEFT, KEY_RIGHT) * 0.7
	o.y += k.call(KEY_DOWN, KEY_UP) * 0.7
	o.z += k.call(KEY_A, KEY_D) * 0.7
	var kt: float = k.call(KEY_S, KEY_W)
	if spring_throttle:
		if kt != 0.0:
			o.w = 0.5 + kt * 0.5
	else:
		_thr = clampf(_thr + kt * dt * 0.8, 0.0, 1.0)
	out = o.clamp(Vector4(-1, -1, -1, 0), Vector4.ONE)
	queue_redraw()

func _draw() -> void:
	if not show_pads:
		return
	for i in 2:
		var c: Vector2 = _c[i] if _id[i] != -1 else _home(i)
		var a := 0.34 if _id[i] != -1 else 0.16
		draw_rect(Rect2(c - Vector2.ONE * R, Vector2.ONE * R * 2.0), Color(1, 1, 1, a), false, 1.5)
		draw_line(c - Vector2(R, 0), c + Vector2(R, 0), Color(1, 1, 1, a * 0.4), 1.0)
		draw_line(c - Vector2(0, R), c + Vector2(0, R), Color(1, 1, 1, a * 0.4), 1.0)
		var k: Vector2 = _v[i] * R
		if i == 0:
			k.y = (0.5 - _thr) * 2.0 * R
		draw_circle(c + k, 25.0, Color(1, 1, 1, a * 0.7))
		draw_arc(c + k, 25.0, 0, TAU, 28, Color(1, 1, 1, a + 0.2), 1.5, true)
