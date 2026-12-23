extends Control
## A small drawn icon for a number the player reads at a glance: gold, a
## creature's strengths, and what the inn, forge, lookout and granary give.
## Each icon fills the control's square, so one script serves every size.

const KINDS := ["coin", "health", "attack", "defence", "damage", "speed", "shots", "melee",
	"morale", "sight", "growth", "lock", "hammer", "house", "send", "done", "book"]

const GOLD := Color(1.0, 0.8, 0.36)
const GOLD_DARK := Color(0.62, 0.42, 0.12)
const OUTLINE := Color(0.08, 0.06, 0.05, 0.9)
const STEEL := Color(0.86, 0.9, 0.95)
const STEEL_DARK := Color(0.45, 0.5, 0.58)
const WOOD := Color(0.5, 0.31, 0.16)
const HILT := Color(1.0, 0.86, 0.42)

## The sword's blade, from the guard to the tip, in a 0..1 square. It is wide
## enough to read as a blade at 22 px.
const SWORD_BLADE := [Vector2(0.327, 0.567), Vector2(0.752, 0.142), Vector2(0.905, 0.095),
	Vector2(0.858, 0.248), Vector2(0.433, 0.673)]
## The arrow's shaft width as a share of the square.
const SHAFT_WIDTH := 0.12

static var _coins := {}

var kind := "coin"

func _init(k: String = "coin", px: float = 28.0) -> void:
	kind = k
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

## The function that draws each kind.
const DRAW := {"coin": "_coin", "health": "_heart", "attack": "_sword", "melee": "_crossed",
	"defence": "_shield", "damage": "_burst", "speed": "_chevrons", "shots": "_arrow",
	"morale": "_banner", "sight": "_eye", "growth": "_sheaf", "lock": "_lock",
	"hammer": "_hammer", "house": "_house", "send": "_send", "done": "_done", "book": "_book"}

func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	if DRAW.has(kind):
		call(DRAW[kind], o, s)

## Maps a point in a 0..1 square to the control.
func _p(o: Vector2, s: float, x: float, y: float) -> Vector2:
	return o + Vector2(x, y) * s

func _poly(o: Vector2, s: float, pts: Array, fill: Color, line := OUTLINE, width := -1.0) -> void:
	if width < 0.0:
		width = maxf(1.5, s * 0.05)
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(_p(o, s, p.x, p.y))
	draw_colored_polygon(out, fill)
	out.append(out[0])
	draw_polyline(out, line, width, true)

func _coin(o: Vector2, s: float) -> void:
	var c := _p(o, s, 0.5, 0.5)
	draw_circle(c + Vector2(0, s * 0.05), s * 0.42, GOLD_DARK, true, -1.0, true)
	draw_circle(c, s * 0.42, GOLD, true, -1.0, true)
	draw_circle(c, s * 0.42, OUTLINE, false, 1.5, true)
	draw_circle(c, s * 0.29, GOLD_DARK, false, maxf(1.0, s * 0.06), true)
	draw_arc(c, s * 0.34, PI * 1.1, PI * 1.45, 10, Color(1, 0.97, 0.8, 0.9), maxf(1.0, s * 0.05), true)

func _heart(o: Vector2, s: float) -> void:
	var pts := []
	for i in range(40):
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		pts.append(Vector2(0.5 + x / 38.0, 0.47 - y / 38.0))
	_poly(o, s, pts, Color(0.88, 0.26, 0.24))
	draw_circle(_p(o, s, 0.36, 0.34), s * 0.07, Color(1, 0.8, 0.78, 0.8), true, -1.0, true)

func _sword(o: Vector2, s: float) -> void:
	# A wide steel blade from the lower left to the upper right, with a dark
	# outline, a bright crossguard, a grip and a pommel.
	_poly(o, s, SWORD_BLADE, STEEL)
	draw_line(_p(o, s, 0.4, 0.6), _p(o, s, 0.84, 0.16), STEEL_DARK, maxf(1.0, s * 0.035), true)
	_poly(o, s, [Vector2(0.235, 0.525), Vector2(0.285, 0.475), Vector2(0.525, 0.715), Vector2(0.475, 0.765)], HILT)
	_poly(o, s, [Vector2(0.33, 0.62), Vector2(0.38, 0.67), Vector2(0.264, 0.786), Vector2(0.214, 0.736)], WOOD)
	draw_circle(_p(o, s, 0.2, 0.8), s * 0.075, HILT, true, -1.0, true)
	draw_circle(_p(o, s, 0.2, 0.8), s * 0.075, OUTLINE, false, maxf(1.2, s * 0.04), true)

## Two swords crossed: a creature that fights close and does not shoot.
func _crossed(o: Vector2, s: float) -> void:
	draw_set_transform(o + Vector2(s, 0), 0.0, Vector2(-1, 1))
	_sword(Vector2.ZERO, s)
	draw_set_transform(Vector2.ZERO)
	_sword(o, s)

func _shield(o: Vector2, s: float) -> void:
	var pts := [Vector2(0.16, 0.14), Vector2(0.5, 0.06), Vector2(0.84, 0.14), Vector2(0.82, 0.5),
		Vector2(0.7, 0.74), Vector2(0.5, 0.94), Vector2(0.3, 0.74), Vector2(0.18, 0.5)]
	_poly(o, s, pts, GOLD)
	var inner := []
	for p: Vector2 in pts:
		inner.append(Vector2(0.5, 0.5) + (p - Vector2(0.5, 0.5)) * 0.74 + Vector2(0, 0.02))
	_poly(o, s, inner, Color(0.2, 0.36, 0.62), Color(0, 0, 0, 0), 0.0)
	draw_line(_p(o, s, 0.5, 0.18), _p(o, s, 0.5, 0.82), GOLD, maxf(1.5, s * 0.07), true)

func _burst(o: Vector2, s: float) -> void:
	var pts := []
	for i in range(16):
		var r := 0.46 if i % 2 == 0 else 0.22
		var a := TAU * i / 16.0 - PI / 2.0
		pts.append(Vector2(0.5, 0.5) + Vector2(cos(a), sin(a)) * r)
	_poly(o, s, pts, Color(1.0, 0.55, 0.2))
	draw_circle(_p(o, s, 0.5, 0.5), s * 0.14, Color(1.0, 0.92, 0.6), true, -1.0, true)

func _chevrons(o: Vector2, s: float) -> void:
	for dx: float in [0.0, 0.3]:
		_poly(o, s, [Vector2(0.12 + dx, 0.18), Vector2(0.3 + dx, 0.18), Vector2(0.58 + dx, 0.5),
			Vector2(0.3 + dx, 0.82), Vector2(0.12 + dx, 0.82), Vector2(0.4 + dx, 0.5)], Color(0.45, 0.82, 0.95))

func _arrow(o: Vector2, s: float) -> void:
	# A thick shaft with a dark edge, a large steel head and red feathers.
	draw_line(_p(o, s, 0.16, 0.84), _p(o, s, 0.72, 0.28), OUTLINE, s * SHAFT_WIDTH + 2.0, true)
	draw_line(_p(o, s, 0.16, 0.84), _p(o, s, 0.72, 0.28), Color(0.74, 0.5, 0.28), s * SHAFT_WIDTH, true)
	_poly(o, s, [Vector2(0.94, 0.06), Vector2(0.84, 0.46), Vector2(0.54, 0.16)], STEEL)
	_poly(o, s, [Vector2(0.06, 0.7), Vector2(0.18, 0.58), Vector2(0.32, 0.7), Vector2(0.2, 0.82)], Color(0.9, 0.32, 0.26))
	_poly(o, s, [Vector2(0.3, 0.94), Vector2(0.42, 0.82), Vector2(0.3, 0.68), Vector2(0.18, 0.8)], Color(0.9, 0.32, 0.26))

func _banner(o: Vector2, s: float) -> void:
	draw_line(_p(o, s, 0.24, 0.08), _p(o, s, 0.24, 0.94), WOOD, maxf(2.0, s * 0.08), true)
	_poly(o, s, [Vector2(0.28, 0.12), Vector2(0.62, 0.2), Vector2(0.9, 0.14), Vector2(0.78, 0.36),
		Vector2(0.9, 0.58), Vector2(0.62, 0.62), Vector2(0.28, 0.56)], Color(0.86, 0.3, 0.26))
	draw_circle(_p(o, s, 0.55, 0.38), s * 0.1, GOLD, true, -1.0, true)
	draw_circle(_p(o, s, 0.24, 0.07), s * 0.06, GOLD, true, -1.0, true)

func _eye(o: Vector2, s: float) -> void:
	var pts := []
	for i in range(32):
		var t := TAU * i / 32.0
		pts.append(Vector2(0.5 + 0.44 * cos(t), 0.5 + 0.26 * sin(t) * pow(absf(sin(t)), 0.2)))
	_poly(o, s, pts, Color(0.96, 0.95, 0.9))
	draw_circle(_p(o, s, 0.5, 0.5), s * 0.19, Color(0.28, 0.56, 0.86), true, -1.0, true)
	draw_circle(_p(o, s, 0.5, 0.5), s * 0.09, Color(0.05, 0.06, 0.1), true, -1.0, true)
	draw_circle(_p(o, s, 0.45, 0.44), s * 0.04, Color.WHITE, true, -1.0, true)

func _sheaf(o: Vector2, s: float) -> void:
	for a: float in [-0.28, 0.0, 0.28]:
		var base := _p(o, s, 0.5, 0.92)
		var top := base + Vector2(sin(a), -cos(a)) * s * 0.82
		draw_line(base, top, GOLD_DARK, maxf(1.5, s * 0.05), true)
		for k in range(4):
			var p := base.lerp(top, 0.62 + k * 0.11)
			for side: float in [-1.0, 1.0]:
				var g := p + Vector2(cos(a), sin(a)) * side * s * 0.05
				draw_circle(g, s * 0.045, GOLD, true, -1.0, true)
		draw_circle(top, s * 0.045, GOLD, true, -1.0, true)
	draw_rect(Rect2(_p(o, s, 0.36, 0.6), Vector2(s * 0.28, s * 0.08)), Color(0.75, 0.3, 0.22))

func _lock(o: Vector2, s: float) -> void:
	draw_arc(_p(o, s, 0.5, 0.42), s * 0.2, PI, TAU, 16, STEEL_DARK, maxf(2.0, s * 0.09), true)
	draw_line(_p(o, s, 0.3, 0.42), _p(o, s, 0.3, 0.5), STEEL_DARK, maxf(2.0, s * 0.09), true)
	draw_line(_p(o, s, 0.7, 0.42), _p(o, s, 0.7, 0.5), STEEL_DARK, maxf(2.0, s * 0.09), true)
	_poly(o, s, [Vector2(0.2, 0.48), Vector2(0.8, 0.48), Vector2(0.8, 0.9), Vector2(0.2, 0.9)], STEEL)
	draw_circle(_p(o, s, 0.5, 0.66), s * 0.06, OUTLINE, true, -1.0, true)
	draw_line(_p(o, s, 0.5, 0.66), _p(o, s, 0.5, 0.8), OUTLINE, maxf(1.5, s * 0.05), true)

## A hammer: a building the player can build now.
func _hammer(o: Vector2, s: float) -> void:
	_poly(o, s, [Vector2(0.56, 0.36), Vector2(0.66, 0.46), Vector2(0.26, 0.9), Vector2(0.14, 0.8)], Color(0.74, 0.5, 0.28))
	_poly(o, s, [Vector2(0.36, 0.3), Vector2(0.58, 0.08), Vector2(0.9, 0.4), Vector2(0.68, 0.62)], STEEL)
	draw_line(_p(o, s, 0.47, 0.19), _p(o, s, 0.79, 0.51), STEEL_DARK, maxf(1.0, s * 0.04), true)

## A house: troops that stay in the town.
func _house(o: Vector2, s: float) -> void:
	_poly(o, s, [Vector2(0.2, 0.48), Vector2(0.8, 0.48), Vector2(0.8, 0.9), Vector2(0.2, 0.9)], Color(0.86, 0.78, 0.62))
	_poly(o, s, [Vector2(0.08, 0.52), Vector2(0.5, 0.1), Vector2(0.92, 0.52)], Color(0.78, 0.32, 0.22))
	_poly(o, s, [Vector2(0.42, 0.64), Vector2(0.58, 0.64), Vector2(0.58, 0.9), Vector2(0.42, 0.9)], WOOD)

## Troops that leave the town for the hero: a small house and a bold arrow
## out of its door. Auto-send and the send card use it.
func _send(o: Vector2, s: float) -> void:
	_poly(o, s, [Vector2(0.06, 0.5), Vector2(0.42, 0.5), Vector2(0.42, 0.88), Vector2(0.06, 0.88)], Color(0.86, 0.78, 0.62))
	_poly(o, s, [Vector2(0.0, 0.53), Vector2(0.24, 0.22), Vector2(0.48, 0.53)], Color(0.78, 0.32, 0.22))
	_poly(o, s, [Vector2(0.3, 0.6), Vector2(0.64, 0.6), Vector2(0.64, 0.44), Vector2(0.98, 0.7),
		Vector2(0.64, 0.96), Vector2(0.64, 0.8), Vector2(0.3, 0.8)], GOLD)

## Done: a white tick on a green disc, in the colours of the Built ribbon.
func _done(o: Vector2, s: float) -> void:
	var c := _p(o, s, 0.5, 0.5)
	draw_circle(c, s * 0.44, Color(0.2, 0.52, 0.26), true, -1.0, true)
	draw_circle(c, s * 0.44, OUTLINE, false, maxf(1.5, s * 0.05), true)
	draw_polyline(PackedVector2Array([_p(o, s, 0.27, 0.52), _p(o, s, 0.44, 0.69), _p(o, s, 0.74, 0.33)]),
		Color(0.96, 1.0, 0.94), maxf(2.0, s * 0.11), true)

## Knowledge: an open book in a blue cover with lines of writing, and a small
## blue spark over its spine for the mana it brings.
func _book(o: Vector2, s: float) -> void:
	var cover := Color(0.2, 0.36, 0.72)
	var page := Color(0.97, 0.93, 0.82)
	_poly(o, s, [Vector2(0.04, 0.38), Vector2(0.5, 0.48), Vector2(0.96, 0.38), Vector2(0.96, 0.9),
		Vector2(0.5, 0.98), Vector2(0.04, 0.9)], cover)
	_poly(o, s, [Vector2(0.1, 0.32), Vector2(0.5, 0.42), Vector2(0.5, 0.9), Vector2(0.1, 0.82)], page)
	_poly(o, s, [Vector2(0.5, 0.42), Vector2(0.9, 0.32), Vector2(0.9, 0.82), Vector2(0.5, 0.9)], page)
	var w := maxf(1.0, s * 0.035)
	for k in range(3):
		var y := 0.5 + k * 0.1
		draw_line(_p(o, s, 0.17, y - 0.01), _p(o, s, 0.43, y + 0.05), STEEL_DARK, w, true)
		draw_line(_p(o, s, 0.57, y + 0.05), _p(o, s, 0.83, y - 0.01), STEEL_DARK, w, true)
	draw_line(_p(o, s, 0.5, 0.42), _p(o, s, 0.5, 0.9), OUTLINE, maxf(1.0, s * 0.04), true)
	_poly(o, s, [Vector2(0.5, 0.02), Vector2(0.56, 0.16), Vector2(0.68, 0.2), Vector2(0.56, 0.24),
		Vector2(0.5, 0.36), Vector2(0.44, 0.24), Vector2(0.32, 0.2), Vector2(0.44, 0.16)], Color(0.55, 0.8, 1.0))

## A coin as a texture, for a button's icon. One texture for each size.
static func coin_texture(px: int = 26) -> Texture2D:
	if _coins.has(px):
		return _coins[px]
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := Vector2(px, px) * 0.5
	var r := px * 0.46
	for y in range(px):
		for x in range(px):
			var d := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(c) / r
			var col := Color(0, 0, 0, 0)
			if d <= 1.0:
				col = OUTLINE if d > 0.88 else (GOLD_DARK if d > 0.62 and d < 0.74 else GOLD)
			elif d <= 1.08:
				col = Color(OUTLINE, (1.08 - d) / 0.08)
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_coins[px] = tex
	return tex
