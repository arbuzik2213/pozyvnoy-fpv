class_name Ops
extends Node
## Операции: одна за другой прямо в полёте. Каждая даёт опыт и запасной борт. Можно не выполнять.

var f: Node
var kind := ""
var title := ""
var target := Vector3.ZERO
var node: Node
var done := 0
var _t := 0.0
var _need := 0.0
var _pause := 9.0
var _last := ""
var _n := 0
var _watch: Array = []

func start(flight: Node) -> void:
	f = flight

func _process(dt: float) -> void:
	if f == null or f.ended or f.tutor != null:
		return
	if kind == "":
		_pause -= dt
		if _pause <= 0.0:
			_pick()
		return
	_step(dt)

func active() -> bool:
	return kind != ""

func _pick() -> void:
	var k := ["jam", "air", "supply", "scout", "column", "patrol"]
	k.erase(_last)
	k.shuffle()
	for x: String in k:
		if _try(x):
			kind = x
			_last = x
			_t = 0.0
			f._say("Гнездо: " + tr(title), ["op_" + x])
			return
	_pause = 20.0

func _try(x: String) -> bool:
	var me: Vector3 = f.drone.global_position
	match x:
		"jam":
			node = f._near("rab")
			title = "Выруби РЭБ, из-за него сыплет видео"
			return node != null
		"air":
			node = null
			for d: FoeDrone in f.foes:
				if not d.dead and (node == null or d.global_position.distance_to(me) < (node as Node3D).global_position.distance_to(me)):
					node = d
			title = "Над нами чужой разведчик. Тарань его"
			return node != null
		"supply":
			var p: Vector2 = [f.world.center, f.world.city, f.world.town, f.world.m2(-560, 300)][randi() % 4] + Vector2(randfn(0, 40), randfn(0, 40))
			target = f.world.on(p.x, p.y, 9.0)
			_need = 3.0
			title = "Отвези лекарства: зависни над меткой"
			return true
		"scout":
			var b: Vector3 = f.world.bases[randi() % f.world.bases.size()]
			target = b + Vector3(0, 40, 0)
			_need = 14.0
			title = "Сними базу на видео, держись рядом 14 секунд"
			return true
		"column":
			_watch = []
			for v: Vehicle in f.vehicles:
				if v.enemy and not v.dead and v.convoy.size() > 2 and v.convoy[0] == v and not v.halted:
					_watch.append(v)
			if _watch.is_empty():
				return false
			_watch.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.global_position.distance_to(me) < b.global_position.distance_to(me))
			node = _watch[0]
			title = "Колонна на дороге. Бей головную, остальные встанут"
			return true
		"patrol":
			node = null
			for p: Person in f.persons:
				if p.role == "soldier" and p.state != Person.DEAD and p.grid >= 0:
					node = p
					break
			title = "Патруль в городе. Сними его, но осторожно: вокруг мирные"
			return node != null
	return false

func _step(dt: float) -> void:
	_t += dt
	if (kind in ["jam", "column"] and not (is_instance_valid(node) and node is Vehicle)) or (kind == "air" and not (is_instance_valid(node) and node is FoeDrone)) or (kind == "patrol" and not (is_instance_valid(node) and node is Person)):
		_end(false)
		return
	match kind:
		"jam", "column":
			target = (node as Node3D).global_position + Vector3(0, 2, 0)
			if (node as Vehicle).dead:
				_end(true)
		"air":
			target = (node as Node3D).global_position
			if (node as FoeDrone).dead:
				_end(true)
		"patrol":
			target = (node as Node3D).global_position + Vector3(0, 1.5, 0)
			if (node as Person).state == Person.DEAD:
				_end(true)
		"supply":
			var d: Drone = f.drone
			if d.alive and d.armed and d.global_position.distance_to(target) < 9.0 and d.linear_velocity.length() < 4.5:
				_need -= dt
				if _need <= 0.0:
					_parcel()
					_end(true)
		"scout":
			var d: Drone = f.drone
			if d.alive and d.armed and d.global_position.distance_to(target) < 140.0:
				_need -= dt
				if _need <= 0.0:
					_end(true)
	if kind != "" and _t > 260.0:
		_end(false)

func _parcel() -> void:
	var b := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.35, 0.25, 0.35)
	b.mesh = m
	b.material_override = Mats.flat(Color(0.75, 0.72, 0.62))
	f.add_child(b)
	b.global_position = f.drone.global_position - Vector3(0, 0.3, 0)
	var t := create_tween()
	t.tween_property(b, "global_position", f.world.on(b.global_position.x, b.global_position.z, 0.12), 1.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

func _end(ok: bool) -> void:
	kind = ""
	node = null
	_pause = randf_range(8, 16)
	if ok:
		done += 1
		f.score += 120
		f.drones_left += 1
		f._say("Гнездо: сделано. Плюс один борт.", ["op_done"])
	else:
		f._say("Гнездо: отбой, ушло время.", ["op_fail"])

func line() -> String:
	if kind == "":
		return ""
	var s := tr(title)
	if kind in ["supply", "scout"]:
		s += "  %.0f" % maxf(_need, 0.0)
	return s
