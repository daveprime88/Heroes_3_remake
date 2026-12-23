extends Control
## One group of troops as a picture with its count in a band below, drawn the
## same way as the army strip on the map. A tap emits `tapped`. A press still
## reaches the scroll container behind it, so a swipe that starts here scrolls
## and opens nothing.

signal tapped(type_key: String)

const Tap := preload("res://ui/tap.gd")
const FRAME_GOLD := Color(0.86, 0.68, 0.36)
const BAND := 22.0
## The band's font sizes, largest first. The text takes the largest that fits.
const BAND_PX := [17, 15]

var type_key := ""
var count := 0
## Text in the band. Empty shows the count. If the text does not fit the
## tile, the band shows the count alone.
var band_text := ""
## A small green note in the top right corner, such as "+6".
var badge := ""
## How many of the group stay in the town, as a house and the number in the
## left corner above the count. Zero draws nothing.
var keep := 0
var _tap := Tap.new()

func _init(t: String = "", n: int = 0, px: float = 88.0) -> void:
	type_key = t
	count = n
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tooltip_text = Creatures.group_text(t, n) if t != "" and n > 0 else ""

func label_text() -> String:
	return band_fit()[0]

## The band's text and font size: the band text, else the exact count, else
## the count in thousands, at the largest size that fits the tile's width.
func band_fit() -> Array:
	var font := get_theme_default_font()
	var room := maxf(size.x, custom_minimum_size.x) - 8.0
	var options := []
	if band_text != "":
		options.append(band_text)
	options.append(str(count))
	options.append("%dk" % (count / 1000) if count >= 10000 else str(count))
	for t in options:
		for px in BAND_PX:
			if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room:
				return [t, px]
	return [options[-1], BAND_PX[-1]]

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
		var fit := band_fit()
		var px: int = fit[1]
		draw_string(font, band.position + Vector2(0, band_h * 0.5 + px * 0.36), fit[0], HORIZONTAL_ALIGNMENT_CENTER, band.size.x, px, UI.INK)
	if keep > 0:
		_draw_keep(r, band_h, font)
	if badge != "":
		var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10
		var br := Rect2(Vector2(r.end.x - bw, r.position.y), Vector2(bw, 21))
		draw_rect(br, UI.GREEN.darkened(0.45))
		draw_string(font, br.position + Vector2(5, 16), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.9, 1, 0.88))
	draw_rect(r, Color(FRAME_GOLD, 0.7), false, 1.5)

## A house and the number that stays, on a dark chip in the left corner just
## above the count, clear of the green note in the top right.
func _draw_keep(r: Rect2, band_h: float, font: Font) -> void:
	var text := str(keep)
	var kw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24
	var kr := Rect2(Vector2(r.position.x, r.end.y - band_h - 21), Vector2(kw, 21))
	draw_rect(kr, Color(0.3, 0.12, 0.08, 0.92))
	var o := kr.position + Vector2(3, 3)
	draw_colored_polygon(PackedVector2Array([o + Vector2(2, 8), o + Vector2(14, 8), o + Vector2(14, 15), o + Vector2(2, 15)]), Color(0.86, 0.78, 0.62))
	draw_colored_polygon(PackedVector2Array([o + Vector2(0, 8.5), o + Vector2(8, 1), o + Vector2(16, 8.5)]), Color(0.9, 0.42, 0.3))
	draw_string(font, kr.position + Vector2(20, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.INK)

func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN:
		_tap.cancel()

func _gui_input(e: InputEvent) -> void:
	if _tap.feed(e):
		tapped.emit(type_key)
