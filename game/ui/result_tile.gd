extends "res://ui/unit_tile.gd"
## One stack on the battle result: its picture, the creatures left in the
## band, and a red mark with the number lost. A stack that fell shows grey.

const LOSS := Color(0.78, 0.2, 0.18)

## Creatures that fell in the battle.
var lost := 0

func _init(t: String = "", start: int = 0, left: int = 0, px: float = 76.0) -> void:
	super(t, left, px)
	lost = maxi(0, start - left)
	band_text = str(left)
	if t != "":
		tooltip_text = "%s, %d lost" % [Creatures.group_text(t, left), lost]

func _draw() -> void:
	super()
	var r := Rect2(Vector2(1, 1), size - Vector2(2, 2))
	if count <= 0:
		draw_rect(Rect2(r.position, r.size - Vector2(0, BAND)), Color(0.04, 0.04, 0.07, 0.6))
	if lost <= 0:
		return
	var font := get_theme_default_font()
	var text := "−%d" % lost
	var px := 19
	var bw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 12
	var br := Rect2(Vector2(r.end.x - bw, r.position.y), Vector2(bw, 25))
	draw_rect(br, LOSS)
	draw_rect(br, Color(0.1, 0.02, 0.02, 0.9), false, 1.5)
	draw_string(font, br.position + Vector2(6, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1, 0.94, 0.9))
