class_name Ui
extends RefCounted
## Оформление: как полевые бумаги и трафарет, без закруглений, свечений и градиентов.

const INK := Color(0.90, 0.88, 0.80)
const DIM := Color(0.62, 0.60, 0.53)
const ACC := Color(0.86, 0.62, 0.22)
const BG := Color(0.055, 0.058, 0.048, 0.88)
const LINE := Color(0.36, 0.35, 0.29)

static func box(bg: Color, line := Color.TRANSPARENT, l := 0, pad := 12.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = line
	s.set_border_width_all(0)
	if l > 0:
		s.border_width_left = l
	s.set_content_margin_all(pad)
	s.content_margin_top = pad * 0.55
	s.content_margin_bottom = pad * 0.55
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_focus_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", Color(0.06, 0.06, 0.05))
	t.set_color("font_disabled_color", "Button", DIM * 0.7)
	t.set_stylebox("normal", "Button", box(Color(0.11, 0.115, 0.095, 0.92), LINE, 2))
	t.set_stylebox("hover", "Button", box(Color(0.15, 0.155, 0.125, 0.95), ACC, 2))
	t.set_stylebox("pressed", "Button", box(ACC, ACC, 2))
	t.set_stylebox("disabled", "Button", box(Color(0.08, 0.08, 0.07, 0.8), LINE * 0.6, 2))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	return t

static func label(s: String, size := 20, c := INK) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l

static func button(s: String, f: Callable, on := false) -> Button:
	var b := Button.new()
	b.text = s
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	if on:
		b.add_theme_stylebox_override("normal", box(Color(0.21, 0.185, 0.11, 0.95), ACC, 4))
	b.pressed.connect(f)
	return b

## Строка выбора: название и пояснение.
static func row(title: String, about: String, on: bool, f: Callable) -> Button:
	var b := button("", f, on)
	b.custom_minimum_size = Vector2(0, 66)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 18
	v.offset_right = -10
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for a in [label(title, 20, INK), label(about, 15, DIM)]:
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		a.clip_text = true
		v.add_child(a)
	b.add_child(v)
	return b

## Кнопка в стиле OSD: белые уголки, чёрная обводка, без заливки.
static func osd(b: Button, c := Color(0.95, 0.97, 0.94)) -> Button:
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.text = b.text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	for k in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(k, c)
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.8, 0.25))
	b.draw.connect(func() -> void:
		var s := b.size
		var on := b.is_pressed()
		b.draw_rect(Rect2(Vector2.ZERO, s), Color(1.0, 0.8, 0.25, 0.22) if on else Color(0, 0, 0, 0.16))
		var l := minf(13.0, s.y * 0.3)
		for k in 2:
			var col := Color(0, 0, 0, 0.85) if k == 0 else Color(1.0, 0.8, 0.25) if on else c
			for q in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var p: Vector2 = q * s
				var d: Vector2 = Vector2.ONE - q * 2.0
				b.draw_polyline(PackedVector2Array([p + Vector2(d.x * l, 0), p, p + Vector2(0, d.y * l)]), col, 4.5 if k == 0 else 2.0))
	return b
