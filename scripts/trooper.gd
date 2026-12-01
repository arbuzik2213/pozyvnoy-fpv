class_name Trooper
extends CharacterBody3D
## Игрок-штурмовик. От первого лица или через камеру на каске. Ранение, бинт, медик, падение и подъём.

const MAG := 30
const BLEED := 45.0
var f: Node
var cam: Camera3D
var alive := true            # стоит на ногах
var hp := 100.0
var lives := 4
var ammo := MAG
var mags := 7
var nades := 3
var meds := 2
var supports := 2
var kills := 0
var armed := false
var order_txt := ""
var yaw := 0.0
var pitch := 0.0
var mv := Vector2.ZERO
var firing := false
var aim := false
var crouch := false
var run := false
var gopro := false
var seat: Vehicle            # едет в кузове
var bleed := 0.0
var marker := Vector3.INF
var marker_txt := ""
var _heal := 0.0             # перевязывает себя
var _fix: Person             # перевязывает товарища
var _fix_t := 0.0
var _cool := 0.0
var _reload := 0.0
var _regen := 0.0
var _kick := 0.0
var _bob := 0.0
var _roll := 0.0
var _rise := 0.0
var _flash: OmniLight3D
var _gun: Node3D
var _drop: Node3D
var _cap: CollisionShape3D
var _ui: Control
var _post: ShaderMaterial
var _mv := -1
var _lk := -1
var _o := Vector2.ZERO
var _ord: Label
var _feed: Label
var _lines: Array = []
var _dmg := 0.0
var _cmd := 4.0
var _b := {}
var _keyfire := false
var _t := 0.0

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
	cam.near = 0.03
	cam.far = 2200
	add_child(cam)
	cam.position.y = 1.62
	cam.make_current()
	_gun = Node3D.new()
	cam.add_child(_gun)
	var m := Mats.scene("fpgun")
	_gun.add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gun.position = Vector3(0.13, -0.7, -0.3)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.75, 0.4)
	_flash.omni_range = 7.0
	_flash.light_energy = 0.0
	_flash.position = Vector3(0.12, -0.08, -0.9)
	cam.add_child(_flash)
	lives = 4 + (3 if Game.brigade == 3 else 0)
	_make_ui()
	if OS.has_feature("pc") and Game.autotest == "":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	tree_exiting.connect(func() -> void: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
	place(p)

func place(p: Vector3) -> void:
	global_position = p + Vector3(0, 0.3, 0)
	velocity = Vector3.ZERO

func face(p: Vector3) -> void:
	var d := p - global_position
	yaw = atan2(-d.x, -d.z)
	pitch = 0.0

func eye() -> Vector3:
	return cam.global_position

func is_down() -> bool:
	return not alive and bleed > 0.0

# ---------- экран ----------
func _make_ui() -> void:
	var pl := CanvasLayer.new()
	pl.layer = 1
	add_child(pl)
	var cr := ColorRect.new()
	cr.set_anchors_preset(Control.PRESET_FULL_RECT)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post = ShaderMaterial.new()
	_post.shader = load("res://shaders/gopro.gdshader")
	cr.material = _post
	pl.add_child(cr)
	var l := CanvasLayer.new()
	l.layer = 3
	add_child(l)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = Ui.theme()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	l.add_child(_ui)
	f._insets(_ui)
	_ord = _label(19, Color(1.0, 0.86, 0.5))
	_ord.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_ord.offset_left = -300
	_ord.offset_right = 300
	_ord.offset_top = 10
	_ord.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# разговоры: своё место слева, ничего не перекрывают
	_feed = _label(17, Color(0.95, 0.96, 0.92))
	_feed.anchor_top = 0.0
	_feed.offset_left = 20
	_feed.offset_right = 420
	_feed.offset_top = 92
	for q in [["fire", 118, -164, -238], ["aim", 84, -262, -152], ["reload", 72, -274, -250], ["nade", 72, -128, -332], ["crouch", 76, -120, -104], ["med", 72, -216, -340],
			["radio", 60, -76, 84], ["mic", 60, -146, 84], ["map", 60, -216, 84], ["cam", 60, -76, 154], ["menu", 60, -76, 14], ["hand", 96, -130, -440]]:
		var b := IconBtn.new().make(q[0], q[1])
		b.anchor_left = 1
		b.anchor_right = 1
		b.anchor_top = 1 if q[3] < 0 else 0
		b.anchor_bottom = b.anchor_top
		b.offset_left = q[2]
		b.offset_right = q[2] + q[1]
		b.offset_top = q[3]
		b.offset_bottom = q[3] + q[1]
		b.down.connect(act.bind(q[0], true))
		b.up.connect(act.bind(q[0], false))
		b.drag.connect(func(v: Vector2) -> void: look(v * 0.0034 * Game.sens * (0.5 if aim else 1.0)))
		_ui.add_child(b)
		_b[q[0]] = b

func _label(s: int, c: Color) -> Label:
	var l := Ui.label("", s, c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(l)
	return l

## Строка разговора: держится несколько секунд, старые уходят.
func feed(t: String) -> void:
	_lines.append([t, 7.0])
	if _lines.size() > 4:
		_lines.pop_front()

func act(id: String, down: bool) -> void:
	if id == "mic":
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
		"med": medicine()
		"cam": gopro = not gopro
		"hand": f.mission.use()
		"radio": f.comms.toggle()
		"map": f.toggle_map()
		"menu": f.ask_exit(_ui)

func _bar(p: Vector2, w: float, k: float, c: Color) -> void:
	_ui.draw_rect(Rect2(p - Vector2(2, 2), Vector2(w + 4, 18)), Color(0, 0, 0, 0.6))
	_ui.draw_rect(Rect2(p, Vector2(w, 14)), Color(0.25, 0.25, 0.23, 0.7))
	_ui.draw_rect(Rect2(p, Vector2(w * clampf(k, 0, 1), 14)), c)

func _text(p: Vector2, t: String, s: int, c := Color.WHITE) -> void:
	_ui.draw_string_outline(ThemeDB.fallback_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, 6, Color(0, 0, 0, 0.9))
	_ui.draw_string(ThemeDB.fallback_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, c)

func _draw_ui() -> void:
	var s := _ui.size
	var c := s * 0.5
	if alive and armed and seat == null:
		if not aim:
			var r := 6.0 + _kick * 200.0 + velocity.length() * 1.6
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_ui.draw_line(c + d * r, c + d * (r + 9.0), Color(0, 0, 0, 0.55), 4.0)
				_ui.draw_line(c + d * r, c + d * (r + 9.0), Color(0.95, 0.96, 0.9), 1.8)
		else:
			_ui.draw_circle(c, 2.2, Color(1.0, 0.25, 0.15))
	# здоровье и патроны
	var k := hp / 100.0
	_bar(Vector2(58, 18), 230, k, Color(0.35, 0.75, 0.32) if k > 0.6 else Color(0.9, 0.68, 0.2) if k > 0.3 else Color(0.85, 0.2, 0.14))
	_ui.draw_rect(Rect2(28, 22, 18, 6), Color(0.9, 0.25, 0.2))
	_ui.draw_rect(Rect2(34, 16, 6, 18), Color(0.9, 0.25, 0.2))
	_text(Vector2(28, 64), "%d" % ammo, 27, Color(1, 0.35, 0.25) if ammo < 7 else Color.WHITE)
	_text(Vector2(66, 64), "/ %d" % (mags * MAG), 18, Color(0.8, 0.8, 0.75))
	for i in lives:
		_ui.draw_circle(Vector2(170 + i * 17, 57), 5.0, Color(0.85, 0.85, 0.78))
	if _mv >= 0:
		_ui.draw_arc(_o, 92, 0, TAU, 48, Color(1, 1, 1, 0.3), 2.0, true)
		_ui.draw_circle(_o + mv * 70.0, 32, Color(1, 1, 1, 0.22))
	elif seat == null and alive:
		_ui.draw_arc(Vector2(150, s.y - 150), 92, 0, TAU, 48, Color(1, 1, 1, 0.16), 2.0, true)
		_ui.draw_circle(Vector2(150, s.y - 150), 32, Color(1, 1, 1, 0.10))
	if _dmg > 0.0:
		for q in 8:
			_ui.draw_rect(Rect2(Vector2.ONE * q * 9.0, s - Vector2.ONE * q * 18.0), Color(0.55, 0.02, 0.0, _dmg * 0.5 * (1.0 - q / 8.0)), false, 10.0)
	if marker != Vector3.INF and not cam.is_position_behind(marker):
		var m := cam.unproject_position(marker) * s / get_viewport().get_visible_rect().size
		if m.is_finite() and Rect2(Vector2.ZERO, s).has_point(m):
			_ui.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -8), m + Vector2(8, 0), m + Vector2(0, 8), m + Vector2(-8, 0)]), Color(1.0, 0.75, 0.2))
			_text(m + Vector2(13, 6), "%s %d м" % [tr(marker_txt), int(eye().distance_to(marker))], 16, Color(1, 0.9, 0.6))
	if gopro:
		_ui.draw_circle(Vector2(c.x - 58, 84), 6.0 if fmod(_t, 1.0) < 0.6 else 0.0, Color(0.95, 0.15, 0.1))
		_text(Vector2(c.x - 44, 91), "REC %02d:%02d" % [int(_t / 60.0), int(_t) % 60], 18)
	var bt := ""
	var bk := -1.0
	if not alive:
		bt = tr("Ты ранен. Бинт или жди медика")
		bk = bleed / BLEED
		if _heal > 0.0:
			bt = tr("Перевязываешься…")
			bk = 1.0 - _heal / 4.0
	elif _rise > 0.0:
		bt = tr("Поднимаешь автомат…")
	elif _fix_t > 0.0:
		bt = tr("Перевязываешь товарища…")
		bk = 1.0 - _fix_t / 3.5
	elif _reload > 0.0:
		bt = tr("Перезарядка")
		bk = 1.0 - _reload / 2.2
	elif f.mission != null and f.mission.busy_txt != "":
		bt = f.mission.busy_txt
		bk = f.mission.busy_k
	if bt != "":
		_text(Vector2(c.x - ThemeDB.fallback_font.get_string_size(bt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x * 0.5, s.y * 0.66), bt, 19)
		if bk >= 0.0:
			_bar(Vector2(c.x - 130, s.y * 0.68), 260, bk, Color(0.85, 0.62, 0.22) if alive else Color(0.8, 0.2, 0.15))

func _unhandled_input(e: InputEvent) -> void:
	if f.comms.open or f.map_open() or is_instance_valid(f._ask):
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if e is InputEventMouseButton:
			if e.button_index == MOUSE_BUTTON_LEFT:
				firing = e.pressed
			elif e.button_index == MOUSE_BUTTON_RIGHT:
				aim = e.pressed
		elif e is InputEventMouseMotion:
			look(e.relative * 0.0024 * Game.sens)
		return
	for k in _b:
		if _b[k].touch(e):
			return
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.x < _ui.size.x * 0.42 and _mv < 0:
				_mv = e.index
				_o = e.position
			elif _lk < 0:
				_lk = e.index
		elif e.index == _mv:
			_mv = -1
			mv = Vector2.ZERO
			run = false
		elif e.index == _lk:
			_lk = -1
	elif e is InputEventScreenDrag:
		if e.index == _mv:
			mv = ((e.position - _o) / 80.0).limit_length(1.0)
			run = mv.y < -0.92
		elif e.index == _lk:
			look(e.relative * 0.0034 * Game.sens * (0.5 if aim else 1.0))

func look(v: Vector2) -> void:
	yaw -= v.x
	pitch = clampf(pitch - v.y, -1.45, 1.45)

## Сброс касаний: экран закрыли картой или рацией.
func release() -> void:
	_mv = -1
	_lk = -1
	mv = Vector2.ZERO
	firing = false
	for k in _b:
		_b[k]._id = -1

# ---------- бой ----------
func reload() -> void:
	if _reload <= 0.0 and mags > 0 and ammo < MAG and armed and alive:
		_reload = 2.2
		mags -= 1
		f.sound.one("click", -4.0, 0.7)

func shoot() -> void:
	if _cool > 0.0 or _reload > 0.0 or not alive or not armed or _rise > 0.0 or _fix_t > 0.0:
		return
	if ammo <= 0:
		reload()
		return
	ammo -= 1
	_cool = 0.095
	_flash.light_energy = 3.0
	f.sound.one("shot", -3.0, randf_range(0.95, 1.05))
	var sp := maxf((0.003 if aim else 0.012) + velocity.length() * 0.003 + _kick * 0.28 - (0.003 if crouch else 0.0), 0.001)
	var d := (-cam.global_basis.z + cam.global_basis.x * randfn(0, sp) + cam.global_basis.y * randfn(0, sp)).normalized()
	_kick = minf(_kick + 0.010, 0.06)
	pitch = minf(pitch + 0.0055, 1.45)
	yaw += randf_range(-0.003, 0.003)
	var a := eye()
	var ex: Array[RID] = []
	if seat != null:
		ex.append(seat.get_rid())
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + d * 350.0, 1 | 4 | 8, ex))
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
	elif o is FoeDrone or (f.mission != null and o == f.mission.hunter):
		o.hurt(1.0)
	elif o is Vehicle and o.enemy:
		o.hurt(0.012)
	else:
		f.fx.dust(b)

func hit_person(p: Person, at: Vector3) -> void:
	if p.role == "ally":
		p.speak(["Ты чего, свои!", "Эй, не стреляй!", "Смотри куда бьёшь!"][randi() % 3])
		return
	p.hp -= 3 if at.y - p.global_position.y > 1.45 else 2
	if p.role == "civil":
		p.hp = 0
	if p.hp > 0 or p.state == Person.DEAD:
		return
	p.die()
	if p.role == "civil":
		f._civil()
	else:
		kills += 1
		f.kills += 1
		f.score += 20

func grenade() -> void:
	if nades <= 0 or not alive or not armed or _rise > 0.0:
		return
	nades -= 1
	f.throw_nade(eye(), -cam.global_basis.z * 15.0 + Vector3(0, 4.0, 0) + velocity * 0.5, true)

## Бинт: лежишь — себе, рядом раненый — ему, иначе подлечиться.
func medicine() -> void:
	if meds <= 0 or _heal > 0.0 or _fix_t > 0.0:
		return
	if alive:
		for p in f.assault.own:
			if is_instance_valid(p) and p.is_down() and p.global_position.distance_to(global_position) < 2.8:
				_fix = p
				_fix_t = 3.5
				meds -= 1
				return
		if hp > 92.0:
			return
	meds -= 1
	_heal = 4.0

## В игрока стреляют: чем дальше, быстрее и ниже, тем чаще мимо.
func shot_from(p: Vector3, skill: float) -> void:
	if not alive:
		return
	var d := eye().distance_to(p)
	f.sound.one("shot", clampf(-5.0 - d * 0.12, -30, -5), randf_range(0.9, 1.05))
	f.fx.tracer(p, eye() + Vector3(randfn(0, 0.6), randfn(0, 0.5), randfn(0, 0.6)) * (1.0 + d * 0.02))
	var c := 0.10 * (0.5 + skill) * clampf(1.1 - d / 110.0, 0.12, 1.0) * (0.6 if crouch else 1.0) * (0.7 if velocity.length() > 3.5 else 1.0)
	if randf() < c:
		hurt(randf_range(8, 15))

func hurt(v: float) -> void:
	if not alive:
		return
	hp -= v
	_regen = 7.0
	_dmg = 1.0
	_heal = 0.0
	if hp <= 0.0:
		hp = 0.0
		_fall()

## Упал: автомат вылетает из рук, камера заваливается набок.
func _fall() -> void:
	alive = false
	bleed = BLEED
	release()
	aim = false
	_fix_t = 0.0
	_reload = 0.0
	if seat != null:
		f.mission.unseat()
	if armed:
		_drop = Mats.scene("ak")
		f.add_child(_drop)
		var p := global_position + Basis(Vector3.UP, yaw) * Vector3(0.75, 0, -0.5)
		_drop.global_position = eye()
		_drop.rotation = Vector3(0.4, yaw + 0.8, 0)
		var y: float = maxf(f.world.h(p.x, p.z), global_position.y)
		var t := create_tween().set_parallel().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(_drop, "global_position", Vector3(p.x, y + 0.05, p.z), 0.55)
		t.tween_property(_drop, "rotation", Vector3(0, yaw + 1.1, PI * 0.5), 0.55)
	f.sound.one("boom", -22.0, 1.6)
	f._say("Я ранен!")

## Подняли: встаёт и подбирает автомат.
func revive(v := 55.0) -> void:
	alive = true
	hp = v
	bleed = 0.0
	_heal = 0.0
	_regen = 5.0
	_rise = 1.6
	if is_instance_valid(_drop):
		var t := create_tween()
		t.tween_interval(0.7)
		t.tween_callback(_drop.queue_free)
	_gun.position.y = -0.9

func _die() -> void:
	bleed = 0.0
	lives -= 1
	if is_instance_valid(_drop):
		_drop.queue_free()
	if lives <= 0:
		f._finish("Тебя вывезли в госпиталь", f.assault.wins > 0)
		return
	alive = true
	hp = 100.0
	f.mission.evac()

func inside(k: Khrush) -> bool:
	var p := k.global_transform.affine_inverse() * global_position
	return absf(p.x) < k._bays * 1.6 + 0.3 and absf(p.z) < 6.3 and p.y > -1.0 and p.y < k._floors * Khrush.FL

func _physics_process(dt: float) -> void:
	if f == null or f.ended:
		return
	_t += dt
	_cool -= dt
	_dmg = maxf(_dmg - dt * 1.4, 0.0)
	_kick = maxf(_kick - dt * 0.13, 0.0)
	_rise = maxf(_rise - dt, 0.0)
	_flash.light_energy = maxf(_flash.light_energy - dt * 60.0, 0.0)
	if not alive:
		if _heal > 0.0:
			_heal -= dt
			if _heal <= 0.0:
				revive(50.0)
		else:
			bleed -= dt
			if bleed <= 0.0:
				_die()
	elif _heal > 0.0:
		_heal -= dt
		hp = minf(hp + dt * 11.0, 100.0)
	if _fix_t > 0.0:
		_fix_t -= dt
		if not is_instance_valid(_fix) or not _fix.is_down() or _fix.global_position.distance_to(global_position) > 3.4:
			_fix_t = 0.0
		elif _fix_t <= 0.0:
			_fix.revive()
			f.score += 40
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			ammo = MAG
	_regen -= dt
	if _regen <= 0.0 and alive and hp < 60.0:
		hp = minf(hp + dt * 4.0, 60.0)
	var busy: bool = f.comms.open or f.map_open()
	var w := mv
	if not busy:
		_devices(dt)
		w = (w + _pad).limit_length(1.0)
	if not alive or busy or _rise > 0.0 or _fix_t > 0.0:
		w = Vector2.ZERO
	if firing and not busy:
		shoot()
	if seat != null and is_instance_valid(seat):
		global_position = seat.global_transform * Vector3(0, seat._size.y * 0.36, seat._size.z * 0.5 - 0.15)
		velocity = Vector3.ZERO
	else:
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
	_view(dt)

func _view(dt: float) -> void:
	var hgt := 0.28 if not alive else 1.05 if seat != null else 1.0 if crouch or _fix_t > 0.0 else 1.62
	if seat == null:
		_bob += velocity.length() * dt * 2.1
	var q := clampf(dt * (4.0 if not alive or _rise > 0.0 else 10.0), 0, 1)
	var sh := 0.05 if gopro else 0.022
	cam.position.y = lerpf(cam.position.y, hgt + sin(_bob * 2.0) * sh, q)
	_roll = lerpf(_roll, 1.15 if not alive else 0.0, q)
	var jit := Vector3.ZERO
	if gopro:
		jit = Vector3(sin(_t * 9.0) * 0.004, cos(_t * 7.0) * 0.004, cos(_bob) * 0.018)
	if seat != null:
		jit += Vector3(sin(_t * 13.0), 0, sin(_t * 9.0)) * 0.006 * clampf(seat._v * 0.1, 0.0, 1.0)
	cam.rotation = Vector3(pitch if alive else lerpf(pitch, 0.1, 0.5), yaw, _roll) + jit
	cam.fov = lerpf(cam.fov, (46.0 if aim and alive else 74.0) + (24.0 if gopro and not aim else 0.0), clampf(dt * 11.0, 0, 1))
	_post.set_shader_parameter("k", 1.0 if gopro else 0.0)
	_post.set_shader_parameter("hurt", (1.0 - bleed / BLEED) * 0.7 + 0.25 if not alive else clampf(0.35 - hp / 100.0, 0.0, 0.35))
	_gun.visible = armed and alive
	var low := 0.20 if _reload > 0.0 else 0.0
	if _heal > 0.0 or _fix_t > 0.0 or seat != null and not firing and not aim:
		low = 0.35
	elif run and velocity.length() > 4.0:
		low = 0.10
	var home := Vector3(0.0, -0.125, -0.28) if aim else Vector3(0.14, -0.18, -0.36)
	var sway := Vector3(cos(_bob) * 0.008, absf(sin(_bob)) * 0.010, 0)
	_gun.position = _gun.position.lerp(home + sway + Vector3(0, -low, _kick * 0.8), clampf(dt * (5.0 if _rise > 0.0 else 13.0), 0, 1))
	_gun.rotation = _gun.rotation.lerp(Vector3(_kick * 0.7 - low * 1.2, 0.25 if low > 0.05 and low < 0.15 else 0.0, 0), clampf(dt * 12.0, 0, 1))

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
	elif _keyfire:
		firing = false
	_keyfire = fire_key

func _process(dt: float) -> void:
	if f == null or f.ended:
		return
	var shut: bool = f.map_open() or f.comms.open or is_instance_valid(f._ask)
	if shut and (_mv >= 0 or _lk >= 0 or firing):
		release()
	_ui.visible = not f.map_open()
	if OS.has_feature("pc") and Game.autotest == "":
		var mm := Input.MOUSE_MODE_VISIBLE if shut else Input.MOUSE_MODE_CAPTURED
		if Input.mouse_mode != mm:
			Input.mouse_mode = mm
	for i in range(_lines.size() - 1, -1, -1):
		_lines[i][1] -= dt
		if _lines[i][1] <= 0.0:
			_lines.remove_at(i)
	_feed.visible = not f.comms.open
	_feed.text = "\n".join(PackedStringArray(_lines.map(func(a: Array) -> String: return a[0])))
	_ord.text = order_txt
	_ord.visible = not f.comms.open
	var fight := alive and armed
	for k in ["fire", "aim", "reload", "nade"]:
		_b[k].visible = fight
	_b["crouch"].visible = alive and seat == null
	_b["med"].visible = meds > 0 and (hp < 92.0 or not alive or _near_down())
	_b["hand"].visible = alive and f.mission != null and f.mission.can_use()
	for q in [["aim", aim, ""], ["crouch", crouch, ""], ["cam", gopro, ""], ["nade", false, str(nades)], ["med", _heal > 0.0, str(meds)]]:
		if _b[q[0]].on != q[1] or _b[q[0]].hint != q[2]:
			_b[q[0]].on = q[1]
			_b[q[0]].hint = q[2]
			_b[q[0]].queue_redraw()
	_ui.queue_redraw()
	# командир отдаёт приказ отряду
	if f.assault.active and alive and seat == null:
		_cmd -= dt
		if _cmd <= 0.0:
			_cmd = 28.0
			f.comms.ask("", "cmd")
			if not Game.ai or Game.autotest != "":
				f.local_order()

func _near_down() -> bool:
	for p in f.assault.own:
		if is_instance_valid(p) and p.is_down() and p.global_position.distance_to(global_position) < 2.8:
			return true
	return false
