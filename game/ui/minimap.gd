extends Control
## The atlas minimap in the adventure sidebar.
##
## It shows explored land in atlas colours and keeps unexplored land under a
## starry ink wash. It marks the hero, the objective, known landmarks and
## guards, the planned route and the part of the map in view. A tap or a drag
## on it only moves the view: it never moves the hero or picks a target.
##
## It redraws only when the view, the route or the game state changes, and
## while a short ring marks a tile, such as a crossing that just opened.

signal look_requested(world_px: Vector2)

## Size of one map tile on the big map, in pixels. Matches `MapView.TILE`.
const TILE := 72.0
## Texels per tile in the painted terrain image. Extra texels let the colours
## vary inside a tile, so the land reads as painted rather than as a grid.
const TEX_PER_TILE := 4
const INK := Color(0.05, 0.06, 0.13)
const FRAME := Color(0.86, 0.68, 0.36)
const FRAME_DARK := Color(0.32, 0.2, 0.09)

const LAND := {
	".": Color(0.42, 0.56, 0.27), ":": Color(0.52, 0.6, 0.3), "T": Color(0.24, 0.42, 0.2),
	"F": Color(0.13, 0.27, 0.15), "^": Color(0.52, 0.45, 0.38), "~": Color(0.2, 0.38, 0.55),
	"=": Color(0.8, 0.68, 0.46), "s": Color(0.86, 0.76, 0.54), "h": Color(0.62, 0.34, 0.24),
	"H": Color(0.9, 0.72, 0.36), "f": Color(0.26, 0.22, 0.42), "b": Color(0.55, 0.4, 0.24),
	"m": Color(0.36, 0.44, 0.3), "w": Color(0.42, 0.52, 0.6),
}

## The big map. The minimap reads its camera, size and path preview.
var map: Control
var _terrain: ImageTexture
## The painted terrain never changes, so every minimap shares one image.
static var _terrain_img: Image
var _fog_img: Image
var _fog_tex: ImageTexture
var _fog_src := "unset"
var _pressed := false
var _stars: PackedVector2Array
## Number of redraws, for the idle-cost test.
var draws := 0
## How the last redraw marked each material site: "claimed" or "open".
var site_marks := {}
## Seconds that a ring on a tile lasts, such as on a crossing that just opened.
const PULSE_TIME := 4.0
## The tile that the ring marks, the tiles that show through the fog under
## it, and the seconds left.
var _pulse_cell := Vector2i(-1, -1)
var _pulse_tiles: Array = []
var _pulse_t := 0.0

func _ready() -> void:
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if _terrain_img == null:
		_terrain_img = _paint_terrain()
	_terrain = ImageTexture.create_from_image(_terrain_img)
	_fog_img = Image.create(World.WIDTH, World.HEIGHT, false, Image.FORMAT_RGBA8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in range(70):
		_stars.append(Vector2(rng.randf(), rng.randf()))
	resized.connect(queue_redraw)

## The map area inside the frame, keeping the world's aspect ratio.
func map_rect() -> Rect2:
	var inner := Rect2(Vector2(6, 6), size - Vector2(12, 12))
	var aspect := float(World.WIDTH) / World.HEIGHT
	var w := minf(inner.size.x, inner.size.y * aspect)
	var h := w / aspect
	return Rect2(inner.position + (inner.size - Vector2(w, h)) / 2.0, Vector2(w, h)).abs()

## Converts a point on this control to a point on the big map, in pixels.
func to_world(local: Vector2) -> Vector2:
	var r := map_rect()
	var t := ((local - r.position) / r.size).clamp(Vector2.ZERO, Vector2.ONE)
	return t * Vector2(World.WIDTH, World.HEIGHT) * TILE

func to_local_px(world: Vector2) -> Vector2:
	var r := map_rect()
	return r.position + world / (Vector2(World.WIDTH, World.HEIGHT) * TILE) * r.size

func _cell_px(p: Vector2i) -> Vector2:
	return to_local_px((Vector2(p) + Vector2(0.5, 0.5)) * TILE)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pressed = event.pressed
		if event.pressed:
			look_requested.emit(to_world(event.position))
		accept_event()
	elif event is InputEventMouseMotion and _pressed:
		look_requested.emit(to_world(event.position))
		accept_event()

## Rebuilds the fog image when the explored tiles change, or when the
## homecoming reveals its sea. Returns true if it did.
func sync_fog() -> bool:
	var home: bool = map != null and map.homecoming_shown()
	var src: String = Game.state.get("explored", "") + ("|home" if home else "")
	if src == _fog_src:
		return false
	_fog_src = src
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			_fog_img.set_pixel(x, y, Color(INK, 0.0 if _seen(Vector2i(x, y)) else 1.0))
	_fog_tex.update(_fog_img)
	return true

## True if `cell` shows clear of fog: it is explored, or the big map shows it
## as seen, such as the sea of the homecoming (`MapView.seen()`).
func _seen(cell: Vector2i) -> bool:
	return map.seen(cell) if map != null else Game.is_explored(cell)

static func _paint_terrain() -> Image:
	var n := TEX_PER_TILE
	var img := Image.create(World.WIDTH * n, World.HEIGHT * n, false, Image.FORMAT_RGBA8)
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			var t := World.tile(Vector2i(x, y))
			var base: Color = LAND.get(t, LAND["."])
			for j in range(n):
				for i in range(n):
					var h := fposmod(sin((x * n + i) * 12.9898 + (y * n + j) * 78.233) * 43758.5453, 1.0)
					var c := base.lightened(0.06 * h) if h > 0.5 else base.darkened(0.08 * (1.0 - h))
					img.set_pixel(x * n + i, y * n + j, c)
	return img

func _draw() -> void:
	draws += 1
	if Game.state.is_empty():
		return
	sync_fog()
	var r := map_rect()
	# The paper edge and a dark mount under the map.
	draw_rect(r.grow(5), FRAME_DARK)
	draw_rect(r.grow(3), Color(0.12, 0.09, 0.07))
	draw_texture_rect(_terrain, r, false)
	draw_texture_rect(_fog_tex, r, false)
	for s in _stars:
		var p := r.position + s * r.size
		var cell := Vector2i(int(s.x * World.WIDTH), int(s.y * World.HEIGHT))
		if not _seen(cell):
			draw_circle(p, 0.9, Color(0.85, 0.88, 1.0, 0.55))
	_draw_landmarks()
	_draw_route()
	_draw_objective()
	_draw_pulse()
	_draw_hero()
	_draw_view()
	_draw_frame(r)

func _draw_landmarks() -> void:
	var k := map_rect().size.x / World.WIDTH
	site_marks.clear()
	for o in Game.visible_objects():
		var p: Vector2i = o["pos"]
		if not Game.is_explored(p):
			continue
		var c := _cell_px(p)
		match o["type"]:
			"town":
				draw_rect(Rect2(c - Vector2(k, k) * 0.9, Vector2(k, k) * 1.8), FRAME_DARK)
				draw_rect(Rect2(c - Vector2(k, k) * 0.7, Vector2(k, k) * 1.4), Color(0.95, 0.8, 0.45))
			"lantern":
				var lit := int(Game.state["lanterns"]) >= int(o["lantern"])
				if lit:
					draw_circle(c, k * 1.3, Color(1.0, 0.8, 0.4, 0.35))
				draw_circle(c, k * 0.65, FRAME_DARK)
				draw_circle(c, k * 0.5, Color(1.0, 0.86, 0.5) if lit else Color(0.55, 0.65, 0.9))
			"waypoint":
				draw_line(c + Vector2(-k * 0.3, k * 0.6), c + Vector2(-k * 0.3, -k * 0.7), FRAME_DARK, 1.5)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.3, -k * 0.7), c + Vector2(k * 0.6, -k * 0.4), c + Vector2(-k * 0.3, -k * 0.1)]), Color(0.95, 0.55, 0.3))
			"guard":
				draw_circle(c, k * 0.5, Color(0.2, 0.02, 0.02))
				draw_circle(c, k * 0.36, Color(0.92, 0.3, 0.25))
			"site":
				_draw_site(o, c, k)

## A material site: a square in its material's colour. Saltmere's own sites
## are filled and framed in gold. A site still to claim is an outline.
func _draw_site(o: Dictionary, c: Vector2, k: float) -> void:
	var tint: Color = ResourceArt.TINT[o["resource"]]
	var outer := Rect2(c - Vector2(k, k) * 0.8, Vector2(k, k) * 1.6)
	draw_rect(outer, FRAME_DARK)
	if Materials.claimed(Game.state, o["id"]):
		draw_rect(outer.grow(-k * 0.12), UI.GOLD)
		draw_rect(outer.grow(-k * 0.34), tint)
		site_marks[o["id"]] = "claimed"
	else:
		draw_rect(outer.grow(-k * 0.2), tint, false, maxf(1.5, k * 0.3))
		site_marks[o["id"]] = "open"

func _draw_route() -> void:
	if map == null or map.preview.is_empty():
		return
	var mp: int = Game.state["hero"]["mp"]
	var path: Array = map.preview["path"]
	var costs: Array = map.preview["costs"]
	for i in range(path.size()):
		var col := UI.GREEN if int(costs[i]) <= mp else UI.RED
		draw_circle(_cell_px(path[i]), 1.6, col)
	if map.preview_goal.x >= 0:
		var g := _cell_px(map.preview_goal)
		draw_arc(g, 4.0, 0, TAU, 16, Color(0, 0, 0, 0.6), 2.5, true)
		draw_arc(g, 4.0, 0, TAU, 16, Color.WHITE, 1.2, true)

## A gold diamond on the objective. It shows through the fog, like the beacon
## on the big map, because it says where to go and not what guards it.
func _draw_objective() -> void:
	var c := _cell_px(Game.objective()["pos"])
	var s := 5.5
	var gem := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.75, 0), c + Vector2(0, s), c + Vector2(-s * 0.75, 0)])
	draw_circle(c, s * 1.6, Color(1.0, 0.8, 0.4, 0.25))
	draw_colored_polygon(gem, UI.GOLD)
	draw_polyline(gem + PackedVector2Array([gem[0]]), Color(0.2, 0.12, 0.02), 1.2, true)

## Rings `cell` for PULSE_TIME seconds. The `tiles` show in their land
## colour under the ring, also in the fog. The minimap redraws each frame
## only while the ring shows.
func pulse(cell: Vector2i, tiles: Array = []) -> void:
	_pulse_cell = cell
	_pulse_tiles = tiles
	_pulse_t = PULSE_TIME
	set_process(true)
	queue_redraw()

## True while a ring shows.
func pulsing() -> bool:
	return _pulse_t > 0.0

func _process(delta: float) -> void:
	_pulse_t = maxf(0.0, _pulse_t - delta)
	if _pulse_t <= 0.0:
		set_process(false)
	queue_redraw()

## Two gold rings grow out of the marked tile and fade. With reduced motion
## one ring holds still and fades out at the end.
func _draw_pulse() -> void:
	if _pulse_t <= 0.0 or _pulse_cell.x < 0:
		return
	var c := _cell_px(_pulse_cell)
	var k := map_rect().size.x / World.WIDTH
	var fade := clampf(_pulse_t / 0.4, 0.0, 1.0)
	for t in _pulse_tiles:
		var land: Color = LAND.get(World.tile(t), LAND["."])
		draw_rect(Rect2(_cell_px(t) - Vector2(k, k) / 2.0, Vector2(k, k)), Color(land.lightened(0.25), fade))
	if Sound.reduced_motion:
		draw_arc(c, k * 2.2, 0, TAU, 28, Color(0, 0, 0, 0.6 * fade), 3.5, true)
		draw_arc(c, k * 2.2, 0, TAU, 28, Color(UI.GOLD, fade), 2.0, true)
		return
	var gone := PULSE_TIME - _pulse_t
	for i in 2:
		var phase := fmod(gone / 1.2 + i * 0.5, 1.0)
		var r := k * (0.8 + 2.8 * phase)
		var a := (1.0 - phase) * fade
		draw_arc(c, r, 0, TAU, 28, Color(0, 0, 0, 0.5 * a), 3.5, true)
		draw_arc(c, r, 0, TAU, 28, Color(UI.GOLD, a), 2.0, true)

func _draw_hero() -> void:
	var c := to_local_px(map.hero_px if map else (Vector2(Game.hero_pos()) + Vector2(0.5, 0.5)) * TILE)
	draw_circle(c, 5.0, Color(0.12, 0.07, 0.02))
	draw_circle(c, 3.8, Color(1.0, 0.92, 0.7))
	draw_circle(c, 2.0, Color(0.85, 0.3, 0.15))

## The part of the big map that is on screen.
func _draw_view() -> void:
	if map == null or map.size.x <= 0.0:
		return
	var a := to_local_px(map.cam)
	var b := to_local_px(map.cam + map.size)
	var r := Rect2(a, b - a).intersection(map_rect().grow(1))
	draw_rect(r, Color(0, 0, 0, 0.55), false, 3.0)
	draw_rect(r, Color(1.0, 0.93, 0.72, 0.95), false, 1.5)

## A double gold rule with a small compass mark on each side.
func _draw_frame(r: Rect2) -> void:
	var o := r.grow(5)
	draw_rect(o, FRAME, false, 2.0)
	draw_rect(r.grow(1.5), Color(FRAME, 0.6), false, 1.0)
	var font := get_theme_default_font()
	for item in [["N", Vector2(o.get_center().x, o.position.y)], ["S", Vector2(o.get_center().x, o.end.y)],
			["W", Vector2(o.position.x, o.get_center().y)], ["E", Vector2(o.end.x, o.get_center().y)]]:
		var at: Vector2 = item[1]
		draw_circle(at, 7.5, FRAME_DARK)
		draw_circle(at, 6.5, FRAME)
		draw_string(font, at + Vector2(-4.5, 4.5), item[0], HORIZONTAL_ALIGNMENT_CENTER, 9, 11, FRAME_DARK)
	for corner in [o.position, Vector2(o.end.x, o.position.y), o.end, Vector2(o.position.x, o.end.y)]:
		var d := PackedVector2Array([corner + Vector2(0, -5), corner + Vector2(5, 0), corner + Vector2(0, 5), corner + Vector2(-5, 0)])
		draw_colored_polygon(d, FRAME)
		draw_polyline(d + PackedVector2Array([d[0]]), FRAME_DARK, 1.0, true)
