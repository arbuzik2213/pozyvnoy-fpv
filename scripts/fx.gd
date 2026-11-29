class_name Fx
extends Node3D
## Взрывы, дым, пыль, трассеры, дождь.

var _puff: ImageTexture
var _dust: Array[GPUParticles3D] = []
var _di := 0
var _tr: Array = []
var _rain: GPUParticles3D

func _ready() -> void:
	_puff = _make_puff()
	for i in 10:
		var p := _parts(10, 1.6, Color(0.45, 0.4, 0.33, 0.35), 0.6, 2.6, Vector3(0, 0.8, 0), 1.2)
		p.one_shot = true
		p.emitting = false
		add_child(p)
		_dust.append(p)

func _make_puff() -> ImageTexture:
	var im := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.frequency = 0.06
	n.fractal_octaves = 4
	for y in 64:
		for x in 64:
			var r := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var v := n.get_noise_2d(x, y)
			var a := clampf((1.0 - r) * 1.5 + v * 0.9 - 0.15, 0.0, 1.0) * clampf((1.0 - r) * 4.0, 0.0, 1.0)
			var c := 0.75 + v * 0.45
			im.set_pixel(x, y, Color(c, c, c, a))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _mat(add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _puff
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if add else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

func _parts(n: int, life: float, c: Color, s0: float, s1: float, vel: Vector3, spread: float, add := false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 120, 80))
	var pm := ParticleProcessMaterial.new()
	pm.direction = vel.normalized() if vel.length() > 0 else Vector3.UP
	pm.spread = 180.0 if vel.length() < 0.1 else 40.0
	pm.initial_velocity_min = vel.length() * 0.4 + spread * 0.2
	pm.initial_velocity_max = vel.length() + spread
	pm.gravity = Vector3(0, 0.2, 0)
	pm.damping_min = 0.6
	pm.damping_max = 1.2
	pm.angle_min = -180
	pm.angle_max = 180
	pm.angular_velocity_min = -25
	pm.angular_velocity_max = 25
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	var cu := Curve.new()
	cu.max_value = maxf(s0, s1)
	cu.add_point(Vector2(0, s0))
	cu.add_point(Vector2(1, s1))
	var ct := CurveTexture.new()
	ct.curve = cu
	pm.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, c)
	g.set_color(1, Color(c.r, c.g, c.b, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = _mat(add)
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func _burst(p: GPUParticles3D, pos: Vector3) -> void:
	p.one_shot = true
	p.explosiveness = 0.95
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 1.0).timeout.connect(p.queue_free)

func boom(pos: Vector3, k: float) -> void:
	_burst(_parts(14, 0.45, Color(1.0, 0.62, 0.2, 0.9), 1.0 * k, 4.5 * k, Vector3.ZERO, 9.0 * k, true), pos)
	_burst(_parts(26, 4.5, Color(0.13, 0.12, 0.11, 0.85), 1.5 * k, 7.0 * k, Vector3(0, 5, 0), 5.0 * k), pos)
	_burst(_parts(20, 2.2, Color(0.30, 0.25, 0.19, 0.8), 0.8 * k, 3.0 * k, Vector3(0, 11, 0), 6.0), pos)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.35)
	l.light_energy = 9.0
	l.omni_range = 26.0 * k
	add_child(l)
	l.global_position = pos + Vector3(0, 1, 0)
	var t := create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.35)
	t.tween_callback(l.queue_free)

func burn(n: Node3D, size: Vector3) -> void:
	var f := _parts(16, 0.7, Color(1.0, 0.45, 0.1, 0.7), 1.6, 0.3, Vector3(0, 3, 0), 1.0, true)
	var s := _parts(34, 7.0, Color(0.05, 0.048, 0.045, 0.8), 1.4, 8.0, Vector3(0.8, 5.0, 0.3), 1.2)
	for p in [f, s]:
		n.add_child(p)
		p.position = Vector3(0, size.y * 0.7, 0)

func dust(pos: Vector3) -> void:
	var p := _dust[_di]
	_di = (_di + 1) % _dust.size()
	p.global_position = pos
	p.restart()

func tracer(a: Vector3, b: Vector3) -> void:
	var mi: MeshInstance3D
	for m: MeshInstance3D in _tr:
		if not m.visible:
			mi = m
			break
	if mi == null:
		if _tr.size() > 24:
			return
		mi = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, 5.0)
		mi.mesh = bm
		var mt := StandardMaterial3D.new()
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mt.albedo_color = Color(2.2, 1.5, 0.5)
		mi.material_override = mt
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_tr.append(mi)
	mi.visible = true
	mi.global_position = a
	if a.distance_to(b) > 0.5:
		mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.98 else Vector3.RIGHT)
	var t := create_tween()
	t.tween_property(mi, "global_position", b, a.distance_to(b) / 600.0)
	t.tween_callback(mi.hide)

func rain(cam: Camera3D, k: float) -> void:
	_rain = _parts(int(500 * k), 0.7, Color(0.75, 0.8, 0.85, 0.28), 1.0, 1.0, Vector3(0, -24, 0), 0.0)
	var pm := _rain.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 4, 16)
	pm.spread = 2.0
	pm.damping_min = 0
	pm.damping_max = 0
	pm.angle_min = 0
	pm.angle_max = 0
	pm.angular_velocity_min = 0
	pm.angular_velocity_max = 0
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.55)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	_rain.draw_pass_1 = q
	_rain.local_coords = false
	_rain.set_as_top_level(true)
	cam.add_child(_rain)

func _process(_dt: float) -> void:
	if _rain and _rain.get_parent() is Camera3D:
		_rain.global_position = (_rain.get_parent() as Camera3D).global_position + Vector3(0, 8, 0)
