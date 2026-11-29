class_name World
extends Node3D
## Карта: рельеф, поля, посадки, дороги, застройка, базы. Всё от одного seed.

const SIZE := 2048.0
const N := 256            # клеток рельефа на сторону
const CELL := SIZE / N
const CHUNK := 32

var cfg := {"seed": 23, "relief": 18.0}
var rng := RandomNumberGenerator.new()
var height := PackedFloat32Array()
var mix_img: Image
var home := Vector3(-820, 0, 780)      # наша точка запуска
var base := Vector3(560, 0, -520)      # база противника в поле
var bases: Array[Vector3] = [Vector3(600, 0, -500), Vector3(650, 0, 600), Vector3(60, 0, -780)]
var roads: Array[PackedVector2Array] = []
var road: PackedVector2Array = []      # главная дорога
var street: PackedVector2Array = []
var city_street: PackedVector2Array = []
var center := Vector2(150, 90)         # село
var city := Vector2(-430, -420)        # микрорайон
var _mask: Image
var fields: Array = []                 # [centre, half, angle]
var blocked: Array = []                # [Vector2, radius] куда не сажать деревья
var _n1 := FastNoiseLite.new()
var _inst := {}                        # модель -> Array[Transform3D]

var _t0 := 0
func _lap(n: String) -> void:
	if Game.autotest != "":
		printerr("LAP ", n, " ", Time.get_ticks_msec() - _t0)
		_t0 = Time.get_ticks_msec()

func prepare() -> void:
	rng.seed = int(cfg["seed"])
	_n1.seed = int(cfg["seed"])
	_n1.frequency = 0.0016
	_n1.fractal_octaves = 4
	_layout()

## Рельеф и карта дорог: чистые данные, считаются в фоновом потоке.
func precalc() -> void:
	prepare()
	_make_height()
	_make_mix()

func build(rain: float) -> void:
	_make_terrain(rain)
	_lap("terrain")
	home.y = h(home.x, home.z)
	_make_home()
	for i in bases.size():
		bases[i].y = h(bases[i].x, bases[i].z)
		base = bases[i]
		_make_base()
	base = bases[0]
	_make_village()
	_make_city()
	_make_farm()
	_make_poles()
	_lap("builds")
	_make_trees()
	_lap("trees")
	_flush()
	_lap("flush")

# ---------- высоты ----------
func h(x: float, z: float) -> float:
	var fx := clampf((x + SIZE * 0.5) / CELL, 0.0, N - 0.001)
	var fz := clampf((z + SIZE * 0.5) / CELL, 0.0, N - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var w := N + 1
	var a := height[iz * w + ix]
	var b := height[iz * w + ix + 1]
	var c := height[(iz + 1) * w + ix]
	var d := height[(iz + 1) * w + ix + 1]
	# те же два треугольника, что и в сетке
	if tx + tz <= 1.0:
		return a + (b - a) * tx + (c - a) * tz
	return d + (c - d) * (1.0 - tx) + (b - d) * (1.0 - tz)

func on(x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x, h(x, z) + up, z)

func normal(x: float, z: float) -> Vector3:
	return Vector3(h(x - 2, z) - h(x + 2, z), 4.0, h(x, z - 2) - h(x, z + 2)).normalized()

func _curve(r: Array[Vector2]) -> PackedVector2Array:
	var c := Curve2D.new()
	for i in r.size():
		var t := (r[mini(i + 1, r.size() - 1)] - r[maxi(i - 1, 0)]) * 0.18
		c.add_point(r[i], -t, t)
	return c.tessellate_even_length(5, 12.0)

func _layout() -> void:
	road = _curve([Vector2(-985, 410), Vector2(-760, 380), Vector2(-420, 250), Vector2(-120, 150), center, Vector2(360, -60), Vector2(480, -260), Vector2(660, -390), Vector2(985, -560)] as Array[Vector2])
	roads = [road,
		_curve([center, Vector2(-60, -110), Vector2(-260, -260), city, Vector2(-640, -640), Vector2(-985, -760)] as Array[Vector2]),
		_curve([center, Vector2(330, 260), Vector2(520, 430), Vector2(780, 520), Vector2(985, 640)] as Array[Vector2]),
		_curve([city, Vector2(-200, -560), Vector2(-20, -660), Vector2(260, -720), Vector2(480, -700), Vector2(660, -390)] as Array[Vector2])]
	var dir := Vector2(0.45, 0.89).normalized()
	street = PackedVector2Array([center - dir * 260.0, center, center + dir * 260.0])
	var cd := Vector2(0.8, -0.6)
	city_street = PackedVector2Array([city - cd * 240.0, city, city + cd * 240.0])
	# лоскуты полей
	for gx in range(-4, 5):
		for gz in range(-4, 5):
			fields.append([Vector2(gx * 250.0 + 40.0, gz * 230.0 - 20.0), Vector2(112, 102), 0.22, rng.randf()])

static func dist_line(p: Vector2, line: PackedVector2Array) -> float:
	var best := 1e9
	for i in line.size() - 1:
		best = minf(best, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return sqrt(best)

func _make_height() -> void:
	var w := N + 1
	height.resize(w * w)
	var rel := float(cfg["relief"])
	var flats := [[Vector2(home.x, home.z), 45.0], [center, 230.0], [city, 230.0]]
	for b in bases:
		flats.append([Vector2(b.x, b.z), 110.0])
	for z in w:
		for x in w:
			var p := Vector2(x, z) * CELL - Vector2.ONE * SIZE * 0.5
			var v := _n1.get_noise_2dv(p) * rel * 1.6 + _n1.get_noise_2dv(p * 6.0) * 0.8
			for f in flats:
				var k := 1.0 - smoothstep(float(f[1]), float(f[1]) * 2.0, p.distance_to(f[0]))
				v = lerpf(v, _n1.get_noise_2dv(f[0]) * rel * 1.6, k * 0.92)
			var edge := maxf(absf(p.x), absf(p.y)) / (SIZE * 0.5)
			v += pow(maxf(edge - 0.82, 0.0) * 5.0, 2.0) * 10.0
			height[z * w + x] = v

func _make_mix() -> void:
	var n := 512
	mix_img = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var s := SIZE / n
	for z in n:
		for x in n:
			var p := Vector2(x + 0.5, z + 0.5) * s - Vector2.ONE * SIZE * 0.5
			var c := Color(0, 0, 0, 0)
			var q := (p - Vector2(40, -20)).rotated(-0.22)
			var gx := roundf(q.x / 250.0)
			var gz := roundf(q.y / 230.0)
			var l := q - Vector2(gx * 250.0, gz * 230.0)
			if absf(l.x) < 112.0 and absf(l.y) < 102.0:
				var kind := fposmod(sin(gx * 12.9 + gz * 78.2 + float(cfg["seed"])) * 437.5, 1.0)
				c.b = 1.0 if kind < 0.45 else 0.0
			else:
				# грунтовка вдоль межи
				c.g = 0.75 if absf(absf(l.x) - 121.0) < 3.0 else 0.0
			if minf(p.distance_to(center), p.distance_to(city)) < 255.0:
				c.b = 0.0
				c.g = 0.25
			for bb in bases:
				if p.distance_to(Vector2(bb.x, bb.z)) < 82.0:
					c = Color(0, 0.5, 0, 0)
			mix_img.set_pixel(x, z, c)
	_mask = Image.create(n, n, false, Image.FORMAT_L8)
	for r in roads:
		_paint_line(r, 4.0, 0)
	_paint_line(street, 3.2, 0)
	_paint_line(city_street, 3.6, 0)
	_paint_line(PackedVector2Array([Vector2(base.x, base.z), Vector2(660, -390)]), 3.0, 1)
	_paint_line(PackedVector2Array([Vector2(650, 600), Vector2(780, 520)]), 3.0, 1)
	_paint_line(PackedVector2Array([Vector2(60, -780), Vector2(20, -665)]), 3.0, 1)
	_paint_line(PackedVector2Array([Vector2(home.x, home.z), Vector2(-760, 380)]), 3.0, 1)
	# воронки
	for i in 420:
		var p := Vector2(rng.randf_range(-900, 900), rng.randf_range(-900, 900))
		if i < 240:
			p = Vector2(bases[i % 3].x, bases[i % 3].z).lerp([center, city][i % 2], rng.randf()) + Vector2(rng.randfn(0, 130), rng.randfn(0, 130))
		_dab(p, rng.randf_range(2.5, 6.0), 3, 0.8)
		_dab(p, rng.randf_range(4.0, 9.0), 1, 0.8)

func _dab(p: Vector2, r: float, ch: int, v: float) -> void:
	var n := mix_img.get_width()
	var s := SIZE / n
	var c := (p + Vector2.ONE * SIZE * 0.5) / s
	var k := int(ceil(r / s)) + 1
	for z in range(maxi(int(c.y) - k, 0), mini(int(c.y) + k + 1, n)):
		for x in range(maxi(int(c.x) - k, 0), mini(int(c.x) + k + 1, n)):
			var a := clampf(1.0 - (Vector2(x + 0.5, z + 0.5).distance_to(c) * s - r) / s, 0.0, 1.0) * v
			if a > 0.0:
				var q := mix_img.get_pixel(x, z)
				q[ch] = maxf(q[ch], a)
				mix_img.set_pixel(x, z, q)

func _paint_line(line: PackedVector2Array, r: float, ch: int) -> void:
	for i in line.size() - 1:
		var n := int(line[i].distance_to(line[i + 1]) / 2.0) + 1
		for j in n:
			var p := line[i].lerp(line[i + 1], float(j) / n)
			_dab(p, r, ch, 1.0)
			if ch == 0:
				_dab(p, r + 2.0, 1, 0.6)
				var mp := (p + Vector2.ONE * SIZE * 0.5) / SIZE * 512.0
				_mask.fill_rect(Rect2i(int(mp.x) - 2, int(mp.y) - 2, 5, 5).intersection(Rect2i(0, 0, 512, 512)), Color.WHITE)

func _make_terrain(rain: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	for k in [["grass_a", "leafy_grass", "Diffuse"], ["grass_n", "leafy_grass", "nor_gl"], ["dirt_a", "brown_mud_leaves_01", "Diffuse"],
			["dirt_n", "brown_mud_leaves_01", "nor_gl"], ["soil_a", "dirt_aerial_03", "Diffuse"], ["road_a", "asphalt_02", "Diffuse"]]:
		m.set_shader_parameter(k[0], Mats.tex(k[1], k[2]))
	m.set_shader_parameter("mixmap", ImageTexture.create_from_image(mix_img))
	m.set_shader_parameter("world_size", SIZE)
	m.set_shader_parameter("wet", rain)
	var w := N + 1
	var chunks := int(float(N) / CHUNK)
	for cz in chunks:
		for cx in chunks:
			var v := PackedVector3Array()
			var nr := PackedVector3Array()
			var tn := PackedFloat32Array()
			var idx := PackedInt32Array()
			for z in CHUNK + 1:
				for x in CHUNK + 1:
					var gx := cx * CHUNK + x
					var gz := cz * CHUNK + z
					var px := gx * CELL - SIZE * 0.5
					var pz := gz * CELL - SIZE * 0.5
					v.append(Vector3(px, height[gz * w + gx], pz))
					var dx := height[gz * w + maxi(gx - 1, 0)] - height[gz * w + mini(gx + 1, N)]
					var dz := height[maxi(gz - 1, 0) * w + gx] - height[mini(gz + 1, N) * w + gx]
					nr.append(Vector3(dx, CELL * 2.0, dz).normalized())
					tn.append_array(PackedFloat32Array([1, 0, 0, 1]))
			var row := CHUNK + 1
			for z in CHUNK:
				for x in CHUNK:
					var a := z * row + x
					idx.append_array(PackedInt32Array([a, a + 1, a + row, a + 1, a + row + 1, a + row]))
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = nr
			arr[Mesh.ARRAY_TANGENT] = tn
			arr[Mesh.ARRAY_INDEX] = idx
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(0, m)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
	# земля за краем карты до горизонта
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var stn := PackedFloat32Array()
	var si := PackedInt32Array()
	var ring := []
	for i in N: ring.append(Vector2i(i, 0))
	for i in N: ring.append(Vector2i(N, i))
	for i in N: ring.append(Vector2i(N - i, N))
	for i in N + 1: ring.append(Vector2i(0, N - i))
	for r: Vector2i in ring:
		var p := Vector3(r.x * CELL - SIZE * 0.5, height[r.y * w + r.x], r.y * CELL - SIZE * 0.5)
		sv.append(p)
		sv.append(Vector3(p.x * 4.0, p.y - 6.0, p.z * 4.0))
		for k in 2:
			sn.append(Vector3.UP)
			stn.append_array(PackedFloat32Array([1, 0, 0, 1]))
	for i in ring.size() - 1:
		si.append_array(PackedInt32Array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 2, i * 2 + 1, i * 2 + 3]))
	var sa := []
	sa.resize(Mesh.ARRAY_MAX)
	sa[Mesh.ARRAY_VERTEX] = sv
	sa[Mesh.ARRAY_NORMAL] = sn
	sa[Mesh.ARRAY_TANGENT] = stn
	sa[Mesh.ARRAY_INDEX] = si
	var sm := ArrayMesh.new()
	sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
	sm.surface_set_material(0, m)
	var smi := MeshInstance3D.new()
	smi.mesh = sm
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smi)
	var tri := PackedVector3Array()
	tri.resize(N * N * 6)
	var t := 0
	for z in N:
		for x in N:
			var p := Vector3(x * CELL - SIZE * 0.5, 0, z * CELL - SIZE * 0.5)
			var a := Vector3(p.x, height[z * w + x], p.z)
			var b := Vector3(p.x + CELL, height[z * w + x + 1], p.z)
			var c := Vector3(p.x, height[(z + 1) * w + x], p.z + CELL)
			var d := Vector3(p.x + CELL, height[(z + 1) * w + x + 1], p.z + CELL)
			for q in [a, b, c, b, d, c]:
				tri[t] = q
				t += 1
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(tri)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)

# ---------- расстановка ----------
func put(model: String, x: float, z: float, yaw := 0.0, sc := 1.0, sink := 0.0, tilt := false) -> void:
	var b := Basis(Vector3.UP, yaw)
	if tilt:
		var n := normal(x, z)
		b = Basis(Quaternion(Vector3.UP, n)) * b
	if not _inst.has(model):
		_inst[model] = []
	_inst[model].append(Transform3D(b.scaled(Vector3.ONE * sc), on(x, z, -sink)))

func block(x: float, z: float, r: float) -> void:
	blocked.append([Vector2(x, z), r])

func on_road(p: Vector2) -> bool:
	var m := (p + Vector2.ONE * SIZE * 0.5) / SIZE * 512.0
	return _mask.get_pixel(clampi(int(m.x), 0, 511), clampi(int(m.y), 0, 511)).r > 0.5

func is_free(p: Vector2) -> bool:
	for b in blocked:
		if p.distance_squared_to(b[0]) < b[1] * b[1]:
			return false
	return true

## Статичная коробка столкновений.
func solid(pos: Vector3, size: Vector3, yaw := 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = pos
	b.rotation.y = yaw
	add_child(b)

func put_solid(model: String, x: float, z: float, yaw := 0.0, sc := 1.0, shrink := 0.85) -> void:
	put(model, x, z, yaw, sc)
	var a := Mats.aabb(model)
	var s := a.size * sc * Vector3(shrink, 1.0, shrink)
	solid(on(x, z) + Basis(Vector3.UP, yaw) * (a.get_center() * sc), s, yaw)
	block(x, z, maxf(s.x, s.z) * 0.75)

func _flush() -> void:
	# MultiMesh кусками по 256 м: отсечение и дальность видимости
	var far := {"grass": 42.0, "shrub_a": 75.0, "shrub_b": 75.0, "birch_a": 125.0, "birch_b": 125.0, "birch_c": 125.0, "pine_a": 125.0, "crate": 200.0, "sandbags": 260.0, "tyre": 150.0}
	var q := [0.6, 1.0, 1.5][clampi(Game.quality, 0, 2)] as float
	for k in _inst:
		var mesh := Mats.mesh(k)
		if mesh == null:
			continue
		var cells := {}
		var cs := 64.0 if k == "grass" else 128.0
		for t: Transform3D in _inst[k]:
			var c := Vector2i(floori(t.origin.x / cs), floori(t.origin.z / cs))
			if not cells.has(c):
				cells[c] = []
			cells[c].append(t)
		for c: Vector2i in cells:
			var o := Vector3((c.x + 0.5) * cs, 0, (c.y + 0.5) * cs)
			o.y = h(o.x, o.z)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = cells[c].size()
			for i in mm.instance_count:
				var t: Transform3D = cells[c][i]
				t.origin -= o
				mm.set_instance_transform(i, t)
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = o
			if far.has(k):
				mi.visibility_range_end = far[k] * q + cs * 0.5
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if k == "grass" or k.begins_with("shrub"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			# дальние деревья: плоские силуэты с рендера самой модели
			if far.has(k) and ResourceLoader.exists("res://assets/models/%s_far.glb" % k):
				var mf := MultiMesh.new()
				mf.transform_format = MultiMesh.TRANSFORM_3D
				mf.mesh = Mats.mesh(k + "_far")
				mf.instance_count = mm.instance_count
				for i in mm.instance_count:
					mf.set_instance_transform(i, mm.get_instance_transform(i))
				var fi := MultiMeshInstance3D.new()
				fi.multimesh = mf
				fi.position = o
				fi.visibility_range_begin = far[k] * q + cs * 0.5
				fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(fi)
	_inst.clear()

# ---------- объекты ----------
func _make_home() -> void:
	block(home.x, home.z, 26)
	for i in 9:
		put("sandbags", home.x + cos(i * 0.55 + 0.6) * 6.0, home.z + sin(i * 0.55 + 0.6) * 6.0, -i * 0.55 - 0.6 + 1.57)
	put("crate", home.x - 3, home.z + 2, 0.4)
	put("crate", home.x - 3.6, home.z + 0.6, 1.1)
	put("generator", home.x + 4, home.z + 3, 2.0)
	put("antenna", home.x - 2, home.z + 4.5, 0.3)
	put_solid("kamaz", home.x + 12, home.z + 6, 0.8)

func _make_base() -> void:
	block(base.x, base.z, 95)
	# бруствер по кругу с проходом и внутренние капониры
	for ring in [[72.0, 124], [34.0, 56]]:
		for i in int(ring[1]):
			var a := TAU * i / float(ring[1])
			if absf(angle_difference(a, 0.95)) < 0.16:
				continue
			var p := Vector2(base.x + cos(a) * float(ring[0]), base.z + sin(a) * float(ring[0]))
			put("sandbags", p.x, p.y, -a + PI * 0.5, 1.1)
			if ring[0] > 50.0:
				solid(on(p.x, p.y, 0.4), Vector3(3.7, 0.9, 0.9), -a + PI * 0.5)
	for i in 16:
		var a := rng.randf() * TAU
		var r := rng.randf_range(10, 60)
		put(["crate", "crate", "barrier", "tyre", "generator"][rng.randi() % 5], base.x + cos(a) * r, base.z + sin(a) * r, rng.randf() * TAU)
	for i in 10:
		var a := rng.randf() * TAU
		put("barrier", base.x + cos(a) * 76.0, base.z + sin(a) * 76.0, -a + PI * 0.5)
	for i in 5:
		_net(on(base.x + cos(i * 1.26 + 0.4) * 28.0, base.z + sin(i * 1.26 + 0.4) * 28.0), i * 1.26)
	for i in 6:
		var a := i * 1.05 + 0.5
		_dugout(on(base.x + cos(a) * 48.0, base.z + sin(a) * 48.0), -a)
	_trench(Vector2(base.x - 95, base.z + 60), Vector2(base.x + 10, base.z + 108))
	_trench(Vector2(base.x - 110, base.z - 70), Vector2(base.x - 92, base.z + 20))

## Маскировочная сеть на шестах.
func _net(p: Vector3, yaw: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	for i in n:
		for j in n:
			for q in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
				var u := float(i + q[0]) / n
				var v := float(j + q[1]) / n
				var y := 3.1 - 1.5 * pow(absf(u - 0.5) * 2.0, 2.0) - 1.3 * pow(absf(v - 0.5) * 2.0, 2.0) + 0.22 * sin(u * 17.0 + yaw) * sin(v * 13.0)
				st.set_uv(Vector2(u, v) * 3.0)
				st.add_vertex(Vector3((u - 0.5) * 9.0, y, (v - 0.5) * 8.0))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _net_mat()
	mi.position = p
	mi.rotation.y = yaw
	add_child(mi)

static var _nm: StandardMaterial3D
static func _net_mat() -> StandardMaterial3D:
	if _nm == null:
		var im := Image.create(128, 128, true, Image.FORMAT_RGBA8)
		var nz := FastNoiseLite.new()
		nz.frequency = 0.09
		for y in 128:
			for x in 128:
				var v := nz.get_noise_2d(x, y)
				var w := nz.get_noise_2d(x + 300, y * 1.4)
				var c := Color(0.19, 0.21, 0.10) if w > 0.0 else Color(0.26, 0.22, 0.13)
				im.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0 if v > -0.12 or x % 16 < 2 or y % 16 < 2 else 0.0))
		im.generate_mipmaps()
		_nm = StandardMaterial3D.new()
		_nm.albedo_texture = ImageTexture.create_from_image(im)
		_nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_nm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_nm.roughness = 1.0
	return _nm

## Блиндаж: земляная насыпь с накатом из брёвен.
func _dugout(p: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = yaw
	var mound := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 4.2
	s.height = 4.4
	s.is_hemisphere = false
	mound.mesh = s
	mound.scale = Vector3(1.0, 0.75, 0.9)
	mound.position.y = 0.1
	mound.material_override = Mats.world("brown_mud_leaves_01", 3.0)
	n.add_child(mound)
	var logm := CylinderMesh.new()
	logm.top_radius = 0.16
	logm.bottom_radius = 0.18
	logm.height = 3.0
	logm.radial_segments = 8
	for i in 5:
		var l := MeshInstance3D.new()
		l.mesh = logm
		l.material_override = Mats.world("brown_planks_03", 1.2)
		l.rotation.z = PI * 0.5
		l.position = Vector3(0, 1.75 - 0.02 * i, 3.6 - i * 0.34)
		n.add_child(l)
	for sx in [-1.2, 1.2]:
		var l := MeshInstance3D.new()
		l.mesh = logm
		l.material_override = Mats.world("brown_planks_03", 1.2)
		l.position = Vector3(sx, 0.3, 3.75)
		n.add_child(l)
	var door := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 1.7, 0.2)
	door.mesh = bm
	door.material_override = Mats.flat(Color(0.012, 0.011, 0.01))
	door.position = Vector3(0, 0.75, 3.55)
	n.add_child(door)
	add_child(n)
	solid(p + Vector3(0, 0.6, 0), Vector3(6, 2.4, 5.6), yaw)

## Окоп зигзагом: тёмное дно и брустверы из земли.
func _trench(a: Vector2, b: Vector2) -> void:
	var n := int(a.distance_to(b) / 7.0)
	var side := (b - a).normalized().orthogonal()
	var prev := a
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n) + side * (3.0 if i % 2 == 0 else -3.0)
		var c := (prev + p) * 0.5
		var yaw := -(p - prev).angle()
		var l := prev.distance_to(p) + 1.2
		for k: float in [-1.35, 0.0, 1.35]:
			var mi := MeshInstance3D.new()
			var pos := c + (p - prev).normalized().orthogonal() * k
			if k == 0.0:
				var bm := BoxMesh.new()
				bm.size = Vector3(l, 0.12, 1.5)
				mi.mesh = bm
				mi.material_override = Mats.flat(Color(0.05, 0.04, 0.03))
				mi.position = on(pos.x, pos.y, 0.04)
			else:
				var cm := CapsuleMesh.new()
				cm.radius = 0.75
				cm.height = l + 1.0
				cm.radial_segments = 10
				cm.rings = 3
				mi.mesh = cm
				mi.material_override = Mats.world("brown_mud_leaves_01", 2.5)
				mi.position = on(pos.x, pos.y, -0.15)
				mi.rotation.z = PI * 0.5
			mi.rotation.y = yaw
			add_child(mi)
		prev = p

func _make_farm() -> void:
	for a in [[-120, 330], [420, 130], [-680, 60], [300, -420], [-60, -420], [820, 80], [-780, -240], [120, 560]]:
		for i in 3:
			var p := Vector2(a[0], a[1]) + Vector2.from_angle(i * 2.2) * 22.0
			if not on_road(p):
				put_solid(["house_old", "house_scan", "house_wood"][(i + int(absf(a[0]))) % 3], p.x, p.y, i * 1.4)
		put("crate", a[0] + 6.0, a[1] + 4.0, 0.7)
	for a in [[410, 350, 0.6], [-200, 265, 2.1], [330, -150, 1.2], [-260, -330, 0.3], [560, -330, 2.6], [-520, 300, 1.0]]:
		put_solid("wreck2", a[0], a[1], a[2], 1.0, 0.45)
	for a in [[-330, 190], [300, 60], [-340, -300], [60, -690]]:
		_trench(Vector2(a[0], a[1]), Vector2(a[0] + 70.0, a[1] + 45.0))

func _make_village() -> void:
	var d := (street[1] - street[0]).normalized()
	var s := d.orthogonal()
	for i in range(-9, 10):
		for k: float in [-1.0, 1.0]:
			if rng.randf() < 0.12:
				continue
			var p := center + d * (i * 26.0 + rng.randf_range(-4, 4)) + s * k * rng.randf_range(17, 22)
			if on_road(p):
				continue
			var yaw := -d.angle() + (0.0 if k > 0 else PI) + rng.randf_range(-0.1, 0.1)
			put_solid(["house_scan", "house_old", "house_wood", "ruin_small", "house_old"][rng.randi() % 5], p.x, p.y, yaw)
			_fence(p - s * k * 9.0 - d * 12.0, p - s * k * 9.0 + d * 11.0)
			var back := p + s * k * rng.randf_range(36, 60) + d * rng.randf_range(-8, 8)
			if rng.randf() < 0.55 and not on_road(back):
				put_solid(["house_wood", "house_old", "house_scan"][rng.randi() % 3], back.x, back.y, yaw + rng.randf_range(-0.4, 0.4))
			if rng.randf() < 0.5:
				put(["crate", "tyre", "generator"][rng.randi() % 3], p.x + d.x * 10.0, p.y + d.y * 10.0, rng.randf() * TAU)
	put_solid("ruin_wall", center.x + 75, center.y - 45, 0.7)

func _fence(a: Vector2, b: Vector2) -> void:
	var n := int(a.distance_to(b) / 2.4)
	var bm := BoxMesh.new()
	for i in n:
		if rng.randf() < 0.28:
			continue
		var p := a.lerp(b, (i + 0.5) / n)
		var mi := MeshInstance3D.new()
		bm.size = Vector3(2.35, 1.5, 0.06)
		mi.mesh = bm
		mi.material_override = Mats.world("brown_planks_03", 1.6)
		mi.position = on(p.x, p.y, 0.6)
		mi.rotation = Vector3(rng.randf_range(-0.12, 0.2), -(b - a).angle(), rng.randf_range(-0.05, 0.05))
		mi.visibility_range_end = 260.0
		add_child(mi)

func _make_city() -> void:
	var d := (city_street[1] - city_street[0]).normalized()
	var s := d.orthogonal()
	for i in range(-2, 3):
		for k: float in [-2.0, -1.0, 1.0, 2.0]:
			var p := city + d * (i * 88.0) + s * k * 58.0
			var turn := (i + int(k)) % 3 == 0
			var ok := not on_road(p)
			for q in [-24.0, -12.0, 12.0, 24.0]:
				ok = ok and not on_road(p + (s if turn else d) * q)
			if not ok:
				continue
			var b := Khrush.new()
			b.setup(rng.randi(), rng.randi_range(4, 6), rng.randf_range(0.15, 0.95))
			b.position = on(p.x, p.y, -0.3)
			b.rotation.y = -d.angle() + (PI * 0.5 if turn else 0.0)
			add_child(b)
			block(p.x, p.y, 33)
	for i in 26:
		var p := city + d * rng.randf_range(-210, 210) + s * rng.randf_range(-130, 130)
		if is_free(p) and not on_road(p):
			put_solid(["vaz", "lada", "covered_car", "vaz", "ruin_small", "bus"][i % 6], p.x, p.y, rng.randf() * TAU)
	put_solid("ruin_wall", city.x - 110, city.y + 120, 0.4)

func _make_poles() -> void:
	for r in roads:
		_poles(r)

func _poles(road: PackedVector2Array) -> void:
	var acc := 0.0
	var prev := Vector3.INF
	for i in road.size() - 1:
		acc += road[i].distance_to(road[i + 1])
		if acc < 42.0:
			continue
		acc = 0.0
		var nrm := (road[i + 1] - road[i]).normalized().orthogonal()
		var p := road[i] + nrm * 9.0
		if not is_free(p):
			prev = Vector3.INF
			continue
		var yaw := -(road[i + 1] - road[i]).angle() + PI * 0.5
		_pole(on(p.x, p.y), yaw, rng.randf() < 0.14)
		if prev != Vector3.INF and rng.randf() > 0.25:
			_wire(prev + Vector3(0, 8.2, 0), on(p.x, p.y, 8.2))
		prev = on(p.x, p.y)

func _pole(p: Vector3, yaw: float, broken: bool) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation = Vector3(0, yaw, 0.6 if broken else rng.randf_range(-0.05, 0.05))
	var parts := [[Vector3(0.24, 9.0, 0.24), Vector3(0, 4.3, 0)], [Vector3(2.0, 0.12, 0.12), Vector3(0, 8.2, 0)]]
	for a in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = a[0]
		mi.mesh = bm
		mi.position = a[1]
		mi.material_override = Mats.world("concrete_wall_006", 2.0, Color(0.8, 0.78, 0.74))
		mi.visibility_range_end = 500.0
		n.add_child(mi)
	add_child(n)
	if not broken:
		solid(p + Vector3(0, 4.3, 0), Vector3(0.3, 9, 0.3), yaw)

func _wire(a: Vector3, b: Vector3) -> void:
	var v := PackedVector3Array()
	for i in 9:
		var t := i / 8.0
		v.append(a.lerp(b, t) - Vector3(0, 4.0 * t * (1.0 - t) * 1.1, 0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Mats.flat(Color(0.03, 0.03, 0.03))
	mi.visibility_range_end = 160.0
	add_child(mi)

func _tree_ok(p: Vector2) -> bool:
	return not on_road(p) and is_free(p)

func _make_trees() -> void:
	var kinds := ["birch_a", "birch_c", "birch_b", "birch_c", "pine_a"]
	# посадки по межам полей: два ряда деревьев и кусты
	for gx in range(-4, 5):
		for seg in range(-90, 90):
			if fposmod(sin(gx * 7.1 + floorf(seg / 13.0) * 3.3) * 91.7, 1.0) < 0.22:
				continue
			for row in 2:
				var q := Vector2((gx + 0.5) * 250.0 + (row - 0.5) * 6.5 + rng.randfn(0, 0.9), seg * 11.0 + row * 5.0 + rng.randf_range(-3, 3))
				var p := q.rotated(0.22) + Vector2(40, -20)
				if absf(p.x) < 985 and absf(p.y) < 985 and _tree_ok(p):
					var k: String = kinds[(rng.randi() + gx * 3) % 5] if rng.randf() < 0.3 else kinds[absi(gx * 2 + int(floorf(seg / 30.0))) % 5]
					_tree(k, p)
				for j in 2:
					var b := p + Vector2(rng.randfn(0, 4), rng.randfn(0, 6))
					if absf(b.x) < 985 and absf(b.y) < 985 and _tree_ok(b):
						put("shrub_a" if rng.randf() < 0.6 else "shrub_b", b.x, b.y, rng.randf() * TAU, rng.randf_range(0.8, 1.7), 0.1)
	# рощи
	for g in 12:
		var c := Vector2(rng.randf_range(-850, 850), rng.randf_range(-850, 850))
		if c.distance_to(center) < 300.0 or c.distance_to(city) < 300.0 or bases.any(func(bb: Vector3) -> bool: return c.distance_to(Vector2(bb.x, bb.z)) < 220.0) or c.distance_to(Vector2(home.x, home.z)) < 110.0:
			continue
		for i in 80:
			var p := c + Vector2(rng.randfn(0, 48), rng.randfn(0, 48))
			if absf(p.x) < 985 and absf(p.y) < 985 and _tree_ok(p):
				_tree("pine_a" if g % 2 == 0 else kinds[rng.randi() % 4], p)
	for i in 240:
		var p: Vector2 = [center, city][i % 2] + Vector2(rng.randfn(0, 140), rng.randfn(0, 140))
		if _tree_ok(p):
			_tree(kinds[rng.randi() % 4], p)
	# заросли: кусты по всей карте
	for i in [1500, 3500, 6000][clampi(Game.quality, 0, 2)]:
		var p := Vector2(rng.randf_range(-980, 980), rng.randf_range(-980, 980))
		if _n1.get_noise_2dv(p * 5.0) > -0.05 and _tree_ok(p):
			put(["shrub_a", "shrub_b"][i % 2], p.x, p.y, rng.randf() * TAU, rng.randf_range(0.5, 1.3), 0.1)
	# трава возле важных мест
	for i in [4000, 9000, 16000][clampi(Game.quality, 0, 2)]:
		var c: Vector2 = [Vector2(home.x, home.z), Vector2(bases[0].x, bases[0].z), center, Vector2(bases[1].x, bases[1].z), city, Vector2(bases[2].x, bases[2].z), Vector2(-420, 250)][i % 7]
		var p := c + Vector2(rng.randfn(0, 75), rng.randfn(0, 75))
		if absf(p.x) < 985 and absf(p.y) < 985 and not on_road(p):
			put("grass", p.x, p.y, rng.randf() * TAU, rng.randf_range(0.9, 2.4), 0.02)

func _tree(k: String, p: Vector2) -> void:
	var s := rng.randf_range(0.75, 1.25)
	put(k, p.x, p.y, rng.randf() * TAU, s, 0.15)
	solid(on(p.x, p.y, 2.5 * s), Vector3(0.35, 6.0 * s, 0.35))
