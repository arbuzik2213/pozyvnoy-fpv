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
enum { IDLE, WALK, ALERT, SHOOT, FLEE, DEAD }

var role := "soldier"
var model := "sol_ru"
var world: World
var flight: Node
var state := IDLE
var home_pos := Vector3.ZERO
var roam := 18.0
var skill := 0.5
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
	var m := Mats.scene(model)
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

func alert(v: float) -> void:
	if state != DEAD:
		seen = maxf(seen, v)

var acc := 0.0
var near := true
## Вызывается планировщиком вылета: рядом каждый кадр, далеко пару раз в секунду.
func tick(dt: float, dist: float) -> void:
	if state == DEAD:
		return
	var vis := dist < 170.0
	if vis != near:
		near = vis
		visible = vis
		if _anim:
			_anim.active = vis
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

func _decide() -> void:
	if role == "ally":
		_patrol()
		return
	_sense()
	var d: Drone = flight.drone
	var near := d != null and d.alive and d.armed
	var dist := global_position.distance_to(d.global_position) if near else 999.0
	if role == "civil":
		if near and dist < 45.0 and seen > 0.4:
			_run_from(d.global_position)
		elif state == FLEE and dist > 80.0 and global_position.distance_to(goal) < 2.0:
			state = IDLE
		elif state != FLEE:
			_patrol()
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

## Выскочил из машины: бегом в сторону от дороги, дальше занимает оборону.
func bail(away: Vector3) -> void:
	seen = 1.2
	state = FLEE
	goal = global_position + away * _rng.randf_range(14, 30) + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))
	home_pos = goal
	_vel = 3.0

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
			var a := _rng.randf() * TAU
			goal = home_pos + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(3, roam)
			state = WALK
	elif flat_dist(goal) < 1.2:
		if grid >= 0 and _rng.randf() < 0.8:
			_walk_next()
		else:
			state = IDLE
			_wait = _rng.randf_range(2, 9)

## Следующий перекрёсток: по тротуару, без разворота на месте.
var _prev := -1
func _walk_next() -> void:
	var l: Array = world.links[grid].duplicate()
	if l.size() > 1:
		l.erase(_prev)
	var n: int = l[_rng.randi() % l.size()]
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
		WALK: want = WALK_V
		ALERT: want = JOG_V
		FLEE: want = RUN_V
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
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.9, 0), global_position + Vector3(0, 0.9, 0) + f * maxf(1.0, _vel * dt * 2.0), 1)
			clear = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		if clear:
			global_position += f * _vel * dt
		else:
			goal = global_position + f.rotated(Vector3.UP, 1.4 if _rng.randf() < 0.5 else -1.4) * 6.0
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
	else:
		_play("Idle")

func _face(dir: Vector3, k: float) -> void:
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(k, 0, 1))

func _shoot() -> void:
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
	state = DEAD
	collision_layer = 0
	remove_from_group("hit")
	_play("Death")
