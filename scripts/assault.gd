class_name Assault
extends Node
## Штурм дома: свои идут на здание, противник держит. Игрок только помогает с воздуха.
## Захват идёт, когда у дома своих больше, чем чужих. Подкрепления кончаются у обеих сторон.

const ORDERS := ["follow", "rear", "turn", "hold", "push", "flank", "back", "storm", "grenade"]
var f: Node
var world: World
var place := Vector3.ZERO
var active := false
var hold := 0.0            # 0 дом чужой, 1 взят
var own: Array[Person] = []
var foe: Array[Person] = []
var own_left := 0
var foe_left := 0
var wins := 0
var _t := 0.0
var _pause := 35.0
var _from := Vector3.ZERO
var _flag: MeshInstance3D
var _said := false
var _used: Array = []

func start(flight: Node) -> void:
	f = flight
	world = f.world

func _cap() -> int:
	return [5, 7, 9][clampi(Game.quality, 0, 2)] + (2 if Game.brigade == 3 else 0)

func begin(at := Vector3.INF, from := Vector3.INF) -> bool:
	if active or world.blocks.is_empty():
		return false
	var list: Array = world.blocks.filter(func(p: Vector3) -> bool: return not _used.has(p))
	if list.is_empty():
		_used.clear()
		list = world.blocks
	place = list[randi() % list.size()]
	if at != Vector3.INF:
		place = at
	_used.append(place)
	var a := randf() * TAU
	_from = place + Vector3(cos(a), 0, sin(a)) * 75.0
	if from != Vector3.INF:
		_from = from
	own_left = 16
	foe_left = 13
	hold = 0.0
	_said = false
	active = true
	_t = 0.0
	for i in _cap():
		if i < _cap() - 1:
			_add(false)
		_add(true)
	# жители уходят от боя
	for p: Person in f.persons:
		if p.role == "civil" and p.state != Person.DEAD and p.global_position.distance_to(place) < 120.0:
			p._run_from(place)
	_make_flag()
	if f.me != null:
		f._say("Клён: к бою! Прикрываем друг друга.")
	else:
		f._say("Гнездо: наши штурмуют дом. Прикрой их сверху.", ["as_go"])
	return true

func _add(mine: bool) -> void:
	var c := _from if mine else place
	var p := Vector2(c.x, c.z)
	for tr_ in 12:
		var r := randf_range(2, 12) if mine else randf_range(13, 26)
		var a := randf() * TAU
		p = Vector2(c.x + cos(a) * r, c.z + sin(a) * r)
		if world.is_free(p) or mine:
			break
	var n: Person = f._person("ally" if mine else "soldier", "sol_" + (Game.side if mine else Game.enemy()), p, 8.0)
	n.squad = self
	n.mine = mine
	n.team = (own if mine else foe).size() % 2
	(own if mine else foe).append(n)
	if mine:
		own_left -= 1
	else:
		foe_left -= 1

func _make_flag() -> void:
	if is_instance_valid(_flag):
		_flag.get_parent().queue_free()
	var root := Node3D.new()
	f.add_child(root)
	root.global_position = place + Vector3(0, 17.0, 0)
	var pole := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.06
	c.bottom_radius = 0.08
	c.height = 7.0
	pole.mesh = c
	pole.material_override = Mats.flat(Color(0.4, 0.4, 0.38))
	root.add_child(pole)
	_flag = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(3.2, 1.8, 0.04)
	_flag.mesh = b
	_flag.position = Vector3(1.65, 2.5, 0)
	root.add_child(_flag)
	_paint()

func _paint() -> void:
	var t: String = Game.side if hold >= 1.0 else Game.enemy()
	_flag.material_override = Mats.flat(Team.BANDS[t][0], 0.9)

func rivals(mine: bool) -> Array[Person]:
	return foe if mine else own

## Куда идти бойцу: штурмующие перебежками к стене, обороняющиеся держатся у дома.
func spot(p: Person) -> Vector3:
	var a := randf() * TAU
	if p.mine:
		var d := p.global_position.distance_to(place)
		var dir := (place - p.global_position).normalized()
		if d > 26.0:
			var q := p.global_position + dir.rotated(Vector3.UP, randf_range(-0.5, 0.5)) * minf(randf_range(9, 18), d - 18.0)
			return world.on(q.x, q.z)
		return world.on(place.x + cos(a) * 20.0, place.z + sin(a) * 20.0)
	return world.on(place.x + cos(a) * randf_range(13, 26), place.z + sin(a) * randf_range(13, 26))

func _live(l: Array[Person]) -> int:
	var n := 0
	for p in l:
		n += int(is_instance_valid(p) and p.state != Person.DEAD)
	return n

func _process(dt: float) -> void:
	if f == null or f.ended or f.tutor != null:
		return
	if not active:
		# штурмовик едет на бой сам, без него не начинаем
		if f.me != null:
			return
		_pause -= dt
		if _pause <= 0.0 and not begin():
			_pause = 30.0
		return
	step(dt)

func step(dt: float) -> void:
	_t -= dt
	_duel(dt)
	var near_own := 0
	if f.me != null and f.me.alive and f.me.global_position.distance_to(place) < 40.0:
		near_own += 2
	var near_foe := 0
	for p in own:
		near_own += int(is_instance_valid(p) and p.state != Person.DEAD and p.global_position.distance_to(place) < 40.0)
	for p in foe:
		near_foe += int(is_instance_valid(p) and p.state != Person.DEAD and (p.state != Person.HIDE or p._inside) and p.global_position.distance_to(place) < 30.0)
	if near_own > near_foe:
		hold = minf(hold + dt * 0.05 * (near_own - near_foe), 1.0)
	elif near_foe > near_own:
		hold = maxf(hold - dt * 0.015, 0.0)
	if hold > 0.5 and not _said:
		_said = true
		f._say("Гнездо: наши заходят в дом, дожимай!", ["as_half"])
	if _t <= 0.0:
		_t = 6.0
		if _live(own) < _cap() and own_left > 0:
			_add(true)
		if _live(foe) < _cap() - 1 and foe_left > 0:
			_add(false)
	if hold >= 1.0:
		_end(true)
	elif _live(own) == 0 and own_left <= 0:
		_end(false)
	elif _live(foe) == 0 and foe_left <= 0:
		hold = minf(hold + dt * 0.15, 1.0)

## Бой внутри дома: кто зашёл, дерётся по комнатам.
var _dt := 0.0
func _duel(dt: float) -> void:
	_dt -= dt
	if _dt > 0.0:
		return
	_dt = randf_range(1.4, 2.6)
	var a := own.filter(func(p: Person) -> bool: return is_instance_valid(p) and p.state == Person.HIDE and p._inside)
	var b := foe.filter(func(p: Person) -> bool: return is_instance_valid(p) and p.state == Person.HIDE and p._inside)
	if a.is_empty() or b.is_empty():
		return
	f.ground_shot(place + Vector3(0, 3, 0), place + Vector3(randfn(0, 3), 2, randfn(0, 3)))
	var k := float(a.size()) / float(a.size() + b.size())
	var l: Array = b if randf() < k * 0.75 + 0.15 else a
	l[randi() % l.size()].die()

func _end(ok: bool) -> void:
	active = false
	_pause = randf_range(50, 80)
	if ok:
		wins += 1
		hold = 1.0
		_paint()
		f.score += 250
		f.drones_left += 2
		f._say("Гнездо: дом наш! Спасибо с неба. Плюс два борта.", ["as_win"])
	else:
		f._say("Гнездо: штурм отбит, отходим.", ["as_lost"])
	for p in own + foe:
		if is_instance_valid(p):
			p.breach = false
			p.squad = null
			p.home_pos = p.global_position
	own.clear()
	foe.clear()

func line() -> String:
	return tr("Штурм дома  %d%%   свои %d  чужие %d") % [int(hold * 100), _live(own) + own_left, _live(foe) + foe_left] if active else ""
