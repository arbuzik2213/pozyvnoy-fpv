class_name World
extends Node3D
## Карта: рельеф, поля, посадки, дороги, застройка, базы. Всё от одного seed.

const SIZE := 2048.0
const N := 256            # клеток рельефа на сторону
const CELL := SIZE / N
const CHUNK := 32

var cfg: Dictionary = Game.MAPS["delta"]
var home0 := Vector3(-820, 0, 780)
var rng := RandomNumberGenerator.new()
var height := PackedFloat32Array()
var mix_img: Image
var home := Vector3(-820, 0, 780)      # наша точка запуска
var base := Vector3(560, 0, -520)      # база противника в поле
var bases: Array[Vector3] = [Vector3(600, 0, -500), Vector3(650, 0, 600), Vector3(60, 0, -780), Vector3(330, 0, 720), Vector3(-760, 0, -280)]
var roads: Array[PackedVector2Array] = []
var road: PackedVector2Array = []      # главная дорога
var street: PackedVector2Array = []
var city_street: PackedVector2Array = []
var center := Vector2(150, 90)         # село
var city := Vector2(-430, -420)        # микрорайон
var _mask: Image
var town := Vector2(-420, 250)         # городок на трассе
var streets: Array[PackedVector2Array] = []
var blocks: Array[Vector3] = []          # хрущёвки: их берут штурмом
var nodes: Array[Vector2] = []          # перекрёстки тротуаров
var links: Array = []                   # соседи перекрёстков
var fields: Array = []                 # [centre, half, angle]
var blocked: Array = []                # [Vector2, radius] куда не сажать деревья
var _n1 := FastNoiseLite.new()
var _inst := {}                        # модель -> Array[Transform3D]

var _t0 := 0
func _lap(n: String) -> void:
	if Game.autotest != "":
		printerr("LAP ", n, " ", Time.get_ticks_msec() - _t0)
		_t0 = Time.get_ticks_msec()

## Точка базового плана в координатах этой карты (зеркало).
func m2(x: float, z: float) -> Vector2:
	return Vector2(x * float(cfg["fx"]), z * float(cfg["fz"]))

func _mir(v: Vector2) -> Vector2:
	return m2(v.x, v.y)

func prepare() -> void:
	cfg = Game.MAPS[Game.map]
	home = Vector3(home0.x * float(cfg["fx"]), 0, home0.z * float(cfg["fz"]))
	for i in bases.size():
		bases[i] = Vector3(bases[i].x * float(cfg["fx"]), 0, bases[i].z * float(cfg["fz"]))
	center = _mir(center)
	city = _mir(city)
	town = _mir(town)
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
	_make_town()
	_make_farm()
	_make_poles()
	make_routes()
	_merge()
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

func _curve(src: Array[Vector2]) -> PackedVector2Array:
	var r: Array[Vector2] = []
	for v in src:
		r.append(_mir(v))
	var c := Curve2D.new()
	for i in r.size():
		var t := (r[mini(i + 1, r.size() - 1)] - r[maxi(i - 1, 0)]) * 0.18
		c.add_point(r[i], -t, t)
	return c.tessellate_even_length(5, 12.0)

## Сетка улиц: us вдоль главной, vs поперёк. Перекрёстки становятся точками для пешеходов.
func _grid(c: Vector2, d: Vector2, us: Array, vs: Array) -> void:
	var s := d.orthogonal()
	var base_i := nodes.size()
	for v: float in vs:
		streets.append(PackedVector2Array([c + d * us[0] + s * v, c + s * v, c + d * us[-1] + s * v]))
	for u: float in us:
		streets.append(PackedVector2Array([c + d * u + s * vs[0], c + d * u, c + d * u + s * vs[-1]]))
	for j in vs.size():
		for i in us.size():
			nodes.append(c + d * us[i] + s * vs[j])
			var l := []
			if i > 0:
				l.append(base_i + j * us.size() + i - 1)
			if i < us.size() - 1:
				l.append(base_i + j * us.size() + i + 1)
			if j > 0:
				l.append(base_i + (j - 1) * us.size() + i)
			if j < vs.size() - 1:
				l.append(base_i + (j + 1) * us.size() + i)
			links.append(l)

func _layout() -> void:
	road = _curve([Vector2(-985, 410), Vector2(-760, 380), Vector2(-420, 250), Vector2(-120, 150), _mir(center), Vector2(360, -60), Vector2(480, -260), Vector2(660, -390), Vector2(985, -560)] as Array[Vector2])
	roads = [road,
		_curve([_mir(center), Vector2(-60, -110), Vector2(-260, -260), _mir(city), Vector2(-640, -640), Vector2(-985, -760)] as Array[Vector2]),
		_curve([_mir(center), Vector2(330, 260), Vector2(520, 430), Vector2(780, 520), Vector2(985, 640)] as Array[Vector2]),
		_curve([_mir(city), Vector2(-200, -560), Vector2(-20, -660), Vector2(260, -720), Vector2(480, -700), Vector2(660, -390)] as Array[Vector2])]
	var dir := Vector2(0.45, 0.89).normalized()
	street = PackedVector2Array([center - dir * 260.0, center, center + dir * 260.0])
	streets.clear()
	nodes.clear()
	links.clear()
	city_street = PackedVector2Array([city - m2(0.7071, 0.7071) * 250.0, city, city + m2(0.7071, 0.7071) * 250.0])
	_grid(city, m2(0.7071, 0.7071), [-288.0, -144.0, 0.0, 144.0, 288.0], [-115.0, 0.0, 115.0])
	_grid(town, m2(0.90, -0.43).normalized(), [-165.0, -55.0, 55.0, 165.0], [-62.0, 0.0, 62.0])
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
	var flats := [[Vector2(home.x, home.z), 45.0], [center, 230.0], [city, 270.0], [town, 150.0]]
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
			if p.distance_to(center) < 255.0 or p.distance_to(city) < 310.0 or p.distance_to(town) < 180.0:
				c.b = 0.0
				c.g = 0.25
			if p.distance_to(Vector2(home.x, home.z)) < 70.0:
				c = Color(0, 0.42, 0, 0)
			for bb in bases:
				if p.distance_to(Vector2(bb.x, bb.z)) < 82.0:
					c = Color(0, 0.5, 0, 0)
			mix_img.set_pixel(x, z, c)
	_mask = Image.create(n, n, false, Image.FORMAT_L8)
	for r in roads:
		_paint_line(r, 4.0, 0)
	_paint_line(street, 3.2, 0)
	for st in streets:
		_paint_line(st, 3.4, 0)
	_paint_line(PackedVector2Array([Vector2(bases[0].x, bases[0].z), m2(660, -390)]), 3.0, 1)
	_paint_line(PackedVector2Array([m2(650, 600), m2(780, 520)]), 3.0, 1)
	_paint_line(PackedVector2Array([m2(60, -780), m2(20, -665)]), 3.0, 1)
	_paint_line(PackedVector2Array([Vector2(home.x, home.z), m2(-760, 380)]), 3.0, 1)
	# воронки
	for i in 420:
		var p := Vector2(rng.randf_range(-900, 900), rng.randf_range(-900, 900))
		if i < 240:
			p = Vector2(bases[i % 5].x, bases[i % 5].z).lerp([center, city][i % 2], rng.randf()) + Vector2(rng.randfn(0, 130), rng.randfn(0, 130))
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
				_mask.fill_rect(Rect2i(int(mp.x) - 1, int(mp.y) - 1, 3, 3).intersection(Rect2i(0, 0, 512, 512)), Color.WHITE)

func _make_terrain(rain: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	for k in [["grass_a", "leafy_grass", "Diffuse"], ["grass_n", "leafy_grass", "nor_gl"], ["dirt_a", "brown_mud_leaves_01", "Diffuse"],
			["dirt_n", "brown_mud_leaves_01", "nor_gl"], ["soil_a", "dirt_aerial_03", "Diffuse"], ["road_a", "clean_asphalt", "Diffuse"], ["road_n", "clean_asphalt", "nor_gl"], ["dry_a", "withered_grass", "Diffuse"]]:
		m.set_shader_parameter(k[0], Mats.tex(k[1], k[2]))
	m.set_shader_parameter("mixmap", ImageTexture.create_from_image(mix_img))
	m.set_shader_parameter("world_size", SIZE)
	m.set_shader_parameter("wet", rain)
	m.set_shader_parameter("snow", float(cfg["snow"]))
	m.set_shader_parameter("dry", float(cfg["dry"]))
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
	_inst[model].append(Transform3D(b.scaled(Vector3.ONE * sc), Vector3(x, minf(h(x, z), minf(minf(h(x + 0.8, z), h(x - 0.8, z)), minf(h(x, z + 0.8), h(x, z - 0.8)))) - sink, z)))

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

var _tb := {}
var _ts := {}
## Стволы одного квадрата висят на одном теле. Толщина и высота по модели дерева.
func _trunk(p: Vector3, r: float, l: float) -> void:
	var sk := Vector2i(int(r * 20.0), int(l * 2.0))
	if not _ts.has(sk):
		var cy := CylinderShape3D.new()
		cy.radius = maxf(sk.x / 20.0, 0.1)
		cy.height = maxf(sk.y / 2.0, 1.0)
		_ts[sk] = cy
	var c := Vector2i(floori(p.x / 128.0), floori(p.z / 128.0))
	if not _tb.has(c):
		var b := StaticBody3D.new()
		b.collision_layer = 1
		add_child(b)
		_tb[c] = b
	var id: int = _tb[c].create_shape_owner(_tb[c])
	_tb[c].shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, p + Vector3(0, l * 0.5 - 0.3, 0)))
	_tb[c].shape_owner_add_shape(id, _ts[sk])

## Насколько густа листва в точке: 0 снаружи, 1 в середине кроны.
func foliage(p: Vector3) -> float:
	var best := 0.0
	var c := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
	for x in range(c.x - 1, c.x + 2):
		for z in range(c.y - 1, c.y + 2):
			for q: Array in crowns.get(Vector2i(x, z), []):
				var d: Vector3 = (p - q[0]) / q[1]
				best = maxf(best, 1.0 - d.length())
	return best

var _sh_t := 0
## Точные стены включаются только у домов рядом с дроном, по несколько за кадр.
func near_shells(p: Vector3) -> void:
	for i in mini(24, shells.size()):
		_sh_t = (_sh_t + 1) % shells.size()
		var s := shells[_sh_t]
		s.detail(s.global_position.distance_to(p) < s.reach + (12.0 if s.fine else 0.0))

## Путь по дорогам от места до первой точки, где goal истинно. Поиск в ширину по всем дорогам и улицам.
func route(a: Vector2, goal: Callable) -> PackedVector2Array:
	var start := Vector2i(-1, 0)
	var best := 1e9
	for r in routes.size():
		for i in routes[r].size():
			var l := routes[r][i].distance_to(a)
			if l < best:
				best = l
				start = Vector2i(r, i)
	var out := PackedVector2Array()
	if start.x < 0:
		return out
	var from := {start: start}
	var q: Array[Vector2i] = [start]
	var head := 0
	var fin := Vector2i(-1, 0)
	while head < q.size():
		var c := q[head]
		head += 1
		if goal.call(routes[c.x][c.y]) and head > 4:
			fin = c
			break
		var next: Array[Vector2i] = [Vector2i(c.x, c.y - 1), Vector2i(c.x, c.y + 1)]
		for j: Array in junc.get(c, []):
			next.append(Vector2i(j[0], j[1]))
		for n in next:
			if n.y >= 0 and n.y < routes[n.x].size() and not from.has(n):
				from[n] = c
				q.append(n)
	if fin.x < 0:
		return out
	var rev := []
	var c := fin
	while c != start:
		rev.append(routes[c.x][c.y])
		c = from[c]
	rev.append(routes[start.x][start.y])
	var k := maxi(int(best / 12.0), 1)
	for i in k:
		out.append(a.lerp(rev[-1], float(i) / k))
	for i in range(rev.size() - 1, -1, -1):
		if out.is_empty() or out[-1].distance_to(rev[i]) > 2.0:
			out.append(rev[i])
	return out

## Ближайшая дверь дома: бойцы заходят в неё, а не сквозь стену.
func door(place: Vector3, p: Vector3) -> Vector3:
	var best := place
	var bl := 1e9
	for k in khr:
		if k.position.distance_to(place) < 1.0:
			for b in k._bays:
				if b % 5 == 2:
					var d := k.global_transform * Vector3((b - k._bays * 0.5 + 0.5) * Khrush.BAY, 0.3, -Khrush.DEPTH * 0.5 - 1.6)
					if d.distance_to(p) < bl:
						bl = d.distance_to(p)
						best = d
			return best
	for s in shells:
		if s.global_position.distance_to(place) < 1.0:
			return s.global_transform * Vector3(0, 0, 5.5)
	return best

## Перекрёстки: точки разных дорог ближе девяти метров.
func make_routes() -> void:
	for r in roads:
		routes.append(r)
	for st in streets:
		var o := PackedVector2Array()
		var n := int(st[0].distance_to(st[2]) / 14.0)
		for i in n + 1:
			o.append(st[0].lerp(st[2], float(i) / n))
		routes.append(o)
	var cell := {}
	for r in routes.size():
		for i in routes[r].size():
			var k := Vector2i((routes[r][i] / 12.0).floor())
			if not cell.has(k):
				cell[k] = []
			cell[k].append([r, i])
	for r in routes.size():
		for i in routes[r].size():
			var k := Vector2i((routes[r][i] / 12.0).floor())
			for x in range(-1, 2):
				for z in range(-1, 2):
					for q: Array in cell.get(k + Vector2i(x, z), []):
						if q[0] != r and routes[q[0]][q[1]].distance_to(routes[r][i]) < 9.0:
							var key := Vector2i(r, i)
							if not junc.has(key):
								junc[key] = []
							junc[key].append(q)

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

## Самая низкая точка под прямоугольником: по ней ставим, чтобы ничего не висело.
func low(x: float, z: float, hx: float, hz: float, yaw: float) -> float:
	var b := Basis(Vector3.UP, yaw)
	var y := h(x, z)
	for q in [Vector3(hx, 0, hz), Vector3(-hx, 0, hz), Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), Vector3(hx, 0, 0), Vector3(-hx, 0, 0), Vector3(0, 0, hz), Vector3(0, 0, -hz)]:
		var p: Vector3 = b * q
		y = minf(y, h(x + p.x, z + p.z))
	return y

const HOUSES := ["house_old", "house_scan", "house_wood"]
var _hi := 0
var houses: Array[Vector3] = []
var shells: Array[Shell] = []
var khr: Array[Khrush] = []
var places: Array[Vector3] = []          # магазины, лавки, дворы: сюда ходят по делам
var crowns := {}                          # кроны деревьев по клеткам 16 м
var routes: Array[PackedVector2Array] = []
var junc := {}                            # перекрёстки дорог
func put_solid(model: String, x: float, z: float, yaw := 0.0, sc := 1.0, shrink := 0.85) -> void:
	if model in HOUSES:
		# сельские дома: двенадцать своих детальных вариантов
		_hi += 1
		model = "khata_%d" % ((_hi * 5 + rng.randi() % 3) % 12)
		Mats.house(model)
		shrink = 0.95
	var a := Mats.aabb(model)
	var s := a.size * sc * Vector3(shrink, 1.0, shrink)
	var hx := s.x * 0.5
	var hz := s.z * 0.5
	if model.begins_with("khata"):
		for q in [0.0, 0.5, 1.0]:
			var c := Basis(Vector3.UP, yaw) * Vector3(lerpf(-hx, hx, q), 0, hz)
			if on_road(Vector2(x + c.x, z + c.z)) or on_road(Vector2(x - c.x, z - c.z)):
				return
		if not is_free(Vector2(x, z)):
			return
	var y := low(x, z, hx, hz, yaw)
	var top := h(x, z)
	# на склоне дом стоит на цоколе, вещи тонут до нижнего края
	var pos := Vector3(x, (maxf(y, top - 1.6) if model.begins_with("khata") else y - 0.06), z)
	if not _inst.has(model):
		_inst[model] = []
	_inst[model].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), pos))
	if model.begins_with("khata"):
		houses.append(pos)
		var sh := Shell.new()
		sh.boxes = House.cols[int(model.get_slice("_", 1))]
		sh.coarse = [[a.get_center() * sc, s]]
		sh.position = pos
		sh.rotation.y = yaw
		sh.reach = 34.0
		add_child(sh)
		shells.append(sh)
		block(x, z, maxf(s.x, s.z) * 0.6)
		return
	solid(pos + Basis(Vector3.UP, yaw) * (a.get_center() * sc), s, yaw)
	block(x, z, maxf(s.x, s.z) * 0.6)

func _flush() -> void:
	var q := clampi(Game.quality, 0, 2)
	var tree_d: float = [55.0, 85.0, 130.0][q]
	var far := {"grass": [22.0, 34.0, 55.0][q], "shrub_a": [40.0, 60.0, 95.0][q], "shrub_b": [40.0, 60.0, 95.0][q], "crate": 120.0, "sandbags": [140.0, 190.0, 260.0][q], "tyre": 90.0, "generator": 90.0, "bus": 420.0, "barrier": 220.0, "jerrycan": 60.0}
	for k in _inst:
		var mesh := Mats.mesh(k)
		if mesh == null:
			continue
		var is_tree := ResourceLoader.exists("res://assets/models/%s_far.glb" % k)
		var cs := 48.0 if k == "grass" else 64.0 if far.has(k) else 96.0 if is_tree else 192.0
		if k.begins_with("khata"):
			_cells(k, mesh, 96.0, [75.0, 115.0, 200.0][q] + 68.0, q > 0)
			_cells(k, Mats.mesh(k + "_lo"), 96.0, [700.0, 1000.0, 1500.0][q], false, [75.0, 115.0, 200.0][q] + 68.0)
			continue
		var end: float = tree_d + cs * 0.72 if is_tree else far.get(k, 900.0) + cs * 0.72
		_cells(k, mesh, cs, end, not (k == "grass" or k.begins_with("shrub") or (is_tree and q < 2)))
		if is_tree:
			_cells(k, Mats.mesh(k + "_far"), 512.0, 0.0, false)
	_inst.clear()

func _cells(k: String, mesh: Mesh, cs: float, end: float, shadow: bool, begin := 0.0) -> void:
	var cells := {}
	for t: Transform3D in _inst[k]:
		var c := Vector2i(floori(t.origin.x / cs), floori(t.origin.z / cs))
		if not cells.has(c):
			cells[c] = []
		cells[c].append(t)
	for c: Vector2i in cells:
		var o := Vector3((c.x + 0.5) * cs, 0, (c.y + 0.5) * cs)
		o.y = h(o.x, o.z)
		var list: Array = cells[c]
		var buf := PackedFloat32Array()
		buf.resize(list.size() * 12)
		var i := 0
		for t: Transform3D in list:
			var b := t.basis
			var p := t.origin - o
			buf[i] = b.x.x
			buf[i + 1] = b.y.x
			buf[i + 2] = b.z.x
			buf[i + 3] = p.x
			buf[i + 4] = b.x.y
			buf[i + 5] = b.y.y
			buf[i + 6] = b.z.y
			buf[i + 7] = p.y
			buf[i + 8] = b.x.z
			buf[i + 9] = b.y.z
			buf[i + 10] = b.z.z
			buf[i + 11] = p.z
			i += 12
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		mm.buffer = buf
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = o
		if k == "grass" or k.begins_with("shrub"):
			mi.material_override = _sway(k, mesh)
		mi.visibility_range_end = end
		mi.visibility_range_begin = begin
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

var _sw := {}
func _sway(k: String, mesh: Mesh) -> Material:
	if not _sw.has(k):
		var src := mesh.surface_get_material(0) as StandardMaterial3D
		if src == null or src.albedo_texture == null or mesh.get_surface_count() > 1:
			_sw[k] = null
		else:
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/sway.gdshader")
			m.set_shader_parameter("tex", src.albedo_texture)
			m.set_shader_parameter("tint", src.albedo_color)
			m.set_shader_parameter("snow", float(cfg["snow"]))
			_sw[k] = m
	return _sw[k]

## Разметка: прерывистая осевая и сплошные по краям городских улиц.
func _marks() -> void:
	var white := Mats.flat(Color(0.62, 0.62, 0.58), 0.95)
	for st in streets:
		var d := (st[2] - st[0]).normalized()
		var l := st[0].distance_to(st[2])
		var t := 6.0
		while t < l - 6.0:
			var p := st[0] + d * t
			var cross := false
			for o in streets:
				cross = cross or (o != st and dist_line(p, o) < 5.5)
			if not cross:
				_part(on(p.x, p.y, 0.025), Vector3(2.6, 0.03, 0.13), white, -d.angle())
			else:
				# зебра перед перекрёстком
				pass
			t += 6.5

# Мелочь (брёвна, столбы, заборы, брустверы) склеивается в крупные куски по материалу.
var _bake := {}
func stat(mesh: Mesh, m: Material, t: Transform3D) -> void:
	var k := [m, Vector2i(floori(t.origin.x / 200.0), floori(t.origin.z / 200.0))]
	if not _bake.has(k):
		_bake[k] = []
	_bake[k].append([mesh, t])

func _merge() -> void:
	for n in get_children():
		_collect(n, n)
	for k in _bake:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for a in _bake[k]:
			st.append_from(a[0], 0, a[1])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = k[0]
		mi.visibility_range_end = [420.0, 600.0, 900.0][Game.quality]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if Game.quality < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
	_bake.clear()

func _collect(n: Node, top: Node) -> void:
	if n is Khrush or n is Shell or n.has_meta("keep"):
		return
	for c in n.get_children():
		_collect(c, top)
	if n is MeshInstance3D and n.material_override != null and n.mesh != null:
		if n.mesh is ArrayMesh and n.mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
			return
		var t: Transform3D = n.transform
		var p := n.get_parent()
		while p != self and p is Node3D:
			t = p.transform * t
			p = p.get_parent()
		stat(n.mesh, n.material_override, t)
		n.get_parent().remove_child(n)
		n.queue_free()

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
	_camp()
	_trench(Vector2(base.x - 95, base.z + 60), Vector2(base.x + 10, base.z + 108))
	_trench(Vector2(base.x - 110, base.z - 70), Vector2(base.x - 92, base.z + 20))

func _part(p: Vector3, sz: Vector3, m: Material, yaw := 0.0, rot := Vector3.ZERO) -> void:
	var b := BoxMesh.new()
	b.size = sz
	stat(b, m, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_euler(rot), p))

## Лагерь: палатки, контейнеры, вышка, габионы, навесы, ящики.
func _camp() -> void:
	var b := Vector2(base.x, base.z)
	var cloth := Mats.flat(Color(0.16, 0.175, 0.10), 1.0)
	var steel := Mats.world("corrugated_iron", 2.4, Color(0.42, 0.46, 0.36))
	var rust := Mats.world("corrugated_iron", 2.4, Color(0.60, 0.42, 0.32))
	var wood := Mats.world("brown_planks_03", 1.6)
	var conc := Mats.world("preconcrete_wall_001", 2.4, Color(0.75, 0.73, 0.7))
	var sand := Mats.flat(Color(0.36, 0.31, 0.22), 1.0)
	for i in 4:
		# палатка: призма
		var a := i * 0.5 + 2.3
		var p := b + Vector2.from_angle(a) * 46.0
		var yaw := -a
		var pm := PrismMesh.new()
		pm.size = Vector3(5.2, 2.0, 8.0)
		var o := Vector3(p.x, low(p.x, p.y, 2.6, 4.0, yaw), p.y)
		stat(pm, cloth, Transform3D(Basis(Vector3.UP, yaw), o + Vector3(0, 2.5, 0)))
		_part(o + Vector3(0, 0.75, 0), Vector3(5.0, 1.5, 7.8), cloth, yaw)
		_part(o + Basis(Vector3.UP, yaw) * Vector3(0, 0.9, 3.92), Vector3(1.4, 1.7, 0.05), Mats.flat(Color(0.02, 0.02, 0.02)), yaw)
		solid(o + Vector3(0, 1.5, 0), Vector3(5.0, 3.0, 7.8), yaw)
	for i in 5:
		var p := b + Vector2(-34 + (i % 3) * 7.0, -44 + int(i / 3.0) * 3.2)
		var y := 1.3
		_part(on(p.x, p.y, y), Vector3(6.0, 2.6, 2.4), steel if i % 2 == 0 else rust, 0.12 * i)
		solid(on(p.x, p.y, y), Vector3(6.0, 2.6, 2.4), 0.12 * i)
	# вышка
	for k in [0, 1]:
		var p := b + Vector2.from_angle(0.6 + k * PI) * 66.0
		var o := on(p.x, p.y)
		for x in [-1.1, 1.1]:
			for z in [-1.1, 1.1]:
				_part(o + Vector3(x, 3.5, z), Vector3(0.2, 7.0, 0.2), wood)
		for y in [2.2, 4.4]:
			_part(o + Vector3(0, y, 1.1), Vector3(3.0, 0.12, 0.1), wood, 0.0, Vector3(0, 0, 0.7))
			_part(o + Vector3(0, y, -1.1), Vector3(3.0, 0.12, 0.1), wood, 0.0, Vector3(0, 0, -0.7))
		_part(o + Vector3(0, 6.9, 0), Vector3(3.0, 0.15, 3.0), wood)
		for z in [-1.45, 1.45]:
			_part(o + Vector3(0, 7.5, z), Vector3(3.0, 1.1, 0.08), wood)
			_part(o + Vector3(z, 7.5, 0), Vector3(0.08, 1.1, 3.0), wood)
		_part(o + Vector3(0, 9.4, 0), Vector3(3.6, 0.1, 3.6), rust, 0.0, Vector3(0.12, 0, 0))
		for x in [-1.3, 1.3]:
			_part(o + Vector3(x, 8.6, 0), Vector3(0.12, 1.6, 0.12), wood)
		solid(o + Vector3(0, 4.7, 0), Vector3(2.6, 9.4, 2.6))
	# габионы стеной вокруг штаба
	for i in 22:
		var a := TAU * i / 22.0
		if i % 11 < 2:
			continue
		var p := b + Vector2.from_angle(a) * 15.0
		_part(on(p.x, p.y, 0.7), Vector3(3.6, 1.5, 1.2), sand, -a + PI * 0.5)
	# штаб: бетонная коробка
	_part(on(b.x, b.y, 0.5), Vector3(9.0, 5.0, 6.5), conc)
	_part(on(b.x, b.y, 3.1), Vector3(9.8, 0.3, 7.2), conc)
	_part(on(b.x, b.y + 3.27, 1.1), Vector3(1.3, 2.2, 0.05), Mats.flat(Color(0.03, 0.03, 0.03)))
	for x in [-3.0, 3.0]:
		_part(on(b.x + x, b.y + 3.27, 1.8), Vector3(1.4, 0.7, 0.05), Mats.flat(Color(0.03, 0.03, 0.03)))
	solid(on(b.x, b.y, 1.6), Vector3(9.0, 3.2, 6.5))
	# навес для техники
	for k in [-1, 1]:
		var p := b + Vector2(40, 14 * k)
		for x in [-4.5, 4.5]:
			for z in [-3.2, 3.2]:
				_part(on(p.x + x, p.y + z, 1.7), Vector3(0.18, 3.4, 0.18), wood)
		_part(on(p.x, p.y, 3.5), Vector3(10.0, 0.1, 7.4), rust, 0.0, Vector3(0.07, 0, 0))
	for i in 10:
		put(["crate", "crate2", "crate"][i % 3], b.x + 22 + (i % 5) * 1.3, b.y - 26 + int(i / 5.0) * 1.0, 0.1 * i)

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
	for a in [[-120, 330], [420, 130], [-680, 60], [300, -420], [-100, -350], [820, 80], [-600, -120], [120, 480], [-560, 480], [-250, 620], [800, -260], [-160, -880], [520, 250], [-900, 80], [-700, 620], [-420, 780], [-150, 160], [180, 560], [700, 330], [880, 420], [740, -60], [560, -80], [140, -330], [-330, -820], [-820, -520], [420, -880], [-60, 860], [620, 820]]:
		for i in 9:
			var p := m2(a[0], a[1]) + Vector2.from_angle(i * 2.2) * (16.0 + i * 6.5)
			if not on_road(p):
				put_solid(["house_old", "house_scan", "house_wood", "house_wood"][(i + int(absf(a[0]))) % 4], p.x, p.y, i * 1.4)
				if i % 2 == 0:
					_fence(p + Vector2(-9, 8), p + Vector2(9, 8))
		var fp := m2(a[0], a[1])
		put("crate", fp.x + 6.0, fp.y + 4.0, 0.7)
	for r in roads:
		for i in range(10, r.size() - 10, 4):
			if rng.randf() < 0.40:
				continue
			var nrm := (r[i + 1] - r[i]).normalized().orthogonal() * (20.0 if rng.randf() < 0.5 else -20.0)
			var p := r[i] + nrm
			if not on_road(p) and is_free(p) and p.distance_to(Vector2(home.x, home.z)) > 120.0:
				put_solid(["house_wood", "house_old", "house_scan", "ruin_small"][rng.randi() % 4], p.x, p.y, -nrm.angle() + PI * 0.5)
	for a in [[410, 350, 0.6], [-200, 265, 2.1], [330, -150, 1.2], [-260, -330, 0.3], [560, -330, 2.6], [-520, 300, 1.0]]:
		var wp := m2(a[0], a[1])
		put_solid("wreck2", wp.x, wp.y, a[2], 1.0, 0.45)
	for a in [[-330, 190], [300, 60], [-340, -300], [60, -690]]:
		_trench(m2(a[0], a[1]), m2(a[0] + 70.0, a[1] + 45.0))

func _make_village() -> void:
	var d := (street[1] - street[0]).normalized()
	var s := d.orthogonal()
	for i in range(-10, 11):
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
	bm.size = Vector3(2.35, 1.5, 0.06)
	for i in n:
		if rng.randf() < 0.28:
			continue
		var p := a.lerp(b, (i + 0.5) / n)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = Mats.world("brown_planks_03", 1.6)
		mi.position = on(p.x, p.y, 0.6)
		mi.rotation = Vector3(rng.randf_range(-0.12, 0.2), -(b - a).angle(), rng.randf_range(-0.05, 0.05))
		mi.visibility_range_end = 260.0
		add_child(mi)

func _block_ok(p: Vector2, d: Vector2, half: float, w: float) -> bool:
	var s := d.orthogonal()
	for q: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for e: float in [-1.0, 0.0, 1.0]:
			if on_road(p + d * half * q + s * w * e):
				return false
	return true

func _panel(p: Vector2, d: Vector2, floors: int, bays: int, dmg: float) -> bool:
	var half := bays * 1.6
	if not _block_ok(p, d, half, 7.0) or not is_free(p):
		return false
	var b := Khrush.new()
	b.setup(rng.randi(), floors, dmg, bays)
	var yaw := -d.angle()
	b.position = Vector3(p.x, low(p.x, p.y, half, 6.5, yaw) - 0.1, p.y)
	b.rotation.y = yaw
	add_child(b)
	for q: float in [-0.6, 0.0, 0.6]:
		var c := p + d * half * q
		block(c.x, c.y, 13)
	blocks.append(b.position)
	khr.append(b)
	shells.append(b.shell)
	return true

## Город: кварталы хрущёвок по сетке улиц, между ними дворы с площадками, лавками, гаражами.
func _make_city() -> void:
	var d := m2(0.7071, 0.7071)
	var s := d.orthogonal()
	var us := [-248.0, -184.0, -104.0, -40.0, 40.0, 104.0, 184.0, 248.0]
	for u: float in us:
		for v: float in [-143.0, -84.0, -31.0, 31.0, 84.0, 143.0]:
			_panel(city + d * u + s * v, d, 9 if absf(v) > 140.0 and int(u) % 3 == 0 else rng.randi_range(4, 6), 11, rng.randf_range(0.0, 0.9) if rng.randf() < 0.6 else 0.12)
	# поперечные дома замыкают дворы, дальние ряды уходят к окраине
	for u: float in [-272.0, -160.0, -128.0, -16.0, 16.0, 128.0, 160.0, 272.0]:
		for v: float in [-57.0, 57.0]:
			_panel(city + d * u + s * v, s, rng.randi_range(4, 5), 10, rng.randf_range(0.0, 0.8) if rng.randf() < 0.5 else 0.08)
	for u: float in [-210.0, -126.0, -42.0, 42.0, 126.0, 210.0]:
		for v: float in [-192.0, 192.0]:
			_panel(city + d * u + s * v, d, 5, 13, rng.randf_range(0.1, 0.95))
	for u: float in [-216.0, -72.0, 72.0, 216.0]:
		for v: float in [-57.0, 57.0]:
			_yard(city + d * u + s * v, d)
	for i in 9:
		_shop(city + d * (-270.0 + i * 66.0) + s * (13.5 if i % 2 == 0 else -13.5), d if i % 2 == 0 else -d, i)
	_street_stuff(d)
	_marks()
	# машины у тротуаров
	for st in streets:
		var dd := (st[2] - st[0]).normalized()
		var t := 22.0
		while t < st[0].distance_to(st[2]) - 20.0:
			var e := 1.0 if rng.randf() < 0.5 else -1.0
			var q := st[0] + dd * t + dd.orthogonal() * e * 8.6
			if rng.randf() < 0.5 and is_free(q) and not on_road(q):
				put_solid(["lada", "vaz", "covered_car", "pickup_red"][rng.randi() % 4], q.x, q.y, -dd.angle() + PI * 0.5 + rng.randf_range(-0.06, 0.06))
			t += rng.randf_range(16, 34)
	put_solid("ruin_wall", city.x + s.x * 160.0, city.y + s.y * 160.0, 0.4)

## Городок: двух- и трёхэтажки у дороги, по краям частные дома.
func _make_town() -> void:
	var d := m2(0.90, -0.43).normalized()
	var s := d.orthogonal()
	for u: float in [-110.0, 0.0, 110.0]:
		for v: float in [-31.0, 31.0]:
			_panel(town + d * u + s * v, d, rng.randi_range(2, 3), 11, rng.randf_range(0.0, 0.7))
	for u: float in [-82.0, -28.0, 28.0, 82.0]:
		for v: float in [-80.0, 80.0]:
			var p := town + d * u + s * v
			if not on_road(p):
				put_solid("house_old", p.x, p.y, -d.angle())
	for i in 5:
		_shop(town + d * (-130.0 + i * 62.0) + s * (12.0 if i % 2 == 0 else -12.0), d if i % 2 == 0 else -d, i + 3)
	_yard(town + d * 137.0 + s * 31.0, d)

## Двор: площадка, лавки, бельевая верёвка, гаражи, машины, деревья.
func _yard(c: Vector2, d: Vector2) -> void:
	var s := d.orthogonal()
	var yaw := -d.angle()
	var metal := Mats.flat(Color(0.55, 0.22, 0.14), 0.7)
	var blue := Mats.flat(Color(0.18, 0.32, 0.48), 0.7)
	var wood := Mats.world("brown_planks_03", 1.2)
	var conc := Mats.world("concrete_wall_006", 2.0, Color(0.7, 0.68, 0.64))
	var rust := Mats.world("corrugated_iron", 2.2, Color(0.50, 0.42, 0.36))
	var o := on(c.x, c.y)
	# песочница, качели, горка
	for k in 4:
		var q := Vector2.from_angle(k * PI * 0.5) * 1.6
		_part(o + Vector3(q.x, 0.15, q.y), Vector3(3.3, 0.3, 0.12), wood, -q.angle() + PI * 0.5)
	var w := c + d * 7.0
	for e in [-1.6, 1.6]:
		_part(on(w.x + s.x * e, w.y + s.y * e, 1.1), Vector3(0.1, 2.2, 0.1), blue)
	_part(on(w.x, w.y, 2.2), Vector3(0.1, 0.1, 3.3), blue, yaw)
	for e in [-0.7, 0.7]:
		_part(on(w.x + s.x * e, w.y + s.y * e, 0.5), Vector3(0.5, 0.05, 0.25), wood, yaw)
		_part(on(w.x + s.x * e, w.y + s.y * e, 1.35), Vector3(0.02, 1.7, 0.02), metal)
	var g := c - d * 7.0
	_part(on(g.x, g.y, 1.0), Vector3(3.2, 0.08, 0.6), metal, yaw, Vector3(0, 0, 0.55))
	_part(on(g.x + d.x * 1.4, g.y + d.y * 1.4, 1.0), Vector3(0.6, 2.0, 0.6), blue, yaw)
	# лавки
	for k in 4:
		var p := c + d * (-12.0 + k * 8.0) + s * 8.0
		_part(on(p.x, p.y, 0.42), Vector3(1.7, 0.06, 0.4), wood, yaw)
		_part(on(p.x + s.x * 0.2, p.y + s.y * 0.2, 0.72), Vector3(1.7, 0.4, 0.05), wood, yaw)
		for e in [-0.7, 0.7]:
			_part(on(p.x + d.x * e, p.y + d.y * e, 0.2), Vector3(0.1, 0.4, 0.38), conc, yaw)
	places.append(o)
	places.append(on(c.x + s.x * 7.0, c.y + s.y * 7.0))
	# гаражи в ряд
	for k in 5:
		var p := c + d * (-30.0 + k * 3.6) - s * 4.0
		_part(on(p.x, p.y, 1.1), Vector3(3.4, 2.3, 5.4), rust, yaw)
	var gp := c + d * -22.8 - s * 4.0
	solid(on(gp.x, gp.y, 1.1), Vector3(18.0, 2.3, 5.4), yaw)
	for k in 3:
		var p := c + d * (14.0 + k * 5.5) + s * 2.0
		if is_free(p) and not on_road(p):
			put_solid(["lada", "vaz", "covered_car"][k], p.x, p.y, yaw + PI * 0.5 + rng.randf_range(-0.1, 0.1))
	for k in 7:
		var p := c + d * rng.randf_range(-36, 36) + s * rng.randf_range(-13, 13)
		if _tree_ok(p):
			_tree(["birch_b", "birch_a", "birch_c"][k % 3], p)

## Магазинчик: витрина, вывеска, козырёк.
func _shop(p: Vector2, d: Vector2, k: int) -> void:
	if not _block_ok(p, d, 5.0, 3.6) or not is_free(p):
		return
	var yaw := -d.angle()
	var bs := Basis(Vector3.UP, yaw)
	var y := low(p.x, p.y, 5.0, 3.5, yaw)
	var o := Vector3(p.x, y, p.y)
	var wall := Mats.world("grey_plaster_02", 2.4, [Color(0.9, 0.88, 0.8), Color(0.78, 0.84, 0.82), Color(0.88, 0.78, 0.66)][k % 3])
	var sign_: Color = [Color(0.62, 0.12, 0.08), Color(0.08, 0.32, 0.20), Color(0.10, 0.22, 0.50), Color(0.72, 0.50, 0.08)][k % 4]
	_part(o + Vector3(0, 0.6, 0), Vector3(10.0, 6.4, 7.0), wall, yaw)
	_part(o + Vector3(0, 3.85, 0), Vector3(10.6, 0.25, 7.6), Mats.world("grey_plaster_02", 2.4, Color(1.1, 1.1, 1.08)), yaw)
	_part(o + bs * Vector3(0, 3.15, 3.6), Vector3(8.6, 0.8, 0.16), Mats.flat(sign_, 0.6), yaw)
	_part(o + bs * Vector3(-1.6, 1.45, 3.52), Vector3(5.2, 1.9, 0.06), Mats.flat(Color(0.05, 0.065, 0.075), 0.1), yaw)
	for e in [-4.2, -1.6, 1.0]:
		_part(o + bs * Vector3(e, 1.45, 3.56), Vector3(0.1, 2.0, 0.08), Mats.flat(Color(0.82, 0.81, 0.77)), yaw)
	_part(o + bs * Vector3(2.9, 1.15, 3.54), Vector3(1.3, 2.2, 0.08), Mats.flat(Color(0.10, 0.09, 0.08)), yaw)
	_part(o + bs * Vector3(0, 2.62, 4.1), Vector3(9.0, 0.08, 1.3), Mats.flat(sign_ * 0.7, 0.7), yaw, Vector3(0.16, 0, 0))
	solid(o + Vector3(0, 1.9, 0), Vector3(10, 3.8, 7), yaw)
	block(p.x, p.y, 7)
	var dp := p + Vector2(bs.z.x, bs.z.z) * 5.5
	places.append(on(dp.x, dp.y))

## Фонари, бордюры с деревьями, остановки, урны вдоль улиц.
func _street_stuff(_d: Vector2) -> void:
	var post := Mats.flat(Color(0.28, 0.29, 0.28), 0.6)
	var head := Mats.flat(Color(0.85, 0.82, 0.70), 0.5)
	for st in streets:
		var dir := (st[2] - st[0]).normalized()
		var n := dir.orthogonal()
		var l := st[0].distance_to(st[2])
		# тротуары с бордюром, разорваны на перекрёстках
		var slab := Mats.world("pavement_03", 2.4, Color(1.05, 1.08, 1.12))
		var curb := Mats.flat(Color(0.48, 0.47, 0.44))
		var tt := 4.0
		while tt < l - 4.0:
			for e: float in [-1.0, 1.0]:
				var q := st[0] + dir * tt + n * e * 5.6
				var cross := false
				for o in streets:
					if o != st and dist_line(q, o) < 6.5:
						cross = true
				for o in roads:
					if absf((o[1] - o[0]).normalized().dot(dir)) < 2.0 and dist_line(q, o) < 4.6:
						cross = true
				if not cross:
					_part(on(q.x, q.y, 0.02), Vector3(8.2, 0.16, 2.2), slab, -dir.angle())
					var c := q - n * e * 1.2
					_part(on(c.x, c.y, 0.05), Vector3(8.2, 0.22, 0.2), curb, -dir.angle())
			tt += 8.0
		var k := 0
		var t := 14.0
		while t < l - 8.0:
			var e := 1.0 if k % 2 == 0 else -1.0
			var p := st[0] + dir * t + n * e * 8.4
			if not on_road(p) and is_free(p):
				if k % 3 == 2:
					_tree(["birch_a", "birch_c"][k % 2], p)
				else:
					_part(on(p.x, p.y, 3.6), Vector3(0.16, 7.2, 0.16), post)
					_part(on(p.x - n.x * e * 1.0, p.y - n.y * e * 1.0, 7.2), Vector3(2.4, 0.1, 0.1), post, -n.angle())
					_part(on(p.x - n.x * e * 2.1, p.y - n.y * e * 2.1, 7.12), Vector3(0.6, 0.12, 0.26), head, -n.angle())
					solid(on(p.x, p.y, 3.6), Vector3(0.25, 7.2, 0.25))
			k += 1
			t += 17.0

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
	for g in int(cfg["groves"]):
		var c := Vector2(rng.randf_range(-850, 850), rng.randf_range(-850, 850))
		if c.distance_to(town) < 200.0 or c.distance_to(center) < 300.0 or c.distance_to(city) < 330.0 or c.distance_to(town) < 200.0 or bases.any(func(bb: Vector3) -> bool: return c.distance_to(Vector2(bb.x, bb.z)) < 220.0) or c.distance_to(Vector2(home.x, home.z)) < 110.0:
			continue
		for i in 80:
			var p := c + Vector2(rng.randfn(0, 48), rng.randfn(0, 48))
			if absf(p.x) < 985 and absf(p.y) < 985 and _tree_ok(p):
				_tree("pine_a" if rng.randf() < float(cfg["pines"]) else kinds[rng.randi() % 4], p)
	for i in 240:
		var p: Vector2 = [center, city][i % 2] + Vector2(rng.randfn(0, 140), rng.randfn(0, 140))
		if _tree_ok(p):
			_tree(kinds[rng.randi() % 4], p)
	# заросли: кусты по всей карте
	for i in [1200, 2600, 5000][clampi(Game.quality, 0, 2)]:
		var p := Vector2(rng.randf_range(-980, 980), rng.randf_range(-980, 980))
		if _n1.get_noise_2dv(p * 5.0) > -0.05 and _tree_ok(p):
			put(["shrub_a", "shrub_b"][i % 2], p.x, p.y, rng.randf() * TAU, rng.randf_range(0.5, 1.3), 0.1)
	# трава возле важных мест
	for i in [3000, 9000, 22000][clampi(Game.quality, 0, 2)]:
		var c: Vector2 = [Vector2(home.x, home.z), Vector2(bases[0].x, bases[0].z), center, Vector2(bases[1].x, bases[1].z), city, Vector2(bases[2].x, bases[2].z), m2(-420, 250)][i % 7]
		var p := c + Vector2(rng.randfn(0, 75), rng.randfn(0, 75))
		if absf(p.x) < 985 and absf(p.y) < 985 and not on_road(p):
			put("grass", p.x, p.y, rng.randf() * TAU, rng.randf_range(0.9, 2.4), 0.02)

func _tree(k: String, p: Vector2) -> void:
	var s := rng.randf_range(0.75, 1.25)
	put(k, p.x, p.y, rng.randf() * TAU, s, 0.15)
	var a := Mats.aabb(k).size * s
	var o := on(p.x, p.y)
	var pine := k.begins_with("pine")
	_trunk(o, 0.17 * s, a.y * (0.8 if pine else 0.7))
	var lo := a.y * (0.14 if pine else 0.30)
	var cc := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
	if not crowns.has(cc):
		crowns[cc] = []
	crowns[cc].append([o + Vector3(0, (a.y + lo) * 0.5, 0), Vector3(a.x * 0.44, (a.y - lo) * 0.52, a.z * 0.44)])
