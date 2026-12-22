extends Control
## One group of troops as a picture with its count in a band below, drawn the
## same way as the army strip on the map. A tap emits `tapped`. A press still
## reaches the scroll container behind it, so a swipe that starts here scrolls.

signal tapped(type_key: String)

const FRAME_GOLD := Color(0.86, 0.68, 0.36)
const BAND := 22.0

var type_key := ""
var count := 0
## Text in the band. Empty shows the count.
var band_text := ""
## A small green note in the top right corner, such as "+6".
var badge := ""
var _press := Vector2(-1, -1)

func _init(t: String = "", n: int = 0, px: float = 88.0) -> void:
	type_key = t
	count = n
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tooltip_text = Creatures.group_text(t, n) if t != "" and n > 0 else ""

func label_text() -> String:
	if band_text != "":
		return band_text
	return str(count) if count < 1000 else "%.1fk" % (count / 1000.0)

func _draw() -> void:
	var r := Rect2(Vector2(1, 1), size - Vector2(2, 2))
	draw_rect(r, Color(0.16, 0.12, 0.09))
	var font := get_theme_default_font()
	var band_h := BAND if count > 0 or band_text != "" else 0.0
	var tex: Texture2D = UI.Art.troop(type_key)
	if tex:
		var ts := tex.get_size()
		var ih := r.size.y - band_h - 6.0
		var iw := minf(r.size.x - 6.0, ih * ts.x / ts.y)
		ih = iw * ts.y / ts.x
		var top := r.position.y + 3.0 + (r.size.y - band_h - 6.0 - ih) * 0.5
		draw_texture_rect(tex, Rect2(Vector2(r.get_center().x - iw * 0.5, top), Vector2(iw, ih)), false)
	if band_h > 0.0:
		var band := Rect2(Vector2(r.position.x, r.end.y - band_h), Vector2(r.size.x, band_h))
		draw_rect(band, Color(0.05, 0.04, 0.03, 0.85))
		var px := 17
		draw_string(font, band.position + Vector2(0, band_h * 0.5 + px * 0.36), label_text(), HORIZONTAL_ALIGNMENT_CENTER, band.size.x, px, UI.INK)
	if badge != "":
		var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10
		var br := Rect2(Vector2(r.end.x - bw, r.position.y), Vector2(bw, 21))
		draw_rect(br, UI.GREEN.darkened(0.45))
		draw_string(font, br.position + Vector2(5, 16), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.9, 1, 0.88))
	draw_rect(r, Color(FRAME_GOLD, 0.7), false, 1.5)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = e.position
		elif _press.x >= 0.0 and e.position.distance_to(_press) < 24.0:
			_press = Vector2(-1, -1)
			tapped.emit(type_key)
