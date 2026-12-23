extends Node
## Opens each story choice and the ending in set story states and saves
## screenshots, so a reviewer can check that text and choices fit the screen.
## It starts with the opening: each hero's intro pages, the map after them,
## and each hint on the map. Pass --only=opening to stop after those.
##
## It needs a window, because headless runs do not render. Run from the game
## folder, for example at the Pixel 6a logical size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --script res://tests/story_shots_main.gd -- --out=/tmp/story_shots
## It never writes a save.

var out := "user://story_shots"
var game: Node
var main: Control
var shot_i := 0
var only := ""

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
	game.save_path = "user://story_shots_save.json"
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String) -> void:
	await _wait(0.3)
	await RenderingServer.frame_post_draw
	shot_i += 1
	var path := "%s/%02d_%s.png" % [out, shot_i, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

## A new main screen on the map, in a fresh game with `setup` applied.
func _scene(hero_class: String, setup: Callable) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	game.new_game(hero_class, 1234)
	game.state["pending_story"] = ""
	setup.call()
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	main.show_adventure()
	await _wait(0.4)

func _dialogue() -> Control:
	for c in main.get_children():
		if c.get_script() == preload("res://ui/dialogue.gd") and not c.is_queued_for_deletion():
			return c
	return null

## Opens story `key` and shows the first page whose text contains `part`.
func _story_page(key: String, part: String, name: String) -> void:
	main.story(key)
	await _wait(0.2)
	var d := _dialogue()
	for i in d.pages.size():
		if String(d.pages[i]["text"]).contains(part):
			d.index = i
			d._show()
			break
	await shot(name)
	d.queue_free()
	await get_tree().process_frame

## Walks the hero to `cell` without waiting between steps.
func _walk(cell: Vector2i) -> void:
	var adv: Control = main.adventure
	adv.walk_step_time = 0.0
	var found: Dictionary = game.find_path(game.hero_pos(), cell, true)
	await adv._walk(found["path"], found["costs"], found.get("target", {}))
	await _wait(0.3)

## The title, each intro page for both heroes, the map that follows, and each
## hint.
func _opening() -> void:
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	await _wait(0.6)
	await shot("title")
	for cls in ["guardian", "spellcaster"]:
		await _scene(cls, func(): pass)
		main.story("intro")
		await _wait(0.2)
		var d := _dialogue()
		for i in d.pages.size():
			d.index = i
			d._show()
			await shot("opening_%s_page%d" % [cls, i + 1])
		d._close("")
		await shot("opening_%s_map" % cls)
	await _scene("guardian", func(): game.state["hero"]["mp"] = 60)
	await _walk(World.object_by_id("candle_steps")["pos"])
	await shot("candle_question_no_hint_yet")
	_dialogue()._close("")
	await _wait(0.3)
	await shot("hint_town_after_leave_it")
	await _scene("spellcaster", func(): pass)
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(6, 9), true)
	game.state["hero"]["mp"] = int(found["costs"].back())
	await _walk(Vector2i(6, 9))
	await _wait(0.3)
	await shot("hint_end_day_glow")
	await _scene("guardian", func():
		game.state["hero"]["pos"] = [8, 6]
		game._reveal_around(Vector2i(8, 6))
		game.state["hero"]["mp"] = 60)
	await _walk(Vector2i(8, 3))
	await _wait(0.7)
	await shot("guard_panel_with_hint")

func _run() -> void:
	await _wait(0.5)
	await _opening()
	if only == "opening":
		print("story shots done")
		Sound.release_and_quit()
		return
	await _scene("guardian", func(): pass)
	await _story_page("memory_arden", "Maisie Arden", "candle_memory_wren")
	for part in ["I am Mote", "their hand was warm", "counted every family", "opened the old market road"]:
		await _story_page("moth", part, "moth_wren")
	await _scene("spellcaster", func(): pass)
	await _story_page("moth", "eleven years", "moth_thea")
	main._candle("candle_steps")
	await shot("candle_glimmer_choice")
	_dialogue().queue_free()
	await _scene("guardian", func():
		game.state["gold"] = 1200
		game.glimmer_candle("candle_morrow"))
	await _story_page("memory_morrow", "Hester could light", "home_offer")
	await _scene("guardian", func(): game.state["gold"] = 120)
	game.glimmer_candle("candle_quill")
	await _story_page("memory_quill", "Hester could light", "home_offer_no_gold")
	await _scene("spellcaster", func():
		game.set_flag("moth")
		game.set_flag("lantern1"))
	main._meet_travellers()
	await shot("companion_choice")
	main.get_child(-1).queue_free()
	await get_tree().process_frame
	await _scene("spellcaster", func():
		game.state["companion"] = "odile"
		game.state["lanterns"] = 2)
	for part in ["tide road", "four families", "fresh", "Who do you think"]:
		await _story_page("lantern2_after", part, "ledger")
	main.adventure.toast("Found the Tide Compass: %s" % Progression.ARTIFACTS["compass"]["text"])
	await shot("compass_toast")
	game.state["guess"] = "callum"
	await _story_page("ferryman", "still you came as a friend", "callum_right_guess")
	game.state["guess"] = "hester"
	await _story_page("ferryman", "Hester would have", "callum_answers_guess")
	for part in ["first frost", "So I held out my hand", "warm hand", "climbed up"]:
		await _story_page("ferryman", part, "callum")
	await _story_page("lantern3_before", "Callum carried", "breakwater_odile")
	game.set_flag("ferryman")
	game.state["gold"] = 700
	await _story_page("ferryman", "still cold", "hester_hearths")
	main._confirm_guard(World.object_by_id("bridge_sentries"))
	await shot("guard_prompt")
	await _scene("spellcaster", func(): game.state["hero"]["xp"] = 70)
	await shot("levelup")
	await _scene("guardian", func():
		game.state["companion"] = "bram"
		game.state["lanterns"] = 3)
	await _story_page("lantern3_after", "One more choice", "ending_choice")
	game.state["ending"] = "beacon"
	game.state["gold"] = 2000
	game.glimmer_candle("candle_steps")
	game.ready_home("candle_steps")
	game.glimmer_candle("candle_morrow")
	await _story_page("ending", "Maisie Arden", "homecoming_ready_home")
	game.state["guess"] = "families"
	for part in ["no more secrets", "proper quay", "every family I counted out", "old memories"]:
		await _story_page("ending", part, "ending_wren")
	game.state["hero"]["xp"] = 720
	main.show_ending()
	await shot("ending_screen")
	main.show_levelup()
	await shot("ending_upgrade")
	print("story shots done")
	Sound.release_and_quit()
