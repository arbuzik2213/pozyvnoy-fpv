class_name Shell
extends Node3D
## Столкновения дома. Издали одна коробка, вблизи настоящие стены, проёмы и перекрытия: можно влететь в окно.

static var _shapes := {}
var boxes: Array = []          # [центр, размер, поворот]
var coarse: Array = []         # [центр, размер]
var reach := 40.0
var fine := false
var _a := RID()
var _b := RID()

static func shape(s: Vector3) -> BoxShape3D:
	var k := Vector3i((s * 50.0).round()).clamp(Vector3i.ONE * 2, Vector3i.ONE * 100000)
	if not _shapes.has(k):
		var b := BoxShape3D.new()
		b.margin = 0.01
		b.size = Vector3(k) / 50.0
		_shapes[k] = b
	return _shapes[k]

func _body(list: Array) -> RID:
	var r := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(r, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(r, 1)
	PhysicsServer3D.body_set_collision_mask(r, 0)
	for q in list:
		var bs: Basis = q[2] if q.size() > 2 else Basis.IDENTITY
		PhysicsServer3D.body_add_shape(r, shape(q[1]).get_rid(), Transform3D(bs, q[0]))
	PhysicsServer3D.body_set_state(r, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	PhysicsServer3D.body_attach_object_instance_id(r, get_instance_id())
	return r

func _ready() -> void:
	_a = _body(coarse)
	PhysicsServer3D.body_set_space(_a, get_world_3d().space)

func detail(on: bool) -> void:
	if on == fine or boxes.is_empty():
		return
	fine = on
	if on and not _b.is_valid():
		_b = _body(boxes)
	var sp := get_world_3d().space
	PhysicsServer3D.body_set_space(_a, RID() if on else sp)
	if _b.is_valid():
		PhysicsServer3D.body_set_space(_b, sp if on else RID())

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for r in [_a, _b]:
			if r.is_valid():
				PhysicsServer3D.free_rid(r)
