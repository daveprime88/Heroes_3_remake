extends Control
## The small gold gem that marks a spell the player has not yet seen in the
## spellbook. It is the gem that the spellbook draws beside its title, in
## gold, on a dark round shadow, so that it reads on a button, on parchment
## and on a painting. It takes no taps and draws only when it changes.

const GOLD := Color("ffd36e")
const RIM := Color("3a2410")
const SHADOW := Color(0.02, 0.03, 0.06, 0.6)

func _init(px := 22.0) -> void:
	name = "NewMark"
	custom_minimum_size = Vector2(px, px)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0
	draw_circle(c, r, SHADOW, true, -1.0, true)
	var g := r * 0.86
	_gem(c, g, RIM)
	_gem(c, g - maxf(1.5, r * 0.14), GOLD)
	var inner := g - maxf(1.5, r * 0.14)
	draw_colored_polygon(PackedVector2Array([c - Vector2(0, inner), c - Vector2(inner * 0.73, 0), c + Vector2(0, inner)]), GOLD.lightened(0.45))

func _gem(c: Vector2, r: float, tint: Color) -> void:
	var a := Vector2(0, r)
	var b := Vector2(r * 0.73, 0)
	draw_colored_polygon(PackedVector2Array([c - a, c + b, c + a, c - b]), tint)
