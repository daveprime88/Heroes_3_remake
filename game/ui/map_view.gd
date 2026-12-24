extends Control
## The adventure map. Draws the land, objects, fog and the hero, and turns taps
## into paths. The first tap on a tile previews the path. A second tap on the
## same tile walks it. Dragging pans the view.
##
## The map draws in five layers, each a child node:
## 1. `_ground`: a texture baked once from `map/paint.gd` (meadow, water,
##    roads, trees, cliffs and buildings). A shader moves light on the water.
## 2. `_world`: everything that changes with the story, the objects and small
##    ambient details, from `_draw_world()`.
## 3. `_hero_layer`: the hero and the dust of a walk.
## 4. `_fog`: a starfield shader with soft edges round the explored tiles.
## 5. `_top`: the path preview and the objective marker, which show through
##    the fog.
##
## A drag only moves the layers, so the view follows the finger at the display
## rate. The world and hero layers draw LAYER_MARGIN pixels beyond the view
## and redraw when the view has moved half that far, when something changes,
## and about 30 times a second for ambient motion. Ambient motion stops while
## a finger drags the map, and settles after `Calm.SETTLE_AFTER_MS` without a
## touch, so a phone left on the map draws no frames. With
## Sound.reduced_motion on, the ambient animation stops and the map only
## redraws when something changes.
##
## The drawing code draws on `_ci`, the layer that is drawing. A new kind of
## object draws in `_draw_object()` with the helpers or with `_ci.draw_*()`.
## A bare `draw_*()` call fails, because this control draws nothing itself.

signal walk_requested(path: Array, costs: Array, target: Dictionary)
signal object_tapped(obj: Dictionary)
## A message for the hint bar, such as why a place cannot be reached.
signal info(text: String)
## The player tapped the hero's own tile.
signal hero_tapped
## A tap planned the route now in `preview`. `what` names the place, such as
## "Gold", "Walk here" or "Into the fog". A guard the player has not seen
## never appears in the route or in `what`.
signal route_planned(found: Dictionary, goal: Vector2i, what: String)
## The previewed route was shown, replaced or cleared.
signal preview_changed

const MapPaint := preload("res://ui/map/paint.gd")
const MapArt := preload("res://ui/map/sprites.gd")
const GoldCandle := preload("res://ui/gold_candle.gd")
const Calm := preload("res://ui/calm.gd")
const GROUND := preload("res://ui/map/ground.gdshader")
const FOG := preload("res://ui/map/fog.gdshader")
const TILE := 72.0
const DRAG_START := 14.0
## The bake follows the screen density up to this scale. At 1.49 the baked
## ground stays under 4096 pixels wide, the safe texture limit for GLES 3.
const MAX_BAKE_SCALE := 1.49
## Unexplored texels round the fog mask, so the world edge is always dark.
const FOG_PAD := 2
## While the view moves, the world and hero layers draw this many pixels
## beyond each edge of the view, so a drag can move them without a redraw.
## At rest they draw only the view, which costs about half as much.
const LAYER_MARGIN := 256.0
## The view counts as moving for this many seconds after it last moved.
const MOVING_HOLD := 0.6
## Ambient motion redraws the world layer at most this often, in seconds.
const AMBIENT_STEP := Calm.AMBIENT_STEP

var cam := Vector2.ZERO
var hero_px := Vector2.ZERO
var preview: Dictionary = {}
var preview_goal := Vector2i(-1, -1)
var walking := false
## Taps on the map do nothing until this time, in milliseconds since start.
## A double tap that ends the change of day then cannot give an order.
var taps_ignored_until := 0
## After a dialogue, taps within TAP_GUARD_RADIUS of a spot where the player
## tapped it do nothing, so a late tap meant for the story never plans or
## starts a walk. The guard ends TAP_GUARD_MS after the last tap on a guarded
## spot, at the first press anywhere else on the screen, when a drag of the
## map starts and when a walk starts. A tap on the map then works as usual.
## The spots are in this control's coordinates.
var guarded_spots: Array = []
const TAP_GUARD_RADIUS := 56.0
const TAP_GUARD_MS := 3000
## The time, in milliseconds since start, when the guard ends. A press on a
## guarded spot moves it on, and `_guards()` reads it only on a tap.
var _guard_until := 0
var _press_pos := Vector2.ZERO
var _press_cam := Vector2.ZERO
var _pressed := false
var _dragging := false
var _time := 0.0
## Animation clock. It stops while reduced motion is on.
var _anim := 0.0
var _since_draw := 0.0
var _dirty := true
var _centred := false
## The camera when the world, hero and top layers last drew. Each layer sits
## at its camera minus the live camera, so a drag moves it without a redraw.
var _world_cam := Vector2.ZERO
var _hero_cam := Vector2.ZERO
var _top_cam := Vector2.ZERO
var _hero_due := true
var _was_walking := false
var _shader_anim := -1.0
## The margin that each layer drew with, and the seconds the view still
## counts as moving.
var _world_margin := 0.0
var _hero_margin := 0.0
var _margin := 0.0
var _moving_t := 0.0
var _seen_cam := Vector2(INF, INF)

var _ground: Node2D
var _world: Node2D
var _hero_layer: Node2D
var _fog: Node2D
var _top: Node2D
## The layer that the drawing helpers draw on while it draws.
var _ci: CanvasItem
var _bake_vp: SubViewport
var _mask_vp: SubViewport
var _bake_scale := 1.0
var _ground_mat: ShaderMaterial
var _fog_mat: ShaderMaterial
var _fog_img: Image
var _fog_tex: ImageTexture
var _fog_src := "unset"
var _facing := 1.0
var _last_hero := Vector2.ZERO
var _dust: Array = []
var _dust_t := 0.0
var _font: Font

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_font = get_theme_default_font()
	hero_px = _center(Game.hero_pos())
	_last_hero = hero_px
	_build_layers()
	center_on(hero_px, true)
	resized.connect(_on_resized)
	if not Game.changed.is_connected(_mark_dirty):
		Game.changed.connect(_mark_dirty)
	# A new map is something new to look at, so its ambient motion starts.
	Calm.touched()

func _enter_tree() -> void:
	if not RenderingServer.frame_pre_draw.is_connected(_place_layers):
		RenderingServer.frame_pre_draw.connect(_place_layers)

func _exit_tree() -> void:
	if Game.changed.is_connected(_mark_dirty):
		Game.changed.disconnect(_mark_dirty)
	if RenderingServer.frame_pre_draw.is_connected(_place_layers):
		RenderingServer.frame_pre_draw.disconnect(_place_layers)

func _notification(what: int) -> void:
	# A lost GL context on resume would empty the baked ground. Baking again
	# costs one frame, so it is cheaper than detecting the loss.
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_bake_vp):
		_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_mask_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif what == NOTIFICATION_PREDELETE:
		_park_bakes()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		# Hidden, the map drew nothing, so it draws everything once it shows.
		_dirty = true
		_hero_due = true

func _on_resized() -> void:
	if not _centred and size.x > 0 and size.y > 0:
		_centred = true
		center_on(hero_px, true)
	cam = _clamp_cam(cam)
	_mark_dirty()

func _mark_dirty() -> void:
	_dirty = true

func _still() -> bool:
	var s := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Sound")
	return s != null and bool(s.get("reduced_motion"))

## True while ambient motion runs: reduced motion is off, no finger drags the
## map, and the player touched the screen in the last `Calm.SETTLE_AFTER_MS`.
## A walk keeps it running.
func ambient_running() -> bool:
	return visible and not _still() and not finger_drags() and (walking or not Calm.settled())

## True while a finger is down on the map and drags it.
func finger_drags() -> bool:
	return _pressed and _dragging

func _process(delta: float) -> void:
	# Hidden under the town screen, the map draws and changes nothing.
	if not visible:
		return
	_time += delta
	var still := _still()
	var lively := ambient_running()
	if lively:
		_anim += delta
	_follow_held(delta, still)
	if absf(hero_px.x - _last_hero.x) > 0.5:
		_facing = signf(hero_px.x - _last_hero.x)
	if hero_px != _last_hero or not _dust.is_empty():
		_hero_due = true
	if _travellers_t > 0.0:
		_travellers_t = maxf(0.0, _travellers_t - delta)
		# With reduced motion the light holds still, so only its end redraws.
		if not still or _travellers_t == 0.0:
			_dirty = true
	if walking != _was_walking:
		# The use rings hide during a walk and show after it.
		_was_walking = walking
		_dirty = true
		guarded_spots = []
	_update_dust(delta, still)
	_last_hero = hero_px
	_sync_layers()
	if cam != _seen_cam:
		_seen_cam = cam
		_moving_t = MOVING_HOLD
	else:
		_moving_t = maxf(0.0, _moving_t - delta)
	_margin = LAYER_MARGIN if _moving_t > 0.0 or finger_drags() else 0.0
	_since_draw += delta
	# Ambient motion redraws the world about 30 times a second, and a change
	# redraws it at the same pace. A drag only moves the layers, until the
	# view nears the edge of what the world layer drew.
	var tick := _since_draw >= AMBIENT_STEP and (lively or _dirty)
	if tick or _drifted(_world_cam, _world_margin):
		_since_draw = 0.0
		_dirty = false
		_hero_due = true
		_world.queue_redraw()
		_top.queue_redraw()
		if _shader_anim != _anim:
			_shader_anim = _anim
			_ground_mat.set_shader_parameter("anim_time", _anim)
			_fog_mat.set_shader_parameter("anim_time", _anim)
	if _hero_due or _drifted(_hero_cam, _hero_margin):
		_hero_due = false
		_hero_layer.queue_redraw()
	if cam != _top_cam:
		# The objective marker points from the edge of the view, so it
		# follows every move of the view.
		_top.queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		Calm.touched()
	# A press anywhere else on the screen, also on the sidebar, ends the guard.
	# A press on a guarded spot keeps it for TAP_GUARD_MS more.
	if not guarded_spots.is_empty() and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if _guards(get_global_transform().affine_inverse() * event.position):
			_guard_until = Time.get_ticks_msec() + TAP_GUARD_MS
		else:
			guarded_spots = []

## True once the view has moved far enough from `drawn_cam` that the edge of
## a layer drawn there with `margin` could come into view.
func _drifted(drawn_cam: Vector2, margin: float) -> bool:
	var d := (cam - drawn_cam).abs()
	return d.x > margin * 0.5 or d.y > margin * 0.5

## The camera that the objects on screen match, for the benchmark: the one
## the world layer drew at, moved by the layer's offset.
func objects_cam() -> Vector2:
	return _world_cam - _world.position

## A point in big-map pixels that the view keeps in its middle, as during
## the homecoming, or (-1, -1) for none. The view glides there, or jumps
## there with reduced motion, and keeps it in the middle when its size changes.
var held_px := Vector2(-1, -1)

func hold_view_on(px: Vector2) -> void:
	held_px = px
	_dirty = true

func _follow_held(delta: float, still: bool) -> void:
	if held_px.x < 0.0 or size.y <= 0.0:
		return
	var target := _clamp_cam(held_px - size / 2.0)
	if cam == target:
		return
	if still or cam.distance_to(target) < 0.5:
		cam = target
	else:
		cam = cam.lerp(target, minf(1.0, delta * 10.0))

func _center(p: Vector2i) -> Vector2:
	return Vector2(p.x + 0.5, p.y + 0.5) * TILE

## The middle of a tile in big-map pixels.
func cell_center(p: Vector2i) -> Vector2:
	return _center(p)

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

## The camera position that keeps the view inside the map's margins.
func clamp_cam(c: Vector2) -> Vector2:
	return _clamp_cam(c)

## Asks for a redraw after a change the map cannot see, such as a camera move.
## A tween moves the camera after _process, so the layers that the move needs
## redraw here, in time for the frame that shows the move.
func mark_dirty() -> void:
	_mark_dirty()
	_follow_cam()

## Notes a move of the camera, so that the world and hero layers draw beyond
## the view, and redraws each layer that the move leaves out of place: the
## world and hero layers once the view nears their edge, and the top layer,
## whose objective arrow stays at the edge of the view, on any move.
func _follow_cam() -> void:
	if _world == null:
		return
	if cam != _seen_cam:
		_seen_cam = cam
		_moving_t = MOVING_HOLD
		_margin = LAYER_MARGIN
	if _drifted(_world_cam, _world_margin):
		_world.queue_redraw()
	if _drifted(_hero_cam, _hero_margin):
		_hero_layer.queue_redraw()
	if cam != _top_cam:
		_top.queue_redraw()

func follow_hero() -> void:
	center_on(hero_px)

func clear_preview() -> void:
	var had := not preview.is_empty() or preview_goal.x >= 0
	preview = {}
	preview_goal = Vector2i(-1, -1)
	_dirty = true
	if had:
		preview_changed.emit()

## Shows `found` as the route to `goal`, as if the player had tapped there.
## A second tap on `goal` then walks it.
func show_route(found: Dictionary, goal: Vector2i) -> void:
	preview = found
	preview_goal = goal
	_dirty = true
	preview_changed.emit()

## Plans the way to `cell` and shows it, as a first tap does. The plan leaves
## out guards that the player has not seen. Returns {"ok": true, "what": ...}
## with the name of the place, or {"ok": false, "reason": ...} for the hint bar.
func preview_to(cell: Vector2i) -> Dictionary:
	var fogged := not Game.is_explored(cell)
	var obj := {} if fogged else Game.object_at(cell)
	var found := Game.find_path(Game.hero_pos(), cell, true)
	if found["path"].is_empty():
		clear_preview()
		if not fogged:
			return {"ok": false, "reason": _why_blocked(cell)}
		if _seen_from_a_walk(cell):
			return {"ok": false, "reason": "The fog hides that place. Walk closer to see it."}
		return {"ok": false, "reason": "The fog hides that place, and no known way leads there yet. The goal at the top shows where to go next."}
	show_route(found, cell)
	return {"ok": true, "what": describe(obj) if not obj.is_empty() else ("Into the fog" if fogged else "Walk here")}

## True if the hero can walk today's map to a tile from which `cell` is in
## sight. Guards count as passable, as a planned way may lead through one.
func _seen_from_a_walk(cell: Vector2i) -> bool:
	var grid: Dictionary = Game._search_grid(true)
	var cost: PackedInt32Array = grid["cost"]
	var objs: Dictionary = grid["objs"]
	var w := World.WIDTH
	var reach := float(Game.sight_radius()) + 0.5
	var start := Game.hero_pos()
	var seen := PackedByteArray()
	seen.resize(w * World.HEIGHT)
	seen[start.y * w + start.x] = 1
	var todo: Array[Vector2i] = [start]
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if Vector2(p - cell).length() <= reach:
			return true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := p + Vector2i(dx, dy)
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= World.HEIGHT:
					continue
				var i := q.y * w + q.x
				if seen[i] == 1 or cost[i] <= 0 or (objs.has(i) and objs[i]["type"] != "guard"):
					continue
				seen[i] = 1
				todo.append(q)
	return false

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
			guarded_spots = []
		if _dragging:
			cam = _clamp_cam(_press_cam - (event.position - _press_pos))
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		cam = _clamp_cam(cam + Vector2(0, -60 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 60))

## Guards the canvas points `spots` for TAP_GUARD_MS, or until the next tap
## elsewhere.
func guard_taps_at(spots: Array) -> void:
	var to_local := get_global_transform().affine_inverse()
	guarded_spots = spots.map(func(q): return to_local * (q as Vector2))
	_guard_until = Time.get_ticks_msec() + TAP_GUARD_MS

## True if a tap at `pos`, in this control's coordinates, falls on a guarded
## spot while the guard lasts. A guard that has run out ends here.
func _guards(pos: Vector2) -> bool:
	if guarded_spots.is_empty():
		return false
	if Time.get_ticks_msec() >= _guard_until:
		guarded_spots = []
		return false
	for q in guarded_spots:
		if (q as Vector2).distance_to(pos) <= TAP_GUARD_RADIUS:
			return true
	return false

func _tap(pos: Vector2) -> void:
	if walking or Time.get_ticks_msec() < taps_ignored_until:
		return
	if _guards(pos):
		return
	guarded_spots = []
	_dirty = true
	var cell := Vector2i(((pos + cam) / TILE).floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= World.WIDTH or cell.y >= World.HEIGHT:
		return
	cell = tap_cell(pos + cam)
	var hero := Game.hero_pos()
	# Objects in the fog stay hidden. The hero can still walk into the fog.
	var obj := Game.object_at(cell) if Game.is_explored(cell) else {}
	var near := absi(cell.x - hero.x) <= 1 and absi(cell.y - hero.y) <= 1
	if cell == hero:
		clear_preview()
		hero_tapped.emit()
		return
	# An object next to the hero is used straight away. There is nothing to preview.
	if not obj.is_empty() and near:
		clear_preview()
		object_tapped.emit(obj)
		return
	if cell == preview_goal and not preview.is_empty():
		var p := preview
		clear_preview()
		walk_requested.emit(p["path"], p["costs"], p.get("target", {}))
		return
	var plan := preview_to(cell)
	if not plan["ok"]:
		info.emit(plan["reason"])
		return
	route_planned.emit(preview, preview_goal, plan["what"])
	Sound.sfx("tap")

## How far the picture of a tall object reaches above the top edge of its
## tile, in pixels, as `_draw_object()` draws it: the lantern's post, the
## book over a scholar's tent, a site's pennant, a candle's flame and the
## glow round the standing stones. A relic draws inside its tile, so only
## the room for a fingertip counts above it.
const PICTURE_ABOVE := {"lantern": 18.0, "scholar": 12.0, "site": 10.0, "shrine": 5.0, "candle": 4.0, "artifact": 0.0}
## Room for a fingertip above the top of a tall object's picture, in pixels.
const TAP_SLACK := 14.0

## The tile that a tap at `at`, a point on the big map, is for. A tap on an
## empty tile just above a tall object, within the reach of its picture
## (PICTURE_ABOVE and TAP_SLACK), is for the object's tile, so a tap on a
## lantern's top or a candle's flame uses the lantern or the candle. A tile
## with an object of its own, the hero's tile and a tile in the fog keep the
## tap.
func tap_cell(at: Vector2) -> Vector2i:
	var cell := Vector2i((at / TILE).floor())
	var below := cell + Vector2i(0, 1)
	if below.y >= World.HEIGHT or cell == Game.hero_pos() or not Game.is_explored(cell) \
			or not Game.is_explored(below) or not Game.object_at(cell).is_empty():
		return cell
	var o := Game.object_at(below)
	if o.is_empty() or not PICTURE_ABOVE.has(o["type"]):
		return cell
	return below if at.y >= below.y * TILE - float(PICTURE_ABOVE[o["type"]]) - TAP_SLACK else cell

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
	return describe(o)

## A short name for an object, capitalised to start a sentence, such as
## "A pack of fog wisps" or "The market well".
func describe(o: Dictionary) -> String:
	match o["type"]:
		"guard":
			var kind: String = Creatures.t(o["army"][0]["type"])["name"].to_lower()
			return "%s %s" % [UI.strength_word(o["army"]), kind if kind.ends_with("s") else kind + "s"]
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
		"site":
			var site := String(Materials.TABLE[o["resource"]]["site_name"])
			return ("Saltmere's " + site.to_lower()) if Materials.claimed(Game.state, o["id"]) else "The " + site.to_lower()
		"find":
			# The name says what the find gives, as "Gold" does for a pile.
			for k in o.get("gives", {}):
				if k == "xp":
					return "A lamplighter's log page, %d xp" % int(o["gives"][k])
				var text := Materials.amount_text(k, int(o["gives"][k]))
				return text.substr(0, 1).to_upper() + text.substr(1)
		"shrine": return "Standing stones"
		"artifact": return "Something glints"
		"bridge": return "The broken bridge"
		"sign": return "A sign"
	return "Something"

# --- Layers --------------------------------------------------------------

func _build_layers() -> void:
	var density := 1.0
	if is_inside_tree():
		var vh := get_viewport_rect().size.y
		if vh > 0.0:
			density = float(get_window().size.y) / vh
	_bake_scale = clampf(density, 1.0, MAX_BAKE_SCALE)
	var rect := MapPaint.bake_rect()
	var textures := MapPaint.tile_textures()

	# The bake outlives this screen, so the map that returns after a battle
	# or the town shows at once and does not bake again.
	if _bakes.get("scale", -1.0) == _bake_scale and is_instance_valid(_bakes.get("ground")) \
			and is_instance_valid(_bakes.get("mask")):
		_bake_vp = _bakes["ground"]
		_mask_vp = _bakes["mask"]
	else:
		for k in ["ground", "mask"]:
			if is_instance_valid(_bakes.get(k)):
				(_bakes[k] as Node).queue_free()
		_bake_vp = _make_bake(rect, _bake_scale, MapPaint.terrain_material(0, textures), false)
		_mask_vp = _make_bake(rect, 0.25, MapPaint.terrain_material(1, textures), true)
		add_child(_bake_vp)
		add_child(_mask_vp)
		_bakes = {"scale": _bake_scale, "ground": _bake_vp, "mask": _mask_vp}

	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = GROUND
	_ground_mat.set_shader_parameter("water_mask", _mask_vp.get_texture())
	_ground = Node2D.new()
	_ground.name = "Ground"
	_ground.show_behind_parent = true
	_ground.material = _ground_mat
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ground.draw.connect(func(): _ground.draw_texture_rect(_bake_vp.get_texture(), rect, false))
	add_child(_ground)

	_world = Node2D.new()
	_world.name = "World"
	_world.draw.connect(_draw_world)
	add_child(_world)
	_hero_layer = Node2D.new()
	_hero_layer.name = "Hero"
	_hero_layer.draw.connect(_draw_hero_layer)
	add_child(_hero_layer)

	_fog_img = Image.create(World.WIDTH + FOG_PAD * 2, World.HEIGHT + FOG_PAD * 2, false, Image.FORMAT_L8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = FOG
	_fog_mat.set_shader_parameter("fog_mask", _fog_tex)
	_fog_mat.set_shader_parameter("grid", Vector2(_fog_img.get_width(), _fog_img.get_height()))
	_fog_mat.set_shader_parameter("pad", float(FOG_PAD))
	_fog_mat.set_shader_parameter("tile", TILE)
	_fog = Node2D.new()
	_fog.name = "Fog"
	_fog.material = _fog_mat
	var fog_rect := Rect2(Vector2(-10, -10) * TILE, (Vector2(World.WIDTH, World.HEIGHT) + Vector2(20, 20)) * TILE)
	_fog.draw.connect(func(): _fog.draw_rect(fog_rect, Color.WHITE))
	add_child(_fog)

	_top = Node2D.new()
	_top.name = "PathAndObjective"
	_top.draw.connect(_draw_top)
	add_child(_top)
	_ground_mat.set_shader_parameter("anim_time", _anim)
	_fog_mat.set_shader_parameter("anim_time", _anim)
	_sync_layers()

## The baked ground and water mask that map screens share: {"scale", "ground",
## "mask"}. Between map screens the two SubViewports wait under the scene
## root.
static var _bakes := {}

## Before this screen is freed, it moves the shared bake under the scene root,
## so the next map screen can use it. While the game quits, the bake goes
## with this screen.
func _park_bakes() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null or not tree.root.is_inside_tree():
		return
	for vp in [_bake_vp, _mask_vp]:
		if vp != null and vp.get_parent() == self:
			remove_child(vp)
			tree.root.add_child.call_deferred(vp)

## A SubViewport that renders the static map once. `silhouette` draws the
## sprites in black over the water mask, so water light never shows on them.
static func _make_bake(rect: Rect2, scale_v: float, mat: ShaderMaterial, silhouette: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i((rect.size * scale_v).ceil())
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var root := Node2D.new()
	root.position = -rect.position * scale_v
	root.scale = Vector2(scale_v, scale_v)
	var base := Node2D.new()
	base.material = mat
	base.draw.connect(func(): base.draw_rect(rect, Color.WHITE))
	root.add_child(base)
	var decor := Node2D.new()
	decor.draw.connect(func(): MapPaint.draw_decor(decor, silhouette))
	root.add_child(decor)
	vp.add_child(root)
	return vp

func _sync_layers() -> void:
	_place_layers()
	var src: String = Game.state.get("explored", "") + ("|home" if homecoming_shown() else "")
	if src != _fog_src:
		_fog_src = src
		_fog_img.fill(Color(0, 0, 0))
		for y in range(World.HEIGHT):
			for x in range(World.WIDTH):
				if seen(Vector2i(x, y)):
					_fog_img.set_pixel(x + FOG_PAD, y + FOG_PAD, Color(1, 1, 1))
		_fog_tex.update(_fog_img)
		_dirty = true

## Moves each layer to the live camera. It runs after processing and again
## just before the frame renders, so a camera that a tween moved late in the
## frame still lines the layers up. A layer whose place has not changed is
## not touched, because any change makes low processor mode draw a frame.
func _place_layers() -> void:
	if _ground == null:
		return
	_place(_ground, -cam)
	_place(_fog, -cam)
	_place(_world, _world_cam - cam)
	_place(_hero_layer, _hero_cam - cam)
	_place(_top, _top_cam - cam)

func _place(n: Node2D, at: Vector2) -> void:
	if n.position != at:
		n.position = at

# --- Drawing -------------------------------------------------------------

func _hash(x: int, y: int, k: int = 0) -> float:
	return MapPaint.hash01(x, y, k)

func _o(p: Vector2i) -> Vector2:
	return Vector2(p) * TILE - cam

## The tiles that the world layer draws: the view and the margin round it.
func _view_tiles() -> Rect2i:
	var m := _margin
	var x0 := maxi(0, int((cam.x - m) / TILE) - 2)
	var y0 := maxi(0, int((cam.y - m) / TILE) - 1)
	var x1 := mini(World.WIDTH - 1, int((cam.x + size.x + m) / TILE) + 2)
	var y1 := mini(World.HEIGHT - 1, int((cam.y + size.y + m) / TILE) + 3)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)

## The area that the world layer draws, in view pixels, grown by `extra`.
func _drawn_rect(extra: float) -> Rect2:
	return Rect2(Vector2.ZERO, size).grow(_margin + extra)

func _in_view(r: Rect2) -> bool:
	return _drawn_rect(40.0).intersects(Rect2(r.position - cam, r.size))

func _lanterns() -> int:
	return moment_lit if moment_lit >= 0 else int(Game.state["lanterns"])

## The number of lanterns the map shows lit. While a lantern moment shows the
## new lantern dark, it is one less than the save holds.
func lanterns_shown() -> int:
	return _lanterns()

## Objects on explored tiles in view, back to front. Objects under the fog
## are never drawn, so the map does not reveal unknown enemies.
func _objects_to_draw(v: Rect2i) -> Array:
	var objs: Array = []
	for o in Game.visible_objects():
		var p: Vector2i = o["pos"]
		if v.has_point(p) and Game.is_explored(p):
			objs.append(o)
	objs.sort_custom(func(a, b): return a["pos"].y < b["pos"].y)
	return objs

## Microseconds the last _draw() took, for performance checks.
var draw_usec := 0
## The ids from glint_targets() for the frame being drawn.
var _glints: Array = []

func _draw_world() -> void:
	var t0 := Time.get_ticks_usec()
	_ci = _world
	_world_cam = cam
	_world_margin = _margin
	var v := _view_tiles()
	_draw_bridge()
	_draw_causeway()
	_draw_starfog(v)
	_draw_market()
	_draw_buildings()
	_draw_hearths()
	_draw_harbour_boats()
	_draw_labels()
	var objs := _objects_to_draw(v)
	_glints = glint_targets()
	_draw_use_rings(objs)
	for o in objs:
		_draw_object(o)
	_draw_beams()
	_draw_flotilla()
	_draw_ambient(v)
	_place(_world, Vector2.ZERO)
	draw_usec = Time.get_ticks_usec() - t0

## The hero and the dust of a walk, on their own layer, so a walk redraws
## only this layer on each frame.
func _draw_hero_layer() -> void:
	_ci = _hero_layer
	_hero_cam = cam
	_hero_margin = _margin
	_draw_hero()
	_draw_dust()
	_place(_hero_layer, Vector2.ZERO)

func _draw_top() -> void:
	_top_cam = cam
	_draw_preview(_top)
	_draw_objective()
	_draw_lantern_moment()
	_place(_top, Vector2.ZERO)

# --- Helpers ---

func _soft_at(c: Vector2, size_v: Vector2, col: Color) -> void:
	_ci.draw_texture_rect(MapPaint.soft(), Rect2(c - size_v / 2.0, size_v), false, col)

func _shadow(foot: Vector2, w: float, a: float = 0.45) -> void:
	_soft_at(foot, Vector2(w, w * 0.32), Color(0, 0, 0, a))

## Draws `tex` standing on `foot`, `h` pixels tall. Returns the drawn rect.
func _sprite(tex: Texture2D, foot: Vector2, h: float, flip: bool = false, mod: Color = Color.WHITE, shadow: float = 0.45) -> Rect2:
	if tex == null:
		return Rect2(foot, Vector2.ZERO)
	var sz := tex.get_size()
	var w := h * sz.x / sz.y
	var r := Rect2(foot.x - w / 2.0, foot.y - h, w, h)
	if shadow > 0.0:
		_shadow(foot, w * 0.85, shadow)
	_tex_rect(tex, r, flip, mod)
	return r

func _tex_rect(tex: Texture2D, r: Rect2, flip: bool, mod: Color) -> void:
	if flip:
		_ci.draw_set_transform(Vector2(r.position.x * 2.0 + r.size.x, 0), 0.0, Vector2(-1, 1))
		_ci.draw_texture_rect(tex, r, false, mod)
		_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		_ci.draw_texture_rect(tex, r, false, mod)

func _ellipse(c: Vector2, rx: float, ry: float, col: Color, width: float = -1.0) -> void:
	_ci.draw_set_transform(c, 0.0, Vector2(1.0, ry / rx))
	if width < 0.0:
		_ci.draw_circle(Vector2.ZERO, rx, col)
	else:
		_ci.draw_arc(Vector2.ZERO, rx, 0.0, TAU, 40, col, width * rx / ry, true)
	_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _flicker(seed_v: float) -> float:
	return 0.85 + 0.1 * sin(_anim * 7.0 + seed_v) + 0.05 * sin(_anim * 13.0 + seed_v * 3.0)

## A point inside a baked sprite, given as fractions of its rect.
func _prop_point(pr: Dictionary, fx: float, fy: float) -> Vector2:
	var r: Rect2 = pr["rect"]
	if pr["flip"]:
		fx = 1.0 - fx
	return r.position + Vector2(fx * r.size.x, fy * r.size.y) - cam

# --- State on the land ---

## Starry fog on the old market road, until the moth opens it.
func _draw_starfog(v: Rect2i) -> void:
	if Game.flag("moth"):
		return
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var p := Vector2i(x, y)
			if World.tile(p) != "f" or not Game.is_explored(p):
				continue
			var c := _o(p) + Vector2(TILE, TILE) / 2.0
			for i in range(5):
				var off := (Vector2(_hash(x, y, i + 70), _hash(x, y, i + 80)) - Vector2(0.5, 0.5)) * 64.0
				var breathe := 1.0 + 0.05 * sin(_anim * 0.7 + i * 2.0 + x)
				var bs := lerpf(96.0, 150.0, _hash(x, y, i + 90)) * breathe
				_soft_at(c + off, Vector2(bs, bs * 0.9), Color(0.03, 0.035, 0.09, 0.9))
			_soft_at(c + Vector2(0, -4), Vector2(110, 90), Color(0.18, 0.13, 0.34, 0.3))
			for i in range(9):
				var sp := c + (Vector2(_hash(x, y, i + 40), _hash(x, y, i + 50)) - Vector2(0.5, 0.5)) * 76.0
				var tw := 0.5 + 0.5 * sin(_anim * (1.2 + i * 0.4) + i * 2.1 + x)
				_ci.draw_circle(sp, 0.8 + tw * 1.0, Color(0.82, 0.86, 1.0, 0.4 + 0.55 * tw))

func _draw_bridge() -> void:
	var b := World.object_by_id("bridge")
	var cell: Vector2i = b["pos"] if not b.is_empty() else Vector2i(14, 10)
	if not Game.is_explored(cell):
		return
	var c := _o(cell) + Vector2(TILE, TILE) / 2.0
	if not _in_view(Rect2(c + cam - Vector2(80, 40), Vector2(160, 80))):
		return
	var mended := Game.flag("bridge_mended")
	var x0 := c.x - TILE * 0.62
	var x1 := c.x + TILE * 0.62
	var top := c.y - 15.0
	# Shadow on the water and stone abutments on both banks.
	_soft_at(Vector2(c.x, c.y + 20), Vector2(TILE * 1.5, 26), Color(0, 0.03, 0.08, 0.45))
	for sx in [x0 - 6.0, x1 + 6.0]:
		_ci.draw_rect(Rect2(Vector2(sx - 9, top - 4), Vector2(18, 38)), Color(0.36, 0.33, 0.3))
		_ci.draw_rect(Rect2(Vector2(sx - 9, top - 4), Vector2(18, 8)), Color(0.55, 0.52, 0.47))
		_ci.draw_rect(Rect2(Vector2(sx - 9, top + 26), Vector2(18, 8)), Color(0.24, 0.22, 0.2))
	var n := 14
	var pw := (x1 - x0) / n
	for i in range(n):
		var gap := not mended and i >= 5 and i <= 8
		if gap:
			continue
		var shade := 0.85 + 0.25 * _hash(i, 3, 77)
		var col := Color(0.52, 0.36, 0.2) * shade
		if mended and i >= 5 and i <= 8:
			col = Color(0.74, 0.56, 0.34)
		col.a = 1.0
		var px := x0 + i * pw
		var jag := 0.0
		if not mended and (i == 4 or i == 9):
			jag = 6.0
		_ci.draw_rect(Rect2(Vector2(px + 0.5, top + jag * 0.5), Vector2(pw - 1.0, 30 - jag)), col)
		_ci.draw_line(Vector2(px + pw - 0.5, top), Vector2(px + pw - 0.5, top + 30), Color(0.2, 0.13, 0.07, 0.8), 1.0)
	# Rails with posts. A broken bridge loses the middle of both rails.
	for ry in [top - 2.0, top + 30.0]:
		if mended:
			_ci.draw_line(Vector2(x0 - 4, ry), Vector2(x1 + 4, ry), Color(0.3, 0.2, 0.1), 3.5)
		else:
			_ci.draw_line(Vector2(x0 - 4, ry), Vector2(x0 + pw * 4.6, ry + 3), Color(0.3, 0.2, 0.1), 3.5)
			_ci.draw_line(Vector2(x0 + pw * 9.4, ry - 2), Vector2(x1 + 4, ry), Color(0.3, 0.2, 0.1), 3.5)
		for i in range(0, n + 1, 3):
			if not mended and i > 4 and i < 9:
				continue
			_ci.draw_circle(Vector2(x0 + i * pw, ry), 2.8, Color(0.25, 0.16, 0.08))
	if not mended:
		# Lost planks drift in the current below the gap.
		for i in range(2):
			var drift := Vector2(sin(_anim * 0.8 + i * 2.0) * 3.0, 26 + i * 9 + sin(_anim * 1.3 + i) * 1.5)
			_ci.draw_set_transform(c + drift + Vector2(-6 + i * 12, 0), 0.35 - i * 0.7, Vector2.ONE)
			_ci.draw_rect(Rect2(Vector2(-9, -2.5), Vector2(18, 5)), Color(0.45, 0.3, 0.17, 0.85))
			_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_causeway() -> void:
	var up := _lanterns() >= 2
	var v := _view_tiles()
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			if World.tile(Vector2i(x, y)) != "w":
				continue
			var p := Vector2i(x, y)
			if not Game.is_explored(p):
				continue
			var o := _o(p)
			if not _in_view(Rect2(o + cam, Vector2(TILE, TILE))):
				continue
			for i in range(3):
				var sc := o + Vector2(12 + i * 24 + (_hash(x, y, i) - 0.5) * 6, 36 + (_hash(x, y, i + 5) - 0.5) * 10)
				var rx := 10.0 + _hash(x, y, i + 9) * 3.0
				if up:
					_ellipse(sc + Vector2(0, 4), rx + 3, 7, Color(0.85, 0.93, 0.97, 0.55))
					_ellipse(sc + Vector2(0, 2), rx, 7.5, Color(0.28, 0.27, 0.27))
					_ellipse(sc, rx, 7, Color(0.62, 0.6, 0.55))
					_ellipse(sc - Vector2(2, 2), rx * 0.55, 3.5, Color(0.76, 0.74, 0.68))
				else:
					_ellipse(sc, rx, 6.5, Color(0.25, 0.4, 0.5, 0.45))
					var ring := fmod(_anim * 0.5 + i * 0.33 + x * 0.1, 1.0)
					_ellipse(sc, rx + ring * 8.0, 6.5 + ring * 4.0, Color(0.7, 0.85, 0.95, 0.3 * (1.0 - ring)), 1.2)

const STALLS := [Vector2(11.55, 19.8), Vector2(12.55, 20.6), Vector2(9.35, 20.65), Vector2(11.6, 17.75)]
## How wide each painted stall stands on the map.
const STALL_W := 48.0

## The painted market stalls on explored tiles: {"tex", "foot"} for each,
## with `foot` the bottom centre in big-map pixels. They are closed while the
## market lantern is dark and open once it burns, so they open with the
## district when its lantern moment lights it.
func market_stalls() -> Array:
	var open := _lanterns() >= 1
	var out: Array = []
	for i in range(STALLS.size()):
		if Game.is_explored(Vector2i((STALLS[i] as Vector2).floor())):
			out.append({"tex": MapArt.stall(i, open), "foot": STALLS[i] * TILE})
	return out

func _draw_market() -> void:
	for st in market_stalls():
		var foot: Vector2 = st["foot"]
		if not _in_view(Rect2(foot - Vector2(40, 60), Vector2(80, 70))):
			continue
		var tex: Texture2D = st["tex"]
		_shadow(foot - cam, 54, 0.4)
		_sprite(tex, foot - cam, STALL_W * tex.get_height() / tex.get_width(), false, Color.WHITE, 0.0)

## Buildings stay dim until the lantern of their district burns. Once lit they
## glow, and their chimneys smoke.
func _draw_buildings() -> void:
	var lit := _lanterns()
	for pr in MapPaint.buildings():
		var r: Rect2 = pr["rect"]
		if not _in_view(r):
			continue
		var cell: Vector2i = pr["cell"]
		if not Game.is_explored(cell):
			continue
		var on := lit >= int(pr["district"])
		var tex := MapArt.scenery(pr["key"])
		var sr := Rect2(r.position - cam, r.size)
		if not on:
			_tex_rect(tex, sr, pr["flip"], Color(0.07, 0.09, 0.24, 0.55))
			continue
		var fl := _flicker(cell.x * 1.3 + cell.y)
		_soft_at(sr.get_center() + Vector2(0, sr.size.y * 0.15), sr.size * Vector2(1.3, 0.9), Color(1.0, 0.72, 0.35, 0.16 * fl))
	# The castle shows one beacon on a tower for each lantern relit.
	var town := _prop_by_kind("town")
	if not town.is_empty() and Game.is_explored(World.TOWN) and _in_view(town["rect"]):
		var spots := [Vector2(0.5, 0.12), Vector2(0.2, 0.3), Vector2(0.86, 0.3)]
		for i in range(3):
			var sp := _prop_point(town, spots[i].x, spots[i].y)
			if i < lit:
				var fl2 := _flicker(i * 2.7)
				_soft_at(sp, Vector2(46, 46) * fl2, Color(1.0, 0.75, 0.35, 0.55))
				_ci.draw_circle(sp, 4.0, Color(1.0, 0.92, 0.62))
			else:
				_ci.draw_circle(sp, 3.0, Color(0.35, 0.42, 0.62, 0.9))

func _prop_by_kind(kind: String) -> Dictionary:
	return MapPaint.building(kind)

## The house beside each family's candle, by candle id.
const HEARTH_HOUSES := {"candle_steps": Vector2i(6, 6), "candle_pell": Vector2i(30, 4),
	"candle_morrow": Vector2i(30, 9), "candle_quill": Vector2i(30, 12)}
## Points of each house picture, as fractions of its rect: one painted
## window, the doorstep and the top of the chimney.
const HOUSE_WINDOW := {"cottage": Vector2(0.32, 0.43), "fishery": Vector2(0.41, 0.54)}
const HOUSE_DOORSTEP := {"cottage": Vector2(0.55, 0.81), "fishery": Vector2(0.61, 0.8)}
const HOUSE_CHIMNEY := {"cottage": Vector2(0.405, 0.14), "fishery": Vector2(0.37, 0.05)}
## The thread of smoke over a paid hearth: puffs, and its height in pixels.
const SMOKE_PUFFS := 7
const SMOKE_RISE := 46.0

## The house picture on `cell`, or {}.
func _house_at(cell: Vector2i) -> Dictionary:
	for pr in MapPaint.buildings():
		if pr["kind"] == "house" and pr["cell"] == cell:
			return pr
	return {}

## The warm windows of the hearths that Hester has lit, in big-map pixels:
## one {"id": candle id, "at": the window, "door": the doorstep, "chimney":
## the chimney top, "cell", "district"} for each paid home, explored or not.
## A save without "homes" has none.
func warm_windows() -> Array:
	var homes = Game.state.get("homes", {})
	var out: Array = []
	if typeof(homes) != TYPE_DICTIONARY:
		return out
	for id in HEARTH_HOUSES:
		if not homes.get(id, false):
			continue
		var pr := _house_at(HEARTH_HOUSES[id])
		if pr.is_empty():
			continue
		var k: String = pr["key"]
		var w: Vector2 = HOUSE_WINDOW.get(k, Vector2(0.4, 0.5))
		var d: Vector2 = HOUSE_DOORSTEP.get(k, Vector2(0.55, 0.8))
		var c: Vector2 = HOUSE_CHIMNEY.get(k, Vector2(0.4, 0.1))
		out.append({"id": id, "at": _prop_point(pr, w.x, w.y) + cam, "door": _prop_point(pr, d.x, d.y) + cam,
			"chimney": _prop_point(pr, c.x, c.y) + cam, "cell": pr["cell"], "district": int(pr["district"])})
	return out

## The puffs of the smoke thread over a chimney at `top`, lowest first, as
## [centre, radius, alpha]. The thread rises and sways slowly. With reduced
## motion it holds still.
func smoke_puffs(top: Vector2) -> Array:
	var out: Array = []
	for i in SMOKE_PUFFS:
		var f := (float(i) + fmod(_anim * 0.35, 1.0)) / SMOKE_PUFFS
		var sway := sin(_anim * 0.9 + f * 4.0 + top.x * 0.05) * 3.0 * f + 6.0 * f * f
		out.append([top + Vector2(sway, -SMOKE_RISE * f), lerpf(2.2, 5.0, f), 0.5 * (1.0 - f) + 0.08])
	return out

## A paid hearth warms its family's house, in a lit or dark district alike:
## a bright window with a wide glow and a pool of firelight on the doorstep.
## In a dark district a thin thread of smoke rises from its chimney too. A
## lit district already smokes from every chimney. The light flickers a
## little and the smoke drifts up. With reduced motion both hold still.
func _draw_hearths() -> void:
	var lit := _lanterns()
	for wv in warm_windows():
		var at: Vector2 = wv["at"] - cam
		if not Game.is_explored(wv["cell"]) or not _drawn_rect(80.0).has_point(at):
			continue
		var fl := _flicker(at.x * 0.013 + 5.0)
		var door: Vector2 = wv["door"] - cam
		# Firelight over the whole house, so it reads warm beside lit
		# neighbours too.
		_soft_at((at + door) / 2.0, Vector2(120, 84) * fl, Color(1.0, 0.68, 0.3, 0.34))
		_soft_at(door + Vector2(0, 2), Vector2(70, 26) * fl, Color(1.0, 0.68, 0.3, 0.7))
		_soft_at(door + Vector2(0, -10), Vector2(22, 30), Color(1.0, 0.78, 0.42, 0.45 * fl))
		if lit < int(wv["district"]):
			for p in smoke_puffs(wv["chimney"] - cam):
				_soft_at(p[0], Vector2(p[1], p[1]) * 2.4, Color(0.86, 0.86, 0.9, p[2]))
		_soft_at(at, Vector2(80, 72) * fl, Color(1.0, 0.66, 0.26, 0.8))
		_soft_at(at, Vector2(26, 26), Color(1.0, 0.9, 0.6, 0.9 * fl))
		_ci.draw_rect(Rect2(at - Vector2(5, 6), Vector2(10, 12)), Color(1.0, 0.88, 0.52))
		_ci.draw_rect(Rect2(at - Vector2(0.6, 6), Vector2(1.2, 12)), Color(0.45, 0.26, 0.1, 0.7))
		_ci.draw_rect(Rect2(at - Vector2(5, 0.6), Vector2(10, 1.2)), Color(0.45, 0.26, 0.1, 0.7))

## The ending that the player chose: "beacon", "flotilla", or "" before the
## last choice.
func _ending() -> String:
	return String(Game.state.get("ending", ""))

## True once the player has chosen an ending: the families' boats are home
## and every candle flame is gold.
func homecoming_shown() -> bool:
	return _ending() != ""

## True if the lighthouse sweeps its beam: only for the permanent beacon.
func beacon_beam_shown() -> bool:
	return _lanterns() >= 3 and _ending() == "beacon"

## True if candle `o` shows a gold flame: its memory was seen, or the
## families are home. The memories in the save do not change.
func candle_gold(o: Dictionary) -> bool:
	return Game.flag("memory_" + String(o["id"])) or homecoming_gold() >= 0.5

## How far every candle has turned gold for the homecoming, from 0 to 1, or
## -1 to follow the save: gold once an ending is chosen. The homecoming holds
## the candles blue until its page says that they turn gold.
var candles_gold := -1.0
## How long the candles take to turn gold, in seconds.
const CANDLES_TURN := 1.6

func hold_candles_blue() -> void:
	candles_gold = 0.0
	_dirty = true

## Turns every candle gold. With reduced motion they are gold at once.
func turn_candles_gold() -> void:
	if candles_gold < 0.0 or candles_gold >= 1.0:
		return
	if _still() or not is_inside_tree():
		candles_gold = 1.0
		_dirty = true
		return
	var tw := create_tween()
	tw.tween_method(func(v: float):
		candles_gold = v
		_dirty = true, candles_gold, 1.0, CANDLES_TURN).set_trans(Tween.TRANS_SINE)

## How gold the whole candle is, from 0 to 1. A seen memory turns only the
## flame gold. The homecoming turns the wax gold too.
func homecoming_gold() -> float:
	if candles_gold >= 0.0:
		return candles_gold
	return 1.0 if homecoming_shown() else 0.0

## The sea that the homecoming view shows, from the breakwater to the top of
## the map. Once an ending is chosen it shows as seen, so the returning
## boats and the flotilla's arc are in view on any route to the breakwater.
const HOMECOMING_WATER := Rect2i(33, 0, 3, 11)

## True if the player can see `cell`: it is explored, or it is the sea of
## the homecoming once an ending is chosen.
func seen(cell: Vector2i) -> bool:
	if Game.is_explored(cell):
		return true
	return homecoming_shown() and HOMECOMING_WATER.has_point(cell) and World.tile(cell) == "~"

const MOORINGS := [Vector2(33.55, 12.7), Vector2(34.6, 17.4), Vector2(33.7, 3.4)]
const HOMECOMING := [Vector2(34.9, 9.3), Vector2(35.2, 14.3), Vector2(34.4, 19.6), Vector2(35.3, 1.8)]
## The homecoming boat that the flotilla's arc of moth lights leads in. It
## is north of the lighthouse, so the ending's story pages do not cover it.
const FLOTILLA_BOAT := 3
## The moth lights on the flotilla's arc.
const FLOTILLA_LIGHTS := 7

## Boats on the harbour. Once the player chooses how the harbour keeps its
## light, the families' boats come home and moor along the shore.
func _draw_harbour_boats() -> void:
	var tex := MapArt.scenery("boat")
	var spots: Array = MOORINGS.duplicate()
	if homecoming_shown():
		spots.append_array(HOMECOMING)
	for i in range(spots.size()):
		var w: Vector2 = spots[i] * TILE
		var cell := Vector2i((spots[i] as Vector2).floor())
		if not seen(cell) or not _in_view(Rect2(w - Vector2(40, 70), Vector2(80, 80))):
			continue
		var bob := sin(_anim * 1.4 + i * 1.9) * 2.0
		var foot := w - cam + Vector2(0, bob)
		_ellipse(foot + Vector2(0, -2), 30, 6, Color(0.85, 0.94, 1.0, 0.25), 1.5)
		_sprite(tex, foot, 58.0, i % 2 == 1, Color.WHITE, 0.0)
		if i >= MOORINGS.size():
			var lamp := foot + Vector2(10 if i % 2 == 0 else -10, -38)
			_soft_at(lamp, Vector2(30, 30), Color(1.0, 0.8, 0.4, 0.5 * _flicker(i)))

## Landmark names under the castle, the market, the mill and the harbour. A
## small flame appears on the label once its lantern burns.
func _draw_labels() -> void:
	var lit := _lanterns()
	_label("Saltmere", World.TOWN, Vector2(2.55, 8.45), lit >= 1)
	_label("Market", Vector2i(10, 19), Vector2(10.5, 20.12), lit >= 1)
	_label("Mill", Vector2i(21, 2), Vector2(21.7, 3.12), lit >= 2)
	_label("Harbour", Vector2i(32, 6), Vector2(32.35, 7.05), lit >= 3)

func _label(text: String, cell: Vector2i, at: Vector2, flame: bool) -> void:
	if not Game.is_explored(cell):
		return
	var size_px := 15
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var w := tw + (34.0 if flame else 20.0)
	var c := at * TILE - cam
	var r := Rect2(c - Vector2(w / 2.0, 11), Vector2(w, 22))
	if not _drawn_rect(40.0).intersects(r):
		return
	_ci.draw_rect(Rect2(r.position + Vector2(1.5, 2.5), r.size), Color(0, 0, 0, 0.35))
	var lx := r.position.x
	var rx := r.end.x
	var y0 := r.position.y
	var tail := Color(0.7, 0.58, 0.38)
	_ci.draw_colored_polygon(PackedVector2Array([Vector2(lx - 10, y0 + 4), Vector2(lx + 4, y0 + 4), Vector2(lx + 4, y0 + 20), Vector2(lx - 10, y0 + 20), Vector2(lx - 5, y0 + 12)]), tail)
	_ci.draw_colored_polygon(PackedVector2Array([Vector2(rx + 10, y0 + 4), Vector2(rx + 10, y0 + 20), Vector2(rx - 4, y0 + 20), Vector2(rx - 4, y0 + 4), Vector2(rx + 5, y0 + 12)]), tail)
	_ci.draw_rect(r, Color(0.94, 0.87, 0.7))
	_ci.draw_rect(r, Color(0.55, 0.4, 0.22), false, 1.5)
	var tx := r.position.x + (24.0 if flame else 10.0)
	_ci.draw_string(_font, Vector2(tx, r.position.y + 16.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(0.27, 0.17, 0.08))
	if flame:
		var fp := r.position + Vector2(13, 11)
		_soft_at(fp, Vector2(22, 22), Color(1.0, 0.7, 0.3, 0.7 * _flicker(tw)))
		_ci.draw_colored_polygon(PackedVector2Array([fp + Vector2(0, -6), fp + Vector2(3.5, 1), fp + Vector2(0, 4), fp + Vector2(-3.5, 1)]), Color(1.0, 0.78, 0.3))

# --- Objects ---

## A gold ring under each object next to the hero: one tap uses it.
func _draw_use_rings(objs: Array) -> void:
	if walking:
		return
	var hero := Game.hero_pos()
	var pulse := 0.5 + 0.5 * sin(_anim * 3.0)
	for o in objs:
		if o["type"] in ["prints", "bridge", "town"]:
			continue
		var p: Vector2i = o["pos"]
		if absi(p.x - hero.x) > 1 or absi(p.y - hero.y) > 1:
			continue
		var foot := _o(p) + Vector2(TILE / 2.0, TILE * 0.82)
		_ellipse(foot, 30, 11, Color(0.08, 0.05, 0.0, 0.35), 4.0)
		_ellipse(foot, 30, 11, Color(1.0, 0.85, 0.45, 0.55 + 0.35 * pulse), 2.0)

func _draw_object(o: Dictionary) -> void:
	var p: Vector2i = o["pos"]
	var c := _o(p) + Vector2(TILE, TILE) / 2.0
	var foot := c + Vector2(0, 26)
	match o["type"]:
		"candle":
			var done := candle_gold(o)
			var g := homecoming_gold()
			var r := _sprite(MapArt.scenery("candle"), foot, 46.0, false, Color(1, 1, 1, 1.0 - g * g))
			if g > 0.0:
				_sprite(GoldCandle.texture(), foot, 46.0, false, Color(1, 1, 1, g), 0.0)
			var flame := r.position + Vector2(r.size.x * 0.45, r.size.y * 0.1)
			var glow := 0.7 + 0.3 * sin(_anim * 3.0 + p.x)
			if g > 0.0:
				_soft_at(flame + Vector2(0, 12), Vector2(70, 70) * glow, Color(1.0, 0.75, 0.3, 0.45 * g))
			if done:
				_soft_at(flame, Vector2(44, 44) * glow, Color(1.0, 0.75, 0.3, 0.6))
				_ci.draw_colored_polygon(PackedVector2Array([flame + Vector2(0, -9), flame + Vector2(4.5, 1), flame + Vector2(0, 5), flame + Vector2(-4.5, 1)]), Color(1.0, 0.8, 0.35))
				_ci.draw_circle(flame + Vector2(0, 1), 2.2, Color(1, 0.97, 0.8))
			else:
				_soft_at(flame, Vector2(48, 48) * glow, Color(0.45, 0.7, 1.0, 0.55))
		"prints":
			for i in range(3):
				var fp := c + Vector2(-16 + i * 15, 10 - i * 9)
				_soft_at(fp, Vector2(18, 14), Color(0.55, 0.8, 1.0, 0.35))
				_ellipse(fp, 3.2, 5.0, Color(0.78, 0.9, 1.0, 0.85))
				_ellipse(fp + Vector2(6, 5), 2.8, 4.4, Color(0.78, 0.9, 1.0, 0.7))
		"guard":
			_draw_guard(o, c)
		"lantern":
			_draw_lantern(o, c)
		"moth":
			var hover := c + Vector2(0, sin(_anim * 2.0) * 4.0 - 6)
			_shadow(foot, 34, 0.3)
			_soft_at(hover, Vector2(84, 84), Color(0.55, 0.8, 1.0, 0.4))
			_sprite(MapArt.troop("moth_swarm"), hover + Vector2(0, 30), 62.0, false, Color.WHITE, 0.0)
		"recruit", "ferryman":
			_draw_person(o, c)
		"chest":
			_sprite(MapArt.scenery("chest"), foot, 44.0)
			if o["id"] in _glints:
				_glint(c + Vector2(6, -12), p.x)
			else:
				_sparkle(c + Vector2(4, -14), p.x)
		"gold":
			_sprite(MapArt.scenery("gold"), foot, 38.0)
			_sparkle(c + Vector2(-8, -6), p.y)
		"scholar":
			_sprite(MapArt.scenery("scholar"), foot, 66.0)
			if o["id"] in _glints:
				_book(c + Vector2(26, -34))
				_glint(c + Vector2(40, -46), p.x)
		"waypoint":
			_sprite(MapArt.scenery("waypoint"), foot, 70.0, true)
		"well":
			_sprite(MapArt.scenery("well"), foot, 60.0)
			if int(Game.state["well_day"]) != int(Game.state["day"]):
				_sparkle(c + Vector2(0, 4), 3.0, Color(0.6, 0.85, 1.0))
		"mine":
			var mr := _sprite(MapArt.scenery("mine"), foot, 56.0)
			if o["id"] in _glints:
				_glint(c + Vector2(-4, 0), p.x)
			if Game.state["done"].has(o["id"]):
				var pole := Vector2(mr.end.x - 8, mr.position.y + 6)
				_ci.draw_line(pole + Vector2(0, 26), pole + Vector2(0, -16), Color(0.3, 0.22, 0.14), 2.5)
				var wave := sin(_anim * 4.0) * 2.0
				_ci.draw_colored_polygon(PackedVector2Array([pole + Vector2(1, -16), pole + Vector2(18, -11 + wave), pole + Vector2(1, -5)]), UI.GOLD)
		"shrine":
			var pulse := 0.5 + 0.5 * sin(_anim * 2.0)
			_soft_at(c + Vector2(0, -6), Vector2(80, 70), Color(0.45, 0.8, 1.0, 0.18 + 0.15 * pulse))
			_sprite(MapArt.scenery("shrine"), foot, 56.0)
		"artifact":
			_shadow(foot, 26, 0.35)
			var hov := sin(_anim * 2.2) * 3.0
			var g := c + Vector2(0, -4 + hov)
			_soft_at(g, Vector2(54, 54), Color(1.0, 0.85, 0.5, 0.35 + 0.15 * sin(_anim * 3.0)))
			_ci.draw_colored_polygon(PackedVector2Array([g + Vector2(0, -15), g + Vector2(11, -2), g + Vector2(0, 14), g + Vector2(-11, -2)]), Color(0.45, 0.75, 1.0))
			_ci.draw_colored_polygon(PackedVector2Array([g + Vector2(0, -15), g + Vector2(11, -2), g + Vector2(0, -2)]), Color(0.75, 0.92, 1.0))
			_ci.draw_polyline(PackedVector2Array([g + Vector2(0, -15), g + Vector2(11, -2), g + Vector2(0, 14), g + Vector2(-11, -2), g + Vector2(0, -15)]), Color(0.1, 0.2, 0.4), 1.5, true)
			_sparkle(g + Vector2(8, -12), p.x)
		"sign":
			_draw_sign(c)
		"site":
			_draw_site(o, c, foot)
		"find":
			_sprite(ResourceArt.texture(ResourceArt.find_key(o)), foot + Vector2(0, -4), 40.0)
			_sparkle(c + Vector2(10, -10), p.x + p.y)
		"bridge", "town":
			pass

## A material site. Once Saltmere owns it, a gold pennant flies over it, as
## over the salt mine.
func _draw_site(o: Dictionary, c: Vector2, foot: Vector2) -> void:
	var r := _sprite(ResourceArt.texture(String(o["id"])), foot + Vector2(0, 6), 70.0)
	if Materials.claimed(Game.state, o["id"]):
		var pole := Vector2(r.end.x - 10, r.position.y + 8)
		_ci.draw_line(pole + Vector2(0, 26), pole + Vector2(0, -16), Color(0.3, 0.22, 0.14), 2.5)
		var wave := 0.0 if _still() else sin(_anim * 4.0) * 2.0
		_ci.draw_colored_polygon(PackedVector2Array([pole + Vector2(1, -16), pole + Vector2(18, -11 + wave), pole + Vector2(1, -5)]), UI.GOLD)

## The kinds of optional find that glint on the map until the player uses
## one of that kind.
const GLINT_KINDS := ["chest", "scholar", "mine"]

## The ids of the objects that glint: for each kind in GLINT_KINDS, the
## first one in World.OBJECTS that the player has revealed and not used, and
## none once she has used one of that kind. Nothing glints from the third
## lantern on, while Mote asks the last question and at the homecoming.
func glint_targets() -> Array:
	if int(Game.state.get("lanterns", 0)) >= 3 or String(Game.state.get("ending", "")) != "":
		return []
	var used := {}
	for o in World.OBJECTS:
		if o["type"] in GLINT_KINDS and Game.state["done"].has(o["id"]):
			used[o["type"]] = true
	var out: Array = []
	var found := {}
	for o in Game.visible_objects():
		var kind: String = o["type"]
		if not kind in GLINT_KINDS or used.has(kind) or found.has(kind) or not Game.is_explored(o["pos"]):
			continue
		found[kind] = true
		out.append(o["id"])
	return out

## A small four-point glint that brightens now and then. With reduced motion
## it holds still at half strength, as a marker.
func _glint(at: Vector2, seed_v: float) -> void:
	var s := 0.55
	if not _still():
		var t := fmod(_anim * 0.45 + seed_v * 0.29, 1.0)
		s = 0.25 + 0.75 * pow(sin(t * PI), 4.0)
	_soft_at(at, Vector2(30, 30) * (0.7 + 0.5 * s), Color(1.0, 0.9, 0.55, 0.55 * s))
	var l := 6.0 + 7.0 * s
	var w := 1.6 + 0.8 * s
	var col := Color(1.0, 0.97, 0.82, 0.5 + 0.5 * s)
	_ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -l), at + Vector2(w, 0), at + Vector2(0, l), at + Vector2(-w, 0)]), col)
	_ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-l, 0), at + Vector2(0, -w), at + Vector2(l, 0), at + Vector2(0, w)]), col)
	_ci.draw_circle(at, 1.8 + s, Color(1, 1, 0.92, 0.6 + 0.4 * s))

## An open book over the scholar's tent: someone here teaches. It bobs a
## little, and holds still with reduced motion.
func _book(at: Vector2) -> void:
	_soft_at(at, Vector2(56, 44), Color(1.0, 0.88, 0.55, 0.45))
	# The book is drawn about its middle at 1.3 times its size.
	_ci.draw_set_transform(at + Vector2(0, sin(_anim * 1.8) * 2.0), 0.0, Vector2(1.3, 1.3))
	var p := Vector2.ZERO
	var ink := Color(0.25, 0.15, 0.08)
	var left := PackedVector2Array([p + Vector2(0, -5), p + Vector2(-12, -8), p + Vector2(-12, 5), p + Vector2(0, 8)])
	var right := PackedVector2Array([p + Vector2(0, -5), p + Vector2(12, -8), p + Vector2(12, 5), p + Vector2(0, 8)])
	_ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-13, -6), p + Vector2(13, -6), p + Vector2(13, 7), p + Vector2(0, 10), p + Vector2(-13, 7)]), Color(0.55, 0.22, 0.18))
	for page in [left, right]:
		_ci.draw_colored_polygon(page, Color(0.98, 0.93, 0.8))
		_ci.draw_polyline(page + PackedVector2Array([page[0]]), ink, 1.2, true)
	for i in range(3):
		var y := -3.0 + i * 3.0
		_ci.draw_line(p + Vector2(-9, y - 1.5), p + Vector2(-3, y), Color(ink, 0.6), 1.0)
		_ci.draw_line(p + Vector2(3, y), p + Vector2(9, y - 1.5), Color(ink, 0.6), 1.0)
	_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _sparkle(at: Vector2, seed_v: float, col: Color = Color(1, 0.97, 0.8)) -> void:
	var t := fmod(_anim * 0.7 + seed_v * 0.37, 1.0)
	var s := sin(t * PI)
	if s < 0.05:
		return
	var l := 7.0 * s
	_ci.draw_line(at - Vector2(l, 0), at + Vector2(l, 0), Color(col, 0.9 * s), 1.5)
	_ci.draw_line(at - Vector2(0, l), at + Vector2(0, l), Color(col, 0.9 * s), 1.5)
	_ci.draw_circle(at, 1.8 * s, Color(col, s))

func _draw_guard(o: Dictionary, c: Vector2) -> void:
	var kind: String = o["army"][0]["type"]
	var flying := kind in ["fog_wisp", "storm_spirit", "dusk_moth", "moth_swarm"]
	var foot := c + Vector2(0, 26)
	var lift := (sin(_anim * 2.0 + c.x) * 3.0 - 4.0) if flying else 0.0
	_soft_at(foot, Vector2(70, 26), Color(0.55, 0.05, 0.02, 0.35))
	_shadow(foot, 46, 0.45)
	_sprite(MapArt.troop(kind), foot + Vector2(0, lift), 70.0, true, Color.WHITE, 0.0)

func _draw_lantern(o: Dictionary, c: Vector2) -> void:
	var lit := _lanterns() >= int(o["lantern"])
	var foot := c + Vector2(-6, 26)
	var tex := MapArt.scenery("lantern")
	if lit:
		var fl := _flicker(c.x)
		_soft_at(foot + Vector2(8, -4), Vector2(190, 74), Color(1.0, 0.75, 0.35, 0.38 * fl))
		var r := _sprite(tex, foot, 80.0)
		var head := r.position + Vector2(r.size.x * 0.69, r.size.y * 0.44)
		_soft_at(head, Vector2(170, 170) * fl, Color(1.0, 0.76, 0.36, 0.5))
		_soft_at(head, Vector2(44, 44), Color(1.0, 0.96, 0.75, 0.9))
	else:
		var r2 := _sprite(tex, foot, 80.0, false, Color(0.5, 0.56, 0.72))
		var head2 := r2.position + Vector2(r2.size.x * 0.69, r2.size.y * 0.44)
		_soft_at(head2, Vector2(30, 30), Color(0.4, 0.55, 0.9, 0.25))
		# During its lantern moment the guards are already beaten.
		if o["pos"] == _moment_cell:
			return
		var kind: String = o["army"][0]["type"]
		_soft_at(c + Vector2(24, 30), Vector2(56, 22), Color(0.55, 0.05, 0.02, 0.3))
		_sprite(MapArt.troop(kind), c + Vector2(24, 32), 52.0, true)

## Seconds that the travellers' portraits stay lit after light_travellers().
const TRAVELLERS_LIT := 3.0
var _travellers_t := 0.0

## Lights both travellers' portraits for TRAVELLERS_LIT seconds, so the
## player sees what to tap to compare them.
func light_travellers() -> void:
	_travellers_t = TRAVELLERS_LIT
	_dirty = true

## True while the travellers' portraits are lit.
func travellers_lit() -> bool:
	return _travellers_t > 0.0

## A companion or Old Callum: a framed portrait on a post, so faces read at
## phone size. Callum's boat waits on the water beside him. A lit traveller
## has a gold glow and a ring round the frame.
func _draw_person(o: Dictionary, c: Vector2) -> void:
	var who: String = o["companion"] if o["type"] == "recruit" else "callum"
	if o["type"] == "ferryman":
		var bob := sin(_anim * 1.3) * 2.0
		var bf := c + Vector2(66, 30 + bob)
		_ellipse(bf + Vector2(0, -2), 32, 6, Color(0.85, 0.94, 1.0, 0.3), 1.5)
		_sprite(MapArt.scenery("boat"), bf, 64.0, false, Color.WHITE, 0.0)
		var lamp := bf + Vector2(-4, -50)
		_soft_at(lamp, Vector2(34, 34), Color(0.5, 0.75, 1.0, 0.6 * _flicker(3.0)))
	var foot := c + Vector2(0, 26)
	_shadow(foot, 40, 0.45)
	_ci.draw_line(foot, c + Vector2(0, 4), Color(0.3, 0.2, 0.12), 4.0)
	var head := c + Vector2(0, -8)
	var lit := 0.0
	if o["type"] == "recruit" and _travellers_t > 0.0:
		lit = clampf(_travellers_t / 0.5, 0.0, 1.0)
		var pulse := 1.0 if _still() else 0.75 + 0.25 * sin(_time * 6.0)
		_soft_at(head, Vector2(130, 130), Color(1.0, 0.85, 0.45, 0.85 * lit * pulse))
	_ci.draw_circle(head + Vector2(1.5, 2.5), 28, Color(0, 0, 0, 0.35))
	_ci.draw_circle(head, 28, UI.GOLD.darkened(0.35))
	_ci.draw_circle(head, 26, UI.GOLD)
	var tex := MapArt.portrait(who)
	if tex:
		_ci.draw_texture_rect(tex, Rect2(head - Vector2(23, 23), Vector2(46, 46)), false)
	_ci.draw_arc(head, 23.5, 0, TAU, 40, Color(0.3, 0.2, 0.08, 0.8), 1.5, true)
	if lit > 0.0:
		_ci.draw_arc(head, 33.0, 0, TAU, 48, Color(0.15, 0.09, 0.0, 0.5 * lit), 7.0, true)
		_ci.draw_arc(head, 33.0, 0, TAU, 48, Color(1.0, 0.86, 0.45, lit), 4.0, true)

func _draw_sign(c: Vector2) -> void:
	var foot := c + Vector2(0, 26)
	_shadow(foot, 34, 0.4)
	_ci.draw_line(foot, foot + Vector2(0, -44), Color(0.18, 0.11, 0.05), 6.0)
	_ci.draw_line(foot, foot + Vector2(0, -44), Color(0.42, 0.29, 0.16), 4.0)
	var b := foot + Vector2(-24, -50)
	var board := PackedVector2Array([b, b + Vector2(42, 0), b + Vector2(52, 10), b + Vector2(42, 20), b + Vector2(0, 20)])
	_ci.draw_colored_polygon(board, Color(0.62, 0.46, 0.27))
	_ci.draw_polyline(board + PackedVector2Array([b]), Color(0.25, 0.15, 0.07), 2.0, true)
	for i in range(3):
		_ci.draw_line(b + Vector2(6, 6 + i * 4.5), b + Vector2(32 - i * 6, 6 + i * 4.5), Color(0.25, 0.15, 0.07, 0.8), 1.5)

## Light beams from the mill once its lantern burns, and from the lighthouse
## once the player makes it a permanent beacon. Before that choice, and for
## the flotilla, the lighthouse lamp glows without a beam.
func _draw_beams() -> void:
	var lit := _lanterns()
	for kind in ["mill", "lighthouse"]:
		var pr := _prop_by_kind(kind)
		if pr.is_empty() or lit < int(pr["district"]):
			continue
		if not Game.is_explored(pr["cell"]):
			continue
		var r: Rect2 = pr["rect"]
		var src := _prop_point(pr, 0.4 if kind == "lighthouse" else 0.55, 0.15 if kind == "lighthouse" else 0.5)
		if not _drawn_rect(300.0).has_point(src):
			continue
		if kind == "lighthouse" and not beacon_beam_shown():
			_soft_at(src, Vector2(56, 56) * _flicker(r.position.x), Color(1.0, 0.85, 0.5, 0.55))
			continue
		var base_angle := 0.25 if kind == "mill" else PI * 0.95
		var ang := base_angle + sin(_anim * 0.35) * 0.45
		var dir := Vector2.from_angle(ang)
		var side := Vector2(-dir.y, dir.x)
		var reach := 320.0
		var cols := PackedColorArray([Color(1, 0.88, 0.55, 0.32), Color(1, 0.88, 0.55, 0.0), Color(1, 0.88, 0.55, 0.0)])
		_ci.draw_polygon(PackedVector2Array([src, src + dir * reach + side * 46.0, src + dir * reach - side * 46.0]), cols)
		_soft_at(src, Vector2(70, 70) * _flicker(r.position.x), Color(1.0, 0.85, 0.5, 0.6))

## The flotilla's moth lights: a short arc of gold lights from the
## lighthouse lamp to one homecoming boat, or [] for any other ending. Each
## light is {"at": point in big-map pixels, "k": share of the way to the
## boat}. The lights drift along the arc towards the boat. With reduced
## motion they stand still at even steps.
func flotilla_lights() -> Array:
	if _ending() != "flotilla":
		return []
	var pr := _prop_by_kind("lighthouse")
	if pr.is_empty():
		return []
	var src := _prop_point(pr, 0.4, 0.15) + cam
	var boat: Vector2 = HOMECOMING[FLOTILLA_BOAT] * TILE + Vector2(0, -34)
	# The arc bows out over the water, west of the straight line.
	var bend := (src + boat) / 2.0 + Vector2(-96, 0)
	var out: Array = []
	for i in range(FLOTILLA_LIGHTS):
		var k := (i + 0.5) / FLOTILLA_LIGHTS
		if not _still():
			k = fmod(k + _anim * 0.08, 1.0)
		out.append({"at": src.lerp(bend, k).lerp(bend.lerp(boat, k), k), "k": k})
	return out

func _draw_flotilla() -> void:
	var pr := _prop_by_kind("lighthouse")
	if pr.is_empty() or not Game.is_explored(pr["cell"]):
		return
	var i := 0
	for light in flotilla_lights():
		var at: Vector2 = light["at"] - cam
		var k: float = light["k"]
		# A light fades in as it leaves the lamp and out as it reaches the boat.
		var a := clampf(minf(k, 1.0 - k) * 8.0, 0.0, 1.0) * _flicker(i * 1.9)
		_soft_at(at, Vector2(36, 36), Color(1.0, 0.76, 0.3, 0.8 * a))
		var wing := Color(1.0, 0.86, 0.45, 0.95 * a)
		_ci.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-7, -4), at + Vector2(-5, 3)]), wing)
		_ci.draw_colored_polygon(PackedVector2Array([at, at + Vector2(7, -4), at + Vector2(5, 3)]), wing)
		_ci.draw_circle(at, 2.4, Color(1.0, 0.97, 0.82, a))
		i += 1

# --- Hero, path and ambience ---

func _draw_hero() -> void:
	var c := hero_px - cam
	var foot := c + Vector2(0, 24)
	var bob := 0.0
	if walking and not _still():
		bob = -absf(sin(_time * 13.0)) * 3.0
	var pulse := 0.5 + 0.5 * sin(_anim * 2.5)
	_ellipse(foot, 34, 13, Color(0.95, 0.75, 0.3, 0.16 + 0.08 * pulse))
	_ellipse(foot, 34, 13, Color(0.1, 0.06, 0.0, 0.5), 4.5)
	_ellipse(foot, 34, 13, UI.GOLD, 2.5)
	_shadow(foot, 58, 0.5)
	var tex := MapArt.scenery(String(Game.state["hero"]["class"]))
	if tex:
		_sprite(tex, foot + Vector2(0, bob), 88.0, _facing < 0.0, Color.WHITE, 0.0)
	else:
		var face := MapArt.portrait(Game.state["hero"]["class"])
		_ci.draw_circle(c, 28, UI.GOLD)
		if face:
			_ci.draw_texture_rect(face, Rect2(c - Vector2(25, 25), Vector2(50, 50)), false)
	if Game.flag("moth"):
		var mp := c + Vector2(-34 + sin(_anim * 2.2) * 6, -46 + cos(_anim * 3.1) * 4)
		_soft_at(mp, Vector2(30, 30), Color(0.6, 0.85, 1.0, 0.55))
		_ci.draw_circle(mp, 3, Color(0.85, 0.96, 1.0))

func _update_dust(delta: float, still: bool) -> void:
	for d in _dust:
		d["t"] += delta
	while not _dust.is_empty() and _dust[0]["t"] > 0.6:
		_dust.pop_front()
	if walking and not still:
		_dust_t += delta
		if _dust_t > 0.07:
			_dust_t = 0.0
			_dust.append({"p": hero_px + Vector2(randf_range(-12, 12) - _facing * 14.0, 26), "t": 0.0})

## The path preview draws above the fog, because the hero may walk into it.
## Arrows show the route. Green steps are reachable today, red ones are not.
func _draw_preview(ci: CanvasItem) -> void:
	if preview.is_empty():
		return
	var mp: int = Game.state["hero"]["mp"]
	var path: Array = preview["path"]
	var costs: Array = preview["costs"]
	var prev := _center(Game.hero_pos())
	var outline := Color(0.05, 0.05, 0.03, 0.8)
	for i in range(path.size()):
		var w := _center(path[i])
		var c := w - cam
		var ok: bool = int(costs[i]) <= mp
		var col := UI.GREEN if ok else UI.RED
		var nxt := _center(path[i + 1]) if i + 1 < path.size() else w + (w - prev)
		var dir := (nxt - prev).normalized()
		var side := Vector2(-dir.y, dir.x)
		if i == path.size() - 1:
			ci.draw_set_transform(c + Vector2(0, 10), 0.0, Vector2(1.0, 0.45))
			ci.draw_arc(Vector2.ZERO, 20, 0, TAU, 32, Color(0, 0, 0, 0.5), 10.0, true)
			ci.draw_arc(Vector2.ZERO, 20, 0, TAU, 32, col, 6.0, true)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			ci.draw_line(c + Vector2(-7, 3), c + Vector2(7, 17), Color(0, 0, 0, 0.6), 6.0)
			ci.draw_line(c + Vector2(7, 3), c + Vector2(-7, 17), Color(0, 0, 0, 0.6), 6.0)
			ci.draw_line(c + Vector2(-7, 3), c + Vector2(7, 17), col, 3.5)
			ci.draw_line(c + Vector2(7, 3), c + Vector2(-7, 17), col, 3.5)
		else:
			var arrow := PackedVector2Array([c + dir * 14, c - dir * 9 + side * 12, c - dir * 3, c - dir * 9 - side * 12])
			ci.draw_colored_polygon(arrow, col)
			ci.draw_polyline(arrow + PackedVector2Array([arrow[0]]), outline, 2.0, true)
		prev = w
	if preview_goal.x >= 0:
		var gc := _o(preview_goal) + Vector2(TILE, TILE) / 2.0
		ci.draw_arc(gc, 31, 0, TAU, 40, Color(0, 0, 0, 0.35), 4.0, true)
		ci.draw_arc(gc, 31, 0, TAU, 40, Color(1, 1, 1, 0.7), 2.0, true)

func _draw_dust() -> void:
	for d in _dust:
		var k: float = d["t"] / 0.6
		_ci.draw_circle(d["p"] - cam + Vector2(0, -k * 8.0), 4.0 + k * 9.0, Color(0.78, 0.7, 0.52, 0.32 * (1.0 - k)))

func _draw_ambient(v: Rect2i) -> void:
	var lit := _lanterns()
	# Chimney smoke from lit houses: at most 10 in view. Houses in the margin
	# round the view smoke too, so their smoke is there when a drag shows them.
	var smokes := 0
	var view := Rect2(cam - Vector2(40, 40), size + Vector2(80, 80))
	for pr in MapPaint.buildings():
		if pr["kind"] != "house" or lit < int(pr["district"]):
			continue
		var r: Rect2 = pr["rect"]
		if not _in_view(r) or not Game.is_explored(pr["cell"]):
			continue
		if view.intersects(r):
			if smokes >= 10:
				continue
			smokes += 1
		var top := _prop_point(pr, 0.36 if pr["key"] == "cottage" else 0.34, 0.08)
		for i in range(4):
			var t := fmod(_anim * 0.28 + i * 0.25 + r.position.x * 0.01, 1.0)
			var sp := top + Vector2(sin(t * 4.0 + i) * 4.0 + t * 10.0, -t * 38.0)
			_ci.draw_circle(sp, 3.0 + t * 7.0, Color(0.85, 0.85, 0.88, 0.32 * (1.0 - t)))
	# Fireflies round lit lanterns, butterflies over flower meadows.
	for o in Game.visible_objects():
		if o["type"] != "lantern" or lit < int(o["lantern"]):
			continue
		var p: Vector2i = o["pos"]
		if not v.has_point(p) or not Game.is_explored(p):
			continue
		var c := _o(p) + Vector2(TILE / 2.0, TILE / 2.0 - 10)
		for i in range(6):
			var a := _anim * (0.5 + i * 0.13) + i * 1.7
			var fp := c + Vector2(cos(a) * (28 + i * 5), sin(a * 1.3) * 18 - 6)
			var tw := 0.5 + 0.5 * sin(_anim * 5.0 + i * 2.3)
			_soft_at(fp, Vector2(10, 10), Color(1.0, 0.9, 0.5, 0.6 * tw))
			_ci.draw_circle(fp, 1.2, Color(1.0, 0.95, 0.7, tw))
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			if World.tile(Vector2i(x, y)) != ":" or _hash(x, y, 60) > 0.55 or not Game.is_explored(Vector2i(x, y)):
				continue
			var base := _o(Vector2i(x, y)) + Vector2(36, 30)
			var a2 := _anim * (0.35 + _hash(x, y, 61) * 0.3) + x
			var bp := base + Vector2(cos(a2) * 22.0, sin(a2 * 1.7) * 12.0 - 8.0)
			var flap := absf(sin(_anim * 14.0 + x)) * 4.0 + 1.0
			var bc: Color = [Color(1, 0.98, 0.9), Color(1, 0.82, 0.3), Color(0.95, 0.55, 0.3)][int(_hash(x, y, 62) * 3.0)]
			_ci.draw_colored_polygon(PackedVector2Array([bp, bp + Vector2(-flap, -3), bp + Vector2(-flap, 2)]), bc)
			_ci.draw_colored_polygon(PackedVector2Array([bp, bp + Vector2(flap, -3), bp + Vector2(flap, 2)]), bc)

## True if the map marks the objective, or points at it from the edge of
## the view. The homecoming has no goal left, so it shows neither.
func objective_shown() -> bool:
	return size.x >= 200 and size.y >= 200 and not homecoming_shown()

## The objective glows through the fog: it shows where, not what guards it.
func _draw_objective() -> void:
	if not objective_shown():
		return
	var ob := Game.objective()
	var p: Vector2i = ob["pos"]
	var c := _o(p) + Vector2(TILE, TILE) / 2.0
	var pulse := 0.5 + 0.5 * sin(_anim * 2.5)
	# The inset keeps the edge arrow clear of the objective and info bars.
	var rect := Rect2(Vector2(34, 84), size - Vector2(68, 168))
	var ci := _top
	if rect.has_point(c):
		var foot := c + Vector2(0, 22)
		ci.draw_texture_rect(MapPaint.soft(), Rect2(c.x - 22, c.y - 150, 44, 190), false, Color(1.0, 0.85, 0.45, 0.22 + 0.12 * pulse))
		ci.draw_texture_rect(MapPaint.soft(), Rect2(c.x - 8, c.y - 120, 16, 150), false, Color(1.0, 0.95, 0.75, 0.3))
		ci.draw_set_transform(foot, 0.0, Vector2(1.0, 0.4))
		ci.draw_arc(Vector2.ZERO, 34 + pulse * 6, 0, TAU, 40, Color(0.1, 0.06, 0.0, 0.4), 9.0, true)
		ci.draw_arc(Vector2.ZERO, 34 + pulse * 6, 0, TAU, 40, Color(1, 0.82, 0.4, 0.55 + 0.4 * pulse), 5.0, true)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var m := c + Vector2(0, -62 - pulse * 5)
		var gem := PackedVector2Array([m + Vector2(0, -12), m + Vector2(9, 0), m + Vector2(0, 14), m + Vector2(-9, 0)])
		ci.draw_colored_polygon(gem, UI.GOLD)
		ci.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -12), m + Vector2(9, 0), m + Vector2(0, 0)]), Color(1, 0.93, 0.7))
		ci.draw_polyline(gem + PackedVector2Array([gem[0]]), Color(0.25, 0.15, 0.02), 2.0, true)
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
		var arrow := PackedVector2Array([at + dir * 20, at - dir * 10 + side * 14, at - dir * 4, at - dir * 10 - side * 14])
		ci.draw_texture_rect(MapPaint.soft(), Rect2(at - Vector2(30, 30), Vector2(60, 60)), false, Color(1.0, 0.8, 0.4, 0.3 + 0.2 * pulse))
		ci.draw_colored_polygon(arrow, Color(1, 0.82, 0.4, 0.8 + 0.2 * pulse))
		ci.draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color(0.2, 0.12, 0.02, 0.9), 2.0, true)

# --- Lantern moment ------------------------------------------------------

## While a lantern moment plays, the map draws this many lanterns lit in place
## of the saved count. -1 draws the saved count.
var moment_lit := -1
var _moment_cell := Vector2i(-1, -1)
var _moment_bloom := 0.0
var _moment_flash := 0.0

## Starts a lantern moment: the lantern at `cell` and its district show dark,
## with `lit_before` lanterns lit, as before its battle.
func begin_lantern_moment(cell: Vector2i, lit_before: int) -> void:
	moment_lit = maxi(0, lit_before)
	_moment_cell = cell
	_moment_bloom = 0.0
	_moment_flash = 0.0
	_dirty = true

## `bloom` grows the new flame from 0 to 1. `lit` shows the saved count of
## lanterns, so the district lights up. `flash` is a wash of warm light, from
## 1 just after the district lights to 0.
func set_lantern_moment(bloom: float, lit: bool, flash: float) -> void:
	if _moment_cell.x < 0:
		return
	_moment_bloom = clampf(bloom, 0.0, 1.0)
	_moment_flash = clampf(flash, 0.0, 1.0)
	moment_lit = -1 if lit else moment_lit
	_dirty = true

## Ends the moment. The map draws the saved state again.
func end_lantern_moment() -> void:
	moment_lit = -1
	_moment_cell = Vector2i(-1, -1)
	_moment_bloom = 0.0
	_moment_flash = 0.0
	_dirty = true

func lantern_moment_playing() -> bool:
	return _moment_cell.x >= 0

## The camera position that puts `cell` in the middle of the view.
func cam_for(cell: Vector2i) -> Vector2:
	return _clamp_cam(_center(cell) - size / 2.0)

## The growing flame and the wash of light, drawn above the fog with the path.
## The flame sits where `_draw_lantern` puts the lantern's head.
func _draw_lantern_moment() -> void:
	if _moment_cell.x < 0:
		return
	var tex := MapArt.scenery("lantern")
	if tex == null:
		return
	var c := _o(_moment_cell) + Vector2(TILE, TILE) / 2.0
	var foot := c + Vector2(-6, 26)
	var h := 80.0
	var w := h * tex.get_size().x / tex.get_size().y
	var head := Vector2(foot.x - w / 2.0, foot.y - h) + Vector2(w * 0.69, h * 0.44)
	var soft := MapPaint.soft()
	var b := _moment_bloom
	if b > 0.0 and _moment_flash <= 0.0 and moment_lit >= 0:
		var grow := ease(b, 0.5)
		var glow := lerpf(40.0, 320.0, grow)
		_top.draw_texture_rect(soft, Rect2(head - Vector2(glow, glow) / 2.0, Vector2(glow, glow)), false, Color(1.0, 0.76, 0.36, 0.3 + 0.5 * grow))
		var core := lerpf(16.0, 70.0, grow)
		_top.draw_texture_rect(soft, Rect2(head - Vector2(core, core) / 2.0, Vector2(core, core)), false, Color(1.0, 0.97, 0.8, 0.9))
		var fh := lerpf(5.0, 24.0, grow)
		var fw := fh * 0.45
		_top.draw_colored_polygon(PackedVector2Array([head + Vector2(0, -fh), head + Vector2(fw, fh * 0.15),
			head + Vector2(0, fh * 0.4), head + Vector2(-fw, fh * 0.15)]), Color(1.0, 0.82, 0.38, 0.95))
		_top.draw_circle(head + Vector2(0, fh * 0.05), fw * 0.5, Color(1, 0.98, 0.85))
	var f := _moment_flash
	if f > 0.0:
		# A ring of light spreads over the district while the wash fades.
		var r := lerpf(60.0, 420.0, 1.0 - f)
		_top.draw_texture_rect(soft, Rect2(head - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 0.8, 0.45, 0.55 * f))
		_top.draw_arc(head, r * 0.8, 0.0, TAU, 64, Color(1.0, 0.9, 0.6, 0.6 * f), 4.0, true)
		_top.draw_texture_rect(soft, Rect2(head - Vector2(60, 60), Vector2(120, 120)), false, Color(1.0, 0.97, 0.8, 0.9 * f))
