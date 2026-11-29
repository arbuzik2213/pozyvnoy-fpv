class_name Mats
extends RefCounted
## Общие материалы и загрузка моделей из res://assets.

static var _m := {}
static var _mesh := {}
static var _pack := {}

static func tex(t: String, suffix: String) -> Texture2D:
	var p := "res://assets/tex/%s_%s.jpg" % [t, suffix]
	return load(p) as Texture2D if ResourceLoader.exists(p) else null

## Трипланарный PBR-материал по мировым координатам, scale — метров на плитку.
static func world(t: String, meters: float, tint := Color.WHITE) -> StandardMaterial3D:
	var k := "%s|%s|%s" % [t, meters, tint]
	if _m.has(k):
		return _m[k]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(t, "Diffuse")
	m.albedo_color = tint
	var n := tex(t, "nor_gl")
	if n:
		m.normal_enabled = true
		m.normal_texture = n
	m.roughness = 0.92
	m.metallic_specular = 0.25
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / meters
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_m[k] = m
	return m

static func flat(c: Color, rough := 0.9) -> StandardMaterial3D:
	var k := "f%s%s" % [c, rough]
	if not _m.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_m[k] = m
	return _m[k]

static func scene(n: String) -> Node3D:
	var p := "res://assets/models/%s.glb" % n
	if not ResourceLoader.exists(p):
		push_warning("нет модели " + n)
		return Node3D.new()
	if Game.autotest != "":
		printerr("LAP load ", n, " ", Time.get_ticks_msec())
	var ps: PackedScene = _pack.get(n)
	if ps == null:
		ps = load(p) as PackedScene
		_pack[n] = ps
	var r := ps.instantiate() as Node3D
	if n in ["t80", "btr70", "mtlb", "m777"]:
		for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if m:
					m.vertex_color_use_as_albedo = true
	if Game.autotest != "":
		printerr("LAP done ", n, " ", Time.get_ticks_msec())
	return r

## Первая сетка модели для MultiMesh; материалы лежат на поверхностях.
static func mesh(n: String) -> Mesh:
	if not _mesh.has(n):
		var s := scene(n)
		var a := s.find_children("*", "MeshInstance3D", true, false)
		_mesh[n] = (a[0] as MeshInstance3D).mesh if a.size() > 0 else null
		s.free()
	return _mesh[n]

static func aabb(n: String) -> AABB:
	var m := mesh(n)
	return m.get_aabb() if m else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
