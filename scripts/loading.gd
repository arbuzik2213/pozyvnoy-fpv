class_name Loading
extends CanvasLayer
## Загрузка: карта местности во весь экран, сектор развёртки, полоса и подсказка.

const TIPS := ["Связь слабеет с расстоянием, за домами и рядом с РЭБ.", "Сверху броня тоньше: заходи на технику с неба.", "Ниже 3.5 вольта на банку пора заканчивать вылет.",
	"Зависший дрон сбивают за секунды. Не стой на месте.", "Ветер сильнее на высоте, у земли тише.", "В селе и городе живут люди. Смотри, куда летишь."]
var _k := 0.0
var _show := 0.0
var _what: Label
var _c: Control
var _t := 0.0
var _map: ImageTexture
var _n := FastNoiseLite.new()
var _lines: Array[PackedVector2Array] = []

func _ready() -> void:
	layer = 9
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_STOP
	_c.draw.connect(_draw)
	add_child(_c)
	_n.seed = randi() % 900
	_n.frequency = 0.0022
	_n.fractal_octaves = 2
	# горизонтали: извилистые замкнутые линии вокруг вершин
	for h in 4:
		var o := Vector2(randf_range(0.1, 0.95), randf_range(0.05, 0.85)) * Vector2(1600, 800)
		for r in 9:
			var pts := PackedVector2Array()
			for a in 73:
				var d := Vector2.from_angle(a * TAU / 72.0)
				var p := o + d * (26.0 + r * 34.0)
				pts.append(p + d * _n.get_noise_2dv(p) * 120.0)
			_lines.append(pts)
	var t := Ui.label("СЛЕПАЯ ЗОНА", 54)
	t.position = Vector2(56, 44)
	_c.add_child(t)
	_what = Ui.label("", 20, Ui.ACC)
	_what.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_what.position += Vector2(56, -132)
	_c.add_child(_what)
	var tip := Ui.label(TIPS[randi() % TIPS.size()], 21, Ui.INK)
	tip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tip.position += Vector2(56, -56)
	_c.add_child(tip)

func step(what: String, k: float) -> void:
	if _what:
		_what.text = what
	_k = k

func _process(dt: float) -> void:
	_t += dt
	_show = lerpf(_show, _k, clampf(dt * 5.0, 0, 1))
	_c.queue_redraw()

func _draw() -> void:
	var s := _c.size
	_c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.045, 0.055, 0.047))
	for i in _lines.size():
		_c.draw_polyline(_lines[i], Color(0.20, 0.25, 0.19, 0.55 if i % 5 == 0 else 0.28), 1.6 if i % 5 == 0 else 1.0, true)
	for x in range(0, int(s.x), 110):
		_c.draw_line(Vector2(x, 0), Vector2(x, s.y), Color(1, 1, 1, 0.028))
	for y in range(0, int(s.y), 110):
		_c.draw_line(Vector2(0, y), Vector2(s.x, y), Color(1, 1, 1, 0.028))
	var o := Vector2(s.x * 0.70, s.y * 0.42)
	var r := s.y * 0.30
	for k in [0.33, 0.66, 1.0]:
		_c.draw_arc(o, r * k, 0, TAU, 80, Color(0.86, 0.62, 0.22, 0.22), 1.4, true)
	_c.draw_line(o - Vector2(r, 0), o + Vector2(r, 0), Color(0.86, 0.62, 0.22, 0.13))
	_c.draw_line(o - Vector2(0, r), o + Vector2(0, r), Color(0.86, 0.62, 0.22, 0.13))
	for i in 26:
		var a := _t * 1.6 - i * 0.03
		_c.draw_line(o, o + Vector2.from_angle(a) * r, Color(0.86, 0.62, 0.22, 0.30 * (1.0 - i / 26.0)), 2.0)
	for i in 7:
		var a := i * 2.4 + 0.5
		var p := o + Vector2.from_angle(a) * r * (0.25 + 0.1 * i)
		var fade := 1.0 - fposmod(_t * 1.6 - a, TAU) / TAU
		_c.draw_circle(p, 4.0, Color(0.95, 0.75, 0.35, fade * fade))
	var bar := Rect2(56, s.y - 98, s.x - 112, 8)
	_c.draw_rect(bar, Color(1, 1, 1, 0.10))
	_c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * _show, 8)), Ui.ACC)
	for i in range(1, 20):
		_c.draw_line(bar.position + Vector2(bar.size.x * i / 20.0, 0), bar.position + Vector2(bar.size.x * i / 20.0, 8), Color(0.045, 0.055, 0.047), 2.0)
