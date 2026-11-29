class_name Receiver
extends Node3D
## Приёмник на столе. Ручки, кнопки и стрелка настоящие: крутятся и нажимаются пальцем.

var cam: Camera3D
var focused := false
var tune: Node3D
var volume: Node3D
var needle: MeshInstance3D
var lamp: OmniLight3D
var name_: Label3D
var mhz: Label3D
var _btn := {}          # имя -> узел
var _drag := ""
var _last := 0.0
var _scale_m: StandardMaterial3D

signal pick_file

const W := 0.40
const X0 := -0.165
const X1 := 0.165

func _b(p: Vector3, s: Vector3, m: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = s
	mi.mesh = b
	mi.material_override = m
	mi.position = p
	parent.add_child(mi)
	return mi

func _cyl(p: Vector3, r: float, h: float, m: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r * 0.94
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 40
	mi.mesh = c
	mi.material_override = m
	mi.rotation.x = PI * 0.5
	mi.position = p
	parent.add_child(mi)
	return mi

func _txt(s: String, p: Vector3, px: float, c: Color, parent: Node3D = self) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font_size = 64
	l.pixel_size = px / 64.0
	l.modulate = c
	l.outline_size = 0
	l.position = p
	l.shaded = false
	parent.add_child(l)
	return l

func _ready() -> void:
	var body := Mats.flat(Color(0.115, 0.125, 0.085), 0.7)
	var edge := Mats.flat(Color(0.05, 0.055, 0.04), 0.8)
	var face := Mats.flat(Color(0.16, 0.165, 0.12), 0.75)
	var blk := Mats.flat(Color(0.018, 0.018, 0.018), 0.5)
	var met := Mats.flat(Color(0.34, 0.34, 0.32), 0.35)
	_b(Vector3(0, 0.12, -0.07), Vector3(W, 0.24, 0.15), body)
	_b(Vector3(0, 0.12, 0.008), Vector3(W - 0.02, 0.22, 0.006), face)
	for x in [-1.0, 1.0]:
		_b(Vector3(x * W * 0.5, 0.12, -0.07), Vector3(0.016, 0.25, 0.165), edge)
		_b(Vector3(x * 0.13, 0.27, -0.07), Vector3(0.014, 0.06, 0.02), met)
		for y in [0.02, 0.22]:
			_cyl(Vector3(x * 0.183, y, 0.012), 0.004, 0.004, met, self)
	_b(Vector3(0, 0.30, -0.07), Vector3(0.28, 0.02, 0.026), blk)
	# шкала под стеклом
	_scale_m = StandardMaterial3D.new()
	_scale_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scale_m.albedo_color = Color(0.13, 0.11, 0.07)
	_b(Vector3(0, 0.186, 0.011), Vector3(W - 0.045, 0.066, 0.004), _scale_m)
	for k in 101:
		var x := lerpf(X0, X1, k / 100.0)
		var big := k % 10 == 0
		_b(Vector3(x, 0.160 + (0.006 if big else 0.003), 0.0135), Vector3(0.0011 if big else 0.0006, 0.012 if big else 0.006, 0.0006), Mats.flat(Color(0.75, 0.62, 0.36)))
		if big:
			_txt(str(88 + int(k / 5.0)), Vector3(x, 0.181, 0.0142), 0.013, Color(0.95, 0.80, 0.50))
	name_ = _txt("", Vector3(-0.05, 0.204, 0.0142), 0.016, Color(1.0, 0.86, 0.55))
	mhz = _txt("", Vector3(0.135, 0.204, 0.0142), 0.015, Color(1.0, 0.86, 0.55))
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(0.95, 0.16, 0.06)
	needle = _b(Vector3(0, 0.186, 0.0148), Vector3(0.0016, 0.060, 0.0008), red)
	# динамик
	_cyl(Vector3(-0.118, 0.078, 0.010), 0.062, 0.006, blk, self)
	for k in 13:
		var y := lerpf(0.024, 0.132, k / 12.0)
		var half := sqrt(maxf(0.0, 0.0036 - pow(y - 0.078, 2.0)))
		if half > 0.006:
			_b(Vector3(-0.118, y, 0.0145), Vector3(half * 2.0, 0.0032, 0.003), face)
	tune = _knob(Vector3(0.042, 0.088, 0.012), 0.047)
	volume = _knob(Vector3(0.150, 0.098, 0.012), 0.030)
	_txt("НАСТРОЙКА", Vector3(0.042, 0.032, 0.0125), 0.0095, Color(0.62, 0.60, 0.48))
	_txt("ГРОМКОСТЬ", Vector3(0.150, 0.060, 0.0125), 0.0085, Color(0.62, 0.60, 0.48))
	for a in [["power", 0.105, "ВКЛ"], ["next", 0.138, "ПЕСНЯ"], ["mp3", 0.171, "+ MP3"]]:
		var n := Node3D.new()
		n.position = Vector3(a[1], 0.036, 0.012)
		add_child(n)
		_b(Vector3(0, 0, 0.004), Vector3(0.026, 0.014, 0.010), Mats.flat(Color(0.55, 0.22, 0.08), 0.5) if a[0] == "power" else blk, n)
		_txt(a[2], Vector3(0, -0.015, 0.001), 0.0075, Color(0.70, 0.67, 0.54), n)
		_btn[a[0]] = n
	# антенна
	var an := _cyl(Vector3(0.17, 0.44, -0.11), 0.0025, 0.42, met, self)
	an.rotation = Vector3(0, 0, -0.32)
	an.position.x = 0.235
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0, 0.19, 0.09)
	lamp.light_color = Color(1.0, 0.75, 0.40)
	lamp.omni_range = 0.45
	add_child(lamp)

func _knob(p: Vector3, r: float) -> Node3D:
	var n := Node3D.new()
	n.position = p
	add_child(n)
	_cyl(Vector3(0, 0, 0.004), r * 1.12, 0.008, Mats.flat(Color(0.30, 0.30, 0.28), 0.35), n)
	_cyl(Vector3(0, 0, 0.018), r, 0.028, Mats.flat(Color(0.022, 0.022, 0.022), 0.45), n)
	for k in 32:
		var t := k * TAU / 32.0
		var rib := _b(Vector3(cos(t) * r, sin(t) * r, 0.018), Vector3(0.0032, 0.003, 0.026), Mats.flat(Color(0.03, 0.03, 0.03), 0.6), n)
		rib.rotation.z = t
	_cyl(Vector3(0, 0, 0.033), r * 0.72, 0.004, Mats.flat(Color(0.10, 0.10, 0.095), 0.3), n)
	_b(Vector3(0, r * 0.45, 0.0355), Vector3(0.003, r * 0.5, 0.002), Mats.flat(Color(0.95, 0.60, 0.15)), n)
	return n

func _process(dt: float) -> void:
	var t := Game.tuner
	needle.position.x = lerpf(X0, X1, (t.freq - 88.0) / 20.0)
	tune.rotation.z = -(t.freq - 98.0) / 1.3
	volume.rotation.z = -(t.vol - 0.5) * 5.0
	_scale_m.albedo_color = _scale_m.albedo_color.lerp(Color(0.30, 0.21, 0.09) if t.on else Color(0.05, 0.045, 0.035), clampf(dt * 6.0, 0, 1))
	lamp.light_energy = 0.55 if t.on else 0.0
	name_.text = tr(t.title()) if t.on else ""
	mhz.text = "%.1f" % t.freq
	_btn["power"].position.z = 0.008 if t.on else 0.012

func at(n: Node3D) -> Vector2:
	return cam.unproject_position(n.global_position)

func px(n: Node3D, r: float) -> float:
	return at(n).distance_to(cam.unproject_position(n.global_position + cam.global_basis.x * r))

## Попал ли палец по приёмнику на общем плане.
func hit(p: Vector2) -> bool:
	var c := cam.unproject_position(to_global(Vector3(0, 0.13, 0)))
	var e := cam.unproject_position(to_global(Vector3(W * 0.5, 0.13, 0)))
	var r := c.distance_to(e)
	return absf(p.x - c.x) < r * 1.15 and absf(p.y - c.y) < r * 0.9

func press(p: Vector2) -> void:
	_drag = ""
	for k in _btn:
		if at(_btn[k]).distance_to(p) < px(_btn[k], 0.019):
			var t := create_tween()
			t.tween_property(_btn[k], "position:z", 0.006, 0.06)
			t.tween_property(_btn[k], "position:z", 0.012, 0.10)
			match k:
				"power":
					Game.tuner.set_on(not Game.tuner.on)
					Game.save()
				"next":
					if Game.tuner.on and Game.tuner._cur >= 0:
						Game.tuner._play(1)
				"mp3": pick_file.emit()
			return
	for a in [["tune", tune, 0.066], ["vol", volume, 0.046]]:
		if at(a[1]).distance_to(p) < px(a[1], a[2]):
			_drag = a[0]
			_last = (p - at(a[1])).angle()

func drag(p: Vector2) -> void:
	if _drag == "":
		return
	var n: Node3D = tune if _drag == "tune" else volume
	var v := p - at(n)
	if v.length() < 6.0:
		return
	var d := angle_difference(_last, v.angle())
	_last = v.angle()
	if _drag == "tune":
		Game.tuner.freq = clampf(Game.tuner.freq + d * 1.3, 88.0, 108.0)
	else:
		Game.tuner.vol = clampf(Game.tuner.vol + d * 0.2, 0.0, 1.0)

func release() -> void:
	if _drag != "":
		_drag = ""
		Game.save()
