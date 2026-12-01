extends Node3D
## Вылет: карта, дрон, связь, задание, рация, результат.

const RANGE := 2700.0
const JAM_R := 300.0
const TROOP_MAX := 22
var _troops: Array[Person] = []
var _road_t := 5.0
var _edge_t := 0.0
var _war := 3.0

var world: World
var fx: Fx
var sound: Sound
var wind: Wind
var drone: Drone
var cam: Camera3D
var osd: Osd
var sticks: Sticks
var post: ShaderMaterial
var visibility := 1.0
var loss := 0.0
var jam := 0.0
var lost_t := 0.0
var drones_left := 1
var kills := 0
var marks := 0
var vehicles: Array[Vehicle] = []
var persons: Array[Person] = []
var hens: Array[Chicken] = []
var _frame := 0
var _fps: Label
var _conv := 20.0
var _scale := 1.0
var _fps_t := 0.0
var _cpu := 0.0
var score := 0
var need := 0
var civ_hit := 0
var ended := false
var tutor: Tutorial
var last_hit: Object
var off := false
var _desk: Node3D
var _sun: DirectionalLight3D
var _visor: Visor
var _layers: Array[CanvasLayer] = []
var _busy_g := false
var foes: Array[FoeDrone] = []
var ops: Ops
var _task: Label
var assault: Assault
var _scold := 0.0
var _gs := 0.0
var ally_hit := 0
var brain: Brain
var comms: Comms
var me: Trooper
var mission: Mission
var _spec_id := ""
var _kind_ui: Array = []
var zbar: ZoomBar
var _aim_at := Vector3.INF
var _npc_boom := false
var _far_seen := {}
var _crew_t := 30.0
var danger: Array = []          # [место, время]: где недавно рвалось
var map_view: MapView
var _map_box: Control
var _prep := -1.0               # готовят новый борт
var ready_drone := false
var _help: Person
var _help_t := 0.0
var _board_t := 18.0
var _seats := {}
var _said := {}
var _chat := 25.0
var zoom := 1.0
var cam_tilt := 0.0
var bombs := 0
var arty := 2
var _rest := -1.0
var _msg: Label
var _goal: Label
var _hud: Control
var _radio: VBoxContainer
var _landed := 0.0
var _mode_btn: Button
var _take: Button
var _targets: Array[Vehicle] = []
var _falling: Array = []
var _cols: Array = []
var _shake := 0.0
var _w: Dictionary
var _spec: Dictionary
var _dead_cam := false
var _ready_done := false

func _ready() -> void:
	_w = Game.WEATHER[Game.weather]
	_spec_id = Game.drone
	_spec = Game.DRONES[_spec_id]
	Game.apply_video(false)
	drones_left = int(_spec["count"]) + int(Game.brig()["drones"])
	var lo := Game.take_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	world = World.new()
	Mats.reset_season()
	var th := Thread.new()
	th.start(world.precalc)
	var list := ["kamaz", "ruin_small", "ruin_wall", "wreck2", "vaz", "lada", "covered_car", "uaz",
		"t80", "t72", "btr70", "btr80", "mtlb", "m777", "sandbags", "crate", "generator", "antenna", "barrier", "tyre", "chicken", "grass",
		"birch_a", "birch_b", "birch_c", "pine_a", "birch_a_far", "birch_b_far", "birch_c_far", "pine_a_far", "shrub_a", "shrub_b",
		"pitbike", "moto", "atv", "pickup", "pickup_red", "bus", "civ_f", "civ_w", "civ_m", "old_f", "old_m", "sol_ua", "sol_ru", "sol_x", "sol_cap", "rider_ua", "rider_ru", "ural", "kamaz2", "fpgun", "ak", "medkit"]
	for i in list.size():
		lo.step("Гружу модели", 0.55 * i / list.size())
		await get_tree().process_frame
		Mats.mesh(list[i])
	var w0 := Time.get_ticks_msec()
	while th.is_alive():
		lo.step("Строю карту", 0.55 + 0.3 * (1.0 - exp(-(Time.get_ticks_msec() - w0) / 4000.0)))
		await get_tree().process_frame
	th.wait_to_finish()
	lo.step("Расставляю людей и технику", 0.88)
	for i in 3:
		await get_tree().process_frame
	if Game.autotest == "clear":
		await _snap("loading")
	_build()
	lo.step("Расставляю людей и технику", 1.0)
	for i in 4:
		await get_tree().process_frame
	lo.queue_free()
	_ready_done = true
	if Game.autotest != "":
		_autotest()

func _build() -> void:
	_environment()
	add_child(world)
	world.build(float(_w["rain"]))
	wind = Wind.new(float(_w["wind"]), float(_w["gust"]), randi() % 600)
	wind.ground = world.h
	fx = Fx.new()
	add_child(fx)
	sound = Sound.new()
	add_child(sound)
	cam = Camera3D.new()
	cam.far = 2200.0
	cam.near = 0.06
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	add_child(cam)
	cam.make_current()
	if float(_w["rain"]) > 0.0:
		fx.rain(cam, float(_w["rain"]))
	visibility = {"clear": 1.0, "windy": 0.9, "rain": 0.65, "fog": 0.4, "dusk": 0.6}[Game.weather]
	world._lap("pre")
	_spawn_units()
	world._lap("units")
	_make_hud()
	_spawn_drone()
	ops = Ops.new()
	add_child(ops)
	ops.start(self)
	assault = Assault.new()
	add_child(assault)
	assault.start(self)
	brain = Brain.new()
	add_child(brain)
	brain.start(self)
	comms = Comms.new()
	add_child(comms)
	comms.start(self)
	if Game.role == "storm" and not Game.tutorial_now and Game.autotest == "":
		be_trooper()
		return
	if Game.tutorial_now:
		Game.tutorial_now = false
		tutor = Tutorial.new()
		add_child(tutor)
		tutor.start(self)
	else:
		_say("Гнездо: карта открыта, лети куда хочешь. Жми «Взлёт».", ["start"])

func _environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	var f: String = {"clear": "kloofendal_48d_partly_cloudy_puresky", "dusk": "belfast_sunset_puresky"}.get(Game.weather, "overcast_soil_puresky")
	sm.panorama = load("res://assets/sky/%s.hdr" % f)
	sm.energy_multiplier = float(_w["sky"])
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.60
	e.ambient_light_sky_contribution = 0.62
	e.ambient_light_color = Color(0.62, 0.64, 0.66)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.tonemap_white = 1.5
	if Game.quality > 0:
		e.adjustment_enabled = true
		e.adjustment_contrast = 1.09
		e.adjustment_saturation = 1.10
	if Game.quality > 1:
		e.glow_enabled = true
		e.glow_intensity = 0.35
		e.glow_bloom = 0.02
		e.glow_hdr_threshold = 1.1
	e.fog_enabled = true
	e.fog_density = float(_w["fog"])
	e.fog_light_color = {"clear": Color(0.64, 0.72, 0.82), "dusk": Color(0.52, 0.45, 0.43)}.get(Game.weather, Color(0.56, 0.59, 0.61))
	e.fog_sky_affect = clampf(float(_w["fog"]) * 130.0, 0.0, 0.95)
	e.fog_aerial_perspective = 0.35
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = float(_w["sun"]) * 1.32
	sun.light_color = Color(1.0, 0.78, 0.60) if Game.weather == "dusk" else Color(1.0, 0.95, 0.87)
	sun.rotation_degrees = Vector3(-9 if Game.weather == "dusk" else -46, 38, 0)
	sun.shadow_enabled = Game.quality > 0 and Game.weather in ["clear", "dusk", "windy"]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Game.quality < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [40.0, 70.0, 150.0][clampi(Game.quality, 0, 2)]
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.4
	sun.shadow_blur = 1.4
	sun.light_angular_distance = 0.5 if Game.quality > 1 else 0.0
	if Game.quality > 1:
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	add_child(sun)
	_sun = sun

## Вылет штурмовиком: дрон остаётся в ящике, игрок идёт с отрядом.
func be_trooper() -> void:
	drone.freeze = true
	drone.visible = false
	drone.collision_layer = 0
	drone.collision_mask = 0
	_layers[0].visible = false
	for c in _hud.get_children():
		if c != _msg and c != _task and c != _fps:
			c.visible = false
	sticks.set_process(false)
	sticks.set_process_unhandled_input(false)
	ops.set_process(false)
	_msg.visible = false
	_task.visible = false
	for fd in foes:
		fd.radius *= 1.2
	me = Trooper.new()
	add_child(me)
	me.start(self, world.home + Vector3(1.5, 0, 6.0))
	mission = Mission.new()
	add_child(mission)
	mission.start(self, me)
	_say("Гнездо: ты в отряде «Клён». Снаряжайся.")

## Мелочь отлетает: каска, бутылка, телефон. Падает на землю и лежит двадцать секунд.
var _fly := 0
func fly_off(mesh: Mesh, mat: Material, p: Vector3, v: Vector3, rest: float, water := false) -> void:
	if _fly > 14 or p.distance_to(drone.global_position) > 140.0:
		return
	_fly += 1
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	add_child(m)
	m.global_position = p
	var spin := Vector3(randf_range(-9, 9), randf_range(-6, 6), randf_range(-9, 9))
	var t := 0.0
	var move := func(k: float) -> void:
		t = k
		var q := p + v * k + Vector3(0, -4.9 * k * k, 0)
		m.global_position = Vector3(q.x, maxf(q.y, world.h(q.x, q.z) + rest), q.z)
		if q.y > world.h(q.x, q.z) + rest:
			m.rotation = spin * k
	var tw := create_tween()
	tw.tween_method(move, 0.0, 1.6, 1.6)
	tw.tween_callback(func() -> void:
		if water:
			_puddle(m.global_position))
	tw.tween_interval(20.0)
	tw.tween_callback(func() -> void:
		_fly -= 1
		m.queue_free())

func _puddle(p: Vector3) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.22
	c.bottom_radius = 0.22
	c.height = 0.004
	c.radial_segments = 18
	m.mesh = c
	var w := StandardMaterial3D.new()
	w.albedo_color = Color(0.05, 0.06, 0.07, 0.6)
	w.roughness = 0.02
	w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material_override = w
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.global_position = world.on(p.x, p.z, 0.02)
	m.scale = Vector3(0.1, 1, 0.1)
	var t := create_tween()
	t.tween_property(m, "scale", Vector3(1, 1, 0.8), 1.5).set_ease(Tween.EASE_OUT)
	t.tween_interval(18.0)
	t.tween_callback(m.queue_free)

# ---------- устройство: пауза, «Назад», вырез экрана ----------
func _notification(what: int) -> void:
	if not _ready_done or ended:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if comms.open:
			comms.toggle()
		elif map_open():
			toggle_map()
		elif is_instance_valid(_ask):
			_ask.queue_free()
		elif off:
			if is_instance_valid(_desk.overlay):
				_desk.overlay.queue_free()
			elif not _desk._busy:
				_desk.put_on(goggles_on)
		else:
			ask_exit(_hud if me == null else me._ui)
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		comms.talk(false)
		Game.save()
		get_tree().paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		get_tree().paused = false

## Кнопки не прячутся под камеру и скругления.
func _insets(c: Control) -> void:
	var sc := Vector2(DisplayServer.screen_get_size())
	var sa := DisplayServer.get_display_safe_area()
	if not OS.has_feature("mobile") or sc.x < 1.0 or sa.size.x < 1:
		return
	var k := get_viewport().get_visible_rect().size.x / sc.x
	c.offset_left = clampf(sa.position.x * k, 0.0, 70.0)
	c.offset_right = -clampf((sc.x - sa.end.x) * k, 0.0, 70.0)

var _slow := 0.0
## Телефон не тянет даже на самой низкой чёткости: снизить графику на следующий вылет.
func _watch_fps(f: float) -> void:
	if _scale > 0.65 or f > 21.0 or Game.quality == 0 or Game.autotest != "":
		_slow = 0.0
		return
	_slow += 1.0
	if _slow > 12.0:
		_slow = -9999.0
		Game.quality -= 1
		Game.save()
		_say("Графика снижена: со следующего вылета будет плавнее.")

func throw_nade(p: Vector3, v: Vector3, mine: bool) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.05
	s.height = 0.1
	s.radial_segments = 10
	s.rings = 6
	m.mesh = s
	m.material_override = Mats.flat(Color(0.10, 0.12, 0.07))
	add_child(m)
	m.global_position = p
	var t := 0.0
	var dt := 1.0 / 30.0
	while t < 2.6:
		v.y -= 9.8 * dt
		var q := p + v * dt
		var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, q, 1))
		if not r.is_empty():
			q = r["position"] + r["normal"] * 0.06
			v = v.bounce(r["normal"]) * 0.38
		p = q
		m.global_position = p
		t += dt
		await get_tree().create_timer(dt, false, true).timeout
		if ended or not is_inside_tree():
			return
	m.queue_free()
	_npc_boom = not mine
	_explode(p, 0.75, null, Vector3.DOWN)
	_npc_boom = false
	if me != null and me.eye().distance_to(p) < 6.5:
		me.hurt(110.0 * (1.0 - me.eye().distance_to(p) / 6.5))

# ---------- рация словами ----------
func radio_state() -> Dictionary:
	var d := {"drones": drones_left, "kills": kills, "own": assault._live(assault.own), "foe": assault._live(assault.foe), "hold": int(assault.hold * 100)}
	if me != null:
		d["hp"] = int(me.hp)
		d["rounds"] = me.ammo
		d["dist"] = int(me.eye().distance_to(assault.place))
	else:
		d["batt"] = int(drone.battery_left() * 100)
		d["dist"] = int(drone.global_position.distance_to(world.home))
	return d

const SQUAD := {"rear": "Заходим с тыла!", "turn": "Разворачиваемся, за тобой!", "push": "Вперёд, перебежками!", "flank": "Обходим дом с фланга!", "hold": "Держим позицию, огонь!", "back": "Отходим, прикрываю!", "storm": "Заходим в дом!", "grenade": "Гранаты к бою!", "follow": "Иду за тобой!"}
## Команда, понятая из слов игрока или выданная командиром.
func radio_act(a: String, kind: String) -> void:
	match a:
		"drone":
			if me != null:
				return
			if drone.alive and drone.armed:
				_say("Гнездо: у тебя борт в воздухе. Сначала посади или потеряй его.")
			else:
				request_drone(kind if kind != "" else _spec_id)
		"target": _cmd_target()
		"jam": _cmd_jam()
		"arty":
			if me != null:
				_support(2.0)
			else:
				_cmd_arty()
		"support": _support(1.0)
		"medic":
			if me != null and not me.alive:
				me.feed(tr("Медик уже ищет дорогу к тебе."))
			elif me != null:
				me.medicine()
		"assault": _cmd_assault()
		"map":
			if not map_open():
				toggle_map()
		"home":
			ask_exit(_hud)
		_:
			if SQUAD.has(a):
				squad_order(a)

func squad_order(a: String) -> void:
	if not assault.active and me == null:
		_say("Гнездо: пока тихо.", ["no_target"])
		return
	var n := 0
	var who: Person = null
	for p in (assault.own if assault.active else mission.squad):
		if is_instance_valid(p) and p.state != Person.DEAD and p.state != Person.HIDE and (p.team == 0 or me == null):
			p.order(a + ("/suppress" if a in ["hold", "back"] else "/free"))
			n += 1
			if who == null or p.global_position.distance_to(drone.global_position) < who.global_position.distance_to(drone.global_position):
				who = p
	if n > 0 and me != null:
		who.speak(SQUAD[a])
	elif n > 0:
		var i := randi() % 3 + 1
		var t := "Клён-%d: " % i + tr(SQUAD[a])
		_say(t)
		comms._line(t)
	if me != null:
		if assault.active:
			me.order_txt = tr("Приказ: ") + tr(SQUAD[a])

## Командир без сети: приказ по обстановке.
func local_order() -> void:
	if me == null or not assault.active:
		return
	var d := me.eye().distance_to(assault.place)
	var a := "push"
	if d < 34.0:
		a = "storm" if assault._live(assault.foe) < 5 or assault.hold > 0.3 else "grenade" if randf() < 0.4 else "flank"
	elif me.hp < 35.0:
		a = "hold"
	squad_order(a)

## Удар поддержки для штурмовика: по ближайшему врагу у дома.
func _support(k: float) -> void:
	if me == null or me.supports <= 0:
		_say("Гнездо: поддержки больше нет.")
		return
	var best: Person = null
	for p in assault.foe:
		if is_instance_valid(p) and p.state != Person.DEAD and p.state != Person.HIDE and p.global_position.distance_to(me.global_position) > 20.0:
			if best == null or p.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position):
				best = p
	if best == null:
		_say("Гнездо: целей не вижу.", ["no_target"])
		return
	me.supports -= 1
	_say("Гнездо: борт вылетел, восемь секунд. Пригнись!")
	var bid := best.get_instance_id()
	get_tree().create_timer(8.0).timeout.connect(func() -> void:
		var o := instance_from_id(bid) as Person
		if o != null and not ended:
			_explode(o.global_position + Vector3(0, 0.5, 0), k, null, Vector3.DOWN))

func hold_still(on: bool) -> void:
	if me != null:
		return
	if not on and map_open():
		return
	sticks.reset()
	sticks._id = [-1, -1]
	sticks.set_process_unhandled_input(not on and not off)
	drone.assist = on or off or Game.mode == 0
	drone.acro = not on and not off and Game.mode == 2
	drone._hold_alt = NAN
	if not on and not sticks.spring_throttle:
		sticks._thr = 1.0 / float(_spec["twr"])

# ---------- население ----------
func _veh(k: String, path: PackedVector2Array, i: int, dir := 1, lane := 0.0, team := "civ") -> Vehicle:
	var v := _team(Vehicle.new(), team)
	v.setup(world, self, k, path, i, dir)
	v.lane = lane
	add_child(v)
	vehicles.append(v)
	if path.size() > 1:
		var a := path[clampi(i, 0, path.size() - 2)]
		var b := path[clampi(i, 0, path.size() - 2) + 1]
		v.rotation.y = atan2(-(b - a).x * dir, -(b - a).y * dir)
	return v

func _person(role: String, model: String, p: Vector2, roam := 16.0) -> Person:
	var n := Person.new()
	n.setup(world, self, role, model, world.on(p.x, p.y))
	n.roam = roam
	if role == "ally":
		n.kit = [{"bat": 1}, {"parts": 1}, {"bat": 1, "parts": 1}, {}][persons.size() % 4].duplicate()
	if model.begins_with("old"):
		n.pace = 0.72
	add_child(n)
	persons.append(n)
	return n

func _team(v: Vehicle, t: String) -> Vehicle:
	v.team = t
	v.enemy = t == Game.enemy()
	return v

func _dense(line: PackedVector2Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	var n := int(line[0].distance_to(line[2]) / 14.0)
	for i in n + 1:
		o.append(line[0].lerp(line[2], float(i) / n))
	return o

func _walker(role: String, model: String, node_i: int, side: float) -> void:
	var l: Array = world.links[node_i]
	var a: Vector2 = world.nodes[node_i]
	var b: Vector2 = world.nodes[l[randi() % l.size()]]
	var n := (b - a).normalized()
	var p := a.lerp(b, randf_range(0.1, 0.9)) + n.orthogonal() * side
	if not world.is_free(p):
		p = a + n * 8.0 + n.orthogonal() * side
	var w := _person(role, model, p, 10.0)
	w.grid = node_i
	w.side = side
	w._wait = randf() * 2.0

func _spawn_units() -> void:
	var r := world.rng
	var foe := Game.enemy()
	var own := Game.side
	var none := PackedVector2Array()
	var variety := ["ural", "fuel", "gunbus", "zu"]
	for i in 8:
		var rd: PackedVector2Array = world.roads[i % 4]
		_veh(variety[(i + int(i / 4.0)) % 4], rd, int(rd.size() * (0.5 + 0.05 * i)) % rd.size(), 1 if i % 2 == 0 else -1, 0.0 if i % 2 == 0 else 4.0, foe)
	var heavy := {"ru": ["t80", "btr80", "mtlb", "kamaz", "t72"], "ua": ["t72", "btr70", "mtlb", "kamaz", "btr80"]}
	# колонны: бронетехника, снабжение, мотогруппа
	for k in 4:
		_column(k, k, 5, true)
	_column(2, 1, 4, false, 30)
	_column(0, 2, 5, false, int(world.road.size() * 0.75))
	_column(1, 0, 4, false, int(world.roads[1].size() * 0.8))
	# питбайки, мотоциклы, квадроциклы, пикапы
	var light := ["pitbike", "moto", "atv", "pickup"]
	for i in light.size():
		var rd: PackedVector2Array = world.roads[i % 4]
		_veh(light[i], rd, int(rd.size() * (0.35 + 0.07 * i)) % rd.size(), 1 if i % 2 == 0 else -1, 0.0 if i % 2 == 0 else 4.0, foe)
	# базы
	var park := ["rab", "kamaz", heavy[foe][0], "m777", heavy[foe][1], "uaz", "pitbike", "zu", "fuel", "ural"]
	for bi in world.bases.size():
		var base := Vector2(world.bases[bi].x, world.bases[bi].z)
		for i in park.size():
			if bi > 1 and i in [3, 6, 7]:
				continue
			var a := TAU * i / park.size() + 0.35 + bi
			var v := _veh(park[i], none, 0, 1, 0.0, foe)
			var d := 21.0 if i % 2 == 0 else 52.0
			v.position = world.on(base.x + cos(a) * d, base.y + sin(a) * d)
			v.rotation.y = a * 2.0
			v._settle(1.0)
		for i in [6, 8, 11][clampi(Game.quality, 0, 2)] - (3 if bi > 2 else 0):
			var a := r.randf() * TAU
			_person("soldier", "sol_" + foe, base + Vector2(cos(a), sin(a)) * r.randf_range(8, 80), 14.0)
	# посты и пехота в окопах
	for a in [[-330, 190], [300, 60], [-340, -300], [60, -690], [430, 340]]:
		for i in 2:
			_person("soldier", "sol_" + foe, world.m2(a[0] + 8 + i * 5.0, a[1] + 10.0), 8.0)
	# свои: позиция у точки взлёта и пост на дороге
	var hp := Vector2(world.home.x, world.home.z)
	for i in 6:
		_person("ally", "sol_" + own, hp + Vector2.from_angle(i * 1.05) * r.randf_range(8, 22), 7.0)
	for i in 4:
		_person("ally", "sol_" + own, world.m2(-740 + i * 6.0, 395 + i * 3.0), 6.0)
	for a in [[-560, 300], [-600, -60]]:
		for i in 2:
			_person("ally", "sol_" + own, world.m2(a[0] + i * 5.0, a[1]), 7.0)
	var op := [heavy[own][0], heavy[own][1], "pickup", "pitbike"]
	for i in op.size():
		var v := _veh(op[i], none, 0, 1, 0.0, own)
		var p := hp + Vector2.from_angle(i * 0.7 + 1.9) * 30.0
		v.position = world.on(p.x, p.y)
		v.rotation.y = i * 1.1
		v._settle(1.0)
	_veh("moto", world.road, 6, 1, 0.0, own)
	# чужие разведчики в небе
	for a in [[world.city, 170.0], [world.city, 90.0], [world.city, 260.0], [world.center, 200.0], [world.center, 110.0], [world.town, 130.0], [world.town, 210.0], [Vector2(world.bases[0].x, world.bases[0].z), 140.0], [Vector2(world.bases[1].x, world.bases[1].z), 120.0], [Vector2(world.bases[3].x, world.bases[3].z), 150.0]]:
		var fd := FoeDrone.new()
		fd.setup(self, a[0], a[1])
		add_child(fd)
		foes.append(fd)
	for a in [[hp, 80.0], [hp, 190.0], [world.town, 100.0], [world.city, 130.0], [world.center, 150.0]]:
		var ad := AllyDrone.new()
		ad.setup(self, a[0], a[1])
		add_child(ad)
	# прохожие и патрули на улицах
	var q := clampi(Game.quality, 0, 2)
	for i in [56, 96, 140][q]:
		_walker("civil", ["civ_f", "civ_w", "civ_m", "old_f", "old_m"][i % 5], r.randi() % world.nodes.size(), 5.2 if i % 2 == 0 else -5.2)
	for i in 6:
		var n := r.randi() % 15
		for k in 2:
			_walker("soldier", "sol_" + foe, n, 4.6 + k * 1.4)
	# машины по улицам
	for i in world.streets.size():
		var kind: String = ["lada", "vaz", "pickup_civ", "uaz", "bus_civ", "kamaz_civ"][i % 6]
		var v := _veh(kind, _dense(world.streets[i]), 3 + i % 5, 1 if i % 2 == 0 else -1, 0.4 if i % 2 == 0 else 3.6, foe if kind == "uaz" else "civ")
		v.info = v.info.duplicate()
		v.info["speed"] = 7.0
		if i % 2 == 0:
			var v2 := _veh(["vaz", "lada", "uaz_civ", "pickup_civ"][i % 4], _dense(world.streets[i]), 8, -1, 3.6, "civ")
			v2.info = v2.info.duplicate()
			v2.info["speed"] = 6.5
	# мирные
	var civ := ["old_f", "civ_w", "old_m", "civ_f", "civ_m"]
	for i in [16, 30, 40][q]:
		var c: Vector2 = world.center if i % 2 == 0 else world.city
		var p := c + Vector2(r.randfn(0, 60), r.randfn(0, 60))
		if world.is_free(p):
			_person("civil", civ[i % 5], p, 26.0)
	var cars := ["vaz", "lada", "kamaz_civ", "uaz_civ", "pickup_civ", "lada", "bus_civ", "vaz", "van_civ", "lada", "uaz_civ", "vaz"]
	for i in cars.size():
		var rd: PackedVector2Array = world.roads[i % 3]
		_veh(cars[i], rd, int(rd.size() * (0.15 + 0.06 * i)) % rd.size(), 1 if i % 2 == 0 else -1, 0.0 if i % 2 == 0 else 4.0, "civ")
	_veh("vaz", world.street, 0, 1, 0.0, "civ")
	for i in 26:
		var c := Chicken.new()
		var p := world.center + Vector2(r.randf_range(-75, 75), r.randf_range(-75, 75))
		c.setup(world, self, world.on(p.x, p.y))
		add_child(c)
		hens.append(c)

func _spawn_drone() -> void:
	if is_instance_valid(drone):
		drone.queue_free()
	drone = Drone.new()
	drone.setup(_spec, wind, float(Game.brig()["cap"]))
	drone.acro = Game.mode == 2
	drone.assist = Game.mode == 0
	add_child(drone)
	drone.global_position = world.home + Vector3(0, 0.35, 0)
	var to := world.base - world.home
	drone.rotation.y = atan2(-to.x, -to.z)
	drone.crashed.connect(_on_crash)
	drone.bumped.connect(_on_bump)
	drone.part_lost.connect(_on_part)
	drone.world = world
	drone.rustle.connect(func(k: float) -> void: sound.one("shot", -34.0 + k * 10.0, 2.6))
	drone.tangled.connect(func() -> void: _say("Запутался в ветках! Держи стик до упора."))
	ready_drone = false
	_prep = -1.0
	if is_instance_valid(_help):
		_help.helping = false
	_help = null
	osd.cracked = false
	osd._crack.clear()
	zoom = 1.0
	if zbar:
		zbar.set_z(1.0)
	lost_t = 0.0
	_dead_cam = false
	cam_tilt = -10.0 if drone.assist and _spec["kind"] == "strike" else float(_spec["tilt"])
	bombs = 3 if _spec["kind"] == "bomber" else 0
	sticks.spring_throttle = _spec["kind"] != "strike" or drone.assist
	if is_instance_valid(_mode_btn):
		_mode_btn.text = tr(["Лёгкий", "Угол", "Акро"][Game.mode]).to_upper()
	if is_instance_valid(_take):
		_take.visible = true
	sticks.reset()
	osd.noise = 0.0

# ---------- интерфейс ----------
func _make_hud() -> void:
	var l1 := CanvasLayer.new()
	l1.layer = 1
	_layers.append(l1)
	_visor = Visor.new()
	add_child(_visor)
	add_child(l1)
	osd = Osd.new()
	osd.set_anchors_preset(Control.PRESET_FULL_RECT)
	l1.add_child(osd)
	var cr := ColorRect.new()
	cr.set_anchors_preset(Control.PRESET_FULL_RECT)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load("res://shaders/analog.gdshader")
	post.set_shader_parameter("recon", 1.0 if _spec["kind"] == "recon" else 0.0)
	post.set_shader_parameter("drops", float(_w["rain"]))
	cr.material = post
	l1.add_child(cr)
	var l2 := CanvasLayer.new()
	l2.layer = 2
	_layers.append(l2)
	add_child(l2)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = Ui.theme()
	l2.add_child(_hud)
	_insets(_hud)
	sticks = Sticks.new()
	_hud.add_child(sticks)
	_msg = Ui.label("", 18, Color(0.93, 0.92, 0.86))
	_msg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_msg.add_theme_constant_override("outline_size", 6)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_msg.offset_left = -300
	_msg.offset_right = 300
	_msg.offset_top = 118
	_msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_msg)
	_goal = Ui.label("", 19, Ui.INK)
	_goal.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_goal.add_theme_constant_override("outline_size", 5)
	_goal.position = Vector2(150, 100)
	_hud.add_child(_goal)
	_task = Ui.label("", 18, Color(1.0, 0.86, 0.55))
	_task.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_task.offset_left = -330
	_task.offset_right = 330
	_task.offset_top = -44
	_task.offset_bottom = -8
	_task.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_task.add_theme_stylebox_override("normal", Ui.box(Color(0.03, 0.03, 0.025, 0.62), Ui.ACC, 0, 10))
	_task.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_task)
	_fps = Ui.label("", 13, Color(0.6, 0.95, 0.6))
	_fps.position = Vector2(14, 2)
	_fps.visible = Game.show_fps
	_hud.add_child(_fps)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	# кнопки столбиками в средней трети экрана: там OSD пустой
	_btn("Меню", Vector2(12, 100), false, func() -> void: ask_exit(_hud))
	_btn("Очки", Vector2(12, 154), false, goggles_off)
	_btn("Рация", Vector2(12, 208), false, func() -> void: _radio.visible = not _radio.visible)
	_btn("Карта", Vector2(12, 262), false, toggle_map)
	var sp := _btn("Говорить", Vector2(12, 316), false, func() -> void: pass)
	sp.button_down.connect(func() -> void: comms.talk(true))
	sp.button_up.connect(func() -> void: comms.talk(false))
	_take = _btn("Взлёт", Vector2(12, 100), true, func() -> void:
		drone.takeoff()
		_take.visible = false
		sticks.reset()
		sound.one("click"), Color(1.0, 0.8, 0.25))
	_kind_buttons()
	_radio = VBoxContainer.new()
	_radio.position = Vector2(150, 160)
	_radio.visible = false
	_hud.add_child(_radio)
	for a in [["Написать", func() -> void: comms.toggle()], ["Дай цель", _cmd_target], ["Где РЭБ?", _cmd_jam], ["Арта по метке", _cmd_arty], ["Где штурм?", _cmd_assault], ["Домой", func() -> void: _finish("Вернулся на точку", kills > 0)]]:
		var f: Callable = a[1]
		var b := Ui.osd(Ui.button(a[0], func() -> void:
			_radio.visible = false
			f.call()))
		b.custom_minimum_size = Vector2(170, 44)
		_radio.add_child(b)

## Кнопки, свои у каждого вида дрона. Меняются вместе с бортом.
func _kind_buttons() -> void:
	for q in _kind_ui:
		if is_instance_valid(q):
			q.queue_free()
	_kind_ui.clear()
	_mode_btn = null
	zbar = null
	match _spec["kind"]:
		"strike":
			_mode_btn = _btn(["Лёгкий", "Угол", "Акро"][Game.mode], Vector2(12, 154), true, func() -> void:
				Game.mode = (Game.mode + 1) % 3
				drone.acro = Game.mode == 2
				drone.assist = Game.mode == 0
				drone._hold_alt = NAN
				cam_tilt = -10.0 if drone.assist else float(_spec["tilt"])
				sticks.spring_throttle = drone.assist
				sticks._thr = 0.5 if drone.assist else 1.0 / float(_spec["twr"])
				_mode_btn.text = tr(["Лёгкий", "Угол", "Акро"][Game.mode]).to_upper())
			_kind_ui.append(_mode_btn)
		"bomber":
			_kind_ui.append(_btn("Сброс", Vector2(12, 154), true, _drop))
		"recon":
			_kind_ui.append(_btn("Метка", Vector2(12, 154), true, _mark, Color(1.0, 0.8, 0.25)))
			_kind_ui.append(_btn("Камера ▲", Vector2(12, 208), true, func() -> void: cam_tilt = minf(cam_tilt + 8.0, 20.0)))
			_kind_ui.append(_btn("Камера ▼", Vector2(12, 262), true, func() -> void: cam_tilt = maxf(cam_tilt - 8.0, -85.0)))
			zbar = ZoomBar.new()
			_hud.add_child(zbar)
			zbar.anchor_left = 1
			zbar.anchor_right = 1
			zbar.offset_left = -290
			zbar.offset_right = -150
			zbar.offset_top = 96
			zbar.offset_bottom = 430
			zbar.changed.connect(func(z: float) -> void: zoom = z)
			_kind_ui.append(zbar)

func _btn(t: String, p: Vector2, right: bool, f: Callable, col := Color(0.95, 0.97, 0.94)) -> Button:
	var b := Ui.osd(Ui.button(tr(t), f), col)
	b.custom_minimum_size = Vector2(124, 46)
	_hud.add_child(b)
	if right:
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		b.offset_left = -p.x - 124
		b.offset_right = -p.x
	else:
		b.offset_left = p.x
		b.offset_right = p.x + 124
	b.offset_top = p.y
	b.offset_bottom = p.y + 46
	return b

## Спросить, прежде чем выйти: кнопку легко задеть случайно.
var _ask: Control
func ask_exit(parent: Control) -> void:
	if is_instance_valid(_ask):
		return
	_ask = Control.new()
	_ask.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.theme = Ui.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.add_child(dim)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(0.07, 0.074, 0.062, 1), Ui.ACC, 4))
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -270
	p.offset_right = 270
	p.offset_top = -105
	p.offset_bottom = 105
	_ask.add_child(p)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 28
	v.offset_right = -28
	v.offset_top = 22
	v.offset_bottom = -22
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 22)
	p.add_child(v)
	var l := Ui.label("Точно закончить вылет?", 26)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var no := Ui.button("Нет, летим", func() -> void: _ask.queue_free(), true)
	var yes := Ui.button("Да, выйти", func() -> void: _finish("Вылет окончен", kills > 0))
	for b in [no, yes]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(0, 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	parent.add_child(_ask)

## Снять очки: дрон висит сам, бой продолжается, вокруг блиндаж.
func goggles_off() -> void:
	if off or _busy_g or ended:
		return
	_busy_g = true
	sound.one("click", -10.0, 0.6)
	var t := create_tween().set_parallel().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(_visor, "k", 1.0, 0.5)
	t.tween_property(_visor, "slide", 0.35, 0.5)
	t.chain().tween_callback(_to_room)

func _to_room() -> void:
	off = true
	for l in _layers:
		l.visible = false
	sticks.set_process_unhandled_input(false)
	sticks.reset()
	sticks._id = [-1, -1]
	drone.assist = true
	drone.acro = false
	drone._hold_alt = NAN
	if _desk == null:
		_desk = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
		_desk.flight = self
		_desk.position = Vector3(0, 3000, 0)
		add_child(_desk)
	_desk.visible = true
	_desk.ui.get_parent().visible = true
	_desk.set_process(true)
	_desk.set_process_unhandled_input(true)
	_sun.visible = false
	_desk.cam.make_current()
	_visor.k = 0.0
	_visor.slide = 0.0
	_desk.take_off()
	_busy_g = false

func goggles_on() -> void:
	if not off:
		return
	_desk.visor.k = 0.0
	_desk.visible = false
	_desk.ui.get_parent().visible = false
	_desk.set_process(false)
	_desk.set_process_unhandled_input(false)
	_sun.visible = true
	cam.make_current()
	for l in _layers:
		l.visible = true
	sticks.set_process_unhandled_input(true)
	sticks.reset()
	if drone.alive:
		drone.acro = Game.mode == 2
		drone.assist = Game.mode == 0
		drone._hold_alt = NAN
		if not sticks.spring_throttle:
			sticks._thr = 1.0 / float(_spec["twr"])
	else:
		_rest = 0.4 if ready_drone else 1.6
	off = false
	_visor.k = 1.0
	_visor.slide = 0.0
	_visor.open(0.6)

func status() -> String:
	if _prep > 0.0 and drone.alive:
		return tr("Готовят другой борт…") + "  %d" % int(ceil(_prep))
	if not drone.alive:
		if drones_left <= 0:
			return tr("Дроны кончились")
		if ready_drone:
			return tr("Новый борт готов. Надевай очки.")
		if _prep > 0.0:
			return tr(["Проверяют связь…", "Вешают заряд…", "Ставят батарею…"][clampi(int(_prep / 3.0), 0, 2)]) + "  %d" % int(ceil(_prep))
		return tr("Борт потерян. Запроси новый, осталось %d") % drones_left
	if not drone.armed:
		return tr("Дрон на земле. Очки сняты.")
	return tr("Дрон висит. Высота %d м, %.2f В на банку, до дома %d м") % [int(drone.global_position.y - world.h(drone.global_position.x, drone.global_position.z)), drone.cell_volts(), int(drone.global_position.distance_to(world.home))]

func _say(t: String, voice: Array = []) -> void:
	t = tr(t)
	if me != null:
		me.feed(t)
		sound.say(voice)
		return
	_msg.text = t if tutor == null else ""
	sound.say(voice)
	get_tree().create_timer(6.5).timeout.connect(func() -> void:
		if _msg.text == t:
			_msg.text = "")

## Предупреждение голосом не чаще раза в 25 секунд.
func _warn(id: String) -> void:
	if tutor == null and float(_said.get(id, -99.0)) < Time.get_ticks_msec() / 1000.0 - 25.0:
		_said[id] = Time.get_ticks_msec() / 1000.0
		sound.say([id], false)

func _voice_where(p: Vector3) -> Array:
	var d := p - drone.global_position
	var az := int(fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0))
	return ["az", "n%d" % int(az / 100.0), "n%d" % (int(az / 10.0) % 10), "n%d" % (az % 10), "dist"] + Sound.num(int(Vector2(d.x, d.z).length()))

func _vname(v: Vehicle) -> String:
	match v.kind:
		"t80", "t72": return "v_tank"
		"btr70", "btr80": return "v_apc"
		"mtlb": return "v_mtlb"
		"m777": return "v_gun"
		"rab": return "v_jam"
		"pitbike", "moto", "atv": return "v_bike"
	return "v_car"

# ---------- рация ----------
func _where(p: Vector3) -> String:
	var d := p - drone.global_position
	var az := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	return "азимут %03d, %d м" % [int(az), int(Vector2(d.x, d.z).length() / 10.0) * 10]

func _near(only := "") -> Vehicle:
	var best: Vehicle = null
	for v in vehicles:
		if not v.dead and v.enemy and (only == "" or v.kind == only):
			if best == null or v.global_position.distance_to(drone.global_position) < best.global_position.distance_to(drone.global_position):
				best = v
	return best

func _cmd_target() -> void:
	var v := _near()
	if v == null:
		_say("Гнездо: целей не вижу.", ["no_target"])
	else:
		_say("Гнездо: %s, %s." % [v.info["name"], _where(v.global_position)], ["target", _vname(v)] + _voice_where(v.global_position))

func _cmd_assault() -> void:
	if not assault.active and not assault.begin():
		_say("Гнездо: пока тихо.", ["no_target"])
		return
	_say("Гнездо: дом, %s." % _where(assault.place), ["as_where"] + _voice_where(assault.place))

func _cmd_jam() -> void:
	var v := _near("rab")
	if v == null:
		_say("Гнездо: РЭБ поблизости нет.", ["jam_none"])
	else:
		_say("Гнездо: РЭБ, %s." % _where(v.global_position), ["jam"] + _voice_where(v.global_position))

func _cmd_arty() -> void:
	if arty <= 0:
		_say("Гнездо: у арты пусто.", ["arty_none"])
		return
	for v: Vehicle in get_tree().get_nodes_in_group("vehicle"):
		if v.marked and not v.dead:
			arty -= 1
			_say("Гнездо: принял, %s. Двенадцать секунд." % v.info["name"], ["arty_ok"])
			var vid := v.get_instance_id()
			for i in 4:
				get_tree().create_timer(12.0 + i * 1.1).timeout.connect(func() -> void:
					var o := instance_from_id(vid) as Vehicle
					if o != null and not ended:
						var s := 14.0 - i * 3.0
						var p: Vector3 = o.global_position + Vector3(randfn(0, s * 0.5), 0, randfn(0, s * 0.5))
						_explode(world.on(p.x, p.z), 2.4, null, Vector3.DOWN))
			return
	_say("Гнездо: нет меток. Нужен разведчик.", ["no_mark"])

func _mark() -> void:
	var best: Vehicle = null
	var ba := 0.05 / zoom + 0.012
	var f := -cam.global_transform.basis.z
	for v: Vehicle in get_tree().get_nodes_in_group("vehicle"):
		var to: Vector3 = v.global_position + Vector3(0, 1, 0) - cam.global_position
		var a := f.angle_to(to)
		if a < ba and to.length() < 2000.0 and not v.dead:
			var q := PhysicsRayQueryParameters3D.create(cam.global_position, v.global_position + Vector3(0, 1.6, 0), 1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				best = v
				ba = a
	sound.one("click")
	if best == null:
		_say("В перекрестии пусто.", ["mark_empty"])
	elif best.team == "civ":
		_say("Гнездо: это гражданские, отставить.", ["mark_civ"])
	elif not best.enemy:
		_say("Гнездо: это свои, отставить.", ["mark_ally"])
	elif not best.marked:
		best.marked = true
		marks += 1
		score += 60 if Game.brigade == 1 else 30
		_say("Гнездо: есть метка, %s." % best.info["name"], ["mark", _vname(best)])

func _drop() -> void:
	if bombs <= 0 or not drone.armed or not drone.alive:
		return
	bombs -= 1
	sound.one("click")
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = 0.04
	c.height = 0.28
	m.mesh = c
	m.material_override = Mats.flat(Color(0.13, 0.15, 0.1))
	add_child(m)
	m.global_position = drone.global_position - Vector3(0, 0.25, 0)
	_falling.append([m, drone.linear_velocity])

# ---------- бой ----------
func enemy_shot(from: Vector3, speed: float, sigma: float, dmg: float) -> void:
	if not drone.alive or ended:
		return
	_warn("shot_at")
	var p := drone.global_position
	var dist := from.distance_to(p)
	var t := dist / speed
	sound.one("shot", clampf(-6.0 - dist * 0.09, -34, -6), randf_range(0.92, 1.08))
	# стрелок бьёт с упреждением; манёвр и разброс портят прицел
	var acc := clampf(drone.linear_velocity.length() * 0.06 + drone.angular_velocity.length() * 0.10, 0.0, 2.5)
	var s := sigma * dist * (1.0 + acc) * (0.6 + 0.4 / visibility)
	var miss := Vector2(randfn(0, s), randfn(0, s))
	var side := (p - from).normalized().cross(Vector3.UP)
	var hit := p + drone.linear_velocity * t + side * miss.x + Vector3.UP * miss.y
	fx.tracer(from, from + (hit - from) * 1.25)
	if miss.length() < 0.24 + 0.03 * drone.mass:
		get_tree().create_timer(t).timeout.connect(func() -> void:
			if is_instance_valid(drone) and drone.alive:
				drone.damage(dmg)
				_shake = 0.25
				if drone.alive:
					_say("Попадание, держи дрон!", ["hit"]))

func _explode(pos: Vector3, power: float, direct: Object, dir: Vector3) -> void:
	fx.boom(pos, 0.7 + power * 0.45)
	danger.append([pos, Time.get_ticks_msec()])
	if danger.size() > 24:
		danger.pop_front()
	var d := cam.global_position.distance_to(pos)
	get_tree().create_timer(minf(d / 340.0, 4.0)).timeout.connect(func() -> void: sound.one("boom", clampf(2.0 - d * 0.02, -30, 2), randf_range(0.85, 1.1)))
	for v in get_tree().get_nodes_in_group("vehicle"):
		var r: float = v.global_position.distance_to(pos)
		if v == direct:
			# борт и корма слабее лба, сверху слабее всего
			var f: Vector3 = -v.global_transform.basis.z
			var k := 1.0 + 0.5 * clampf(dir.dot(f), -0.4, 1.0) + 0.6 * clampf(-dir.y, 0.0, 1.0)
			v.hurt(power * 1.35 * k)
		elif r < 7.0 * power:
			v.hurt(power * 0.9 * pow(1.0 - r / (7.0 * power), 1.5))
	for fd in foes:
		if is_instance_valid(fd) and not fd.dead and (fd == direct or fd.global_position.distance_to(pos) < 4.5 * power):
			fd.hurt(power)
	for p in get_tree().get_nodes_in_group("person"):
		var r: float = p.global_position.distance_to(pos)
		if p.state == Person.DEAD:
			continue
		if p.state == Person.HIDE:
			if p.global_position.distance_to(pos) < 4.5 * power and (p == direct or p.visible or randf() < 0.5):
				p.die()
				if p.role == "civil":
					_civil()
				elif p.role != "ally":
					score += 15
					_say("Гнездо: в доме кто-то был.", ["house_hit"])
			continue
		if p == direct or r < 5.5 * power:
			p.blast(pos, 1.0)
			p.die()
			if p.role == "civil":
				_civil()
			elif p.role == "ally":
				_ally()
			else:
				score += 15
		elif r < 120.0:
			if r < 16.0 * power:
				p.blast(pos, clampf(1.0 - r / (16.0 * power), 0.0, 1.0))
			p.alert(1.2)
			if p.role == "civil" and p._shelter == Vector3.INF and not p._seek_house():
				p._run_from(pos)

## Рвалось ли здесь в последнюю минуту.
func hot(p: Vector3, r: float) -> bool:
	var now := Time.get_ticks_msec()
	for q in danger:
		if now - int(q[1]) < 60000 and (q[0] as Vector3).distance_squared_to(p) < r * r:
			return true
	return false

func hot_at(p: Vector3) -> Vector3:
	var best := drone.global_position
	var m := 1e9
	for q in danger:
		if (q[0] as Vector3).distance_to(p) < m:
			m = (q[0] as Vector3).distance_to(p)
			best = q[0]
	return best

# ---------- посадка в машины ----------
## На базе бойцы время от времени садятся в стоящую машину и выезжают на дорогу.
func _boarding(dt: float) -> void:
	for v in _seats.keys():
		if mission != null and v == mission.truck:
			continue
		if not is_instance_valid(v) or v.dead:
			_seats.erase(v)
			continue
		_seats[v][1] -= dt
		if _seats[v][0] >= 2 or (_seats[v][1] <= 0.0 and _seats[v][0] > 0):
			_depart(v)
			_seats.erase(v)
		elif _seats[v][1] <= 0.0:
			_seats.erase(v)
	_board_t -= dt
	if _board_t > 0.0:
		return
	_board_t = 35.0
	var list := vehicles.filter(func(v: Vehicle) -> bool: return v.enemy and not v.dead and v.path.is_empty() and not v.info.has("rider") and float(v.info["speed"]) > 0.0 and not _seats.has(v))
	if not list.is_empty():
		call_crew(list[randi() % list.size()])

func call_crew(v: Vehicle) -> int:
	var n := 0
	for p in persons:
		if n < 3 and p.role == "soldier" and p.squad == null and p.boarding == null and p.state in [Person.IDLE, Person.WALK] and p.global_position.distance_to(v.global_position) < 75.0:
			p.boarding = v
			n += 1
	if n > 0:
		_seats[v] = [0, 45.0]
	return n

func seated(p: Person, v: Vehicle) -> void:
	if not _seats.has(v):
		p.boarding = null
		return
	_seats[v][0] += 1
	v.crew += 1
	p.boarding = null
	p.state = Person.DEAD
	p.visible = false
	_remove.call_deferred(p)

func _remove(p: Person) -> void:
	persons.erase(p)
	_troops.erase(p)
	p.queue_free()

func _depart(v: Vehicle) -> void:
	for p in persons:
		if p.boarding == v:
			p.boarding = null
	var best := 1e9
	var ri := 0
	var pi := 0
	var here := Vector2(v.global_position.x, v.global_position.z)
	for r in world.roads.size():
		for i in world.roads[r].size():
			var d := world.roads[r][i].distance_to(here)
			if d < best:
				best = d
				ri = r
				pi = i
	var rd: PackedVector2Array = world.roads[ri]
	var path := PackedVector2Array()
	var n := maxi(int(best / 12.0), 1)
	for i in n:
		path.append(here.lerp(rd[pi], float(i) / n))
	if pi < rd.size() / 2:
		for i in range(pi, rd.size()):
			path.append(rd[i])
	else:
		for i in range(pi, -1, -1):
			path.append(rd[i])
	v.path = path
	v._i = 0
	v._dir = 1
	v.once = true

# ---------- помощь своих ----------
## Сел или завис низко рядом со своим бойцом: если у него есть батарея или детали, он подойдёт и поставит.
func _resupply(dt: float) -> void:
	var d := drone.global_position
	var low := d.y - world.h(d.x, d.z) < 2.2 and drone.linear_velocity.length() < 1.6
	if _help == null:
		if not low or not drone.alive or d.distance_to(world.home) < 18.0:
			return
		for p in persons:
			if p.role == "ally" and p.state != Person.DEAD and p.state != Person.HIDE and p.squad == null and p.global_position.distance_to(d) < 16.0 and _useful(p):
				_help = p
				p.helping = true
				_help_t = 3.0
				_say(tr("Боец: вижу тебя, у меня %s. Держись рядом.") % tr(_kit_name(p)))
				return
		return
	if not is_instance_valid(_help) or _help.state == Person.DEAD or not drone.alive or not low or _help.global_position.distance_to(d) > 24.0:
		if is_instance_valid(_help):
			_help.helping = false
		_help = null
		return
	if _help.flat_dist(d) < 2.4:
		_help_t -= dt
		if _help_t <= 0.0:
			_give(_help)
			_help.helping = false
			_help = null

func _useful(p: Person) -> bool:
	var broken := false
	for k in drone.parts:
		broken = broken or not drone.parts[k]
	for i in 4:
		broken = broken or drone.health[i] < 0.99
	return (p.kit.get("bat", 0) > 0 and drone.battery_left() < 0.7) or (p.kit.get("parts", 0) > 0 and broken)

func _kit_name(p: Person) -> String:
	if p.kit.get("bat", 0) > 0:
		return "батарея и детали" if p.kit.get("parts", 0) > 0 else "батарея"
	return "детали"

func _give(p: Person) -> void:
	var got := PackedStringArray()
	if p.kit.get("bat", 0) > 0 and drone.battery_left() < 0.7:
		p.kit["bat"] -= 1
		drone.used_mah = 0.0
		got.append(tr("батарея"))
	if p.kit.get("parts", 0) > 0:
		var used := drone.used_mah
		drone.repair()
		drone.used_mah = used
		p.kit["parts"] -= 1
		osd.cracked = false
		got.append(tr("детали"))
	sound.one("click")
	_say(tr("Боец: готово, поставил: %s. Лети!") % ", ".join(got))

# ---------- новый борт ----------
## Просит сосед по рации: видно и слышно, какой борт готовят.
func request_drone(kind := "") -> void:
	if drones_left <= 0 or ready_drone or _prep > 0.0 or (drone.alive and drone.armed):
		return
	if kind != "" and Game.DRONES.has(kind):
		_want = kind
	else:
		_want = _spec_id
	_prep = 9.0
	sound.one("radio", -6.0)
	var n := tr(Game.DRONES[_want]["name"])
	var t := tr("Гнездо, запрашиваю борт «%s»") % n
	if is_instance_valid(_desk):
		_desk.mate_say(0, t)
		Comms.speak(t)
		get_tree().create_timer(3.2).timeout.connect(func() -> void:
			if is_instance_valid(_desk):
				_desk.mate_say(1, tr("Принял, готовим.")))
	comms._line("Кедр: " + t)

var _want := ""
func _swap_kind() -> void:
	if _want == "" or _want == _spec_id:
		return
	_spec_id = _want
	_spec = Game.DRONES[_spec_id]
	post.set_shader_parameter("recon", 1.0 if _spec["kind"] == "recon" else 0.0)
	_kind_buttons()

func _prepare(dt: float) -> void:
	if _prep <= 0.0:
		return
	_prep -= dt
	if _prep <= 0.0:
		_prep = -1.0
		ready_drone = true
		sound.say(["new"])
		if drone.alive and not drone.armed:
			# стоял на земле: старый борт убрали, поставили другой
			_swap_kind()
			_spawn_drone()
			ready_drone = false
			_say("Новый борт стоит на точке.")

# ---------- карта ----------
func toggle_map() -> void:
	if off:
		return
	if _map_box == null:
		_map_box = Control.new()
		_map_box.set_anchors_preset(Control.PRESET_FULL_RECT)
		_map_box.theme = Ui.theme()
		_hud.get_parent().add_child(_map_box)
		map_view = MapView.new()
		map_view.world = world
		map_view.flight = self
		_map_box.add_child(map_view)
		var z := Ui.button("+ / −", func() -> void: map_view.set_zoom(1.0 if map_view.zoom > 2.5 else map_view.zoom + 1.0, Vector2(drone.global_position.x, drone.global_position.z)))
		var c := Ui.button("Закрыть", toggle_map, true)
		for q in [[z, 24.0], [c, 92.0]]:
			q[0].set_anchors_preset(Control.PRESET_TOP_RIGHT)
			q[0].offset_left = -164
			q[0].offset_right = -20
			q[0].offset_top = q[1]
			q[0].offset_bottom = q[1] + 56.0
			_map_box.add_child(q[0])
		_map_box.visible = false
	_map_box.visible = not _map_box.visible
	_hud.visible = not _map_box.visible
	if me != null:
		return
	sticks.reset()
	sticks._id = [-1, -1]
	sticks.set_process_unhandled_input(not _map_box.visible)
	# пока смотришь карту, дрон сам держит место
	drone.assist = _map_box.visible or Game.mode == 0
	drone.acro = not _map_box.visible and Game.mode == 2
	drone._hold_alt = NAN
	if not sticks.spring_throttle and not _map_box.visible:
		sticks._thr = 1.0 / float(_spec["twr"])

func map_open() -> bool:
	return _map_box != null and _map_box.visible

# ---------- клавиши и кнопки пульта ----------
func _do(a: String) -> void:
	if ended or not is_instance_valid(drone):
		return
	if off:
		if a == "goggles" and not _desk._busy:
			_desk.put_on(goggles_on)
		elif a == "take":
			request_drone()
		return
	if map_open() and not a in ["map", "menu"]:
		return
	match a:
		"take":
			if not drone.armed and drone.alive:
				drone.takeoff()
				_take.visible = false
				sticks.reset()
		"goggles":
			goggles_off()
		"map":
			toggle_map()
		"radio":
			_radio.visible = not _radio.visible
		"mode":
			if is_instance_valid(_mode_btn):
				_mode_btn.pressed.emit()
		"act":
			if _spec["kind"] == "bomber":
				_drop()
			elif _spec["kind"] == "recon":
				_mark()
		"zoom":
			if _spec["kind"] == "recon":
				zbar.set_z(1.0 if zoom > 99.0 else zoom * 2.0)
		"menu":
			if map_open():
				toggle_map()
			elif is_instance_valid(_ask):
				_ask.queue_free()
			else:
				ask_exit(_hud)

func _unhandled_input(e: InputEvent) -> void:
	if not _ready_done:
		return
	var a := ""
	if me != null:
		if e is InputEventKey and e.pressed and not e.echo:
			var k: String = {KEY_R: "reload", KEY_G: "nade", KEY_C: "crouch", KEY_Q: "aim", KEY_T: "radio", KEY_M: "map", KEY_ESCAPE: "menu"}.get(e.physical_keycode, "")
			if k != "":
				me.act(k, true)
			if e.physical_keycode == KEY_V:
				comms.talk(true)
		elif e is InputEventKey and not e.pressed and e.physical_keycode == KEY_V:
			comms.talk(false)
		elif e is InputEventJoypadButton and e.pressed:
			var k: String = {JOY_BUTTON_X: "reload", JOY_BUTTON_B: "crouch", JOY_BUTTON_LEFT_SHOULDER: "nade", JOY_BUTTON_Y: "radio", JOY_BUTTON_BACK: "map", JOY_BUTTON_START: "menu"}.get(e.button_index, "")
			if k != "":
				me.act(k, true)
		return
	if e is InputEventKey and e.physical_keycode == KEY_V and not e.echo:
		comms.talk(e.pressed)
		return
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_T:
		comms.toggle()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		a = {KEY_SPACE: "take", KEY_G: "goggles", KEY_M: "map", KEY_R: "radio", KEY_Q: "mode", KEY_E: "act", KEY_Z: "zoom", KEY_ESCAPE: "menu"}.get(e.physical_keycode, "")
	elif e is InputEventJoypadButton and e.pressed:
		if not Game.rc.is_empty() and Input.get_joy_guid(e.device) == str(Game.rc.get("guid", "")):
			a = {0: "take", 1: "mode", 2: "act", 3: "goggles"}.get(int(e.button_index), "")
		else:
			a = {JOY_BUTTON_A: "take", JOY_BUTTON_B: "goggles", JOY_BUTTON_X: "act", JOY_BUTTON_Y: "mode", JOY_BUTTON_BACK: "map", JOY_BUTTON_START: "menu", JOY_BUTTON_LEFT_SHOULDER: "radio", JOY_BUTTON_RIGHT_SHOULDER: "zoom"}.get(e.button_index, "")
	if a != "":
		_do(a)

## За мирных: жёсткий выговор и понижение в звании. Из вылета не выгоняют.
func _civil() -> void:
	if _npc_boom:
		return
	civ_hit += 1
	var now := Time.get_ticks_msec() / 1000.0
	# один взрыв = одно взыскание
	if now < _scold:
		return
	_scold = now + 6.0
	var old := Game.rank()
	Game.demote()
	score = mini(score, 0) - 60
	Game.save()
	var k := clampi(civ_hit, 1, 3)
	var t: String = ["", "Ты куда смотришь?! Там люди живут! Старики, бабушки! Позор!", "Опять по мирным?! Ты оператор или кто?! Стыдно за тебя всей бригаде!", "Хватит! Ещё раз увижу такое, пойдёшь картошку чистить до конца службы!"][k]
	_say(tr(t) + "\n" + (tr("Разжалован: %s → %s") % [tr(old), tr(Game.rank())] if old != Game.rank() else tr("Выговор в личное дело.")), ["civ_%d" % k])
	_msg.add_theme_color_override("font_color", Color(1.0, 0.36, 0.26))
	get_tree().create_timer(7.0).timeout.connect(func() -> void: _msg.add_theme_color_override("font_color", Color(0.93, 0.92, 0.86)))

## Выстрел пехоты по пехоте: трассер и звук, если игрок рядом.
func ground_shot(a: Vector3, b: Vector3) -> void:
	var d := a.distance_to(drone.global_position)
	if d < 420.0 and randf() < 0.5:
		fx.tracer(a, b)
	if d < 320.0 and _gs <= 0.0:
		_gs = 0.07
		sound.one("shot", clampf(-12.0 - d * 0.06, -34, -12), randf_range(0.85, 1.1))

func _ally() -> void:
	if _npc_boom:
		return
	ally_hit += 1
	score -= 200
	_say("Гнездо: ты что творишь, это свои!", ["ally"])
	# в гуще штурма своих задевает: ругают, но не отстраняют
	if ally_hit > 1 and me == null:
		get_tree().create_timer(4.0).timeout.connect(func() -> void: _finish("Огонь по своим. Тебя отстранили.", false))

func on_kill(v: Vehicle) -> void:
	if v.team == "civ":
		_civil()
	elif not v.enemy:
		_ally()
	else:
		kills += 1
		score += int(v.info["xp"])
		if v.kind == "rab":
			_say("Гнездо: РЭБ горит, связь станет лучше.", ["jam_dead"])
		else:
			_say("Гнездо: %s поражён." % v.info["name"], [_vname(v), "killed"] + (["good"] if kills % 2 == 0 else []))

func _on_bump(hard: bool) -> void:
	_shake = 0.45 if hard else 0.2
	sound.one("shot", -14.0 if hard else -20.0, 0.45)
	fx.dust(drone.global_position)

## Деталь отлетела: кусок падает на землю, дрон летит дальше, но хуже.
func _on_part(p: String) -> void:
	var names := {"prop": "Отлетела лопасть! Тянет слабее.", "antenna": "Сломана антенна, связь хуже.", "camera": "Разбита камера.", "charge": "Отвалился заряд. Удар будет без взрыва."}
	_say(tr(names[p]), ["part"])
	osd.cracked = not drone.parts["camera"]
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = {"prop": Vector3(0.16, 0.01, 0.03), "antenna": Vector3(0.02, 0.14, 0.02), "camera": Vector3(0.05, 0.05, 0.05), "charge": Vector3(0.07, 0.07, 0.3)}[p]
	m.mesh = b
	m.material_override = Mats.flat(Color(0.10, 0.10, 0.09))
	add_child(m)
	m.global_position = drone.global_position
	var t := create_tween().set_parallel()
	var q := drone.global_position + drone.linear_velocity * 0.4 + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	t.tween_property(m, "global_position", world.on(q.x, q.z, 0.05), 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_property(m, "rotation", Vector3(9, 5, 7), 0.9)

func on_foe_drone(_d: FoeDrone) -> void:
	kills += 1
	score += 90
	_say("Гнездо: чужой дрон сбит!", ["air_down"])

func _on_crash(hit: Object, speed: float, pos: Vector3) -> void:
	last_hit = hit
	_dead_cam = true
	_rest = 2.6
	var kind: String = _spec["kind"]
	if drone.global_position.y < world.h(drone.global_position.x, drone.global_position.z) - 30.0:
		pass
	elif kind == "strike" and not drone.parts["charge"]:
		fx.dust(pos)
		sound.one("shot", -8.0, 0.5)
		if hit is FoeDrone:
			hit.hurt(1.0)
	elif kind == "strike" and _edge_t <= 0.0 and (hit != null or speed > 3.0 or not drone.link_ok):
		_explode(pos, float(_spec["power"]), hit, drone.linear_velocity.normalized() if speed > 1.0 else Vector3.DOWN)
	else:
		sound.one("shot", -8.0, 0.5)
	drones_left -= 1

# ---------- кадр ----------
func _link(dt: float) -> void:
	var p := drone.global_position
	var ant := world.home + Vector3(0, 6, 0)
	var d := ant.distance_to(p)
	var q := d / (RANGE * float(Game.brig()["link"]))
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ant, p, 1))
	if not hit.is_empty():
		# чем глубже за препятствием, тем хуже
		var depth: float = p.distance_to(hit["position"])
		q += clampf(0.10 + depth / 900.0, 0.0, 0.42) * clampf(d / 500.0, 0.15, 1.0)
	q += float(_w["rain"]) * 0.05 * d / RANGE
	jam = 0.0
	for v in vehicles:
		if v.kind == "rab" and not v.dead:
			jam = maxf(jam, 1.0 - v.global_position.distance_to(p) / JAM_R)
	q += jam * 0.42
	if not drone.parts["antenna"]:
		q += 0.16
	if _spec.has("fiber"):
		# по нитке сигнал чистый, пока хватает катушки
		jam = 0.0
		q = 0.1 if d < float(_spec["fiber"]) else 2.0
	q += randf_range(-0.03, 0.03) * (0.4 + q)
	var want := clampf((q - 0.22) / 0.78, 0.0, 1.0)
	loss = lerpf(loss, want, 1.0 - exp(-dt * 5.0))
	if loss > 0.97:
		lost_t += dt
		if lost_t > 1.4:
			drone.link_ok = false
	else:
		lost_t = maxf(lost_t - dt * 2.0, 0.0)
		drone.link_ok = true

func _physics_process(dt: float) -> void:
	if not _ready_done or ended:
		return
	wind.t += dt
	if drone._auto > 0.0 and not sticks.spring_throttle:
		sticks._thr = 1.0 / float(_spec["twr"])
	if me != null:
		drone.global_position = me.eye()
		world.near_shells(me.global_position)
		return
	drone.stick = Vector4(0, 0, 0, 0.5) if off or map_open() or comms.open else sticks.out
	world.near_shells(drone.global_position)
	_resupply(dt)
	if drone.alive and drone.armed and drone._auto <= 0.0 and drone.linear_velocity.length() < 0.4 and drone._ground() < 0.35:
		_landed += dt
		if _landed > 1.0:
			drone.armed = false
			_take.visible = true
			if drone.global_position.distance_to(world.home) < 18.0 and drone.repair():
				osd.cracked = false
				bombs = 3 if _spec["kind"] == "bomber" else 0
				_say("Гнездо: заменили батарею и детали. Взлетай.", ["repair"])
	else:
		_landed = 0.0
	drone.unflip(dt)
	for i in range(_falling.size() - 1, -1, -1):
		var m: MeshInstance3D = _falling[i][0]
		var v: Vector3 = _falling[i][1]
		var rel := v - wind.at(m.global_position)
		v += (Vector3(0, -9.81, 0) - rel * rel.length() * 0.0045) * dt
		var a := m.global_position
		var b := a + v * dt
		var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1 | 4 | 8))
		_falling[i][1] = v
		m.global_position = b
		if not r.is_empty() or b.y < world.h(b.x, b.z):
			m.queue_free()
			_falling.remove_at(i)
			_explode(b if r.is_empty() else r["position"], float(_spec["power"]), r.get("collider"), Vector3.DOWN)

## Боты обновляются тем реже, чем дальше от дрона. Дальние разложены по кадрам.
func _tick_all(dt: float) -> void:
	_frame += 1
	var eye := drone.global_position
	var i := 0
	for v in vehicles:
		i += 1
		v.acc += dt
		if v.dead:
			continue
		var d := minf(v.global_position.distance_to(eye), v.global_position.distance_to(_aim_at))
		if d < 160.0 or (d < 420.0 and (i + _frame) % 4 == 0) or ((i + _frame) % 16 == 0):
			v.tick(minf(v.acc, 0.5), d)
			v.acc = 0.0
	for p in persons:
		i += 1
		p.acc += dt
		var d := minf(p.global_position.distance_to(eye), p.global_position.distance_to(_aim_at) + 60.0)
		if d < 70.0 or (d < 200.0 and (i + _frame) % 3 == 0) or ((i + _frame) % 24 == 0):
			p.tick(minf(p.acc, 0.6), d)
			p.acc = 0.0
	for d in foes:
		i += 1
		d.acc += dt
		var r := d.global_position.distance_to(eye)
		if r < 260.0 or (i + _frame) % 4 == 0:
			d.tick(minf(d.acc, 0.3), r)
			d.acc = 0.0
		if _spec.has("prox") and not d.dead and drone.alive and drone.armed and r < float(_spec["prox"]):
			drone.die(d)
	for h in hens:
		i += 1
		if is_instance_valid(h):
			h.acc += dt
			var d := h.global_position.distance_to(eye)
			h.visible = d < 90.0
			if d < 90.0 and (d < 35.0 or (i + _frame) % 3 == 0):
				h.tick(minf(h.acc, 0.2), d)
				h.acc = 0.0

## Подстройка разрешения 3D под частоту: сначала падает чёткость, а не кадры.
func _perf(dt: float) -> void:
	_fps_t += dt
	if _fps_t < 1.0:
		return
	_fps_t = 0.0
	var f := Engine.get_frames_per_second()
	var cap := float(Engine.max_fps)
	_watch_fps(float(f))
	var base: float = Game.scale3d([620.0, 900.0, 1200.0][Game.quality])
	# чёткость снижаем, только если не успевает видеочип; процессор это не ускорит
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if gpu > 800.0 / cap:
		_scale = maxf(_scale - 0.08, 0.6)
	elif gpu < 550.0 / cap:
		_scale = minf(_scale + 0.04, 1.0)
	get_viewport().scaling_3d_scale = base * _scale
	if _fps and Game.show_fps:
		var rid := get_viewport().get_viewport_rid()
		_fps.text = "%d FPS  CPU %.1f  PHYS %.1f  GPU %.1f  DRAW %d  TRI %dk  x%.2f" % [int(f), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_gpu(rid), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0), get_viewport().scaling_3d_scale]

## Павшие со временем убираются, чтобы не копились.
func _clean_dead() -> void:
	if _frame % 90 != 0:
		return
	for i in range(persons.size() - 1, -1, -1):
		var p := persons[i]
		if p.state == Person.DEAD and p.dead_t > 40.0 and p != ops.node:
			persons.remove_at(i)
			for l in [assault.own, assault.foe, _troops]:
				l.erase(p)
			p.queue_free()

## Город не пустеет: вдали от игрока приходят новые люди.
var _pop0 := 0
func _refill() -> void:
	if _pop0 == 0:
		_pop0 = persons.size()
	if _frame % 240 != 0 or persons.size() >= _pop0 or world.nodes.is_empty():
		return
	var n := randi() % world.nodes.size()
	if Vector2(drone.global_position.x, drone.global_position.z).distance_to(world.nodes[n]) < 220.0:
		return
	if randf() < 0.72:
		_walker("civil", ["civ_f", "civ_w", "civ_m", "old_f", "old_m"][randi() % 5], n, 5.2 if randf() < 0.5 else -5.2)
	else:
		_walker("soldier", "sol_" + Game.enemy(), n, 4.8)

func troops() -> int:
	_troops = _troops.filter(func(p: Person) -> bool: return is_instance_valid(p) and p.state != Person.DEAD)
	return _troops.size()

func bail_out(p: Vector3, away: Vector3) -> void:
	var n := _person("soldier", "sol_" + Game.enemy(), Vector2(p.x, p.z), 8.0)
	n.bail(Vector3(away.x, 0, away.z).normalized())
	_troops.append(n)

## Машина доехала до края карты и ушла из района.
func gone(v: Vehicle) -> void:
	vehicles.erase(v)
	for c in v.convoy:
		if is_instance_valid(c) and c != v:
			c.convoy.erase(v)
	v.queue_free()

## Дороги всегда живые: каждые 30 секунд новая машина, время от времени целая колонна.
func _convoys(dt: float) -> void:
	_road_t -= dt
	if _road_t <= 0.0:
		_road_t = 30.0
		var live := 0
		for v in vehicles:
			live += int(not v.dead and v.once)
		if live < 24:
			var rd: PackedVector2Array = world.roads[randi() % world.roads.size()]
			var civ := randf() < 0.45
			var end := randf() < 0.5
			var kinds: Array = ["vaz", "lada", "kamaz_civ", "uaz_civ", "pickup_civ", "bus_civ", "van_civ"] if civ else ["pickup", "uaz", "ural", "fuel", "gunbus", "zu", "kamaz", "moto", "pitbike", "btr80", "atv", "mtlb"]
			var v := _veh(kinds[randi() % kinds.size()], rd, rd.size() - 2 if end else 1, -1 if end else 1, 4.0 if end else 0.0, "civ" if civ else Game.enemy())
			v.once = true
			v.crew = 0 if civ else 2
	_conv -= dt
	if _conv <= 0.0:
		_conv = 75.0
		var alive := 0
		for v in vehicles:
			alive += int(v.enemy and not v.dead and v.path.size() > 1)
		if alive < 24:
			_column(randi() % world.roads.size(), randi() % 4, randi_range(4, 6), true, 0, true)
	# старые подбитые машины далеко от дрона убираются с дороги
	if _frame % 600 == 0:
		for i in range(vehicles.size() - 1, -1, -1):
			var v := vehicles[i]
			if v.dead and v.path.size() > 1 and v.global_position.distance_to(drone.global_position) > 600.0:
				gone(v)

## Перестрелка на передовой: трассеры и разрывы между позициями.
func _front_line(dt: float) -> void:
	_war -= dt
	if _war > 0.0:
		return
	_war = randf_range(0.25, 2.4)
	var f := [world.m2(-330, 190), world.m2(-340, -300), world.m2(-560, 300), world.m2(-600, -60)]
	var i := randi() % 2
	var a: Vector2 = f[i] + Vector2(randfn(0, 8), randfn(0, 8))
	var b: Vector2 = f[i + 2] + Vector2(randfn(0, 14), randfn(0, 14))
	var mid := (a + b) * 0.5
	if Vector2(drone.global_position.x, drone.global_position.z).distance_to(mid) > 650.0:
		return
	if randf() < 0.07:
		fx.boom(world.on(b.x, b.y), 1.0)
		sound.one("boom", -16.0, randf_range(0.7, 1.0))
	else:
		if randf() < 0.5:
			var t := a
			a = b
			b = t
		for k in randi_range(2, 5):
			get_tree().create_timer(k * 0.11).timeout.connect(func() -> void:
				fx.tracer(world.on(a.x, a.y, 1.4), world.on(b.x, b.y, randf_range(0.5, 4.0))))
		sound.one("shot", -24.0, randf_range(0.8, 1.1))

func _column(road_i: int, kind: int, n: int, at_end: bool, start := 0, once := false) -> void:
	var group: Array = []
	var foe := Game.enemy()
	var sets := [["btr80", "t80", "t72", "mtlb", "kamaz", "pickup"], ["kamaz", "kamaz", "uaz", "btr70", "kamaz", "pickup"], ["pitbike", "pitbike", "moto", "atv", "pitbike", "moto"], ["t80", "mtlb", "m_", "btr70", "uaz", "kamaz"]]
	var rd: PackedVector2Array = world.roads[road_i]
	for i in n:
		var k: String = sets[kind][i % 6]
		if k == "m_":
			k = "t72"
		var step := 1 if kind == 2 else 2
		var idx := clampi((rd.size() - 4 - i * step) if at_end else start - i * step, 1, rd.size() - 2)
		var v := _veh(k, rd, idx, -1 if at_end else 1, 4.0 if at_end else 0.0, foe)
		# в колонне держат одну скорость
		v.info = v.info.duplicate()
		v.info["speed"] = 12.0 if kind == 2 else 7.5
		v.once = once
		v.crew = 0 if v.info.has("rider") else [3, 4, 0, 3][kind]
		group.append(v)
	for v: Vehicle in group:
		v.convoy = group

var _nh := 6.0   # прежняя смена домов, осталась для проверки
## Дом взят или штурм сорвался: отряд едет к следующему.
func _next_house(dt: float) -> void:
	if assault.active:
		_nh = 6.0
		return
	_nh -= dt
	if _nh <= 0.0 and assault.begin():
		_nh = 6.0
		if me.alive:
			me.place(assault._from)
			me.ammo = Trooper.MAG
			me.mags = 7
			me.nades = 3
			me.supports = 2
			me.hp = 100.0
		me.order_txt = tr("Приказ: взять дом вместе с отрядом")

const CREW_LINES := ["Вижу колонну, работаю.", "Связь сыплет, набираю высоту.", "Есть попадание!", "Батарея садится, веду домой.", "Чисто, иду дальше.", "Меняю винты, минуту."]
func _crew_talk(dt: float) -> void:
	if not off:
		return
	_crew_t -= dt
	if _crew_t <= 0.0 and is_instance_valid(_desk):
		_crew_t = randf_range(14, 30)
		_desk.mate_say(randi() % 2, tr(CREW_LINES[randi() % CREW_LINES.size()]))

func _process(dt: float) -> void:
	if not _ready_done or ended or not is_instance_valid(drone):
		return
	_tick_all(dt)
	_perf(dt)
	_gs -= dt
	_clean_dead()
	_refill()
	_convoys(dt)
	_front_line(dt)
	_boarding(dt)
	_prepare(dt)
	if me != null:
		_task.visible = false
		return
	_crew_talk(dt)
	if off:
		sound.update(dt, drone, 0.0, false)
	if off and _dead_cam:
		if drones_left <= 0 and _rest > 0.0:
			_rest -= dt
			if _rest <= 0.0:
				_finish("Дроны кончились", false)
		return
	if _dead_cam:
		_rest -= dt
		loss = lerpf(loss, 1.0, 1.0 - exp(-dt * 30.0))
		if _rest <= 0.0:
			if drones_left > 0 and tutor == null and not ready_drone:
				if map_open():
					toggle_map()
				_rest = 7.0
				_say("Гнездо: борт потерян. Сними очки и запроси новый.")
			elif drones_left > 0:
				_swap_kind()
				_spawn_drone()
				loss = 0.0
				if tutor:
					drones_left = maxi(drones_left, 3)
				_say("Гнездо: новый борт готов, осталось %d." % drones_left, ["new"])
			else:
				_finish("Дроны кончились", false)
				return
	else:
		_link(dt)
		_camera(dt)
		if not drone.link_ok and drone.global_position.y - world.h(drone.global_position.x, drone.global_position.z) < 0.6 and drone.linear_velocity.length() < 1.0:
			drone.die(null)
		var edge := maxf(absf(drone.global_position.x), absf(drone.global_position.z))
		if edge > 1015.0:
			loss = maxf(loss, 0.97)
			drone.link_ok = false
			_edge_t += dt
			if _edge_t > 3.0:
				_edge_t = 0.0
				_say("Гнездо: борт ушёл за границу района.", ["lost"])
				drone.die(null)
		else:
			_edge_t = 0.0
			if edge > 890.0 and Vector2(drone.global_position.x, drone.global_position.z).distance_to(Vector2(world.home.x, world.home.z)) > 260.0:
				_warn("edge")
		if drone.battery_left() <= 0.0 and drone.armed and drone.linear_velocity.length() < 0.6 and drone.throttle_now() < 0.1:
			drone.die(null)
		if drone.battery_left() < 0.2:
			_warn("low")
		elif loss > 0.62:
			_warn("link")
		_chat -= dt
		if _chat <= 0.0 and tutor == null:
			_chat = randf_range(35, 70)
			sound.say(["ch_%d" % (randi() % 6 + 1)], false)
	var l := loss if _dead_cam else maxf(loss, 0.0)
	post.set_shader_parameter("loss", l if l > 0.95 else l * Game.noise)
	post.set_shader_parameter("jam", 0.0 if _dead_cam else clampf(jam * 1.2, 0, 1))
	if not off:
		sound.update(dt, drone, l, true)
	_hud_update()

func _camera(dt: float) -> void:
	_shake = maxf(_shake - dt, 0.0)
	var b := drone.global_transform.basis
	var strike: bool = _spec["kind"] == "strike"
	if strike and drone.assist:
		# лёгкий режим: горизонт почти ровный, лишь лёгкий крен
		b = Basis(Vector3.UP, b.get_euler().y).slerp(b.orthonormalized(), 0.22)
	elif not strike:
		# подвес гасит крен и тангаж
		b = Basis(Vector3.UP, b.get_euler().y)
	var vib := 0.0 if not strike else drone.throttle_now() * (0.0022 if drone.parts["prop"] else 0.014) + _shake * 0.06 + drone._shake_t * 0.05
	var j := Vector3(randf_range(-vib, vib), randf_range(-vib, vib), randf_range(-vib, vib))
	cam.global_transform = Transform3D(b * Basis.from_euler(Vector3(deg_to_rad(cam_tilt) + j.x, j.y, j.z)), drone.global_position + b * Vector3(0, 0.07, -drone._arm * 0.8))
	_zoom_now = lerpf(_zoom_now, zoom, clampf(dt * 12.0, 0, 1))
	if strike or _zoom_now < 12.0:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.near = 0.06
		cam.fov = clampf((84.0 if strike else 58.0) / (1.0 if strike else _zoom_now), 2.0, 116.0)
	else:
		# сильное увеличение: угол меньше градуса, обычная камера так не умеет
		cam.set_frustum(2.0 * 1.0 * tan(deg_to_rad(29.0)) / _zoom_now, Vector2.ZERO, 1.0, 2400.0)
	_spot(dt)

var _zoom_now := 1.0
var _spot_t := 0.0
## Куда смотрит зум: люди и техника там живут и видны, хотя до них километр.
func _spot(dt: float) -> void:
	_spot_t -= dt
	if _spot_t > 0.0:
		return
	_spot_t = 0.25
	_aim_at = Vector3.INF
	if _spec["kind"] == "recon" and _zoom_now > 2.5:
		var a := cam.global_position
		var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a - cam.global_basis.z * 2200.0, 1))
		if not r.is_empty():
			_aim_at = r["position"]
	for n in _far_seen.keys():
		if not is_instance_valid(n) or _aim_at == Vector3.INF or n.global_position.distance_to(_aim_at) > 150.0:
			if is_instance_valid(n):
				for m in n.find_children("*", "GeometryInstance3D", true, false):
					m.visibility_range_end = _far_seen[n]
			_far_seen.erase(n)
	if _aim_at == Vector3.INF:
		return
	for l in [persons, vehicles]:
		for n: Node3D in l:
			if not _far_seen.has(n) and n.global_position.distance_to(_aim_at) < 120.0:
				_far_seen[n] = 180.0 if n is Person else 520.0
				for m in n.find_children("*", "GeometryInstance3D", true, false):
					m.visibility_range_end = 0.0

func _hud_update() -> void:
	var p := drone.global_position
	var to := world.home - p
	var yaw := drone.global_transform.basis.get_euler().y
	osd.noise = loss
	osd.d = {"ch": 1, "mw": 100 if loss < 0.2 else 400 if loss < 0.5 else 800, "rssi": int(-42 - loss * 68), "rate": 7, "lq": int(clampf(99.0 * (1.0 - loss * loss), 0, 99)),
		"cell": drone.cell_volts(), "bat": drone.battery_left(), "amps": drone.amps, "sats": 19 - int(jam * 15.0) if jam > 0.0 else 19,
		"mode": "EASY" if drone.assist and _spec["kind"] == "strike" else "AIR" if drone.acro and _spec["kind"] == "strike" else "ANGL" if _spec["kind"] == "strike" else "POS", "time": drone.flight_time, "name": _spec["osd"],
		"speed": drone.linear_velocity.length() * 3.6, "alt": p.y - world.home.y, "home": Vector2(to.x, to.z).length(),
		"home_dir": atan2(to.x, -to.z) + yaw,
		"extra": ("%.1fX" if zoom < 10.0 else "%.0fX") % zoom if _spec["kind"] == "recon" else "DROP%d" % bombs if _spec["kind"] == "bomber" else ""}
	var w := ""
	if _dead_cam: w = "NO SIGNAL"
	elif not drone.armed: w = "DISARMED"
	elif not drone.link_ok: w = "RX LOSS"
	elif drone.cell_volts() < 3.3: w = "LAND NOW"
	elif maxf(absf(p.x), absf(p.z)) > 900.0 and Vector2(to.x, to.z).length() > 260.0: w = "TURN BACK"
	elif jam > 0.25: w = "JAMMING"
	elif loss > 0.6: w = "LINK LOW"
	elif drone.cell_volts() < 3.5: w = "LOW BATTERY"
	osd.warn = w
	osd.mark = Vector2.INF
	if ops and (ops.active() or assault.active) and not _dead_cam:
		var tp := ops.target if ops.active() else assault.place + Vector3(0, 14, 0)
		osd.mark_txt = "%dm" % int(tp.distance_to(p))
		var vs := osd.size
		if not cam.is_position_behind(tp):
			osd.mark = cam.unproject_position(tp)
		else:
			var lp := cam.global_transform.affine_inverse() * tp
			osd.mark = Vector2(vs.x * (0.86 if lp.x > 0.0 else 0.14), vs.y * 0.5)
		osd.mark = osd.mark.clamp(Vector2(vs.x * 0.14, vs.y * 0.24), Vector2(vs.x * 0.86, vs.y * 0.66))
	_goal.text = tr("Поражено: %d   Меток: %d\nБортов: %d") % [kills, marks, drones_left] + ("\n" + tr("Операций: %d") % ops.done if ops and ops.done > 0 else "")
	_task.text = (ops.line() if ops.active() else assault.line()) if ops and tutor == null else ""
	_task.visible = _task.text != ""

func _finish(t: String, win: bool) -> void:
	if ended:
		return
	ended = true
	if win:
		score += 250
		Game.wins += 1
	Game.sorties += 1
	Game.xp = maxi(Game.xp + score, 0)
	Game.last_result = {"title": t, "win": win, "kills": kills, "marks": marks, "score": score}
	Game.save()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

# ---------- автотест для сборки ----------
func _snap(n: String) -> void:
	var t0 := Time.get_ticks_msec()
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % n)
	printerr("SHOT ", n, " cpu ", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), " phys ", snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1),  " ms ", Time.get_ticks_msec() - t0, " fps ", Engine.get_frames_per_second(), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

func _look(p: Vector3, at: Vector3) -> void:
	cam.global_position = p
	cam.look_at(at)
	cam.fov = 62

## Снимок всей местности сверху: отсюда берутся фото карт.
func _photo(n: String) -> void:
	for q in world.find_children("*", "GeometryInstance3D", true, false):
		var g := q as GeometryInstance3D
		if g.visibility_range_begin > 0.0:
			g.visible = false
		g.visibility_range_end = 0.0
		if g is MultiMeshInstance3D and g.multimesh.mesh and g.multimesh.mesh.get_surface_count() > 0 and g.multimesh.mesh.surface_get_material(0) is ShaderMaterial:
			g.visible = false
	var sv := SubViewport.new()
	sv.size = Vector2i(2048, 2048)
	sv.world_3d = get_viewport().world_3d
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sv)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	c.size = World.SIZE
	c.near = 1.0
	c.far = 1600.0
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.82, 0.92)
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	c.environment = e
	sv.add_child(c)
	c.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 900, 0))
	c.make_current()
	_layers[0].visible = false
	cam.global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1900, 0))
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var im := sv.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg("user://shots/%s.jpg" % n, 0.88)
	printerr("PHYS photo ", n, " ", im.get_size())
	get_tree().quit()

func _key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)

## Проверки новинок 1.1.
func _test_new() -> void:
	# окна: сквозь выбитое летим, сквозь стену нет
	var kh: Khrush = world.khr[0]
	for q in world.khr:
		if q._dmg < 0.3:
			kh = q
			break
	drone.global_position = kh.global_position + Vector3(0, 8, 0)
	drone.freeze = true
	kh.shell.detail(true)
	for q in 4:
		await get_tree().physics_frame
	var open := 0
	var shut := 0
	for f in kh._floors:
		for b in kh._bays:
			var lp := Vector3((b - kh._bays * 0.5 + 0.5) * Khrush.BAY, f * Khrush.FL + 1.6, 9.0)
			var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(kh.global_transform * lp, kh.global_transform * (lp - Vector3(0, 0, 7.0)), 1))
			open += int(r.is_empty())
			shut += int(not r.is_empty())
	printerr("PHYS windows open ", open, " shut ", shut, " boxes ", kh.boxes.size(), " shells ", world.shells.size())
	var bx := kh.global_transform
	_look(bx * Vector3(0, 4.6, 3.6), bx * Vector3(8, 4.2, 1.4))
	cam.fov = 84
	await _snap("clear_inside")
	var sp: Person = null
	for p in persons:
		if p.role == "soldier" and p.state != Person.DEAD and p.squad == null:
			sp = p
			break
	sp._shelter = kh.position
	sp._enter()
	sp._peek(true)
	printerr("PHYS hidden inside ", sp._inside, " visible ", sp.visible, " in hit ", sp.is_in_group("hit"), " height ", snappedf(sp.global_position.y - kh.global_position.y, 0.1))
	var lq := bx.affine_inverse() * sp.global_position
	_look(bx * (lq + Vector3(0.6, 1.5, 3.2 * signf(lq.z))), sp.global_position + Vector3(0, 0.9, 0))
	cam.fov = 84
	await _snap("clear_hidden")
	for q in world.shells:
		if not q.get_parent() is Khrush:
			_look(q.global_transform * Vector3(2.6, 2.1, 2.2), q.global_transform * Vector3(-3.0, 1.3, -1.6))
			break
	cam.fov = 84
	await _snap("clear_khata_in")
	# листва
	var cr: Array = world.crowns.values()[40][0]
	printerr("PHYS foliage core ", snappedf(world.foliage(cr[0]), 0.01), " out ", world.foliage(cr[0] + Vector3(0, 60, 0)), " size ", cr[1])
	sticks.set_process(false)
	_spawn_drone()
	drone.armed = true
	drone.assist = true
	drone.global_position = cr[0] + Vector3(cr[1].x * 0.5, 0, 0)
	sticks.out = Vector4(0, 0, 0, 0.5)
	await get_tree().create_timer(2.6).timeout
	printerr("PHYS leaf ", snappedf(drone.leaf, 0.01), " stuck ", drone.stuck, " alive ", drone.alive)
	sticks.out = Vector4(0, 0, 0, 1.0)
	await get_tree().create_timer(2.6).timeout
	printerr("PHYS leaf freed ", not drone.stuck, " alive ", drone.alive)
	# вскользь и в лоб о стену
	for a in [[Vector3(0.0, 0, -1.0), 12.0, "front"], [Vector3(0.985, 0, -0.17), 12.0, "graze"], [Vector3(0, 0, -1.0), 2.0, "soft"], [Vector3(0, 0, -1.0), 6.0, "mid"]]:
		_spawn_drone()
		drone.armed = true
		var wl := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(80, 80, 1)
		cs.shape = bs
		wl.add_child(cs)
		add_child(wl)
		wl.global_position = Vector3(0, 400, 0)
		drone.global_transform = Transform3D(Basis.IDENTITY, Vector3(-10, 400, 1.0))
		drone.linear_velocity = a[0] * a[1]
		drone._hold_alt = 400.0
		sticks.out = Vector4(0, 0.9 if a[2] != "graze" else 0.1, 0, 0.5)
		for q in 120:
			await get_tree().physics_frame
			if drone._shake_t > 0.0 or not drone.alive:
				break
		var lost := 0
		for k in drone.parts:
			lost += int(not drone.parts[k])
		printerr("PHYS wall ", a[2], " alive ", drone.alive, " lost ", lost, " shake ", snappedf(drone._shake_t, 0.01))
		wl.queue_free()
	# помощь бойца
	_spawn_drone()
	var al: Person = null
	for p in persons:
		if p.role == "ally" and p.squad == null and p.state != Person.DEAD and p.global_position.distance_to(world.home) > 40.0:
			al = p
			break
	if al:
		al.kit = {"bat": 1, "parts": 1}
		drone.global_position = al.global_position + Vector3(7, 0.3, 0)
		drone.used_mah = 2000.0
		drone.parts["prop"] = false
		drone.freeze = true
		for q in 200:
			al.tick(0.1, 10.0)
			_resupply(0.1)
			if drone.battery_left() > 0.99:
				break
		printerr("PHYS resupply battery ", snappedf(drone.battery_left(), 0.01), " prop ", drone.parts["prop"], " kit ", al.kit)
	else:
		printerr("PHYS resupply no ally")
	# посадка экипажа
	_seats.clear()
	var got := 0
	var bv: Vehicle = null
	for v in vehicles:
		if v.enemy and not v.dead and v.path.is_empty() and not v.info.has("rider") and float(v.info["speed"]) > 0.0 and not v.has_meta("used"):
			got = call_crew(v)
			if got >= 2:
				bv = v
				break
	if bv:
		_board_t = 999.0
		for q in 400:
			for p in persons.duplicate():
				if is_instance_valid(p) and p.boarding == bv:
					p.tick(0.1, 200.0)
			_boarding(0.1)
			if bv.path.size() > 0:
				break
		var b0 := bv.global_position
		for q in 60:
			if is_instance_valid(bv):
				bv.tick(0.1, 60.0)
		printerr("PHYS board called ", got, " crew ", bv.crew, " path ", bv.path.size(), " drove ", snappedf(b0.distance_to(bv.global_position), 0.1))
	for v in vehicles:
		if v.info.has("rider") and not v.dead and v.path.size() > 1:
			v._jump_off()
			printerr("PHYS bike jumped ", v.jumped, " rider ", is_instance_valid(v._rider))
			break
	var turned := 0
	for v in vehicles:
		if v.route >= 0 and not v.dead:
			turned += 1
	var g_: Person = null
	for p in persons:
		if p.model == "old_f" and p.state in [Person.IDLE, Person.WALK] and p._seek_house():
			g_ = p
			break
	if g_:
		var t_ := 0
		while t_ < 600 and g_.state != Person.HIDE:
			g_.tick(0.1, 60.0)
			t_ += 1
		printerr("PHYS granny hides ", g_.state == Person.HIDE, " after ", t_ * 0.1, " s, inside ", g_._inside)
	var lf: Person = null
	for p in persons:
		if p.role == "soldier" and p.state in [Person.IDLE, Person.WALK] and p.squad == null:
			lf = p
			break
	drone.global_position = lf.global_position + Vector3(0, 40, 0)
	lf.position = world.home + Vector3(6, 0, -6)
	lf.position.y = world.h(lf.position.x, lf.position.z)
	_layers[0].visible = false
	drone.global_position = lf.global_position + Vector3(0, 40, 0)
	lf.near = true
	lf.visible = true
	var acts := {}
	for q in 60:
		lf._leisure()
		acts[lf._act] = int(acts.get(lf._act, 0)) + 1
	if not is_instance_valid(lf._helm):
		lf._wear_helmet(lf.get_child(1))
	printerr("PHYS acts ", acts, " helm ", is_instance_valid(lf._helm), " clips ", lf._anim.get_animation_list())
	for q in 80:
		lf._leisure()
		if lf._act == "drink":
			break
	lf.state = Person.IDLE
	lf._anim.active = true
	lf._move(0.1)
	_look(lf.global_position - lf.global_basis.z * 2.0 + Vector3(0.8, 1.5, 0), lf.global_position + Vector3(0, 1.1, 0))
	for q in 20:
		await get_tree().process_frame
	await _snap("clear_drink")
	lf.blast(lf.global_position + Vector3(2, 0, 0), 0.9)
	printerr("PHYS blast act '", lf._act, "' helm ", is_instance_valid(lf._helm), " flying ", _fly, " stun ", lf._stun > 0.0)
	for q in 4:
		await get_tree().process_frame
	await _snap("clear_blast")
	printerr("PHYS routes ", world.routes.size(), " junctions ", world.junc.size(), " cars on routes ", turned)
	drone.armed = true
	drone.global_position = world.on(world.city.x, world.city.y, 45.0)
	brain.think()
	printerr("PHYS brain groups ", brain._groups.size(), " applied ", brain.applied)
	var orders := {}
	for g in brain._groups:
		orders[g] = Brain.ACTS[brain._groups[g][0]][1]
	brain._done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"orders": orders, "say": "Проверка"}).to_utf8_buffer())
	printerr("PHYS brain online ", brain.online, " answered ", brain.answered, " applied ", brain.applied)
	brain._done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"orders": {"g0": "wrong", "zz": "hide"}}).to_utf8_buffer())
	brain._done(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	printerr("PHYS brain offline ", not brain.online, " applied ", brain.applied)
	for q in 2:
		_key(KEY_M, true)
		await get_tree().process_frame
		await get_tree().process_frame
		_key(KEY_M, false)
		printerr("PHYS key map open ", map_open())
		if map_open():
			_hud_update()
			await _snap("clear_map")
	sticks.set_process(true)
	_key(KEY_D, true)
	_key(KEY_UP, true)
	await get_tree().create_timer(0.8).timeout
	printerr("PHYS keys ", sticks.out)
	_key(KEY_D, false)
	_key(KEY_UP, false)
	await get_tree().create_timer(0.5).timeout
	printerr("PHYS keys released ", sticks.out)
	sticks.set_process(false)
	_hud.visible = false
	_spawn_drone()

## Три пальца сразу: бег, огонь, обзор.
func _test_touch() -> void:
	me.armed = true
	var ev := func(i: int, p: Vector2, d: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.index = i
		e.position = p
		e.pressed = d
		me._unhandled_input(e)
	var s := me._ui.size
	ev.call(0, Vector2(150, s.y - 150), true)
	ev.call(1, Vector2(s.x * 0.6, s.y * 0.4), true)
	var b: IconBtn = me._b["fire"]
	b.visible = true
	ev.call(2, b.global_position + b.size * 0.5, true)
	var y0 := me.yaw
	var d := InputEventScreenDrag.new()
	d.index = 1
	d.relative = Vector2(60, 0)
	me._unhandled_input(d)
	printerr("PHYS touch move ", me._mv == 0, " look ", me._lk == 1, " fire ", me.firing, " turned ", absf(me.yaw - y0) > 0.05)
	for i in 3:
		ev.call(i, b.global_position, false)
	printerr("PHYS touch off ", me._mv, " ", me._lk, " ", me.firing)
	# кнопки не налезают друг на друга
	var bad := 0
	var l: Array = me._b.values()
	for i in l.size():
		for j in range(i + 1, l.size()):
			bad += int(Rect2(l[i].global_position, l[i].size).intersects(Rect2(l[j].global_position, l[j].size)))
	printerr("PHYS overlap ", bad)
	me.armed = false

func _test_12() -> void:
	printerr("PHYS parse2 ", Comms.parse("заходим с тыла", true), Comms.parse("разворачиваемся, идите за мной", true), Comms.parse("иди за мной", true), Comms.parse("медик", true), " clean '", Comms.clean("Принял 收到"), "' '", Comms.clean("Принял, идём"), "'")
	printerr("PHYS parse ", Comms.parse("Гнездо, запрашиваю борт на оптоволокне", false), Comms.parse("заходим в дом", true), Comms.parse("где РЭБ?", false), Comms.parse("привет", true), Comms.parse("прикрой меня", true))
	var wv := AudioStreamWAV.new()
	wv.format = AudioStreamWAV.FORMAT_16_BITS
	wv.stereo = true
	wv.mix_rate = 48000
	var pcm := PackedByteArray()
	pcm.resize(48000 * 4)
	wv.data = pcm
	var pk := Comms.pack(wv)
	printerr("PHYS wav ", pk.size(), " ", pk.slice(0, 4).get_string_from_ascii(), " ", pk.decode_u32(24), " ", pk.slice(36, 40).get_string_from_ascii())
	# зум разведчика
	_want = "recon"
	_swap_kind()
	_spawn_drone()
	drone.freeze = true
	drone.global_position = world.on(world.city.x, world.city.y, 60.0) + Vector3(500, 60, 300)
	var to := world.on(world.city.x, world.city.y, 8.0) - drone.global_position
	drone.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
	cam_tilt = rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	_hud.visible = true
	osd.visible = true
	_layers[0].visible = true
	for z in [0.5, 1.0, 20.0, 200.0]:
		zbar.set_z(z)
		for q in 4:
			_camera(1.0)
		_spot_t = 0.0
		_spot(0.1)
		_tick_all(0.1)
		_hud_update()
		var ok := cam.get_camera_projection()
		printerr("PHYS zoom ", z, " fov ", snappedf(ok.get_fov(), 0.001), " seen far ", _far_seen.size(), " aim ", _aim_at != Vector3.INF)
		await _snap("clear_zoom%d" % int(z * 10))
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.near = 0.06
	zoom = 1.0
	_zoom_now = 1.0
	_spot_t = 0.0
	_spot(0.1)
	for k in ["bomber", "fiber", "fpv7"]:
		_want = k
		_swap_kind()
		printerr("PHYS kind ", k, " ", _spec["kind"], " ui ", _kind_ui.size())
	_spawn_drone()
	await _snap("clear_hud")
	comms.toggle()
	comms._line("Ты: где РЭБ?")
	await _snap("clear_comms")
	printerr("PHYS comms open ", comms.open)
	comms.toggle()
	assault._used.clear()
	if assault.active:
		assault._end(false)
	be_trooper()
	set_process(true)
	for q in 30:
		await get_tree().physics_frame
	printerr("PHYS base state ", mission.state, " squad ", mission.squad.size(), " truck ", int(mission.truck.global_position.distance_to(world.home)))
	await _snap("clear_base1")
	_test_touch()
	me.place(mission._gear + Vector3(0, 0, 1.2))
	me.face(mission._gear + Vector3(0, 0, -1.2))
	await _snap("clear_gear")
	printerr("PHYS can gear ", mission.can_use())
	mission.use()
	for q in 60:
		if mission.state == "board":
			break
		await get_tree().create_timer(0.25).timeout
	printerr("PHYS geared ", me.armed, " state ", mission.state)
	var mate0: Person = mission.squad[0] if not mission.squad.is_empty() else null
	if mate0 != null and is_instance_valid(mate0):
		mate0.boarding = null
		mate0.state = Person.IDLE
		me.place(mate0.global_position + Vector3(0, 0, 2.0))
		me.face(mate0.global_position)
		for q in 12:
			await get_tree().physics_frame
		comms.say("иди за мной")
		printerr("PHYS mate ", comms._mode, " follow ", mate0.follow, " bubble ", mate0._bubble.text if is_instance_valid(mate0._bubble) else "")
		await _snap("clear_talk")
		comms.say("отряд, заходим с тыла")
		printerr("PHYS squad talk ", comms._mode)
		mate0.follow = false
		mate0.boarding = mission.truck
	me.gopro = true
	for q in 20:
		await get_tree().physics_frame
	await _snap("clear_gopro")
	me.gopro = false
	var tk := mission.truck
	me.place(tk.global_position + tk.global_transform.basis.z * (tk._size.z * 0.5 + 1.4))
	me.face(tk.global_position)
	for q in 20:
		await get_tree().physics_frame
	await _snap("clear_truck")
	printerr("PHYS can board ", mission.can_use())
	mission.use()
	printerr("PHYS ride ", mission.state, " path ", tk.path.size(), " to ", int(tk.global_position.distance_to(mission.place)))
	mission._ambush = 0.12
	var moved := tk.global_position
	for q in 14:
		await get_tree().create_timer(0.5).timeout
	await _snap("clear_ride")
	printerr("PHYS truck moved ", int(moved.distance_to(tk.global_position)), " v ", snappedf(tk._v, 0.1), " seat ", me.seat != null)
	if not is_instance_valid(mission.hunter):
		mission.hunter = Mission.Hunter.new()
		mission.hunter.setup(self, tk, mission)
		add_child(mission.hunter)
	for q in 3:
		mission.hunter.hurt(1.0)
		if mission.hunter == null:
			break
	printerr("PHYS hunter down ", mission.hunter == null, " still ", mission.state)
	var q_ := 0
	while mission.state == "ride" and q_ < 9000:
		q_ += 1
		tk.tick(0.1, 20.0)
		mission._drive(0.1)
	printerr("PHYS arrived ", mission.state, " after ", int(q_ * 0.1), " s, from house ", int(tk.global_position.distance_to(mission.place)), " assault ", assault.active, " own ", assault.own.size())
	for q in 20:
		await get_tree().physics_frame
	await _snap("clear_trooper")
	me.aim = true
	for q in 40:
		await get_tree().physics_frame
	await _snap("clear_trooper_aim")
	me.aim = false
	# ранение, падение, медик
	me.hurt(500.0)
	for q in 50:
		await get_tree().physics_frame
	await _snap("clear_down")
	printerr("PHYS down ", me.is_down(), " gun on ground ", is_instance_valid(me._drop))
	mission._med_t = 0.0
	mission._medics(0.1)
	var md: Person = null
	for p in persons:
		if p.patient == me:
			md = p
	for q in 400:
		if md != null and is_instance_valid(md):
			md.tick(0.1, 10.0)
		if me.alive:
			break
	printerr("PHYS medic came ", md != null, " alive ", me.alive, " hp ", int(me.hp))
	me.hurt(500.0)
	me.medicine()
	for q in 40:
		me._heal = maxf(me._heal - 0.15, 0.01)
		await get_tree().physics_frame
	for q in 10:
		await get_tree().physics_frame
	printerr("PHYS self bandage ", me.alive, " meds ", me.meds)
	me.revive(100.0)
	me._rise = 0.0
	var wn: Person = assault.own[0]
	wn.wound = 0.0
	for q in 12:
		wn.state = Person.IDLE
		wn.die()
		if wn.is_down():
			break
	printerr("PHYS wounded mate ", wn.is_down())
	wn.revive()
	printerr("PHYS mate up ", wn.state != Person.DEAD)
	set_process(false)
	var kh: Khrush = null
	for q in world.khr:
		if q._dmg < 0.3 and q._floors >= 4:
			kh = q
			break
	kh.shell.detail(true)
	var cx := (2 - kh._bays * 0.5 + 0.5) * Khrush.BAY
	me.global_position = kh.global_transform * Vector3(cx - 0.0, 0.9, -9.0)
	me.velocity = Vector3.ZERO
	var fw := kh.global_basis.z
	me.yaw = atan2(-fw.x, -fw.z)
	me.mv = Vector2(0, -0.8)
	for q in 200:
		kh.shell.detail(true)
		await get_tree().physics_frame
		if (kh.global_transform.affine_inverse() * me.global_position).z > -3.0:
			break
	var lp := kh.global_transform.affine_inverse() * me.global_position
	printerr("PHYS entry z ", snappedf(lp.z, 0.1), " y ", snappedf(lp.y, 0.1), " inside ", me.inside(kh))
	await _snap("clear_trooper_in")
	me.global_position = kh.global_transform * Vector3(cx - 0.8, 0.45, -0.35)
	me.velocity = Vector3.ZERO
	me.yaw = atan2(fw.x, fw.z)
	await _snap("clear_stairs")
	for q in 260:
		await get_tree().physics_frame
		if me.global_position.y - kh.global_position.y > 2.8:
			break
	lp = kh.global_transform.affine_inverse() * me.global_position
	printerr("PHYS stairs y ", snappedf(lp.y, 0.01), " z ", snappedf(lp.z, 0.1))
	me.mv = Vector2.ZERO
	# стрельба
	if not assault.active:
		assault.begin()
	me.place(assault._from)
	var tg: Person = assault.foe[0]
	tg.global_position = me.global_position + Vector3(0, 0, -12)
	tg.global_position.y = world.h(tg.global_position.x, tg.global_position.z)
	for q in 10:
		await get_tree().physics_frame
	for q in 160:
		var dv := tg.global_position + Vector3(0, 1.1, 0) - me.eye()
		me.yaw = atan2(-dv.x, -dv.z)
		me.pitch = atan2(dv.y, Vector2(dv.x, dv.z).length())
		me.firing = true
		await get_tree().physics_frame
		if tg.state == Person.DEAD:
			break
	me.firing = false
	printerr("PHYS shot foe dead ", tg.state == Person.DEAD, " ammo ", me.ammo, " kills ", me.kills)
	var sh: Person = null
	for p in assault.foe:
		if is_instance_valid(p) and p.state != Person.DEAD:
			sh = p
	me.place(world.home + Vector3(0, 0, 14))
	for q in 8:
		await get_tree().physics_frame
	sh.squad = assault
	sh.breach = false
	sh._way.clear()
	sh.global_position = me.global_position + Vector3(9, 0, 4)
	sh.position.y = world.h(sh.position.x, sh.position.z)
	sh.rotation.y = atan2(-(me.global_position - sh.global_position).x, -(me.global_position - sh.global_position).z)
	var hp0 := me.hp
	var shot_n := 0
	for q in 400:
		shot_n += int(sh.state == Person.SHOOT and sh._at_me)
		sh.state = Person.IDLE if sh.state == Person.HIDE else sh.state
		sh.tick(0.1, 14.0)
		if me.hp < hp0:
			break
	printerr("PHYS foe aimed ticks ", shot_n)
	printerr("PHYS foe state ", sh.state, " at me ", sh._at_me, " seen ", sh.seen, " los ", sh.los(me.eye()))
	printerr("PHYS foe shoots me ", me.hp < hp0, " hp ", int(me.hp))
	for a in ["push", "flank", "storm", "follow", "grenade"]:
		radio_act(a, "")
	printerr("PHYS order ", me.order_txt)
	local_order()
	brain.think()
	var fires := {}
	for p in assault.own + assault.foe:
		if is_instance_valid(p):
			fires[p.fire] = int(fires.get(p.fire, 0)) + 1
	printerr("PHYS fire modes ", fires, " groups ", brain._groups.size())
	brain._done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"orders": {"g%d" % (brain._groups.size() - 1): "storm/hold"}}).to_utf8_buffer())
	var br := 0
	for p in assault.foe:
		br += int(is_instance_valid(p) and p.breach and p.fire == "hold")
	printerr("PHYS nn storm ", br)
	await throw_nade(me.eye(), Vector3(0, 5, -14), true)
	var mt := me
	me = null
	for game in 5:
		assault._end(false)
		assault.begin()
		var q := 0
		while q < 2400 and assault.active:
			q += 1
			for pl in [assault.own, assault.foe]:
				for pp: Person in pl.duplicate():
					if is_instance_valid(pp):
						pp.tick(0.1, 60.0)
			if q % 50 == 0:
				brain.think()
			assault.step(0.1)
		printerr("PHYS battle ", game, " t ", int(q * 0.1), " wins ", assault.wins, " hold ", snappedf(assault.hold, 0.01), " own ", assault._live(assault.own) + assault.own_left, " foe ", assault._live(assault.foe) + assault.foe_left)
	me = mt
	if not assault.active:
		assault.begin()
	me.hurt(500.0)
	me.bleed = 0.01
	for q in 5:
		await get_tree().physics_frame
	printerr("PHYS evac ", mission.state, " lives ", me.lives, " alive ", me.alive)
	mission.queue_free()
	mission = null
	me.queue_free()
	me = null
	_layers[0].visible = true
	for c in _hud.get_children():
		c.visible = true
	_radio.visible = false
	drone.collision_layer = 2
	cam.make_current()
	_hud.visible = false
	osd.visible = false
	_spawn_drone()

## Долгая игра бота: настоящий цикл, случайные команды, все борта. Ищет ошибки и утечки.
func _soak() -> void:
	set_process(true)
	sticks.set_process(false)
	var rg := RandomNumberGenerator.new()
	rg.seed = 11
	var n0 := 0
	var storm: bool = Game.autotest.begins_with("soak_storm")
	get_viewport().scaling_3d_scale = 0.25
	if storm:
		be_trooper()
	var t0 := Time.get_ticks_msec()
	var step := 0
	var did := {}
	while Time.get_ticks_msec() - t0 < 330000 and not ended:
		step += 1
		await get_tree().create_timer(0.35).timeout
		if step == 40:
			n0 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if storm and mission.state in ["gear", "board", "back"]:
			me.alive = true
			me.hp = 100.0
			if mission.state == "gear":
				me.place(mission._gear + Vector3(0, 0, 1.2))
			else:
				me.place(mission.truck.global_position + mission.truck.global_transform.basis.z * (mission.truck._size.z * 0.5 + 1.2))
			mission.use()
		elif storm:
			me.mv = Vector2(rg.randf_range(-1, 1), rg.randf_range(-1, 0.3))
			me.look(Vector2(rg.randf_range(-0.6, 0.6), rg.randf_range(-0.2, 0.2)))
			me.firing = rg.randf() < 0.4
			me.lives = 5
			if rg.randf() < 0.2:
				var a: String = ["aim", "reload", "nade", "crouch", "map", "radio", "cam", "med"][rg.randi() % 8]
				did[a] = int(did.get(a, 0)) + 1
				me.act(a, true)
			if rg.randf() < 0.1:
				comms.say(["отряд, с тыла", "разворачиваемся", "медик", "вперёд", "за мной", "в дом", "гранату", "нужна поддержка", "отходим", "где враг", "как дела"][rg.randi() % 11])
		else:
			drones_left = maxi(drones_left, 6)
			sticks.out = Vector4(rg.randf_range(-0.6, 0.6), rg.randf_range(0.0, 1.0), rg.randf_range(-0.5, 0.5), rg.randf_range(0.4, 0.7))
			if not drone.alive and not off and not _busy_g:
				goggles_off()
			elif off and not drone.alive and not ready_drone:
				request_drone(Game.DRONES.keys()[rg.randi() % Game.DRONES.size()])
			elif off and ready_drone and not _desk._busy:
				_desk.put_on(goggles_on)
			elif not off and drone.alive and not drone.armed:
				drone.takeoff()
				_take.visible = false
			if rg.randf() < 0.12:
				var a: String = ["map", "radio", "mode", "act", "zoom", "goggles"][rg.randi() % 6]
				did[a] = int(did.get(a, 0)) + 1
				_do(a)
			if off and drone.alive and not _desk._busy and rg.randf() < 0.1:
				_desk.put_on(goggles_on)
			if rg.randf() < 0.05:
				comms.say(["где РЭБ", "дай цель", "арта", "где штурм", "запрашиваю борт нить", "вперёд"][rg.randi() % 6])
		if rg.randf() < 0.06:
			for p in persons:
				if p.role == "soldier" and p.state != Person.DEAD:
					_explode(p.global_position, 0.8, null, Vector3.DOWN)
					break
		if step % 120 == 0:
			printerr("PHYS soak ", (Time.get_ticks_msec() - t0) / 1000, "s nodes ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " orphans ", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), " mem ", int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0), " ppl ", persons.size(), " veh ", vehicles.size(), " kills ", kills, " wins ", assault.wins, " off ", off, " kind ", _spec_id, " ", mission.state if mission != null else "")
	printerr("PHYS soak done steps ", step, " ended ", ended, " nodes ", n0, " -> ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " did ", did)
	get_tree().quit()

func _autotest() -> void:
	set_process(false)
	if Game.autotest.begins_with("soak"):
		await _soak()
		return
	if Game.autotest.begins_with("map_"):
		await _photo(Game.autotest)
		return
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	_hud_update()
	await get_tree().create_timer(0.5).timeout
	_camera(1.0)
	var id := Game.autotest
	var ticker := func() -> void:
		if is_instance_valid(drone):
			_tick_all(get_process_delta_time())
	get_tree().process_frame.connect(ticker)
	if id == "clear":
		for rr: Vehicle in get_tree().get_nodes_in_group("vehicle"):
			rr.set_meta("k", rr.kind)
	await _snap(id + "_home")
	_hud.visible = false
	osd.visible = false
	post.set_shader_parameter("recon", 1.0)
	if id == "clear":
		var us := 0
		for q in 60:
			var t1 := Time.get_ticks_usec()
			_tick_all(0.022)
			us += Time.get_ticks_usec() - t1
		printerr("PHYS bots ", vehicles.size(), " veh ", persons.size(), " ppl, ms per frame ", us / 60000.0, " bodies ", Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), " nodes ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var c3 := func(p: Vector2, y: float) -> Vector3: return world.on(p.x, p.y, y)
	_look(world.bases[0] + Vector3(-48, 20, 56), world.bases[0])
	await _snap(id + "_base")
	_look(c3.call(world.center + Vector2(-60, 70), 28.0), c3.call(world.center, 2.0))
	await _snap(id + "_village")
	var hs: Vector3 = c3.call(world.center + Vector2(18, 30), 6.0)
	for k in world.houses:
		hs = k
		break
	_look(hs + Vector3(12, 4.5, 15), hs + Vector3(0, 2.2, 0))
	await _snap(id + "_house")
	_look(c3.call(world.city + Vector2(-75, 85), 30.0), c3.call(world.city, 6.0))
	await _snap(id + "_city")
	if id == "clear":
		for t in ["soldier", "ally"]:
			var s := get_tree().get_nodes_in_group(t)[0] as Person
			_look(s.global_position - s.global_basis.z * 1.9 + Vector3(0.9, 1.6, 0), s.global_position + Vector3(0, 1.25, 0))
			await _snap(id + "_" + t)
		for k in ["t80", "pitbike", "moto", "atv", "pickup", "btr80", "rab"]:
			for v: Vehicle in get_tree().get_nodes_in_group("vehicle"):
				if v.kind == k:
					v.path = PackedVector2Array()
					_look(v.global_position + v.global_basis * (Vector3(1.0, 0.55, -1.0) * maxf(v._size.z * 1.0, 2.6)), v.global_position + Vector3(0, v._size.y * 0.45, 0))
					await _snap(id + "_v_" + k)
					break
		await _test_12()
		await _test_new()
		# лёгкий режим: взлёт, вперёд, стоп
		drone.takeoff()
		sticks.set_process(false)
		for step in [["hover", Vector4(0, 0, 0, 0.5), 4.0], ["up", Vector4(0, 0, 0, 1.0), 3.5], ["fwd", Vector4(0, 1, 0, 0.5), 4.0], ["stop", Vector4(0, 0, 0, 0.5), 3.5], ["turn", Vector4(0, 0, 1, 0.7), 2.0]]:
			sticks.out = step[1]
			await get_tree().create_timer(step[2]).timeout
			printerr("PHYS ", step[0], " alt ", drone.global_position.y - world.home.y, " v ", drone.linear_velocity.length(), " up ", drone.global_transform.basis.y.y, " A ", drone.amps, " yaw ", drone.angular_velocity.y, " alive ", drone.alive)
		# настоящие касания двумя пальцами
		_spawn_drone()
		sticks.set_process(true)
		_hud.visible = true
		var vs: Vector2 = get_viewport().get_visible_rect().size
		printerr("PHYS sticks size ", sticks.size, " view ", vs)
		var tap := func(id_: int, p: Vector2, down: bool) -> void:
			var e := InputEventScreenTouch.new()
			e.index = id_
			e.position = get_viewport().get_final_transform() * p
			e.pressed = down
			Input.parse_input_event(e)
		var drag := func(id_: int, p: Vector2) -> void:
			var e := InputEventScreenDrag.new()
			e.index = id_
			e.position = get_viewport().get_final_transform() * p
			Input.parse_input_event(e)
		for m in 3:
			Game.mode = m
			_spawn_drone()
			await get_tree().create_timer(0.4).timeout
			drone.takeoff()
			await get_tree().create_timer(2.6).timeout
			printerr("PHYS takeoff mode ", m, " alt ", drone.global_position.y - world.home.y, " alive ", drone.alive)
			var l: Vector2 = sticks._home(0)
			var r: Vector2 = sticks._home(1)
			tap.call(0, l, true)
			tap.call(1, r, true)
			await get_tree().create_timer(0.1).timeout
			drag.call(0, l + Vector2(20, -70))
			drag.call(1, r + Vector2(0, -40))
			await get_tree().create_timer(0.3).timeout
			printerr("PHYS two fingers ", sticks.out)
			await get_tree().create_timer(0.7).timeout
			printerr("PHYS after ", drone.global_position - world.home, " v ", drone.linear_velocity.length())
			if m == 0:
				await _snap(id + "_sticks")
			tap.call(0, l, false)
			tap.call(1, r, false)
			await get_tree().create_timer(0.3).timeout
			printerr("PHYS released ", sticks.out)
		Game.mode = 0
		sticks.set_process(false)
		_spawn_drone()
		drone.takeoff()
		await get_tree().create_timer(2.5).timeout
		sticks.out = Vector4(0, 0, 0, 0.0)
		for q in 40:
			await get_tree().create_timer(0.2).timeout
			if not drone.alive or not drone.armed:
				break
		printerr("PHYS slam alive ", drone.alive, " left ", drones_left)
		if not drone.alive:
			_spawn_drone()
			drone.takeoff()
		var lead: Vehicle = null
		for v in vehicles:
			if v.convoy.size() > 2 and v.convoy[0] == v and v.crew > 0 and not v.dead:
				lead = v
		var t0 := troops()
		var grp := lead.convoy.duplicate()
		lead.hurt(9.0)
		var stopped := 0
		for v: Vehicle in grp:
			stopped += int(v.halted)
		printerr("PHYS convoy ", grp.size(), " halted ", stopped, " troops ", troops() - t0)
		var n0 := vehicles.size()
		_road_t = 0.0
		_convoys(0.1)
		printerr("PHYS road spawn ", vehicles.size() - n0)
		_look(lead.global_position + Vector3(16, 9, 16), lead.global_position)
		_hud.visible = false
		for q in 25:
			await get_tree().process_frame
		await _snap(id + "_convoy")
		sticks.out = Vector4(0, 0, 0, 0.5)
		if not drone.alive:
			_spawn_drone()
		drone.takeoff()
		await get_tree().create_timer(2.5).timeout
		printerr("PHYS town nodes ", world.nodes.size(), " streets ", world.streets.size(), " people ", persons.size(), " vehicles ", vehicles.size(), " foes ", foes.size())
		var w0: Person = null
		for pp in persons:
			if pp.grid >= 0 and pp.role == "civil":
				w0 = pp
				break
		var wp0 := w0.global_position
		for q in 90:
			w0.tick(0.1, 20.0)
		printerr("PHYS walker moved ", snappedf(w0.global_position.distance_to(wp0), 0.1), " state ", w0.state)
		_hud.visible = false
		_look(world.on(world.city.x, world.city.y, 7.0) + Vector3(world.m2(0.7071, 0.7071).x, 0, world.m2(0.7071, 0.7071).y) * 8.0, world.on(world.city.x, world.city.y, 1.0) - Vector3(world.m2(0.7071, 0.7071).x, 0, world.m2(0.7071, 0.7071).y) * 40.0)
		drone.freeze = true
		drone.global_position = cam.global_position + Vector3(0, 60, 0)
		for q in 40:
			_tick_all(0.1)
			await get_tree().process_frame
		var seen_ := 0
		for pp in persons:
			seen_ += int(pp.visible and pp.global_position.distance_to(cam.global_position) < 170.0)
		printerr("PHYS people near ", seen_)
		await _snap(id + "_citystreet")
		var yd := world.city + world.m2(0.7071, 0.7071) * 72.0 + world.m2(0.7071, 0.7071).orthogonal() * 57.0
		_look(world.on(yd.x + 16.0, yd.y + 14.0, 8.0), world.on(yd.x, yd.y, 1.0))
		await _snap(id + "_yard")
		_look(world.on(world.town.x + 50.0, world.town.y + 34.0, 18.0), world.on(world.town.x, world.town.y, 2.0))
		await _snap(id + "_town")
		# столкновения: лёгкое, сильное, смертельное
		for e in [1.6, 5.5, 14.0]:
			_spawn_drone()
			drone.armed = true
			drone._last_vel = Vector3(0, 0, -e)
			drone.linear_velocity = Vector3.ZERO
			var st := StaticBody3D.new()
			add_child(st)
			drone._on_hit(st)
			var lost := []
			for pn in drone.parts:
				if not drone.parts[pn]:
					lost.append(pn)
			printerr("PHYS bump ", e, " m/s alive ", drone.alive, " lost ", lost)
			st.queue_free()
		printerr("PHYS repair ", drone.repair(), " ", drone.parts)
		_spawn_drone()
		for x in ["jam", "air", "supply", "scout", "column", "patrol"]:
			printerr("PHYS op ", x, " ", ops._try(x), " ", ops.title)
		foes[0].hurt(1.0)
		printerr("PHYS foe down ", foes[0].dead, " kills ", kills)
		drone.takeoff()
		await get_tree().create_timer(2.5).timeout
		printerr("PHYS assault begin ", assault.begin(), " own ", assault.own.size(), " foe ", assault.foe.size(), " | ", assault.line())
		drone.freeze = true
		drone.global_position = assault.place + Vector3(0, 90, 0)
		_look(assault.place + Vector3(38, 20, 38), assault.place)
		for q in 900:
			for pl in [assault.own, assault.foe]:
				for pp: Person in pl:
					pp.tick(0.15, 60.0)
			if assault.active:
				assault.step(0.15)
			if q == 120:
				await _snap(id + "_assault")
		printerr("PHYS assault 135s hold ", snappedf(assault.hold, 0.01), " active ", assault.active, " wins ", assault.wins, " | ", assault.line())
		var hp_: Person = null
		for pp in persons:
			if pp.role == "civil" and pp.state != Person.DEAD and pp.model == "old_f":
				hp_ = pp
				if pp._seek_house():
					break
		for q in 300:
			hp_.tick(0.2, 100.0)
			if hp_.state == Person.HIDE:
				break
		printerr("PHYS granny shelter ", hp_._shelter != Vector3.INF, " hid ", hp_.state == Person.HIDE, " visible ", hp_.visible)
		_look(hp_.global_position, hp_.global_position + Vector3(0, 0, 1))
		Game.xp = 900
		var rk := Game.rank()
		_scold = 0.0
		_civil()
		printerr("PHYS scold ", rk, " -> ", Game.rank(), " ended ", ended)
		for m_ in ["old_f", "old_m"]:
			for pp in persons:
				if pp.model == m_ and pp.state != Person.DEAD and pp.state != Person.HIDE:
					drone.global_position = pp.global_position + Vector3(0, 60, 0)
					pp.visible = true
					_look(pp.global_position - pp.global_basis.z * 2.4 + Vector3(0.7, 1.5, 0), pp.global_position + Vector3(0, 0.95, 0))
					_hud.visible = false
					osd.visible = false
					await _snap(id + "_" + m_)
					break
		_spawn_drone()
		drone.takeoff()
		await get_tree().create_timer(2.5).timeout
		# очки: снять, подождать, надеть, дрон на том же месте
		set_process(true)
		var p0 := drone.global_position
		goggles_off()
		await get_tree().create_timer(4.0).timeout
		printerr("PHYS goggles off ", off, " room cam ", _desk.cam.current, " drift ", drone.global_position.distance_to(p0), " alive ", drone.alive, " | ", status())
		await _snap(id + "_room")
		_desk.put_on(goggles_on)
		await get_tree().create_timer(4.0).timeout
		printerr("PHYS goggles on ", off, " cam ", cam.current, " drift ", drone.global_position.distance_to(p0), " alive ", drone.alive)
		for l in _layers:
			l.visible = true
		await _snap(id + "_back")
		ask_exit(_hud)
		_hud.visible = true
		await _snap(id + "_ask")
		_ask.queue_free()
		# сбили, пока очки сняты
		goggles_off()
		await get_tree().create_timer(3.0).timeout
		drone.die(null)
		await get_tree().create_timer(1.5).timeout
		printerr("PHYS shot while off: ", status(), " ended ", ended)
		request_drone()
		await get_tree().create_timer(1.0).timeout
		printerr("PHYS request: ", status())
		await _snap(id + "_request")
		for q in 60:
			if ready_drone:
				break
			await get_tree().create_timer(0.5).timeout
		printerr("PHYS request done: ", status())
		_desk.put_on(goggles_on)
		await get_tree().create_timer(6.0).timeout
		printerr("PHYS new drone ", drone.alive, " armed ", drone.armed, " off ", off)
		set_process(false)
		drone.takeoff()
		await get_tree().create_timer(2.5).timeout
		# бой: подрыв по врагу, проверка огня ботов
		var foe := _near("kamaz")
		_explode(foe.global_position + Vector3(0, 1, 0), 1.5, foe, Vector3.DOWN)
		printerr("PHYS kill dead=", foe.dead, " kills=", kills, " score=", score)
		var sol := get_tree().get_nodes_in_group("soldier")[0] as Person
		drone.global_position = sol.global_position + Vector3(12, 14, 12)
		drone._hold_alt = drone.global_position.y
		sticks.out = Vector4(0, 0, 0, 0.5)
		for i in 10:
			await get_tree().create_timer(1.0).timeout
			printerr("PHYS fight seen=", sol.seen, " state=", sol.state, " hp=", drone.health, " alive=", drone.alive)
			if not drone.alive:
				break
	get_tree().quit()
