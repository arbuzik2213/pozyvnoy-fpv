class_name Mission
extends Node
## Вылазка штурмовика без телепортов: база, снаряжение, Урал, дорога, бой, дорога к следующему дому.

var f: Node
var me: Trooper
var world: World
var state := "gear"
var truck: Vehicle
var squad: Array[Person] = []
var place := Vector3.ZERO
var hunter: Hunter
var busy_txt := ""
var busy_k := -1.0
var _gear := Vector3.ZERO
var _t := 0.0
var _stuck := 0.0
var _med_t := 0.0
var _ambush := -1.0
var _park := Vector3.ZERO
var _used: Array = []
var _greet := {}

func start(flight: Node, trooper: Trooper) -> void:
	f = flight
	me = trooper
	world = f.world
	_gear = world.home + Vector3(-4.2, 0, 3.0)
	_gear.y = world.h(_gear.x, _gear.z)
	# площадка у дороги рядом с базой
	var hp := Vector2(world.home.x, world.home.z)
	var best := 1e9
	for a in 24:
		var q := hp + Vector2.from_angle(a * TAU / 24.0) * 27.0
		var slope := absf(world.h(q.x, q.y) - world.home.y)
		if slope < best and world.is_free(q) and not _crowded(q):
			best = slope
			_park = world.on(q.x, q.y)
	if _park == Vector3.ZERO:
		_park = world.on(hp.x + 27.0, hp.y)
	truck = f._veh("ural", PackedVector2Array(), 0, 1, 0.0, Game.side)
	truck.info = truck.info.duplicate()
	truck.info["speed"] = 15.0
	_table()
	to_base()

func _crowded(q: Vector2) -> bool:
	for v: Vehicle in f.vehicles:
		if Vector2(v.global_position.x, v.global_position.z).distance_to(q) < 9.0:
			return true
	return false

## Стол со снаряжением у блиндажа.
func _table() -> void:
	var n := Node3D.new()
	f.add_child(n)
	n.global_position = _gear + Vector3(0, 0, -1.2)
	var wood := Mats.world("brown_planks_03", 1.2)
	for q in [[Vector3(0, 0.78, 0), Vector3(2.2, 0.06, 0.8)], [Vector3(-1.0, 0.39, 0), Vector3(0.08, 0.78, 0.7)], [Vector3(1.0, 0.39, 0), Vector3(0.08, 0.78, 0.7)]]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = q[1]
		mi.mesh = b
		mi.material_override = wood
		mi.position = q[0]
		n.add_child(mi)
	for q in [["ak", Vector3(-0.3, 0.84, 0.05), Vector3(0, 1.4, PI * 0.5)], ["ak", Vector3(0.1, 0.84, -0.2), Vector3(0, 1.7, PI * 0.5)], ["medkit", Vector3(0.75, 0.81, 0), Vector3(0, 0.4, 0)], ["crate", Vector3(1.7, 0, 0), Vector3(0, 0.3, 0)]]:
		var m := Mats.scene(q[0])
		m.position = q[1]
		m.rotation = q[2]
		n.add_child(m)

func to_base() -> void:
	state = "gear"
	for p in squad:
		if is_instance_valid(p):
			f._remove.call_deferred(p)
	squad.clear()
	truck.path = PackedVector2Array()
	truck.halted = false
	truck._v = 0.0
	truck.global_position = _park
	truck.rotation.y = randf() * TAU
	truck._settle(1.0)
	me.armed = false
	me.seat = null
	me.place(world.home + Vector3(1.5, 0, 6.0))
	me.face(_gear)
	for i in 6:
		var a := i * 1.05
		_mate(Vector2(_gear.x + 3.5 + cos(a) * 2.6, _gear.z + 3.0 + sin(a) * 2.6))
	_order("Возьми снаряжение со стола", _gear + Vector3(0, 1.2, -1.0), "Снаряжение")

func _mate(q: Vector2) -> Person:
	var p: Person = f._person("ally", "sol_" + Game.side, q, 4.0)
	squad.append(p)
	return p

func _order(t: String, m: Vector3, mt: String) -> void:
	me.order_txt = tr(t)
	me.marker = m
	me.marker_txt = mt

func _d(p: Vector3) -> float:
	return Vector2(p.x - me.global_position.x, p.z - me.global_position.z).length()

func can_use() -> bool:
	match state:
		"gear": return _t <= 0.0 and _d(_gear) < 3.2
		"board", "back": return _d(truck.global_position) < truck._size.z * 0.5 + 2.6
		"ride": return truck._v < 2.0 and _stuck > 4.0
	return false

func use() -> void:
	if not can_use():
		return
	match state:
		"gear": _t = 4.5
		"board", "back": _ride()
		"ride": _arrive()

func _process(dt: float) -> void:
	if f == null or f.ended or not is_instance_valid(me):
		return
	busy_txt = ""
	busy_k = -1.0
	_medics(dt)
	_greetings(dt)
	match state:
		"gear":
			if _t > 0.0:
				_t -= dt
				busy_k = 1.0 - _t / 4.5
				busy_txt = tr(["Берёшь автомат и магазины…", "Затягиваешь броню и каску…", "Переодеваешься…"][clampi(int(_t / 1.5), 0, 2)])
				if _t <= 0.0:
					_geared()
		"board":
			me.marker = truck.global_position + Vector3(0, 2.6, 0)
		"ride":
			_drive(dt)
		"fight":
			me.marker = place + Vector3(0, 14, 0)
			if not f.assault.active:
				state = "back"
				_collect()
				_order("Дом позади. Возвращайся к Уралу", truck.global_position + Vector3(0, 2.6, 0), "Урал")
		"back":
			me.marker = truck.global_position + Vector3(0, 2.6, 0)

func _geared() -> void:
	me.armed = true
	me.ammo = Trooper.MAG
	me.mags = 7
	me.nades = 3
	me.meds = 2
	me.supports = 2
	me.hp = 100.0
	f.sound.one("click", -2.0, 0.6)
	state = "board"
	_board_squad()
	_order("Садись в Урал вместе с отрядом", truck.global_position + Vector3(0, 2.6, 0), "Урал")
	if not squad.is_empty():
		squad[0].speak("Грузимся, парни!")

func _board_squad() -> void:
	f._seats[truck] = [0, 99999.0]
	for p in squad:
		if is_instance_valid(p) and p.state != Person.DEAD:
			p.squad = null
			p.boarding = truck

## Живые бойцы после боя идут к машине.
func _collect() -> void:
	squad.clear()
	for p in f.persons:
		if p.role == "ally" and p.state != Person.DEAD and p.state != Person.HIDE and p.global_position.distance_to(place) < 130.0:
			squad.append(p)
	_board_squad()

func _pick() -> bool:
	var here := Vector2(truck.global_position.x, truck.global_position.z)
	var best := 1e9
	var got := false
	for b in world.blocks:
		if _used.has(b):
			continue
		# ближние дома города, но не всегда один и тот же
		var l := Vector2(b.x, b.z).distance_to(here) * randf_range(0.8, 1.3)
		if l < best and l > 60.0:
			best = l
			place = b
			got = true
	if not got:
		_used.clear()
		place = world.blocks[randi() % world.blocks.size()]
	_used.append(place)
	return true

func _ride() -> void:
	if world.blocks.is_empty():
		return
	_pick()
	var pc := Vector2(place.x, place.z)
	var path := world.route(Vector2(truck.global_position.x, truck.global_position.z), func(q: Vector2) -> bool:
		var l := q.distance_to(pc)
		return l > 58.0 and l < 120.0)
	if path.size() < 3:
		f._say("Гнездо: дороги нет, берём другой дом.")
		return
	# кто не успел, запрыгивает
	for p in squad:
		if is_instance_valid(p) and p.state != Person.DEAD:
			p.boarding = null
			f._remove.call_deferred(p)
	squad.clear()
	f._seats.erase(truck)
	truck.path = path
	truck._i = 0
	truck._dir = 1
	truck.lane = 2.0
	truck.halted = false
	truck.route = -1
	me.seat = truck
	me._cap.disabled = true
	me.crouch = false
	me.yaw = truck.rotation.y + PI
	me.pitch = 0.0
	state = "ride"
	_stuck = 0.0
	_ambush = randf_range(0.35, 0.65) if randf() < 0.65 else -1.0
	_order("Едем на штурм. Следи за небом", place + Vector3(0, 14, 0), "Дом")
	f._say("Гнездо: отряд выехал.", ["as_go"])

func _drive(dt: float) -> void:
	var n := truck.path.size()
	if truck.dead:
		me.hurt(60.0)
		_arrive()
		return
	_stuck = _stuck + dt if truck._v < 1.2 else 0.0
	var k := float(truck._i) / maxf(n - 1, 1.0)
	if _ambush > 0.0 and k > _ambush:
		_ambush = -1.0
		hunter = Hunter.new()
		hunter.setup(f, truck, self)
		f.add_child(hunter)
		f._say("Клён: дрон! Сбивайте!")
	if truck._i >= n - 1 or Vector2(truck.global_position.x, truck.global_position.z).distance_to(truck.path[n - 1]) < 9.0:
		_arrive()
	elif _stuck > 14.0:
		# дорогу перекрыло: дальше пешком
		_arrive()

## Дрон попал или сбит.
func hunter_done(hit: bool) -> void:
	hunter = null
	if not hit:
		f._say("Клён: сбили! Едем дальше.")
		return
	me.hurt(randf_range(35, 70))
	if state == "ride":
		f._say("Клён: машину подбили, к бою!")
		_arrive()

func unseat() -> void:
	if me.seat == null:
		return
	var v := me.seat
	me.seat = null
	me._cap.disabled = false
	var p := v.global_position + v.global_transform.basis.z * (v._size.z * 0.5 + 2.4) + v.global_transform.basis.x * 2.6
	me.place(world.on(p.x, p.z))
	me.yaw = v.rotation.y + PI

func _arrive() -> void:
	if is_instance_valid(hunter):
		hunter.queue_free()
		hunter = null
	truck.halted = true
	truck._v = 0.0
	truck.path = PackedVector2Array()
	unseat()
	state = "fight"
	var away := truck.global_transform.basis.z
	var from := truck.global_position + away * 9.0
	f.assault.begin(place, world.on(from.x, from.z))
	me.face(place)
	_order("Штурмуй дом вместе с отрядом", place + Vector3(0, 14, 0), "Штурм")

## Не дождался медика: эвакуация на базу.
func evac() -> void:
	if f.assault.active:
		f.assault._end(false)
	for p in f.persons.duplicate():
		if p.role == "ally" and p.squad == null and p.global_position.distance_to(place) < 130.0:
			f._remove.call_deferred(p)
	f._say("Санитары вывезли тебя на базу.")
	to_base()

## Раненым помогает ближайший свободный боец.
func _medics(dt: float) -> void:
	_med_t -= dt
	if _med_t > 0.0:
		return
	_med_t = 1.0
	var down: Array = []
	if me.is_down() and me._heal <= 0.0:
		down.append(me)
	for p in f.assault.own:
		if is_instance_valid(p) and p.is_down():
			down.append(p)
	for d: Node3D in down:
		var best: Person = null
		var taken := false
		for p in f.persons:
			if p.role != "ally" or p.state == Person.DEAD or p.state == Person.HIDE:
				continue
			if p.patient == d:
				taken = true
			elif p.patient == null and p.global_position.distance_to(d.global_position) < 70.0 and (best == null or p.global_position.distance_to(d.global_position) < best.global_position.distance_to(d.global_position)):
				best = p
		# пока рядом стреляют, медик ждёт, но игрока вытаскивают раньше
		if not taken and best != null and (d == me or not is_instance_valid(best._foe) or best.global_position.distance_to(best._foe.global_position) > 35.0):
			best.patient = d
			best._fix_t = 4.0
			best.speak("Держись, иду!" if d == me else "Прикройте, я к раненому!")

## Подошёл вплотную и смотришь: боец оборачивается.
func _greetings(_dt: float) -> void:
	var p := near_mate(2.6)
	if p == null or f.assault.active and is_instance_valid(p._foe):
		return
	var now := Time.get_ticks_msec()
	if now - int(_greet.get(p.get_instance_id(), -99999)) > 30000:
		_greet[p.get_instance_id()] = now
		p.face_to(me.global_position)
		p.speak(["Чего тебе?", "Слушаю.", "Что, брат?", "Говори.", "Ну?"][randi() % 5])

## Свой, на которого смотришь.
func near_mate(r: float) -> Person:
	var best: Person = null
	var bl := r
	var fw := -me.cam.global_basis.z
	for p in f.persons:
		if p.role == "ally" and p.state != Person.DEAD and p.state != Person.HIDE:
			var to: Vector3 = p.global_position + Vector3(0, 1.4, 0) - me.eye()
			var l := to.length()
			if l < bl and fw.dot(to / maxf(l, 0.01)) > 0.6:
				bl = l
				best = p
	return best

## Чужой FPV, который гонится за машиной. Его можно сбить из автомата.
class Hunter extends AnimatableBody3D:
	var f: Node
	var t: Vehicle
	var m: Mission
	var _life := 0.0
	var _hp := 3
	var _v := Vector3.ZERO

	func setup(flight: Node, target: Vehicle, mission: Mission) -> void:
		f = flight
		t = target
		m = mission

	func _ready() -> void:
		collision_layer = 4
		collision_mask = 0
		sync_to_physics = false
		var c := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = 0.9
		c.shape = s
		add_child(c)
		var b := Mats.scene("fpv")
		b.scale = Vector3.ONE * 2.2
		add_child(b)
		global_position = t.global_position + t.global_transform.basis.z * 95.0 + Vector3(randf_range(-25, 25), 34, 0)
		_v = -t.global_transform.basis.z * 16.0

	func hurt(_p: float) -> void:
		_hp -= 1
		f.fx.dust(global_position)
		if _hp <= 0:
			_end(false)

	func _end(hit: bool) -> void:
		f._npc_boom = true
		f._explode(global_position, 0.45 if hit else 0.2, null, Vector3.DOWN)
		f._npc_boom = false
		m.hunter_done(hit)
		queue_free()

	func _physics_process(dt: float) -> void:
		if not is_instance_valid(t) or f.ended:
			queue_free()
			return
		_life += dt
		var aim := t.global_position + Vector3(0, 1.8, 0) + t.global_transform.basis.z * 2.0
		var to := aim - global_position
		var want := to.normalized() * (t._v + 9.5) + global_transform.basis.x * sin(_life * 3.0) * 6.0
		_v = _v.lerp(want, clampf(dt * 1.8, 0, 1))
		global_position += _v * dt
		rotation.y = atan2(-_v.x, -_v.z)
		if to.length() < 2.6:
			_end(true)
		elif _life > 22.0:
			_end(false)
