class_name FoeDrone
extends AnimatableBody3D
## Чужой разведчик: кружит над районом, от погони уходит. Сбить можно тараном или взрывом рядом.

var flight: Node
var world: World
var center := Vector3.ZERO
var radius := 160.0
var dead := false
var acc := 0.0
var _a := 0.0
var _v := Vector3.ZERO
var _flee := 0.0
var _props: Array[MeshInstance3D] = []

func setup(f: Node, c: Vector2, r: float) -> void:
	flight = f
	world = f.world
	center = Vector3(c.x, 0, c.y)
	radius = r
	_a = randf() * TAU

func _ready() -> void:
	add_to_group("hit")
	sync_to_physics = false
	collision_layer = 4
	collision_mask = 0
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 1.1
	c.shape = s
	add_child(c)
	var m := Mats.scene("fpv")
	m.scale = Vector3.ONE * 3.2
	add_child(m)
	global_position = _spot()

func _spot() -> Vector3:
	var p := center + Vector3(cos(_a), 0, sin(_a)) * radius
	p.y = world.h(p.x, p.z) + 42.0 + sin(_a * 3.0) * 8.0
	return p

func tick(dt: float, dist: float) -> void:
	if dead:
		return
	_a += dt * 9.0 / radius
	var want := (_spot() - global_position).limit_length(11.0)
	var d: Drone = flight.drone
	if d.alive and d.armed and dist < 45.0:
		# уходит вбок от преследователя, но медленнее ударного дрона
		_flee = 1.5
	if _flee > 0.0:
		_flee -= dt
		var away := (global_position - d.global_position).normalized()
		want = (away + away.cross(Vector3.UP) * sin(_a * 40.0)).normalized() * 15.0
		want.y = clampf(want.y, -3.0, 3.0)
		if global_position.y < world.h(global_position.x, global_position.z) + 14.0:
			want.y = 4.0
	_v = _v.lerp(want, clampf(dt * 1.6, 0, 1))
	global_position += _v * dt
	if Vector2(_v.x, _v.z).length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-_v.x, -_v.z), clampf(dt * 3.0, 0, 1))
	rotation.x = lerpf(rotation.x, -_v.length() * 0.018, clampf(dt * 3.0, 0, 1))

func hurt(_p: float) -> void:
	if dead:
		return
	dead = true
	collision_layer = 0
	remove_from_group("hit")
	flight.fx.boom(global_position, 0.6)
	flight.on_foe_drone(self)
	var t := create_tween().set_parallel()
	t.tween_property(self, "global_position", world.on(global_position.x + _v.x, global_position.z + _v.z, 0.2), 1.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_property(self, "rotation", rotation + Vector3(7, 9, 5), 1.6)
