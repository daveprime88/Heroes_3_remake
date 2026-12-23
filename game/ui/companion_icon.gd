extends Control
## A small drawn picture of a companion's road to the mill: the bridge that
## Bram mends, or the marsh reeds that Odile leads the army through. Each
## picture fills the control's square, so one script serves every size.

const KINDS := ["bridge", "reeds"]

const OUTLINE := Color(0.08, 0.06, 0.05, 0.9)
const WATER := Color(0.2, 0.42, 0.66)
const FOAM := Color(0.62, 0.82, 0.98, 0.9)
const WOOD := Color(0.56, 0.36, 0.18)
const PLANK := Color(0.74, 0.52, 0.28)
const NEW_PLANK := Color(1.0, 0.8, 0.42)
const STONE := Color(0.6, 0.58, 0.56)
const REED := Color(0.42, 0.64, 0.26)
const REED_DARK := Color(0.28, 0.44, 0.16)
const HEAD := Color(0.48, 0.3, 0.16)

var kind := "bridge"

func _init(k: String = "bridge", px: float = 56.0) -> void:
	kind = k
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	match kind:
		"bridge": _bridge(o, s)
		"reeds": _reeds(o, s)

## Maps a point in a 0..1 square to the control.
func _p(o: Vector2, s: float, x: float, y: float) -> Vector2:
	return o + Vector2(x, y) * s

func _poly(o: Vector2, s: float, pts: Array, fill: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(_p(o, s, p.x, p.y))
	draw_colored_polygon(out, fill)
	out.append(out[0])
	draw_polyline(out, OUTLINE, maxf(1.5, s * 0.04), true)

func _water(o: Vector2, s: float, top: float) -> void:
	_poly(o, s, [Vector2(0.02, top), Vector2(0.98, top), Vector2(0.98, 0.94), Vector2(0.02, 0.94)], WATER)
	for i in range(2):
		var y := top + 0.08 + i * 0.1
		var x := 0.14 + i * 0.36
		draw_line(_p(o, s, x, y), _p(o, s, x + 0.22, y), FOAM, maxf(1.2, s * 0.03), true)

## A plank bridge on two stone piers over a river. The middle planks are new.
func _bridge(o: Vector2, s: float) -> void:
	_water(o, s, 0.64)
	for x in [0.16, 0.72]:
		_poly(o, s, [Vector2(x, 0.56), Vector2(x + 0.12, 0.56), Vector2(x + 0.14, 0.86), Vector2(x - 0.02, 0.86)], STONE)
	_poly(o, s, [Vector2(0.04, 0.46), Vector2(0.96, 0.46), Vector2(0.96, 0.58), Vector2(0.04, 0.58)], PLANK)
	_poly(o, s, [Vector2(0.38, 0.46), Vector2(0.62, 0.46), Vector2(0.62, 0.58), Vector2(0.38, 0.58)], NEW_PLANK)
	var w := maxf(1.5, s * 0.045)
	draw_line(_p(o, s, 0.04, 0.3), _p(o, s, 0.96, 0.3), WOOD, w, true)
	for i in range(5):
		var x := 0.08 + i * 0.21
		draw_line(_p(o, s, x, 0.28), _p(o, s, x, 0.47), WOOD, w, true)

## Tall reeds with brown heads, standing in marsh water.
func _reeds(o: Vector2, s: float) -> void:
	_water(o, s, 0.7)
	var w := maxf(1.8, s * 0.05)
	var stems := [[0.2, 0.36, -0.06], [0.36, 0.18, 0.0], [0.52, 0.28, 0.05], [0.68, 0.14, -0.03], [0.82, 0.34, 0.07]]
	for st in stems:
		var x: float = st[0]
		var top: float = st[1]
		var lean: float = st[2]
		draw_line(_p(o, s, x, 0.86), _p(o, s, x + lean, top), REED_DARK, w + 1.5, true)
		draw_line(_p(o, s, x, 0.86), _p(o, s, x + lean, top), REED, w, true)
		var head := _p(o, s, x + lean * 0.9, top + 0.1)
		draw_rect(Rect2(head - Vector2(s * 0.035, s * 0.08), Vector2(s * 0.07, s * 0.16)), HEAD, true)
		draw_rect(Rect2(head - Vector2(s * 0.035, s * 0.08), Vector2(s * 0.07, s * 0.16)), OUTLINE, false, maxf(1.0, s * 0.02))
	# Two leaves bend out from the base.
	draw_line(_p(o, s, 0.44, 0.86), _p(o, s, 0.26, 0.6), REED, w, true)
	draw_line(_p(o, s, 0.6, 0.86), _p(o, s, 0.78, 0.62), REED, w, true)
