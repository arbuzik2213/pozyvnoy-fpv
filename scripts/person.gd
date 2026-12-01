class_name Person
extends CharacterBody3D
## Человек: военный или мирный. Видит и слышит дрон, прячется, бежит, стреляет с упреждением.

# скорость ног в самих анимациях: иначе подошвы скользят
const WALK_V := 1.15
const JOG_V := 4.0
const RUN_V := 5.4
const WALK_A := 0.82
const JOG_A := 4.6
const RUN_A := 5.05
enum { IDLE, WALK, ALERT, SHOOT, FLEE, DEAD, HIDE }

var role := "soldier"
var model := "sol_ru"
var world: World
var flight: Node
var state := IDLE
var home_pos := Vector3.ZERO
var roam := 18.0
var skill := 0.5
var squad: Assault
var mine := false
var hp := 3
var pace := 1.0          # старики ходят медленнее
var _foe: Person
var boarding: Vehicle
var team := 0             # огневая группа в отряде
var fire := "free"       # огонь решает нейросеть: free aimed suppress hold
var breach := false       # приказ заходить в дом
var follow := false
var _last := Vector3.INF  # где видел врага
var _at_me := false
var _act := ""             # что делает на досуге: drink phone talk fix
var _prop: Node3D
var _helm: Node3D
var _stun := 0.0
var patient: Node3D       # кого идёт перевязывать
var _fix_t := 0.0
var wound := 0.0          # ранен и лежит, ещё можно поднять
var nick := ""
var _way: Array = []      # обход: точки по порядку
var _bubble: Label3D
var _bubble_t := 0.0
var kit := {}             # что несёт свой боец: bat, parts
var helping := false
var _inside := false
var _out := Vector3.ZERO
var _ord_t := 0.0
var _det := 0.0           # обходит препятствие
var _look := 0.0
var _shelter := Vector3.INF
var _hid := 0.0
var dead_t := 0.0
var grid := -1           # номер перекрёстка, если гуляет по улицам
var side := 5.4
var seen := 0.0          # накопленная уверенность, 1 = заметил
var speed := 0.0
var goal := Vector3.ZERO
var _think := 0.0
var _burst := 0
var _cool := 0.0
var _mag := 30
var _wait := 0.0
var _vel := 0.0
var _anim: AnimationPlayer
var _cur := ""
var _rng := RandomNumberGenerator.new()

func setup(w: World, f: Node, r: String, m: String, pos: Vector3) -> void:
	world = w
	flight = f
	role = r
	model = m
	position = pos
	home_pos = pos
	goal = pos
	_rng.seed = hash(pos)
	skill = _rng.randf_range(0.3, 0.9)
	_wait = _rng.randf() * 6.0
	_think = _rng.randf() * 0.3

func _ready() -> void:
	add_to_group("hit")
	add_to_group("person")
	add_to_group(role)
	collision_layer = 8
	collision_mask = 0
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.32
	s.height = 1.8
	c.shape = s
	c.position.y = 0.9
	add_child(c)
	var look := model
	if model.begins_with("sol_"):
		# разные бойцы в одном отряде
		var r := _rng.randf()
		look = "sol_x" if r < 0.5 else "sol_cap" if r < 0.68 else model
		nick = ["Сыч", "Барс", "Лом", "Кот", "Вихрь", "Тихий", "Граф", "Шило", "Бор", "Ворон"][_rng.randi() % 10]
	var m := Mats.scene(look)
	m.rotation.y = PI
	add_child(m)
	if role != "civil":
		Team.dress(m, model.right(2), _rng)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 180.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if Game.quality < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var ap := m.find_children("*", "AnimationPlayer", true, false)
	if ap.size() > 0:
		_anim = ap[0]
		for n in _anim.get_animation_list():
			if not n.begins_with("Death"):
				_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_play("Idle")

func _play(n: String, k := 1.0) -> void:
	if _anim == null:
		return
	_anim.speed_scale = k
	if n != _cur and _anim.has_animation(n):
		_cur = n
		_anim.play(n, 0.22)

func _bone(m: Node, part: String) -> BoneAttachment3D:
	var l := m.find_children("*", "Skeleton3D", true, false)
	if l.is_empty():
		return null
	var s := l[0] as Skeleton3D
	for i in s.get_bone_count():
		if s.get_bone_name(i).replace("mixamorig:", "").replace("mixamorig_", "").get_slice("_", 0) == part:
			var a := BoneAttachment3D.new()
			s.add_child(a)
			a.bone_name = s.get_bone_name(i)
			a.set_meta("rest", s.get_bone_global_rest(i).basis.orthonormalized())
			return a
	return null

## Каска поверх головы: близкий разрыв её срывает.
static var _hm: Mesh
func _wear_helmet(m: Node) -> void:
	var a := _bone(m, "Head")
	if a == null:
		return
	if _hm == null:
		var s := SphereMesh.new()
		s.radius = 0.142
		s.height = 0.17
		s.is_hemisphere = true
		s.radial_segments = 18
		s.rings = 7
		_hm = s
	var mi := MeshInstance3D.new()
	mi.mesh = _hm
	mi.material_override = Mats.world("brown_mud_leaves_01", 0.5, [Color(0.46, 0.50, 0.32), Color(0.52, 0.47, 0.35), Color(0.40, 0.42, 0.36)][_rng.randi() % 3])
	var inv: Basis = (a.get_meta("rest") as Basis).inverse()
	mi.transform = Transform3D(inv * Basis(Vector3.RIGHT, 0.08), inv * Vector3(0, 0.095, 0.012))
	mi.visibility_range_end = 90.0
	a.add_child(mi)
	_helm = mi

## Рядом рвануло: каску срывает, из рук всё летит, боец оглушён.
func blast(from: Vector3, k: float) -> void:
	var away := global_position - from
	away.y = 0
	away = away.normalized()
	_drop_prop()
	if is_instance_valid(_helm) and _rng.randf() < 0.35 + k * 0.6:
		flight.fly_off(_hm, (_helm as MeshInstance3D).material_override, _helm.global_position, away * (2.0 + 4.0 * k) + Vector3(0, 3.0 + 2.5 * k, 0), 0.07)
		_helm.queue_free()
		_helm = null
	if state != DEAD and state != HIDE and k > 0.25:
		_stun = 0.5 + k * 0.8
		_play("Hit")

# ---------- досуг ----------
static var _bottle: Mesh
static var _phone: Mesh
func _leisure() -> void:
	if not near or role == "ally" and squad != null:
		return
	_drop_prop(false)
	var r := _rng.randf()
	if r < 0.22:
		_act = "drink"
		if _bottle == null:
			var c := CylinderMesh.new()
			c.top_radius = 0.018
			c.bottom_radius = 0.034
			c.height = 0.22
			c.radial_segments = 10
			_bottle = c
		_hold(_bottle, Mats.flat(Color(0.55, 0.72, 0.82), 0.15))
	elif r < 0.45:
		_act = "phone"
		if _phone == null:
			var b := BoxMesh.new()
			b.size = Vector3(0.075, 0.15, 0.009)
			_phone = b
		_hold(_phone, Mats.flat(Color(0.03, 0.03, 0.035), 0.2))
	elif r < 0.75:
		for p: Person in flight.persons:
			if p != self and p.state == IDLE and p.role == role and flat_dist(p.global_position) < 4.5:
				_act = "talk"
				_face((p.global_position - global_position).normalized(), 1.0)
				return
	elif role != "civil":
		for v: Vehicle in flight.vehicles:
			if not v.dead and v.path.is_empty() and flat_dist(v.global_position) < 5.0:
				_act = "fix"
				_face((v.global_position - global_position).normalized(), 1.0)
				return

func _hold(mesh: Mesh, mat: Material) -> void:
	var a := _bone(get_child(1), "LeftHand")
	if a == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	var inv: Basis = (a.get_meta("rest") as Basis).inverse()
	mi.transform = Transform3D(inv, inv * Vector3(0.07, -0.03, 0.04))
	mi.visibility_range_end = 45.0
	a.add_child(mi)
	_prop = a

## Бросил, что было в руке. Бутылка разливается лужей.
func _drop_prop(fling := true) -> void:
	if is_instance_valid(_prop):
		if fling and near and _prop.get_child_count() > 0:
			var mi := _prop.get_child(0) as MeshInstance3D
			flight.fly_off(mi.mesh, mi.material_override, mi.global_position, Vector3(_rng.randf_range(-1.5, 1.5), 1.2, _rng.randf_range(-1.5, 1.5)), 0.03, mi.mesh == _bottle)
		_prop.queue_free()
	_prop = null
	_act = ""

func alert(v: float) -> void:
	if state != DEAD:
		seen = maxf(seen, v)

var acc := 0.0
var near := true
## Вызывается планировщиком вылета: рядом каждый кадр, далеко пару раз в секунду.
func tick(dt: float, dist: float) -> void:
	if _bubble_t > 0.0:
		_bubble_t -= dt
		if _bubble_t <= 0.0 and is_instance_valid(_bubble):
			_bubble.queue_free()
			_bubble = null
	if state == DEAD:
		dead_t += dt
		if wound > 0.0:
			wound -= dt
			dead_t = 0.0
		return
	if state == HIDE:
		_hidden(dt, dist)
		return
	_ord_t = maxf(_ord_t - dt, 0.0)
	_det = maxf(_det - dt, 0.0)
	var vis := dist < 170.0
	if vis != near:
		near = vis
		visible = vis
		if _anim:
			_anim.active = vis
	if _look_t > 0.0:
		_look_t -= dt
		if state == IDLE or state == WALK:
			_face(_look_at, dt * 7.0)
			goal = global_position
	_stun = maxf(_stun - dt, 0.0)
	if _stun > 0.0:
		return
	if _act != "" and state != IDLE:
		_drop_prop(state != WALK)
	_think -= dt
	if _think <= 0.0:
		_think = 0.2 + _rng.randf() * 0.12
		_decide()
	_cool -= dt
	_move(dt)
	if state == SHOOT:
		_shoot()

func _sense() -> void:
	var d: Drone = flight.drone
	if d == null or not d.alive or not d.armed:
		seen = maxf(seen - 0.06, 0.0)
		return
	var to := d.global_position - global_position
	var dist := to.length()
	if dist > 260.0:
		seen = maxf(seen - 0.03, 0.0)
		return
	var gain := 0.0
	# слышно издалека, но направление не сразу понятно
	var loud := 60.0 + 130.0 * d.throttle_now()
	if dist < loud:
		gain += 0.10 * (1.0 - dist / loud)
	if dist < 230.0:
		var front := (-global_transform.basis.z).dot(to / dist) > 0.2
		if (front or seen > 0.35 or dist < 25.0) and los(d.global_position):
			gain += 0.22 * (1.0 - dist / 260.0) * flight.visibility * (0.45 if d.global_position.y - global_position.y > 55.0 else 1.0)
	seen = clampf(seen + (gain if gain > 0.0 else -0.025), 0.0, 1.5)

func los(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.6, 0), p, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func is_down() -> bool:
	return state == DEAD and wound > 0.0

## Раненого подняли.
func revive() -> void:
	wound = 0.0
	dead_t = 0.0
	hp = 2
	state = IDLE
	_wait = 1.0
	collision_layer = 8
	add_to_group("hit")
	speak(["Спасибо, брат!", "Живой…", "Встаю, встаю."][_rng.randi() % 3])

func face_to(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0
	if d.length() > 0.1:
		_look_at = d.normalized()
		_look_t = 2.5

var _look_at := Vector3.ZERO
var _look_t := 0.0
## Говорит вслух: подпись над головой и строка в разговорах.
func speak(t: String) -> void:
	t = tr(t)
	if not is_instance_valid(_bubble):
		_bubble = Label3D.new()
		_bubble.font_size = 44
		_bubble.pixel_size = 0.0022
		_bubble.outline_size = 14
		_bubble.width = 620
		_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bubble.position.y = 2.15
		_bubble.visibility_range_end = 40.0
		add_child(_bubble)
	_bubble.text = t
	_bubble_t = 4.0
	if flight.me != null:
		flight.me.feed("%s: %s" % [tr(nick), t])
		if global_position.distance_to(flight.me.global_position) < 14.0:
			Comms.speak(t)

func _treat() -> void:
	if not is_instance_valid(patient) or not patient.is_down():
		patient = null
		return
	if flat_dist(patient.global_position) < 1.5:
		goal = global_position
		state = IDLE
		_act = "fix"
		_face((patient.global_position - global_position).normalized(), 1.0)
		_fix_t -= 0.26
		if _fix_t <= 0.0:
			patient.revive()
			patient = null
			_act = ""
	else:
		state = ALERT if flat_dist(patient.global_position) < 4.0 else FLEE
		if _det <= 0.0:
			goal = patient.global_position

func _decide() -> void:
	if patient != null:
		_treat()
		return
	if boarding != null:
		_board()
		return
	if helping:
		state = ALERT
		goal = flight.drone.global_position
		return
	if squad == null and role == "ally" and follow and flight.me != null:
		if flat_dist(flight.me.global_position) > 4.5:
			goal = flight.me.global_position
			state = ALERT
		elif state != IDLE:
			state = IDLE
			_wait = 3.0
		return
	if squad == null and role == "ally":
		_patrol()
		return
	if role == "soldier" and _see_me():
		return
	if role != "ally":
		_sense()
	var d: Drone = flight.drone
	var near := d != null and d.alive and d.armed
	var dist := global_position.distance_to(d.global_position) if near else 999.0
	if role == "civil":
		if _shelter != Vector3.INF:
			_to_house()
			return
		if near and dist < 45.0 and seen > 0.4:
			if not _seek_house():
				_run_from(d.global_position)
		elif state == FLEE and dist > 80.0 and global_position.distance_to(goal) < 2.0:
			state = IDLE
		elif state != FLEE:
			_patrol()
		return
	if squad != null and (role == "ally" or seen < 0.9 or dist > 45.0):
		_battle()
		return
	if seen >= 0.9 and near and dist < 90.0 and state != FLEE and _shelter == Vector3.INF and _rng.randf() < 0.22 - skill * 0.12:
		_seek_house()
	if _shelter != Vector3.INF:
		_to_house()
		return
	if seen >= 0.9 and near:
		# передать своим по рации
		if state == IDLE or state == WALK:
			state = ALERT
			get_tree().call_group("soldier", "radio", global_position)
		var closing := (global_position - d.global_position).normalized().dot(d.linear_velocity)
		var tti := dist / maxf(closing, 0.1)
		if tti < 1.3 + skill * 0.8 and dist < 45.0:
			# летит в меня: уходим вбок, смелые сначала стреляют
			_dodge(d)
		elif dist < 160.0 and los(d.global_position):
			state = SHOOT
		elif state != FLEE:
			state = ALERT
			goal = _cover(d.global_position)
	elif seen < 0.25:
		_patrol()

## Видит игрока-штурмовика: стреляет, прячется, меняет место.
func _see_me() -> bool:
	_at_me = false
	var m: Trooper = flight.me
	if m == null or not m.alive:
		return false
	var to := m.global_position - global_position
	var d := to.length()
	if d > 95.0 or ((-global_basis.z).dot(to / maxf(d, 0.1)) < 0.1 and d > 14.0 and seen < 0.6):
		return false
	if not los(m.eye()):
		return false
	seen = maxf(seen, 1.0)
	_last = m.global_position
	if squad != null and fire == "hold" and d > 18.0:
		return false
	# наступают: сближаются перебежками, раненые отходят
	if _rng.randf() < 0.10:
		state = ALERT
		goal = _cover(m.eye()) if hp < 2 or _rng.randf() < 0.5 else global_position + Vector3(to.x, 0, to.z).normalized().rotated(Vector3.UP, _rng.randf_range(-0.8, 0.8)) * 9.0
		return true
	# перебежка короткая: упёрся или не успел — снова стреляет
	if state == ALERT and flat_dist(goal) > 1.5 and _vel > 0.8 and _rng.randf() < 0.85:
		return true
	_at_me = true
	state = SHOOT
	return true

## Бежать в ближайший дом. Со стороны не видно, в каком именно укрылись.
func _seek_house() -> bool:
	var best := 60.0
	for p in world.houses + world.blocks:
		var l := flat_dist(p) * _rng.randf_range(0.8, 1.3)
		if l < best:
			best = l
			_shelter = p
	if _shelter == Vector3.INF:
		return false
	goal = _shelter
	state = FLEE
	return true

func _enter() -> void:
	state = HIDE
	_hid = _rng.randf_range(18, 45)
	_out = global_position
	near = false
	_inside = false
	# внутри дома у бойца есть настоящее место: через окно его видно
	var p := Vector3.INF
	for k in world.khr:
		if k.position.distance_to(_shelter) < 1.0:
			var fl := _rng.randi() % mini(k._floors, 3)
			p = k.global_transform * Vector3((_rng.randi() % k._bays - k._bays * 0.5 + 0.5) * Khrush.BAY, fl * Khrush.FL + (0.3 if fl == 0 else 0.11), 1.6 if _rng.randf() < 0.5 else -1.6)
	if p == Vector3.INF:
		for s in world.shells:
			if s.global_position.distance_to(_shelter) < 1.0:
				p = s.global_transform * Vector3(_rng.randf_range(0.4, 1.2), 0.56, _rng.randf_range(0.2, 1.6))
	if p != Vector3.INF:
		global_position = p
		_inside = true
	visible = false
	collision_layer = 0
	remove_from_group("hit")
	if _anim:
		_anim.active = false

## Дрон у дома: показать того, кто внутри.
func _peek(on: bool) -> void:
	if not _inside or visible == on:
		return
	visible = on
	collision_layer = 8 if on else 0
	if on:
		add_to_group("hit")
	else:
		remove_from_group("hit")
	if _anim:
		_anim.active = on
		_play("Crouch" if role != "civil" else "Idle")

## Сидит в доме, пока над головой гудит; потом выходит.
func _hidden(dt: float, dist: float) -> void:
	_hid -= dt * (1.0 if dist > 70.0 else 0.25)
	_peek(dist < 55.0)
	var m: Trooper = flight.me
	if m != null and m.alive and role == "soldier" and _inside and dist < 22.0:
		_cool -= dt
		if _cool <= 0.0 and los(m.eye()):
			_face(Vector3(m.global_position.x - global_position.x, 0, m.global_position.z - global_position.z).normalized(), 0.5)
			_play("Aim")
			_cool = _rng.randf_range(0.18, 0.9)
			m.shot_from(global_position + Vector3(0, 1.4, 0), skill)
	if _hid <= 0.0:
		_peek(false)
		if _inside:
			global_position = _out
		_inside = false
		state = IDLE
		_shelter = Vector3.INF
		seen = 0.0
		_wait = 2.0
		collision_layer = 8
		add_to_group("hit")
		_think = 0.5

## Бой с пехотой: найти противника, залечь и стрелять или сделать перебежку.
func _battle() -> void:
	if breach and mine == (role == "ally"):
		var dr := world.door(squad.place, global_position)
		if flat_dist(dr) < 1.8 or (_run_t > 20.0 and flat_dist(dr) < 5.0):
			_run_t = 0.0
			_shelter = squad.place
			_enter()
			return
		_run_t += 0.26
		state = FLEE
		if _det <= 0.0:
			goal = dr
		return
	if not _way.is_empty():
		# обход: сначала в сторону, потом за дом
		if flat_dist(_way[0]) < 4.0:
			_way.pop_front()
		elif _foe == null or flat_dist(_foe.global_position) > 16.0:
			state = ALERT
			if _det <= 0.0:
				goal = _way[0]
			return
	if follow and mine and flight.me != null and _foe == null and flat_dist(flight.me.global_position) > 9.0:
		goal = flight.me.global_position + Vector3(_rng.randf_range(-4, 4), 0, _rng.randf_range(-4, 4))
		state = ALERT
	_look -= 0.25
	if _look <= 0.0 or not is_instance_valid(_foe) or _foe.state == DEAD or _foe.state == HIDE:
		_look = _rng.randf_range(0.8, 1.8)
		_foe = null
		var best := 95.0
		for p in squad.rivals(mine):
			if is_instance_valid(p) and p.state != DEAD and p.state != HIDE:
				var l := global_position.distance_to(p.global_position)
				if l < best and los(p.global_position + Vector3(0, 1.2, 0)):
					best = l
					_foe = p
	if _foe != null:
		_last = _foe.global_position
	if fire == "suppress" and _foe == null and _last != Vector3.INF and state != ALERT:
		state = SHOOT
		return
	if _foe != null and (state != ALERT or flat_dist(goal) < 1.5 or _rng.randf() < 0.1):
		state = SHOOT
		# постоял, пострелял, сменил место
		if _rng.randf() < 0.045:
			goal = squad.spot(self)
			state = ALERT
			_foe = null
			_look = 2.0
	elif state != ALERT or flat_dist(goal) < 1.5:
		goal = squad.spot(self)
		state = ALERT

func _fire_at(p: Person) -> void:
	var to := p.global_position - global_position
	_face(Vector3(to.x, 0, to.z).normalized(), 0.2)
	if _cool > 0.0:
		return
	# не стрелять без нужды: только если враг совсем рядом
	if fire == "hold" and to.length() > 14.0:
		return
	if _burst <= 0:
		_burst = _rng.randi_range(6, 10) if fire == "suppress" else 2 if fire == "aimed" else _rng.randi_range(2, 5)
		_cool = _rng.randf_range(0.5, 1.1) if fire == "suppress" else _rng.randf_range(0.8, 2.2)
		return
	_burst -= 1
	_cool = 0.11
	# под плотным огнём враг прижат
	if fire == "suppress" and p.state == SHOOT and _rng.randf() < 0.12:
		p.state = ALERT
		p.goal = p._cover(global_position + Vector3(0, 1.4, 0))
	flight.ground_shot(global_position + Vector3(0, 1.4, 0), p.global_position + Vector3(_rng.randfn(0, 0.7), _rng.randf_range(0.4, 1.7), _rng.randfn(0, 0.7)))
	if _rng.randf() < (0.085 if mine else 0.05) * (1.5 if fire == "aimed" else 0.55 if fire == "suppress" else 1.0) * (0.5 + skill) * (1.0 - to.length() / 130.0):
		p.hp -= 1
		if p.hp <= 0:
			p.die()

## Выскочил из машины: бегом в сторону от дороги, дальше занимает оборону.
func bail(away: Vector3) -> void:
	seen = 1.2
	state = FLEE
	goal = global_position + away * _rng.randf_range(14, 30) + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))
	home_pos = goal
	_vel = 3.0

## Бегом к укрытию. Обход препятствия не сбивается; не добежал за полминуты — выбирает заново.
func _to_house() -> void:
	_run_t += 0.26
	var dr := world.door(_shelter, global_position)
	if flat_dist(dr) < 1.9 or (_run_t > 14.0 and flat_dist(dr) < 4.5):
		_run_t = 0.0
		_enter()
	elif _run_t > 45.0:
		_run_t = 0.0
		_shelter = Vector3.INF
		state = IDLE
	else:
		state = FLEE
		if _det <= 0.0:
			goal = dr

var _run_t := 0.0
var _turn_s := false
## Приказ от нейросети или местных правил.
func order(a: String) -> void:
	if a.contains("/"):
		fire = a.get_slice("/", 1)
		a = a.get_slice("/", 0)
	if squad != null:
		breach = a == "storm"
		follow = a in ["follow", "turn"]
		_way.clear()
		if a == "rear":
			var v := squad.place - global_position
			v.y = 0
			var n := v.normalized()
			var sd := n.rotated(Vector3.UP, PI * 0.5 if team == 0 else -PI * 0.5)
			for q: Vector3 in [squad.place + sd * 42.0, squad.place + sd * 30.0 + n * 34.0, squad.place + n * 30.0]:
				_way.append(world.on(q.x, q.z))
	elif a in ["follow", "turn"]:
		follow = true
	elif a == "hold":
		follow = false
	if boarding != null or helping or state == HIDE or state == DEAD:
		return
	match a:
		"hide", "shelter":
			if _shelter == Vector3.INF:
				_seek_house()
		"cover":
			if state != SHOOT:
				goal = _cover(flight.drone.global_position)
				state = ALERT
		"spread":
			_run_from(flight.drone.global_position)
		"flee":
			_run_from(flight.hot_at(global_position))
		"hunt":
			var d: Vector3 = flight.drone.global_position - global_position
			d.y = 0
			goal = global_position + d.normalized() * minf(d.length(), 30.0)
			state = ALERT
			seen = maxf(seen, 0.6)
		"work":
			if state == IDLE and _ord_t <= 0.0 and grid < 0:
				_ord_t = 40.0
				_errand()
		"grenade":
			if squad != null and is_instance_valid(_foe) and _foe.state != DEAD and flat_dist(_foe.global_position) < 38.0 and flat_dist(_foe.global_position) > 9.0 and _rng.randf() < 0.4:
				var v := _foe.global_position - global_position
				flight.throw_nade(global_position + Vector3(0, 1.7, 0), v / 1.5 + Vector3(0, 6.6, 0), false)
		"push", "flank", "back":
			if squad != null and state != SHOOT:
				var to := squad.place - global_position
				to.y = 0
				var n := to.normalized()
				var q := global_position - n * 16.0
				if a == "push":
					q = global_position + n * minf(16.0, maxf(to.length() - 15.0, 0.0))
				elif a == "flank":
					q = global_position + n.rotated(Vector3.UP, 1.1 if _rng.randf() < 0.5 else -1.1) * 16.0
				goal = world.on(q.x, q.z)
				state = ALERT

## Дела: мирный идёт в магазин, во двор, к дому; военный к машине или к товарищу. Опасные места обходит.
func _errand() -> void:
	var best := Vector3.INF
	var l: Array = []
	if role == "civil":
		l.append_array(world.places)
		l.append_array(world.houses)
	else:
		for v: Vehicle in flight.vehicles:
			if not v.dead and v.path.is_empty() and flat_dist(v.global_position) < 60.0:
				l.append(v.global_position)
		for k in 6:
			var p: Person = flight.persons[_rng.randi() % flight.persons.size()]
			if p != self and p.role == role and p.state != DEAD and flat_dist(p.global_position) < 50.0:
				l.append(p.global_position)
	var r := minf(95.0 if role == "civil" else 60.0, maxf(roam * 4.0, 30.0))
	for k in mini(12, l.size()):
		var q: Vector3 = l[_rng.randi() % l.size()]
		if flat_dist(q) < r and flat_dist(q) > 6.0 and not flight.hot(q, 30.0):
			best = q
			break
	if best == Vector3.INF:
		var a := _rng.randf() * TAU
		best = home_pos + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(3, roam)
	else:
		var w := global_position - best
		w.y = 0
		best += w.normalized() * (7.5 if role == "civil" else 3.2)
	goal = world.on(best.x, best.z)
	state = WALK

## Идёт к машине и садится.
func _board() -> void:
	if not is_instance_valid(boarding) or boarding.dead or boarding.path.size() > 0:
		boarding = null
		state = IDLE
		return
	state = ALERT
	goal = boarding.global_position
	if flat_dist(goal) < maxf(boarding._size.x, boarding._size.z) * 0.5 + 1.6:
		flight.seated(self, boarding)

func radio(from: Vector3) -> void:
	if state != DEAD and global_position.distance_to(from) < 130.0:
		seen = maxf(seen, 0.7)

func _patrol() -> void:
	if state != IDLE and state != WALK:
		state = IDLE
		_wait = 1.0
	if state == IDLE:
		_wait -= 0.25
		if _wait <= 0.0 and grid >= 0:
			_walk_next()
		elif _wait <= 0.0:
			_errand()
	elif flat_dist(goal) < 1.2:
		if grid >= 0 and _rng.randf() < 0.8:
			_walk_next()
		else:
			state = IDLE
			_wait = _rng.randf_range(4, 16)
			_leisure()

## Следующий перекрёсток: по тротуару, без разворота на месте.
var _prev := -1
func _walk_next() -> void:
	var l: Array = world.links[grid].duplicate()
	if l.size() > 1:
		l.erase(_prev)
	var n: int = l[_rng.randi() % l.size()]
	# туда, где недавно рвалось, не идут
	for k: int in l:
		if flight.hot(world.on(world.nodes[n].x, world.nodes[n].y), 45.0):
			n = k
	var a: Vector2 = world.nodes[grid]
	var b: Vector2 = world.nodes[n]
	_prev = grid
	grid = n
	var q := b + (b - a).normalized().orthogonal() * side - (b - a).normalized() * 5.0
	goal = world.on(q.x, q.y)
	state = WALK

func flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func _run_from(p: Vector3) -> void:
	state = FLEE
	var a := global_position - p
	a.y = 0
	goal = global_position + a.normalized().rotated(Vector3.UP, _rng.randf_range(-0.6, 0.6)) * 35.0

func _dodge(d: Drone) -> void:
	state = FLEE
	var v := d.linear_velocity
	v.y = 0
	var side := v.normalized().cross(Vector3.UP)
	if side.dot(global_position - d.global_position) < 0.0:
		side = -side
	goal = global_position + (side + v.normalized() * 0.4) * 14.0

## Ближайшее место, где между бойцом и дроном есть преграда.
func _cover(p: Vector3) -> Vector3:
	var best := goal
	var bs := 1e9
	for i in 7:
		var a := _rng.randf() * TAU
		var q := global_position + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(5, 28)
		q.y = world.h(q.x, q.z)
		var r := PhysicsRayQueryParameters3D.create(q + Vector3(0, 1.2, 0), p, 1)
		var free := get_world_3d().direct_space_state.intersect_ray(r).is_empty()
		var s := global_position.distance_to(q) + (45.0 if free else 0.0)
		if s < bs:
			bs = s
			best = q
	return best

func _move(dt: float) -> void:
	var want := 0.0
	match state:
		WALK: want = WALK_V * pace
		ALERT: want = JOG_V
		FLEE: want = RUN_V * (pace if pace > 0.9 else 0.42)
	var to := goal - global_position
	to.y = 0
	if to.length() < 0.8:
		if state == FLEE or state == ALERT:
			want = 0.0
			if state == FLEE and role == "soldier":
				state = ALERT
		elif state == WALK:
			want = 0.0
	_vel = move_toward(_vel, want, dt * (9.0 if want > _vel else 12.0))
	if _vel > 0.05 and to.length() > 0.05:
		var dir := to.normalized()
		var turn := absf(angle_difference(rotation.y, atan2(-dir.x, -dir.z)))
		_face(dir, dt * 6.0)
		if turn > 1.2:
			_vel = minf(_vel, 1.0)
		var f := -global_transform.basis.z
		var clear := true
		if near:
			var sp := get_world_3d().direct_space_state
			var l := maxf(0.75, _vel * dt * 2.0)
			var sd := f.cross(Vector3.UP) * 0.3
			for o: Vector3 in [Vector3.ZERO, sd, -sd]:
				var a0 := global_position + o + Vector3(0, 0.85, 0)
				if clear and not sp.intersect_ray(PhysicsRayQueryParameters3D.create(a0, a0 + f * l, 1 | 4)).is_empty():
					clear = false
		if clear:
			global_position += f * _vel * dt
		else:
			_vel = minf(_vel, 0.6)
			goal = global_position + f.rotated(Vector3.UP, (1.4 if _turn_s else -1.4)) * 5.0
			if _rng.randf() < 0.12:
				_turn_s = not _turn_s
			_det = 1.8
		global_position.y = world.h(global_position.x, global_position.z)
	if state == SHOOT and _vel < 0.4:
		_play("Aim")
	elif _vel > (JOG_V + RUN_V) * 0.5:
		_play("Sprint", _vel / RUN_A)
	elif _vel > (WALK_V + JOG_V) * 0.5:
		_play("Jog", _vel / JOG_A)
	elif _vel > 0.2:
		_play("Walk", _vel / WALK_A)
	elif state == ALERT:
		_play("Crouch")
	elif _act != "" and _anim and _anim.has_animation({"drink": "Drink", "phone": "Phone", "talk": "Talk", "fix": "Fix"}[_act]):
		_play({"drink": "Drink", "phone": "Phone", "talk": "Talk", "fix": "Fix"}[_act])
	else:
		_play("Idle")

func _face(dir: Vector3, k: float) -> void:
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(k, 0, 1))

func _shoot() -> void:
	if _at_me:
		var m: Trooper = flight.me
		_face(Vector3(m.global_position.x - global_position.x, 0, m.global_position.z - global_position.z).normalized(), 0.2)
		if _cool > 0.0:
			return
		if _burst <= 0:
			_burst = _rng.randi_range(2, 5)
			_cool = _rng.randf_range(0.7, 1.9)
			return
		_burst -= 1
		_cool = 0.11
		m.shot_from(global_position + Vector3(0, 1.4, 0), skill)
		return
	if squad != null and fire == "suppress" and not is_instance_valid(_foe) and _last != Vector3.INF:
		if _cool <= 0.0:
			_cool = 0.16 if _rng.randf() < 0.8 else 1.3
			_face(Vector3(_last.x - global_position.x, 0, _last.z - global_position.z).normalized(), 0.2)
			flight.ground_shot(global_position + Vector3(0, 1.4, 0), _last + Vector3(_rng.randfn(0, 1.2), _rng.randf_range(0.4, 2.0), _rng.randfn(0, 1.2)))
		return
	if squad != null and is_instance_valid(_foe) and _foe.state != DEAD:
		_fire_at(_foe)
		return
	if role == "ally":
		return
	var d: Drone = flight.drone
	if d == null or not d.alive:
		state = ALERT
		return
	var to := d.global_position - global_position
	_face(Vector3(to.x, 0, to.z).normalized(), 0.12)
	if _cool > 0.0:
		return
	if _burst <= 0:
		_burst = _rng.randi_range(2, 6)
		_cool = _rng.randf_range(0.6, 1.6)
		return
	_burst -= 1
	_mag -= 1
	_cool = 0.1
	if _mag <= 0:
		_mag = 30
		_cool = 3.2
	flight.enemy_shot(global_position + Vector3(0, 1.5, 0) + to.normalized() * 0.7, 880.0, lerpf(0.046, 0.024, skill), 0.15)

func die() -> void:
	if state == DEAD:
		return
	patient = null
	# своих в отряде чаще ранит, чем убивает: их можно поднять
	if mine and squad != null and flight.me != null and state != HIDE and _rng.randf() < 0.65:
		wound = 50.0
		speak.call_deferred("Я ранен! Медик!")
	if state == HIDE:
		visible = _inside and visible
	state = DEAD
	collision_layer = 0
	remove_from_group("hit")
	_drop_prop()
	_play("Death", _rng.randf_range(0.85, 1.25))
