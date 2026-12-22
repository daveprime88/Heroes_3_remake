extends Control
## The experience from a battle as a bar toward the next level. The part the
## hero had before shows dim, and the new part fills in bright blue. If the
## hero reaches a new level, the bar fills to the end and `filled` fires, so
## a "Level up!" mark can show. If the battle gives more than one level, the
## right end names the level the hero reaches. With reduced motion it shows
## full at once.

signal filled

const FILL_TIME := 0.9
const TRACK := Color(0.08, 0.1, 0.16)
const OLD := Color(0.3, 0.46, 0.66)
const NEW := Color(0.55, 0.8, 1.0)

var xp_from := 0
var xp_to := 0
var _k := 0.0

func _init(from: int = 0, to: int = 0, width: float = 300.0) -> void:
	xp_from = from
	xp_to = maxi(from, to)
	custom_minimum_size = Vector2(width, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _ready() -> void:
	if Sound.reduced_motion or xp_to == xp_from:
		_k = 1.0
		set_process(false)
		# The mark beside the bar connects before the bar enters the tree.
		if level_rises():
			filled.emit()

## True when the experience reaches a new level.
func level_rises() -> bool:
	return levels_gained() > 0

## The number of levels the experience gives.
func levels_gained() -> int:
	return Progression.level_for_xp(xp_to) - Progression.level_for_xp(xp_from)

## The name at the right end of the bar: the next level, or the level that
## the hero reaches when the battle gives more than one.
func right_label() -> String:
	var lvl: int = _band()[0]
	return "Level %d" % (lvl + maxi(1, levels_gained()))

## The level before the battle, and the experience at its start and at the
## next level. At the highest level both ends are the same.
func _band() -> Array:
	var lvl := Progression.level_for_xp(xp_from)
	var lo: int = Progression.LEVEL_XP[lvl - 1]
	var hi: int = Progression.LEVEL_XP[lvl] if lvl < Progression.LEVEL_XP.size() else lo
	return [lvl, lo, hi]

## How far the bar is filled, from 0 to 1, when the fill has finished.
func final_fill() -> float:
	var b := _band()
	if b[2] <= b[1]:
		return 1.0
	return clampf(float(xp_to - b[1]) / float(b[2] - b[1]), 0.0, 1.0)

func _process(delta: float) -> void:
	_k = minf(1.0, _k + delta / FILL_TIME)
	queue_redraw()
	if _k >= 1.0:
		set_process(false)
		if level_rises():
			filled.emit()

func _draw() -> void:
	var b := _band()
	var lo: int = b[1]
	var hi: int = b[2]
	var span := float(maxi(1, hi - lo))
	var r := Rect2(Vector2(0, 4), Vector2(size.x, size.y - 8))
	draw_rect(r, TRACK)
	var old := clampf((xp_from - lo) / span, 0.0, 1.0) if hi > lo else 1.0
	var now := lerpf(old, final_fill(), ease(_k, 0.4))
	draw_rect(Rect2(r.position, Vector2(r.size.x * old, r.size.y)), OLD)
	if now > old:
		draw_rect(Rect2(r.position + Vector2(r.size.x * old, 0), Vector2(r.size.x * (now - old), r.size.y)), NEW)
	var edge := UI.GOLD if level_rises() and _k >= 1.0 else Color(0.82, 0.64, 0.33, 0.85)
	draw_rect(r, edge, false, 2.0)
	var font := get_theme_default_font()
	var px := 16
	var lvl: int = b[0]
	var y := r.position.y + r.size.y * 0.5 + px * 0.36
	var shade := Color(0.02, 0.03, 0.06, 0.9)
	var at := Vector2(r.position.x + 8, y)
	draw_string_outline(font, at, "Level %d" % lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, shade)
	draw_string(font, at, "Level %d" % lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UI.INK)
	if hi > lo:
		var next := right_label()
		at = Vector2(r.position.x, y)
		draw_string_outline(font, at, next, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8, px, 4, shade)
		draw_string(font, at, next, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8, px, UI.GOLD if level_rises() else UI.INK)
