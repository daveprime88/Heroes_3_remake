extends Control
## The living Saltmere painting behind the town screen.
##
## The painting is drawn once, scaled to cover the control without changing its
## shape. Light is drawn on top in separate layers: a dusk veil that multiplies
## the colours and lifts as lanterns are lit, warm windows for each restored
## building and family home, the three lantern flames with their reflections,
## and slow ambient life (mist, glints on the water, gulls, moths, stars).
##
## With Sound.reduced_motion on, nothing moves: the light layers are drawn once
## at their average brightness. Otherwise the animated layers redraw at most
## FPS times a second, and not at all while the app is in the background or
## once `Calm` says that ambient motion has settled.
##
## While a full page of the town screen covers the painting (`covered`), the
## painting does not redraw at all: its motion stops, and a change to the town
## waits until the painting is in view again.

signal place_tapped(key: String)

const SALTMERE := preload("res://assets/art/saltmere.png")
const Calm := preload("res://ui/calm.gd")
const FPS := 20.0
## Where the cover crop sits when the screen and the painting differ in shape.
## 0 shows the left or top edge, 1 the right or bottom edge. The foreground wall
## at the bottom and the harbour edge on the left matter least.
const ALIGN := Vector2(0.6, 0.35)

const WARM := Color(1.0, 0.68, 0.32)
const FLAME := Color(1.0, 0.82, 0.48)
const MOTH := Color(0.62, 0.82, 1.0)

## Restorable places, in painting pixels (1774 x 887). `rect` is the tap area
## and the thumbnail crop. `lights` are window centres. `halo` is x, y, radius.
## `reflect` points start a reflection on the water below.
const PLACES := {
	"hall": {"rect": Rect2(1290, 285, 180, 245), "halo": Vector3(1378, 410, 120),
		"lights": [Vector2(1325, 390), Vector2(1374, 386), Vector2(1426, 390), Vector2(1379, 482), Vector2(1374, 313)]},
	"belltower": {"rect": Rect2(1330, 120, 100, 160), "halo": Vector3(1379, 228, 60),
		"lights": [Vector2(1379, 232)]},
	"inn": {"rect": Rect2(860, 340, 340, 250), "halo": Vector3(1020, 500, 170), "reflect": [Vector2(972, 605)],
		"lights": [Vector2(890, 473), Vector2(945, 472), Vector2(1009, 470), Vector2(1080, 470),
			Vector2(1117, 470), Vector2(1155, 470), Vector2(1008, 408), Vector2(950, 565), Vector2(993, 562)]},
	"barracks": {"rect": Rect2(800, 355, 135, 100), "halo": Vector3(875, 420, 70),
		"lights": [Vector2(850, 405), Vector2(890, 408), Vector2(865, 435), Vector2(905, 435)]},
	"forge": {"rect": Rect2(695, 400, 160, 125), "halo": Vector3(785, 470, 80), "fire": true, "reflect": [Vector2(785, 528)],
		"lights": [Vector2(790, 482)]},
	"study": {"rect": Rect2(975, 215, 100, 85), "halo": Vector3(1022, 262, 55),
		"lights": [Vector2(998, 265), Vector2(1048, 265)]},
	"library": {"rect": Rect2(1030, 50, 180, 245), "halo": Vector3(1120, 190, 120),
		"lights": [Vector2(1090, 240), Vector2(1125, 240), Vector2(1155, 240), Vector2(1113, 85)]},
	"granary": {"rect": Rect2(1560, 20, 150, 250), "halo": Vector3(1630, 210, 80),
		"lights": [Vector2(1617, 215), Vector2(1629, 255)]},
	"stables": {"rect": Rect2(1690, 180, 84, 75), "halo": Vector3(1730, 215, 45),
		"lights": [Vector2(1734, 215)]},
	"briar": {"rect": Rect2(1515, 380, 150, 140), "halo": Vector3(1585, 465, 75),
		"lights": [Vector2(1545, 460), Vector2(1585, 460), Vector2(1620, 460)]},
	"lookout": {"rect": Rect2(1670, 440, 100, 160), "halo": Vector3(1717, 540, 55),
		"lights": [Vector2(1717, 565)]},
	"market": {"rect": Rect2(1150, 555, 490, 120), "halo": Vector3(1390, 610, 200),
		"lights": [Vector2(1200, 600), Vector2(1290, 592), Vector2(1480, 585), Vector2(1565, 600),
			Vector2(1240, 580), Vector2(1530, 580)]},
}

## The three lanterns in story order: the market, the mill and the harbour.
const LANTERNS := [
	{"pos": Vector2(1379, 590)},
	{"pos": Vector2(1639, 100)},
	{"pos": Vector2(476, 246), "beam": true, "reflect": Vector2(476, 408)},
]

## Family homes the story readies, keyed by the candle that led to each one.
const HOMES := {
	"candle_steps": [Vector2(1137, 370), Vector2(1162, 368)],
	"candle_pell": [Vector2(1190, 365), Vector2(1220, 362)],
	"candle_morrow": [Vector2(1407, 777), Vector2(1489, 830)],
	"candle_quill": [Vector2(1745, 398)],
}

## Open water, for glints and mist, in painting pixels.
const WATER := [Rect2(0, 335, 860, 200), Rect2(560, 600, 520, 190)]
const SKY := Rect2(180, 10, 1300, 150)

var lanterns := 0
var built: Dictionary = {}
var homes: Array = []
## A place to pulse, such as the building the player is reading about.
var focus_key := ""
## True while a full page covers the painting. Then nothing redraws.
var covered := false:
	set(v):
		if v == covered:
			return
		covered = v
		set_process(_moving())
		if not v and _stale:
			_redraw_all()

var _t := 0.0
var _acc := 0.0
var _paused := false
## A change to the town arrived while the painting was covered.
var _stale := false
var _bloom := {}
var _glints: Array = []
var _stars: Array = []
var _layers: Array[Control] = []
var _glow_tex: GradientTexture2D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# The cover crop is larger than the control. Clipping keeps it out of the
	# safe margins that the main screen leaves around a phone's cutout.
	clip_contents = true
	_glow_tex = _radial([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)], [0.0, 0.35, 1.0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1774
	for i in range(30):
		var r: Rect2 = WATER[i % WATER.size()]
		_glints.append(Vector3(r.position.x + rng.randf() * r.size.x, r.position.y + rng.randf() * r.size.y, rng.randf() * TAU))
	for i in range(22):
		_stars.append(Vector3(SKY.position.x + rng.randf() * SKY.size.x, SKY.position.y + rng.randf() * SKY.size.y, rng.randf() * TAU))
	# Layer order: veil (multiply), mist and gulls (normal), light (add), focus ring (normal).
	_add_layer(CanvasItemMaterial.BLEND_MODE_MUL, _draw_veil)
	_add_layer(CanvasItemMaterial.BLEND_MODE_MIX, _draw_mist)
	_add_layer(CanvasItemMaterial.BLEND_MODE_ADD, _draw_light)
	_add_layer(CanvasItemMaterial.BLEND_MODE_MIX, _draw_life)
	resized.connect(_redraw_all)
	set_process(_moving())
	# A new screen is something new to look at, so its ambient motion starts.
	Calm.touched()

func _add_layer(mode: int, painter: Callable) -> void:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := CanvasItemMaterial.new()
	m.blend_mode = mode
	c.material = m
	c.draw.connect(painter.bind(c))
	add_child(c)
	_layers.append(c)

static func _radial(colors: Array, offsets: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(offsets)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t

## Reads the save. Call after anything that changes the town.
func configure(state: Dictionary) -> void:
	var was: Dictionary = built
	lanterns = int(state.get("lanterns", 0))
	built = state.get("town", {}).get("built", {}).duplicate()
	homes = []
	for k in HOMES:
		if preload("res://ui/town_forecast.gd").home_ready(state, k):
			homes.append(k)
	if not was.is_empty() and animating():
		for k in built:
			if not was.has(k):
				_bloom[k] = _t
	if covered:
		_stale = true
	else:
		_redraw_all()

## Pulses a ring round the place `key`, or takes the ring away for "".
func set_focus(key: String) -> void:
	if key == focus_key:
		return
	focus_key = key
	if covered:
		_stale = true
	else:
		_redraw_all()

func animating() -> bool:
	return not _reduced() and not _paused

## True when the painting moves now: it is animating, in view and not covered.
func _moving() -> bool:
	return animating() and not covered and is_visible_in_tree()

func _reduced() -> bool:
	var s := get_node_or_null("/root/Sound")
	return s != null and bool(s.get("reduced_motion"))

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_paused = true
			set_process(false)
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_paused = false
			set_process(_moving())
		NOTIFICATION_VISIBILITY_CHANGED:
			set_process(_moving())

func _process(delta: float) -> void:
	if _reduced():
		set_process(false)
		_redraw_all()
		return
	# Settled: the painting holds still until the next touch.
	if Calm.settled():
		return
	_t += delta
	_acc += delta
	# A little under 1/FPS, so that three frames of a 60 Hz screen always
	# reach it, also when frame times jitter round 1/60 s.
	if _acc < 0.9 / FPS:
		return
	_acc = 0.0
	for i in range(1, _layers.size()):
		_layers[i].queue_redraw()

func _redraw_all() -> void:
	_stale = false
	queue_redraw()
	for c in _layers:
		c.queue_redraw()

# --- Geometry ------------------------------------------------------------

## The painting's on-screen rectangle: scaled to cover, never stretched.
func paint_rect() -> Rect2:
	var tex := Vector2(SALTMERE.get_size())
	var k := maxf(size.x / tex.x, size.y / tex.y)
	var s := tex * k
	return Rect2((size - s) * ALIGN, s)

func paint_scale() -> float:
	return paint_rect().size.x / float(SALTMERE.get_width())

func to_screen(p: Vector2) -> Vector2:
	var r := paint_rect()
	return r.position + p * (r.size.x / float(SALTMERE.get_width()))

func screen_rect(painting_rect: Rect2) -> Rect2:
	var k := paint_scale()
	return Rect2(to_screen(painting_rect.position), painting_rect.size * k)

## The restorable place under a screen point, or "".
func place_at(pos: Vector2) -> String:
	var best := ""
	var best_area := INF
	for k in PLACES:
		var r := screen_rect(PLACES[k]["rect"])
		var area := r.get_area()
		if r.grow(8).has_point(pos) and area < best_area:
			best = k
			best_area = area
	return best

## The number of lit windows and lantern flames, for tests and screenshots.
func light_count() -> int:
	var n := 0
	for k in built:
		if PLACES.has(k):
			n += PLACES[k]["lights"].size()
	for k in homes:
		n += HOMES[k].size()
	return n + clampi(lanterns, 0, LANTERNS.size())

var _press_pos := Vector2.ZERO

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press_pos = e.position
		elif e.position.distance_to(_press_pos) < 24.0:
			var k := place_at(e.position)
			if k != "":
				place_tapped.emit(k)
				accept_event()

# --- Drawing -------------------------------------------------------------

func _draw() -> void:
	draw_texture_rect(SALTMERE, paint_rect(), false)

## Dusk over the town. Unlit, the colours sink to blue evening. Each lantern
## lifts the veil. The sky darkens less than the streets so the sunset stays.
func _draw_veil(c: Control) -> void:
	var l := clampf(lanterns / 3.0, 0.0, 1.0)
	var top := Color(0.82, 0.8, 0.96).lerp(Color(0.97, 0.95, 0.98), l)
	var low := Color(0.5, 0.54, 0.76).lerp(Color(0.86, 0.84, 0.9), l)
	var r := Rect2(Vector2.ZERO, c.size)
	var mid := r.size.y * 0.45
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(r.size.x, 0), Vector2(r.size.x, mid), Vector2(0, mid)]),
		PackedColorArray([top, top, low, low]))
	c.draw_rect(Rect2(0, mid, r.size.x, r.size.y - mid), low)

## Sea mist that thins with each lantern, and a shade under the top bar.
func _draw_mist(c: Control) -> void:
	var w := c.size.x
	var shade := Color(0.02, 0.03, 0.07, 0.55)
	var clear := Color(0.02, 0.03, 0.07, 0.0)
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 96), Vector2(0, 96)]),
		PackedColorArray([shade, shade, clear, clear]))
	var fog := clampf(1.0 - lanterns / 3.0, 0.0, 1.0)
	if fog <= 0.0:
		return
	var k := paint_scale()
	var moving := animating()
	for i in range(5):
		var drift := fmod(_t * (6.0 + i * 2.5), 900.0) if moving else 0.0
		var y := 360.0 + i * 46.0
		var x := -300.0 + i * 170.0 + drift
		for rep in [0.0, 900.0, -900.0]:
			var p := to_screen(Vector2(x + rep, y))
			var sz := Vector2(760, 70 + i * 6) * k
			c.draw_texture_rect(_glow_tex, Rect2(p - sz * 0.5, sz), false, Color(0.78, 0.84, 1.0, 0.16 * fog))

func _flicker(phase: float, speed: float = 2.1, depth: float = 0.12) -> float:
	if not animating():
		return 1.0
	return 1.0 - depth + depth * (0.6 * sin(_t * speed + phase) + 0.4 * sin(_t * speed * 2.7 + phase * 1.9))

func _glow(c: Control, p: Vector2, radius: float, col: Color) -> void:
	var s := to_screen(p)
	var r := radius * paint_scale()
	c.draw_texture_rect(_glow_tex, Rect2(s - Vector2(r, r), Vector2(r, r) * 2.0), false, col)

func _bloom_of(key: String) -> float:
	if not _bloom.has(key):
		return 1.0
	var age := _t - float(_bloom[key])
	if age > 2.0:
		_bloom.erase(key)
		return 1.0
	return smoothstep(0.0, 1.4, age) + 0.8 * sin(clampf(age / 2.0, 0.0, 1.0) * PI)

func _reflection(c: Control, top: Vector2, length: float, col: Color, seed: float) -> void:
	var k := paint_scale()
	var steps := 7
	for i in range(steps):
		var f := float(i) / steps
		var y := top.y + f * length
		var wob := sin(_t * 1.7 + seed + i * 1.3) * 6.0 if animating() else 0.0
		var w := (22.0 - f * 10.0) * k
		var s := to_screen(Vector2(top.x + wob, y))
		var a := col.a * (1.0 - f) * _flicker(seed + i, 3.0, 0.3)
		c.draw_texture_rect(_glow_tex, Rect2(s - Vector2(w, 3.0 * k), Vector2(w * 2.0, 6.0 * k)), false,
			Color(col.r, col.g, col.b, a))

func _draw_light(c: Control) -> void:
	var lit := clampf(lanterns / 3.0, 0.0, 1.0)
	# Glints on the water and stars in the evening sky.
	for g in _glints:
		var a := 0.5 + 0.5 * sin(_t * 1.3 + g.z) if animating() else 0.5
		var s := to_screen(Vector2(g.x, g.y))
		var w := (5.0 + 4.0 * a) * paint_scale()
		c.draw_texture_rect(_glow_tex, Rect2(s - Vector2(w, 1.5), Vector2(w * 2.0, 3.0)), false,
			Color(0.75, 0.85, 1.0, 0.22 * a))
	for st in _stars:
		var a := 0.55 + 0.45 * sin(_t * 0.9 + st.z) if animating() else 0.7
		_glow(c, Vector2(st.x, st.y), 3.2, Color(0.9, 0.92, 1.0, 0.5 * a * (1.0 - 0.5 * lit)))
	# Restored buildings: a soft glow on the facade and warm windows.
	var i := 0
	for k in built:
		if not PLACES.has(k):
			continue
		var p: Dictionary = PLACES[k]
		var b := _bloom_of(k)
		var h: Vector3 = p["halo"]
		var hue := Color(1.0, 0.45, 0.18) if p.get("fire", false) else WARM
		_glow(c, Vector2(h.x, h.y), h.z, Color(hue.r, hue.g, hue.b, 0.2 * b * _flicker(i, 0.7, 0.2)))
		for w in p["lights"]:
			var f := _flicker(i * 1.7 + w.x * 0.01)
			_glow(c, w, 26.0, Color(hue.r, hue.g, hue.b, 0.35 * b * f))
			_glow(c, w, 12.0, Color(hue.r, hue.g, hue.b, 0.6 * b * f))
			_glow(c, w, 5.5, Color(1.0, 0.9, 0.62, 0.95 * b * f))
			i += 1
		for r in p.get("reflect", []):
			_reflection(c, r, 70.0, Color(hue.r, hue.g, hue.b, 0.45 * b), i)
	# Family homes readied for the families coming home.
	for k in homes:
		for w in HOMES[k]:
			var f := _flicker(i * 2.3)
			_glow(c, w, 28.0, Color(1.0, 0.6, 0.28, 0.4 * f))
			_glow(c, w, 13.0, Color(1.0, 0.62, 0.3, 0.6 * f))
			_glow(c, w, 6.0, Color(1.0, 0.92, 0.7, 0.95 * f))
			i += 1
	# The lanterns: a bright flame, a breathing halo, moths and a reflection.
	for n in range(clampi(lanterns, 0, LANTERNS.size())):
		var L: Dictionary = LANTERNS[n]
		var pos: Vector2 = L["pos"]
		var breathe := _flicker(n * 3.1, 0.9, 0.18)
		var b := _bloom_of("lantern%d" % n)
		_glow(c, pos, 130.0, Color(1.0, 0.7, 0.35, 0.28 * breathe * b))
		_glow(c, pos, 46.0, Color(0.55, 0.75, 1.0, 0.3 * breathe * b))
		_glow(c, pos, 22.0, Color(FLAME.r, FLAME.g, FLAME.b, 0.9 * b))
		_glow(c, pos, 8.0, Color(1, 1, 0.9, 1.0 * b))
		if L.has("reflect"):
			_reflection(c, L["reflect"], 120.0, Color(1.0, 0.78, 0.45, 0.6), n * 5.0)
		if L.get("beam", false):
			_beam(c, pos)
		if animating():
			for m in range(4):
				var ph := n * 2.0 + m * 1.57
				var off := Vector2(cos(_t * (0.5 + m * 0.13) + ph) * (40.0 + m * 9.0), sin(_t * (0.7 + m * 0.11) + ph) * (24.0 + m * 5.0))
				_glow(c, pos + off, 6.0, Color(MOTH.r, MOTH.g, MOTH.b, 0.75))

## The harbour beam sweeps slowly over the sea once the last lantern burns.
func _beam(c: Control, pos: Vector2) -> void:
	var ang := PI + 0.12 + (0.32 * sin(_t * 0.25) if animating() else 0.0)
	var length := 520.0
	var spread := 0.09
	var a := to_screen(pos)
	var p1 := to_screen(pos + Vector2(cos(ang - spread), sin(ang - spread)) * length)
	var p2 := to_screen(pos + Vector2(cos(ang + spread), sin(ang + spread)) * length)
	var bright := Color(1.0, 0.86, 0.55, 0.32)
	var fade := Color(1.0, 0.86, 0.55, 0.0)
	c.draw_polygon(PackedVector2Array([a, p1, p2]), PackedColorArray([bright, fade, fade]))

## Gulls glide across the sky, and the focus ring pulses round a place.
func _draw_life(c: Control) -> void:
	if animating():
		for g in range(3):
			var speed := 22.0 + g * 7.0
			var x := fmod(_t * speed + g * 610.0, 2300.0) - 260.0
			var y := 70.0 + g * 48.0 + sin(_t * 0.4 + g) * 12.0
			var flap := sin(_t * (2.2 + g * 0.4) + g) * 0.45
			var k := paint_scale() * (1.0 - g * 0.15)
			var body := to_screen(Vector2(x, y))
			var span := 13.0 * k
			var l := body + Vector2(-span, -span * (0.25 + flap))
			var r := body + Vector2(span, -span * (0.25 + flap))
			var lm := body + Vector2(-span * 0.5, -span * 0.5)
			var rm := body + Vector2(span * 0.5, -span * 0.5)
			c.draw_polyline(PackedVector2Array([l, lm, body, rm, r]), Color(0.96, 0.96, 1.0, 0.85), maxf(1.5, 2.2 * k), true)
	if focus_key != "" and PLACES.has(focus_key):
		var r := screen_rect(PLACES[focus_key]["rect"]).grow(6)
		var pulse := 0.65 + 0.35 * sin(_t * 3.0) if animating() else 0.9
		var pts := PackedVector2Array()
		for s in range(41):
			var a := TAU * s / 40.0
			pts.append(r.get_center() + Vector2(cos(a) * r.size.x * 0.58, sin(a) * r.size.y * 0.58))
		c.draw_polyline(pts, Color(0.0, 0.0, 0.0, 0.35 * pulse), 6.0, true)
		c.draw_polyline(pts, Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, pulse), 3.0, true)

## Marks a lantern as newly lit, so its flame blooms on the next frames.
func bloom_lantern(index: int) -> void:
	if animating():
		_bloom["lantern%d" % index] = _t
