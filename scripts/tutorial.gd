class_name Tutorial
extends Node
## Обучение прямо в полёте: одно действие за раз, с подсветкой нужного стика или кнопки.

const STEPS := [
	["Нажми «Взлёт» справа вверху. Дрон сам поднимется и зависнет.", "takeoff", "tu_1"],
	["Левый стик вверх. Поднимись до 15 метров.", "up", "tu_2"],
	["Левый стик вправо или влево. Развернись на месте.", "turn", "tu_3"],
	["Правый стик вверх. Лети вперёд.", "fwd", "tu_4"],
	["Отпусти оба стика. Дрон сам остановится.", "stop", "tu_5"],
	["Долети до жёлтого круга. Далеко он или близко, написано сверху.", "gate", "tu_6"],
	["Последнее. Врежься в оранжевую бочку: сверху подойди и левым стиком вниз.", "hit", "tu_7"],
	["Готово, ты умеешь летать. Дальше карта открыта, лети куда хочешь.", "done", "tu_8"],
]
var f: Node
var i := -1
var _t := 0.0
var _yaw0 := 0.0
var _turn := 0.0
var _gate: MeshInstance3D
var _barrel: StaticBody3D
var _pos0 := Vector3.ZERO
var _lbl: Label

func start(flight: Node) -> void:
	f = flight
	_lbl = Ui.label("", 25, Color(1, 0.98, 0.9))
	_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_lbl.offset_left = -330
	_lbl.offset_right = 330
	_lbl.offset_top = 150
	_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl.add_theme_stylebox_override("normal", Ui.box(Color(0.04, 0.04, 0.03, 0.78), Ui.ACC, 4, 16))
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f._hud.add_child(_lbl)
	var skip := Ui.button("Пропустить обучение", func() -> void: finish())
	skip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	skip.offset_left = -120
	skip.offset_right = 120
	skip.offset_top = -58
	skip.offset_bottom = -14
	skip.name = "Skip"
	f._hud.add_child(skip)
	_next()

func _next() -> void:
	i += 1
	if i >= STEPS.size():
		finish()
		return
	_t = 0.0
	_turn = 0.0
	_lbl.text = STEPS[i][0]
	f.sound.say([STEPS[i][2]])
	_yaw0 = f.drone.rotation.y
	_pos0 = f.drone.global_position
	f.sticks.hint = {"up": "lu", "turn": "lr", "fwd": "ru", "gate": "ru", "hit": "ld"}.get(STEPS[i][1], "")
	match STEPS[i][1]:
		"gate":
			var d := -Basis(Vector3.UP, f.drone.global_transform.basis.get_euler().y).z
			var p: Vector3 = f.drone.global_position + d * 70.0
			p.y = maxf(p.y, f.world.h(p.x, p.z) + 12.0)
			_gate = MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 4.0
			tm.outer_radius = 4.5
			_gate.mesh = tm
			_gate.material_override = _glow()
			f.add_child(_gate)
			_gate.global_position = p
			_gate.look_at(p + d, Vector3.UP)
			_gate.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		"hit":
			var d := -Basis(Vector3.UP, f.drone.global_transform.basis.get_euler().y).z
			var p: Vector3 = f.drone.global_position + d * 60.0
			_barrel = StaticBody3D.new()
			_barrel.collision_layer = 4
			_barrel.add_to_group("hit")
			var c := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = Vector3(5, 5, 5)
			c.shape = b
			_barrel.add_child(c)
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 1.6
			cm.bottom_radius = 1.6
			cm.height = 4.6
			mi.mesh = cm
			mi.material_override = _glow()
			_barrel.add_child(mi)
			f.add_child(_barrel)
			_barrel.global_position = f.world.on(p.x, p.z, 2.3)

func _glow() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.62, 0.08)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.05)
	m.emission_energy_multiplier = 0.8
	return m

func _physics_process(dt: float) -> void:
	if f == null or i < 0 or i >= STEPS.size() or not is_instance_valid(f.drone):
		return
	var d: Drone = f.drone
	_t += dt
	var alt: float = d.global_position.y - f.world.h(d.global_position.x, d.global_position.z)
	var ok := false
	if not d.alive:
		if STEPS[i][1] == "hit":
			if f.last_hit == _barrel:
				_barrel.queue_free()
				_next()
			return
		return
	match STEPS[i][1]:
		"takeoff": ok = d.armed and alt > 2.2
		"up": ok = alt > 15.0
		"turn":
			_turn += absf(d.angular_velocity.y) * dt
			ok = _turn > 1.5
		"fwd": ok = d.global_position.distance_to(_pos0) > 35.0
		"stop": ok = _t > 1.0 and d.linear_velocity.length() < 1.8
		"gate":
			ok = d.global_position.distance_to(_gate.global_position) < 8.0
			_lbl.text = STEPS[i][0] + "  (%d м)" % int(d.global_position.distance_to(_gate.global_position))
			if ok:
				_gate.queue_free()
		"hit":
			_lbl.text = STEPS[i][0] + "  (%d м)" % int(d.global_position.distance_to(_barrel.global_position))
		"done": ok = _t > 5.0
	if ok and _t > 0.4:
		f.sound.one("beep", -10.0)
		_next()

func finish() -> void:
	Game.tutorial_done = true
	Game.save()
	f.sticks.hint = ""
	f.tutor = null
	for n in [_gate, _barrel]:
		if is_instance_valid(n):
			n.queue_free()
	if is_instance_valid(_lbl):
		_lbl.queue_free()
	var s: Node = f._hud.get_node_or_null("Skip")
	if s:
		s.queue_free()
	queue_free()
