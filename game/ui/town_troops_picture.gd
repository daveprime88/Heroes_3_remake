extends Control
## A kind of troop as a large picture: the creature stands in front of its
## dwelling's painting, with its state drawn on it, in the same language as
## the building pictures.
##
## ready    full colour, a gold frame: the player can hire now
## reserve  full colour, a gold frame and a "Uses reserve" chip
## short    full colour, a plain frame: one costs more gold than the player has
## none     dimmed, a plain frame: nobody waits until the next week
## locked   grey and dark, with a padlock: its dwelling is not built
## plain    full colour, a thin frame, for the unit look and the picker
##
## A tap emits `tapped`. A press still reaches the scroll behind it, so a swipe
## that starts on a picture scrolls the list and opens nothing.

signal tapped(type_key: String)

const Art := preload("res://assets/art/art.gd")
const Icon := preload("res://ui/town_icon.gd")
const Tap := preload("res://ui/tap.gd")
const STATES := ["ready", "reserve", "short", "none", "locked", "plain"]
const RESERVE_TAG := "Uses reserve"
const GREY_SHADER := "shader_type canvas_item;
uniform float grey = 0.0;
uniform float dark = 1.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	COLOR = vec4(mix(c.rgb, vec3(l), grey) * dark, c.a);
}"
## The painting behind the creature is darker than on a building card, so
## the creature stands out in front of it.
const BACKDROP := Color(0.5, 0.52, 0.64)

static var _grey: Shader

var type_key := ""
var state := "plain"
## Words in the band in the top left, such as "8 ready". Empty draws no band.
var ribbon := ""
## Words in a gold-edged chip in the top right, such as "Uses reserve".
var tag := ""
var _tap := Tap.new()
var _marks: Control
var _lock: Control

func _init(t: String = "", s: String = "plain", w: float = 160.0, h: float = 100.0) -> void:
	type_key = t
	state = s
	custom_minimum_size = Vector2(w, h)
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	if s == "reserve":
		tag = RESERVE_TAG
	if s in ["locked", "none"]:
		if _grey == null:
			_grey = Shader.new()
			_grey.code = GREY_SHADER
		var m := ShaderMaterial.new()
		m.shader = _grey
		m.set_shader_parameter("grey", 0.8 if s == "locked" else 0.25)
		m.set_shader_parameter("dark", 0.72 if s == "locked" else 0.78)
		material = m
	# The marks sit on a child, so the grey material leaves them in colour.
	_marks = Control.new()
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	if s == "locked":
		_lock = Icon.new("lock", 20.0)
		_lock.custom_minimum_size = Vector2.ZERO
		add_child(_lock)

## The building whose painting stands behind a kind, or "".
static func backdrop_key(t: String) -> String:
	for k in Town.BUILDINGS:
		if Town.BUILDINGS[k].get("unit", "") == t:
			return k
	return ""

## The rectangle a texture of `ts` covers in `area` without changing shape.
static func cover(ts: Vector2, area: Rect2) -> Rect2:
	var k := maxf(area.size.x / ts.x, area.size.y / ts.y)
	var s := ts * k
	return Rect2(area.position + (area.size - s) * 0.5, s)

## Where the creature stands: as tall as most of the picture, centred, with
## its feet a little above the bottom edge.
func creature_rect() -> Rect2:
	var tex: Texture2D = Art.troop(type_key)
	if tex == null:
		return Rect2()
	var ts := tex.get_size()
	var h := size.y * 0.86
	var w := h * ts.x / ts.y
	if w > size.x * 0.9:
		w = size.x * 0.9
		h = w * ts.y / ts.x
	return Rect2(Vector2((size.x - w) * 0.5, size.y * 0.96 - h), Vector2(w, h))

func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area, Color(0.07, 0.08, 0.13))
	var back := Art.building(backdrop_key(type_key))
	if back != null:
		draw_texture_rect(back, cover(back.get_size(), area), false, BACKDROP)
	else:
		draw_circle(area.get_center(), size.y * 0.6, Color(0.55, 0.7, 1.0, 0.08), true, -1.0, true)
		draw_circle(area.get_center(), size.y * 0.4, Color(0.55, 0.7, 1.0, 0.08), true, -1.0, true)
	# A dark fade at the bottom, so the feet and the frame read on any painting.
	var fade := size.y * 0.45
	draw_polygon(PackedVector2Array([Vector2(0, size.y - fade), Vector2(size.x, size.y - fade), size, Vector2(0, size.y)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.02, 0.02, 0.05, 0.7), Color(0.02, 0.02, 0.05, 0.7)]))
	var tex: Texture2D = Art.troop(type_key)
	if tex == null:
		return
	var dest := creature_rect()
	# A soft shadow on the ground under the feet.
	var foot := Vector2(dest.get_center().x, dest.end.y - dest.size.y * 0.03)
	for i in range(4):
		var rx := dest.size.x * (0.46 - i * 0.08)
		_ellipse(foot, Vector2(rx, rx * 0.16), Color(0, 0, 0, 0.22))
	draw_texture_rect(tex, dest, false)

func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(24):
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)

func _draw_marks() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var font := get_theme_default_font()
	match state:
		"ready", "reserve":
			_marks.draw_rect(area.grow(-1.5), UI.GOLD, false, 3.0)
		"locked":
			_marks.draw_circle(_lock_centre(), _lock_radius(), Color(0.04, 0.05, 0.08, 0.85), true, -1.0, true)
			_marks.draw_rect(area.grow(-1.0), Color(0.5, 0.5, 0.55, 0.8), false, 2.0)
		"none":
			_marks.draw_rect(area.grow(-1.0), Color(0.5, 0.5, 0.55, 0.8), false, 2.0)
		_:
			_marks.draw_rect(area.grow(-1.0), Color(UI.PANEL_EDGE, 0.8), false, 1.5)
	if ribbon != "":
		var px := 17
		var bw := font.get_string_size(ribbon, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 20
		var band := Rect2(Vector2(0, 0), Vector2(bw, 28))
		var on := state in ["ready", "reserve", "short", "plain"]
		_marks.draw_rect(band, Color(0.12, 0.36, 0.16, 0.92) if on else Color(0.16, 0.17, 0.22, 0.92))
		_marks.draw_string(font, Vector2(10, 20), ribbon, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.92, 1, 0.9) if on else UI.DIM)
	if tag != "":
		var px := 16
		var coin := 16.0
		var words := tag_text()
		var tw := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + coin + 22
		var chip := Rect2(Vector2(size.x - tw - 4, 4), Vector2(tw, px + 12))
		_marks.draw_rect(chip, Color(0.06, 0.08, 0.14, 0.95))
		_marks.draw_rect(chip, UI.GOLD, false, 2.0)
		var c := chip.position + Vector2(8 + coin * 0.5, chip.size.y * 0.5)
		_marks.draw_circle(c, coin * 0.5, Icon.GOLD, true, -1.0, true)
		_marks.draw_circle(c, coin * 0.5, Icon.OUTLINE, false, 1.2, true)
		_marks.draw_circle(c, coin * 0.3, Icon.GOLD_DARK, false, 1.2, true)
		_marks.draw_string(font, chip.position + Vector2(coin + 14, px + 3), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UI.GOLD)

## The chip's words: the tag, or only its last word when the ribbon leaves
## too little room beside it.
func tag_text() -> String:
	var font := get_theme_default_font()
	var room := maxf(size.x, custom_minimum_size.x) - 12.0
	if ribbon != "":
		room -= font.get_string_size(ribbon, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 20
	if font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 38 <= room:
		return tag
	return tag.get_slice(" ", tag.get_slice_count(" ") - 1).capitalize()

func _lock_radius() -> float:
	return minf(size.y * 0.22, 26.0)

func _lock_centre() -> Vector2:
	var r := _lock_radius()
	return Vector2(size.x - r - 8, size.y - r - 8)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if _lock != null:
			var r := _lock_radius()
			_lock.position = _lock_centre() - Vector2(r, r) * 0.7
			_lock.size = Vector2(r, r) * 1.4
	elif what == NOTIFICATION_SCROLL_BEGIN:
		_tap.cancel()

func _gui_input(e: InputEvent) -> void:
	if _tap.feed(e):
		tapped.emit(type_key)
