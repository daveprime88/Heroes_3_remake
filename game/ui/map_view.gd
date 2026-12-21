extends Control
## The adventure map. Draws tiles, objects, fog and the hero, and turns taps into
## paths. The first tap on a tile previews the path. A second tap on the same
## tile walks it. Dragging pans the view.

signal walk_requested(path: Array, costs: Array, target: Dictionary)
signal object_tapped(obj: Dictionary)
signal info(text: String)

const UIArt := preload("res://assets/art/art.gd")
const TILE := 72.0
const DRAG_START := 14.0

var cam := Vector2.ZERO
var hero_px := Vector2.ZERO
var preview: Dictionary = {}
var preview_goal := Vector2i(-1, -1)
var walking := false
var _press_pos := Vector2.ZERO
var _press_cam := Vector2.ZERO
var _pressed := false
var _dragging := false
var _time := 0.0

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	hero_px = _center(Game.hero_pos())
	center_on(hero_px, true)

var _since_draw := 0.0

func _process(delta: float) -> void:
	_time += delta
	_since_draw += delta
	# Ambient animation runs at about 30 frames a second to save battery.
	if _since_draw >= 0.033 or walking:
		_since_draw = 0.0
		queue_redraw()

func _center(p: Vector2i) -> Vector2:
	return Vector2(p.x + 0.5, p.y + 0.5) * TILE

func center_on(px: Vector2, instant: bool = false) -> void:
	var target := px - size / 2.0
	if instant:
		cam = _clamp_cam(target)
	else:
		cam = cam.lerp(_clamp_cam(target), 0.25)

func _clamp_cam(c: Vector2) -> Vector2:
	var world := Vector2(World.WIDTH, World.HEIGHT) * TILE
	var margin := TILE * 1.5
	return Vector2(clampf(c.x, -margin, maxf(-margin, world.x - size.x + margin)),
		clampf(c.y, -margin, maxf(-margin, world.y - size.y + margin)))

func follow_hero() -> void:
	center_on(hero_px)

func clear_preview() -> void:
	preview = {}
	preview_goal = Vector2i(-1, -1)

# --- Input ---------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
			_dragging = false
			_press_pos = event.position
			_press_cam = cam
		elif _pressed:
			_pressed = false
			if not _dragging:
				_tap(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _pressed:
		if not _dragging and event.position.distance_to(_press_pos) > DRAG_START:
			_dragging = true
		if _dragging:
			cam = _clamp_cam(_press_cam - (event.position - _press_pos))
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		cam = _clamp_cam(cam + Vector2(0, -60 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 60))

func _tap(pos: Vector2) -> void:
	if walking:
		return
	var cell := Vector2i(((pos + cam) / TILE).floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= World.WIDTH or cell.y >= World.HEIGHT:
		return
	var hero := Game.hero_pos()
	var fogged := not Game.is_explored(cell)
	# Objects in the fog stay hidden. The hero can still walk into the fog.
	var obj := {} if fogged else Game.object_at(cell)
	var near := absi(cell.x - hero.x) <= 1 and absi(cell.y - hero.y) <= 1
	if cell == hero:
		clear_preview()
		info.emit("%s stands here with the army." % Game.state["hero"]["name"])
		return
	# An object next to the hero is used straight away. There is nothing to preview.
	if not obj.is_empty() and near and Game.is_explored(cell):
		clear_preview()
		object_tapped.emit(obj)
		return
	if cell == preview_goal and not preview.is_empty():
		var p := preview
		clear_preview()
		walk_requested.emit(p["path"], p["costs"], p.get("target", {}))
		return
	var found := Game.find_path(hero, cell)
	if found["path"].is_empty() and not (not obj.is_empty() and near):
		clear_preview()
		info.emit("The fog hides that place. Walk closer to see it." if fogged else _why_blocked(cell))
		return
	preview = found
	preview_goal = cell
	var total: int = found["costs"].back() if not found["costs"].is_empty() else 0
	var mp: int = Game.state["hero"]["mp"]
	var days := 0
	if total > mp:
		var max_mp: int = Game.stats()["max_mp"]
		days = int(ceil(float(total - mp) / max_mp))
	var what := _describe(obj) if not obj.is_empty() else ("Into the fog" if fogged else "Walk here")
	var when := "today" if days == 0 else ("in %d day%s" % [days, "s" if days > 1 else ""])
	info.emit("%s: arrives %s. Tap again to go." % [what, when])
	Sound.sfx("tap")

func _why_blocked(cell: Vector2i) -> String:
	match World.tile(cell):
		"f": return "Starry fog covers the old market road. Something that glows could open it."
		"b": return "The bridge is broken. A millwright could mend it."
		"m": return "The marsh is too deep without a guide."
		"w": return "The tide road is under water. The mill lantern would show the way."
		"~": return "Water."
		"^": return "Cliffs."
		"F": return "The forest is too thick to pass."
		"h": return "An empty house."
	return "There is no way there from here."

func _describe(o: Dictionary) -> String:
	match o["type"]:
		"guard": return "%s %s" % [UI.strength_word(o["army"]), Creatures.t(o["army"][0]["type"])["name"].to_lower() + "s"]
		"lantern": return o.get("label", "A dark lantern")
		"town": return "Saltmere"
		"candle": return "A blue candle"
		"chest": return "An old chest"
		"gold": return "Gold"
		"scholar": return "A travelling scholar"
		"waypoint": return "A signal post"
		"recruit": return World.PEOPLE[o["companion"]]["name"]
		"ferryman": return "Old Callum's boat"
		"moth": return "A glowing moth"
		"well": return "The market well"
		"mine": return "An old salt mine"
		"shrine": return "Standing stones"
		"artifact": return "Something glints"
		"bridge": return "The broken bridge"
		"sign": return "A sign"
	return "Something"

# --- Drawing -------------------------------------------------------------

func _hash(x: int, y: int, k: int = 0) -> float:
	var h := (x * 374761393 + y * 668265263 + k * 1442695040) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h % 1000) / 1000.0

func _draw() -> void:
	var x0 := maxi(0, int(cam.x / TILE) - 1)
	var y0 := maxi(0, int(cam.y / TILE) - 1)
	var x1 := mini(World.WIDTH - 1, int((cam.x + size.x) / TILE) + 1)
	var y1 := mini(World.HEIGHT - 1, int((cam.y + size.y) / TILE) + 1)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.12))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			_draw_tile(Vector2i(x, y))
	for o in Game.visible_objects():
		var p: Vector2i = o["pos"]
		if p.x < x0 or p.x > x1 or p.y < y0 or p.y > y1:
			continue
		if Game.is_explored(p):
			_draw_object(o)
	_draw_preview()
	_draw_hero()
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			_draw_fog(Vector2i(x, y))
	_draw_objective()

func _o(p: Vector2i) -> Vector2:
	return Vector2(p) * TILE - cam

func _draw_tile(p: Vector2i) -> void:
	var t := World.tile(p)
	var o := _o(p)
	var r := Rect2(o, Vector2(TILE, TILE))
	var v := _hash(p.x, p.y) * 0.06
	var grass := Color(0.24 + v, 0.4 + v, 0.22)
	match t:
		"f":
			if Game.flag("moth"):
				draw_rect(r, grass)
				_draw_road(p, o)
			else:
				draw_rect(r, Color(0.16, 0.14, 0.3))
				for i in range(5):
					var sp := o + Vector2(_hash(p.x, p.y, i), _hash(p.x, p.y, i + 9)) * TILE
					var tw := 0.5 + 0.5 * sin(_time * 2.0 + i + p.x)
					draw_circle(sp, 1.5 + tw, Color(0.8, 0.85, 1.0, 0.5 + 0.4 * tw))
		"~":
			draw_rect(r, Color(0.1, 0.22 + v, 0.38 + v))
			var wy := o.y + TILE * (0.3 + _hash(p.x, p.y, 3) * 0.4)
			var shift := sin(_time * 1.2 + p.x * 0.7 + p.y) * 4.0
			draw_line(Vector2(o.x + 14 + shift, wy), Vector2(o.x + 34 + shift, wy - 3), Color(0.5, 0.7, 0.9, 0.35), 2.0)
		"^":
			draw_rect(r, Color(0.3, 0.28, 0.27))
			var c := o + Vector2(TILE / 2, TILE * 0.7)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-30, 14), c + Vector2(-4, -44 - v * 80), c + Vector2(28, 14)]), Color(0.45, 0.42, 0.4))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -44 - v * 80), c + Vector2(28, 14), c + Vector2(6, 14)]), Color(0.36, 0.33, 0.32))
		"F", "T":
			draw_rect(r, grass.darkened(0.25 if t == "F" else 0.08))
			var n := 4 if t == "F" else 2
			for i in range(n):
				var tp := o + Vector2(14 + _hash(p.x, p.y, i) * 44, 22 + _hash(p.x, p.y, i + 5) * 36)
				draw_rect(Rect2(tp + Vector2(-3, 6), Vector2(6, 12)), Color(0.3, 0.2, 0.12))
				draw_circle(tp, 15, Color(0.12, 0.3, 0.16))
				draw_circle(tp + Vector2(-4, -4), 10, Color(0.18, 0.4, 0.22))
		"=":
			draw_rect(r, grass)
			_draw_road(p, o)
		"s":
			draw_rect(r, Color(0.72 + v, 0.64 + v, 0.46))
		"m":
			draw_rect(r, Color(0.22, 0.32, 0.26))
			for i in range(4):
				var rp := o + Vector2(10 + _hash(p.x, p.y, i) * 52, 50)
				draw_line(rp, rp + Vector2(2, -22), Color(0.5, 0.55, 0.3), 2.0)
			draw_circle(o + Vector2(36, 36), 12, Color(0.15, 0.25, 0.3, 0.6))
		"b":
			draw_rect(r, Color(0.1, 0.22, 0.38))
			var ok := Game.flag("bridge_mended")
			for i in range(6):
				if not ok and i in [2, 3]:
					continue
				draw_rect(Rect2(o + Vector2(i * 12 + 1, 20), Vector2(10, 32)), Color(0.5, 0.36, 0.22))
		"w":
			draw_rect(r, Color(0.1, 0.24, 0.4))
			var up := int(Game.state["lanterns"]) >= 2
			for i in range(3):
				draw_circle(o + Vector2(14 + i * 22, 36), 10, Color(0.6, 0.6, 0.55) if up else Color(0.2, 0.35, 0.5, 0.6))
		"h":
			draw_rect(r, grass)
			_draw_house(o, p)
		"H":
			draw_rect(r, grass)
			_draw_town(o)
		_:
			draw_rect(r, grass)
			if t == ":":
				for i in range(5):
					var fp := o + Vector2(_hash(p.x, p.y, i), _hash(p.x, p.y, i + 3)) * TILE
					draw_circle(fp, 2.5, [Color(0.95, 0.85, 0.5), Color(0.85, 0.6, 0.9), Color(1, 1, 1)][i % 3])
			elif _hash(p.x, p.y, 7) > 0.6:
				var gp := o + Vector2(_hash(p.x, p.y, 8), _hash(p.x, p.y, 9)) * (TILE - 10) + Vector2(5, 5)
				draw_line(gp, gp + Vector2(-2, -6), Color(0.35, 0.55, 0.3), 1.5)
				draw_line(gp, gp + Vector2(3, -6), Color(0.35, 0.55, 0.3), 1.5)

func _is_road(p: Vector2i) -> bool:
	var t := World.tile(p)
	return t == "=" or t == "b" or (t == "f" and Game.flag("moth")) or t == "w"

func _draw_road(p: Vector2i, o: Vector2) -> void:
	var c := o + Vector2(TILE, TILE) / 2
	var col := Color(0.62, 0.52, 0.36)
	draw_circle(c, 13, col)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _is_road(p + d) or (World.tile(p + d) == "H"):
			draw_line(c, c + Vector2(d) * TILE / 2, col, 26.0)

func _draw_house(o: Vector2, p: Vector2i) -> void:
	var base := o + Vector2(14, 30)
	draw_rect(Rect2(base, Vector2(44, 32)), Color(0.75, 0.68, 0.56))
	draw_colored_polygon(PackedVector2Array([base + Vector2(-6, 2), base + Vector2(22, -20), base + Vector2(50, 2)]), Color(0.55, 0.25, 0.2))
	draw_rect(Rect2(base + Vector2(18, 14), Vector2(10, 18)), Color(0.3, 0.2, 0.15))
	var lit := int(Game.state["lanterns"]) >= 1 and _hash(p.x, p.y, 2) > 0.3
	draw_rect(Rect2(base + Vector2(5, 8), Vector2(8, 8)), Color(1, 0.8, 0.4) if lit else Color(0.2, 0.22, 0.3))

func _draw_town(o: Vector2) -> void:
	var lit := int(Game.state["lanterns"])
	var c := o + Vector2(TILE / 2, TILE * 0.62)
	draw_circle(c, 44, Color(1, 0.8, 0.4, 0.08 + 0.06 * lit))
	draw_rect(Rect2(c + Vector2(-32, -18), Vector2(64, 34)), Color(0.66, 0.6, 0.52))
	for i in range(3):
		var tx := c.x - 30 + i * 26
		draw_rect(Rect2(Vector2(tx, c.y - 40), Vector2(12, 24)), Color(0.72, 0.66, 0.58))
		draw_colored_polygon(PackedVector2Array([Vector2(tx - 3, c.y - 40), Vector2(tx + 6, c.y - 54), Vector2(tx + 15, c.y - 40)]), Color(0.3, 0.38, 0.6))
	draw_rect(Rect2(c + Vector2(-8, -2), Vector2(16, 18)), Color(0.3, 0.2, 0.15))
	for i in range(3):
		draw_circle(c + Vector2(-22 + i * 22, -8), 3.5, Color(1, 0.82, 0.45) if i < lit + 1 else Color(0.3, 0.35, 0.5))
	draw_line(c + Vector2(24, -40), c + Vector2(24, -62), Color(0.3, 0.25, 0.2), 2.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(24, -62), c + Vector2(40, -56), c + Vector2(24, -50)]), UI.GOLD)

func _draw_object(o: Dictionary) -> void:
	var p: Vector2i = o["pos"]
	var c := _o(p) + Vector2(TILE, TILE) / 2
	match o["type"]:
		"candle":
			var done: bool = Game.flag("memory_" + o["id"])
			var glow := 0.6 + 0.4 * sin(_time * 3.0 + p.x)
			draw_circle(c + Vector2(0, -6), 18, Color(0.5, 0.75, 1.0, 0.18 * glow))
			draw_rect(Rect2(c + Vector2(-5, 0), Vector2(10, 18)), Color(0.92, 0.9, 0.82))
			draw_circle(c + Vector2(0, -6), 6, Color(1, 0.8, 0.4) if done else Color(0.55, 0.8, 1.0))
		"prints":
			for i in range(3):
				var fp := c + Vector2(-14 + i * 14, 8 - i * 8)
				draw_circle(fp, 4, Color(0.7, 0.85, 1.0, 0.7))
				draw_circle(fp + Vector2(5, 4), 3, Color(0.7, 0.85, 1.0, 0.6))
		"guard", "lantern", "moth", "recruit", "ferryman":
			_draw_figure(o, c)
		"chest":
			draw_rect(Rect2(c + Vector2(-20, -8), Vector2(40, 26)), Color(0.45, 0.28, 0.14))
			draw_rect(Rect2(c + Vector2(-20, -14), Vector2(40, 10)), Color(0.55, 0.34, 0.16))
			draw_rect(Rect2(c + Vector2(-4, -6), Vector2(8, 10)), UI.GOLD)
		"gold":
			for i in range(5):
				draw_circle(c + Vector2(-12 + (i % 3) * 12, 6 - (i / 3) * 9), 8, UI.GOLD.darkened(0.1 * (i % 2)))
			draw_circle(c + Vector2(6, -14), 3, Color(1, 1, 0.8, 0.5 + 0.5 * sin(_time * 4)))
		"scholar":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-26, 22), c + Vector2(0, -26), c + Vector2(26, 22)]), Color(0.55, 0.45, 0.7))
			draw_rect(Rect2(c + Vector2(-6, 4), Vector2(12, 18)), Color(0.2, 0.15, 0.25))
			draw_circle(c + Vector2(0, -30), 4, UI.GOLD)
		"waypoint":
			draw_line(c + Vector2(0, 26), c + Vector2(0, -28), Color(0.4, 0.3, 0.2), 4.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(2, -28), c + Vector2(28, -20), c + Vector2(2, -12)]), Color(0.2, 0.55, 0.55))
			draw_circle(c + Vector2(-8, -6), 6, UI.GOLD)
		"well":
			draw_circle(c, 20, Color(0.5, 0.5, 0.55))
			draw_circle(c, 13, Color(0.25, 0.45, 0.7))
		"mine":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-30, 24), c + Vector2(0, -24), c + Vector2(30, 24)]), Color(0.42, 0.38, 0.35))
			draw_circle(c + Vector2(0, 14), 12, Color(0.1, 0.08, 0.08))
			if Game.state["done"].has(o["id"]):
				draw_line(c + Vector2(20, 10), c + Vector2(20, -24), Color(0.3, 0.25, 0.2), 2.0)
				draw_colored_polygon(PackedVector2Array([c + Vector2(20, -24), c + Vector2(34, -19), c + Vector2(20, -14)]), UI.GOLD)
		"shrine":
			for i in range(4):
				var a := TAU * i / 4.0 + 0.4
				draw_rect(Rect2(c + Vector2(cos(a), sin(a) * 0.6) * 22 + Vector2(-5, -18), Vector2(10, 22)), Color(0.55, 0.55, 0.6))
			draw_circle(c, 5, Color(0.6, 0.9, 1.0, 0.5 + 0.5 * sin(_time * 2)))
		"artifact":
			draw_circle(c, 18, Color(1, 0.85, 0.5, 0.15 + 0.1 * sin(_time * 3)))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -16), c + Vector2(12, 0), c + Vector2(0, 16), c + Vector2(-12, 0)]), Color(0.6, 0.85, 1.0))
		"sign":
			draw_line(c + Vector2(0, 24), c + Vector2(0, -6), Color(0.4, 0.3, 0.2), 4.0)
			draw_rect(Rect2(c + Vector2(-22, -24), Vector2(44, 20)), Color(0.55, 0.42, 0.26))
		"bridge":
			pass

func _draw_figure(o: Dictionary, c: Vector2) -> void:
	var tex: Texture2D = null
	var h := 62.0
	match o["type"]:
		"guard":
			tex = UIArt.troop(o["army"][0]["type"])
		"lantern":
			var lit := int(Game.state["lanterns"]) >= int(o["lantern"])
			draw_circle(c + Vector2(0, -20), 40 if lit else 22, Color(1, 0.8, 0.4, 0.22) if lit else Color(0.4, 0.6, 1.0, 0.08))
			draw_line(c + Vector2(0, 30), c + Vector2(0, -12), Color(0.25, 0.22, 0.2), 5.0)
			draw_rect(Rect2(c + Vector2(-11, -34), Vector2(22, 24)), Color(0.2, 0.18, 0.15))
			draw_rect(Rect2(c + Vector2(-7, -30), Vector2(14, 16)), Color(1, 0.82, 0.4) if lit else Color(0.15, 0.2, 0.3))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -34), c + Vector2(0, -44), c + Vector2(13, -34)]), Color(0.25, 0.22, 0.2))
			if not lit:
				tex = UIArt.troop(o["army"][0]["type"])
				c += Vector2(22, 8)
				h = 46.0
		"moth":
			tex = UIArt.troop("moth_swarm")
			c += Vector2(0, sin(_time * 2.0) * 4.0)
			draw_circle(c, 30, Color(0.6, 0.85, 1.0, 0.15))
		"recruit", "ferryman":
			var who: String = o["companion"] if o["type"] == "recruit" else "callum"
			if o["type"] == "ferryman":
				draw_colored_polygon(PackedVector2Array([c + Vector2(20, 4), c + Vector2(80, 4), c + Vector2(70, 22), c + Vector2(30, 22)]), Color(0.4, 0.28, 0.18))
				draw_line(c + Vector2(50, 4), c + Vector2(50, -36), Color(0.35, 0.25, 0.15), 3.0)
				draw_circle(c + Vector2(50, -38), 5, Color(0.55, 0.8, 1.0))
			var ptex: Texture2D = UIArt.portrait(who)
			if ptex:
				draw_circle(c, 29, UI.GOLD)
				draw_texture_rect(ptex, Rect2(c - Vector2(26, 26), Vector2(52, 52)), false)
			return
	if tex:
		var sz := tex.get_size()
		var w := h * sz.x / sz.y
		draw_texture_rect(tex, Rect2(c + Vector2(-w / 2, -h + 24), Vector2(w, h)), false)

func _draw_hero() -> void:
	var c := hero_px - cam
	draw_circle(c + Vector2(0, 22), 22, Color(0, 0, 0, 0.3))
	draw_circle(c, 31, Color(1, 0.8, 0.4, 0.2 + 0.08 * sin(_time * 3)))
	draw_circle(c, 28, UI.GOLD)
	var tex: Texture2D = UIArt.portrait(Game.state["hero"]["class"])
	if tex:
		draw_texture_rect(tex, Rect2(c - Vector2(25, 25), Vector2(50, 50)), false)
	draw_line(c + Vector2(22, -10), c + Vector2(22, -46), Color(0.35, 0.25, 0.15), 3.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(23, -46), c + Vector2(44, -40), c + Vector2(23, -32)]), Color(0.18, 0.55, 0.55))
	if Game.flag("moth"):
		var mp := c + Vector2(-30 + sin(_time * 2.2) * 6, -30 + cos(_time * 3.1) * 4)
		draw_circle(mp, 7, Color(0.6, 0.85, 1.0, 0.35))
		draw_circle(mp, 3, Color(0.8, 0.95, 1.0))

func _draw_preview() -> void:
	if preview.is_empty():
		return
	var mp: int = Game.state["hero"]["mp"]
	var path: Array = preview["path"]
	var costs: Array = preview["costs"]
	for i in range(path.size()):
		var c := _o(path[i]) + Vector2(TILE, TILE) / 2
		var ok: bool = int(costs[i]) <= mp
		var col := UI.GREEN if ok else UI.RED
		if i == path.size() - 1:
			draw_arc(c, 16, 0, TAU, 24, col, 4.0)
			draw_circle(c, 6, col)
		else:
			draw_circle(c, 6, col)
	if preview_goal.x >= 0:
		var gc := _o(preview_goal) + Vector2(TILE, TILE) / 2
		draw_arc(gc, 30, 0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)

func _draw_fog(p: Vector2i) -> void:
	if Game.is_explored(p):
		# Soften the edge next to unexplored tiles.
		var edge := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not Game.is_explored(p + d) and (p + d).x >= 0 and (p + d).y >= 0 and (p + d).x < World.WIDTH and (p + d).y < World.HEIGHT:
				edge += 1
		if edge > 0:
			draw_rect(Rect2(_o(p), Vector2(TILE, TILE)), Color(0.06, 0.07, 0.16, 0.18 * edge))
		return
	var o := _o(p)
	draw_rect(Rect2(o, Vector2(TILE, TILE)), Color(0.07, 0.08, 0.17, 0.97))
	for i in range(2):
		var sp := o + Vector2(_hash(p.x, p.y, i + 20), _hash(p.x, p.y, i + 30)) * TILE
		draw_circle(sp, 1.2, Color(0.75, 0.8, 1.0, 0.25 + 0.2 * sin(_time + i + p.y)))

## The objective glows through the fog: it shows where, not what guards it.
func _draw_objective() -> void:
	if size.x < 200 or size.y < 200:
		return
	var ob := Game.objective()
	var p: Vector2i = ob["pos"]
	var c := _o(p) + Vector2(TILE, TILE) / 2
	var pulse := 0.5 + 0.5 * sin(_time * 2.5)
	var rect := Rect2(Vector2(30, 30), size - Vector2(60, 60))
	if rect.has_point(c):
		draw_arc(c, 34 + pulse * 6, 0, TAU, 40, Color(1, 0.82, 0.4, 0.5 + 0.4 * pulse), 3.0)
		draw_circle(c + Vector2(0, -46 - pulse * 4), 6, UI.GOLD)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -40 - pulse * 4), c + Vector2(8, -40 - pulse * 4), c + Vector2(0, -28 - pulse * 4)]), UI.GOLD)
	else:
		# Point at an off-screen objective from the edge of the view.
		var centre := size / 2
		var dir := (c - centre).normalized()
		var t := 1e9
		if dir.x != 0:
			t = minf(t, absf((rect.size.x / 2) / dir.x))
		if dir.y != 0:
			t = minf(t, absf((rect.size.y / 2) / dir.y))
		var at := centre + dir * t
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([at + dir * 18, at - dir * 10 + side * 12, at - dir * 10 - side * 12]), Color(1, 0.82, 0.4, 0.7 + 0.3 * pulse))
