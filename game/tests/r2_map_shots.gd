extends Node
## Screenshots of the map and story points of the Astra 0.5 review, round 2:
## the homecoming on the shortest route (item 9), taps after a scene (13),
## the hint after a stop on a journey (14), the goal bar during a scene and
## the companion choice (15), and the market stalls (18).
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example at the Pixel 6a size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/r2_map_shots_main.gd \
##     -- --out=/tmp/r2_map_shots --tag=1600
## It uses only calls that existed before these changes, so the same script
## takes the before pictures. It never writes a save.

var out := "user://r2_map_shots"
var tag := ""
var game: Node
var main: Control

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--tag="):
			tag = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://r2_map_shots_save.json"
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var file := "%s/%s%s.png" % [out, name, ("_" + tag) if tag != "" else ""]
	get_viewport().get_texture().get_image().save_png(file)
	print("shot ", file)

## A tap at a canvas point, as a finger makes it.
func tap(at: Vector2) -> void:
	var root: Window = get_tree().root
	var pos: Vector2 = root.get_final_transform() * at
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e)

func _dialogue() -> Control:
	for c in main.get_children():
		if c.get_script() == main.Dialogue and not c.is_queued_for_deletion():
			return c
	return null

## A new game on the main screen at `hero`, with `setup` applied before the
## map opens.
func fresh(cls: String, hero: Vector2i, setup: Callable = func(): pass) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	game.new_game(cls, 4242)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	main = load("res://ui/main.gd").new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(main)
	await get_tree().process_frame
	main.show_adventure()
	await _wait(0.6)

func _screen(cell: Vector2i) -> Vector2:
	var mv: Control = main.adventure.map
	return mv.get_global_transform() * (mv.cell_center(cell) - mv.cam)

func _run() -> void:
	await _wait(0.5)
	await _homecoming()
	await _after_mote()
	await _route_hints()
	await _scenes_with_a_new_goal()
	await _market()
	Sound.release_and_quit()

## Item 9: the homecoming on a save that walked the shortest way to the
## breakwater and never saw the sea north of the lighthouse.
func _homecoming() -> void:
	await fresh("spellcaster", Vector2i(34, 6), func():
		for f in ["moth", "lantern1", "companion", "lantern2", "ferryman", "lantern3", "bridge_mended"]:
			game.set_flag(f)
		game.state["lanterns"] = 3
		game.state["companion"] = "bram"
		game.state["day"] = 7
		for c in [Vector2i(22, 10), Vector2i(25, 10), Vector2i(28, 10), Vector2i(28, 8), Vector2i(31, 6)]:
			game._reveal_around(c))
	game.state["ending"] = "flotilla"
	main._ending_sequence()
	await _wait(1.2)
	await shot("09_homecoming_first_page")
	var d := _dialogue()
	if d == null:
		return
	for i in d.pages.size():
		if d.pages[i].get("gold_candles", false):
			d.index = i
	d._show()
	await _wait(2.2)
	await shot("09_homecoming_gold_page")

## Item 13: after Mote's last page, two quick taps on the gold north of the
## glade.
func _after_mote() -> void:
	await fresh("spellcaster", Vector2i(9, 2), func():
		game.state["done"]["candle_steps"] = true
		game.state["done"]["glade_wisps"] = true)
	game.set_flag("moth")
	game.state["done"]["moth"] = true
	main.story("moth")
	await _wait(0.4)
	var d := _dialogue()
	if d == null:
		return
	var spot: Vector2 = d._hint.get_global_rect().get_center()
	while _dialogue() != null:
		await _wait(0.3)
		tap(spot)
		await get_tree().process_frame
	var gold := _screen(Vector2i(12, 2))
	tap(gold)
	await _wait(0.15)
	tap(gold)
	await _wait(0.5)
	await shot("13_two_taps_on_gold")
	await _wait(1.5)
	await shot("13_two_taps_on_gold_later")

## Item 14: a stop with 1 move left, and the ways round the reed drakes and
## the storm spirits.
func _route_hints() -> void:
	await fresh("guardian", Vector2i(6, 9), func(): game.state["hero"]["mp"] = 1)
	var adv: Control = main.adventure
	adv.walk_step_time = 0.0
	tap(_screen(Vector2i(8, 6)))
	await _wait(0.2)
	tap(_screen(Vector2i(8, 6)))
	await _wait(0.6)
	await shot("14_one_move_left")
	await fresh("guardian", Vector2i(19, 9), func(): game.state["hero"]["mp"] = 8)
	adv = main.adventure
	adv.walk_step_time = 0.0
	var goal := Vector2i(19, 1)
	adv.map.center_on(adv.map.cell_center(Vector2i(19, 5)), true)
	await _wait(0.2)
	tap(_screen(goal))
	await _wait(0.2)
	tap(_screen(goal))
	await _wait(1.0)
	await shot("14_drakes_way_round")
	await fresh("guardian", Vector2i(22, 8), func():
		for f in ["moth", "lantern1", "companion", "bridge_mended"]:
			game.set_flag(f)
		game.state["lanterns"] = 2
		game.state["companion"] = "bram"
		game.state["day"] = 5
		game.state["hero"]["mp"] = 0)
	adv = main.adventure
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0
	var ferry: Vector2i = World.object_by_id("ferryman")["pos"]
	adv.map.center_on(adv.map.cell_center(ferry), true)
	await _wait(0.2)
	tap(_screen(ferry))
	await _wait(0.2)
	tap(_screen(ferry))
	await _wait(0.4)
	await adv.walk_on()
	await _wait(1.5)
	await shot("14_storm_way_round")

## Item 15: Mote's and Callum's first pages, and the companion choice after
## the market lantern.
func _scenes_with_a_new_goal() -> void:
	await fresh("spellcaster", Vector2i(9, 2), func():
		game.state["done"]["candle_steps"] = true)
	game.set_flag("moth")
	game.state["done"]["moth"] = true
	main.story("moth")
	await _wait(0.8)
	await shot("15_mote_first_page")
	await fresh("spellcaster", Vector2i(31, 15), func():
		for f in ["moth", "lantern1", "companion", "lantern2", "bridge_mended"]:
			game.set_flag(f)
		game.state["lanterns"] = 2
		game.state["companion"] = "bram"
		game.state["guess"] = "callum")
	game.set_flag("ferryman")
	main.story("ferryman")
	await _wait(0.8)
	await shot("15_callum_first_page")
	await fresh("spellcaster", Vector2i(10, 18), func():
		game.set_flag("moth")
		game.set_flag("lantern1")
		game.state["lanterns"] = 1
		game.state["done"]["lantern_market"] = true
		game.state["pending_story"] = "lantern1_after")
	main.adventure.map.center_on(main.adventure.map.cell_center(Vector2i(10, 18)), true)
	game.state["pending_story"] = ""
	await _wait(0.9)
	await shot("15_companion_choice")
	main.adventure.look_at_goal()
	await _wait(0.9)
	await shot("15_companion_choice_goal")

## Item 18: the market stalls before and after the market lantern.
func _market() -> void:
	for lit in [0, 1]:
		await fresh("guardian", Vector2i(10, 16), func():
			game.set_flag("moth")
			game.state["lanterns"] = lit
			if lit > 0:
				game.set_flag("lantern1")
				game.set_flag("companion")
				game.state["companion"] = "odile"
				game.state["done"]["lantern_market"] = true
			game._reveal_around(Vector2i(10, 19)))
		main.adventure.map.center_on(main.adventure.map.cell_center(Vector2i(10, 18)), true)
		await _wait(0.8)
		await shot("18_market_open" if lit > 0 else "18_market_closed")
