class_name House
extends RefCounted
## Сельский дом: кирпич или штукатурка, рамы с переплётом, крыша со свесами, крыльцо, труба,
## цоколь уходит глубоко в землю. Часть домов повреждена: дыры в крыше, выбитые окна, копоть.

var _st := {}
var _r := RandomNumberGenerator.new()

var _far := false
static var cols := {}       # вариант -> коробки столкновений
var _boxes: Array = []
static func make(seed_: int, far := false) -> ArrayMesh:
	var h := House.new()
	h._far = far
	var m := h._build(seed_)
	if not far:
		cols[seed_] = h._boxes
	return m

func _s(k: String) -> SurfaceTool:
	if not _st.has(k):
		var t := SurfaceTool.new()
		t.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[k] = t
	return _st[k]

func _quad(k: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var st := _s(k)
	var n := (c - a).cross(b - a).normalized()
	for v in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_tangent(Plane(1, 0, 0, 1) if absf(n.x) < 0.9 else Plane(0, 0, 1, 1))
		st.add_vertex(v)

func _box(k: String, p: Vector3, s: Vector3, b := Basis.IDENTITY) -> void:
	# издалека рисуются только крупные части
	if _far and (k in ["inner", "shelf", "frame", "trim", "shut", "wood", "metal", "floor"] or s.length() < 1.6):
		return
	if not k in ["frame", "trim", "metal", "dark", "shut"]:
		_boxes.append([p, s, b])
	var e := s * 0.5
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg * e[ax]
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = e[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = e[(ax + 2) % 3] * sg
			_quad(k, p + b * (n - u + v), p + b * (n + u + v), p + b * (n + u - v), p + b * (n - u - v))

## Стена с проёмами. dir — вдоль стены, out — наружу. Проём: [центр, ширина, низ, высота, вид].
func _wall(o: Vector3, dir: Vector3, out: Vector3, l: float, h: float, holes: Array, dmg: float) -> void:
	var b := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
	var x := 0.0
	for q in holes:
		var a: float = q[0] - q[1] * 0.5
		var z: float = q[0] + q[1] * 0.5
		_box("wall", o + dir * (x + a) * 0.5 + Vector3(0, h * 0.5, 0), Vector3(a - x, h, 0.32), b)
		if q[2] > 0.01:
			_box("wall", o + dir * q[0] + Vector3(0, q[2] * 0.5, 0), Vector3(q[1], q[2], 0.32), b)
		var top: float = h - q[2] - q[3]
		_box("wall", o + dir * q[0] + Vector3(0, h - top * 0.5, 0), Vector3(q[1], top, 0.32), b)
		var c: Vector3 = o + dir * q[0] + Vector3(0, q[2] + q[3] * 0.5, 0)
		if q[4] == "door":
			# половина дверей распахнута внутрь
			if _r.randf() < 0.55:
				_box("wood", c - dir * (q[1] * 0.5) - out * (q[1] * 0.5 + 0.1), Vector3(0.06, q[3], q[1]), b)
			else:
				_box("wood", c - out * 0.02, Vector3(q[1], q[3], 0.06), b)
			_box("frame", c + out * 0.13 + Vector3(0, q[3] * 0.5 + 0.05, 0), Vector3(q[1] + 0.24, 0.12, 0.1), b)
			for sx: float in [-0.5, 0.5]:
				_box("frame", c + out * 0.13 + dir * (sx * (q[1] + 0.12)), Vector3(0.12, q[3], 0.1), b)
			_box("frame", c + out * 0.03 + dir * q[1] * 0.36, Vector3(0.04, 0.16, 0.05), b)
		else:
			var broken := _r.randf() < maxf(dmg, 0.3)
			if not broken or _far:
				_box("dark" if broken else "glass", c - out * 0.07, Vector3(q[1], q[3], 0.04), b)
			for sx: float in ([-0.5, 0.5] if broken else [-0.5, 0.0, 0.5]):
				_box("frame", c - out * 0.03 + dir * sx * (q[1] - 0.06), Vector3(0.06, q[3], 0.06), b)
			for sy: float in ([-0.5, 0.5] if broken else [-0.5, 0.18, 0.5]):
				_box("frame", c - out * 0.03 + Vector3(0, sy * (q[3] - 0.06), 0), Vector3(q[1], 0.06, 0.06), b)
			# наличник и подоконник
			for sx: float in [-0.5, 0.5]:
				_box("trim", c + out * 0.17 + dir * sx * (q[1] + 0.14), Vector3(0.14, q[3] + 0.2, 0.05), b)
			for sy: float in [-0.5, 0.5]:
				_box("trim", c + out * 0.17 + Vector3(0, sy * (q[3] + 0.14), 0), Vector3(q[1] + 0.34, 0.14, 0.05), b)
			_box("trim", c + out * 0.22 - Vector3(0, q[3] * 0.5 + 0.08, 0), Vector3(q[1] + 0.3, 0.05, 0.2), b)
			if _r.randf() < 0.3:
				for sx: float in [-1.0, 1.0]:
					_box("shut", c + out * 0.2 + dir * sx * (q[1] * 0.78), Vector3(q[1] * 0.5, q[3], 0.04), b)
		x = z
	_box("wall", o + dir * (x + l) * 0.5 + Vector3(0, h * 0.5, 0), Vector3(l - x, h, 0.32), b)

func _build(seed_: int) -> ArrayMesh:
	_r.seed = seed_
	var w := _r.randf_range(7.5, 12.0)
	var d := _r.randf_range(6.0, 8.0)
	var h := _r.randf_range(2.7, 3.1) * (2.0 if seed_ % 5 == 4 else 1.0)
	var dmg := [0.0, 0.1, 0.75, 0.25][seed_ % 4] as float
	var base := 0.5
	var hw := w * 0.5
	var hd := d * 0.5
	_box("stone", Vector3(0, base * 0.5 - 1.75, 0), Vector3(w + 0.3, base + 3.5, d + 0.3))
	_box("floor", Vector3(0, base + 0.02, 0), Vector3(w - 0.2, 0.06, d - 0.2))
	# внутри: перегородка с проёмом, стол, кровать, шкаф
	_box("inner", Vector3(-w * 0.08, base + h * 0.5, -d * 0.31), Vector3(0.16, h, d * 0.36))
	_box("inner", Vector3(-w * 0.08, base + h * 0.5, d * 0.31), Vector3(0.16, h, d * 0.36))
	_box("floor", Vector3(0, base + minf(h, 3.1) + 0.02, 0), Vector3(w - 0.2, 0.06, d - 0.2))
	_box("shelf", Vector3(w * 0.22, base + 0.75, -d * 0.2), Vector3(1.3, 0.06, 0.8))
	_box("shelf", Vector3(w * 0.22, base + 0.37, -d * 0.2), Vector3(0.12, 0.72, 0.5))
	_box("shelf", Vector3(-w * 0.36, base + 0.25, -d * 0.2), Vector3(0.95, 0.45, 2.0))
	_box("shelf", Vector3(-w * 0.14, base + 0.95, d * 0.34), Vector3(0.5, 1.9, 1.1))
	var wins := func(l: float, n: int, door: bool) -> Array:
		var a := []
		for fl in 1:
			for i in n:
				var c := l * (i + 0.5) / n
				a.append([c, 0.95, 0.0, 2.1, "door"] if door and i == n - 1 else [c, 1.15, 0.9, 1.35, "win"])
		return a
	var n := int(w / 2.7)
	_wall(Vector3(-hw, base, hd), Vector3.RIGHT, Vector3.BACK, w, h, wins.call(w, n, true), dmg)
	_wall(Vector3(-hw, base, -hd), Vector3.RIGHT, Vector3.FORWARD, w, h, wins.call(w, n, false), dmg)
	_wall(Vector3(hw, base, -hd), Vector3.BACK, Vector3.RIGHT, d, h, wins.call(d, 2, false), dmg)
	_wall(Vector3(-hw, base, -hd), Vector3.BACK, Vector3.LEFT, d, h, wins.call(d, 2, false), dmg)
	# углы и карниз
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box("trim", Vector3(sx * hw, base + h * 0.5, sz * hd), Vector3(0.42, h, 0.42))
	_box("trim", Vector3(0, base + h - 0.08, 0), Vector3(w + 0.5, 0.18, d + 0.5))
	# крыша: две плоскости из полос, у битого дома часть полос провалилась, видны стропила
	var rise := d * _r.randf_range(0.38, 0.52)
	var y0 := base + h
	var ov := 0.55
	var hole := _r.randf_range(0.25, 0.75)
	var strips := 12
	for sz: float in [-1.0, 1.0]:
		var dir := Vector3(0, -rise, sz * hd).normalized()
		var ln := Vector2(hd, rise).length() + ov
		var up := Vector3(0, hd, sz * rise).normalized()
		for i in strips:
			var fx := (i + 0.5) / strips
			var cut := 0.0
			if dmg > 0.5 and absf(fx - hole) < 0.22 and sz > 0.0:
				cut = _r.randf_range(0.3, 0.8)
			elif dmg > 0.2 and _r.randf() < 0.06:
				cut = 0.2
			var x := lerpf(-hw - 0.45, hw + 0.45, fx)
			var sw := (w + 0.9) / strips + 0.01
			var a := ln * cut
			var mid := Vector3(x, y0 + rise, 0) + dir * (a + ln) * 0.5 + up * 0.09
			_box("roof", mid, Vector3(sw, 0.09, ln - a), Basis(Vector3.RIGHT, up, dir * -1.0 if Vector3.RIGHT.cross(up).dot(dir) < 0.0 else dir))
		for i in 8:
			var x := lerpf(-hw + 0.2, hw - 0.2, i / 7.0)
			_box("wood", Vector3(x, y0 + rise, 0) + dir * ln * 0.5 - up * 0.03, Vector3(0.1, 0.14, ln), Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)))
	_box("ridge", Vector3(0, y0 + rise + 0.13, 0), Vector3(w + 0.9, 0.12, 0.34))
	for sx: float in [-1.0, 1.0]:
		var a := Vector3(sx * (hw + 0.02), y0, hd)
		var b := Vector3(sx * (hw + 0.02), y0, -hd)
		var c := Vector3(sx * (hw + 0.02), y0 + rise, 0)
		var st := _s("gable")
		for v in ([a, c, b] if sx > 0.0 else [b, c, a]):
			st.set_normal(Vector3(sx, 0, 0))
			st.set_tangent(Plane(0, 0, 1, 1))
			st.add_vertex(v)
		_box("frame", Vector3(sx * (hw + 0.05), y0 + rise * 0.42, 0), Vector3(0.08, 0.8, 0.7))
		_box("dark", Vector3(sx * (hw + 0.08), y0 + rise * 0.42, 0), Vector3(0.06, 0.62, 0.52))
	var cx := _r.randf_range(-0.25, 0.25) * w
	_box("brick", Vector3(cx, y0 + rise + 0.1, d * 0.12), Vector3(0.62, 1.9, 0.62))
	_box("stone", Vector3(cx, y0 + rise + 1.07, d * 0.12), Vector3(0.78, 0.12, 0.78))
	# крыльцо с навесом
	var px := -hw + w * (n - 0.5) / n
	for i in 3:
		_box("stone", Vector3(px, base - 0.17 * i - 0.95, hd + 0.75 + 0.3 * i), Vector3(1.9, 1.9, 1.2))
	_box("roof", Vector3(px, base + 2.55, hd + 0.85), Vector3(2.3, 0.08, 1.8), Basis(Vector3.RIGHT, 0.2))
	for sx: float in [-0.95, 0.95]:
		_box("wood", Vector3(px + sx, base + 1.2, hd + 1.5), Vector3(0.11, 2.5, 0.11))
	# водосток
	for sx: float in [-1.0, 1.0]:
		_box("metal", Vector3(sx * (hw + 0.06), base + h * 0.5, hd + 0.3), Vector3(0.09, h, 0.09))
	if dmg > 0.5:
		for i in 26:
			var s := Vector3(_r.randf_range(0.2, 0.8), _r.randf_range(0.1, 0.3), _r.randf_range(0.2, 0.7))
			_box(["brick", "stone", "wood"][i % 3], Vector3((hole - 0.5) * w + _r.randfn(0, 1.5), 0.15, hd + absf(_r.randfn(0, 1.4)) + 0.4), s, Basis.from_euler(Vector3(_r.randfn(0, 0.4), _r.randf() * TAU, _r.randfn(0, 0.4))))
	return _commit(seed_)

func _commit(k: int) -> ArrayMesh:
	var glass := Mats.flat(Color(0.055, 0.07, 0.085), 0.08)
	glass.metallic_specular = 0.8
	var walls := [Mats.world("brick_wall_006", 1.7, Color(0.66, 0.55, 0.48)), Mats.world("grey_plaster_02", 2.4, Color(0.96, 0.94, 0.86)), Mats.world("damaged_plaster", 2.2, Color(0.95, 0.90, 0.78)),
		Mats.world("brick_wall_006", 1.7, Color(0.62, 0.62, 0.60)), Mats.world("grey_plaster_02", 2.4, Color(0.72, 0.84, 0.86)), Mats.world("brown_planks_03", 1.5, Color(0.72, 0.62, 0.50))]
	var roofs := [Mats.world("clay_roof_tiles_02", 2.0), Mats.world("corrugated_iron", 2.2, Color(0.62, 0.64, 0.64)), Mats.world("clay_roof_tiles_02", 2.0, Color(0.70, 0.62, 0.58)), Mats.world("corrugated_iron", 2.2, Color(0.62, 0.38, 0.30))]
	var trims := [Color(0.86, 0.85, 0.80), Color(0.30, 0.45, 0.55), Color(0.42, 0.52, 0.36), Color(0.80, 0.76, 0.66)]
	var wall: Material = walls[k % walls.size()]
	var mats := {"wall": wall, "gable": Mats.world("brown_planks_03", 1.3, Color(0.78, 0.70, 0.60)) if k % 2 == 0 else wall, "roof": roofs[(k / 2) % roofs.size()], "ridge": Mats.flat(Color(0.30, 0.22, 0.18)),
		"stone": Mats.world("concrete_wall_006", 2.0, Color(0.70, 0.67, 0.62)), "inner": Mats.inner(Color(1.3, 1.26, 1.18), "decrepit_wallpaper"), "shelf": Mats.world("brown_planks_03", 1.1, Color(0.52, 0.42, 0.33)), "wood": Mats.world("brown_planks_03", 1.1, Color(0.62, 0.52, 0.42)), "frame": Mats.flat(Color(0.82, 0.81, 0.77), 0.7), "trim": Mats.flat(trims[k % trims.size()], 0.8),
		"shut": Mats.flat(trims[(k + 1) % trims.size()] * 0.8, 0.85), "glass": glass, "dark": Mats.flat(Color(0.012, 0.012, 0.012)), "floor": Mats.world("brown_planks_03", 1.4, Color(1.0, 0.86, 0.70)), "brick": Mats.world("brick_wall_006", 1.4, Color(0.62, 0.42, 0.36)), "metal": Mats.flat(Color(0.35, 0.36, 0.36), 0.5)}
	var m := ArrayMesh.new()
	for key in _st:
		(_st[key] as SurfaceTool).commit(m)
		m.surface_set_material(m.get_surface_count() - 1, mats[key])
	return m
