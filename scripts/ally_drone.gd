class_name AllyDrone
extends Node3D
## Свой дрон в небе: летит по кругу, время от времени пикирует и возвращается. Только для вида и звука боя.

var flight: Node
var c := Vector2.ZERO
var r := 100.0
var _a := 0.0
var _dive := 20.0
var _m: Node3D

func setup(f: Node, p: Vector2, rad: float) -> void:
	flight = f
	c = p
	r = rad
	_a = randf() * TAU
	_dive = randf_range(12, 50)

func _ready() -> void:
	_m = Mats.scene("fpv")
	_m.scale = Vector3.ONE * 2.6
	add_child(_m)
	for mi: MeshInstance3D in _m.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 420.0

func _process(dt: float) -> void:
	_a += dt * 11.0 / r
	_dive -= dt
	if _dive < -6.0:
		_dive = randf_range(25, 60)
	var k := sin(clampf(-_dive / 6.0, 0.0, 1.0) * PI)
	var p := Vector3(c.x + cos(_a) * r, 0, c.y + sin(_a) * r)
	p.y = flight.world.h(p.x, p.z) + 46.0 - k * 34.0
	if position != Vector3.ZERO and p.distance_to(position) > 0.01:
		rotation = Vector3(-0.2, atan2(position.x - p.x, position.z - p.z), 0.12)
	position = p
