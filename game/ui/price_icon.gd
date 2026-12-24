class_name PriceIcon
extends Texture2D
## The icon after the words of a purchase button: a coin for the gold in the
## words, then each material of the price as its picture and count. A count
## that the stock cannot cover is red. A price without materials is the coin
## alone, as before materials existed.

const TownIcon := preload("res://ui/town_icon.gd")

## The colour of a count that the stock cannot cover.
const SHORT := Color(1.0, 0.52, 0.45)
const GAP := 8.0

var _px := 24
var _text_px := 18
## [texture, count text, colour] for the coin and each material.
var _parts: Array = []
var _w := 0.0
## The count of each material that the icon shows, by key.
var shows := {}
## The materials whose count shows red, because the stock cannot cover it.
var lacks: Array[String] = []

## Without `coin`, the icon shows the materials alone, for words that
## already say "gold".
func _init(price: Dictionary = {}, short: Dictionary = {}, height: int = 24, coin := true) -> void:
	_px = height
	_text_px = int(round(height * 0.78))
	if coin:
		_parts.append([TownIcon.coin_texture(height), "", Color.WHITE])
	for key in Materials.keys():
		var n := int(price.get(key, 0))
		if n > 0:
			shows[key] = n
			if short.has(key):
				lacks.append(key)
			_parts.append([ResourceArt.texture(key), str(n), SHORT if short.has(key) else Color.WHITE])
	var font := ThemeDB.fallback_font
	for p in _parts:
		_w += _pic_w(p[0])
		if p[1] != "":
			_w += 3.0 + font.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, _text_px).x
	_w += GAP * (_parts.size() - 1)

func _pic_w(tex: Texture2D) -> float:
	if tex == null:
		return 0.0
	var sz := tex.get_size()
	return _px * sz.x / sz.y

func _get_width() -> int:
	return int(ceil(_w))

func _get_height() -> int:
	return _px

func _has_alpha() -> bool:
	return true

func _draw(to_canvas_item: RID, pos: Vector2, modulate: Color, transpose: bool) -> void:
	_draw_rect(to_canvas_item, Rect2(pos, Vector2(_w, _px)), false, modulate, transpose)

func _draw_rect(to_canvas_item: RID, rect: Rect2, _tile: bool, modulate: Color, _transpose: bool) -> void:
	var k := rect.size.y / float(_px)
	var font := ThemeDB.fallback_font
	var text_px := maxi(8, int(round(_text_px * k)))
	var x := rect.position.x
	var base := rect.position.y + (rect.size.y + font.get_ascent(text_px) - font.get_descent(text_px)) / 2.0
	for p in _parts:
		var tex: Texture2D = p[0]
		var w := _pic_w(tex) * k
		if tex != null:
			tex.draw_rect(to_canvas_item, Rect2(x, rect.position.y, w, rect.size.y), false, modulate)
		x += w
		if p[1] != "":
			x += 3.0 * k
			font.draw_string(to_canvas_item, Vector2(x, base), p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, text_px, p[2] * modulate)
			x += font.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, text_px).x
		x += GAP * k

func _draw_rect_region(to_canvas_item: RID, rect: Rect2, _src_rect: Rect2, modulate: Color, transpose: bool, _clip_uv: bool) -> void:
	_draw_rect(to_canvas_item, rect, false, modulate, transpose)
