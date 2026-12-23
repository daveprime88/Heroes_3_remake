extends RefCounted
## Pictures, switches and card frames for the Steward page of the town.
##
## The page reads like the Buildings page: each choice is a card with a
## picture and two or three words, and the chosen card has the gold frame.
## The longer words live in the help panel behind the "?" button.

const Art := preload("res://assets/art/art.gd")
const Icon := preload("res://ui/town_icon.gd")
const SpellPicture := preload("res://ui/spell_picture.gd")

## The width of the settings column: the plan, the jobs and the reserve.
const SETTINGS_WIDTH := 372.0
## The space between the two columns of the page.
const GAP := 16.0
## The next building's picture takes the height that the left column leaves
## beside the settings: at least PICTURE_MIN, and at most its width divided
## by PICTURE_SHAPE, a little taller than a picture on the Buildings page.
const PICTURE_MIN := 60.0
const PICTURE_SHAPE := 1.45
## The height of the picture in the next building's benefit row.
const BENEFIT_PX := 30.0

## What each plan puts first, in two words.
const PLAN_WORDS := {"growth": "Gold first", "defence": "Troops first", "magic": "Spells first"}

## Hester's three jobs: the save key, the name on the card, its picture and
## what it does in two words. Every adventure starts with all three off.
const JOBS := [
	{"key": "auto_build", "name": "Auto-build", "icon": "hammer", "words": "Builds daily"},
	{"key": "auto_recruit", "name": "Auto-hire", "icon": "troop", "words": "Hires daily"},
	{"key": "auto_send", "name": "Auto-send", "icon": "send", "words": "To the hero"},
]

const CARD := Color(0.1, 0.12, 0.2, 0.92)
const CARD_ON := Color(0.16, 0.14, 0.1, 0.94)

## What a job does, in one or two sentences, for the help panel.
static func job_text(key: String, on: bool) -> String:
	match key:
		"auto_build":
			return "Each morning Hester builds the plan's next building with the gold above the reserve."
		"auto_recruit":
			return "Each morning Hester hires the recruits who wait, with the gold above the reserve."
		"auto_send":
			if on:
				return "Hester sends spare troops as you pass Saltmere or a signal post, and after a defeat."
			return "Troops stay in town until you send them."
	return ""

## The frame of a steward card, as the Buildings page draws its cards. A
## chosen card has the gold frame and a warm glow.
static func card_box(chosen: bool, hover := false) -> StyleBoxFlat:
	var box := UI.panel_box(CARD_ON if chosen else CARD)
	if hover:
		box.bg_color = box.bg_color.lightened(0.08)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	box.shadow_size = 4
	if chosen:
		box.border_color = UI.GOLD
		box.set_border_width_all(2)
		box.shadow_color = Color(1.0, 0.74, 0.3, 0.45)
		box.shadow_size = 8
	return box

## A button that is a card: its look comes from `card_box`, and its picture
## and words sit in `content`, which fills it. Taps reach the button only.
static func card_button(content: Control, chosen: bool, min_size: Vector2) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ACCESSIBILITY
	b.custom_minimum_size = min_size
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal", card_box(chosen))
	b.add_theme_stylebox_override("hover", card_box(chosen, true))
	b.add_theme_stylebox_override("pressed", card_box(true))
	b.add_theme_stylebox_override("hover_pressed", card_box(true))
	b.add_theme_stylebox_override("disabled", card_box(false))
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 8)
	m.add_child(content)
	b.add_child(m)
	ignore_mouse(m)
	return b

## A row that is one button without a frame, such as Hester's row. A finger
## on it lightens it. The button is as large as the row needs.
static func row_button(content: Control) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ACCESSIBILITY
	var flat := StyleBoxEmpty.new()
	var lit := StyleBoxFlat.new()
	lit.bg_color = Color(1, 1, 1, 0.06)
	lit.set_corner_radius_all(8)
	for s in ["normal", "disabled", "focus"]:
		b.add_theme_stylebox_override(s, flat)
	for s in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, lit)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(content)
	ignore_mouse(content)
	b.custom_minimum_size = Vector2(content.get_combined_minimum_size().x, maxf(UI.TOUCH, content.get_combined_minimum_size().y))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

## A "?" in a gold ring: this row opens the help panel.
class HelpMark extends Control:
	func _init() -> void:
		name = "HelpMark"
		custom_minimum_size = Vector2(34, 34)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1.0
		draw_circle(c, r, Color(0.11, 0.22, 0.29), true, -1.0, true)
		draw_circle(c, r, UI.GOLD, false, 2.0, true)
		var font := get_theme_default_font()
		var px := 22
		var w := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(font, c + Vector2(-w * 0.5, px * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, px, UI.GOLD)

## Lets every press inside `n` fall through to the card behind it.
static func ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		ignore_mouse(c)

## The small picture of a job: a hammer, a recruit, or a house with an arrow
## out of its door for the troops that leave.
static func job_icon(kind: String, px: float) -> Control:
	if kind == "troop":
		var t := UI.troop_icon("quay_guard", int(px))
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return t
	return Icon.new(kind, px)

## A painted picture of what a plan puts first: a pile of gold, troops in a
## line, or a spell.
class PlanPicture extends Control:
	var plan := ""

	func _init(k: String = "growth", w: float = 104.0, h: float = 48.0) -> void:
		plan = k
		name = "PlanPicture_" + k
		custom_minimum_size = Vector2(w, h)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		draw_rect(area, Color(0.07, 0.08, 0.13))
		match plan:
			"growth":
				_fit(Art.coins(), area.grow(-3.0))
			"defence":
				var kinds := ["briar_scout", "quay_guard", "hillrunner"]
				var w := area.size.x / kinds.size()
				for i in kinds.size():
					_fit(Art.troop(kinds[i]), Rect2(Vector2(w * i, 3.0), Vector2(w, area.size.y - 6.0)))
			"magic":
				var src: Rect2 = SpellPicture.FRAMES["starfall"]
				var crop := src.size.y * size.x / size.y
				src.position.x += (src.size.x - crop) * 0.5
				src.size.x = crop
				draw_texture_rect_region(SpellPicture.SHEET, area, src)
		draw_rect(area.grow(-1.0), Color(UI.PANEL_EDGE, 0.8), false, 1.5)

	## Draws `tex` as large as fits in `box`, centred, at its own shape.
	func _fit(tex: Texture2D, box: Rect2) -> void:
		if tex == null:
			return
		var ts := tex.get_size()
		var k := minf(box.size.x / ts.x, box.size.y / ts.y)
		var s := ts * k
		draw_texture_rect(tex, Rect2(box.position + (box.size - s) * 0.5, s), false)

## A switch drawn as a pill: green with the knob on the right and "On", or
## dark with the knob on the left and "Off".
class Pill extends Control:
	var on := false

	func _init(is_on: bool = false) -> void:
		on = is_on
		name = "Pill"
		custom_minimum_size = Vector2(66, 30)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func label_text() -> String:
		return "On" if on else "Off"

	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.2, 0.46, 0.24) if on else Color(0.12, 0.14, 0.2)
		box.border_color = UI.GREEN if on else Color(0.52, 0.54, 0.62)
		box.set_border_width_all(2)
		box.set_corner_radius_all(int(size.y * 0.5))
		box.anti_aliasing = true
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		var r := size.y * 0.5
		var knob := Vector2(size.x - r if on else r, r)
		draw_circle(knob, r - 5.0, Color(0.95, 1.0, 0.92) if on else Color(0.66, 0.68, 0.76), true, -1.0, true)
		var font := get_theme_default_font()
		var px := 16
		var x0 := 4.0 if on else size.y - 2.0
		var room := size.x - size.y - 2.0
		draw_string(font, Vector2(x0, r + px * 0.36), label_text(), HORIZONTAL_ALIGNMENT_CENTER, room, px,
			Color(0.92, 1.0, 0.9) if on else UI.DIM)
