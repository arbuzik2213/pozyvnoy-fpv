class_name Khrush
extends Node3D
## Панельная хрущёвка: настоящие проёмы, швы панелей, балконы, крыша.
## damage 0..1 — выбитые окна, пробоины насквозь, обрушенный угол, копоть, завал.

const BAY := 3.2
const FL := 2.8
const DEPTH := 12.0
var _v := {}
var _rng := RandomNumberGenerator.new()
var _floors := 5
var _bays := 16
var _dmg := 0.5
var boxes: Array = []
var coarse: Array = []
var _rec := true
var shell: Shell

func setup(seed_: int, floors: int, dmg: float, bays := 0) -> void:
	_rng.seed = seed_
	_floors = floors
	_dmg = dmg
	_bays = bays if bays > 0 else _rng.randi_range(13, 19)

func _ready() -> void:
	for k in ["wall", "seam", "glass", "dark", "inside", "slab", "soot", "brick", "wood", "balc", "frame"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_v[k] = st
	var w := _bays * BAY
	var x0 := -w * 0.5
	# центр обрушения: колонна пролётов, съеденная сверху
	var hole := _rng.randi_range(0, _bays - 1)
	var hole_w := _dmg * _rng.randf_range(1.0, 4.5)
	var shell := []
	for i in int(_dmg * 7.0):
		shell.append(Vector3(_rng.randi_range(0, _bays - 1), _rng.randi_range(0, _floors - 1), 1 if _rng.randf() < 0.5 else -1))
	for side: float in [1.0, -1.0]:
		for b in _bays:
			for f in _floors:
				var gone := absf(b - hole) < hole_w * (0.25 + 0.75 * float(f + 1) / _floors) and _dmg > 0.3 and f >= _floors - int(_dmg * _floors * 1.1)
				var hit := false
				for s: Vector3 in shell:
					hit = hit or (int(s.x) == b and int(s.y) == f and s.z == side)
				_bay(x0 + b * BAY, f, side, b, gone, hit)
	for b in _bays:
		var eaten := absf(b - hole) < hole_w and _dmg > 0.3
		var top := _floors - (int(_dmg * _floors * 1.1) if eaten else 0)
		top = maxi(top, 1)
		var cx := x0 + (b + 0.5) * BAY
		for f in range(1, _floors + 1):
			if f <= top:
				var dz := DEPTH - 0.3
				var off := 0.0
				if eaten and f == top:
					dz *= _rng.randf_range(0.35, 0.8)
					off = (DEPTH - dz) * 0.5 * (1.0 if _rng.randf() < 0.5 else -1.0)
				if b % 5 == 2 and not eaten and f < top:
					# проём лестницы: плита вокруг марша
					_box("slab", Vector3(cx, f * FL, 2.65), Vector3(BAY, 0.22, 6.4))
					_box("slab", Vector3(cx + 0.8, f * FL, -3.2), Vector3(1.6, 0.22, 5.3))
					_box("slab", Vector3(cx - 0.8, f * FL, -5.5), Vector3(1.6, 0.22, 0.8))
				else:
					_box("slab", Vector3(cx, f * FL, off), Vector3(BAY, 0.22, dz))
		for f in top:
			_rooms(cx, f, b)
			if b % 5 == 2 and not eaten and f < top - 1:
				_stairs(cx, f)
		if b % 5 == 2:
			# крыльцо: пологий въезд от земли к двери
			boxes.append([Vector3(cx, -0.16, -DEPTH * 0.5 - 1.35), Vector3(2.2, 0.3, 3.0), Basis(Vector3.RIGHT, -0.24)])
			_rec = false
			_box("slab", Vector3(cx, -0.16, -DEPTH * 0.5 - 1.35), Vector3(2.2, 0.3, 3.0), Basis(Vector3.RIGHT, -0.24))
			_rec = true
		if top == _floors:
			_box("slab", Vector3(cx, _floors * FL + 0.25, 0), Vector3(BAY, 0.3, DEPTH + 0.5))
			if b % 4 == 2:
				_box("brick", Vector3(cx, _floors * FL + 1.0, 0.8), Vector3(0.9, 1.5, 0.6))
		coarse.append([Vector3(cx, top * FL * 0.5, 0), Vector3(BAY, top * FL, DEPTH)])
	for e: float in [-1.0, 1.0]:
		var end_gone := absf((0 if e < 0 else _bays - 1) - hole) < hole_w and _dmg > 0.3
		var hh := FL * (1 if end_gone else _floors)
		_box("wall", Vector3(e * w * 0.5, hh * 0.5, 0), Vector3(0.3, hh, DEPTH))
		for f in _floors:
			if (f + 1) * FL <= hh:
				_box("seam", Vector3(e * (w * 0.5 + 0.005), f * FL, 0), Vector3(0.31, 0.06, DEPTH))
	_box("slab", Vector3(0, -2.2, 0), Vector3(w + 0.4, 5.0, DEPTH + 0.4))
	if _dmg > 0.3:
		_rubble(x0 + (hole + 0.5) * BAY, hole_w * BAY)
	_rec = false
	_commit()
	self.shell = Shell.new()
	self.shell.boxes = boxes
	self.shell.coarse = coarse
	self.shell.reach = w * 0.5 + 30.0
	add_child(self.shell)

func _bay(x: float, f: int, side: float, b: int, gone: bool, hit: bool) -> void:
	var y := f * FL
	var z := side * DEPTH * 0.5
	var cx := x + BAY * 0.5
	if gone:
		return
	if hit:
		# пробоина: рваные остатки панели и копоть
		for i in 5:
			var s := Vector3(_rng.randf_range(0.2, 0.9), _rng.randf_range(0.2, 1.0), 0.24)
			var e := _rng.randi() % 4
			var p := Vector3(cx + (BAY * 0.5 - s.x * 0.5) * (1 if e % 2 == 0 else -1), y + (s.y * 0.5 if e < 2 else FL - s.y * 0.5), z)
			_box("wall", p, s)
		_quad("soot", cx, y + FL * 1.2, z + side * 0.17, BAY * 0.9, FL * 0.8, side)
		return
	var stairs := b % 5 == 2 and side < 0
	var door := stairs and f == 0
	var ww := 1.1 if stairs else 1.75
	var wh := 1.45
	var sill := 0.95 + (0.9 if stairs else 0.0)
	var balc := side > 0 and f > 0 and b % 4 in [1, 2]
	if balc:
		sill = 0.15
		wh = 2.25
	if door:
		sill = 0.0
		wh = 2.1
	var rest := (BAY - ww) * 0.5
	_box("wall", Vector3(x + rest * 0.5, y + FL * 0.5, z), Vector3(rest, FL, 0.3))
	_box("wall", Vector3(x + BAY - rest * 0.5, y + FL * 0.5, z), Vector3(rest, FL, 0.3))
	if sill > 0.0:
		_box("wall", Vector3(cx, y + sill * 0.5, z), Vector3(ww, sill, 0.3))
	var up := FL - sill - wh
	if up > 0.02:
		_box("wall", Vector3(cx, y + FL - up * 0.5, z), Vector3(ww, up, 0.3))
	_quad("seam", x, y + FL * 0.5, z + side * 0.154, 0.07, FL, side)
	_quad("seam", cx, y, z + side * 0.155, BAY, 0.07, side)
	# водосточная труба, подоконник
	if b % 5 == 4 and f == 0:
		_box("seam", Vector3(x + 0.1, _floors * FL * 0.5, z + side * 0.22), Vector3(0.13, _floors * FL, 0.13))
	if not door and not balc:
		_box("frame", Vector3(cx, y + sill - 0.02, z + side * 0.2), Vector3(ww + 0.16, 0.04, 0.16))
	if door:
		_box("slab", Vector3(cx, y + 2.35, z + side * 0.8), Vector3(2.4, 0.15, 1.6))
		return
	var broken := _rng.randf() < 0.42 + _dmg * 0.6
	var wy := y + sill + wh * 0.5
	if broken:
		if _rng.randf() < 0.25:
			_box("wood", Vector3(cx, wy, z - side * 0.02), Vector3(ww, wh, 0.05))
		elif _rng.randf() < _dmg * 0.45:
			_quad("soot", cx, y + sill + wh + 0.55, z + side * 0.16, ww * 1.2, 1.5, side)
	else:
		_quad("glass", cx, wy, z - side * 0.05, ww, wh, side)
		boxes.append([Vector3(cx, wy, z - side * 0.05), Vector3(ww, wh, 0.06)])
	if not broken:
		for o: float in [-0.5, 0.06, 0.5]:
			_box("frame", Vector3(cx + o * ww, wy, z - side * 0.02), Vector3(0.07, wh, 0.09))
		for o: float in [-0.5, 0.5]:
			_box("frame", Vector3(cx, wy + o * wh, z - side * 0.02), Vector3(ww, 0.07, 0.09))
	if balc and _rng.randf() > _dmg * 0.5:
		_box("slab", Vector3(cx, y + 0.02, z + side * 0.6), Vector3(BAY - 0.1, 0.14, 1.1))
		_box("balc" if _rng.randf() < 0.75 else "wood", Vector3(cx, y + 0.6, z + side * 1.13), Vector3(BAY - 0.15, 0.95, 0.05))
		for o: float in [-1.0, 1.0]:
			_box("seam", Vector3(cx + o * (BAY * 0.5 - 0.1), y + 0.6, z + side * 0.65), Vector3(0.05, 0.95, 1.0))

func _rubble(x: float, w: float) -> void:
	for i in int(40 + _dmg * 60):
		var s := Vector3(_rng.randf_range(0.3, 2.2), _rng.randf_range(0.12, 0.5), _rng.randf_range(0.3, 1.6))
		var r := _rng.randf()
		var p := Vector3(x + _rng.randfn(0, maxf(w, 2.0) * 0.7), 0.1 + (1.0 - r) * 1.4, (1 if _rng.randf() < 0.5 else -1) * (DEPTH * 0.5 + r * 5.0))
		_box(["slab", "slab", "brick", "wall"][_rng.randi() % 4], p, s, Basis.from_euler(Vector3(_rng.randfn(0, 0.5), _rng.randf() * TAU, _rng.randfn(0, 0.5))))

## Марш: ступени видно, а ходят по скату под ними.
func _stairs(cx: float, f: int) -> void:
	var y0 := f * FL + (0.3 if f == 0 else 0.11)
	var rise := (f + 1) * FL + 0.11 - y0
	var z0 := -0.55
	var run := 4.5
	_rec = false
	for i in 10:
		var h := rise * (i + 1) / 10.0
		_box("slab", Vector3(cx - 0.8, y0 + h - 0.14, z0 - run * (i + 0.5) / 10.0), Vector3(1.36, 0.28, run / 10.0))
	_rec = true
	var l := Vector2(run, rise).length()
	var a := atan2(rise, run)
	boxes.append([Vector3(cx - 0.8, y0 + rise * 0.5 - 0.10, z0 - run * 0.5), Vector3(1.4, 0.16, l), Basis(Vector3.RIGHT, a)])

## Комнаты: перегородки с дверными проёмами, кое-где мебель.
func _rooms(cx: float, f: int, b: int) -> void:
	var y := f * FL + (0.3 if f == 0 else 0.11)
	var h := (f + 1) * FL - 0.11 - y
	var dr := 1.15
	var x0 := cx - BAY * 0.5
	var l := (BAY - dr) * 0.5
	for e: float in [-1.0, 1.0]:
		_box("inside", Vector3(cx + e * (dr + l) * 0.5, y + h * 0.5, 0), Vector3(l, h, 0.14))
	_box("inside", Vector3(cx, y + (2.05 + h) * 0.5, 0), Vector3(dr, h - 2.05, 0.14))
	if b % 2 == 0 and b > 0:
		for e: float in [-1.0, 1.0]:
			_box("inside", Vector3(x0, y + h * 0.5, e * 1.2), Vector3(0.14, h, 2.2))
			_box("inside", Vector3(x0, y + h * 0.5, e * 4.6), Vector3(0.14, h, 2.2))
			_box("inside", Vector3(x0, y + (2.05 + h) * 0.5, e * 2.9), Vector3(0.14, h - 2.05, 1.2))
	if b % 5 == 2:
		return
	match (b * 7 + f * 3) % 6:
		0:
			_box("wood", Vector3(cx + 0.7, y + 0.72, 3.0), Vector3(1.1, 0.06, 0.7))
			_box("wood", Vector3(cx + 0.7, y + 0.35, 3.0), Vector3(0.1, 0.7, 0.5))
		1:
			_box("wood", Vector3(cx - 0.9, y + 0.95, -4.4), Vector3(0.9, 1.9, 0.5))
		2:
			_box("wood", Vector3(cx + 0.7, y + 0.22, -4.0), Vector3(0.9, 0.4, 1.9))
			_box("seam", Vector3(cx + 0.7, y + 0.5, -4.0), Vector3(0.85, 0.16, 1.85))
		3:
			_box("wood", Vector3(cx - 0.9, y + 0.45, 4.2), Vector3(0.7, 0.9, 1.2))

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, u: float, v: float) -> void:
	for q in [[a, 0.0, 0.0], [b, u, 0.0], [c, u, v], [a, 0.0, 0.0], [c, u, v], [d, 0.0, v]]:
		st.set_normal(n)
		st.set_uv(Vector2(q[1], q[2]))
		st.add_vertex(q[0])

func _box(k: String, p: Vector3, s: Vector3, b := Basis.IDENTITY) -> void:
	var st: SurfaceTool = _v[k]
	if _rec and (k not in ["seam", "frame"] or (s.y > 0.5 and s.x > 1.5)):
		boxes.append([p, s, b])
	var e := s * 0.5
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = e[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = e[(ax + 2) % 3] * sg
			var c := n * e[ax]
			_tri(st, p + b * (c - u + v), p + b * (c + u + v), p + b * (c + u - v), p + b * (c - u - v), b * n, u.length() * 2.0, v.length() * 2.0)

func _quad(k: String, x: float, y: float, z: float, w: float, hh: float, side: float) -> void:
	var r := Vector3(w * 0.5 * side, 0, 0)
	var u := Vector3(0, hh * 0.5, 0)
	var p := Vector3(x, y, z)
	_tri(_v[k], p - r + u, p + r + u, p + r - u, p - r - u, Vector3(0, 0, side), 1.0, 1.0)

func _commit() -> void:
	var tint: Color = [Color(1.0, 0.98, 0.93), Color(0.88, 0.89, 0.88), Color(1.0, 0.93, 0.78), Color(0.82, 0.90, 0.96), Color(1.0, 0.88, 0.79)][_rng.randi() % 5]
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.10, 0.13, 0.16)
	glass.roughness = 0.08
	glass.metallic_specular = 0.8
	var soot := StandardMaterial3D.new()
	soot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soot.albedo_texture = _soot_tex()
	soot.albedo_color = Color(0.02, 0.018, 0.015, 0.85)
	soot.roughness = 1.0
	var mats := {"frame": Mats.flat(Color(0.80, 0.80, 0.77), 0.7), "balc": Mats.flat([Color(0.35, 0.48, 0.55), Color(0.55, 0.42, 0.28), Color(0.42, 0.52, 0.38), Color(0.62, 0.58, 0.50)][_rng.randi() % 4], 0.85), "wall": Mats.world("brick_wall_006", 1.9, [Color(1.0, 0.94, 0.82), Color(0.95, 0.86, 0.74), Color(0.86, 0.84, 0.82)][_rng.randi() % 3] * 1.25) if _rng.randf() < 0.45 else Mats.world("painted_plaster_wall", 3.4, tint * 1.05), "seam": Mats.flat(Color(0.42, 0.41, 0.38)), "glass": glass,
		"dark": Mats.flat(Color(0.015, 0.014, 0.013)), "inside": Mats.inner(Color(1.25, 1.22, 1.16), "decrepit_wallpaper"),
		"slab": Mats.inner(Color(1.0, 1.0, 0.98), "concrete_floor_worn_001"), "soot": soot, "brick": Mats.world("brick_wall_006", 1.8), "wood": Mats.world("brown_planks_03", 1.6)}
	var mesh := ArrayMesh.new()
	for k in _v:
		var st: SurfaceTool = _v[k]
		var arr := st.commit_to_arrays()
		if arr[Mesh.ARRAY_VERTEX] == null or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		st.generate_tangents()
		arr = st.commit_to_arrays()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[k])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = [190.0, 260.0, 420.0][Game.quality]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if Game.quality < 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	_v.clear()
	# издалека: коробка с полосами окон вместо тысяч деталей
	for k in ["wall", "glass", "slab"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_v[k] = st
	var w := _bays * BAY
	var hh := _floors * FL
	_box("wall", Vector3(0, hh * 0.5 - 1.0, 0), Vector3(w, hh + 2.0, DEPTH))
	_box("slab", Vector3(0, hh + 0.2, 0), Vector3(w, 0.4, DEPTH + 0.5))
	for f in _floors:
		for b in _bays:
			for side: float in [-1.0, 1.0]:
				_quad("glass", -w * 0.5 + (b + 0.5) * BAY, f * FL + 1.65, side * (DEPTH * 0.5 + 0.03), 1.7, 1.4, side)
	var lo := ArrayMesh.new()
	for k in _v:
		var st: SurfaceTool = _v[k]
		st.generate_tangents()
		st.commit(lo)
		lo.surface_set_material(lo.get_surface_count() - 1, mats[k])
	var ml := MeshInstance3D.new()
	ml.mesh = lo
	ml.visibility_range_begin = [190.0, 260.0, 420.0][Game.quality]
	ml.visibility_range_end = 1500.0
	ml.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ml)
	_v.clear()

static var _st: ImageTexture
static func _soot_tex() -> ImageTexture:
	if _st == null:
		var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		var n := FastNoiseLite.new()
		n.frequency = 0.07
		for y in 64:
			for x in 64:
				var u := absf(x - 32) / 32.0
				var a := clampf((1.0 - u) * 1.6 * (y / 64.0) + n.get_noise_2d(x, y) * 0.5, 0.0, 1.0) * clampf((1.0 - u) * 4.0, 0, 1) * clampf(y / 12.0, 0, 1)
				im.set_pixel(x, y, Color(1, 1, 1, a))
		_st = ImageTexture.create_from_image(im)
	return _st
