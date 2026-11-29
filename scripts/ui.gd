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

## Панель приёмника поверх экрана.
static func radio_panel(close: Callable) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", box(Color(0.13, 0.125, 0.10, 1), ACC, 4))
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -340
	p.offset_right = 340
	p.offset_top = -250
	p.offset_bottom = 250
	root.add_child(p)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 28
	v.offset_right = -28
	v.offset_top = 18
	v.offset_bottom = -18
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(label("Радиоприёмник", 26))
	v.add_child(Dial.new())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var pw := button("", func() -> void: pass, true)
	pw.text = "Выключить" if Game.tuner.on else "Включить"
	pw.pressed.connect(func() -> void:
		Game.tuner.set_on(not Game.tuner.on)
		Game.save()
		pw.text = "Выключить" if Game.tuner.on else "Включить")
	var nx := button("Следующая песня", func() -> void:
		if Game.tuner.on and Game.tuner._cur >= 0:
			Game.tuner._play(1))
	for b in [pw, nx, button("Закрыть", close)]:
		b.custom_minimum_size = Vector2(0, 54)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	return root
