extends Node
## Renders the adventure map in set story states and saves screenshots, so a
## reviewer can check the map art without playing to each place.
##
## It needs a window, because headless runs do not render. Run from the game
## folder, for example at the Pixel 6a logical size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/map_shots_main.gd \
##     -- --out=/tmp/map_shots
## Add --only=reach-day for only the reach outline and the change of day, or
## --only=map-2 for those and the sidebar's lanterns, candles, Town dot and
## flying gold.
## It never writes a save, and it builds only the adventure screen.
## `map_shots_main.gd` starts it once the autoloads exist.

const Adventure := preload("res://ui/adventure.gd")

var out := "user://map_shots"
## With --only=reach-day, only today's reach and the change of day.
var only := ""
var game: Node
var holder: Control
var adv: Control

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--only="):
			only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://map_shots_save.json"
	_run.call_deferred()

## Starts a new game, applies `setup`, then shows the hero at `hero`.
func _scene(hero_class: String, hero: Vector2i, setup: Callable) -> void:
	if adv:
		adv.queue_free()
		await get_tree().process_frame
	game.new_game(hero_class, 1234)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	adv = Adventure.new()
	holder.add_child(adv)
	await get_tree().process_frame
	adv.map.hero_px = adv.map._center(hero)
	adv.map.center_on(adv.map.hero_px, true)
	adv._refresh()

func _reveal(centres: Array) -> void:
	for c in centres:
		game._reveal_around(c)

func shot(name: String, wait: float = 0.6) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	var path := "%s/%s.png" % [out, name]
	img.save_png(path)
	print("shot ", path, " ", img.get_size())

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	var t0 := Time.get_ticks_msec()
	if only == "reach-day" or only == "map-2":
		await _reach_and_day()
		if only == "map-2":
			await _sidebar_and_gold()
		Sound.release_and_quit()
		return

	# Day one: the castle, the first candle (the objective) and the meadow.
	await _scene("spellcaster", World.START, func(): pass)
	print("first map build and bake: %d ms" % (Time.get_ticks_msec() - t0))
	await shot("01_start")
	adv.map._tap(adv.map._o(Vector2i(6, 7)) + Vector2(36, 36))
	await shot("02_path_preview", 0.3)
	adv.map._tap(adv.map._o(Vector2i(10, 7)) + Vector2(36, 36))
	await shot("02b_path_into_fog", 0.3)

	# The guardian on the road to the bridge, before Bram mends it.
	await _scene("guardian", Vector2i(12, 10), func():
		game.set_flag("moth")
		game.state["lanterns"] = 1
		game.state["companion"] = "bram"
		_reveal([Vector2i(9, 10), Vector2i(15, 8), Vector2i(15, 12), Vector2i(12, 6)]))
	await shot("03_river_bridge_broken")
	game.set_flag("bridge_mended")
	await shot("04_river_bridge_mended", 0.3)

	# The starry fog over the market road, then the open road and dark market.
	await _scene("spellcaster", Vector2i(10, 12), func(): _reveal([Vector2i(8, 14), Vector2i(10, 16)]))
	await shot("05_starfog_road")
	await _scene("spellcaster", Vector2i(10, 16), func():
		game.set_flag("moth")
		_reveal([Vector2i(6, 18), Vector2i(10, 19), Vector2i(12, 14)]))
	await shot("06_market_dark")
	game.state["lanterns"] = 1
	game.state["done"]["lantern_market"] = true
	game.set_flag("lantern1")
	adv.map._mark_dirty()
	await shot("07_market_lit", 0.3)

	# The objective beacon shines through the fog toward the mill.
	await _scene("guardian", Vector2i(17, 7), func():
		game.set_flag("moth")
		game.state["lanterns"] = 1
		game.state["companion"] = "bram"
		game.set_flag("bridge_mended"))
	adv.map.center_on(Vector2(19.5, 5.0) * 72.0, true)
	await shot("08_objective_through_fog")
	await _scene("guardian", Vector2i(19, 4), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["companion"] = "bram"
		_reveal([Vector2i(21, 2), Vector2i(23, 6), Vector2i(17, 3)]))
	await shot("09_mill_lit")

	# The open coast: harbour, breakwater and lighthouse, dark then lit.
	await _scene("spellcaster", Vector2i(29, 9), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["companion"] = "odile"
		_reveal([Vector2i(24, 10), Vector2i(32, 6), Vector2i(32, 13), Vector2i(30, 16), Vector2i(31, 3)]))
	await shot("10_coast_harbour_dark")
	game.state["lanterns"] = 3
	game.set_flag("ferryman")
	adv.map._mark_dirty()
	await shot("11_coast_harbour_lit", 0.3)
	adv.map.center_on(Vector2(31.0, 6.0) * 72.0, true)
	game._reveal_around(Vector2i(33, 4))
	await shot("11b_breakwater_lighthouse_lit", 0.3)
	await _scene("spellcaster", Vector2i(30, 16), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		_reveal([Vector2i(31, 12), Vector2i(31, 19), Vector2i(27, 18)]))
	await shot("12_coast_south_ferryman")

	# The whole map, explored, for a layout check. The camera pans in steps.
	await _scene("guardian", Vector2i(20, 10), func():
		game.set_flag("moth")
		var all := PackedByteArray()
		all.resize(World.WIDTH * World.HEIGHT)
		all.fill(1)
		game.state["explored"] = Marshalls.raw_to_base64(all))
	for cell in [Vector2i(6, 5), Vector2i(6, 16), Vector2i(18, 5), Vector2i(18, 16), Vector2i(29, 5), Vector2i(29, 16)]:
		adv.map.center_on(Vector2(cell) * 72.0, true)
		await shot("20_overview_%d_%d" % [cell.x, cell.y], 0.25)

	# Frame cost on this machine, with every layer animating.
	var frames := 0
	var draw_total := 0
	var t1 := Time.get_ticks_usec()
	while frames < 90:
		await get_tree().process_frame
		draw_total += adv.map.draw_usec
		frames += 1
	print("mean frame: %.2f ms over %d frames, map _draw() %.2f ms" % [(Time.get_ticks_usec() - t1) / 1000.0 / frames, frames, draw_total / 1000.0 / frames])
	print("reach search on the open map: %.2f ms" % (adv.map.reach_usec / 1000.0))
	await _reach_and_day()
	Sound.release_and_quit()

## Today's reach at full and low moves, beside the fog and with a way shown,
## and moments of the change of day. Names carry the window width.
func _reach_and_day() -> void:
	var w := int(get_viewport().get_visible_rect().size.x)
	var tag := "%d_" % w
	await _scene("guardian", World.START, func(): pass)
	adv.day_change_scale = 1.0
	await shot(tag + "30_reach_full_moves")
	await _scene("guardian", World.START, func(): game.state["hero"]["mp"] = 9)
	await shot(tag + "31_reach_low_moves")
	await _scene("guardian", Vector2i(12, 10), func():
		game.set_flag("moth")
		game.state["lanterns"] = 1
		game.state["companion"] = "bram"
		game.set_flag("bridge_mended")
		_reveal([Vector2i(9, 10), Vector2i(15, 8)]))
	await shot(tag + "32_reach_beside_fog_water_and_guards")
	# The glade wisps' zone after Not yet: the outline holds the zone's tiles.
	await _scene("guardian", Vector2i(8, 3), func(): game.state["hero"]["mp"] = 20)
	await shot(tag + "34_reach_inside_a_guard_zone")
	# The harbour squall's zone holds a signal post and a candle.
	await _scene("spellcaster", Vector2i(28, 8), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["companion"] = "odile"
		_reveal([Vector2i(28, 12), Vector2i(30, 10)])
		game.state["hero"]["mp"] = 14)
	await shot(tag + "35_reach_harbour_14_moves")
	# The whole map explored, full moves: the outer limit of a day shows.
	await _scene("guardian", Vector2i(20, 10), func():
		game.set_flag("moth")
		game.state["lanterns"] = 1
		game.state["companion"] = "bram"
		game.set_flag("bridge_mended")
		var all := PackedByteArray()
		all.resize(World.WIDTH * World.HEIGHT)
		all.fill(1)
		game.state["explored"] = Marshalls.raw_to_base64(all))
	await shot(tag + "36_reach_open_map_full_moves")
	await _scene("spellcaster", Vector2i(10, 16), func(): game.set_flag("moth"))
	for cell in [Vector2i(8, 19), Vector2i(7, 18), Vector2i(12, 18)]:
		if game.passable(cell):
			adv.map._tap(adv.map._o(cell) + Vector2(36, 36))
			break
	await shot(tag + "33_reach_with_a_way_shown", 0.3)

	# The night before a new week, with the steward building and hiring.
	await _scene("guardian", World.START, func():
		game.state["day"] = 7
		game.state["town"]["last_day"] = 7
		game.state["mines"] = 1
		game.state["town"]["auto_build"] = true
		game.state["town"]["auto_recruit"] = true
		game.state["hero"]["mp"] = 4)
	Sound.reduced_motion = false
	adv.day_change_scale = 1.0
	adv._end_day()
	var dc: Control = adv._day_change
	dc.set_process(false)
	# A busy night holds the report, so the morning moments come later.
	for moment in [[0.2, "40_day_dusk"], [0.75, "41_day_title_and_report"], [1.2 + dc.hold, "42_day_morning"], [1.38 + dc.hold, "43_day_morning_late"]]:
		dc.advance(moment[0] - dc.t)
		await shot(tag + moment[1], 0.15)
	dc.finish()
	await shot(tag + "44_day_after", 0.4)
	Sound.reduced_motion = true
	game.state["hero"]["mp"] = 0
	adv._end_day()
	dc = adv._day_change
	dc.set_process(false)
	dc.advance(0.3)
	await shot(tag + "45_day_reduced_motion", 0.15)
	dc.finish()
	Sound.reduced_motion = false
	print("reach search at the start: %.2f ms" % (adv.map.reach_usec / 1000.0))

## The sidebar with 0, 1 and 3 lanterns lit and some candle memories seen,
## the Town dot on and off, and coins on their way to the gold figure from a
## pickup and from the morning report.
func _sidebar_and_gold() -> void:
	var w := int(get_viewport().get_visible_rect().size.x)
	var tag := "%d_" % w
	Sound.reduced_motion = false
	var memories := [[], ["candle_steps"], ["candle_steps", "candle_pell", "candle_morrow", "candle_quill"]]
	var lit := [0, 1, 3]
	for i in range(3):
		await _scene("guardian", Vector2i(10, 16), func():
			game.set_flag("moth")
			game.state["lanterns"] = lit[i]
			for m in memories[i]:
				game.set_flag("memory_" + m))
		await shot(tag + "5%d_sidebar_%d_lanterns" % [i, lit[i]])
	# A journey shows its action, so the sidebar is at its fullest.
	await _scene("guardian", World.START, func():
		game.set_flag("moth")
		game.state["companion"] = "bram"
		game.state["lanterns"] = 1
		game.state["hero"]["mp"] = 12
		game.state["army"] = []
		for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "quay_guard", "briar_scout"]:
			game.state["army"].append({"type": t, "count": 1240}))
	adv.map._tap(adv.map._o(Vector2i(12, 7)) + Vector2(36, 36))
	adv.map._tap(adv.map._o(Vector2i(12, 7)) + Vector2(36, 36))
	await shot(tag + "53_sidebar_full_with_journey")
	await _scene("guardian", World.START, func(): game.state["gold"] = 300)
	await shot(tag + "54_town_dot_off_300_gold")
	await _scene("guardian", World.START, func(): pass)
	await shot(tag + "55_town_dot_on")
	# Gold picked up beside the hero flies to the counter.
	await _scene("guardian", Vector2i(3, 5), func(): _reveal([Vector2i(5, 8)]))
	await get_tree().create_timer(0.5).timeout
	adv._use_object(World.object_by_id("gold_west"))
	await shot(tag + "56_coins_in_flight", 0.45)
	await shot(tag + "57_coins_landed", 1.0)
	# The night's gold leaves the report's coin in the morning.
	await _scene("guardian", World.START, func(): game.state["hero"]["mp"] = 0)
	adv.day_change_scale = 1.0
	adv._end_day()
	var dc: Control = adv._day_change
	dc.set_process(false)
	dc.advance(1.12 + dc.hold)
	await get_tree().process_frame
	dc.set_process(true)
	await shot(tag + "58_morning_coins", 0.25)
