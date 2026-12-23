extends Control
## A small drawn picture for a reward or a hero strength that the town icons
## do not cover: mana, spell power, luck, travel, a lit hearth, a candle
## memory, the gold candle of the homecoming and a lantern. Each picture fills the control's square, so one
## script serves every size. `town_icon.gd` draws attack, defence, morale,
## shots and battles.

const KINDS := ["mana", "power", "luck", "movement", "hearth", "candle", "candle_gold", "lantern", "lantern_dark"]

const MapArt := preload("res://ui/map/sprites.gd")
const GoldCandle := preload("res://ui/gold_candle.gd")
const OUTLINE := Color(0.08, 0.06, 0.05, 0.9)
const GOLD := Color(1.0, 0.8, 0.36)
const FLAME := Color(1.0, 0.78, 0.33)
const ICE := Color(0.55, 0.8, 1.0)

var kind := "mana"

func _init(k: String = "mana", px: float = 28.0) -> void:
	kind = k
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	match kind:
		"mana": _mana(o, s)
		"power": _power(o, s)
		"luck": _clover(o, s)
		"movement": _boot(o, s)
		"hearth": _hearth(o, s)
		"candle": _art(o, s, "candle", Vector2(0.45, 0.12), ICE)
		"candle_gold": _art(o, s, "candle_gold", Vector2(0.45, 0.12), FLAME)
		"lantern": _art(o, s, "lantern", Vector2(0.69, 0.44), FLAME)
		"lantern_dark": _art(o, s, "lantern", Vector2(0.69, 0.44), Color(0.4, 0.55, 0.9, 0.0), Color(0.5, 0.56, 0.72))

## Maps a point in a 0..1 square to the control.
func _p(o: Vector2, s: float, x: float, y: float) -> Vector2:
	return o + Vector2(x, y) * s

func _poly(o: Vector2, s: float, pts: Array, fill: Color, line := OUTLINE, width := 1.5) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(_p(o, s, p.x, p.y))
	draw_colored_polygon(out, fill)
	if width > 0.0:
		out.append(out[0])
		draw_polyline(out, line, width, true)

func _glow(c: Vector2, r: float, tint: Color, alpha: float) -> void:
	for n in range(5, 0, -1):
		draw_circle(c, r * n / 5.0, Color(tint, alpha * (6 - n) * 0.07), true, -1.0, true)

## A blue drop of mana with a white glint.
func _mana(o: Vector2, s: float) -> void:
	var pts := []
	# A teardrop: pointed at the top, round at the bottom.
	for i in range(32):
		var t := TAU * i / 32.0
		pts.append(Vector2(0.5 + 0.36 * sin(t) * sin(t * 0.5), 0.5 - 0.42 * cos(t)))
	_glow(_p(o, s, 0.5, 0.62), s * 0.48, ICE, 0.7)
	_poly(o, s, pts, Color(0.28, 0.55, 0.95))
	var inner := []
	for p: Vector2 in pts:
		inner.append(Vector2(0.5, 0.66) + (p - Vector2(0.5, 0.66)) * 0.6)
	_poly(o, s, inner, Color(0.5, 0.78, 1.0), OUTLINE, 0.0)
	draw_circle(_p(o, s, 0.4, 0.64), s * 0.07, Color(1, 1, 1, 0.9), true, -1.0, true)

## A violet star of spell power.
func _power(o: Vector2, s: float) -> void:
	_glow(_p(o, s, 0.5, 0.5), s * 0.5, Color(0.75, 0.55, 1.0), 0.8)
	var pts := []
	for i in range(10):
		var r := 0.44 if i % 2 == 0 else 0.18
		var a := TAU * i / 10.0 - PI / 2.0
		pts.append(Vector2(0.5, 0.52) + Vector2(cos(a), sin(a)) * r)
	_poly(o, s, pts, Color(0.72, 0.5, 1.0))
	draw_circle(_p(o, s, 0.5, 0.52), s * 0.1, Color(1, 0.95, 1.0), true, -1.0, true)

## A four-leaf clover for luck.
func _clover(o: Vector2, s: float) -> void:
	var leaf := Color(0.36, 0.74, 0.34)
	draw_line(_p(o, s, 0.5, 0.52), _p(o, s, 0.66, 0.94), Color(0.25, 0.5, 0.22), maxf(2.0, s * 0.06), true)
	for a: float in [-PI * 0.75, -PI * 0.25, PI * 0.25, PI * 0.75]:
		var c := Vector2(0.5, 0.48) + Vector2(cos(a), sin(a)) * 0.2
		var side := Vector2(-sin(a), cos(a)) * 0.075
		draw_circle(_p(o, s, c.x + side.x, c.y + side.y), s * 0.14, leaf, true, -1.0, true)
		draw_circle(_p(o, s, c.x - side.x, c.y - side.y), s * 0.14, leaf, true, -1.0, true)
		draw_circle(_p(o, s, c.x + side.x, c.y + side.y), s * 0.14, OUTLINE, false, 1.2, true)
		draw_circle(_p(o, s, c.x - side.x, c.y - side.y), s * 0.14, OUTLINE, false, 1.2, true)
	draw_circle(_p(o, s, 0.5, 0.48), s * 0.07, Color(0.7, 0.92, 0.5), true, -1.0, true)

## A travelling boot with a wing of speed lines behind it.
func _boot(o: Vector2, s: float) -> void:
	var leather := Color(0.6, 0.38, 0.2)
	_poly(o, s, [Vector2(0.36, 0.1), Vector2(0.62, 0.1), Vector2(0.62, 0.58), Vector2(0.9, 0.7),
		Vector2(0.92, 0.88), Vector2(0.3, 0.88), Vector2(0.3, 0.5)], leather)
	_poly(o, s, [Vector2(0.33, 0.1), Vector2(0.65, 0.1), Vector2(0.65, 0.2), Vector2(0.33, 0.2)], Color(0.82, 0.62, 0.36))
	_poly(o, s, [Vector2(0.3, 0.82), Vector2(0.92, 0.82), Vector2(0.92, 0.9), Vector2(0.3, 0.9)], Color(0.3, 0.2, 0.12))
	for i in range(3):
		var y := 0.38 + i * 0.16
		draw_line(_p(o, s, 0.06, y), _p(o, s, 0.24, y), Color(0.55, 0.85, 1.0, 0.9), maxf(1.5, s * 0.05), true)

## A cottage with a warm fire in its window and smoke from the chimney.
func _hearth(o: Vector2, s: float) -> void:
	_glow(_p(o, s, 0.5, 0.66), s * 0.42, FLAME, 0.6)
	_poly(o, s, [Vector2(0.66, 0.14), Vector2(0.76, 0.14), Vector2(0.76, 0.4), Vector2(0.66, 0.34)], Color(0.5, 0.42, 0.38))
	_poly(o, s, [Vector2(0.18, 0.5), Vector2(0.82, 0.5), Vector2(0.82, 0.92), Vector2(0.18, 0.92)], Color(0.78, 0.66, 0.5))
	_poly(o, s, [Vector2(0.08, 0.54), Vector2(0.5, 0.18), Vector2(0.92, 0.54)], Color(0.7, 0.3, 0.22))
	_poly(o, s, [Vector2(0.36, 0.6), Vector2(0.64, 0.6), Vector2(0.64, 0.84), Vector2(0.36, 0.84)], Color(1.0, 0.62, 0.22))
	_poly(o, s, [Vector2(0.5, 0.64), Vector2(0.58, 0.8), Vector2(0.42, 0.8)], Color(1.0, 0.92, 0.55), OUTLINE, 0.0)
	for i in range(2):
		draw_circle(_p(o, s, 0.73 + i * 0.06, 0.08 - i * 0.04), s * (0.05 + i * 0.02), Color(0.85, 0.85, 0.9, 0.55), true, -1.0, true)

## A painted map sprite, fitted to the square, with a glow at `light`, given
## as a fraction of the sprite.
func _art(o: Vector2, s: float, key: String, light: Vector2, tint: Color, mod := Color.WHITE) -> void:
	var tex: Texture2D = GoldCandle.texture() if key == "candle_gold" else MapArt.scenery(key)
	if tex == null:
		return
	var ts := tex.get_size()
	var h := s * 0.96
	var w := h * ts.x / ts.y
	if w > s:
		w = s
		h = w * ts.y / ts.x
	var r := Rect2(o + Vector2((s - w) * 0.5, (s - h) * 0.5), Vector2(w, h))
	var at := r.position + r.size * light
	if tint.a > 0.0:
		_glow(at, s * 0.42, tint, tint.a)
	draw_texture_rect(tex, r, false, mod)
	if tint.a > 0.0:
		draw_circle(at, s * 0.06, Color(1.0, 0.97, 0.8, 0.9), true, -1.0, true)
