extends RefCounted
## Cosmetic effects for the battle screen: particles, short impact shapes,
## scorch marks, a screen flash and the ambient life of each battlefield.
##
## Nothing here reads or changes the battle rules. A fixed-seed generator keeps
## the effects the same from run to run, and the rules' generator is never used.
## The battle screen calls update() once per frame with the playback speed
## already applied, so effects keep pace with "Speed ×2".

## Where the effect is drawn: under the stacks, on the ground, or above them.
const GROUND := 0
const AIR := 1

var parts: Array = []
var shapes: Array = []
var motes: Array = []
var flash_color := Color(1, 1, 1, 0)
var flash_t := 0.0
var flash_life := 0.0
## Screen-shake strength in pixels. It decays to zero in a fraction of a second.
var shake := 0.0
## Darkens the sky for a large spell. The battle screen drives it from 0 to 1.
var dim := 0.0
var terrain := "glade"
var time := 0.0
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.seed = 7151

## Drops every effect in flight but keeps scorch marks on the ground.
## The battle screen calls this when the player skips the playback.
func clear() -> void:
	parts.clear()
	shapes = shapes.filter(func(s): return s["kind"] == "scorch")
	flash_t = 0.0
	shake = 0.0
	dim = 0.0

func update(delta: float) -> void:
	time += delta
	for p in parts:
		p["t"] += delta
		p["vel"] += Vector2(0, p["grav"]) * delta
		p["vel"] *= maxf(0.0, 1.0 - p["drag"] * delta)
		p["pos"] += p["vel"] * delta
	parts = parts.filter(func(p): return p["t"] < p["life"])
	for s in shapes:
		s["t"] += delta
	shapes = shapes.filter(func(s): return s["t"] < s["life"])
	flash_t = maxf(0.0, flash_t - delta)
	shake = maxf(0.0, shake - delta * 40.0)

## True while any effect moves: particles, shapes, the flash, the shake or
## the dimmed sky.
func busy() -> bool:
	return not parts.is_empty() or not shapes.is_empty() or flash_t > 0.0 or shake > 0.0 or dim > 0.0

# --- Spawning ------------------------------------------------------------

## Throws `n` particles out from `pos`. Options: dir and spread (radians) aim
## the throw, grav pulls down, drag slows, jitter scatters the start point,
## shape is dot, soft, spark or star, and layer is GROUND or AIR.
func burst(pos: Vector2, color: Color, n: int, speed: float, life: float, size: float, opts: Dictionary = {}) -> void:
	var dir: Vector2 = opts.get("dir", Vector2.ZERO)
	var spread: float = opts.get("spread", TAU)
	var jitter: float = opts.get("jitter", 0.0)
	for i in n:
		var a := rng.randf() * TAU
		if dir != Vector2.ZERO:
			a = dir.angle() + rng.randf_range(-spread / 2.0, spread / 2.0)
		parts.append({
			"pos": pos + Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter) * 0.6),
			"vel": Vector2(cos(a), sin(a)) * speed * rng.randf_range(0.45, 1.0),
			"t": 0.0, "life": life * rng.randf_range(0.7, 1.0), "size": size * rng.randf_range(0.6, 1.0),
			"color": color, "grav": opts.get("grav", 0.0), "drag": opts.get("drag", 2.5),
			"shape": opts.get("shape", "dot"), "layer": opts.get("layer", AIR)})

## Adds one drawn shape: glow, thrust, slash, claw, ring, bolt, scorch,
## column, dome, swirl or rune. Options: dir, from (where a bolt starts), layer.
func add(kind: String, pos: Vector2, life: float, color: Color, size: float, opts: Dictionary = {}) -> void:
	var s := {"kind": kind, "pos": pos, "t": 0.0, "life": life, "color": color, "size": size,
		"dir": opts.get("dir", Vector2.RIGHT), "from": opts.get("from", pos), "layer": opts.get("layer", AIR)}
	if kind == "bolt":
		s["pts"] = _bolt_points(s["from"], pos)
	shapes.append(s)

func flash(color: Color, life: float) -> void:
	flash_color = color
	flash_t = life
	flash_life = life

func _bolt_points(a: Vector2, b: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var n := 7
	var side := (b - a).orthogonal().normalized()
	for i in range(1, n):
		pts.append(a.lerp(b, float(i) / n) + side * rng.randf_range(-14.0, 14.0))
	pts.append(b)
	return pts

# --- Drawing -------------------------------------------------------------

func draw(ci: CanvasItem, layer: int) -> void:
	for s in shapes:
		if s["layer"] == layer:
			_draw_shape(ci, s)
	for p in parts:
		if p["layer"] != layer:
			continue
		var k: float = p["t"] / p["life"]
		var c: Color = p["color"]
		c.a *= 1.0 - k * k
		var sz: float = p["size"] * (1.0 - 0.45 * k)
		var pos: Vector2 = p["pos"]
		match p["shape"]:
			"spark":
				var v: Vector2 = p["vel"]
				ci.draw_line(pos, pos - v.limit_length(1.0) * sz * 3.0, c, maxf(1.0, sz * 0.6))
			"star":
				star(ci, pos, sz, c)
			"soft":
				ci.draw_circle(pos, sz, Color(c, c.a * 0.3))
				ci.draw_circle(pos, sz * 0.5, Color(c, c.a * 0.6))
			_:
				ci.draw_circle(pos, sz, c)

func draw_flash(ci: CanvasItem, area: Vector2) -> void:
	if flash_t <= 0.0 or flash_life <= 0.0:
		return
	var c := flash_color
	c.a *= flash_t / flash_life
	ci.draw_rect(Rect2(Vector2(-40, -40), area + Vector2(80, 80)), c)

func _draw_shape(ci: CanvasItem, s: Dictionary) -> void:
	var k: float = s["t"] / s["life"]
	var fade := 1.0 - k
	var c: Color = s["color"]
	var p: Vector2 = s["pos"]
	var d: Vector2 = s["dir"]
	var sz: float = s["size"]
	match s["kind"]:
		"glow":
			for i in 4:
				ci.draw_circle(p, sz * (0.35 + 0.22 * i) * (0.75 + 0.35 * k), Color(c, c.a * fade * 0.2))
		"thrust":
			var reach := sz * (0.5 + 0.8 * minf(1.0, k * 3.0))
			ci.draw_line(p - d * reach, p + d * reach * 0.35, Color(c, c.a * fade), 7.0 * fade + 1.0)
			ci.draw_line(p - d * reach * 0.7, p + d * reach * 0.3, Color(1, 1, 1, fade), 2.5 * fade + 0.5)
		"slash":
			# A crescent swept across the target, square to the attack direction.
			var base := d.angle()
			var swept := minf(1.0, k * 2.2)
			var pts := PackedVector2Array()
			for i in 10:
				var a := base - 1.3 + 2.6 * swept * i / 9.0
				pts.append(p - d * sz * 0.35 + Vector2(cos(a), sin(a)) * sz)
			ci.draw_polyline(pts, Color(c, c.a * fade), 6.0 * fade + 1.0, true)
			ci.draw_polyline(pts, Color(1, 1, 1, fade * 0.9), 2.0 * fade + 0.5, true)
		"claw":
			var n := d.orthogonal()
			var slant := d.rotated(0.7)
			for i in 3:
				var a0 := p + n * (i - 1) * 9.0 - slant * sz * 0.5
				ci.draw_line(a0, a0 + slant * sz * minf(1.0, k * 3.0), Color(c, c.a * fade), 4.0 * fade + 1.0)
		"ring":
			var r := sz * (0.25 + k)
			ci.draw_polyline(ellipse(p, r, r * 0.36, 28, true), Color(c, c.a * fade), 5.0 * fade + 1.0, true)
		"bolt":
			var flick := 0.6 + 0.4 * sin(s["t"] * 90.0)
			var a := (1.0 if k < 0.45 else fade * 1.8) * flick
			ci.draw_polyline(s["pts"], Color(c, c.a * a * 0.5), 9.0, true)
			ci.draw_polyline(s["pts"], Color(c, c.a * a), 4.0, true)
			ci.draw_polyline(s["pts"], Color(1, 1, 1, a), 1.5, true)
		"scorch":
			var a := 0.42 * (1.0 - k * k)
			ci.draw_colored_polygon(ellipse(p, sz, sz * 0.36, 20), Color(0.08, 0.05, 0.03, a))
			ci.draw_colored_polygon(ellipse(p, sz * 0.6, sz * 0.22, 16), Color(0.05, 0.03, 0.02, a))
		"column":
			# A shaft of light rising from the ground. It brightens, then fades.
			var a := sin(PI * k) * c.a
			var w := sz * 0.55
			var h := sz * 2.6
			ci.draw_polygon(PackedVector2Array([p + Vector2(-w, 0), p + Vector2(w, 0), p + Vector2(w * 0.5, -h), p + Vector2(-w * 0.5, -h)]),
				PackedColorArray([Color(c, a * 0.5), Color(c, a * 0.5), Color(c, 0), Color(c, 0)]))
			ci.draw_colored_polygon(ellipse(p, w * 1.2, w * 0.42, 20), Color(c, a * 0.35))
		"dome":
			var grow := minf(1.0, k * 3.5)
			var r := sz * (0.6 + 0.4 * grow)
			var a := c.a * (1.0 if k < 0.6 else (1.0 - k) / 0.4)
			ci.draw_arc(p, r, PI, TAU, 28, Color(c, a), 3.0, true)
			ci.draw_arc(p, r * 0.92, PI * 1.1, PI * 1.45, 10, Color(1, 1, 1, a * 0.8), 2.0, true)
			ci.draw_polyline(ellipse(p, r, r * 0.34, 28, true), Color(c, a * 0.8), 2.0, true)
		"swirl":
			for i in 3:
				var a0 := k * TAU * 1.4 + i * 2.1
				ci.draw_arc(p + Vector2(0, -i * sz * 0.35), sz * (0.75 - 0.12 * i), a0, a0 + 1.7, 12, Color(c, c.a * fade), 2.5, true)
		"rune":
			var r := sz * (1.3 - 0.3 * minf(1.0, k * 3.0))
			var a := c.a * (1.0 if k < 0.7 else (1.0 - k) / 0.3)
			ci.draw_arc(p, r, 0, TAU, 32, Color(c, a), 2.5, true)
			for i in 6:
				var an := k * 2.0 + TAU * i / 6.0
				ci.draw_line(p + Vector2(cos(an), sin(an)) * r * 0.75, p + Vector2(cos(an), sin(an)) * r * 1.15, Color(c, a), 2.5)

# --- Ambient life --------------------------------------------------------

## Scatters the drifting motes once. Positions are stored as fractions of the
## screen, so a resize or rotation needs no new setup.
func setup_ambient(t: String) -> void:
	terrain = t
	motes.clear()
	var n: int = {"shore": 54, "market": 20}.get(t, 24)
	for i in n:
		motes.append({"p": Vector2(rng.randf(), rng.randf()), "ph": rng.randf() * TAU, "s": rng.randf_range(0.55, 1.0)})

## Ground layer: cloud shadows drifting over a grass field.
func draw_ambient_ground(ci: CanvasItem, area: Vector2, reduced: bool) -> void:
	if reduced or not terrain in ["glade", "meadow"]:
		return
	for i in 3:
		var x := fmod(time * 12.0 + i * (area.x + 700.0) / 3.0, area.x + 700.0) - 350.0
		var y := area.y * (0.3 + 0.22 * i)
		for j in 3:
			ci.draw_colored_polygon(ellipse(Vector2(x, y), 240.0 + 50.0 * j, 80.0 + 18.0 * j, 24), Color(0.02, 0.05, 0.03, 0.03))

## Air layer: fireflies, pollen, market dust, rain and the painted lights.
## `bg` is where the backdrop painting is drawn, so a painted lamp gets its glow.
func draw_ambient_air(ci: CanvasItem, area: Vector2, bg: Rect2, lights: Array, reduced: bool) -> void:
	var scale := bg.size.x / 1254.0
	for i in lights.size():
		var lp: Vector2 = bg.position + lights[i] * scale
		var flick := 1.0 if reduced else 1.0 + 0.07 * sin(time * 9.0 + i * 2.0) + 0.05 * sin(time * 23.0 + i)
		var warm := Color(1.0, 0.78, 0.4) if terrain == "market" else Color(1.0, 0.92, 0.7)
		for j in 4:
			ci.draw_circle(lp, (10.0 + 12.0 * j) * scale * flick, Color(warm, 0.13))
		if terrain == "shore" and not reduced:
			# The lighthouse sweeps a pale beam across the sky.
			var an := PI + 0.5 + 0.45 * sin(time * 0.5)
			var far := lp + Vector2(cos(an), sin(an)) * area.x * 0.7
			var side := Vector2(cos(an), sin(an)).orthogonal() * 70.0
			ci.draw_polygon(PackedVector2Array([lp, far + side, far - side]),
				PackedColorArray([Color(1, 0.95, 0.75, 0.16), Color(1, 0.95, 0.75, 0.0), Color(1, 0.95, 0.75, 0.0)]))
	if reduced:
		return
	match terrain:
		"shore":
			for m in motes:
				var x := fmod(m["p"].x * (area.x + 200.0) + time * 150.0 * m["s"], area.x + 200.0) - 100.0
				var y := fmod(m["p"].y * area.y + time * 560.0 * m["s"], area.y)
				ci.draw_line(Vector2(x, y), Vector2(x - 5.0, y - 17.0), Color(0.78, 0.86, 1.0, 0.18 * m["s"]), 1.5)
		"market":
			for m in motes:
				var x := fmod(m["p"].x * area.x + time * 6.0 * m["s"], area.x)
				var y: float = 90.0 + m["p"].y * (area.y - 220.0) + sin(time * 0.6 + m["ph"]) * 10.0
				var a: float = 0.18 + 0.14 * sin(time * 1.7 + m["ph"])
				ci.draw_circle(Vector2(x, y), 1.8 * m["s"], Color(1.0, 0.82, 0.55, a))
		_:
			var col := Color(0.82, 1.0, 0.6) if terrain == "glade" else Color(1.0, 0.93, 0.62)
			for m in motes:
				var x := fmod(m["p"].x * area.x + time * 9.0 * m["s"], area.x)
				var y: float = 100.0 + m["p"].y * (area.y - 230.0) + sin(time * 0.8 + m["ph"]) * 16.0
				var a: float = maxf(0.0, 0.25 + 0.4 * sin(time * 2.0 + m["ph"]))
				ci.draw_circle(Vector2(x, y), 5.5 * m["s"], Color(col, a * 0.18))
				ci.draw_circle(Vector2(x, y), 1.8 * m["s"], Color(col, a))

# --- Shapes shared with the battle screen --------------------------------

static func ellipse(c: Vector2, rx: float, ry: float, n: int = 20, closed: bool = false) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	if closed:
		pts.append(pts[0])
	return pts

## A four-pointed star, used for luck, starfall and glimmer sparkles.
static func star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := TAU * i / 8.0 - PI / 2.0
		var rr := r if i % 2 == 0 else r * 0.32
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	ci.draw_colored_polygon(pts, col)

## The gold of the shield on the stack that the player must keep alive.
const SHIELD_GOLD := Color(1.0, 0.8, 0.36)

## The gold shield of the stack that the player must keep alive, centred on
## `c` and `h` tall. While its ward lasts the shield is gold, with `text` on it
## if `font` is given. Once the ward is gone, a dark plate keeps the gold rim.
static func shield(ci: CanvasItem, c: Vector2, h: float, full: bool, alpha: float = 1.0, font: Font = null, text: String = "") -> void:
	var w := h * 0.84
	var outline := func(k: float, off: Vector2) -> PackedVector2Array:
		var hw := w * 0.5 * k
		var hh := h * 0.5 * k
		return PackedVector2Array([c + off + Vector2(-hw, -hh), c + off + Vector2(hw, -hh), c + off + Vector2(hw, -hh * 0.1),
			c + off + Vector2(hw * 0.62, hh * 0.58), c + off + Vector2(0, hh), c + off + Vector2(-hw * 0.62, hh * 0.58),
			c + off + Vector2(-hw, -hh * 0.1)])
	ci.draw_colored_polygon(outline.call(1.0, Vector2(1, 2)), Color(0, 0, 0, 0.5 * alpha))
	var body: PackedVector2Array = outline.call(1.0, Vector2.ZERO)
	ci.draw_colored_polygon(body, Color(SHIELD_GOLD, alpha) if full else Color(0.12, 0.1, 0.08, 0.92 * alpha))
	if full:
		# A pale band down the left half gives the metal a little light.
		ci.draw_colored_polygon(outline.call(0.62, Vector2(-w * 0.08, -h * 0.04)), Color(1.0, 0.93, 0.7, 0.45 * alpha))
	body.append(body[0])
	ci.draw_polyline(body, Color(0.2, 0.12, 0.03, 0.95 * alpha), 3.0, true)
	ci.draw_polyline(body, Color(SHIELD_GOLD.lightened(0.2), alpha), 1.5, true)
	if font != null and text != "":
		var fs := int(h * 0.6)
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := c + Vector2(-tw / 2.0, fs * 0.3 - h * 0.04)
		ci.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(1.0, 0.95, 0.8, 0.8 * alpha))
		ci.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.25, 0.14, 0.02, alpha))
