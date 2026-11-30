class_name MapView
extends Control
## Фото местности сверху (снято в самой игре) и отметки на нём.

var world: World
var flight: Node
var zoom := 1.0
var pan := Vector2.ZERO
var _tex: Texture2D
var _tick := 0.0

static func photo(id: String) -> Texture2D:
	var p := "res://assets/maps/map_%s.jpg" % id
	return load(p) as Texture2D if ResourceLoader.exists(p) else null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	_tex = photo(Game.map)

func _process(dt: float) -> void:
	_tick += dt
	if _tick > 0.1 and is_visible_in_tree():
		_tick = 0.0
		queue_redraw()

func _rect() -> Rect2:
	var s := minf(size.x, size.y) * zoom
	return Rect2(size * 0.5 - Vector2.ONE * s * 0.5 + pan, Vector2.ONE * s)

func at(p: Vector2) -> Vector2:
	var r := _rect()
	return r.position + (p / World.SIZE + Vector2.ONE * 0.5) * r.size

func set_zoom(z: float, c: Vector2) -> void:
	zoom = z
	pan = Vector2.ZERO
	if z > 1.0:
		pan = size * 0.5 - at(c)
		_limit()
	queue_redraw()

func _limit() -> void:
	var m := (_rect().size - size).max(Vector2.ZERO) * 0.5
	pan = pan.clamp(-m, m)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenDrag:
		pan += e.relative
		_limit()
		queue_redraw()
	accept_event()

func _name(p: Vector2, t: String, c: Color, r := 7.0) -> void:
	var q := at(p)
	draw_circle(q, r + 2.0, Color(0, 0, 0, 0.7))
	draw_circle(q, r, c)
	var f := get_theme_default_font()
	draw_string_outline(f, q + Vector2(12, 6), tr(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Color(0, 0, 0, 0.85))
	draw_string(f, q + Vector2(12, 6), tr(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.97, 0.95, 0.88))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.045, 0.04, 0.94))
	var r := _rect()
	if _tex:
		draw_texture_rect(_tex, r, false)
	var e := at(Vector2.ONE * -1015.0)
	draw_rect(Rect2(e, at(Vector2.ONE * 1015.0) - e), Color(0.9, 0.25, 0.15, 0.8), false, 2.0)
	if world == null:
		return
	_name(world.city, "Город", Color(0.9, 0.85, 0.6))
	_name(world.town, "Городок", Color(0.9, 0.85, 0.6))
	_name(world.center, "Село", Color(0.9, 0.85, 0.6))
	for i in world.bases.size():
		_name(Vector2(world.bases[i].x, world.bases[i].z), ("База %d" if Game.lang == "ru" else "Base %d") % (i + 1), Color(0.9, 0.22, 0.15))
	_name(Vector2(world.home.x, world.home.z), "Мы", Color(0.25, 0.6, 1.0), 9.0)
	if flight == null:
		return
	if flight.assault.active:
		_name(Vector2(flight.assault.place.x, flight.assault.place.z), "Штурм", Color(1.0, 0.62, 0.15))
	if flight.ops.active():
		# операция: только примерный район
		var t := Vector2(flight.ops.target.x, flight.ops.target.z)
		draw_arc(at(t.snapped(Vector2.ONE * 60.0)), 90.0 / World.SIZE * r.size.x, 0, TAU, 40, Color(1, 0.85, 0.3), 3.0, true)
	var d: Drone = flight.drone
	if is_instance_valid(d) and d.alive:
		var q := at(Vector2(d.global_position.x, d.global_position.z))
		var fw := -d.global_transform.basis.z
		var u := Vector2(fw.x, fw.z).normalized() * 16.0
		if u.length() > 1.0:
			var n := u.orthogonal() * 0.6
			draw_colored_polygon(PackedVector2Array([q + u * 1.3, q - u * 0.8 + n * 1.2, q - u * 0.8 - n * 1.2]), Color(0, 0, 0, 0.8))
			draw_colored_polygon(PackedVector2Array([q + u, q - u * 0.6 + n, q - u * 0.6 - n]), Color(0.3, 1.0, 0.45))
