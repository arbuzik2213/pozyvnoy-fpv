class_name Chicken
extends Node3D
## Курица: клюёт, семенит, с кудахтаньем разбегается от дрона, подлетая на крыльях.

var world: World
var flight: Node
var home_pos := Vector3.ZERO
var _goal := Vector3.ZERO
var _wait := 0.0
var _t := 0.0
var _panic := 0.0
var _hop := 0.0
var _m: Node3D
var acc := 0.0

func setup(w: World, f: Node, p: Vector3) -> void:
	world = w
	flight = f
	position = p
	home_pos = p
	_goal = p
	_t = randf() * 10.0

func _ready() -> void:
	_m = Mats.scene("chicken")
	add_child(_m)
	for mi: MeshInstance3D in _m.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 110.0

func tick(dt: float, _d: float) -> void:
	_t += dt
	_wait -= dt
	_panic = maxf(_panic - dt, 0.0)
	var d: Drone = flight.drone
	if d != null and d.armed and d.alive and global_position.distance_to(d.global_position) < 16.0:
		if _panic <= 0.0:
			_hop = 0.5
		_panic = 2.5
		var a := global_position - d.global_position
		a.y = 0
		_goal = global_position + a.normalized().rotated(Vector3.UP, sin(_t * 3.0)) * 6.0
	elif _wait <= 0.0:
		_wait = randf_range(1.5, 6.0)
		_goal = home_pos + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
	var to := _goal - global_position
	to.y = 0
	var sp := 4.2 if _panic > 0.0 else 0.55
	var moving := to.length() > 0.3
	if moving:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), clampf(dt * 8.0, 0, 1))
		position += to.normalized() * sp * dt
	_hop = maxf(_hop - dt, 0.0)
	if _panic > 0.0 and _hop <= 0.0 and randf() < dt * 1.5:
		_hop = 0.5
	position.y = world.h(position.x, position.z) + sin(_hop / 0.5 * PI) * 0.7
	# шаг: покачивание и кивки, на месте клюёт
	if moving:
		var w := _t * (22.0 if _panic > 0.0 else 10.0)
		_m.rotation = Vector3(sin(w) * 0.10, 0, sin(w * 0.5) * 0.09)
		_m.position.y = absf(sin(w)) * 0.02
	else:
		var peck := maxf(sin(_t * 1.1), 0.0)
		_m.rotation = Vector3(-peck * 0.7 * absf(sin(_t * 7.0)), 0, 0)
	if _hop > 0.0:
		_m.rotation.z = sin(_t * 55.0) * 0.25

func hurt() -> void:
	queue_free()
