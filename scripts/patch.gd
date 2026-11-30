class_name Patch
extends Control
## Шеврон вымышленной бригады: щит, поле, знак. Рисуется кодом.

const LOOK := {
	"ua0": [Color(0.10, 0.20, 0.12), Color(0.78, 0.74, 0.58), "pine"], "ua1": [Color(0.10, 0.22, 0.34), Color(0.85, 0.87, 0.88), "bird"],
	"ua2": [Color(0.24, 0.25, 0.28), Color(0.72, 0.80, 0.84), "peak"], "ua3": [Color(0.28, 0.12, 0.10), Color(0.88, 0.72, 0.36), "compass"],
	"ru0": [Color(0.26, 0.17, 0.09), Color(0.86, 0.60, 0.26), "wall"], "ru1": [Color(0.20, 0.12, 0.26), Color(0.82, 0.80, 0.86), "globe"],
	"ru2": [Color(0.07, 0.19, 0.22), Color(0.78, 0.86, 0.86), "wave"], "ru3": [Color(0.15, 0.16, 0.18), Color(0.92, 0.78, 0.30), "bolt"]}
const MEAN := {
	"ua0": "Три сосны: бригада собрана в лесном краю. Тёмный щит: ночная работа.", "ua1": "Стриж: быстрый полёт. Синее поле: небо, за которое отвечает полк.",
	"ua2": "Две вершины: горная бригада. Верхняя линия: перевал, который она держит.", "ua3": "Роза ветров: идём туда, куда указан азимут. Красное поле: штурмовые отряды.",
	"ru0": "Стена: рубеж, с которого не отходят. Три ряда: три батальона.", "ru1": "Шар с меридианом: связь и дроны дальнего действия.",
	"ru2": "Волны: морской полк. Три гребня: три высадки.", "ru3": "Молния: десант падает быстро. Тёмное поле: грозовое небо."}
var key := "ua0"

func set_key(k: String) -> void:
	key = k
	queue_redraw()

func _draw() -> void:
	var l: Array = LOOK[key]
	var s := minf(size.x, size.y)
	var o := Vector2((size.x - s) * 0.5, 0)
	var pt := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var poly := func(a: Array, col: Color) -> void:
		var q := PackedVector2Array()
		for i in range(0, a.size(), 2):
			q.append(pt.call(a[i], a[i + 1]))
		draw_colored_polygon(q, col)
	var c: Color = l[1]
	var edge := [0.12, 0.04, 0.88, 0.04, 0.88, 0.52, 0.80, 0.72, 0.66, 0.87, 0.5, 0.97, 0.34, 0.87, 0.20, 0.72, 0.12, 0.52]
	poly.call(edge, l[0])
	var line := PackedVector2Array()
	for i in range(0, edge.size(), 2):
		line.append(pt.call(edge[i], edge[i + 1]))
	line.append(line[0])
	draw_polyline(line, c, maxf(s * 0.035, 1.5), true)
	var w := maxf(s * 0.045, 1.5)
	match l[2]:
		"pine":
			for a in [[0.5, 0.18, 1.0], [0.29, 0.34, 0.72], [0.71, 0.34, 0.72]]:
				for k in 3:
					var y: float = a[1] + k * 0.13 * a[2]
					var h: float = (0.08 + 0.04 * k) * a[2]
					poly.call([a[0], y, a[0] + h, y + 0.17 * a[2], a[0] - h, y + 0.17 * a[2]], c)
		"bird":
			poly.call([0.5, 0.26, 0.60, 0.42, 0.84, 0.36, 0.60, 0.54, 0.56, 0.72, 0.5, 0.62, 0.44, 0.72, 0.40, 0.54, 0.16, 0.36, 0.40, 0.42], c)
		"peak":
			poly.call([0.18, 0.66, 0.40, 0.28, 0.52, 0.48, 0.62, 0.36, 0.82, 0.66], c)
			draw_line(pt.call(0.24, 0.17), pt.call(0.76, 0.17), c, w)
		"compass":
			for k in 4:
				var d := Vector2.UP.rotated(k * PI * 0.5)
				poly.call([0.5 + d.x * 0.33, 0.47 + d.y * 0.33, 0.5 - d.y * 0.08, 0.47 + d.x * 0.08, 0.5 + d.y * 0.08, 0.47 - d.x * 0.08], c)
			draw_arc(pt.call(0.5, 0.47), s * 0.22, 0, TAU, 32, c, w * 0.6, true)
		"wall":
			for r in 3:
				for k in 3:
					draw_rect(Rect2(pt.call(0.2 + k * 0.205 + (0.0 if r % 2 == 0 else -0.04), 0.30 + r * 0.14), Vector2(0.17, 0.10) * s), c)
		"globe":
			draw_arc(pt.call(0.5, 0.45), s * 0.26, 0, TAU, 40, c, w, true)
			draw_line(pt.call(0.5, 0.15), pt.call(0.5, 0.75), c, w)
			draw_line(pt.call(0.24, 0.45), pt.call(0.76, 0.45), c, w * 0.6)
		"wave":
			for r in 3:
				var p := PackedVector2Array()
				for k in 25:
					p.append(pt.call(0.2 + 0.6 * k / 24.0, 0.30 + r * 0.16 + sin(k * 0.8) * 0.04))
				draw_polyline(p, c, w, true)
		"bolt":
			poly.call([0.56, 0.14, 0.32, 0.52, 0.48, 0.52, 0.40, 0.84, 0.68, 0.42, 0.52, 0.42], c)
