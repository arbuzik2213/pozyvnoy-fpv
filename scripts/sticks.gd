class_name Sticks
extends Control
## Два больших стика. Лёгкий режим: отпустил, и дрон висит. Плюс геймпад и клавиатура.

var R := 118.0
var out := Vector4.ZERO
var spring_throttle := true
var hint := ""            # lu ld lr ru: какой стик подсветить
var _thr := 0.5
var _t0 := 0.0
var _id := [-1, -1]
var _c := [Vector2.ZERO, Vector2.ZERO]
var _v := [Vector2.ZERO, Vector2.ZERO]
var _t := 0.0
var _sig := []
var hw := 0.0             # недавно двигали пульт или клавиши: экранные стики прячутся
var _key := Vector3.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	R = 118.0 * Game.stick_size

func reset() -> void:
	_thr = 0.5 if spring_throttle else 0.0
	_v = [Vector2.ZERO, Vector2.ZERO]

func _home(i: int) -> Vector2:
	return Vector2(R + 22.0, _sz().y - R - 22.0) if i == 0 else Vector2(_sz().x - R - 22.0, _sz().y - R - 22.0)

## Размер экрана в координатах интерфейса: не зависит от того, успел ли слой растянуться.
func _sz() -> Vector2:
	return get_viewport_rect().size

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position
		if e.pressed:
			var i := 0 if p.x < _sz().x * 0.5 else 1
			if _id[i] == -1 and p.y > _sz().y * 0.3:
				_id[i] = e.index
				# палец внутри стика: центр на месте, снаружи: стик переезжает под палец
				_c[i] = _home(i) if p.distance_to(_home(i)) < R * 0.5 else p
				_t0 = _thr
				_c[i] = p if i == 0 and not spring_throttle else _c[i]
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
				_v[i] = ((e.position - _c[i]) / (R * 0.8) * Game.sens).clamp(-Vector2.ONE, Vector2.ONE)
				if i == 0:
					if spring_throttle:
						_thr = 0.5 - _v[0].y * 0.5
					else:
						_thr = clampf(_t0 - (e.position.y - _c[0].y) / (R * 1.5) * Game.sens, 0.0, 1.0)

func _dead(x: float) -> float:
	return 0.0 if absf(x) < 0.08 else (x - signf(x) * 0.08) / 0.92

func _process(dt: float) -> void:
	_t += dt
	var o := Vector4(_dead(_v[1].x), _dead(-_v[1].y), _dead(_v[0].x), _thr)
	hw = maxf(hw - dt, 0.0)
	for j in Input.get_connected_joypads():
		if not Game.rc.is_empty() and Input.get_joy_guid(j) == str(Game.rc.get("guid", "")):
			# настоящий пульт: без мёртвых зон, газ как стоит стик
			var v := Rc.read(Game.rc, Rc.axes(j))
			o = Vector4(o.x + v.x, o.y + v.y, o.z + v.z, v.w)
			_thr = v.w
			hw = 3.0
			continue
		var gp := Vector3(_dead(Input.get_joy_axis(j, JOY_AXIS_RIGHT_X)), -_dead(Input.get_joy_axis(j, JOY_AXIS_RIGHT_Y)), _dead(Input.get_joy_axis(j, JOY_AXIS_LEFT_X)))
		o.x += gp.x
		o.y += gp.y
		o.z += gp.z
		var ly := _dead(Input.get_joy_axis(j, JOY_AXIS_LEFT_Y))
		if gp.length() + absf(ly) > 0.05:
			hw = 3.0
		if spring_throttle:
			if ly != 0.0:
				o.w = 0.5 - ly * 0.5
		else:
			_thr = clampf(_thr - ly * dt * 1.2, 0.0, 1.0)
			o.w = _thr
	# клавиши: плавный ход вместо рывка, Shift полный отклон
	var k := func(a: Key, b: Key) -> float: return float(Input.is_physical_key_pressed(b)) - float(Input.is_physical_key_pressed(a))
	var full := 1.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.65
	_key = _key.move_toward(Vector3(k.call(KEY_LEFT, KEY_RIGHT), k.call(KEY_DOWN, KEY_UP), k.call(KEY_A, KEY_D)) * full, dt * 4.5)
	o.x += _key.x
	o.y += _key.y
	o.z += _key.z
	var kt: float = k.call(KEY_S, KEY_W)
	if _key.length() + absf(kt) > 0.05:
		hw = 3.0
	if kt != 0.0:
		if spring_throttle:
			o.w = 0.5 + kt * 0.5
		else:
			_thr = clampf(_thr + kt * dt * 0.8, 0.0, 1.0)
			o.w = _thr
	out = o.clamp(Vector4(-1, -1, -1, 0), Vector4.ONE)
	modulate.a = move_toward(modulate.a, 0.0 if hw > 0.0 and _id == [-1, -1] else 1.0, dt * 3.0)
	var sig := [_v[0], _v[1], _id[0], _id[1], _thr, spring_throttle, _sz()]
	if hint != "" or sig != _sig:
		_sig = sig
		queue_redraw()

func _tri(c: Vector2, d: Vector2, s: float, col: Color) -> void:
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([c + d * s, c - d * s * 0.5 + n * s * 0.8, c - d * s * 0.5 - n * s * 0.8]), col)

func _draw() -> void:
	var font := get_theme_default_font()
	for i in 2:
		var c: Vector2 = _c[i] if _id[i] != -1 else _home(i)
		var hot := hint != "" and hint[0] == "lr"[i]
		var a := 0.5 if _id[i] != -1 else 0.3
		var col := Color(1, 1, 1, a)
		if hot:
			col = Color(1.0, 0.72, 0.2, 0.55 + 0.4 * sin(_t * 6.0))
		draw_circle(c, R, Color(0, 0, 0, 0.16))
		draw_arc(c, R, 0, TAU, 64, col, 3.0 if hot else 1.8, true)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_tri(c + d * (R - 17.0), d, 9.0, Color(col, a + 0.1))
		var names: Array = ["ВЫШЕ" if spring_throttle else "ГАЗ", "ВПЕРЁД"]
		var low: Array = ["НИЖЕ" if spring_throttle else "", "НАЗАД"]
		draw_string(font, c + Vector2(-60, -R + 44.0), tr(names[i]), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(1, 1, 1, a + 0.15))
		draw_string(font, c + Vector2(-60, R - 32.0), tr(low[i]), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(1, 1, 1, a + 0.15))
		var k: Vector2 = _v[i] * R * 0.62
		if i == 0 and not spring_throttle:
			k.y = (0.5 - _thr) * 2.0 * R * 0.62
		if hot and _id[i] == -1:
			var w := (0.5 + 0.5 * sin(_t * 3.0)) * R * 0.6
			var dir: Vector2 = {"lu": Vector2.UP, "ld": Vector2.DOWN, "lr": Vector2.RIGHT, "ru": Vector2.UP}[hint]
			k = dir * w
		draw_circle(c + k, 36.0, Color(1, 1, 1, a * 0.55))
		draw_arc(c + k, 36.0, 0, TAU, 36, Color(1, 1, 1, a + 0.25), 2.0, true)
