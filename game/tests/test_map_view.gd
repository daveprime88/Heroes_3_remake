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
