class_name Visor
extends CanvasLayer
## Очки поверх экрана: надвигаются и снимаются.

var _m: ShaderMaterial
var k := 0.0:
	set(v):
		k = v
		_m.set_shader_parameter("k", v)
		visible = v > 0.001
var slide := 0.0:
	set(v):
		slide = v
		_m.set_shader_parameter("slide", v)

func _init() -> void:
	layer = 8
	_m = ShaderMaterial.new()
	_m.shader = load("res://shaders/visor.gdshader")
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.material = _m
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.resized.connect(func() -> void: _m.set_shader_parameter("asp", r.size.x / maxf(r.size.y, 1.0)))
	add_child(r)
	visible = false

func close(t := 0.45) -> Tween:
	var tw := create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "k", 1.0, t)
	return tw

func open(t := 0.5) -> Tween:
	var tw := create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "k", 0.0, t)
	tw.tween_property(self, "slide", 0.0, t)
	return tw
