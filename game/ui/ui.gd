class_name UI
extends RefCounted
## Shared theme and small widget builders. Every screen is built in code.
##
## At a 720-unit canvas height, a 56-unit button occupies 84 physical pixels
## on a 1080-pixel display before system insets. Primary choices are taller.

const DISPLAY := preload("res://assets/fonts/Cinzel.ttf")
const STORY := preload("res://assets/fonts/Alegreya.ttf")
const Art := preload("res://assets/art/art.gd")

const INK := Color(0.96, 0.93, 0.85)
const DIM := Color(0.72, 0.74, 0.8)
const GOLD := Color(1.0, 0.811, 0.433)
const BLUE := Color(0.55, 0.8, 1.0)
const RED := Color(0.94, 0.42, 0.36)
const GREEN := Color(0.55, 0.86, 0.5)
const PANEL := Color(0.045, 0.095, 0.135, 0.975)
const PANEL_EDGE := Color(0.82, 0.64, 0.33, 0.85)
const TOUCH := 56

static var _theme: Theme
static var _books: Dictionary = {}

## Font variations are shared across screens. The typefaces use a variable
## weight axis, so headings stay sharp without a synthetic stroke.
static func typeface(source: Font, weight: int, tracking: int = 0) -> Font:
	var key := Vector3i(int(source == DISPLAY), weight, tracking)
	if not _books.has(key):
		var f := FontVariation.new()
		f.base_font = source
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		f.spacing_glyph = tracking
		_books[key] = f
	return _books[key]

static func heading(text: String, px: int, centered := false) -> Label:
	var l := label(text, px, GOLD)
	l.add_theme_font_override("font", typeface(DISPLAY, 650))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_offset_x", 0)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

static func prose(text: String, px := 24, color := INK) -> Label:
	var l := label(text, px, color, true)
	l.add_theme_font_override("font", typeface(STORY, 500))
	l.add_theme_constant_override("line_spacing", 0)
	return l

static func large_button(text: String, callback: Callable, primary := false) -> Button:
	var b := button(text, callback)
	b.custom_minimum_size.y = 72 if primary else 66
	b.add_theme_font_override("font", typeface(STORY, 650))
	b.add_theme_font_size_override("font_size", 27 if primary else 25)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", Color("fff7cb"))
	b.add_theme_color_override("font_pressed_color", Color("ffdf93"))
	for mode in ["normal", "hover", "pressed"]:
		var bg := Color("803734") if primary else Color("123349")
		if mode == "hover":
			bg = bg.lightened(0.13)
		elif mode == "pressed":
			bg = bg.darkened(0.3)
		var edge := Color("eebe69") if primary else Color("b69053")
		var box := _box(bg, edge if mode == "normal" else GOLD, 6, 2)
		box.set_content_margin_all(8)
		box.content_margin_right = 35
		box.content_margin_left = 35
		box.shadow_size = 4
		box.shadow_offset = Vector2(0, 3)
		box.shadow_color = Color(0, 0, 0, 0.4)
		b.add_theme_stylebox_override(mode, box)
	b.draw.connect(_button_inlay.bind(b, primary))
	return b

static func _button_inlay(b: Button, primary: bool) -> void:
	var metal := Color("f3cea0") if primary else Color("d5b47d")
	var w := b.size.x
	var h := b.size.y
	b.draw_rect(Rect2(5, 5, w - 10, h - 10), Color(metal, 0.4), false, 1)
	for x in [21.0, w - 21.0]:
		var p := Vector2(x, h * 0.5)
		var diamonds := PackedVector2Array([p + Vector2(0, -9), p + Vector2(5, 0), p + Vector2(0, 9), p + Vector2(-5, 0), p + Vector2(0, -9)])
		b.draw_polyline(diamonds, metal, 1.3, true)
		if primary:
			b.draw_circle(p, 2.2, GOLD, true, -1.0, true)

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 20
	var btn := _box(Color("1c384b"), Color(0.82, 0.64, 0.33, 0.8), 6, 2)
	var btn_hover := _box(Color("29546a"), GOLD, 6, 2)
	var btn_press := _box(Color("493523"), GOLD, 6, 2)
	var btn_off := _box(Color("192a36"), Color(0.4, 0.4, 0.45, 0.5), 6, 2)
	for s in [btn, btn_hover, btn_press, btn_off]:
		s.content_margin_left = 16
		s.content_margin_right = 16
		s.content_margin_top = 8
		s.content_margin_bottom = 8
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_press)
	# A switch that is on keeps its look under the finger that turned it on.
	t.set_stylebox("hover_pressed", "Button", btn_press)
	t.set_color("font_hover_pressed_color", "Button", GOLD)
	t.set_stylebox("disabled", "Button", btn_off)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color(1, 0.95, 0.8))
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color("a1a5ab"))
	t.set_constant("h_separation", "Button", 8)
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font_size("normal_font_size", "RichTextLabel", 20)
	t.set_font_size("bold_font_size", "RichTextLabel", 20)
	var tab_sel := _box(Color("29546a"), GOLD, 8, 2)
	var tab_un := _box(Color(0.12, 0.15, 0.24), Color(0.5, 0.45, 0.35, 0.6), 8, 1)
	for s in [tab_sel, tab_un]:
		s.content_margin_left = 18
		s.content_margin_right = 18
		s.content_margin_top = 12
		s.content_margin_bottom = 12
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_sel)
	t.set_stylebox("panel", "TabContainer", _box(Color(0.08, 0.1, 0.17, 0.9), Color(0.82, 0.64, 0.33, 0.5), 8, 1))
	t.set_font_size("font_size", "TabContainer", 20)
	# The margins give the bar its width, so a panel with more below shows it.
	var grab := _box(GOLD, GOLD, 8, 0)
	var track := _box(Color(0, 0, 0, 0.3), Color(0, 0, 0, 0), 8, 0)
	for s in [grab, track]:
		s.content_margin_left = 5
		s.content_margin_right = 5
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)
	t.set_stylebox("scroll", "VScrollBar", track)
	# HSlider takes its rail height from the style's vertical margins.
	# With zero content margins a phone can show just the thumb.
	for part in ["slider", "grabber_area", "grabber_area_highlight"]:
		var rail := _box(Color("455f72") if part == "slider" else Color("d6a759"), Color.TRANSPARENT, 5, 0)
		rail.content_margin_top = 5.0
		rail.content_margin_bottom = 5.0
		t.set_stylebox(part, "HSlider", rail)
	var thumb := GradientTexture2D.new()
	thumb.width = 30
	thumb.height = 30
	thumb.fill = GradientTexture2D.FILL_RADIAL
	thumb.fill_from = Vector2(0.5, 0.5)
	thumb.fill_to = Vector2(1.0, 0.5)
	thumb.gradient = Gradient.new()
	thumb.gradient.offsets = PackedFloat32Array([0.0, 0.57, 0.65, 0.78, 0.91, 1.0])
	thumb.gradient.colors = PackedColorArray([Color("fff5c5"), GOLD, Color("8f622d"), GOLD, Color("132738"), Color.TRANSPARENT])
	t.set_icon("grabber", "HSlider", thumb)
	t.set_icon("grabber_highlight", "HSlider", thumb)
	_theme = t
	return t

static func _box(bg: Color, edge: Color, radius: int, border: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s

static func panel_box(bg: Color = PANEL) -> StyleBoxFlat:
	var s := _box(bg, PANEL_EDGE, 9, 2)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 10
	return s

static func button(text: String, cb: Callable, min_w: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, TOUCH)
	# The theme draws no focus ring, so a tap or click leaves no keyboard
	# focus that Space or Enter could press later. A screen reader still
	# reaches the button.
	b.focus_mode = Control.FOCUS_ACCESSIBILITY
	b.pressed.connect(func():
		Sound.sfx("tap")
		cb.call())
	return b

## A label. Short text stays on one line. Long text wraps, and then the label
## fills the width of its row and keeps a minimum width: a wrapping label in a
## horizontal box otherwise gets zero width and shows one letter per line.
static func label(text: String, size: int = 20, color: Color = INK, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap or text.length() > 32:
		make_wrapping(l)
	return l

static func make_wrapping(l: Label, min_w: int = 260) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = maxf(l.custom_minimum_size.x, min_w)

static func rich(bbcode: String, size: int = 20) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	return r

static func panel(child: Control = null, bg: Color = PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_box(bg))
	if child:
		p.add_child(child)
	return p

static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func portrait(who: String, size: int) -> Control:
	var tex: Texture2D = Art.portrait(who) if who != "" else null
	var frame := PanelContainer.new()
	var st := _box(Color(0.1, 0.12, 0.2), GOLD, size / 2, 3)
	frame.add_theme_stylebox_override("panel", st)
	frame.custom_minimum_size = Vector2(size, size)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(size, size)
		frame.add_child(tr)
	else:
		var l := label("✦", int(size * 0.5), BLUE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(l)
	return frame

static func troop_icon(type_key: String, size: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Art.troop(type_key)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(size, size)
	return tr

## Full-screen dimmer that holds a centred panel. Tapping outside does nothing,
## so a stray tap cannot close an important choice.
static func overlay(content: Control, dim: float = 0.6) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.06, dim)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	c.add_child(content)
	return root

static func army_text(army: Array) -> String:
	var parts := []
	for a in army:
		parts.append(Creatures.group_text(a["type"], int(a["count"])))
	return ", ".join(parts)

## A guard's strength as a phrase, so the map hints at danger without exact counts.
static func strength_word(army: Array) -> String:
	var n := 0
	for a in army:
		n += int(a["count"])
	if n <= 6:
		return "A few"
	if n <= 14:
		return "A pack of"
	if n <= 24:
		return "Lots of"
	return "A horde of"
