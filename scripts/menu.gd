extends Node3D
## Меню — блиндаж оператора: стол, пульт, рация, карта, лампа. Слева журнал вылета.

var cam: Camera3D
var ui: Control
var body: VBoxContainer
var lamp: OmniLight3D
var page := "main"
var _t := 0.0
var _yaw := 0.0
var _busy := false
var _map_mat: StandardMaterial3D

func _ready() -> void:
	_room()
	_make_ui()
	_show("result" if not Game.last_result.is_empty() else "main")
	if Game.autotest != "":
		_autotest()

# ---------- комната ----------
func _box(p: Vector3, s: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = s
	mi.mesh = b
	mi.material_override = m
	mi.position = p
	mi.rotation = rot
	add_child(mi)
	return mi

func _prop(n: String, p: Vector3, yaw := 0.0, s := 1.0) -> Node3D:
	var m := Mats.scene(n)
	m.position = p
	m.rotation.y = yaw
	m.scale = Vector3.ONE * s
	add_child(m)
	return m

func _room() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.01, 0.009)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.32, 0.34, 0.36)
	e.ambient_light_energy = 0.22
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 1.6
	we.environment = e
	add_child(we)
	var wood := Mats.world("brown_planks_03", 1.5, Color(0.62, 0.55, 0.46))
	var dirt := Mats.world("brown_mud_leaves_01", 2.0, Color(0.6, 0.55, 0.5))
	_box(Vector3(0, -0.05, 0), Vector3(6, 0.1, 5), dirt)
	_box(Vector3(0, 2.45, 0), Vector3(6, 0.1, 5), wood)
	_box(Vector3(0, 1.2, -2.0), Vector3(6, 2.6, 0.1), wood)
	_box(Vector3(-2.4, 1.2, 0), Vector3(0.1, 2.6, 5), dirt)
	_box(Vector3(2.4, 1.2, 0), Vector3(0.1, 2.6, 5), wood)
	# накат: брёвна и стойки
	var lm := CylinderMesh.new()
	lm.top_radius = 0.1
	lm.bottom_radius = 0.11
	lm.height = 5.0
	lm.radial_segments = 14
	for i in 11:
		var l := MeshInstance3D.new()
		l.mesh = lm
		l.material_override = wood
		l.rotation = Vector3(0, 0, PI * 0.5)
		l.position = Vector3(0, 2.32, -1.9 + i * 0.36)
		add_child(l)
	for p in [Vector3(-2.2, 1.2, -1.85), Vector3(2.2, 1.2, -1.85), Vector3(-0.55, 1.2, -1.88), Vector3(2.2, 1.2, 0.4)]:
		var l := MeshInstance3D.new()
		l.mesh = lm
		l.material_override = wood
		l.position = p
		add_child(l)
	# стол
	var desk := Mats.world("brown_planks_03", 0.9, Color(0.78, 0.7, 0.6))
	_box(Vector3(0.55, 0.74, -1.45), Vector3(2.7, 0.05, 0.85), desk)
	for x in [-0.7, 1.8]:
		for z in [-1.8, -1.1]:
			_box(Vector3(x, 0.37, z), Vector3(0.08, 0.74, 0.08), desk)
	_prop("laptop", Vector3(0.5, 0.765, -1.5), 0.12)
	_prop("radio", Vector3(1.35, 0.765, -1.55), -0.35)
	_prop("thermos", Vector3(-0.35, 0.765, -1.55), 0.4)
	_prop("quad", Vector3(-0.2, 0.765, -1.25), 2.6, 0.8)
	_prop("crate2", Vector3(1.85, 0, -0.35), 1.45, 1.0)
	_prop("crate", Vector3(1.85, 0.5, -0.3), 1.6, 0.6)
	_prop("crate2", Vector3(-1.75, 0, -1.4), 0.15, 1.0)
	_prop("jerrycan", Vector3(-1.0, 0, -1.7), 0.6)
	_prop("jerrycan", Vector3(-0.8, 0, -1.55), 1.9)
	_prop("shelf", Vector3(2.15, 0, -1.3), PI * 0.5, 0.95)
	_prop("generator", Vector3(-1.9, 0, -0.1), 1.2, 0.7)
	_prop("lamp", Vector3(0.5, 2.2, -1.2), 0.05, 0.8)
	# экран монитора: живая помеха
	var scr := _box(Vector3(0.5, 0.95, -1.5), Vector3(0.001, 0.001, 0.001), Mats.flat(Color.BLACK))
	scr.visible = false
	# карта на стене
	_map_mat = StandardMaterial3D.new()
	_map_mat.roughness = 1.0
	_map_mat.albedo_texture = _paper_map()
	var mp := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.15, 0.8)
	mp.mesh = q
	mp.material_override = _map_mat
	mp.position = Vector3(0.75, 1.55, -1.94)
	mp.rotation.z = 0.015
	add_child(mp)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0.5, 2.0, -1.05)
	lamp.light_color = Color(1.0, 0.80, 0.55)
	lamp.omni_range = 5.5
	lamp.light_energy = 1.5
	lamp.shadow_enabled = true
	add_child(lamp)
	var cold := SpotLight3D.new()
	cold.position = Vector3(-2.0, 2.2, 1.6)
	cold.rotation_degrees = Vector3(-25, -30, 0)
	cold.light_color = Color(0.55, 0.68, 0.85)
	cold.light_energy = 1.2
	cold.spot_range = 7.0
	cold.spot_angle = 40.0
	add_child(cold)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.5, 1.05, -1.25)
	glow.light_color = Color(0.5, 0.75, 0.95)
	glow.omni_range = 1.1
	glow.light_energy = 0.5
	add_child(glow)
	cam = Camera3D.new()
	cam.fov = 52
	add_child(cam)
	cam.position = Vector3(-0.25, 1.5, 1.05)
	cam.rotation_degrees = Vector3(-10, -2, 0)

## Карта местности из того же рельефа, что и в игре: горизонтали, дороги, отметки.
func _paper_map() -> ImageTexture:
	var w := World.new()
	w.cfg = Game.MAPS[Game.map]
	w.map_id = Game.map
	w.rng.seed = int(w.cfg["seed"])
	w._n1.seed = int(w.cfg["seed"])
	w._n1.frequency = 0.0016
	w._n1.fractal_octaves = 4
	w._layout()
	var W := 256
	var H := 178
	var im := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var p := Vector2(x - W * 0.5, y - H * 0.5) * 8.6
			var v := w._n1.get_noise_2dv(p) * 26.0
			var c := Color(0.80, 0.77, 0.66)
			if fposmod(v, 2.0) < 0.16:
				c = Color(0.62, 0.47, 0.32)
			var q := (p - Vector2(40, -20)).rotated(-0.22)
			if absf(absf(fposmod(q.x + 125.0, 250.0) - 125.0) - 125.0) < 8.0:
				c = Color(0.55, 0.65, 0.45)
			var rd := World.dist_line(p, w.road) if absi(int(p.y)) < 700 else 999.0
			if rd < 9.0:
				c = Color(0.35, 0.2, 0.15)
			if x % 32 == 0 or y % 32 == 0:
				c = c.darkened(0.14)
			if absf(p.distance_to(Vector2(w.base.x, w.base.z)) - 62.0) < 8.0:
				c = Color(0.7, 0.1, 0.08)
			if p.distance_to(Vector2(w.home.x, w.home.z)) < 26.0:
				c = Color(0.1, 0.2, 0.6)
			if Game.map != "fields" and p.distance_to(w.center) < 170.0 and fposmod(p.x, 48.0) < 26.0 and fposmod(p.y, 52.0) < 22.0:
				c = Color(0.3, 0.27, 0.25)
			var edge := mini(mini(x, W - x), mini(y, H - y))
			c = c.darkened(clampf(0.25 - edge * 0.02, 0, 0.25) + randf() * 0.05)
			im.set_pixel(x, y, c)
	w.free()
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

# ---------- журнал ----------
func _make_ui() -> void:
	var l := CanvasLayer.new()
	add_child(l)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.theme = Ui.theme()
	l.add_child(ui)
	var panel := ColorRect.new()
	panel.color = Ui.BG
	panel.anchor_bottom = 1.0
	panel.offset_right = 548
	ui.add_child(panel)
	var line := ColorRect.new()
	line.color = Ui.ACC
	line.anchor_bottom = 1.0
	line.offset_left = 546
	line.offset_right = 548
	ui.add_child(line)
	var sc := ScrollContainer.new()
	sc.anchor_bottom = 1.0
	sc.offset_left = 56
	sc.offset_right = 528
	sc.offset_top = 26
	sc.offset_bottom = -20
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ui.add_child(sc)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 7)
	sc.add_child(body)

func _head(t: String, sub := "") -> void:
	body.add_child(Ui.label(t, 38, Ui.INK))
	if sub != "":
		var l := Ui.label(sub, 16, Ui.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	var r := ColorRect.new()
	r.color = Ui.LINE
	r.custom_minimum_size = Vector2(0, 1)
	body.add_child(r)

func _show(p: String) -> void:
	page = p
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	match p:
		"main":
			_head("ПОЗЫВНОЙ", "Симулятор оператора FPV")
			body.add_child(Ui.label("%s   ·   %s" % [Game.rank(), Game.brig()["name"]], 17, Ui.ACC))
			body.add_child(Ui.row("Вылет", "%s · %s" % [Game.TASKS[Game.task]["name"], Game.MAPS[Game.map]["name"]], true, func() -> void: _show("task")))
			body.add_child(Ui.row("Подразделение", "%s, %s" % [Game.SIDES[Game.side]["name"], Game.brig()["name"]], false, func() -> void: _show("side")))
			body.add_child(Ui.row("Дрон", "%s" % Game.DRONES[Game.drone]["name"], false, func() -> void: _show("drone")))
			body.add_child(Ui.row("Настройки", "Управление, графика, звук", false, func() -> void: _show("opts")))
			body.add_child(Ui.row("Авторы", "Модели, текстуры, анимации", false, func() -> void: _show("credits")))
			body.add_child(Ui.label("Вылетов %d, успешных %d, опыт %d" % [Game.sorties, Game.wins, Game.xp], 15, Ui.DIM))
		"side":
			_head("Сторона", "Бригады вымышлены.")
			for s in Game.SIDES:
				body.add_child(Ui.row(Game.SIDES[s]["name"], Game.SIDES[s]["unit"], s == Game.side, func() -> void:
					Game.side = s
					Game.brigade = 0
					_show("side")))
			body.add_child(Ui.label("Бригада", 22, Ui.ACC))
			for i in Game.BRIGADES[Game.side].size():
				var b: Dictionary = Game.BRIGADES[Game.side][i]
				body.add_child(Ui.row(b["name"], b["about"], i == Game.brigade, func() -> void:
					Game.brigade = i
					_show("side")))
			_back()
		"task":
			_head("Задание")
			for k in Game.TASKS:
				body.add_child(Ui.row(Game.TASKS[k]["name"], Game.TASKS[k]["about"], k == Game.task, func() -> void:
					Game.task = k
					if k == "recon":
						Game.drone = "recon"
					elif Game.drone == "recon" and k != "free":
						Game.drone = "fpv7"
					_show("task")))
			body.add_child(Ui.label("Местность", 22, Ui.ACC))
			for k in Game.MAPS:
				body.add_child(Ui.row(Game.MAPS[k]["name"], Game.MAPS[k]["about"], k == Game.map, func() -> void:
					Game.map = k
					_map_mat.albedo_texture = _paper_map()
					_show("task")))
			body.add_child(Ui.label("Погода", 22, Ui.ACC))
			var g := GridContainer.new()
			g.columns = 2
			for k in Game.WEATHER:
				var b := Ui.button(Game.WEATHER[k]["name"], func() -> void:
					Game.weather = k
					_show("task"), k == Game.weather)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.custom_minimum_size = Vector2(0, 48)
				g.add_child(b)
			body.add_child(g)
			body.add_child(Ui.row("Надеть очки", "Вылет", true, _launch))
			_back()
		"drone":
			_head("Дрон")
			for k in Game.DRONES:
				var d: Dictionary = Game.DRONES[k]
				body.add_child(Ui.row("%s   ×%d" % [d["name"], int(d["count"]) + int(Game.brig()["drones"])], d["about"], k == Game.drone, func() -> void:
					Game.drone = k
					_show("drone")))
				body.add_child(Ui.label("%.1f кг, тяга %.1f:1, %dS %d мА·ч" % [d["mass"], d["twr"], d["cells"], int(d["cap"])], 14, Ui.DIM))
			_back()
		"opts":
			_head("Настройки")
			body.add_child(Ui.row("Режим: %s" % ("Акро" if Game.acro else "Угол"), "Акро: без стабилизации. Угол: сам выравнивается.", false, func() -> void:
				Game.acro = not Game.acro
				_show("opts")))
			body.add_child(Ui.row("Графика: %s" % ["Экономно", "Нормально", "Красиво"][Game.quality], "Дальность деревьев, трава, тени", false, func() -> void:
				Game.quality = (Game.quality + 1) % 3
				_show("opts")))
			body.add_child(Ui.row("Звук: %d%%" % int(Game.volume * 100), "", false, func() -> void:
				Game.volume = fposmod(Game.volume + 0.2, 1.2)
				Game.apply_volume()
				_show("opts")))
			_head("Как летать", "Левый стик: вверх-вниз газ, вбок поворот. Правый: наклон вперёд, назад и вбок. Газ остаётся там, где его отпустил. Сначала нажми «Моторы». Связь слабеет с расстоянием, за домами и рядом с РЭБ.")
			_back()
		"result":
			var r := Game.last_result
			_head(r["title"], "Задача выполнена" if r["win"] else "")
			for t in ["Уничтожено техники: %d" % r["kills"], "Меток: %d" % r["marks"], "Опыт: %+d" % r["score"], "Звание: %s" % Game.rank()]:
				body.add_child(Ui.label(t, 21))
			body.add_child(Ui.row("Ещё вылет", "То же задание", true, _launch))
			Game.last_result = {}
			_back()
		"credits":
			_head("Авторы")
			var f := FileAccess.get_file_as_string("res://ATTRIBUTION.txt")
			var l := Ui.label(f, 14, Ui.DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(l)
			_back()
	Game.save()

func _back() -> void:
	body.add_child(Ui.button("Назад", func() -> void: _show("main")))

func _launch() -> void:
	if _busy:
		return
	_busy = true
	Game.save()
	# наклониться к столу и надеть очки
	ui.visible = false
	var t := create_tween().set_parallel()
	t.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(cam, "position", Vector3(0.5, 1.15, -0.95), 1.1)
	t.tween_property(cam, "rotation_degrees", Vector3(-14, 0, 0), 1.1)
	t.chain().tween_callback(func() -> void: get_tree().change_scene_to_file("res://scenes/flight.tscn"))

func _process(dt: float) -> void:
	_t += dt
	# лампа от генератора слегка плывёт
	lamp.light_energy = 1.5 + sin(_t * 37.0) * 0.03 + (0.0 if sin(_t * 0.7) < 0.985 else -0.6)
	if not _busy:
		cam.position = Vector3(-0.25, 1.5 + sin(_t * 0.9) * 0.006, 1.05)
		cam.rotation_degrees = Vector3(-10 + sin(_t * 0.5) * 0.25, -2 + sin(_t * 0.31) * 0.5, 0)

func _autotest() -> void:
	if Game.autotest != "menu":
		get_tree().change_scene_to_file.call_deferred("res://scenes/flight.tscn")
		return
	for p in ["main", "side", "task"]:
		_show(p)
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("user://shots")
		get_viewport().get_texture().get_image().save_png("user://shots/menu_%s.png" % p)
	get_tree().quit()
