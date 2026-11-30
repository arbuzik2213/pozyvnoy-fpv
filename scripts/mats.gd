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

## Штукатурка и бетон внутри домов: чуть светится сама, иначе в комнатах без ламп чёрная дыра.
static func inner(c: Color, t := "grey_plaster_02") -> StandardMaterial3D:
	var k := "i%s%s" % [t, c]
	if not _m.has(k):
		var m := (world(t, 2.6, c) as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.emission_enabled = true
		m.emission = c * 0.5
		m.emission_energy_multiplier = 0.12
		_m[k] = m
	return _m[k]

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
		if n.begins_with("pine") and not n.ends_with("_far") and _mesh[n] != null:
			for i in (_mesh[n] as Mesh).get_surface_count():
				var pm := (_mesh[n] as Mesh).surface_get_material(i) as StandardMaterial3D
				if pm:
					pm.albedo_color = Color(0.42, 0.50, 0.36)
					pm.roughness = 1.0
					pm.metallic_specular = 0.0
					pm.normal_enabled = false
		if n.ends_with("_far") and _mesh[n] != null:
			_mesh[n] = _lit(_mesh[n])
	return _mesh[n]

static func house(n: String) -> void:
	if not _mesh.has(n):
		_mesh[n] = House.make(int(n.get_slice("_", 1)))
		_mesh[n + "_lo"] = House.make(int(n.get_slice("_", 1)), true)

static func aabb(n: String) -> AABB:
	var m := mesh(n)
	if m and n.begins_with("khata"):
		# подземный цоколь не должен раздувать коробку
		var a := m.get_aabb()
		return AABB(Vector3(a.position.x, 0, a.position.z), Vector3(a.size.x, a.end.y, a.size.z))
	return m.get_aabb() if m else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))

## Дальний силуэт: нормали вверх, чтобы свет неба ложился ровно.
static func _lit(src: Mesh) -> Mesh:
	var a := src.surface_get_arrays(0)
	var nr := PackedVector3Array()
	nr.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	nr.fill(Vector3.UP)
	a[Mesh.ARRAY_NORMAL] = nr
	a[Mesh.ARRAY_TANGENT] = null
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/far_tree.gdshader")
	m.set_shader_parameter("tex", (src.surface_get_material(0) as StandardMaterial3D).albedo_texture)
	m.set_shader_parameter("snow", float(Game.MAPS[Game.map]["snow"]))
	m.set_shader_parameter("near_d", [55.0, 85.0, 130.0][Game.quality])
	var o := ArrayMesh.new()
	o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	o.surface_set_material(0, m)
	return o

## Сменилась карта: то, что зависит от сезона, пересобрать.
static func reset_season() -> void:
	for k in _mesh.keys():
		if str(k).ends_with("_far"):
			_mesh.erase(k)
