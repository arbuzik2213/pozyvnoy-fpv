class_name Vehicle
extends CharacterBody3D
## Техника: едет по маршруту, маневрирует от дрона, отстреливается, горит. Мирные машины тормозят и уезжают.

const KINDS := {
	"t80": {"name": "Т-80", "hp": 2.4, "speed": 7.0, "mil": true, "gun": false, "xp": 120},
	"t72": {"name": "Т-72", "hp": 2.2, "speed": 6.5, "mil": true, "gun": false, "xp": 110},
	"mtlb": {"name": "МТ-ЛБ", "hp": 1.2, "speed": 9.0, "mil": true, "gun": true, "xp": 70},
	"btr80": {"name": "БТР-80", "hp": 1.1, "speed": 11.0, "mil": true, "gun": true, "xp": 80},
	"btr70": {"name": "БТР-70", "hp": 1.0, "speed": 11.0, "mil": true, "gun": true, "xp": 75},
	"m777": {"name": "Гаубица", "hp": 0.8, "speed": 0.0, "mil": true, "gun": false, "xp": 100},
	"uaz": {"name": "УАЗ", "hp": 0.5, "speed": 13.0, "mil": true, "gun": true, "xp": 40},
	"kamaz": {"name": "КамАЗ", "hp": 0.6, "speed": 11.0, "mil": true, "gun": false, "xp": 50},
	"rab": {"name": "РЭБ", "hp": 0.6, "speed": 0.0, "mil": true, "gun": false, "xp": 140},
	"pitbike": {"name": "Питбайк", "hp": 0.15, "speed": 14.0, "mil": true, "gun": false, "xp": 35, "rider": Vector3(0, 0.92, 0.16)},
	"moto": {"name": "Мотоцикл", "hp": 0.2, "speed": 15.0, "mil": true, "gun": false, "xp": 40, "rider": Vector3(0, 0.86, 0.24)},
	"atv": {"name": "Квадроцикл", "hp": 0.25, "speed": 12.0, "mil": true, "gun": false, "xp": 45, "rider": Vector3(0, 0.90, 0.22)},
	"pickup": {"name": "Пикап", "hp": 0.4, "speed": 13.0, "mil": true, "gun": true, "xp": 45},
	"pickup_civ": {"name": "Пикап", "hp": 0.4, "speed": 10.0, "mil": false, "gun": false, "xp": 0},
	"vaz": {"name": "Жигули", "hp": 0.3, "speed": 11.0, "mil": false, "gun": false, "xp": 0},
	"lada": {"name": "Жигули", "hp": 0.3, "speed": 13.0, "mil": false, "gun": false, "xp": 0},
	"kamaz_civ": {"name": "Грузовик", "hp": 0.6, "speed": 9.0, "mil": false, "gun": false, "xp": 0},
	"bus_civ": {"name": "Автобус", "hp": 0.7, "speed": 8.0, "mil": false, "gun": false, "xp": 0},
	"van_civ": {"name": "Легковая под чехлом", "hp": 0.4, "speed": 10.0, "mil": false, "gun": false, "xp": 0},
	"ural": {"name": "Тентованный", "hp": 0.6, "speed": 11.0, "mil": true, "gun": false, "xp": 50},
	"fuel": {"name": "Топливозаправщик", "hp": 0.35, "speed": 9.0, "mil": true, "gun": false, "xp": 90},
	"gunbus": {"name": "Пикап с пулемётом", "hp": 0.4, "speed": 14.0, "mil": true, "gun": true, "xp": 60},
	"zu": {"name": "Зенитка на КамАЗе", "hp": 0.6, "speed": 9.0, "mil": true, "gun": true, "xp": 110},
	"uaz_civ": {"name": "УАЗ", "hp": 0.5, "speed": 10.0, "mil": false, "gun": false, "xp": 0},
}

var kind := "kamaz"
var team := "civ"
var enemy := false
var info: Dictionary
var hp := 1.0
var dead := false
var marked := false
var world: World
var flight: Node
var path := PackedVector2Array()
var lane := 0.0
var _i := 0
var _dir := 1
var _v := 0.0
var _seen := 0.0
var _cool := 0.0
var _burst := 0
var _t := 0.0
var _size := Vector3(3, 2, 6)
var _model: Node3D
var _think := 0.0
var _vis := false
var _rider: Node3D
var _seat := Vector3.ZERO
var _lean := 0.0

func setup(w: World, f: Node, k: String, p: PackedVector2Array, start: int, dir := 1) -> void:
	world = w
	flight = f
	kind = k
	info = KINDS[k]
	hp = info["hp"]
	path = p
	_i = start
	_dir = dir
	for r in w.routes.size():
		if p.size() > 1 and w.routes[r].size() == p.size() and w.routes[r][0] == p[0] and w.routes[r][1] == p[1]:
			route = r

func _ready() -> void:
	add_to_group("hit")
	add_to_group("vehicle")
	collision_layer = 4
	collision_mask = 0
	var mn: String = {"ural": "kamaz", "fuel": "kamaz", "zu": "kamaz", "rab": "kamaz", "gunbus": "pickup", "pickup_civ": "pickup_red", "van_civ": "vaz"}.get(kind, kind.trim_suffix("_civ"))
	_model = Mats.scene(mn)
	add_child(_model)
	var a := AABB()
	var first := true
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var b := mi.get_aabb()
		a = b if first else a.merge(b)
		first = false
		mi.visibility_range_end = 520.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if Game.quality == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if kind.ends_with("_civ") and kind != "pickup_civ":
			_tint(mi, Color(0.75, 0.8, 0.9))
	if not first:
		_size = a.size
	_fit(kind)
	if kind == "rab":
		var ant := Mats.scene("antenna")
		ant.position = Vector3(0, _size.y * 0.92, 1.4)
		add_child(ant)
	if team != "civ" and Game.quality > 0:
		Team.mark(self, team, _size, _model.find_children("*", "MeshInstance3D", true, false))
	if info.has("rider"):
		var rd := Mats.scene("rider_" + team)
		rd.position = info["rider"]
		rd.rotation.y = PI
		_model.add_child(rd)
		var rg := RandomNumberGenerator.new()
		rg.seed = get_instance_id()
		Team.dress(rd, team, rg)
		var ap := rd.find_children("*", "AnimationPlayer", true, false)
		if ap.size() > 0 and (ap[0] as AnimationPlayer).has_animation("Ride"):
			(ap[0] as AnimationPlayer).play("Ride")
		_rider = rd
		_seat = rd.position
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = _size * Vector3(0.92, 0.9, 0.92)
	c.shape = s
	c.position.y = _size.y * 0.48
	add_child(c)
	if path.size() > 1 and _i < path.size():
		position = world.on(path[_i].x, path[_i].y)
	_settle(1.0)

## Надстройки: бочка, пулемёт на станке, спаренная зенитка, тент.
func _fit(k: String) -> void:
	var dark := Mats.flat(Color(0.07, 0.075, 0.06), 0.5)
	var olive := Mats.flat(Color(0.17, 0.19, 0.11), 0.85)
	match k:
		"fuel":
			_add(_tube(_size.x * 0.40, _size.z * 0.55), Vector3(0, _size.y * 0.72, _size.z * 0.17), Vector3(PI * 0.5, 0, 0), olive)
		"ural":
			var b := BoxMesh.new()
			b.size = Vector3(_size.x * 0.92, _size.y * 0.5, _size.z * 0.52)
			_add(b, Vector3(0, _size.y * 0.72, _size.z * 0.18), Vector3.ZERO, olive)
		"gunbus":
			_add(_tube(0.05, 0.9), Vector3(0, _size.y * 0.85, _size.z * 0.24), Vector3.ZERO, dark)
			_add(_tube(0.035, 1.5), Vector3(0, _size.y * 1.1, _size.z * 0.1), Vector3(PI * 0.5 + 0.15, 0, 0), dark)
		"zu":
			for e: float in [-0.22, 0.22]:
				_add(_tube(0.045, 2.6), Vector3(e, _size.y * 1.02, _size.z * 0.12), Vector3(-0.9, 0, 0), dark)
			_add(_tube(0.45, 0.5), Vector3(0, _size.y * 0.75, _size.z * 0.25), Vector3.ZERO, dark)

func _tube(r: float, l: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = l
	c.radial_segments = 14
	return c

func _add(m: Mesh, p: Vector3, r: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = p
	mi.rotation = r
	mi.visibility_range_end = 320.0
	_model.add_child(mi)

## Приказ от нейросети или местных правил.
func order(a: String) -> void:
	if dead:
		return
	match a:
		"speed": _rush = 14.0
		"detour": _detour = 25.0
		"dismount":
			if _seen > 0.5 and not info.has("rider"):
				alarm(true)

var _rush := 0.0
var _detour := 0.0
var jumped := false
var route := -1
## На перекрёстке можно свернуть: подальше от опасности или просто по делам.
func _turn_off() -> void:
	if route < 0 or (not convoy.is_empty() and _detour <= 0.0):
		return
	var key := Vector2i(route, _i)
	if not world.junc.has(key):
		return
	var ahead := _i + _dir * 6
	var bad: bool = ahead >= 0 and ahead < path.size() and flight.hot(world.on(path[ahead].x, path[ahead].y), 70.0)
	if not bad and _detour <= 0.0 and randf() > 0.4:
		return
	var l: Array = world.junc[key]
	var q: Array = l[randi() % l.size()]
	var np: PackedVector2Array = world.routes[q[0]]
	var nd := 1 if randf() < 0.5 else -1
	if int(q[1]) + nd * 4 < 0 or int(q[1]) + nd * 4 >= np.size():
		nd = -nd
	if int(q[1]) + nd < 0 or int(q[1]) + nd >= np.size():
		return
	path = np
	route = q[0]
	_i = q[1]
	_dir = nd

## Байк: дрон совсем рядом, водитель спрыгивает на ходу.
func _jump_off() -> void:
	jumped = true
	if is_instance_valid(_rider):
		_rider.queue_free()
	_rider = null
	var s := 1.0 if randf() < 0.5 else -1.0
	var r := global_transform.basis.x * s
	if enemy and flight.troops() < flight.TROOP_MAX:
		flight.bail_out(global_position + r * 1.2, r)

func _tint(mi: MeshInstance3D, c: Color) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		if m is StandardMaterial3D:
			var n := m.duplicate() as StandardMaterial3D
			n.albedo_color *= c
			mi.set_surface_override_material(i, n)

func _settle(k: float) -> void:
	position.y = world.h(position.x, position.z)
	var n := world.normal(position.x, position.z)
	var f := -Basis(Vector3.UP, rotation.y).z
	var r := f.cross(n).normalized()
	_model.global_basis = _model.global_basis.slerp(Basis(r, n, r.cross(n).normalized()).orthonormalized(), k)

var acc := 0.0
var _dist := 0.0
var _jam := 99.0
var _front: Vehicle
var convoy: Array = []
var halted := false
var crew := 0
var once := false
func tick(dt: float, range_: float) -> void:
	if dead:
		return
	_dist = range_
	_t += dt
	_cool -= dt
	_think -= dt
	var d: Drone = flight.drone
	var near := d != null and d.alive and d.armed
	var dist := global_position.distance_to(d.global_position) if near else 9999.0
	if _think <= 0.0:
		_think = 0.3
		_find_front()
		_vis = false
		if near and dist < 280.0:
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, _size.y + 0.6, 0), d.global_position, 1)
			_vis = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		_seen = clampf(_seen + (0.12 * flight.visibility if _vis and dist < 200.0 else -0.04), 0.0, 1.4)
		if _seen > 0.8 and enemy and not convoy.is_empty() and dist < 110.0 and not halted:
			# заметили дрон рядом: спешиться и отстреливаться
			if randf() < 0.25:
				alarm(true)
		if _seen > 0.8 and enemy:
			get_tree().call_group("soldier", "radio", global_position)
	_rush = maxf(_rush - dt, 0.0)
	_detour = maxf(_detour - dt, 0.0)
	if info.has("rider") and not jumped and _seen > 0.5 and dist < 16.0 and _v > 2.0:
		var to := global_position - d.global_position
		if d.linear_velocity.dot(to.normalized()) > 5.0 and randf() < dt * 1.6:
			_jump_off()
	_drive(dt, _seen > 0.8 or _rush > 0.0, dist)
	if enemy and bool(info["gun"]) and _seen > 0.8 and _vis and dist < 260.0 and _cool <= 0.0:
		if _burst <= 0:
			_burst = 7
			_cool = randf_range(1.0, 2.2)
		else:
			_burst -= 1
			_cool = 0.085
			flight.enemy_shot(global_position + Vector3(0, _size.y + 0.3, 0), 850.0, 0.030, 0.2)

## Кто впереди на этой же дороге. Ищется три раза в секунду, а не каждый кадр.
## Колонна встала: голова подбита или увидели дрон. Экипаж наружу.
func halt(dismount: bool) -> void:
	# байки не встают никогда: только газ
	if halted or dead or info.has("rider"):
		return
	halted = true
	if dismount:
		_dismount()

func _dismount() -> void:
	if crew <= 0 or not enemy:
		return
	var side := global_transform.basis.x
	var n := crew
	crew = 0
	for i in n:
		if flight.troops() >= flight.TROOP_MAX:
			return
		var s := 1.0 if i % 2 == 0 else -1.0
		var p := global_position + side * s * (_size.x * 0.5 + 0.8) + global_transform.basis.z * (_size.z * 0.3 - i * 0.9)
		flight.bail_out(p, side * s)

func alarm(dismount: bool) -> void:
	for v in convoy:
		if is_instance_valid(v):
			v.halt(dismount)

func _find_front() -> void:
	_front = null
	if path.size() < 2 or _dist > 700.0:
		return
	var f := -global_transform.basis.z
	var best := _size.z + 18.0
	for o: Vehicle in flight.vehicles:
		if o != self and is_instance_valid(o):
			var to := o.global_position - global_position
			var l := to.length()
			if l < best and f.dot(to) > l * 0.85:
				best = l
				_front = o

func _drive(dt: float, scared: bool, dist: float) -> void:
	if path.size() < 2 or float(info["speed"]) <= 0.0:
		return
	if halted or jumped:
		_v = move_toward(_v, 0.0, dt * 6.0)
		if _v > 0.1:
			position += -Basis(Vector3.UP, rotation.y).z * _v * dt
			_settle(clampf(dt * 5.0, 0, 1))
		return
	var want := float(info["speed"]) * (0.75 if not scared else 1.35)
	if not bool(info["mil"]) and dist < 40.0 and scared:
		want = float(info["speed"]) * 1.5
	if scared and info.has("rider"):
		want *= 1.2
	var next := _i + _dir
	if next < 0 or next >= path.size():
		if once:
			flight.gone(self)
			return
		_dir = -_dir
		next = _i + _dir
	var seg := (path[next] - path[_i]).normalized()
	var side := seg.orthogonal() * (-2.0 + lane)
	# под дроном военные виляют
	if scared and bool(info["mil"]):
		side += seg.orthogonal() * sin(_t * 1.9) * 3.2
	var tgt := path[next] + side
	var p := Vector2(position.x, position.z)
	if p.distance_to(path[next]) < maxf(7.0, _v * dt * 1.5):
		_i = next
		_turn_off()
	# не въезжать в машину впереди
	if is_instance_valid(_front):
		var gap := global_position.distance_to(_front.global_position)
		if gap < _size.z + 8.0:
			want = minf(want, _front._v * 0.9 if not _front.dead else 0.0)
			if _front.dead and gap < 14.0:
				tgt += seg.orthogonal() * 5.0
				want = 3.0
	var f := -global_transform.basis.z
	var dir := (tgt - p).normalized()
	var da := angle_difference(rotation.y, atan2(-dir.x, -dir.y))
	_v = move_toward(_v, want * clampf(1.0 - absf(da) * 0.7, 0.25, 1.0), dt * (2.6 if want > _v else 6.0))
	rotation.y += clampf(da, -dt * 0.95, dt * 0.95) * clampf(_v / 3.0, 0.0, 1.0)
	position += -Basis(Vector3.UP, rotation.y).z * _v * dt
	_settle(clampf(dt * 5.0, 0, 1))
	if _rider and _dist < 160.0:
		# наклон в поворот, тряска на кочках, водитель пружинит ногами
		_lean = lerpf(_lean, clampf(da * _v * 0.09, -0.5, 0.5), clampf(dt * 5.0, 0, 1))
		var bump := (sin(_t * 17.0) * 0.6 + sin(_t * 29.0 + 1.0) * 0.4) * clampf(_v / 14.0, 0.0, 1.0)
		_model.global_basis = _model.global_basis * Basis(Vector3(0, 0, 1), _lean * dt * 6.0)
		_model.position.y = absf(bump) * 0.035
		_model.rotation.x += bump * 0.012
		_rider.position = _seat + Vector3(0, absf(bump) * 0.03, 0)
		_rider.rotation.z = _lean * 0.3
	if _v > 4.0 and _dist < 180.0 and fmod(_t, 0.12) < dt:
		flight.fx.dust(global_position - f * _size.z * 0.5)

func hurt(v: float) -> void:
	if dead:
		return
	hp -= v
	_seen = 1.4
	if hp <= 0.0:
		dead = true
		_v = 0.0
		for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				if m is StandardMaterial3D:
					var n := m.duplicate() as StandardMaterial3D
					n.albedo_color = Color(0.09, 0.08, 0.075)
					n.roughness = 1.0
					n.metallic = 0.0
					mi.set_surface_override_material(i, n)
		flight.fx.burn(self, _size)
		flight.on_kill(self)
		if not convoy.is_empty():
			var lead: bool = convoy[0] == self
			if lead:
				alarm(true)
			else:
				# подбили в середине: встают те, кто сзади
				var i := convoy.find(self)
				for j in range(i + 1, convoy.size()):
					if is_instance_valid(convoy[j]):
						convoy[j].halt(true)
