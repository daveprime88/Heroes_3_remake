extends Node
## Opens each story choice and the ending in set story states and saves
## screenshots, so a reviewer can check that text and choices fit the screen.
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

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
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

func _run() -> void:
	await _wait(0.5)
	await _scene("guardian", func(): pass)
	await _story_page("intro", "counted every family", "intro_wren")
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
	await _story_page("odile", "Choose a companion", "companion_choice")
	await _scene("spellcaster", func():
		game.state["companion"] = "odile"
		game.state["lanterns"] = 2)
	await _story_page("lantern2_after", "Who do you think", "ledger_guess")
	game.state["guess"] = "hester"
	await _story_page("ferryman", "Hester?", "callum_answers_guess")
	await _story_page("ferryman", "warm hand", "mote_remembers")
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
	await _story_page("lantern3_after", "How should", "ending_choice")
	game.state["ending"] = "beacon"
	game.state["gold"] = 2000
	game.glimmer_candle("candle_steps")
	game.ready_home("candle_steps")
	game.glimmer_candle("candle_morrow")
	await _story_page("ending", "Maisie Arden", "homecoming_ready_home")
	await _story_page("ending", "Every family I counted out", "ending_wren")
	game.state["hero"]["xp"] = 720
	main.show_ending()
	await shot("ending_screen")
	main.show_levelup()
	await shot("ending_upgrade")
	print("story shots done")
	Sound.release_and_quit()
