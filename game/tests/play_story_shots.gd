extends Node
## Screenshots of the story screens that the 0.5.0 playtest named: the hearth
## offer after a candle memory, the ledger guess, the candle question with the
## goal line, the guard panel after a lantern scene, the gold candles of the
## homecoming, the level-up page on the map and on the recap, and the hero
## choice after Begin. Pass --only=<section> to take one section.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/play_story_shots_main.gd -- --out=/tmp/play_story
## It never writes a save.

var out := "user://play_story_shots"
var game: Node
var main: Control
var only := ""
var width := 0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--only="):
			only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://play_story_shots_save.json"
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait := 0.3) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	width = int(get_viewport().get_visible_rect().size.x)
	var path := "%s/%d_%s.png" % [out, width, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

func _want(section: String) -> bool:
	return only == "" or only == section

## A new main screen on the map, in a fresh game with `setup` applied.
func _scene(hero_class: String, setup: Callable, hero := Vector2i(-1, -1)) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	game.new_game(hero_class, 1234)
	game.state["pending_story"] = ""
	setup.call()
	if hero.x >= 0:
		game.state["hero"]["pos"] = [hero.x, hero.y]
		game._reveal_around(hero)
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	main.show_adventure()
	await _wait(0.4)

func _dialogue() -> Control:
	for c in main.get_children():
		if c.get_script() == preload("res://ui/dialogue.gd") and not c.is_queued_for_deletion():
			return c
	return null

func _run() -> void:
	await _wait(0.5)
	if _want("offer"):
		await _scene("spellcaster", func():
			game.state["gold"] = 2040
			game.set_flag("moth")
			game.state["lanterns"] = 2
			game.state["companion"] = "bram"
			game.state["guess"] = "callum"
			game.set_flag("memory_candle_morrow"), Vector2i(28, 9))
		main.story("memory_morrow")
		await shot("01_memory_page")
		var d := _dialogue()
		d.index = 1
		d._show()
		await shot("02_hearth_offer", 0.8)
		d._close("")
		await shot("03_after_not_now", 0.2)
		await _scene("spellcaster", func():
			game.state["companion"] = "odile"
			game.state["lanterns"] = 2)
		main.story("lantern2_after")
		d = _dialogue()
		d.index = d.pages.size() - 1
		d._show()
		await shot("04_ledger_guess", 0.8)
		await _scene("guardian", func(): pass)
		main.story("chest")
		await shot("05_chest", 0.8)
	if _want("goal"):
		await _scene("guardian", func(): game.state["hero"]["mp"] = 60)
		var adv: Control = main.adventure
		adv.walk_step_time = 0.0
		var found: Dictionary = game.find_path(game.hero_pos(), World.object_by_id("candle_steps")["pos"], true)
		await adv._walk(found["path"], found["costs"], found.get("target", {}))
		await shot("10_candle_question_goal", 0.8)
		_dialogue()._close("")
		await shot("11_after_leave_it_goal", 0.4)
	if _want("guard"):
		await _scene("guardian", func():
			game.set_flag("moth"), Vector2i(10, 18))
		main.story("lantern1_before", main._follow_up("lantern1_before"))
		await shot("20_lantern_scene")
		_dialogue()._close("")
		await shot("21_guard_panel_after_scene", 0.8)
	if _want("ending"):
		await _scene("guardian", func():
			for f in ["moth", "lantern1", "lantern2", "lantern3", "ferryman", "memory_candle_steps", "memory_candle_quill"]:
				game.set_flag(f)
			game.state["lanterns"] = 3
			game.state["companion"] = "bram"
			game.state["homes"] = {"candle_quill": true}
			for c in [Vector2i(34, 6), Vector2i(33, 2), Vector2i(30, 4), Vector2i(30, 9), Vector2i(30, 12)]:
				game._reveal_around(c)
			game.state["ending"] = "beacon"
			game.state["pending_story"] = "ending", Vector2i(34, 6))
		main._ending_sequence()
		await shot("30_ending_page1", 1.0)
		var d := _dialogue()
		d.index = 1
		d._show()
		await shot("31_ending_turns_gold", 2.2)
		d.index = 2
		d._show()
		await shot("32_families_page", 0.6)
	if _want("levelup"):
		await _scene("spellcaster", func():
			game.state["hero"]["xp"] = 70
			game.state["hero"]["mana"] = 4)
		await shot("40_levelup_map", 0.8)
		game.state["hero"]["xp"] = 720
		game.state["lanterns"] = 3
		game.state["ending"] = "beacon"
		game.state["companion"] = "bram"
		game.state["homes"] = {"candle_steps": true, "candle_pell": true, "candle_morrow": true}
		game.state["hero"]["mana"] = 12
		for c in main.get_children():
			if c.has_meta("levelup"):
				c.queue_free()
		main.show_ending()
		main._ending_hero()
		await _wait(0.3)
		for b in main.get_child(-1).find_children("*", "Button", true, false):
			if b.text.begins_with("Choose now"):
				b.pressed.emit()
		await shot("41_levelup_recap", 0.8)
	if _want("hero"):
		if main:
			main.queue_free()
			await get_tree().process_frame
		main = load("res://ui/main.gd").new()
		get_tree().root.add_child(main)
		await _wait(0.4)
		main._choose_hero()
		await shot("50_hero_choice")
		for b in main.get_child(-1).find_children("*", "Button", true, false):
			if b.text.begins_with("Begin as Wren"):
				b.pressed.emit()
				break
		# The map builds two frames after the press, so the frame drawn
		# between shows Setting out.
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		width = int(get_viewport().get_visible_rect().size.x)
		get_viewport().get_texture().get_image().save_png("%s/%d_51_hero_setting_out.png" % [out, width])
		await shot("52_intro", 0.8)
	print("play story shots done")
	Sound.release_and_quit()
