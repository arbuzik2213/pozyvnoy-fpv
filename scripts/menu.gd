extends Node3D
## Меню: блиндаж оператора. Один экран без прокрутки: внизу карточки со стрелками и большая кнопка «В полёт».

var cam: Camera3D
var ui: Control
var lamp: OmniLight3D
var overlay: Control
var rx: Receiver
var _back: Control
var _list: VBoxContainer
var _note: Label
var _moving := false
var flight: Node            # не пусто, когда комната открыта посреди вылета
var visor: Visor
var items: Array = []       # предметы, которые можно взять в руки: {n, c, r, home}
var _item := {}
var _rot := Basis.IDENTITY
var _spin := Vector2.ZERO
var _held := false
var _hs: Node3D
var _state: Label
var _ask_dr: Button
var _patch: Patch
var _photo: TextureRect
var _cal := {}
var _cal_l: Label
var _hand: OmniLight3D
var _t := 0.0
var _busy := false
var _cards := {}
var _info: Label

func _ready() -> void:
	if flight == null:
		Game.apply_video(true)
	visor = Visor.new()
	add_child(visor)
	_room()
	_make_ui()
	if flight != null:
		return
	if not Game.last_result.is_empty():
		_result()
	if Game.autotest != "":
		_autotest()

# ---------- комната ----------
func _box(p: Vector3, s: Vector3, m: Material, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = s
	mi.mesh = b
	mi.material_override = m
	mi.position = p
	mi.rotation = rot
	(parent if parent else self).add_child(mi)
	return mi

func _prop(n: String, p: Vector3, yaw := 0.0, s := 1.0) -> Node3D:
	var m := Mats.scene(n)
	m.position = p
	m.rotation.y = yaw
	m.scale = Vector3.ONE * s
	add_child(m)
	return m

## Запомнить предмет: центр и радиус по его сеткам.
func _take(n: Node3D) -> void:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = mi.transform
		var p := mi.get_parent()
		while p != n and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		items.append({"n": n, "c": box.get_center(), "r": box.size.length() * 0.5, "home": n.transform})

func _room() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.01, 0.009)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.40, 0.42, 0.45)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 1.6
	var wood := Mats.world("brown_planks_03", 1.5, Color(0.55, 0.50, 0.44))
	var dirt := Mats.world("brown_mud_leaves_01", 2.0, Color(0.6, 0.55, 0.5))
	_box(Vector3(0, -0.05, 0.4), Vector3(8.4, 0.1, 6), dirt)
	_box(Vector3(0, 2.45, 0.4), Vector3(8.4, 0.1, 6), wood)
	_box(Vector3(0, 1.2, -2.0), Vector3(8.4, 2.6, 0.1), wood)
	_box(Vector3(-3.9, 1.2, 0.4), Vector3(0.1, 2.6, 6), dirt)
	_box(Vector3(3.9, 1.2, 0.4), Vector3(0.1, 2.6, 6), wood)
	_box(Vector3(0, 1.2, 3.3), Vector3(8.4, 2.6, 0.1), dirt)
	var lm := CylinderMesh.new()
	lm.top_radius = 0.1
	lm.bottom_radius = 0.11
	lm.height = 8.2
	lm.radial_segments = 14
	for i in 11:
		var l := MeshInstance3D.new()
		l.mesh = lm
		l.material_override = wood
		l.rotation = Vector3(0, 0, PI * 0.5)
		l.position = Vector3(0, 2.32, -1.9 + i * 0.36)
		add_child(l)
	for p in [Vector3(-2.2, 1.2, -1.85), Vector3(2.2, 1.2, -1.85), Vector3(2.2, 1.2, 0.4)]:
		var l := MeshInstance3D.new()
		l.mesh = lm
		l.material_override = wood
		l.position = p
		add_child(l)
	var desk := Mats.world("brown_planks_03", 0.9, Color(0.72, 0.65, 0.56))
	_box(Vector3(0.0, 0.74, -1.45), Vector3(3.4, 0.05, 0.9), desk)
	for x in [-1.6, 1.6]:
		for z in [-1.8, -1.1]:
			_box(Vector3(x, 0.37, z), Vector3(0.08, 0.74, 0.08), desk)
	_take(_laptop(Vector3(0.0, 0.765, -1.42)))
	rx = Receiver.new()
	rx.position = Vector3(0.66, 0.765, -1.48)
	rx.rotation.y = -0.30
	add_child(rx)
	rx.pick_file.connect(_pick)
	_take(_prop("thermos", Vector3(-0.48, 0.765, -1.62), 0.4))
	_take(_prop("fpv", Vector3(-0.68, 0.79, -1.3), 2.5, 1.15))
	_hs = _prop("headset", Vector3(0.30, 0.765, -1.10), 2.7, 0.85)
	_take(_hs)
	_take(_prop("crate2", Vector3(1.85, 0, -0.35), 1.45))
	_take(_prop("crate2", Vector3(-1.95, 0, -1.2), 1.4))
	_take(_prop("jerrycan", Vector3(-1.2, 0, -1.7), 0.6))
	_prop("shelf", Vector3(1.9, 0, -1.75), 0.0, 0.95)
	_take(_prop("crate", Vector3(1.9, 1.02, -1.75), 0.1, 0.5))
	_take(_prop("ak", Vector3(-1.5, 0.79, -1.5), 1.2))
	var tx := Mats.scene("tx")
	var txr := Node3D.new()
	txr.position = Vector3(0.0, 0.80, -1.10)
	tx.rotation.x = -PI * 0.5 + 0.12
	tx.position = Vector3(0, 0, 0.10)
	txr.add_child(tx)
	add_child(txr)
	_take(txr)
	_crew()
	# карта на стене
	var mm := StandardMaterial3D.new()
	mm.roughness = 1.0
	_paper_m = mm
	mm.albedo_texture = _cached("paper", Color(0.80, 0.77, 0.66), Color(0.62, 0.47, 0.32), Color(0.35, 0.2, 0.15), Color(0.5, 0.6, 0.42), Color(0.7, 0.1, 0.08))
	for a in [[Vector3(-0.95, 1.5, -1.94), Vector2(0.95, 0.68), -0.02], [Vector3(1.0, 1.55, -1.94), Vector2(0.62, 0.45), 0.03]]:
		var mp := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = a[1]
		mp.mesh = q
		mp.material_override = mm
		mp.position = a[0]
		mp.rotation.z = a[2]
		add_child(mp)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0.15, 2.0, -0.95)
	lamp.light_color = Color(1.0, 0.82, 0.60)
	lamp.omni_range = 5.5
	lamp.light_energy = 1.7
	lamp.shadow_enabled = true
	add_child(lamp)
	_prop("lamp", Vector3(0.15, 2.25, -1.0), 0.05, 0.8)
	var cold := SpotLight3D.new()
	cold.position = Vector3(-2.0, 2.2, 1.6)
	cold.rotation_degrees = Vector3(-25, -30, 0)
	cold.light_color = Color(0.55, 0.68, 0.85)
	cold.light_energy = 1.4
	cold.spot_range = 7.0
	cold.spot_angle = 42.0
	add_child(cold)
	cam = Camera3D.new()
	cam.fov = 46
	cam.environment = e
	add_child(cam)
	rx.cam = cam
	cam.position = Vector3(0.0, 1.42, 0.35)
	cam.rotation_degrees = Vector3(-15, 0, 0)

## Пульт: корпус с ручками, два стика в кольцах, тумблеры, экранчик, антенна.
func _remote(p: Vector3, yaw: float, s := 1.0, parent: Node3D = null) -> Node3D:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	(parent if parent else self).add_child(n)
	var body := Mats.flat(Color(0.035, 0.037, 0.038), 0.5)
	var grip := Mats.flat(Color(0.016, 0.016, 0.016), 0.95)
	var met := Mats.flat(Color(0.45, 0.46, 0.46), 0.3)
	var org := Mats.flat(Color(0.75, 0.30, 0.05), 0.6)
	_box(Vector3(0, 0.028, 0), Vector3(0.185, 0.046, 0.125), body, Vector3.ZERO, n)
	_box(Vector3(0, 0.052, 0), Vector3(0.165, 0.004, 0.112), Mats.flat(Color(0.06, 0.062, 0.064), 0.6), Vector3.ZERO, n)
	for x: float in [-1.0, 1.0]:
		_box(Vector3(x * 0.092, 0.024, 0.028), Vector3(0.034, 0.046, 0.115), grip, Vector3(0, x * -0.16, 0), n)
		for a in [[0.027, 0.010, body, 0.056], [0.021, 0.004, met, 0.062], [0.0035, 0.032, met, 0.076], [0.008, 0.006, grip, 0.094]]:
			var mi := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = a[0]
			c.bottom_radius = a[0]
			c.height = a[1]
			c.radial_segments = 24
			mi.mesh = c
			mi.material_override = a[2]
			mi.position = Vector3(x * 0.05, a[3], -0.012)
			n.add_child(mi)
		for k in 2:
			_box(Vector3(x * (0.055 + k * 0.024), 0.066, -0.054), Vector3(0.005, 0.026, 0.005), met, Vector3(0.4 if k == 0 else -0.35, 0, 0), n)
		_box(Vector3(x * 0.03, 0.056, 0.042), Vector3(0.012, 0.005, 0.012), org, Vector3.ZERO, n)
	var scr := Mats.flat(Color(0.10, 0.26, 0.20), 0.2)
	_box(Vector3(0, 0.055, 0.038), Vector3(0.042, 0.003, 0.026), scr, Vector3.ZERO, n)
	_box(Vector3(0.0, 0.085, -0.068), Vector3(0.012, 0.11, 0.008), grip, Vector3(-0.35, 0, 0), n)
	_box(Vector3(0.0, 0.135, -0.086), Vector3(0.05, 0.014, 0.010), org, Vector3(-0.35, 0, 0), n)
	return n

## Товарищи за соседними столами: в очках, с пультами, у каждого свой экран и имя.
const CREW := [["Кедр", -2.75, 0.55], ["Шмель", 2.75, -0.55]]
var _mates: Array = []
func _crew() -> void:
	var desk := Mats.world("brown_planks_03", 0.9, Color(0.66, 0.58, 0.49))
	for c in CREW:
		var r := Node3D.new()
		r.position = Vector3(c[1], 0, -0.55)
		r.rotation.y = c[2]
		add_child(r)
		_box(Vector3(0, 0.72, -0.62), Vector3(1.15, 0.05, 0.6), desk, Vector3.ZERO, r)
		for x in [-0.5, 0.5]:
			_box(Vector3(x, 0.36, -0.8), Vector3(0.07, 0.72, 0.07), desk, Vector3.ZERO, r)
		_box(Vector3(0, 0.22, 0.12), Vector3(0.42, 0.44, 0.42), desk, Vector3.ZERO, r)
		var m := Mats.scene("rider_" + Game.side)
		m.rotation.y = PI
		m.position = Vector3(0, 0.52, 0.06)
		r.add_child(m)
		var ap := m.find_children("*", "AnimationPlayer", true, false)
		if ap.size() > 0 and (ap[0] as AnimationPlayer).has_animation("Ride"):
			(ap[0] as AnimationPlayer).get_animation("Ride").loop_mode = Animation.LOOP_LINEAR
			(ap[0] as AnimationPlayer).play("Ride", -1, 0.5)
		var g := RandomNumberGenerator.new()
		g.seed = 5
		Team.dress(m, Game.side, g)
		# очки на лице и пульт в руках держатся за кости
		var sk := m.find_children("*", "Skeleton3D", true, false)
		if sk.size() > 0:
			var s := sk[0] as Skeleton3D
			for i in s.get_bone_count():
				if s.get_bone_name(i).contains("Head_") or s.get_bone_name(i).ends_with(":Head"):
					var a := BoneAttachment3D.new()
					s.add_child(a)
					a.bone_name = s.get_bone_name(i)
					var hs := Mats.scene("headset")
					var bi := s.get_bone_global_rest(i).basis.inverse().orthonormalized()
					hs.transform = Transform3D(bi.scaled(Vector3.ONE * 0.95), bi * Vector3(0, 0.005, 0.105))
					a.add_child(hs)
					break
		var ctx := Mats.scene("tx")
		ctx.position = Vector3(0, 0.90, -0.30)
		ctx.rotation = Vector3(-PI * 0.5 + 0.35, PI, 0)
		r.add_child(ctx)
		_laptop_at(r, Vector3(0, 0.745, -0.66))
		var gl := OmniLight3D.new()
		gl.position = Vector3(0, 1.5, -0.5)
		gl.light_color = Color(0.75, 0.9, 1.0)
		gl.omni_range = 2.4
		gl.light_energy = 0.7
		r.add_child(gl)
		var l := Label3D.new()
		l.text = c[0]
		l.font_size = 40
		l.pixel_size = 0.0016
		l.outline_size = 10
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(0.42 if c[1] < 0 else -0.42, 1.30, -0.1)
		l.modulate = Color(0.95, 0.9, 0.75)
		r.add_child(l)
		_mates.append(l)

func _laptop_at(r: Node3D, p: Vector3) -> void:
	_box(p + Vector3(0, 0.02, 0), Vector3(0.38, 0.035, 0.26), Mats.flat(Color(0.05, 0.055, 0.05), 0.6), Vector3.ZERO, r)
	_box(p + Vector3(0, 0.16, -0.15), Vector3(0.38, 0.26, 0.02), Mats.flat(Color(0.05, 0.055, 0.05), 0.6), Vector3(-0.25, 0, 0), r)
	var sm := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.22)
	sm.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = MapView.photo(Game.map)
	m.albedo_color = Color(0.5, 0.75, 0.6)
	sm.material_override = m
	sm.position = p + Vector3(0, 0.163, -0.137)
	sm.rotation.x = -0.25
	r.add_child(sm)

## Товарищ говорит: подпись над головой на несколько секунд.
func mate_say(i: int, t: String) -> void:
	if i >= _mates.size():
		return
	var l: Label3D = _mates[i]
	l.text = CREW[i][0] + ": " + t
	l.width = 900
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var lid := l.get_instance_id()
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		var o := instance_from_id(lid) as Label3D
		if o != null:
			o.text = CREW[i][0])

# ---------- поворот головы ----------
var _swiped := 0.0
var _tap := false
var _yaw := 0.0
var _yaw_to := 0.0
func _turn_head(d: int) -> void:
	if not _busy and not _moving and not rx.focused and _item.is_empty():
		_yaw_to = clampf(_yaw_to + d * deg_to_rad(38), deg_to_rad(-76), deg_to_rad(76))

func _look_buttons() -> void:
	return
	for d in [-1, 1]:
		var b := Ui.osd(Ui.button("‹" if d < 0 else "›", func() -> void: _turn_head(-d)))
		b.add_theme_font_size_override("font_size", 30)
		b.anchor_left = 0.0 if d < 0 else 1.0
		b.anchor_right = b.anchor_left
		b.anchor_top = 0.42
		b.anchor_bottom = 0.42
		b.offset_left = 14 if d < 0 else -74
		b.offset_right = 74 if d < 0 else -14
		b.offset_top = -42
		b.offset_bottom = 42
		ui.add_child(b)

## Выбор борта: что попросить по рации.
func _choose() -> void:
	var v := _sheet("Какой борт запросить?")
	v.add_theme_constant_override("separation", 5)
	for k: String in Game.DRONES:
		var dr: Dictionary = Game.DRONES[k]
		var b := Ui.row(tr(dr["name"]), dr["about"], k == flight._spec_id, func() -> void:
			overlay.queue_free()
			flight.request_drone(k))
		b.custom_minimum_size = Vector2(0, 54)
		v.add_child(b)
	_close(v, "Закрыть")

## Защищённый полевой ноутбук: толстый корпус, уголки, клавиши, экран с живой картой.
func _laptop(p: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = p
	add_child(n)
	var body := Mats.flat(Color(0.055, 0.06, 0.055), 0.55)
	var rub := Mats.flat(Color(0.016, 0.016, 0.016), 0.9)
	var key := Mats.flat(Color(0.03, 0.03, 0.032), 0.6)
	var met := Mats.flat(Color(0.22, 0.23, 0.22), 0.4)
	_box(Vector3(0, 0.022, 0), Vector3(0.44, 0.042, 0.31), body, Vector3.ZERO, n)
	_box(Vector3(0, 0.044, -0.03), Vector3(0.40, 0.003, 0.17), rub, Vector3.ZERO, n)
	for r in 5:
		for c in 14:
			if r == 4 and c > 3 and c < 9:
				continue
			_box(Vector3(-0.182 + c * 0.028, 0.0485, -0.095 + r * 0.032), Vector3(0.024, 0.007, 0.027), key, Vector3.ZERO, n)
	_box(Vector3(-0.014, 0.0485, 0.033), Vector3(0.136, 0.007, 0.027), key, Vector3.ZERO, n)
	_box(Vector3(0, 0.0445, 0.103), Vector3(0.11, 0.003, 0.062), rub, Vector3.ZERO, n)
	for x in [-0.03, 0.03]:
		_box(Vector3(x, 0.046, 0.142), Vector3(0.05, 0.004, 0.012), key, Vector3.ZERO, n)
	for x in [-0.215, 0.215]:
		for z in [-0.15, 0.15]:
			_box(Vector3(x, 0.022, z), Vector3(0.03, 0.05, 0.03), rub, Vector3.ZERO, n)
	# ручка спереди и защёлки
	_box(Vector3(0, 0.02, 0.185), Vector3(0.2, 0.022, 0.018), rub, Vector3.ZERO, n)
	for x in [-0.1, 0.1]:
		_box(Vector3(x, 0.02, 0.17), Vector3(0.02, 0.022, 0.045), rub, Vector3.ZERO, n)
	for x in [-0.15, 0.15]:
		_box(Vector3(x, 0.03, 0.157), Vector3(0.03, 0.02, 0.006), met, Vector3.ZERO, n)
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.045, -0.15)
	lid.rotation.x = -0.26
	n.add_child(lid)
	_box(Vector3(0, 0.155, 0), Vector3(0.44, 0.31, 0.026), body, Vector3.ZERO, lid)
	_box(Vector3(0, 0.16, 0.0135), Vector3(0.405, 0.27, 0.002), rub, Vector3.ZERO, lid)
	for x in [-0.215, 0.215]:
		for y in [0.0, 0.305]:
			_box(Vector3(x, y, 0), Vector3(0.032, 0.036, 0.036), rub, Vector3.ZERO, lid)
	for x in [-0.15, 0.15]:
		_box(Vector3(x, 0.0, 0), Vector3(0.06, 0.024, 0.03), met, Vector3.ZERO, lid)
	var scr := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.385, 0.25)
	scr.mesh = q
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scr_m = sm
	sm.albedo_texture = _cached("screen", Color(0.035, 0.06, 0.055), Color(0.07, 0.15, 0.12), Color(0.62, 0.58, 0.40), Color(0.06, 0.20, 0.10), Color(0.95, 0.22, 0.15))
	scr.material_override = sm
	scr.position = Vector3(0, 0.162, 0.0155)
	lid.add_child(scr)
	var glow := OmniLight3D.new()
	glow.position = p + Vector3(0, 0.22, 0.12)
	glow.light_color = Color(0.55, 0.9, 0.75)
	glow.omni_range = 0.8
	glow.light_energy = 0.35
	add_child(glow)
	return n

static var _charts := {}
func _cached(id: String, bg: Color, iso: Color, road: Color, wood: Color, foe: Color) -> ImageTexture:
	id += Game.map
	if not _charts.has(id):
		_charts[id] = _chart(bg, iso, road, wood, foe)
	return _charts[id]

## Карта из того же рельефа, что в игре.
func _chart(bg: Color, iso: Color, road: Color, wood: Color, foe: Color) -> ImageTexture:
	var w := World.new()
	w.prepare()
	var W := 216
	var H := 142
	var im := Image.create(W, H, false, Image.FORMAT_RGB8)
	var k := 12.3
	for y in H:
		for x in W:
			var p := Vector2(x - W * 0.5, y - H * 0.5) * k
			var c := bg
			if fposmod(w._n1.get_noise_2dv(p) * 26.0, 2.0) < 0.17:
				c = iso
			var q := (p - Vector2(40, -20)).rotated(-0.22)
			if absf(absf(fposmod(q.x + 125.0, 250.0) - 125.0) - 125.0) < 8.0:
				c = wood
			if x % 32 == 0 or y % 32 == 0:
				c = c.darkened(0.16)
			for t: Vector2 in [w.center, w.city]:
				if p.distance_to(t) < 150.0 and fposmod(p.x, 46.0) < 24.0 and fposmod(p.y, 46.0) < 20.0:
					c = road.darkened(0.25)
			im.set_pixel(x, y, c)
	for r: PackedVector2Array in w.roads:
		for i in r.size() - 1:
			for j in 4:
				var p := r[i].lerp(r[i + 1], j / 4.0) / k + Vector2(W, H) * 0.5
				if p.x > 1 and p.y > 1 and p.x < W - 2 and p.y < H - 2:
					im.fill_rect(Rect2i(int(p.x), int(p.y), 2, 2), road)
	for b: Vector3 in w.bases:
		var c := Vector2(b.x, b.z) / k + Vector2(W, H) * 0.5
		for a in 80:
			var p := c + Vector2.from_angle(a * TAU / 80.0) * 8.0
			im.fill_rect(Rect2i(int(p.x), int(p.y), 2, 2), foe)
	var hp := Vector2(w.home.x, w.home.z) / k + Vector2(W, H) * 0.5
	im.fill_rect(Rect2i(int(hp.x) - 3, int(hp.y) - 3, 7, 7), Color(0.2, 0.5, 0.95))
	w.free()
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

# ---------- экран ----------
func _bar(c: Color, l: float, t: float, r: float, b: float, parent: Control) -> ColorRect:
	var x := ColorRect.new()
	x.color = c
	x.anchor_left = l
	x.anchor_top = t
	x.anchor_right = r
	x.anchor_bottom = b
	x.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(x)
	return x

func _make_ui() -> void:
	var l := CanvasLayer.new()
	add_child(l)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.theme = Ui.theme()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(ui)
	if flight != null:
		_flight_ui()
		return
	var top := _bar(Color(0.03, 0.033, 0.028, 0.82), 0, 0, 1, 0, ui)
	top.offset_bottom = 74
	var bot := _bar(Color(0.03, 0.033, 0.028, 0.86), 0, 1, 1, 1, ui)
	bot.offset_top = -214
	var t := Ui.label("СЛЕПАЯ ЗОНА", 36)
	t.position = Vector2(34, 12)
	ui.add_child(t)
	_info = Ui.label("", 16, Ui.DIM)
	_info.position = Vector2(330, 28)
	ui.add_child(_info)
	var right := HBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -760
	right.offset_right = -24
	right.offset_top = 14
	right.offset_bottom = 60
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 8)
	ui.add_child(right)
	right.add_child(Ui.button("Обучение", func() -> void:
		Game.tutorial_now = true
		Game.mode = 0
		Game.drone = "fpv7"
		Game.weather = "clear"
		_launch()))
	right.add_child(Ui.button("Настройки", _options))
	right.add_child(Ui.button("Авторы", _credits))
	right.add_child(Ui.button("Приватность", _privacy))
	var row := HBoxContainer.new()
	row.anchor_top = 1
	row.anchor_right = 1
	row.anchor_bottom = 1
	row.offset_left = 24
	row.offset_right = -24
	row.offset_top = -196
	row.offset_bottom = -22
	row.add_theme_constant_override("separation", 7)
	ui.add_child(row)
	_card(row, "role", "РОЛЬ")
	_card(row, "map", "КАРТА")
	_card(row, "side", "СТОРОНА")
	_card(row, "brig", "БРИГАДА")
	_card(row, "drone", "ДРОН")
	_card(row, "weather", "ПОГОДА")
	var go := Ui.button("В ПОЛЁТ", _launch)
	go.alignment = HORIZONTAL_ALIGNMENT_CENTER
	go.add_theme_font_size_override("font_size", 34)
	go.add_theme_color_override("font_color", Color(0.07, 0.06, 0.04))
	for s in ["normal", "hover"]:
		go.add_theme_stylebox_override(s, Ui.box(Ui.ACC, Ui.ACC, 0))
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.size_flags_stretch_ratio = 1.05
	row.add_child(go)
	_look_buttons()
	_refresh()

## Карточка: значение посередине, крупные стрелки по бокам. Нажатие на середину тоже листает.
func _card(row: HBoxContainer, id: String, title: String) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(0.10, 0.105, 0.088, 0.95), Ui.LINE, 0))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(p)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 8
	v.offset_bottom = -60
	p.add_child(v)
	v.add_child(Ui.label(title, 14, Ui.ACC))
	var name_ := Ui.label("", 21)
	var about := Ui.label("", 14, Ui.DIM)
	for x in [name_, about]:
		x.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		x.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(x)
	_cards[id] = [name_, about]
	if id == "brig":
		_patch = Patch.new()
		_corner(_patch, p, _chevron)
	elif id == "map":
		_photo = TextureRect.new()
		_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_corner(_photo, p, _big_map)
		_photo.offset_left = -52
		_photo.offset_top = 8
		_photo.offset_bottom = 54
		v.offset_right = -56
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.anchor_top = 1
	h.anchor_right = 1
	h.anchor_bottom = 1
	h.offset_left = 8
	h.offset_right = -8
	h.offset_top = -54
	h.offset_bottom = -8
	p.add_child(h)
	for d in [-1, 1]:
		var b := Ui.button("‹" if d < 0 else "›", func() -> void: _turn(id, d))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_size_override("font_size", 26)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)

## Значок в углу карточки, по нажатию открывается крупно.
func _corner(c: Control, p: Control, f: Callable) -> void:
	p.add_child(c)
	c.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	c.offset_left = -60
	c.offset_right = -6
	c.offset_top = 6
	c.offset_bottom = 60
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch and e.pressed:
			f.call_deferred())

func _turn(id: String, d: int) -> void:
	match id:
		"map":
			Game.map = _step(Game.MAPS.keys(), Game.map, d)
			_recolor()
		"side":
			Game.side = "ru" if Game.side == "ua" else "ua"
			Game.brigade = 0
		"role": Game.role = "storm" if Game.role == "pilot" else "pilot"
		"brig": Game.brigade = posmod(Game.brigade + d, Game.BRIGADES[Game.side].size())
		"drone": Game.drone = _step(Game.DRONES.keys(), Game.drone, d)
		"weather": Game.weather = _step(Game.WEATHER.keys(), Game.weather, d)
	Game.save()
	_refresh()

func _step(keys: Array, v: String, d: int) -> String:
	return keys[posmod(keys.find(v) + d, keys.size())]

func _refresh() -> void:
	var dr: Dictionary = Game.DRONES[Game.drone]
	var w: Dictionary = Game.WEATHER[Game.weather]
	var band: String = Game.SIDES[Game.side]["band"]
	var st := Game.role == "storm"
	_cards["drone"][0].get_parent().get_parent().visible = not st
	var a := {"role": ["Штурмовик" if st else "Оператор", "Пешком с отрядом, берёшь дома" if st else "Управляешь дроном из блиндажа"], "map": [Game.MAPS[Game.map]["name"], Game.MAPS[Game.map]["about"]], "side": [Game.SIDES[Game.side]["name"], band], "brig": [Game.brig()["name"], Game.brig()["about"]],
		"drone": ["%s ×%d" % [tr(dr["name"]), int(dr["count"]) + int(Game.brig()["drones"])], dr["about"]], "weather": [w["name"], tr("Ветер %d м/с") % int(w["wind"])]}
	for k in a:
		_cards[k][0].text = a[k][0]
		_cards[k][1].text = a[k][1]
	_patch.set_key(Game.side + str(Game.brigade))
	_photo.texture = MapView.photo(Game.map)
	_info.text = tr("%s · вылетов %d · опыт %d") % [tr(Game.rank()), Game.sorties, Game.xp]

## Шеврон бригады крупно и что на нём нарисовано.
func _chevron() -> void:
	var v := _sheet("Шевроны")
	for i in Game.BRIGADES[Game.side].size():
		var k: String = Game.side + str(i)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 18)
		var p := Patch.new()
		p.set_key(k)
		p.custom_minimum_size = Vector2(84, 84)
		h.add_child(p)
		var t := VBoxContainer.new()
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(Ui.label(Game.BRIGADES[Game.side][i]["name"], 19, Ui.ACC if i == Game.brigade else Ui.INK))
		var d := Ui.label(Patch.MEAN[k], 15, Ui.DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.add_child(d)
		h.add_child(t)
		v.add_child(h)
	_close(v, "Закрыть")

## Фото карты во весь экран.
func _big_map() -> void:
	if is_instance_valid(overlay):
		overlay.queue_free()
	var o := Control.new()
	overlay = o
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(o)
	var w := World.new()
	w.prepare()
	var m := MapView.new()
	m.world = w
	o.add_child(m)
	o.tree_exited.connect(w.free)
	var z := Ui.button("+ / −", func() -> void: m.set_zoom(1.0 if m.zoom > 2.5 else m.zoom + 1.0, Vector2.ZERO))
	var c := Ui.button("Закрыть", func() -> void: o.queue_free(), true)
	for q in [[z, 24.0], [c, 92.0]]:
		q[0].set_anchors_preset(Control.PRESET_TOP_RIGHT)
		q[0].offset_left = -164
		q[0].offset_right = -20
		q[0].offset_top = q[1]
		q[0].offset_bottom = q[1] + 56.0
		o.add_child(q[0])

## Калибровка пульта: четыре движения, дальше игра знает все каналы.
func _controls() -> void:
	_cal = {}
	var v := _sheet("Пульт и клавиатура")
	var pads := Input.get_connected_joypads()
	var t := tr("Не подключено ничего. Подключи пульт по USB (режим Joystick / HID) или геймпад.") if pads.is_empty() else tr("Подключено: %s") % Input.get_joy_name(pads[0])
	if not Game.rc.is_empty():
		t += "\n" + tr("Пульт настроен.")
	var l := Ui.label(t, 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	_cal_l = Ui.label("", 22, Ui.ACC)
	_cal_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_cal_l)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var a := Ui.button("Настроить пульт", _cal_start)
	var b := Ui.button("Сбросить", func() -> void:
		Game.rc = {}
		_controls())
	a.disabled = pads.is_empty()
	for x in [a, b]:
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		x.custom_minimum_size = Vector2(0, 52)
		h.add_child(x)
	for q in ["Клавиатура: W S высота, A D поворот, стрелки полёт, Shift полный ход, Пробел взлёт, G очки, M карта, R рация, Q режим, E сброс или метка, Z зум, Esc меню.", "Геймпад: стики полёт, A взлёт, B очки, X сброс, Y режим, LB рация, RB зум, Back карта, Start меню.", "Пульт: кнопки 1 взлёт, 2 режим, 3 сброс, 4 очки."]:
		var k := Ui.label(q, 16, Ui.DIM)
		k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(k)
	_close(v)

func _cal_start() -> void:
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		_cal = {"d": pads[0], "step": -1, "t": 3.0, "used": [], "map": {}, "peak": 0.0}

## Один шаг калибровки; now — текущие оси. Возвращает true, когда всё готово.
func _cal_step(dt: float, now: Array) -> bool:
	var st: int = _cal["step"]
	if st == -1:
		_cal_l.text = tr("Поставь все стики в середину, газ тоже") + "  %d" % int(ceil(_cal["t"]))
		_cal["t"] -= dt
		if _cal["t"] <= 0.0:
			_cal["base"] = now
			_cal["step"] = 0
		return false
	if _cal.has("back"):
		_cal_l.text = tr("Верни стик в середину")
		if absf(now[_cal["back"]] - _cal["base"][_cal["back"]]) < 0.15:
			_cal.erase("back")
			_cal["step"] += 1
			_cal["t"] = 0.0
		return int(_cal["step"]) >= 4
	_cal_l.text = tr(Rc.ASK[st])
	var i := Rc.moved(_cal["base"], now, _cal["used"])
	if i < 0:
		_cal["t"] = 0.0
		_cal["peak"] = 0.0
		return false
	# ждём, пока стик упрётся: ход больше не растёт
	var d: float = now[i] - _cal["base"][i]
	if absf(d) > absf(_cal["peak"]) + 0.01:
		_cal["peak"] = d
		_cal["t"] = 0.0
	_cal["t"] += dt
	if _cal["t"] > 0.5:
		var mid: float = _cal["base"][i]
		_cal["map"][Rc.CH[st]] = {"a": i, "lo": mid - _cal["peak"], "mid": mid, "hi": mid + _cal["peak"]}
		_cal["used"].append(i)
		_cal["back"] = i
		_cal["peak"] = 0.0
	return false

func _cal_tick(dt: float) -> void:
	if not is_instance_valid(_cal_l) or not _cal["d"] in Input.get_connected_joypads():
		_cal = {}
		return
	if _cal_step(dt, Rc.axes(_cal["d"])):
		var m: Dictionary = _cal["map"]
		m["guid"] = Input.get_joy_guid(_cal["d"])
		Game.rc = m
		Game.save()
		_cal = {}
		_cal_l.text = tr("Готово, пульт настроен.")

func _sheet(title: String) -> VBoxContainer:
	if is_instance_valid(overlay):
		overlay.queue_free()
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var dim := _bar(Color(0, 0, 0, 0.6), 0, 0, 1, 1, overlay)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(0.07, 0.074, 0.062, 1), Ui.ACC, 4))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.offset_left = -380
	p.offset_right = 380
	p.offset_top = -290
	p.offset_bottom = 290
	overlay.add_child(p)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 30
	v.offset_right = -26
	v.offset_top = 20
	v.offset_bottom = -20
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(Ui.label(title, 30))
	return v

func _close(v: VBoxContainer, t := "Готово") -> void:
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var b := Ui.button(t, func() -> void:
		Game.save()
		overlay.queue_free(), true)
	b.custom_minimum_size = Vector2(0, 56)
	v.add_child(b)

# ---------- приёмник ----------
func _unhandled_input(e: InputEvent) -> void:
	if _busy or _moving or is_instance_valid(overlay):
		return
	if e is InputEventScreenTouch and e.index == 0:
		if e.pressed:
			if not _item.is_empty():
				_held = true
			elif rx.focused:
				rx.press(e.position)
			elif rx.hit(e.position):
				_focus(true)
			else:
				_swiped = 0.0
				_tap = true
		else:
			if _tap and _swiped < 14.0 and _item.is_empty() and not rx.focused:
				_pick_item(e.position)
			_tap = false
			_held = false
			rx.release()
	elif e is InputEventScreenDrag and e.index == 0 and not _item.is_empty():
		_spin = e.relative * 0.0085
		_turn_item(_spin)
	elif e is InputEventScreenDrag and e.index == 0 and rx.focused:
		rx.drag(e.position)
	elif e is InputEventScreenDrag and e.index == 0:
		# провёл пальцем по комнате: голова поворачивается
		_yaw_to = clampf(_yaw_to + e.relative.x * 0.0042, deg_to_rad(-82), deg_to_rad(82))
		_swiped += absf(e.relative.x)

# ---------- предметы в руках ----------
func _pick_item(p: Vector2) -> void:
	var best := {}
	var bd := 1e9
	for it in items:
		var n: Node3D = it["n"]
		var w: Vector3 = n.global_transform * (it["c"] as Vector3)
		if cam.is_position_behind(w):
			continue
		var r: float = it["r"] * n.global_basis.get_scale().x
		var c := cam.unproject_position(w)
		var pr := c.distance_to(cam.unproject_position(w + cam.global_basis.x * r))
		var d := c.distance_to(p) / maxf(pr, 24.0)
		if d < 0.85 and d < bd:
			bd = d
			best = it
	if best.is_empty():
		return
	_item = best
	_moving = true
	_rot = (best["n"] as Node3D).global_basis.orthonormalized()
	_spin = Vector2.ZERO
	ui.visible = false
	if _hand == null:
		_hand = OmniLight3D.new()
		_hand.light_color = Color(1.0, 0.95, 0.88)
		_hand.omni_range = 2.0
		cam.add_child(_hand)
		_hand.position = Vector3(0.25, 0.3, 0.1)
	_hand.light_energy = 0.8
	var t := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(best["n"], "global_transform", _held_xf(), 0.55)
	t.tween_callback(func() -> void:
		_moving = false
		_item_ui())

func _held_xf() -> Transform3D:
	var n: Node3D = _item["n"]
	var sc := n.global_basis.get_scale().x
	var r: float = _item["r"] * sc
	var b := _rot.scaled_local(Vector3.ONE * sc)
	var at := cam.global_position - cam.global_basis.z * maxf(r * 2.75, 0.16)
	return Transform3D(b, at - b * (_item["c"] as Vector3))

func _turn_item(v: Vector2) -> void:
	_rot = (Basis(cam.global_basis.y.normalized(), v.x) * Basis(cam.global_basis.x.normalized(), v.y) * _rot).orthonormalized()
	(_item["n"] as Node3D).global_transform = _held_xf()

func _item_ui() -> void:
	_back = Control.new()
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.theme = Ui.theme()
	ui.get_parent().add_child(_back)
	var b := Ui.button("‹  Положить", _drop_item)
	b.position = Vector2(24, 20)
	b.custom_minimum_size = Vector2(190, 56)
	_back.add_child(b)

func _drop_item() -> void:
	_moving = true
	_back.queue_free()
	_hand.light_energy = 0.0
	var t := create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(_item["n"], "transform", _item["home"], 0.5)
	t.tween_callback(func() -> void:
		_moving = false
		_item = {}
		ui.visible = true)

# ---------- очки ----------
func _face() -> Transform3D:
	# шлем у самого лица, линзами к глазам
	return cam.global_transform * Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.15), Vector3(0, -0.06, -0.24))

## Взять очки со стола и надеть; потом вызвать done в полной темноте.
func put_on(done: Callable) -> void:
	if is_instance_valid(overlay):
		overlay.queue_free()
	_busy = true
	ui.visible = false
	var t := create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(_hs, "global_transform", _face(), 0.85)
	t.tween_property(cam, "rotation:x", cam.rotation.x + 0.10, 0.85)
	t.chain().tween_property(_hs, "global_transform", cam.global_transform * Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.5), Vector3(0, -0.02, -0.12)), 0.35)
	t.tween_property(visor, "k", 1.0, 0.45)
	t.chain().tween_callback(done)

## Снять: темнота отступает, шлем отъезжает от лица и ложится на стол.
func take_off() -> void:
	_yaw = 0.0
	_yaw_to = 0.0
	_busy = true
	ui.visible = false
	cam.rotation = Vector3(deg_to_rad(-15) + 0.10, 0, 0)
	cam.position = Vector3(0, 1.42, 0.35)
	_hs.global_transform = cam.global_transform * Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.5), Vector3(0, -0.02, -0.12))
	visor.k = 1.0
	var home := {}
	for it in items:
		if it["n"] == _hs:
			home = it
	var t := create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(visor, "k", 0.0, 0.55)
	t.tween_property(_hs, "global_transform", _face(), 0.55)
	t.chain().tween_property(_hs, "transform", home["home"], 0.8)
	t.tween_property(cam, "rotation:x", deg_to_rad(-15), 0.8)
	t.chain().tween_callback(func() -> void:
		_busy = false
		ui.visible = true)

## Экран комнаты посреди вылета: состояние дрона и две кнопки.
func _flight_ui() -> void:
	var bot := _bar(Color(0.03, 0.033, 0.028, 0.86), 0, 1, 1, 1, ui)
	bot.offset_top = -128
	_state = Ui.label("", 20)
	_state.anchor_top = 1
	_state.anchor_bottom = 1
	_state.offset_left = 34
	_state.offset_top = -108
	ui.add_child(_state)
	var row := HBoxContainer.new()
	row.anchor_left = 1
	row.anchor_right = 1
	row.anchor_top = 1
	row.anchor_bottom = 1
	row.offset_left = -800
	row.offset_right = -24
	row.offset_top = -110
	row.offset_bottom = -20
	row.add_theme_constant_override("separation", 12)
	ui.add_child(row)
	var q := Ui.button("Закончить вылет", func() -> void: flight.ask_exit(ui))
	_ask_dr = Ui.button("Запросить дрон", _choose)
	_ask_dr.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask_dr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_ask_dr)
	var g := Ui.button("НАДЕТЬ ОЧКИ", func() -> void: put_on(flight.goggles_on))
	g.add_theme_font_size_override("font_size", 26)
	g.add_theme_color_override("font_color", Color(0.07, 0.06, 0.04))
	for st in ["normal", "hover"]:
		g.add_theme_stylebox_override(st, Ui.box(Ui.ACC, Ui.ACC, 0))
	var rd := Ui.button("Рация", func() -> void: flight.comms.toggle())
	_look_buttons()
	for b in [rd, q, g]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)

## Камера подъезжает к приёмнику вплотную и обратно.
func _focus(on: bool) -> void:
	_moving = true
	var t := create_tween().set_parallel()
	t.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	_yaw_to = 0.0
	_yaw = 0.0
	if on:
		ui.visible = false
		rx.focused = true
		var to := rx.global_transform * Transform3D(Basis.from_euler(Vector3(-0.10, 0, 0)), Vector3(0.0, 0.185, 0.50))
		t.tween_property(cam, "global_transform", to, 0.8)
		t.chain().tween_callback(func() -> void:
			_moving = false
			_radio_ui())
	else:
		if is_instance_valid(_back):
			_back.queue_free()
		var home := global_transform * Transform3D(Basis.from_euler(Vector3(deg_to_rad(-15), 0, 0)), Vector3(0, 1.42, 0.35))
		t.tween_property(cam, "global_transform", home, 0.7)
		t.chain().tween_callback(func() -> void:
			_moving = false
			rx.focused = false
			ui.visible = true)

func _radio_ui() -> void:
	_back = Control.new()
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.theme = Ui.theme()
	ui.get_parent().add_child(_back)
	var b := Ui.button("‹  К столу", func() -> void: _focus(false))
	b.position = Vector2(24, 20)
	b.custom_minimum_size = Vector2(170, 56)
	_back.add_child(b)
	_note = Ui.label("", 18, Ui.INK)
	_note.position = Vector2(220, 34)
	_back.add_child(_note)
	_list = VBoxContainer.new()
	_list.anchor_left = 1.0
	_list.anchor_right = 1.0
	_list.offset_left = -330
	_list.offset_right = -20
	_list.offset_top = 20
	_back.add_child(_list)
	_fill()

## Свои песни: нажал на название, чтобы удалить.
func _fill() -> void:
	for c in _list.get_children():
		c.queue_free()
	var m := Game.tuner.mine()
	if m.is_empty():
		return
	_list.add_child(Ui.label("Мои песни", 17, Ui.ACC))
	for i in mini(m.size(), 4):
		var p: String = m[m.size() - 1 - i]
		var b := Ui.button("×  " + p.get_file().get_basename().left(26), func() -> void:
			Game.tuner.remove(p)
			_fill())
		b.add_theme_font_size_override("font_size", 15)
		b.clip_text = true
		_list.add_child(b)

func _pick() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		_note.text = tr("На этом устройстве выбор файлов недоступен")
		return
	DisplayServer.file_dialog_show(tr("Выбери MP3"), "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, PackedStringArray(["*.mp3,*.ogg;Музыка;audio/mpeg,audio/ogg,audio/*"]),
		func(ok: bool, paths: PackedStringArray, _f: int) -> void: _picked.call_deferred(ok, paths))

func _picked(ok: bool, paths: PackedStringArray) -> void:
	if not ok or not is_instance_valid(_note):
		return
	var n := Game.tuner.add_files(paths)
	_note.text = tr("Добавлено песен: %d. Они на волне 105.6") % n if n > 0 else tr("Не получилось: нужен файл MP3 или OGG")
	Game.save()
	_fill()

var _paper_m: StandardMaterial3D
var _scr_m: StandardMaterial3D
func _recolor() -> void:
	_paper_m.albedo_texture = _cached("paper", Color(0.80, 0.77, 0.66), Color(0.62, 0.47, 0.32), Color(0.35, 0.2, 0.15), Color(0.5, 0.6, 0.42), Color(0.7, 0.1, 0.08))
	_scr_m.albedo_texture = _cached("screen", Color(0.035, 0.06, 0.055), Color(0.07, 0.15, 0.12), Color(0.62, 0.58, 0.40), Color(0.06, 0.20, 0.10), Color(0.95, 0.22, 0.15))

func _options() -> void:
	var v := _sheet("Настройки")
	var two := func(a: Button, b: Button) -> void:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		for x in [a, b]:
			x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(x)
		v.add_child(h)
	two.call(Ui.row(tr("Управление: %s") % tr(["Лёгкий", "Угол", "Акро"][Game.mode]), ["Отпустил стики, и дрон висит на месте", "Сам выравнивается, газ держишь ты", "Как настоящий FPV, без помощи"][Game.mode], true, func() -> void:
		Game.mode = (Game.mode + 1) % 3
		_options()),
		Ui.row(tr("Графика: %s") % tr(["Экономно", "Нормально", "Красиво"][Game.quality]), "", false, func() -> void:
		Game.quality = (Game.quality + 1) % 3
		_options()))
	two.call(Ui.button(tr("Частота: %d кадров") % [30, 45, 60][Game.fps_cap], func() -> void:
		Game.fps_cap = (Game.fps_cap + 1) % 3
		_options()),
		Ui.button(tr("Счётчик FPS: да") if Game.show_fps else tr("Счётчик FPS: нет"), func() -> void:
		Game.show_fps = not Game.show_fps
		_options()))
	two.call(Ui.button(tr("Язык: Русский"), func() -> void:
		Game.lang = "en" if Game.lang == "ru" else "ru"
		Lang.apply(Game.lang)
		_refresh()
		_options()),
		Ui.button(tr("Нейросеть NPC: да") if Game.ai else tr("Нейросеть NPC: нет"), func() -> void:
		Game.ai = not Game.ai
		_options()))
	v.add_child(Ui.button("Пульт, геймпад, клавиатура", _controls))
	for a in [["Звук", "volume", 0.0, 1.0], ["Голос рации", "voice", 0.0, 1.0], ["Чувствительность", "sens", 0.5, 1.6], ["Размер стиков", "stick_size", 0.7, 1.4], ["Помехи", "noise", 0.3, 1.0]]:
		var h := HBoxContainer.new()
		var l := Ui.label(a[0], 19)
		l.custom_minimum_size = Vector2(220, 0)
		h.add_child(l)
		var sl := HSlider.new()
		sl.min_value = a[2]
		sl.max_value = a[3]
		sl.step = 0.05
		sl.value = Game.get(a[1])
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(0, 26)
		sl.add_theme_stylebox_override("slider", Ui.box(Color(0.2, 0.2, 0.17), Ui.LINE, 0, 8))
		sl.add_theme_stylebox_override("grabber_area", Ui.box(Ui.ACC, Ui.ACC, 0, 8))
		sl.add_theme_stylebox_override("grabber_area_highlight", Ui.box(Ui.ACC, Ui.ACC, 0, 8))
		var n := Ui.label("%d%%" % int(sl.value * 100), 19, Ui.ACC)
		n.custom_minimum_size = Vector2(70, 0)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sl.value_changed.connect(func(x: float) -> void:
			Game.set(a[1], x)
			n.text = "%d%%" % int(x * 100)
			Game.apply_volume())
		h.add_child(sl)
		h.add_child(n)
		v.add_child(h)
	Game.save()
	_close(v)

func _credits() -> void:
	var v := _sheet("Авторы")
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var l := Ui.label(FileAccess.get_file_as_string("res://ATTRIBUTION.txt") + "\nМузыка радио:\n" + FileAccess.get_file_as_string("res://assets/music/credits.txt"), 14, Ui.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(l)
	_close(v, "Закрыть")

func _result() -> void:
	var r := Game.last_result
	Game.last_result = {}
	var v := _sheet(r["title"])
	for t in [tr("Уничтожено техники: %d") % r["kills"], tr("Поставлено меток: %d") % r["marks"], tr("Опыт: %+d") % r["score"], tr("Звание: %s") % tr(Game.rank())]:
		v.add_child(Ui.label(t, 22))
	_close(v, "Дальше")

func _launch() -> void:
	if _busy:
		return
	_busy = true
	if Game.tutorial_now:
		Game.role = "pilot"
	if not Game.tutorial_done and Game.role == "pilot":
		Game.tutorial_now = true
		Game.mode = 0
		Game.drone = "fpv7"
	Game.save()
	put_on(func() -> void:
		Game.show_loading()
		for i in 3:
			await get_tree().process_frame
		get_tree().change_scene_to_file("res://scenes/flight.tscn"))

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or flight != null or _busy or _moving:
		return
	if is_instance_valid(overlay):
		overlay.queue_free()
	elif not _item.is_empty():
		_drop_item()
	elif rx.focused:
		_focus(false)
	else:
		_ask_quit()

func _ask_quit() -> void:
	var v := _sheet("Выйти из игры?")
	v.add_child(Ui.button("Да, выйти", func() -> void:
		Game.save()
		get_tree().quit()))
	_close(v, "Нет")

func _privacy() -> void:
	var v := _sheet("Приватность")
	var l := Ui.label(tr("PRIVACY_TEXT") if Game.lang == "en" else PRIVACY, 17, Ui.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	_close(v, "Закрыть")

const PRIVACY := "Игра не собирает имя, почту, место и список приложений. Рекламы и счётчиков нет.\n\nЕсли включена «Нейросеть NPC», на наш сервер уходят числа игры (сколько бойцов, как далеко дрон) и текст, который ты пишешь в рацию. Отвечают нейросети NVIDIA или Cloudflare.\n\nМикрофон включается, только пока ты держишь «Говорить». Запись уходит на сервер, превращается в текст и не хранится нами. Без разрешения на микрофон игра работает.\n\nСохранения лежат только на устройстве. Выключить обмен с сервером: Настройки, «Нейросеть NPC: нет»."

func _process(dt: float) -> void:
	_t += dt
	if not _cal.is_empty():
		_cal_tick(dt)
	_yaw = lerpf(_yaw, _yaw_to, clampf(dt * 5.0, 0, 1))
	lamp.light_energy = 1.7 + sin(_t * 37.0) * 0.03 + (0.0 if sin(_t * 0.7) < 0.985 else -0.6)
	if not _item.is_empty() and not _moving and not _held and _spin.length() > 0.0005:
		_spin = _spin.lerp(Vector2.ZERO, clampf(dt * 2.5, 0, 1))
		_turn_item(_spin * dt * 45.0)
	if flight != null and is_instance_valid(_state) and visible:
		_state.text = flight.status()
		_ask_dr.visible = (not flight.drone.alive or not flight.drone.armed) and flight.drones_left > 0 and not flight.ready_drone and flight._prep <= 0.0
	if not _busy and not _moving and not rx.focused and _item.is_empty():
		cam.position.y = 1.42 + sin(_t * 0.9) * 0.005
		cam.rotation_degrees = Vector3(-15 + sin(_t * 0.5) * 0.25, sin(_t * 0.31) * 0.6 + rad_to_deg(_yaw), 0)

func _autotest() -> void:
	if Game.autotest != "menu":
		get_tree().change_scene_to_file.call_deferred("res://scenes/flight.tscn")
		return
	var touch := func(p: Vector2, down: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.position = get_viewport().get_final_transform() * p
		e.pressed = down
		Input.parse_input_event(e)
	for it in items:
		var w: Vector3 = it["n"].global_transform * (it["c"] as Vector3)
		if not get_viewport().get_visible_rect().has_point(cam.unproject_position(w)):
			continue
		touch.call(cam.unproject_position(w), true)
		touch.call(cam.unproject_position(w), false)
		await get_tree().create_timer(1.2).timeout
		var got: bool = not _item.is_empty()
		var r0 := _rot
		for k in 8:
			var d := InputEventScreenDrag.new()
			d.position = Vector2(400 + k * 30, 200)
			d.relative = get_viewport().get_final_transform().basis_xform(Vector2(45, 12))
			Input.parse_input_event(d)
			await get_tree().process_frame
		printerr("RADIO item ", it["n"].name, " taken ", got, " turned ", snappedf(r0.get_rotation_quaternion().angle_to(_rot.get_rotation_quaternion()), 0.01))
		if it["n"] == _hs or items.find(it) == 0:
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("user://shots")
			get_viewport().get_texture().get_image().save_png("user://shots/menu_item%d.png" % items.find(it))
		if got:
			_drop_item()
			await get_tree().create_timer(1.0).timeout
	for q in [[-1, "left"], [1, "right"]]:
		_yaw_to = deg_to_rad(-52.0 * q[0])
		for i in 40:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("user://shots")
		get_viewport().get_texture().get_image().save_png("user://shots/menu_%s.png" % q[1])
	_yaw_to = 0.0
	_yaw = 0.0
	for a in [["map", _big_map], ["chev", _chevron], ["ctl", _controls]]:
		a[1].call()
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("user://shots")
		get_viewport().get_texture().get_image().save_png("user://shots/menu_%s.png" % a[0])
	# калибровка на выдуманных осях: каналы перепутаны, тангаж перевёрнут
	_cal = {"d": -99, "step": -1, "t": 0.0, "used": [], "map": {}, "peak": 0.0}
	var ax := [0.02, 0.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	_cal_step(0.1, ax.duplicate())
	for m in [[2, 0.97], [3, 1.0], [1, -0.95], [0, 1.0]]:
		var hi := ax.duplicate()
		hi[m[0]] = m[1]
		for i in 8:
			_cal_step(0.1, hi)
		_cal_step(0.1, ax.duplicate())
	var cm: Dictionary = _cal["map"]
	_cal = {}
	printerr("RADIO rc ok ", Rc.ok(cm), " ", Rc.read(cm, [0.5, -0.95, 0.97, 0.0, -1.0, 0, 0, 0, 0, 0]))
	overlay.queue_free()
	for p in ["main", "radio", "opts"]:
		if p == "radio":
			touch.call(cam.unproject_position(rx.to_global(Vector3(0, 0.13, 0))), true)
			await get_tree().create_timer(2.5).timeout
			printerr("RADIO focused ", rx.focused, " cam ", cam.position)
			touch.call(rx.at(rx._btn["power"]), true)
			await get_tree().create_timer(0.3).timeout
			var c := rx.at(rx.tune)
			var r := rx.px(rx.tune, 0.04)
			touch.call(c + Vector2(0, -r), true)
			await get_tree().create_timer(0.2).timeout
			var f0 := Game.tuner.freq
			for k in 12:
				var d := InputEventScreenDrag.new()
				d.position = get_viewport().get_final_transform() * (c + Vector2(0, -r).rotated(0.15 * (k + 1)))
				Input.parse_input_event(d)
				await get_tree().create_timer(0.1).timeout
			touch.call(c, false)
			printerr("RADIO on ", Game.tuner.on, " freq ", f0, " -> ", Game.tuner.freq, " station ", Game.tuner.title())
			for st in Game.tuner.STATIONS:
				Game.tuner.freq = st[0]
				await get_tree().create_timer(0.4).timeout
				printerr("RADIO station ", st, " tracks ", Game.tuner._files[st[2]].size(), " playing ", Game.tuner._music.playing)
			var src := "user://t.ogg"
			var w := FileAccess.open(src, FileAccess.WRITE)
			w.store_buffer(FileAccess.get_file_as_bytes("res://assets/music/piano_0.ogg"))
			w.close()
			printerr("RADIO add own ", Game.tuner.add_files(PackedStringArray([src])), " list ", Game.tuner.mine().size())
			Game.tuner.freq = 105.6
			await get_tree().create_timer(0.5).timeout
			printerr("RADIO own playing ", Game.tuner._music.playing)
			_fill()
		if p == "opts":
			Game.tuner.set_on(false)
			for m in Game.tuner.mine().duplicate():
				Game.tuner.remove(m)
			_focus(false)
			await get_tree().create_timer(2.0).timeout
			_options()
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("user://shots")
		get_viewport().get_texture().get_image().save_png("user://shots/menu_%s.png" % p)
	Lang.apply("en")
	_refresh()
	await get_tree().create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots/menu_en.png")
	get_tree().quit()
