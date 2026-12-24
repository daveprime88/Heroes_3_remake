extends "res://tests/test_case.gd"
## The adventure map view and its baked layer. These tests run headless, so
## they check layout, input and state, not pixels. `map_shots.gd` takes the
## screenshots.

const MapView := preload("res://ui/map_view.gd")
const MapPaint := preload("res://ui/map/paint.gd")
const MapArt := preload("res://ui/map/sprites.gd")
const EndingRecap := preload("res://ui/ending_recap.gd")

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

## A tap on the top of a tall object's picture, just above its tile, uses
## the object as a tap on its tile does: a candle's flame, a lantern's post,
## a scholar's book, a site's pennant, the glow round the standing stones and
## a relic. A tap higher up is for the tile above. Where the tile above has an
## object of its own, as the foundry camp stands over the foundry, the tap is
## for that object.
func test_a_tap_on_a_tall_object_reaches_it() -> void:
	# How far above its tile each picture reaches: the flame's glow, the
	# lantern's post, the book, the pennant, the glow and a fingertip.
	var tops := {"candle_quill": 6.0, "lantern_market": 18.0, "scholar_road": 12.0, "quarry": 10.0, "shrine_star": 5.0, "relic_cloak": 4.0}
	for id in tops:
		var mv := _view()
		var o := World.object_by_id(id)
		var p: Vector2i = o["pos"]
		var hero := p + Vector2i(-1, 1)
		game.state["hero"]["pos"] = [hero.x, hero.y]
		game._reveal_around(p)
		check(game.object_at(p) == o, "%s stands on its tile" % id)
		check(game.object_at(p + Vector2i(0, -1)).is_empty(), "%s: the tile above is empty" % id)
		mv.center_on(mv._center(p), true)
		var used: Array = []
		mv.object_tapped.connect(func(t): used.append(t["id"]))
		var top: Vector2 = Vector2(p.x + 0.5, p.y) * mv.TILE - mv.cam
		# Inside the tile, then above it up to the top of the picture.
		for up in [-30.0, -2.0, 2.0, float(tops[id])]:
			used.clear()
			mv.clear_preview()
			mv._tap(top + Vector2(0, -up))
			eq(used, [id], "%s: a tap %d px above its tile's top uses it" % [id, up])
		used.clear()
		mv._tap(top + Vector2(0, -40.0))
		eq(used, [], "%s: a tap 40 px above its tile is for the tile above" % id)
		_done(mv)
	# The foundry's picture reaches into the tile of its camp, and a tap
	# there is for the camp.
	var mv := _view()
	var site := World.object_by_id("foundry")
	var camp := World.object_by_id("foundry_camp")
	eq(camp["pos"], site["pos"] + Vector2i(0, -1), "the camp stands over the foundry")
	game.state["hero"]["pos"] = [site["pos"].x - 1, site["pos"].y]
	game._reveal_around(site["pos"])
	check(game.object_at(camp["pos"]) == camp, "the camp is on the map")
	mv.center_on(mv._center(site["pos"]), true)
	var hit: Array = []
	mv.object_tapped.connect(func(t): hit.append(t["id"]))
	var edge: Vector2 = Vector2(site["pos"].x + 0.5, site["pos"].y) * mv.TILE - mv.cam
	mv._tap(edge + Vector2(0, -6))
	eq(hit, ["foundry_camp"], "a tap on the camp's own tile is for the camp")
	hit.clear()
	mv._tap(edge + Vector2(0, 6))
	eq(hit, ["foundry"], "a tap on the foundry's tile is for the foundry")
	_done(mv)
	# The hero's own tile keeps its tap.
	mv = _view()
	var candle: Vector2i = World.object_by_id("candle_quill")["pos"]
	game.state["hero"]["pos"] = [candle.x, candle.y - 1]
	game._reveal_around(candle)
	mv.center_on(mv._center(candle), true)
	var heroes := [0]
	hit.clear()
	mv.hero_tapped.connect(func(): heroes[0] += 1)
	mv.object_tapped.connect(func(t): hit.append(t["id"]))
	mv._tap(Vector2(candle.x + 0.5, candle.y) * mv.TILE - mv.cam + Vector2(0, -6))
	eq(heroes[0], 1, "a tap on the hero's tile over the candle is for the hero")
	eq(hit, [], "and not for the candle")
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

## After a dialogue the map guards the spots where the player tapped it. The
## guard ends 3 seconds after the last tap on a guarded spot, so a target
## under such a spot takes taps again, and at once when a drag of the map
## starts.
func test_the_tap_guard_ends_after_three_seconds_or_a_drag() -> void:
	var mv := _view()
	var goal := Vector2i(7, 10)
	var screen: Vector2 = (Vector2(goal) + Vector2(0.5, 0.5)) * mv.TILE - mv.cam
	eq(mv.TAP_GUARD_MS, 3000, "the guard lasts 3 seconds")
	mv.guard_taps_at([mv.get_global_transform() * screen])
	check(absi(mv._guard_until - (Time.get_ticks_msec() + 3000)) <= 100, "the guard starts when the dialogue ends")
	mv._tap(screen)
	eq(mv.preview_goal, Vector2i(-1, -1), "a tap on the guarded spot shows no way")
	# A press on the guarded spot keeps the guard for 3 seconds more.
	mv._guard_until = Time.get_ticks_msec() + 100
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = mv.get_global_transform() * screen
	mv._input(press)
	check(mv._guard_until >= Time.get_ticks_msec() + 2900, "a press on the guarded spot keeps the guard 3 seconds more")
	check(not mv.guarded_spots.is_empty(), "and keeps the spot")
	# 3 seconds after the last tap on the spot, the guard has run out.
	mv._guard_until = Time.get_ticks_msec() - 1
	mv._tap(screen)
	eq(mv.preview_goal, goal, "once the guard runs out, a tap on the spot shows the way")
	check(mv.guarded_spots.is_empty(), "the guard has ended")
	_done(mv)
	# A drag that starts on the guarded spot ends the guard at once.
	mv = _view()
	screen = (Vector2(goal) + Vector2(0.5, 0.5)) * mv.TILE - mv.cam
	mv.guard_taps_at([mv.get_global_transform() * screen])
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = screen
	mv._gui_input(down)
	var move := InputEventMouseMotion.new()
	move.position = screen + Vector2(mv.DRAG_START + 10.0, 0)
	mv._gui_input(move)
	check(mv.guarded_spots.is_empty(), "a drag of the map ends the guard")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = move.position
	mv._gui_input(up)
	screen = (Vector2(goal) + Vector2(0.5, 0.5)) * mv.TILE - mv.cam
	mv._tap(screen)
	eq(mv.preview_goal, goal, "after the drag a tap on the old spot shows the way at once")
	_done(mv)

# --- What the player's choices show on the map ----------------------------------

## Each family's candle stands beside one house. Once Hester lights that
## family's hearth, one window of the house glows warm, its doorstep has a
## pool of firelight and its chimney smokes, all inside the house picture.
## Unpaid homes and old saves without "homes" show none.
func test_paid_hearths_show_a_warm_window() -> void:
	var mv := _view()
	eq(mv.HEARTH_HOUSES.keys().size(), World.FAMILIES.size(), "one house for each family")
	for id in World.FAMILIES:
		check(mv.HEARTH_HOUSES.has(id), "%s has a house" % id)
		var cell: Vector2i = mv.HEARTH_HOUSES.get(id, Vector2i(-1, -1))
		var candle: Vector2i = World.object_by_id(id)["pos"]
		eq(World.tile(cell), "h", "the %s house is a house tile" % id)
		check(absi(cell.x - candle.x) <= 1 and absi(cell.y - candle.y) <= 1, "the %s house is next to its candle" % id)
		check(not mv._house_at(cell).is_empty(), "the %s house has a picture" % id)
	eq(mv.warm_windows(), [], "no window glows before a hearth is paid")
	game.state["homes"] = {"candle_pell": true, "candle_morrow": true}
	var lit: Array = mv.warm_windows()
	eq(lit.map(func(w): return w["id"]), ["candle_pell", "candle_morrow"], "a window for each paid hearth")
	for w in lit:
		var rect: Rect2 = mv._house_at(mv.HEARTH_HOUSES[w["id"]])["rect"]
		check(rect.has_point(w["at"]), "the %s window is inside its house picture" % w["id"])
		check(rect.has_point(w["door"]), "the %s doorstep is inside its house picture" % w["id"])
		check(rect.has_point(w["chimney"]), "the %s chimney is inside its house picture" % w["id"])
		check(w["door"].y > w["at"].y and w["chimney"].y < w["at"].y, "the %s doorstep is below the window and the chimney above it" % w["id"])
		eq(w["district"], 3, "the %s house is in the harbour district" % w["id"])
	mv.cam += Vector2(300, 100)
	eq(mv.warm_windows().map(func(w): return w["at"]), lit.map(func(w): return w["at"]), "a window stays on its house when the view moves")
	game.state.erase("homes")
	eq(mv.warm_windows(), [], "a save without homes shows no window")
	game.state["homes"] = []
	eq(mv.warm_windows(), [], "a damaged homes value shows no window")
	_done(mv)

## Before the last choice the lighthouse has no beam and the families' boats
## are not home. The beacon sweeps its beam. The flotilla draws an arc of
## gold moth lights from the lighthouse lamp to a homecoming boat instead.
func test_the_harbour_shows_the_chosen_ending() -> void:
	var mv := _view()
	game.state["lanterns"] = 3
	game.state["ending"] = ""
	check(not mv.beacon_beam_shown(), "no beam before the choice")
	check(not mv.homecoming_shown(), "the boats are not home before the choice")
	eq(mv.flotilla_lights(), [], "no moth lights before the choice")
	game.state["ending"] = "beacon"
	check(mv.beacon_beam_shown(), "the beacon sweeps its beam")
	check(mv.homecoming_shown(), "the boats are home after the beacon")
	eq(mv.flotilla_lights(), [], "the beacon has no moth lights")
	game.state["ending"] = "flotilla"
	check(not mv.beacon_beam_shown(), "the flotilla has no beam")
	check(mv.homecoming_shown(), "the boats are home after the flotilla")
	var lights: Array = mv.flotilla_lights()
	eq(lights.size(), mv.FLOTILLA_LIGHTS, "the flotilla's moth lights")
	var lamp: Vector2 = mv._prop_point(MapPaint.building("lighthouse"), 0.4, 0.15) + mv.cam
	var boat: Vector2 = mv.HOMECOMING[mv.FLOTILLA_BOAT] * mv.TILE
	for l in lights:
		var at: Vector2 = l["at"]
		check(at.distance_to(lamp) < lamp.distance_to(boat) + 40.0 and at.distance_to(boat) < lamp.distance_to(boat) + 40.0,
			"a moth light %s is on the short way from the lamp to the boat" % at)
	_done(mv)

## A player who walks the shortest way to the breakwater never sees the sea
## north of the lighthouse. Once she chooses an ending, that sea shows, so the
## returning boats and both ends of the flotilla's arc are in view. Nothing
## else in the fog shows, and the map stops pointing at a goal.
func test_the_homecoming_shows_its_sea_on_the_shortest_route() -> void:
	var mv := _view()
	game.state["lanterns"] = 3
	game.state["ending"] = ""
	game.state["hero"]["pos"] = [34, 6]
	game._reveal_around(Vector2i(34, 6))
	var boat_cell := Vector2i((mv.HOMECOMING[mv.FLOTILLA_BOAT] as Vector2).floor())
	check(not game.is_explored(boat_cell), "the save never explored the boat's water at %s" % boat_cell)
	check(not mv.seen(boat_cell), "the boat's water is dark before the choice")
	check(mv.objective_shown(), "the map points at the goal before the choice")
	game.state["ending"] = "flotilla"
	mv._sync_layers()
	check(mv.seen(boat_cell), "the boat's water shows after the choice")
	check(mv._fog_img.get_pixel(boat_cell.x + mv.FOG_PAD, boat_cell.y + mv.FOG_PAD).r > 0.5, "the fog clears over the boat")
	var lamp_cell := Vector2i((mv._prop_point(MapPaint.building("lighthouse"), 0.4, 0.15) + mv.cam) / mv.TILE)
	check(mv.seen(lamp_cell), "the lamp end of the arc shows at %s" % lamp_cell)
	for l in mv.flotilla_lights():
		var cell := Vector2i(((l["at"] as Vector2) / mv.TILE).floor())
		check(mv.seen(cell), "a moth light at %s is out of the fog" % cell)
	for spot in mv.HOMECOMING.slice(0, 1) + [mv.HOMECOMING[mv.FLOTILLA_BOAT]]:
		check(mv.seen(Vector2i((spot as Vector2).floor())), "a homecoming boat at %s shows" % spot)
	# Only the sea clears. The land north of the harbour stays in the fog.
	for cell in [Vector2i(28, 1), Vector2i(31, 2), Vector2i(35, 20)]:
		check(not mv.seen(cell), "%s stays in the fog" % cell)
	check(not mv.objective_shown(), "the homecoming shows no goal marker or arrow")
	game.state["ending"] = "beacon"
	mv._sync_layers()
	check(mv.seen(boat_cell), "the beacon's homecoming shows the same sea")
	_done(mv)

## The market stalls are painted. They stand closed while the market lantern
## is dark and open once it burns, three designs over four stalls, all one
## width. The lantern moment opens them when it lights the district.
func test_the_market_stalls_are_painted_and_open_with_the_lantern() -> void:
	var mv := _view()
	game.set_flag("moth")
	game.state["lanterns"] = 0
	game._reveal_around(Vector2i(10, 19))
	var stalls: Array = mv.market_stalls()
	eq(stalls.size(), mv.STALLS.size(), "every stall shows once explored")
	for i in stalls.size():
		eq(stalls[i]["tex"], MapArt.stall(i, false), "stall %d is painted and closed" % i)
	var designs := {}
	for i in stalls.size():
		designs[(stalls[i]["tex"] as AtlasTexture).region] = true
	eq(designs.size(), 3, "three closed designs")
	game.state["lanterns"] = 1
	for i in mv.market_stalls().size():
		eq(mv.market_stalls()[i]["tex"], MapArt.stall(i, true), "stall %d opens with the lantern" % i)
	mv.begin_lantern_moment(Vector2i(10, 19), 0)
	check(mv.market_stalls().all(func(st): return st["tex"] in [MapArt.stall(0, false), MapArt.stall(1, false), MapArt.stall(2, false)]), "the moment shows the stalls closed")
	mv.set_lantern_moment(1.0, true, 1.0)
	check(mv.market_stalls().all(func(st): return st["tex"] in [MapArt.stall(0, true), MapArt.stall(1, true), MapArt.stall(2, true)]), "the moment opens the stalls as the district lights")
	mv.end_lantern_moment()
	for open in [false, true]:
		var a: Vector2 = MapArt.stall(0, open).get_size()
		var b: Vector2 = MapArt.stall(2, open).get_size()
		check(absf(a.x - b.x) <= 1.0, "the designs share a footprint when open is %s" % open)
		check(absf(mv.STALL_W * a.y / a.x - mv.STALL_W) < 6.0, "a stall is about as tall as it is wide")
	_done(mv)

## The smoke over a paid hearth rises from its chimney as a thin thread. With
## reduced motion it stands still. Without it, it drifts up.
func test_hearth_smoke_holds_still_with_reduced_motion() -> void:
	var sound: Node = Engine.get_main_loop().root.get_node_or_null("Sound")
	if sound == null:
		return
	var mv := _view()
	var top := Vector2(500, 300)
	var puffs: Array = mv.smoke_puffs(top)
	eq(puffs.size(), mv.SMOKE_PUFFS, "one thread of puffs")
	for p in puffs:
		check(p[0].y <= top.y and p[0].y >= top.y - mv.SMOKE_RISE and p[1] <= 5.0, "a thin puff over the chimney: %s" % [p])
	var before: bool = sound.reduced_motion
	sound.reduced_motion = true
	mv._process(0.5)
	eq(mv.smoke_puffs(top), puffs, "the smoke holds still with reduced motion")
	sound.reduced_motion = false
	mv._process(0.5)
	check(mv.smoke_puffs(top) != puffs, "the smoke drifts without reduced motion")
	sound.reduced_motion = before
	_done(mv)

## With reduced motion the moth lights stand still. Without it they drift
## towards the boat.
func test_the_flotilla_holds_still_with_reduced_motion() -> void:
	var sound: Node = Engine.get_main_loop().root.get_node_or_null("Sound")
	if sound == null:
		return
	var mv := _view()
	game.state["lanterns"] = 3
	game.state["ending"] = "flotilla"
	var before: bool = sound.reduced_motion
	sound.reduced_motion = true
	var a: Array = mv.flotilla_lights().map(func(l): return l["at"])
	mv._process(0.5)
	eq(mv.flotilla_lights().map(func(l): return l["at"]), a, "the lights hold still with reduced motion")
	sound.reduced_motion = false
	mv._process(0.5)
	check(mv.flotilla_lights().map(func(l): return l["at"]) != a, "the lights drift without reduced motion")
	sound.reduced_motion = before
	_done(mv)

## At the homecoming the view glides to the point it holds, and keeps that
## point in the middle when the view changes size. With reduced motion it
## jumps there at once.
func test_the_homecoming_view_glides_or_jumps() -> void:
	var sound: Node = Engine.get_main_loop().root.get_node_or_null("Sound")
	if sound == null:
		return
	var before: bool = sound.reduced_motion
	var px := Vector2(34.0, 5.0) * MapView.TILE
	for still in [false, true]:
		sound.reduced_motion = still
		var mv := _view()
		var start: Vector2 = mv.cam
		mv.hold_view_on(px)
		var target: Vector2 = mv.clamp_cam(px - mv.size / 2.0)
		check(start.distance_to(target) > 50.0, "the view starts away from the harbour")
		mv._process(0.03)
		if still:
			eq(mv.cam, target, "with reduced motion the view jumps to the harbour")
		else:
			check(mv.cam != start and mv.cam != target, "the view glides towards the harbour")
			for i in 60:
				mv._process(0.03)
			check(mv.cam.distance_to(target) < 1.0, "the glide ends on the harbour")
		mv.size = Vector2(980, 720)
		for i in 60:
			mv._process(0.03)
		check(mv.cam.distance_to(mv.clamp_cam(px - mv.size / 2.0)) < 1.0, "still=%s: a narrower view keeps the harbour in the middle" % still)
		_done(mv)
	sound.reduced_motion = before

## At the homecoming every candle flame is gold, seen or not. The memories in
## the save stay as they are, so the recap still counts the ones seen.
func test_every_flame_turns_gold_at_the_homecoming() -> void:
	var mv := _view()
	game.state["lanterns"] = 3
	game.set_flag("memory_candle_steps")
	var candles: Array = World.OBJECTS.filter(func(o): return o["type"] == "candle")
	eq(candles.filter(func(o): return mv.candle_gold(o)).size(), 1, "before the choice only the seen candle is gold")
	game.state["ending"] = "beacon"
	eq(candles.filter(func(o): return mv.candle_gold(o)).size(), candles.size(), "at the homecoming every candle is gold")
	eq(EndingRecap.counts(game.state)["memories"], 1, "the recap still counts one memory")
	for o in candles:
		eq(game.flag("memory_" + o["id"]), o["id"] == "candle_steps", "the save keeps the memory flag of %s" % o["id"])
	_done(mv)

## The first chest, scholar and salt mine that the player has revealed and
## not used glint. A find under the fog does not glint. Once the player uses
## one of a kind, no object of that kind glints. Nothing glints from the third
## lantern on.
func test_the_first_unused_finds_glint() -> void:
	var mv := _view()
	eq(mv.GLINT_KINDS, ["chest", "scholar", "mine"], "the kinds that glint")
	game.state["explored"] = ""
	game._state_replaced()
	game._reveal_around(World.START)
	check(not "scholar_road" in mv.glint_targets(), "a scholar under the fog does not glint")
	# Only the harbour scholar is in sight: it is the first one revealed.
	game._reveal_around(Vector2i(30, 3))
	check("scholar_harbour" in mv.glint_targets(), "the harbour scholar glints when it is the only one revealed")
	var all := PackedByteArray()
	all.resize(World.WIDTH * World.HEIGHT)
	all.fill(1)
	game.state["explored"] = Marshalls.raw_to_base64(all)
	game._state_replaced()
	eq(mv.glint_targets(), ["chest_crossroads", "scholar_road", "mine_salt"], "with all revealed, the first of each kind glints")
	game.state["done"]["scholar_road"] = true
	eq(mv.glint_targets(), ["chest_crossroads", "mine_salt"], "after one scholar no scholar glints")
	game.state["lanterns"] = 2
	eq(mv.glint_targets(), ["chest_crossroads", "mine_salt"], "the finds still glint after the second lantern")
	# Mote asks the last question with the third lantern lit and no ending.
	game.state["lanterns"] = 3
	eq(mv.glint_targets(), [], "nothing glints during the last question")
	game.state["lanterns"] = 2
	game.state["ending"] = "beacon"
	eq(mv.glint_targets(), [], "nothing glints at the homecoming")
	game.state["ending"] = ""
	game.state["done"]["mine_salt"] = true
	game.state["done"]["chest_crossroads"] = true
	eq(mv.glint_targets(), [], "nothing glints once each kind is used")
	_done(mv)

## The homecoming holds every candle blue until its page says that they turn
## gold. Then each candle turns gold, wax and flame, whether its memory was
## seen or not. With reduced motion they are gold at once. Without a hold the
## candles follow the save, so a save past the ending shows them gold.
func test_the_homecoming_turns_every_candle_gold() -> void:
	var mv := _view()
	var candles: Array = World.OBJECTS.filter(func(o): return o["type"] == "candle")
	game.set_flag("memory_candle_steps")
	game.state["lanterns"] = 3
	eq(mv.homecoming_gold(), 0.0, "no gold wax before the ending")
	game.state["ending"] = "flotilla"
	eq(mv.homecoming_gold(), 1.0, "a save past the ending shows gold candles")
	mv.hold_candles_blue()
	eq(mv.homecoming_gold(), 0.0, "the homecoming holds the candles blue")
	eq(candles.filter(func(o): return mv.candle_gold(o)).size(), 1, "only the seen flame is gold while the candles wait")
	var sound: Node = Engine.get_main_loop().root.get_node_or_null("Sound")
	var before: bool = sound != null and sound.reduced_motion
	if sound != null:
		sound.reduced_motion = true
	mv.turn_candles_gold()
	eq(mv.homecoming_gold(), 1.0, "with reduced motion the candles are gold at once")
	eq(candles.filter(func(o): return mv.candle_gold(o)).size(), candles.size(), "every candle is gold")
	if sound != null:
		sound.reduced_motion = before
	check(GoldCandle.texture() != null, "the gold candle picture exists")
	_done(mv)

const GoldCandle := preload("res://ui/gold_candle.gd")

# --- Power -----------------------------------------------------------------------

## Ambient motion settles a minute after the last touch and starts again at
## the next touch. Before the first touch nothing settles.
func test_ambient_motion_settles_a_minute_after_the_last_touch() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	Calm.touched()
	check(not Calm.settled(), "a touch keeps the motion running")
	Calm.pretend_idle(Calm.SETTLE_AFTER_MS - 1000)
	check(not Calm.settled(), "59 seconds after a touch the motion still runs")
	Calm.pretend_idle(Calm.SETTLE_AFTER_MS + 1000)
	check(Calm.settled(), "61 seconds after a touch the motion has settled")
	var sound: Node = Engine.get_main_loop().root.get_node_or_null("Sound")
	if sound != null:
		var before: bool = sound.reduced_motion
		sound.reduced_motion = false
		var mv := _view()
		check(not Calm.settled(), "a new map counts as a touch")
		Calm.pretend_idle(Calm.SETTLE_AFTER_MS + 1000)
		var t: float = mv._anim
		mv._process(0.5)
		eq(mv._anim, t, "the settled map holds still")
		check(not mv.ambient_running(), "no ambient motion once settled")
		mv.walking = true
		mv._process(0.5)
		check(mv._anim > t, "a walk moves the map although nobody touched it")
		mv.walking = false
		sound.reduced_motion = before
		_done(mv)
	Calm.touched()

## The frame rate is capped at 60, so a 120 Hz phone does not draw twice as
## many frames as the game needs.
func test_the_frame_rate_is_capped_at_60() -> void:
	eq(int(ProjectSettings.get_setting("application/run/max_fps")), 60, "the project caps the frame rate")
	eq(Engine.max_fps, 60, "the engine runs with the cap")

## The game lets the phone turn its screen off after the phone's own timeout,
## so a game left open does not keep the screen lit and drain the battery.
func test_the_phone_screen_timeout_applies() -> void:
	eq(ProjectSettings.get_setting("display/window/energy_saving/keep_screen_on"), false, "the project lets the screen turn off")

## Ambient motion redraws the map on every second frame of a 60 Hz screen, 30
## times a second, also when the frame times jitter a little round 1/60 s.
func test_ambient_motion_keeps_its_pace_when_frame_times_jitter() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	var sound: Node = Engine.get_main_loop().root.get_node_or_null("Sound")
	var before: bool = sound.reduced_motion if sound != null else false
	if sound != null:
		sound.reduced_motion = false
	var mv := _view()
	Calm.touched()
	mv._process(0.1)
	# The layers drew at this camera, so only ambient motion asks for a redraw.
	mv._world_cam = mv.cam
	mv._hero_cam = mv.cam
	mv._top_cam = mv.cam
	mv._process(0.1)
	var ticks := 0
	for i in 60:
		mv._process(0.0166 if i % 2 == 0 else 0.0167)
		if mv._since_draw == 0.0:
			ticks += 1
	check(ticks >= 29 and ticks <= 31, "60 frames of about 1/60 s: %d ambient redraws" % ticks)
	if sound != null:
		sound.reduced_motion = before
	_done(mv)
