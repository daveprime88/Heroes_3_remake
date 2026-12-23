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
## The width of the house in the chip of troops that stay.
const KEEP_HOUSE := 13.0

var type_key := ""
var count := 0
## Text in the band. Empty shows the count. If the text does not fit the
## tile, the band shows the count alone.
var band_text := ""
## A small green note in the top right corner, such as "+6".
var badge := ""
## How many of the group stay in the town, as a house and the number at the
## left end of the count band, with the count beside it. Zero draws nothing.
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
	if keep > 0:
		room = count_rect().size.x - 2.0
	var options := []
	if band_text != "":
		options.append(band_text)
	options.append(str(count))
	options.append("%dk" % (count / 1000) if count >= 10000 else str(count))
	# Beside a house chip the count may take one size smaller.
	var sizes: Array = BAND_PX if keep <= 0 else BAND_PX + [13]
	for t in options:
		for px in sizes:
			if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room:
				return [t, px]
	return [options[-1], sizes[-1]]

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
		var at := count_rect()
		draw_string(font, Vector2(at.position.x, band.position.y + band_h * 0.5 + px * 0.36), fit[0], HORIZONTAL_ALIGNMENT_CENTER, at.size.x, px, UI.INK)
	if keep > 0:
		_draw_keep(font)
	if badge != "":
		var br := badge_rect()
		draw_rect(br, UI.GREEN.darkened(0.45))
		draw_string(font, br.position + Vector2(5, 16), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.9, 1, 0.88))
	draw_rect(r, Color(FRAME_GOLD, 0.7), false, 1.5)

## The green note in the top right corner.
func badge_rect() -> Rect2:
	var r := _box()
	var bw := get_theme_default_font().get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10
	return Rect2(Vector2(r.end.x - bw, r.position.y), Vector2(bw, 21))

## The house chip at the left end of the count band, so that it never covers
## the troop or the green note above it.
func keep_rect() -> Rect2:
	if keep <= 0:
		return Rect2()
	var r := _box()
	var w := get_theme_default_font().get_string_size(str(keep), HORIZONTAL_ALIGNMENT_LEFT, -1, _keep_px()).x
	return Rect2(Vector2(r.position.x, r.end.y - BAND), Vector2(KEEP_HOUSE + w + 4.0, BAND))

## The part of the band that the count is centred in: all of it, or the rest
## beside the house chip.
func count_rect() -> Rect2:
	var r := _box()
	var band := Rect2(Vector2(r.position.x, r.end.y - BAND), Vector2(r.size.x, BAND))
	if keep <= 0:
		return band
	var k := keep_rect()
	return Rect2(Vector2(k.end.x + 1.0, band.position.y), Vector2(band.end.x - k.end.x - 1.0, BAND))

## The tile inside its frame, at its laid-out size or, before layout, its
## smallest size.
func _box() -> Rect2:
	var s := Vector2(maxf(size.x, custom_minimum_size.x), maxf(size.y, custom_minimum_size.y))
	return Rect2(Vector2(1, 1), s - Vector2(2, 2))

## The size of the number in the house chip: the band's, or smaller on a
## small picture.
func _keep_px() -> int:
	return BAND_PX[-1] if maxf(size.x, custom_minimum_size.x) < 72.0 else BAND_PX[0]

## A house and the number that stays, on a dark red chip at the left end of
## the count band.
func _draw_keep(font: Font) -> void:
	var kr := keep_rect()
	draw_rect(kr, Color(0.3, 0.12, 0.08, 0.95))
	var o := kr.position + Vector2(1.5, (BAND - 13.0) * 0.5)
	draw_colored_polygon(PackedVector2Array([o + Vector2(2, 6), o + Vector2(10, 6), o + Vector2(10, 13), o + Vector2(2, 13)]), Color(0.86, 0.78, 0.62))
	draw_colored_polygon(PackedVector2Array([o + Vector2(0, 6.5), o + Vector2(6, 0), o + Vector2(12, 6.5)]), Color(0.9, 0.42, 0.3))
	var px := _keep_px()
	draw_string(font, Vector2(kr.position.x + KEEP_HOUSE + 1.5, kr.position.y + BAND * 0.5 + px * 0.36), str(keep), HORIZONTAL_ALIGNMENT_LEFT, -1, px, UI.INK)

func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN:
		_tap.cancel()

func _gui_input(e: InputEvent) -> void:
	if _tap.feed(e):
		tapped.emit(type_key)
