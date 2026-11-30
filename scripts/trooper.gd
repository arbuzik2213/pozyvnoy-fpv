class_name Trooper
extends CharacterBody3D
## Игрок-штурмовик: от первого лица, со своим отрядом. Командир отдаёт приказы по рации.

const MAG := 30
var f: Node
var cam: Camera3D
var alive := true
var hp := 100.0
var lives := 4
var ammo := MAG
var mags := 7
var nades := 3
var supports := 2
var kills := 0
var order_txt := ""
var yaw := 0.0
var pitch := 0.0
var mv := Vector2.ZERO
var firing := false
var aim := false
var crouch := false
var run := false
var _cool := 0.0
var _reload := 0.0
var _regen := 0.0
var _down := 0.0
var _kick := 0.0
var _bob := 0.0
var _flash: OmniLight3D
var _gun: Node3D
var _cap: CollisionShape3D
var _ui: Control
var _id := {"mv": -1, "look": -1}
var _o := Vector2.ZERO
var _info: Label
var _ord: Label
var _dmg := 0.0
var _cmd := 4.0
var _btns := {}
var _was := ""

func start(flight: Node, p: Vector3) -> void:
	f = flight
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.45
	_cap = CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.28
	c.height = 1.75
	_cap.shape = c
	_cap.position.y = 0.9
	add_child(_cap)
	cam = Camera3D.new()
	cam.fov = 74
	cam.near = 0.04
	cam.far = 2200
	add_child(cam)
	cam.make_current()
	_gun = Node3D.new()
	cam.add_child(_gun)
	var m := Mats.scene("ak")
	_gun.add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.75, 0.4)
	_flash.omni_range = 7.0
	_flash.light_energy = 0.0
	_flash.position = Vector3(0.12, -0.08, -1.0)
	cam.add_child(_flash)
	lives = 4 + (3 if Game.brigade == 3 else 0)
	_make_ui()
	if OS.has_feature("pc") and Game.autotest == "":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	tree_exiting.connect(func() -> void: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
	place(p)

func place(p: Vector3) -> void:
	global_position = p + Vector3(0, 0.4, 0)
	velocity = Vector3.ZERO
	var d: Vector3 = f.assault.place - p
	yaw = atan2(-d.x, -d.z)
	pitch = 0.0

func eye() -> Vector3:
	return cam.global_position

# ---------- экран ----------
func _make_ui() -> void:
	var l := CanvasLayer.new()
	l.layer = 3
	add_child(l)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = Ui.theme()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	l.add_child(_ui)
	_info = Ui.label("", 21)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 5)
	_info.position = Vector2(18, 14)
	_ui.add_child(_info)
	_ord = Ui.label("", 19, Color(1.0, 0.86, 0.5))
	_ord.add_theme_color_override("font_outline_color", Color.BLACK)
	_ord.add_theme_constant_override("outline_size", 6)
	_ord.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_ord.offset_left = -320
	_ord.offset_right = 320
	_ord.offset_top = 14
	_ord.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ord.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ord.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_ord)
	_b("fire", "ОГОНЬ", Vector2(-178, -262), Vector2(128, 128))
	_b("aim", "ПРИЦЕЛ", Vector2(-318, -150), Vector2(116, 70))
	_b("reload", "МАГАЗИН", Vector2(-318, -230), Vector2(116, 70))
	_b("nade", "ГРАНАТА", Vector2(-178, -338), Vector2(128, 62))
	_b("crouch", "ПРИСЕСТЬ", Vector2(-178, -116), Vector2(128, 70))
	_b("radio", "РАЦИЯ", Vector2(-178, 70), Vector2(150, 54))
	_b("talk", "ГОВОРИТЬ", Vector2(-178, 130), Vector2(150, 54))
	_b("map", "КАРТА", Vector2(-340, 70), Vector2(150, 54))
	_b("menu", "МЕНЮ", Vector2(-340, 130), Vector2(150, 54))

func _b(id: String, t: String, p: Vector2, s: Vector2) -> void:
	var b := Ui.osd(Ui.button(t, func() -> void: pass))
	b.anchor_left = 1
	b.anchor_right = 1
	b.anchor_top = 1 if p.y < 0 else 0
	b.anchor_bottom = b.anchor_top
	b.offset_left = p.x
	b.offset_right = p.x + s.x
	b.offset_top = p.y
	b.offset_bottom = p.y + s.y
	# огонь ведём пальцем и целимся им же
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE if id == "fire" else Control.MOUSE_FILTER_STOP
	b.button_down.connect(act.bind(id, true))
	b.button_up.connect(act.bind(id, false))
	_ui.add_child(b)
	_btns[id] = b

func act(id: String, down: bool) -> void:
	if id == "talk":
		f.comms.talk(down)
		return
	if id == "fire":
		firing = down
		return
	if not down:
		return
	match id:
		"aim": aim = not aim
		"crouch": crouch = not crouch
		"reload": reload()
		"nade": grenade()
		"radio": f.comms.toggle()
		"map": f.toggle_map()
		"menu": f.ask_exit(_ui)

func _draw_ui() -> void:
	var s := _ui.size
	if not aim:
		var c := s * 0.5
		var r := 7.0 + _kick * 260.0 + velocity.length() * 2.0
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_ui.draw_line(c + d * r, c + d * (r + 11.0), Color(0, 0, 0, 0.7), 4.0)
			_ui.draw_line(c + d * r, c + d * (r + 11.0), Color(0.95, 0.96, 0.9), 2.0)
	else:
		_ui.draw_circle(s * 0.5, 2.6, Color(1.0, 0.25, 0.15))
	if _id["mv"] >= 0:
		_ui.draw_arc(_o, 92, 0, TAU, 48, Color(1, 1, 1, 0.3), 2.0, true)
		_ui.draw_circle(_o + mv * 70.0, 32, Color(1, 1, 1, 0.22))
	else:
		_ui.draw_arc(Vector2(150, s.y - 150), 92, 0, TAU, 48, Color(1, 1, 1, 0.16), 2.0, true)
	if _dmg > 0.0 or hp < 40.0:
		var a := clampf(_dmg * 0.5 + (0.25 if hp < 40.0 else 0.0), 0.0, 0.6)
		for k in 8:
			_ui.draw_rect(Rect2(Vector2.ONE * k * 9.0, s - Vector2.ONE * k * 18.0), Color(0.55, 0.02, 0.0, a * (1.0 - k / 8.0)), false, 10.0)
	if f.assault.active and not cam.is_position_behind(f.assault.place + Vector3(0, 16, 0)):
		var m := cam.unproject_position(f.assault.place + Vector3(0, 16, 0)) * s / get_viewport().get_visible_rect().size
		if m.is_finite() and Rect2(-s, s * 3.0).has_point(m):
			_ui.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -9), m + Vector2(9, 0), m + Vector2(0, 9), m + Vector2(-9, 0)]), Color(1.0, 0.75, 0.2))
		_ui.draw_string(ThemeDB.fallback_font, m + Vector2(13, 6), "%d м" % int(eye().distance_to(f.assault.place)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.9, 0.6))
	if _down > 0.0:
		_ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0, 0, 0.75))

func _unhandled_input(e: InputEvent) -> void:
	if f.comms.open or f.map_open() or is_instance_valid(f._ask):
		return
	if e is InputEventScreenTouch and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		var p: Vector2 = e.position
		if e.pressed:
			if _btns["fire"].get_global_rect().has_point(p) and _id["look"] < 0:
				_id["look"] = e.index
				firing = true
			elif p.x < _ui.size.x * 0.42 and _id["mv"] < 0:
				_id["mv"] = e.index
				_o = p
			elif _id["look"] < 0:
				_id["look"] = e.index
		else:
			if e.index == _id["mv"]:
				_id["mv"] = -1
				mv = Vector2.ZERO
			elif e.index == _id["look"]:
				_id["look"] = -1
				firing = false
	elif e is InputEventScreenDrag:
		if e.index == _id["mv"]:
			mv = ((e.position - _o) / 80.0).limit_length(1.0)
			run = mv.y < -0.92
		elif e.index == _id["look"]:
			look(e.relative * 0.0034 * Game.sens * (0.5 if aim else 1.0))
	elif e is InputEventMouseButton and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if e.button_index == MOUSE_BUTTON_LEFT:
			firing = e.pressed
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			aim = e.pressed
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(e.relative * 0.0024 * Game.sens)

func look(v: Vector2) -> void:
	yaw -= v.x
	pitch = clampf(pitch - v.y, -1.45, 1.45)

# ---------- бой ----------
func reload() -> void:
	if _reload <= 0.0 and mags > 0 and ammo < MAG:
		_reload = 2.2
		mags -= 1
		f.sound.one("click", -4.0, 0.7)

func shoot() -> void:
	if _cool > 0.0 or _reload > 0.0 or not alive:
		return
	if ammo <= 0:
		reload()
		return
	ammo -= 1
	_cool = 0.095
	_flash.light_energy = 3.0
	f.sound.one("shot", -3.0, randf_range(0.95, 1.05))
	var sp := 0.004 if aim else 0.014
	sp += velocity.length() * 0.004 + _kick * 0.35 - (0.004 if crouch else 0.0)
	sp = maxf(sp, 0.001)
	var d := (-cam.global_basis.z + cam.global_basis.x * randfn(0, sp) + cam.global_basis.y * randfn(0, sp)).normalized()
	_kick = minf(_kick + 0.011, 0.07)
	pitch = minf(pitch + 0.0065, 1.45)
	yaw += randf_range(-0.004, 0.004)
	var a := eye()
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + d * 350.0, 1 | 4 | 8))
	var b: Vector3 = r["position"] if not r.is_empty() else a + d * 350.0
	f.fx.tracer(_flash.global_position, b)
	for p: Person in f.persons:
		# свист рядом: враг настораживается
		if p.role == "soldier" and p.state != Person.DEAD and p.global_position.distance_to(b) < 14.0:
			p.alert(1.0)
	if r.is_empty():
		return
	var o: Object = r["collider"]
	if o is Person:
		hit_person(o, b)
	elif o is Vehicle and o.enemy:
		o.hurt(0.012)
	else:
		f.fx.dust(b)

func hit_person(p: Person, at: Vector3) -> void:
	if p.role == "ally":
		f._say("Не стреляй, свои!")
		return
	var was := p.state
	p.hp -= 3 if at.y - p.global_position.y > 1.45 else 2
	if p.role == "civil":
		p.hp = 0
	if p.hp > 0 or was == Person.DEAD:
		return
	p.die()
	if p.role == "civil":
		f._civil()
	else:
		kills += 1
		f.kills += 1
		f.score += 20

func grenade() -> void:
	if nades <= 0 or not alive:
		return
	nades -= 1
	f.throw_nade(eye(), -cam.global_basis.z * 15.0 + Vector3(0, 4.0, 0) + velocity * 0.5, true)

## В игрока стреляют: чем дальше, быстрее и ниже, тем чаще мимо.
func shot_from(p: Vector3, skill: float) -> void:
	if not alive:
		return
	var to := eye() - p
	var d := to.length()
	f.sound.one("shot", clampf(-5.0 - d * 0.12, -30, -5), randf_range(0.9, 1.05))
	var miss := Vector3(randfn(0, 0.6), randfn(0, 0.5), randfn(0, 0.6))
	f.fx.tracer(p, eye() + miss * (1.0 + d * 0.02))
	var c := 0.13 * (0.5 + skill) * clampf(1.1 - d / 110.0, 0.12, 1.0) * (0.6 if crouch else 1.0) * (0.7 if velocity.length() > 3.5 else 1.0)
	if randf() < c:
		hurt(randf_range(9, 17))

func hurt(v: float) -> void:
	if not alive:
		return
	hp -= v
	_regen = 6.0
	_dmg = 1.0
	if hp <= 0.0:
		alive = false
		firing = false
		lives -= 1
		_down = 4.0
		f.sound.one("radio", -8.0)
		f._say("Тебя ранило. Санитары несут в тыл." if lives > 0 else "Тебя вывезли в госпиталь.")

func _revive() -> void:
	if lives <= 0:
		f._finish("Тебя вывезли в госпиталь", f.assault.wins > 0)
		return
	alive = true
	hp = 100.0
	ammo = MAG
	mags = 7
	nades = 3
	place(f.assault._from)

func inside(k: Khrush) -> bool:
	var p := k.global_transform.affine_inverse() * global_position
	return absf(p.x) < k._bays * 1.6 + 0.3 and absf(p.z) < 6.3 and p.y > -1.0 and p.y < k._floors * Khrush.FL

func _physics_process(dt: float) -> void:
	if f == null or f.ended:
		return
	_cool -= dt
	_dmg = maxf(_dmg - dt * 1.4, 0.0)
	_kick = maxf(_kick - dt * 0.13, 0.0)
	_flash.light_energy = maxf(_flash.light_energy - dt * 60.0, 0.0)
	if _down > 0.0:
		_down -= dt
		if _down <= 0.0:
			_revive()
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			ammo = MAG
	_regen -= dt
	if _regen <= 0.0 and alive:
		hp = minf(hp + dt * 9.0, 100.0)
	var busy: bool = f.comms.open or f.map_open()
	var w := mv
	if not busy:
		_devices(dt)
		w = (w + _pad).limit_length(1.0)
	if not alive or busy:
		w = Vector2.ZERO
	if firing and not busy:
		shoot()
	var sp := 1.7 if crouch else 2.3 if aim else 5.4 if run else 3.6
	var dir := Basis(Vector3.UP, yaw) * Vector3(w.x, 0, w.y) * sp
	velocity.x = move_toward(velocity.x, dir.x, dt * 24.0)
	velocity.z = move_toward(velocity.z, dir.z, dt * 24.0)
	velocity.y = -1.0 if is_on_floor() else velocity.y - 9.8 * dt
	move_and_slide()
	if global_position.y < f.world.h(global_position.x, global_position.z) - 2.0:
		global_position.y = f.world.h(global_position.x, global_position.z) + 0.5
	global_position.x = clampf(global_position.x, -1000, 1000)
	global_position.z = clampf(global_position.z, -1000, 1000)
	var hgt := 1.0 if crouch else 1.62
	_bob += velocity.length() * dt * 2.1
	cam.position.y = lerpf(cam.position.y, hgt + sin(_bob * 2.0) * 0.022, clampf(dt * 10.0, 0, 1))
	cam.rotation = Vector3(pitch, yaw, 0.0 if alive else 0.9)
	cam.fov = lerpf(cam.fov, 46.0 if aim else 74.0, clampf(dt * 11.0, 0, 1))
	var low := 0.22 if _reload > 0.0 else 0.0
	var home := Vector3(0.0, -0.262, -0.62) if aim else Vector3(0.17, -0.36, -0.66)
	_gun.position = _gun.position.lerp(home + Vector3(cos(_bob) * 0.006, sin(_bob * 2.0) * 0.006 - low, _kick * 0.8), clampf(dt * 13.0, 0, 1))
	_gun.rotation = Vector3(_kick * 0.6 - low * 2.0, 0, 0)

var _pad := Vector2.ZERO
func _devices(dt: float) -> void:
	_pad = Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if _pad != Vector2.ZERO:
		run = Input.is_physical_key_pressed(KEY_SHIFT)
	look(Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))) * dt * 1.7)
	var fire_key := Input.is_physical_key_pressed(KEY_F)
	for j in Input.get_connected_joypads():
		var m := Vector2(Input.get_joy_axis(j, JOY_AXIS_LEFT_X), Input.get_joy_axis(j, JOY_AXIS_LEFT_Y))
		var l := Vector2(Input.get_joy_axis(j, JOY_AXIS_RIGHT_X), Input.get_joy_axis(j, JOY_AXIS_RIGHT_Y))
		if m.length() > 0.15:
			_pad += m
			run = m.y < -0.93
		if l.length() > 0.12:
			look(l * l.length() * dt * 2.6)
		fire_key = fire_key or Input.get_joy_axis(j, JOY_AXIS_TRIGGER_RIGHT) > 0.4
		aim = Input.get_joy_axis(j, JOY_AXIS_TRIGGER_LEFT) > 0.4 or (aim and Input.get_joy_axis(j, JOY_AXIS_TRIGGER_LEFT) < 0.01)
	if fire_key:
		firing = true
	elif _was == "key":
		firing = false
	_was = "key" if fire_key else ""

func _process(dt: float) -> void:
	if f == null or f.ended:
		return
	_ui.visible = not f.map_open()
	if OS.has_feature("pc") and Game.autotest == "":
		var free: bool = f.map_open() or f.comms.open or is_instance_valid(f._ask)
		var mm := Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED
		if Input.mouse_mode != mm:
			Input.mouse_mode = mm
	_ui.queue_redraw()
	_info.text = tr("Здоровье %d    Патроны %d / %d    Гранаты %d    Жизни %d") % [int(maxf(hp, 0)), ammo, mags * MAG, nades, lives]
	_ord.text = order_txt
	_btns["fire"].modulate = Color(1.0, 0.6, 0.4) if firing else Color.WHITE
	# командир отдаёт приказ отряду
	_cmd -= dt
	if _cmd <= 0.0 and f.assault.active and alive:
		_cmd = 26.0
		f.comms.ask("")
		if not Game.ai or Game.autotest != "":
			f.local_order()
