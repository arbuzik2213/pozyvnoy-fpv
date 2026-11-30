class_name Drone
extends RigidBody3D
## Физика квадрокоптера: четыре мотора с инерцией, ПИД по угловой скорости,
## просадка батареи, квадратичное сопротивление, ветер, прокваш и эффект земли.

signal bumped(hard: bool)
signal rustle(k: float)
signal tangled
signal part_lost(part: String)
signal crashed(hit: Object, speed: float, pos: Vector3)

const RHO := 1.22
const G := 9.81
# моторы: перед-право, зад-право, зад-лево, перед-лево
const POS: Array[Vector3] = [Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]
const SPIN: Array[float] = [1.0, -1.0, 1.0, -1.0]

var spec: Dictionary
var wind: Wind
var stick := Vector4.ZERO   # x крен, y тангаж, z рыскание (-1..1), w газ 0..1
var armed := false
var alive := true
var acro := false
var assist := true
var _flip := 0.0
var _auto := 0.0
var parts := {"prop": true, "antenna": true, "camera": true, "charge": true}
var _hit_cd := 0.0
var _shake_t := 0.0
var link_ok := true
var motor: Array[float] = [0.0, 0.0, 0.0, 0.0]
var health: Array[float] = [1.0, 1.0, 1.0, 1.0]
var used_mah := 0.0
var volts := 25.2
var amps := 0.0
var flight_time := 0.0
var cap_mult := 1.0

var _int := Vector3.ZERO
var _prev_rate := Vector3.ZERO
var _arm := 0.15
var _in := Vector3.ONE
var _hold_alt := NAN
var _last_vel := Vector3.ZERO
var world: World
var leaf := 0.0          # густота листвы вокруг
var stuck := false       # запутался в ветках
var _in_leaf := 0.0
var _pull := 0.0
var _free_t := 0.0
var _anchor := Vector3.ZERO
var _imp := 0.0          # скорость сближения с препятствием по нормали

func setup(s: Dictionary, w: Wind, cap: float) -> void:
	spec = s
	wind = w
	cap_mult = cap
	mass = s["mass"]
	_arm = 0.10 + 0.028 * mass
	_in = Vector3(0.0042, 0.0078, 0.0048) * pow(mass, 1.55)
	inertia = _in
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(_arm * 2.0, 0.12, _arm * 2.0)
	c.shape = b
	add_child(c)
	volts = 4.2 * float(s["cells"])
	var pm := PhysicsMaterial.new()
	pm.friction = 0.35
	pm.bounce = 0.22
	physics_material_override = pm
	body_entered.connect(_on_hit)

## Чиркнул вдоль стены или влепился в лоб: считаем только скорость поперёк поверхности.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_imp = 0.0
	for i in state.get_contact_count():
		_imp = maxf(_imp, -_last_vel.dot(state.get_contact_local_normal(i)))

## Листва: тормозит, качает, шуршит. Медленно залез в гущу: винты цепляются за ветки.
func _leaves(dt: float) -> void:
	_free_t = maxf(_free_t - dt, 0.0)
	if world == null or not alive:
		return
	leaf = world.foliage(global_position)
	if leaf <= 0.0:
		_in_leaf = 0.0
		stuck = false
		return
	var v := linear_velocity.length()
	_in_leaf += dt
	var k := smoothstep(0.0, 0.6, leaf)
	apply_central_force(-linear_velocity * mass * k * (0.5 + 0.10 * v))
	apply_torque(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * mass * _arm * k * minf(v, 9.0) * 0.16)
	if v > 1.0 and randf() < dt * 7.0:
		_shake_t = maxf(_shake_t, 0.12 * k)
		rustle.emit(k * clampf(v / 10.0, 0.2, 1.0))
	if v > 13.0 and leaf > 0.4 and randf() < dt * 0.9:
		lose_part()
	if not stuck and _free_t <= 0.0 and _in_leaf > 0.9 and leaf > 0.42 and v < 1.6 and armed:
		stuck = true
		_pull = 0.0
		_anchor = global_position
		tangled.emit()
	if stuck:
		apply_central_force(((_anchor - global_position) * 14.0 - linear_velocity * 5.0) * mass)
		# вырваться: держать любой стик сильно отклонённым
		var eff := maxf(Vector2(stick.x, stick.y).length(), absf(stick.w - 0.5) * 2.0)
		_pull = _pull + dt if eff > 0.65 else maxf(_pull - dt, 0.0)
		if _pull > 1.1:
			stuck = false
			_free_t = 3.5
			if randf() < 0.25 and parts["prop"]:
				lose_part()

func battery_left() -> float:
	return clampf(1.0 - used_mah / (float(spec["cap"]) * cap_mult), 0.0, 1.0)

func cell_volts() -> float:
	return volts / float(spec["cells"])

func throttle_now() -> float:
	return (motor[0] + motor[1] + motor[2] + motor[3]) * 0.25

func _ocv(soc: float) -> float:
	# кривая LiPo на банку: плато и резкий провал в конце
	return 3.35 + 0.45 * soc + 0.40 * pow(soc, 6.0) - 0.60 * exp(-soc * 28.0)

func _expo(v: float, e: float) -> float:
	return v * (1.0 - e) + v * v * v * e

func _physics_process(dt: float) -> void:
	if spec.is_empty():
		return
	_last_vel = linear_velocity
	_hit_cd = maxf(_hit_cd - dt, 0.0)
	_shake_t = maxf(_shake_t - dt, 0.0)
	_battery(dt)
	_leaves(dt)
	var tau: float = spec["tau"]
	var twr: float = spec["twr"]
	var b := global_transform.basis
	var rate := b.inverse() * angular_velocity
	var on := armed and alive
	var cmd := stick if (link_ok and on) else Vector4.ZERO
	if _auto > 0.0 and on:
		cmd = Vector4(0, 0, 0, 0.5)
	var thr := cmd.w
	var strike: bool = spec["kind"] == "strike"
	_auto = maxf(_auto - dt, 0.0)
	var easy: bool = not strike or assist or _auto > 0.0
	var want := Vector3.ZERO
	if acro and not easy:
		var r := deg_to_rad(float(spec["rate"]))
		want = Vector3(-_expo(cmd.y, 0.45) * r, -_expo(cmd.z, 0.4) * r * 0.7, -_expo(cmd.x, 0.45) * r)
	else:
		var mt := deg_to_rad(30.0 if not strike else 42.0 if assist else 52.0)
		var t := (Vector2(_expo(cmd.x, 0.3), _expo(cmd.y, 0.3)) * mt).limit_length(mt)
		var flat := Vector3(b.z.x, 0, b.z.z)
		if flat.length() < 0.05:
			flat = Vector3(b.y.x, 0, b.y.z) * signf(-b.z.y)
		flat = flat.normalized() if flat.length() > 0.01 else Vector3.BACK
		var yb := Basis(Vector3.UP.cross(flat), Vector3.UP, flat)
		if easy and link_ok:
			# удержание места: наклон против сноса
			var vm := 26.0 if strike else 15.0
			var v := yb.inverse() * linear_velocity
			t.x = clampf((cmd.x * vm - v.x) * 0.09, -mt, mt)
			t.y = clampf((cmd.y * vm + v.z) * 0.09, -mt, mt)
		var up := (yb * Vector3(sin(t.x), cos(t.x) * cos(t.y), -sin(t.y))).normalized()
		var err := b.inverse() * b.y.cross(up)
		if b.y.dot(up) < 0.0:
			err = err.normalized() if err.length() > 0.02 else Vector3(0, 0, 1)
		want = err * (0.28 / tau)
		want.y = -_expo(cmd.z, 0.4) * deg_to_rad(200.0)
	if easy and on:
		# стик газа = скорость подъёма, середина держит высоту
		var climb := (0.0 if _auto > 0.0 else (cmd.w - 0.5) * 2.0) if link_ok else -0.4
		if absf(climb) < 0.12:
			if is_nan(_hold_alt):
				_hold_alt = global_position.y + linear_velocity.y * 0.4
			climb = clampf((_hold_alt - global_position.y) * 0.25, -1.0, 1.0)
		else:
			_hold_alt = NAN
		var a := clampf((climb * (11.0 if strike else 7.0) - linear_velocity.y) * 2.5, -6.0, 9.0)
		thr = (G + a) / (G * twr) / maxf(0.35, b.y.y)
	# ПИД по угловой скорости
	var e := want - rate
	_int = (_int + e * dt * 5.0).clamp(Vector3.ONE * -0.6, Vector3.ONE * 0.6) if on else Vector3.ZERO
	var d := (rate - _prev_rate) / dt
	_prev_rate = rate
	var tq := (e * (1.1 / tau) + _int * 12.0 - d * 0.10) * _in
	var max_t := float(spec["mass"]) * G * twr * 0.25
	var lim := max_t * clampf((cell_volts() - 2.9) / 1.0, 0.05, 1.1)
	var l := _arm * 0.707
	var yk := 0.032
	var vl := b.inverse() * (linear_velocity - wind.at(global_position))
	var lat := Vector2(vl.x, vl.z).length()
	# прокваш: спуск в собственную струю
	var wash := clampf((-vl.y - 1.5) / 6.0, 0.0, 1.0) * clampf(1.0 - lat / 9.0, 0.0, 1.0)
	var force := 0.0
	var torque := Vector3.ZERO
	for i in 4:
		var p := POS[i]
		var m := 0.0
		if on:
			m = thr + (tq.x * -p.z + tq.z * p.x) / (4.0 * l * lim) - tq.y * SPIN[i] / (4.0 * yk * lim) * 0.6
			m = clampf(m, 0.045, 1.0)
		motor[i] += (m - motor[i]) * (1.0 - exp(-dt / tau))
		var f := motor[i] * lim * health[i] * (1.0 - clampf(vl.y / 46.0, -0.15, 0.85)) * (1.0 + 0.12 * minf(lat / 12.0, 1.0))
		if wash > 0.0:
			f *= 1.0 + randf_range(-0.30, 0.22) * wash
		force += f
		torque += Vector3(-p.z * l * f, -SPIN[i] * f * yk, p.x * l * f)
	var h := _ground()
	if h < _arm * 5.0:
		force *= 1.0 + 0.22 * (1.0 - h / (_arm * 5.0))
	apply_central_force(b.y * force)
	apply_torque(b * torque)
	var c: Vector3 = spec["cda"]
	var drag := Vector3(c.x * vl.x * absf(vl.x), c.y * vl.y * absf(vl.y), c.z * vl.z * absf(vl.z)) * (0.5 * RHO * 1.1)
	drag += Vector3(vl.x, 0, vl.z) * 0.035 * mass * (0.4 + throttle_now())
	apply_central_force(-(b * drag))
	apply_torque(-angular_velocity * 0.0016 * mass)
	if on:
		if not parts["prop"]:
			apply_torque(b * Vector3(sin(flight_time * 47.0), 0, cos(flight_time * 41.0)) * 0.012 * mass * throttle_now())
		apply_torque(b * (wind.turb(global_position) * 0.018 * mass * _arm))
		flight_time += dt

func _battery(dt: float) -> void:
	var target := 0.35
	if armed and alive:
		target += float(spec["hover_a"]) * pow(throttle_now() * float(spec["twr"]), 1.45)
	amps = lerpf(amps, target, 1.0 - exp(-dt * 12.0))
	used_mah += amps * dt / 3.6
	var n := float(spec["cells"])
	volts = maxf(_ocv(battery_left()) * n - amps * 0.0032 * n, 2.2 * n)

func _ground() -> float:
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 2.0, 1, [get_rid()])
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return 9.0 if r.is_empty() else global_position.distance_to(r["position"])

## Взлёт одной кнопкой: моторы и высота четыре метра.
func takeoff() -> void:
	armed = true
	_auto = 2.2
	_hold_alt = global_position.y + 4.0
	stick.w = 0.5

## Перевернулся на земле: поставить на лапы.
func unflip(dt: float) -> void:
	_flip = _flip + dt if global_transform.basis.y.y < 0.4 and linear_velocity.length() < 1.5 and alive else 0.0
	if _flip > 1.0:
		_flip = 0.0
		var y := global_transform.basis.get_euler().y
		global_transform = Transform3D(Basis(Vector3.UP, y), global_position + Vector3(0, 0.4, 0))
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_int = Vector3.ZERO

## Попадание пули или осколка.
func damage(amount: float) -> void:
	var i := randi() % 4
	health[i] = maxf(health[i] - amount, 0.0)
	apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.06 * mass)
	if health[0] + health[1] + health[2] + health[3] < 2.5:
		die(null)

func die(hit: Object) -> void:
	if alive:
		alive = false
		crashed.emit(hit, _last_vel.length(), global_position)

## Слегка задел: качнуло. Сильнее: отвалилась деталь. Совсем сильно: конец.
func _on_hit(o: Node) -> void:
	if not alive or not armed:
		return
	var sp := _last_vel.length()
	var dv := (_last_vel - linear_velocity).length()
	# техника, люди, чужие дроны: ударный подрывается
	if spec["kind"] == "strike" and parts["charge"] and sp > 2.0 and o.is_in_group("hit"):
		die(o)
		return
	# по нормали, если контакт известен: вскользь почти безопасно
	var k := _imp + minf(dv, 4.0) * 0.15 if _imp > 0.0 else maxf(dv, sp * 0.55)
	if k > 9.0:
		die(o)
		return
	if _hit_cd > 0.0 or k < 0.8:
		return
	_hit_cd = 0.35
	var w := clampf(k * 0.11, 0.1, 0.9)
	apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)).normalized() * w * 0.05 * mass)
	if _imp <= 0.0:
		apply_central_impulse(-_last_vel.normalized() * minf(sp, 4.0) * 0.25 * mass)
	_shake_t = clampf(k * 0.09, 0.15, 0.7)
	bumped.emit(k > 3.6)
	if k > 3.6:
		lose_part()

func lose_part() -> void:
	var left := []
	for p in parts:
		if parts[p] and not (p == "charge" and spec["kind"] != "strike"):
			left.append(p)
	if left.is_empty():
		die(null)
		return
	var p: String = left[randi() % left.size()]
	parts[p] = false
	if p == "prop":
		# лопасть отлетела: мотор тянет хуже, дрон трясёт и уводит
		health[randi() % 4] = 0.62
	part_lost.emit(p)

## Посадка дома: батарея, винты, антенна, камера, заряд.
func repair() -> bool:
	stuck = false
	var need := used_mah > 60.0
	for i in 4:
		need = need or health[i] < 1.0
		health[i] = 1.0
	for p in parts:
		need = need or not parts[p]
		parts[p] = true
	used_mah = 0.0
	return need
