extends "res://tests/test_case.gd"
## The adventure map view and its baked layer. These tests run headless, so
## they check layout, input and state, not pixels. `map_shots.gd` takes the
## screenshots.

const MapView := preload("res://ui/map_view.gd")
const MapPaint := preload("res://ui/map/paint.gd")

func _view() -> Control:
	game.new_game("guardian", 77)
	var mv: Control = MapView.new()
	mv.size = Vector2(1300, 720)
	# The runner works before the scene tree starts, so _ready() is called here.
	mv._ready()
	mv.center_on(mv.hero_px, true)
	return mv

func _done(mv: Control) -> void:
	mv.free()

## The painted road runs only over land. The bridge, the causeway and the
## breakwater are drawn separately, so a road point over water would show a
## road on the river.
func test_roads_stay_on_land() -> void:
	var runs := MapPaint.roads()
	check(runs.size() >= 4, "the map has several road runs (got %d)" % runs.size())
	for run in runs:
		for q in run:
			var cell := Vector2i((q / MapPaint.TILE).floor())
			check(not MapPaint.is_water(cell), "road point %s is on land" % q)

## Road tiles become painted road, the fog road counts once the moth opens it,
## and the breakwater tiles count as water with a pier on top.
func test_tile_classes() -> void:
	check(MapPaint.is_road(Vector2i(10, 14)) and MapPaint.is_road(Vector2i(10, 15)), "the fog road column is road")
	check(not MapPaint.is_road(Vector2i(9, 14)), "fog beside the road is not road")
	check(MapPaint.is_road(Vector2i(22, 10)), "the grass tile before the causeway joins the road")
	for x in [33, 34, 35]:
		check(MapPaint.is_pier(Vector2i(x, 6)), "(%d, 6) is breakwater" % x)
	check(not MapPaint.is_pier(Vector2i(32, 6)), "the beach end of the harbour road is not breakwater")
	check(MapPaint.is_water(Vector2i(14, 10)), "the bridge crosses water")

## Every cliff tile sits under a painted peak, so no blocked tile looks like
## open ground.
func test_every_cliff_tile_has_a_peak() -> void:
	var peaks: Array = []
	for pr in MapPaint.props():
		if pr["kind"] == "cliff":
			peaks.append(pr["rect"])
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			if World.tile(Vector2i(x, y)) != "^":
				continue
			var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * MapPaint.TILE
			var hit := false
			for r in peaks:
				if (r as Rect2).has_point(c):
					hit = true
					break
			check(hit, "cliff (%d, %d) is under a peak" % [x, y])

## Each house tile has one house sprite, and the castle, the mill and the
## lighthouse each appear once, so the four landmarks can light up.
func test_buildings() -> void:
	var houses := 0
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			if World.tile(Vector2i(x, y)) == "h":
				houses += 1
	var kinds := {}
	for pr in MapPaint.buildings():
		kinds[pr["kind"]] = int(kinds.get(pr["kind"], 0)) + 1
		check(int(pr["district"]) >= 1 and int(pr["district"]) <= 3, "%s has a lantern district" % pr["key"])
	eq(int(kinds.get("house", 0)), houses, "house sprites")
	for k in ["town", "mill", "lighthouse"]:
		eq(int(kinds.get(k, 0)), 1, "%s sprites" % k)

## The layout comes from tile hashes, so it is the same on every launch.
func test_layout_is_stable() -> void:
	var a: Array = MapPaint.props().map(func(p): return p["rect"])
	MapPaint._props = []
	MapPaint._buildings = []
	var b: Array = MapPaint.props().map(func(p): return p["rect"])
	eq(a, b, "prop rects after a second layout")

## The first tap previews a path and the second tap on the same tile walks
## it. The view keeps the TILE size and camera maths the playtest relies on.
func test_tap_previews_then_walks() -> void:
	var mv := _view()
	var walks: Array = []
	mv.walk_requested.connect(func(path, costs, target): walks.append(path))
	var goal := Vector2i(7, 10)
	var screen: Vector2 = (Vector2(goal) + Vector2(0.5, 0.5)) * mv.TILE - mv.cam
	mv._tap(screen)
	eq(mv.preview_goal, goal, "the first tap previews the tile")
	eq(walks.size(), 0, "the first tap does not walk")
	mv._tap(screen)
	eq(walks.size(), 1, "the second tap walks")
	if walks.size() == 1:
		eq(walks[0], game.find_path(game.hero_pos(), goal)["path"], "the walked path")
	_done(mv)

## The fog mask holds exactly the explored tiles, and it follows a reveal.
func test_fog_mask_matches_explored() -> void:
	var mv := _view()
	game._reveal_around(Vector2i(20, 10))
	mv._sync_layers()
	var bad := 0
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			var lit: bool = mv._fog_img.get_pixel(x + mv.FOG_PAD, y + mv.FOG_PAD).r > 0.5
			if lit != game.is_explored(Vector2i(x, y)):
				bad += 1
	eq(bad, 0, "fog mask tiles that differ from the explored tiles")
	_done(mv)

## A guard under the fog is never drawn, and it is drawn once explored.
func test_unknown_guards_stay_hidden() -> void:
	var mv := _view()
	var all := Rect2i(0, 0, World.WIDTH, World.HEIGHT)
	var ids: Array = mv._objects_to_draw(all).map(func(o): return o["id"])
	check(not "bridge_sentries" in ids, "the bridge sentries are hidden on day one")
	game._reveal_around(Vector2i(16, 10))
	ids = mv._objects_to_draw(all).map(func(o): return o["id"])
	check("bridge_sentries" in ids, "the bridge sentries show once explored")
	_done(mv)

## With reduced motion on, the animation clock stops, so water, stars, smoke
## and beams hold still.
func test_reduced_motion_stops_animation() -> void:
	var sound: Node = Engine.get_main_loop().root.get_node_or_null("Sound")
	if sound == null:
		return
	var mv := _view()
	var before: bool = sound.reduced_motion
	sound.reduced_motion = true
	var t: float = mv._anim
	mv._process(0.5)
	eq(mv._anim, t, "animation clock with reduced motion")
	sound.reduced_motion = false
	mv._process(0.5)
	check(mv._anim > t, "animation clock runs without reduced motion")
	sound.reduced_motion = before
	_done(mv)

# --- No reach outline -----------------------------------------------------------

## Puts the hero on `hero` in a new game, after `setup`, with no story waiting.
func _story(g: Node, cls: String, hero: Vector2i, setup: Callable) -> void:
	g.new_game(cls, 77)
	g.state["pending_story"] = ""
	setup.call(g)
	g.state["hero"]["pos"] = [hero.x, hero.y]
	g._reveal_around(hero)

## The map draws no outline of the day's reach and no red patch under a
## guard's zone. With no route chosen, only the land, the objects, the fog and
## the hero draw. The outline's search, its colours and its switch are gone.
func test_the_map_draws_no_reach_outline() -> void:
	check(not ResourceLoader.exists("res://ui/reach.gd"), "the reach search is gone")
	_story(game, "guardian", Vector2i(13, 10), func(g):
		g.set_flag("moth")
		g.state["lanterns"] = 1
		g.state["companion"] = "bram"
		g._reveal_around(Vector2i(16, 10)))
	var mv: Control = MapView.new()
	mv.size = Vector2(1300, 720)
	mv._ready()
	var consts: Dictionary = mv.get_script().get_script_constant_map()
	for c in consts:
		check(not String(c).begins_with("REACH") and not String(c).begins_with("ZONE"), "the map has no %s colour" % c)
	for m in ["reach_shown", "reach_cells", "refresh_reach", "set_reach_wanted", "_draw_reach"]:
		check(not mv.has_method(m), "the map has no %s()" % m)
	for v in ["reach_wanted", "reach_runs", "_reach_dashes"]:
		check(not v in mv, "the map has no %s" % v)
	# The reach dots were the map's only call to draw_multiline().
	var src := FileAccess.get_file_as_string("res://ui/map_view.gd")
	check(not src.contains("draw_multiline"), "the map draws no dotted line")
	# A guard in view and no route chosen: nothing covers the map.
	mv._process(0.016)
	check(mv.preview.is_empty() and mv.preview_goal == Vector2i(-1, -1), "no route is shown")
	_done(mv)

## A hero who stands in a guard's zone, after Not yet, walks inside that zone
## without a fight.
func test_a_hero_inside_a_zone_walks_inside_it_without_a_fight() -> void:
	_story(game, "guardian", Vector2i(8, 3), func(g): g.state["hero"]["mp"] = 20)
	check(not game.guard_near(Vector2i(8, 3)).is_empty(), "the hero stands in the glade wisps' zone")
	var found: Dictionary = game.find_path(Vector2i(8, 3), Vector2i(10, 3), true)
	eq(found["path"], [Vector2i(9, 3), Vector2i(10, 3)], "the way stays inside the zone")
	var prev := Vector2i(8, 3)
	for p in found["path"]:
		eq(game.step_to(p, game.step_cost(prev, p)), "moved", "the step to %s starts no fight" % p)
		prev = p
	eq(game.hero_pos(), Vector2i(10, 3), "the hero arrives")

## The green steps of a route are the steps the hero walks today. For every
## explored open tile in several states, the hero walks the route that a tap
## previews, step by step with `Game.step_to()`, as far as the green steps go.
## A route that enters no seen guard's zone never stops on a green step. Only
## a guard under the fog can stop it, because the preview cannot show it.
func test_green_steps_of_a_route_walk_today() -> void:
	var states := {
		"day one, full moves": ["guardian", World.START, func(g): pass],
		"day one, 9 moves": ["spellcaster", World.START, func(g): g.state["hero"]["mp"] = 9],
		"beside the glade wisps": ["guardian", Vector2i(7, 5), func(g): g._reveal_around(Vector2i(9, 2))],
		"inside the glade wisps' zone": ["guardian", Vector2i(8, 3), func(g): g.state["hero"]["mp"] = 20],
		"Bram at the mended bridge, sentries in view": ["guardian", Vector2i(13, 10), func(g):
			g.set_flag("moth")
			g.state["lanterns"] = 1
			g.state["companion"] = "bram"
			g.set_flag("bridge_mended")
			g._reveal_around(Vector2i(16, 10))],
	}
	var walks := 0
	var short := 0
	for name in states:
		var s: Array = states[name]
		_story(game, s[0], s[1], s[2])
		var hero: Vector2i = game.hero_pos()
		var mp := int(game.state["hero"]["mp"])
		var seen: Array = game.visible_objects().filter(func(o): return game.guard_seen(o)).map(func(o): return o["id"])
		var saved: Dictionary = game.state.duplicate(true)
		var stops: Array = []
		for y in range(World.HEIGHT):
			for x in range(World.WIDTH):
				var t := Vector2i(x, y)
				if t == hero or not game.is_explored(t) or not game.passable(t):
					continue
				var found: Dictionary = game.find_path(hero, t, true)
				var path: Array = found["path"]
				var green: Array = []
				for i in range(path.size()):
					if int(found["costs"][i]) <= mp:
						green.append(path[i])
				if green.is_empty() or not game.guards_on_path(hero, green, true).is_empty():
					continue
				walks += 1
				if green.size() < path.size():
					short += 1
				var prev := hero
				for p in green:
					var r: String = game.step_to(p, game.step_cost(prev, p))
					if r == "guard" and not game.guard_near(p).get("id", "") in seen:
						break
					if r != "moved" and stops.size() < 6:
						stops.append("%s: %s at %s" % [t, r, p])
					if r != "moved":
						break
					prev = p
				game.state = saved.duplicate(true)
				game._state_replaced()
		eq(stops, [], "%s: green steps where the walk stops" % name)
	check(walks > 100, "many routes are walked (%d)" % walks)
	check(short > 0, "some routes need another day, so red steps are left out (%d)" % short)

## A tap during the short pause after the change of day gives no order.
func test_taps_wait_for_the_pause_to_end() -> void:
	var mv := _view()
	var goal := Vector2i(7, 10)
	var screen: Vector2 = (Vector2(goal) + Vector2(0.5, 0.5)) * mv.TILE - mv.cam
	mv.taps_ignored_until = Time.get_ticks_msec() + 10000
	mv._tap(screen)
	eq(mv.preview_goal, Vector2i(-1, -1), "a tap in the pause shows no way")
	mv.taps_ignored_until = 0
	mv._tap(screen)
	eq(mv.preview_goal, goal, "a tap after the pause shows the way")
	_done(mv)
