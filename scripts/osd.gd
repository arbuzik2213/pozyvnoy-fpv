class_name Osd
extends Control
## OSD как в аналоговых FPV: крупные белые символы с чёрной обводкой на сетке 30x16.

const GL := {
	"0": "0E11131519110E", "1": "040C040404040E", "2": "0E11010204081F", "3": "0E11010601110E", "4": "02060A121F0202",
	"5": "1F101E0101110E", "6": "0E10101E11110E", "7": "1F010204040808", "8": "0E11110E11110E", "9": "0E11110F01010E",
	"A": "0E11111F111111", "B": "1E11111E11111E", "C": "0E11101010110E", "D": "1E11111111111E", "E": "1F10101E10101F",
	"F": "1F10101E101010", "G": "0E11101711110F", "H": "1111111F111111", "I": "0E04040404040E", "J": "0101010101110E",
	"K": "11121418141211", "L": "1010101010101F", "M": "111B1515111111", "N": "11191513111111", "O": "0E11111111110E",
	"P": "1E11111E101010", "Q": "0E11111115120D", "R": "1E11111E141211", "S": "0F10100E01011E", "T": "1F040404040404",
	"U": "1111111111110E", "V": "11111111110A04", "W": "11111115151B11", "X": "11110A040A1111", "Y": "11110A04040404",
	"Z": "1F01020408101F", ":": "00040000040000", ".": "00000000000C0C", "-": "0000000E000000", "/": "01010204081010",
	"v": "0000110A0A0400", "a": "000E11111F1111", "m": "00001A15151500", "%": "19190204081313", "!": "04040404040004",
}
const ICONS := {
	"sig": [0, 1, 1, 5, 5, 21, 85, 85], "sat": [64, 224, 78, 14, 14, 18, 33, 64], "fly": [219, 219, 24, 126, 24, 60, 219, 195],
	"bat0": [24, 126, 66, 66, 66, 66, 66, 126], "bat1": [24, 126, 66, 66, 66, 66, 126, 126], "bat2": [24, 126, 66, 66, 126, 126, 126, 126],
	"bat3": [24, 126, 126, 126, 126, 126, 126, 126], "lq": [132, 138, 138, 138, 228, 1, 5, 21],
}

var d := {}
var warn := ""
var noise := 0.0
var mark := Vector2.INF
var mark_txt := ""
var cracked := false
var _crack: Array = []
var _tx := {}
var _t := 0.0
var _acc := 0.0
var _cell := Vector2(32, 36)
var _org := Vector2.ZERO

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in GL:
		var rows := []
		for r in 7:
			rows.append(str(GL[k]).substr(r * 2, 2).hex_to_int())
		_tx[k] = _bake(rows, 5)
	for k in ICONS:
		_tx[k] = _bake(ICONS[k], 8)

func _bake(rows: Array, w: int) -> ImageTexture:
	# 2 пикселя на точку, обводка 1 пиксель
	var im := Image.create(w * 2 + 2, rows.size() * 2 + 2, false, Image.FORMAT_RGBA8)
	for step in 2:
		for r in rows.size():
			for c in w:
				if int(rows[r]) & (1 << (w - 1 - c)):
					if step == 0:
						im.fill_rect(Rect2i(c * 2, r * 2, 4, 4), Color(0, 0, 0, 0.9))
					else:
						im.fill_rect(Rect2i(c * 2 + 1, r * 2 + 1, 2, 2), Color(0.96, 0.97, 0.95))
	return ImageTexture.create_from_image(im)

func _process(dt: float) -> void:
	_t += dt
	# OSD обновляется 20 раз в секунду, как настоящий
	_acc += dt
	if _acc > 0.05:
		_acc = 0.0
		queue_redraw()

func _put(p: Vector2, k: String) -> void:
	if _tx.has(k):
		var t: ImageTexture = _tx[k]
		draw_texture_rect(t, Rect2(p, t.get_size() * _cell.y / 22.0), false)

func text(col: float, row: float, s: String) -> void:
	for i in s.length():
		# при плохой связи символы пропадают и прыгают
		if noise > 0.35 and randf() < (noise - 0.35) * 0.35:
			continue
		var x := randf_range(-14, 14) if noise > 0.6 and randf() < 0.08 else 0.0
		_put(_org + Vector2(col + i, row) * _cell + Vector2(x, 0), s[i])

func ctext(row: float, s: String) -> void:
	text(15.0 - s.length() * 0.5, row, s)

func icon(col: float, row: float, k: String) -> void:
	_put(_org + Vector2(col, row) * _cell, k)

func _draw() -> void:
	if d.is_empty():
		return
	var w := minf(size.x, size.y * 1.5)
	_org = Vector2((size.x - w) * 0.5 + w * 0.04, size.y * 0.05)
	_cell = Vector2(w * 0.93 / 30.0, size.y * 0.92 / 16.0)
	text(1, 1, "R:%d:%d" % [d["ch"], d["mw"]])
	text(24.6, 2.2, "%dKMH" % int(d["speed"]))
	icon(0.8, 10.0, "sig")
	text(2.4, 10.0, "%d" % d["rssi"])
	icon(0.8, 11.2, "lq")
	text(2.4, 11.2, "%d:%02d" % [d["rate"], d["lq"]])
	if d["cell"] > 3.4 or fmod(_t, 0.6) < 0.4:
		icon(0.8, 12.4, "bat%d" % clampi(int(ceil(float(d["bat"]) * 3.0)), 0, 3))
		text(2.4, 12.4, "%.2fv" % d["cell"])
	text(2.4, 13.6, "%.2fa" % d["amps"])
	icon(22.6, 11.2, "sat")
	text(24.4, 11.2, "%d" % d["sats"])
	text(22.6, 12.4, d["mode"])
	icon(22.4, 13.6, "fly")
	text(24.0, 13.6, "%02d:%02d" % [int(d["time"] / 60.0), int(d["time"]) % 60])
	ctext(13.6, d["name"])
	text(24.6, 1, "%dm" % int(d["alt"]))
	text(1, 2.2, d["extra"])
	_arrow(d["home_dir"])
	text(14.4, 1, "%dm" % int(d["home"]))
	_cross()
	if mark != Vector2.INF:
		var r := _cell.y * 0.55
		for k in 2:
			var col := Color(0, 0, 0, 0.8) if k == 0 else Color(1.0, 0.80, 0.25)
			var wd := 5.0 if k == 0 else 2.4
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				draw_polyline(PackedVector2Array([mark + c * r - Vector2(c.x, 0) * r * 0.55, mark + c * r, mark + c * r - Vector2(0, c.y) * r * 0.55]), col, wd)
		for i in mark_txt.length():
			_put(mark + Vector2((i - mark_txt.length() * 0.5) * _cell.x * 0.8, r * 1.25), mark_txt[i])
	if cracked:
		_draw_crack()
	if warn != "" and fmod(_t, 0.7) < 0.48:
		ctext(9.4, warn)

func _arrow(a: float) -> void:
	var c := _org + Vector2(13.5, 1.4) * _cell
	var r := _cell.y * 0.42
	var f := Vector2(sin(a), -cos(a))
	var n := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([c + f * r, c - f * r * 0.8 + n * r * 0.7, c - f * r * 0.3, c - f * r * 0.8 - n * r * 0.7])
	draw_colored_polygon(pts, Color.WHITE)
	pts.append(pts[0])
	draw_polyline(pts, Color.BLACK, 1.6)

func _cross() -> void:
	var c := size * 0.5
	var s := _cell.y / 14.0
	for k in 2:
		var col := Color(0, 0, 0, 0.85) if k == 0 else Color(0.96, 0.97, 0.95)
		var pts := PackedVector2Array([c + Vector2(0, -4) * s, c + Vector2(4, 0) * s, c + Vector2(0, 4) * s, c + Vector2(-4, 0) * s, c + Vector2(0, -4) * s])
		draw_polyline(pts, col, 4.6 if k == 0 else 2.0)
		var q := s * (1.4 if k == 0 else 0.8)
		for o in [Vector2(7, 0), Vector2(9.6, 0), Vector2(12.2, 0), Vector2(-7, 0), Vector2(-9.6, 0), Vector2(-12.2, 0), Vector2(0, 7), Vector2(0, -7)]:
			draw_rect(Rect2(c + o * s - Vector2.ONE * q, Vector2.ONE * q * 2.0), col)

## Треснувшая линза: лучи от точки удара.
func _draw_crack() -> void:
	if _crack.is_empty():
		for i in 11:
			var pts := PackedVector2Array([Vector2(0.66, 0.36)])
			var a := i * TAU / 11.0 + randf() * 0.4
			for k in 7:
				a += randf_range(-0.35, 0.35)
				pts.append(pts[-1] + Vector2.from_angle(a) * Vector2(0.05, 0.08) * randf_range(0.6, 1.5))
			_crack.append(pts)
	for l: PackedVector2Array in _crack:
		var q := PackedVector2Array()
		for p in l:
			q.append(p * size)
		draw_polyline(q, Color(0, 0, 0, 0.5), 3.0)
		draw_polyline(q, Color(0.9, 0.95, 1.0, 0.55), 1.2)
