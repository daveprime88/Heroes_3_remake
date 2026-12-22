extends Control
## A town building's own picture, with its state drawn on it.
##
## built   full colour, a green "Built" ribbon
## ready   full colour, a gold frame and a hammer: the player can build it now
## short   full colour, a plain frame: it costs more gold than the player has
## locked  grey and dark, with a padlock: it needs another building first
## story   grey, with a lantern: the story restores it
## plain   full colour, a thin frame, for small pictures beside text
##
## A tap emits `tapped`. A press still reaches the scroll behind it, so a swipe
## that starts on a picture scrolls the list and opens nothing.

signal tapped(key: String)

const Art := preload("res://assets/art/art.gd")
const Icon := preload("res://ui/town_icon.gd")
const Tap := preload("res://ui/tap.gd")
const STATES := ["built", "ready", "short", "locked", "story", "plain"]
const GREY_SHADER := "shader_type canvas_item;
uniform float grey = 0.0;
uniform float dark = 1.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	COLOR = vec4(mix(c.rgb, vec3(l), grey) * dark, c.a);
}"

static var _grey: Shader

var key := ""
var state := "plain"
## Words in a gold-edged chip in the top right corner, such as "Next". The
## chip looks like the pin over the painting.
var tag := ""
var _tap := Tap.new()
var _marks: Control
var _lock: Control
var _badge: Control

func _init(k: String = "", s: String = "plain", w: float = 120.0, h: float = 80.0) -> void:
	key = k
	state = s
	custom_minimum_size = Vector2(w, h)
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	if s in ["locked", "story"]:
		if _grey == null:
			_grey = Shader.new()
			_grey.code = GREY_SHADER
		var m := ShaderMaterial.new()
		m.shader = _grey
		m.set_shader_parameter("grey", 0.8 if s == "locked" else 0.6)
		m.set_shader_parameter("dark", 0.72 if s == "locked" else 0.8)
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
	if s == "ready":
		_badge = Icon.new("hammer", 20.0)
		_badge.name = "Badge"
		_badge.custom_minimum_size = Vector2.ZERO
		add_child(_badge)

## The rectangle a texture of `ts` covers in `area` without changing shape.
static func cover(ts: Vector2, area: Rect2) -> Rect2:
	var k := maxf(area.size.x / ts.x, area.size.y / ts.y)
	var s := ts * k
	return Rect2(area.position + (area.size - s) * 0.5, s)

func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area, Color(0.05, 0.06, 0.1))
	var tex := Art.building(key)
	if tex == null:
		return
	var pic := cover(tex.get_size(), area)
	draw_texture_rect(tex, pic, false)
	var b: Dictionary = Art.BUILDINGS[key]
	if b.has("front"):
		var unit: Texture2D = Art.troop(b["front"])
		var at: Rect2 = b["at"]
		var box := Rect2(pic.position + at.position * pic.size, at.size * pic.size)
		var us := unit.get_size()
		var k := minf(box.size.x / us.x, box.size.y / us.y)
		var dest := Rect2(Vector2(box.get_center().x - us.x * k * 0.5, box.end.y - us.y * k), us * k)
		# A soft shadow on the ground under the feet.
		var foot := Vector2(dest.get_center().x, dest.end.y - dest.size.y * 0.03)
		for i in range(4):
			var rx := dest.size.x * (0.46 - i * 0.08)
			_ellipse(foot, Vector2(rx, rx * 0.18), Color(0, 0, 0, 0.2))
		draw_texture_rect(unit, dest, false, b.get("tint", Color.WHITE))
	if b.has("glow"):
		# A forge fire: soft rings of warm light around a bright core.
		var g: Vector3 = b["glow"]
		var c := pic.position + Vector2(g.x, g.y) * pic.size
		var r := g.z * pic.size.y
		for i in range(6):
			draw_circle(c, r * (1.0 - i * 0.15), Color(1.0, 0.5, 0.12, 0.1), true, -1.0, true)
		draw_circle(c, r * 0.22, Color(1.0, 0.86, 0.5, 0.55), true, -1.0, true)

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
		"built":
			var w := minf(96.0, size.x * 0.6)
			var band := Rect2(Vector2(0, 0), Vector2(w, 28))
			_marks.draw_rect(band, Color(0.12, 0.36, 0.16, 0.92))
			_tick(Vector2(8, 6), 16.0)
			_marks.draw_string(font, Vector2(30, 21), "Built", HORIZONTAL_ALIGNMENT_LEFT, w - 32, 17, Color(0.92, 1, 0.9))
			_marks.draw_rect(area.grow(-1.5), Color(UI.GREEN, 0.9), false, 3.0)
		"ready":
			_marks.draw_circle(_lock_centre(), _lock_radius(), Color(0.3, 0.2, 0.05, 0.9), true, -1.0, true)
			_marks.draw_circle(_lock_centre(), _lock_radius(), UI.GOLD, false, 2.0, true)
			_marks.draw_rect(area.grow(-1.5), UI.GOLD, false, 3.0)
		"locked":
			_marks.draw_circle(_lock_centre(), _lock_radius(), Color(0.04, 0.05, 0.08, 0.85), true, -1.0, true)
			_marks.draw_rect(area.grow(-1.0), Color(0.5, 0.5, 0.55, 0.8), false, 2.0)
		"story":
			var lamp: Texture2D = Art.scenery("lantern")
			var h := minf(size.y * 0.45, 64.0)
			var ls := lamp.get_size()
			var dest := Rect2(Vector2(size.x - h * ls.x / ls.y - 8, size.y - h - 6), Vector2(h * ls.x / ls.y, h))
			_marks.draw_texture_rect(lamp, dest, false)
			_marks.draw_rect(area.grow(-1.0), Color(0.55, 0.8, 1.0, 0.8), false, 2.0)
		_:
			_marks.draw_rect(area.grow(-1.0), Color(UI.PANEL_EDGE, 0.8), false, 1.5)
	if tag != "":
		var px := 17 if size.x >= 200.0 else 16
		var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16
		var chip := Rect2(Vector2(size.x - tw - 4, 4), Vector2(tw, px + 11))
		_marks.draw_rect(chip, Color(0.06, 0.08, 0.14, 0.95))
		_marks.draw_rect(chip, UI.GOLD, false, 2.0)
		_marks.draw_string(font, chip.position + Vector2(8, px + 2), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UI.GOLD)

func _lock_radius() -> float:
	return minf(size.y * 0.22, 26.0)

func _lock_centre() -> Vector2:
	var r := _lock_radius()
	return Vector2(size.x - r - 8, size.y - r - 8)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		var r := _lock_radius()
		for c in [_lock, _badge]:
			if c != null:
				c.position = _lock_centre() - Vector2(r, r) * 0.7
				c.size = Vector2(r, r) * 1.4
	elif what == NOTIFICATION_SCROLL_BEGIN:
		_tap.cancel()

func _tick(at: Vector2, s: float) -> void:
	var pts := PackedVector2Array([at + Vector2(0, s * 0.55), at + Vector2(s * 0.38, s * 0.92), at + Vector2(s, s * 0.08)])
	_marks.draw_polyline(pts, Color(0.92, 1, 0.9), 3.0, true)

func _gui_input(e: InputEvent) -> void:
	if _tap.feed(e):
		tapped.emit(key)
