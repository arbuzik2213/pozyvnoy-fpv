class_name Team
extends RefCounted
## Опознавание: повязки на руках и шлемах, знаки на технике.

const BANDS := {"ru": [Color(0.86, 0.34, 0.03), Color(0.82, 0.80, 0.76)], "ua": [Color(0.16, 0.50, 0.12), Color(0.10, 0.52, 0.66)]}
static var _tex := {}

static func band_mat(c: Color) -> StandardMaterial3D:
	var m := Mats.flat(c, 0.95)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Повязка висит на кости и повторяет анимацию руки или головы.
static func dress(model: Node3D, team: String, rng: RandomNumberGenerator) -> void:
	var sk := model.find_children("*", "Skeleton3D", true, false)
	if sk.is_empty():
		return
	var s := sk[0] as Skeleton3D
	var c: Color = BANDS[team][rng.randi() % 2]
	var r := rng.randf()
	if r < 0.8:
		_ring(s, "LeftArm", c, 0.074, 0.09, 0.45)
	if r > 0.2:
		_ring(s, "RightArm", c, 0.074, 0.09, 0.45)
	if rng.randf() < 0.5:
		_ring(s, "Head", c, 0.128, 0.035, 0.0)
	if rng.randf() < 0.3:
		_ring(s, "RightLeg", c, 0.085, 0.07, 0.25)

static func _ring(s: Skeleton3D, part: String, c: Color, rad: float, h: float, at: float) -> void:
	for i in s.get_bone_count():
		var n := s.get_bone_name(i).replace("mixamorig:", "").replace("mixamorig_", "").get_slice("_", 0)
		if n != part:
			continue
		var rest := s.get_bone_global_rest(i)
		var off := Vector3.ZERO
		var dir := Vector3.UP
		if part == "Head":
			off = rest.basis.inverse() * Vector3(0, 0.145, 0.012)
			dir = (rest.basis.inverse() * Vector3.UP).normalized()
		else:
			var ch := s.get_bone_children(i)
			if ch.is_empty():
				return
			off = s.get_bone_rest(ch[0]).origin * at
			dir = s.get_bone_rest(ch[0]).origin.normalized()
		var a := BoneAttachment3D.new()
		s.add_child(a)
		a.bone_name = s.get_bone_name(i)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = rad
		cm.bottom_radius = rad
		cm.height = h
		cm.radial_segments = 12
		cm.rings = 1
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		mi.material_override = band_mat(c)
		var q := Basis(Quaternion(Vector3.UP, dir)) if dir.distance_to(Vector3.DOWN) > 0.01 else Basis(Vector3.RIGHT, PI)
		mi.transform = Transform3D(q, off)
		mi.visibility_range_end = 140.0
		a.add_child(mi)
		return

static func mark_tex(team: String) -> ImageTexture:
	if _tex.has(team):
		return _tex[team]
	var im := Image.create(96, 64, true, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.frequency = 0.16
	for y in 64:
		for x in 96:
			var c := Color(0, 0, 0, 0)
			var p := Vector2(x - 48, y - 32)
			if team == "ru":
				# ромб с чертой
				var dm := absf(p.x) * 0.8 + absf(p.y)
				if (dm < 29.0 and dm > 20.0) or (absf(p.y) < 3.5 and absf(p.x) < 22.0):
					c = Color(0.90, 0.40, 0.06, 0.94)
			else:
				# кольцо с треугольником
				var r := p.length()
				if (r < 30.0 and r > 23.0) or (p.y < 12.0 and p.y > -16.0 and absf(p.x) < (p.y + 16.0) * 0.55):
					c = Color(0.82, 0.86, 0.80, 0.94)
			var v := n.get_noise_2d(x, y)
			if c.a > 0.0:
				c = c.darkened(clampf(v * 0.4 + 0.12, 0, 0.5))
				c.a *= 0.0 if v > 0.42 else 1.0
			im.set_pixel(x, y, c)
	im.generate_mipmaps()
	_tex[team] = ImageTexture.create_from_image(im)
	return _tex[team]

## Знаки на оба борта и крышу (Decal ложится на форму корпуса).
static func mark(v: Node3D, team: String, size: Vector3, meshes: Array) -> void:
	for m: MeshInstance3D in meshes:
		m.layers |= 2
	for k in 3:
		var d := Decal.new()
		d.texture_albedo = mark_tex(team)
		d.cull_mask = 2
		var w := clampf(size.z * 0.22, 0.5, 1.5)
		if k == 2:
			d.size = Vector3(w, size.y * 0.8, w * 0.66)
			d.position = Vector3(0, size.y * 0.9, size.z * 0.1)
		else:
			var sx := 1.0 if k == 0 else -1.0
			d.size = Vector3(w, size.x * 0.55, w * 0.66)
			# ось Y декали смотрит наружу борта, верх картинки вверх
			d.basis = Basis(Vector3(0, 0, -sx), Vector3(sx, 0, 0), Vector3(0, -1, 0))
			d.position = Vector3(sx * size.x * 0.5, size.y * 0.58, size.z * 0.05)
		d.distance_fade_enabled = true
		d.distance_fade_begin = 130.0
		d.distance_fade_length = 30.0
		v.add_child(d)
