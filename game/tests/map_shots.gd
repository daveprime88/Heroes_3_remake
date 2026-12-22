extends Node
## Renders the adventure map in set story states and saves screenshots, so a
## reviewer can check the map art without playing to each place.
##
## It needs a window, because headless runs do not render. Run from the game
## folder, for example at the Pixel 6a logical size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/map_shots_main.gd \
##     -- --out=/tmp/map_shots
## It never writes a save, and it builds only the adventure screen.
## `map_shots_main.gd` starts it once the autoloads exist.

const Adventure := preload("res://ui/adventure.gd")

var out := "user://map_shots"
var game: Node
var holder: Control
var adv: Control

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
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
	Sound.release_and_quit()
