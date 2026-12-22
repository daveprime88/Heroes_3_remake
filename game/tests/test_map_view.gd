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

# --- Today's reach -------------------------------------------------------------

const Reach := preload("res://ui/reach.gd")
const GameScript := preload("res://autoload/game.gd")

## The tiles that the path preview colours green today and that the hero
## reaches without a fight: one `Game.find_path()` for each tile, the way a
## tap previews it. For an object, the way ends beside it. The reach search
## must give the same set.
func _reach_by_path_finder(g: Node) -> PackedByteArray:
	var w := World.WIDTH
	var out := PackedByteArray()
	out.resize(w * World.HEIGHT)
	var hero: Vector2i = g.hero_pos()
	out[hero.y * w + hero.x] = 1
	var mp := int(g.state["hero"]["mp"])
	var objs: Dictionary = g._search_grid(true)["objs"]
	for y in range(World.HEIGHT):
		for x in range(w):
			var t := Vector2i(x, y)
			var obj: Dictionary = objs.get(y * w + x, {})
			if t == hero or obj.get("type", "") == "guard":
				continue
			var found: Dictionary = g.find_path(hero, t, true)
			var path: Array = found["path"]
			if not obj.is_empty() and path.is_empty() and found.has("target"):
				out[y * w + x] = 1
				continue
			if path.is_empty() or int(found["costs"].back()) > mp:
				continue
			if obj.is_empty() and path.back() != t:
				continue
			if not g.guards_on_path(hero, path, true).is_empty():
				continue
			if path.any(func(p): return objs.has(p.y * w + p.x)):
				continue
			out[y * w + x] = 1
	return out

## Returns the number of tiles that the preview colours green today but that
## lie past a guard, so the outline leaves them out.
func _compare_reach(g: Node, name: String) -> int:
	var want := _reach_by_path_finder(g)
	var got := Reach.cells(g)
	var inside := 0
	var wrong: Array = []
	for i in range(want.size()):
		inside += got[i]
		if got[i] != want[i] and wrong.size() < 6:
			wrong.append("%s %s" % [Vector2i(i % World.WIDTH, i / World.WIDTH), "inside but not reachable" if got[i] == 1 else "reachable but outside"])
	eq(wrong, [], "%s: tiles where the outline and the path finder differ" % name)
	check(inside > 1 or int(g.state["hero"]["mp"]) < 10, "%s: the reach holds more than the hero's tile (%d)" % [name, inside])
	var objects := 0
	for i in g._search_grid(true)["objs"]:
		objects += got[i]
	if name == "day one, full moves":
		check(objects > 0, "%s: a chest or a candle within reach counts as reached" % name)
	var past_guard := 0
	var hero: Vector2i = g.hero_pos()
	var mp := int(g.state["hero"]["mp"])
	for i in range(want.size()):
		var t := Vector2i(i % World.WIDTH, i / World.WIDTH)
		if want[i] == 1 or t == hero or not g.passable(t):
			continue
		var found: Dictionary = g.find_path(hero, t, true)
		if not found["path"].is_empty() and int(found["costs"].back()) <= mp:
			past_guard += 1
	return past_guard

func _story(g: Node, cls: String, hero: Vector2i, setup: Callable) -> void:
	g.new_game(cls, 77)
	g.state["pending_story"] = ""
	setup.call(g)
	g.state["hero"]["pos"] = [hero.x, hero.y]
	g._reveal_around(hero)

func _explore_all(g: Node) -> void:
	var all := PackedByteArray()
	all.resize(World.WIDTH * World.HEIGHT)
	all.fill(1)
	g.state["explored"] = Marshalls.raw_to_base64(all)

## For each saved state below, every tile inside the outline is a tile that
## the path preview reaches today without a fight, and no tile outside is.
## The states cover full and low moves, the fog, a guard in view, a hero who
## stands in a guard's zone, the marsh, the mended bridge, the whole map open
## and battles saved by earlier builds.
func test_reach_matches_the_path_finder() -> void:
	var states := {
		"day one, full moves": ["guardian", World.START, func(g): pass],
		"day one, 9 moves": ["spellcaster", World.START, func(g): g.state["hero"]["mp"] = 9],
		"beside the glade wisps": ["guardian", Vector2i(7, 5), func(g): g._reveal_around(Vector2i(9, 2))],
		"inside the glade wisps' zone": ["guardian", Vector2i(8, 3), func(g): pass],
		"Odile at the marsh": ["spellcaster", Vector2i(12, 6), func(g):
			g.set_flag("moth")
			g.state["lanterns"] = 1
			g.state["companion"] = "odile"],
		"Bram at the mended bridge, sentries in view": ["guardian", Vector2i(13, 10), func(g):
			g.set_flag("moth")
			g.state["lanterns"] = 1
			g.state["companion"] = "bram"
			g.set_flag("bridge_mended")
			g._reveal_around(Vector2i(16, 10))],
		"the whole map open, full moves": ["guardian", Vector2i(21, 8), func(g):
			g.set_flag("moth")
			g.state["lanterns"] = 2
			g.state["companion"] = "bram"
			g.set_flag("bridge_mended")
			_explore_all(g)],
		"the whole map open, 14 moves": ["spellcaster", Vector2i(22, 10), func(g):
			g.set_flag("moth")
			g.state["lanterns"] = 2
			g.state["companion"] = "odile"
			_explore_all(g)
			g.state["hero"]["mp"] = 14],
	}
	var past_guard := 0
	for name in states:
		var s: Array = states[name]
		_story(game, s[0], s[1], s[2])
		check(game.passable(s[1]), "%s: the hero's tile is open ground" % name)
		past_guard += _compare_reach(game, name)
	check(past_guard > 0, "some states have green tiles past a guard, so the guard rule is tested")
	var dir := "res://tests/old_saves/"
	for f in Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".json")):
		var g: Node = GameScript.new()
		g.save_enabled = false
		g.save_path = "user://reach_old_save.json"
		var out := FileAccess.open(g.save_path, FileAccess.WRITE)
		out.store_string(FileAccess.get_file_as_string(dir + f))
		out.close()
		check(g.load_game(), f + " loads")
		_compare_reach(g, f)
		g.delete_save()
		g.free()

## The border is drawn only between two explored tiles, so it never shows the
## shape of land under the fog. It stops at the fog, where the hero may walk on.
func test_reach_border_never_touches_the_fog() -> void:
	_story(game, "guardian", World.START, func(g): pass)
	var reach := Reach.cells(game)
	var dashes := Reach.border_dashes(game, reach, 72.0, 6.0, 6.0)
	check(dashes.size() > 0, "the border has dashes on day one")
	var bad := 0
	var fog_side := 0
	for i in range(0, dashes.size(), 2):
		var mid := (dashes[i] + dashes[i + 1]) / 2.0
		var along := (dashes[i + 1] - dashes[i]).normalized()
		var across := Vector2(-along.y, along.x) * 2.0
		var a := Vector2i(((mid + across) / 72.0).floor())
		var b := Vector2i(((mid - across) / 72.0).floor())
		if not game.is_explored(a) or not game.is_explored(b):
			bad += 1
		var ia := a.y * World.WIDTH + a.x
		var ib := b.y * World.WIDTH + b.x
		if reach[ia] == reach[ib]:
			fog_side += 1
	eq(bad, 0, "dashes beside an unexplored tile")
	eq(fog_side, 0, "dashes that do not separate a reached tile from an unreached one")
	# Some reached tiles touch the fog. Their side toward the fog has no dash.
	var open_to_fog := 0
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			if reach[y * World.WIDTH + x] == 1 and game.is_explored(Vector2i(x, y)) and not game.is_explored(Vector2i(x + 1, y)) and x + 1 < World.WIDTH:
				open_to_fog += 1
	check(open_to_fog > 0, "on day one the reach runs into the fog")

## The outline hides while the hero walks, when no step fits in today's
## moves, and while something covers the map.
func test_reach_hides_while_walking_and_without_moves() -> void:
	var mv := _view()
	mv.refresh_reach()
	check(mv.reach_shown(), "the outline shows on day one")
	mv.walking = true
	check(not mv.reach_shown(), "the outline hides while the hero walks")
	mv.walking = false
	mv.set_reach_wanted(false)
	check(not mv.reach_shown(), "the outline hides while a panel covers the map")
	mv.set_reach_wanted(true)
	game.state["hero"]["mp"] = 0
	mv.refresh_reach()
	check(not mv.reach_shown(), "the outline hides with no moves left")
	game.state["hero"]["mp"] = 1
	mv.refresh_reach()
	var reach: PackedByteArray = mv.reach_cells()
	var n := 0
	for b in reach:
		n += b
	eq(n, 1, "with 1 move no step fits, so only the hero's tile")
	check(not mv.reach_shown(), "the outline hides when no step fits")
	_done(mv)

## The search runs once after each change, not on every frame, and not while
## the hero walks. A mended bridge and a new day each give a new outline.
func test_reach_searches_once_per_change() -> void:
	_story(game, "guardian", Vector2i(13, 10), func(g):
		g.set_flag("moth")
		g.state["lanterns"] = 1
		g.state["companion"] = "bram"
		g.state["done"]["bridge_sentries"] = true
		g._reveal_around(Vector2i(16, 10)))
	var mv: Control = MapView.new()
	mv.size = Vector2(1300, 720)
	mv._ready()
	mv.refresh_reach()
	var runs: int = mv.reach_runs
	for i in range(5):
		mv._process(0.016)
	eq(mv.reach_runs, runs, "searches while nothing changes")
	var before: PackedByteArray = mv.reach_cells().duplicate()
	game.set_flag("bridge_mended")
	mv._process(0.016)
	eq(mv.reach_runs, runs + 1, "searches after the bridge is mended")
	check(mv.reach_cells() != before, "the mended bridge changes the reach")
	mv.walking = true
	game.state["hero"]["pos"] = [12, 10]
	game.state["hero"]["mp"] = 5
	mv._process(0.016)
	eq(mv.reach_runs, runs + 1, "searches while walking")
	mv.walking = false
	mv._process(0.016)
	eq(mv.reach_runs, runs + 2, "searches after the walk")
	game.end_day()
	mv._process(0.016)
	eq(mv.reach_runs, runs + 3, "searches after the new day")
	_done(mv)
