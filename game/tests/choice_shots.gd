extends Node
## Opens the story panels that ask the player to choose and saves screenshots:
## the companion cards reached from Bram and from Odile, Fight or Not yet at
## the breakwater, the ending with a saved level-up, the hero sheet that holds
## it, and How to play.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example at the Pixel 6a size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/choice_shots_main.gd -- --out=/tmp/choice_shots
## Pass --only=<section> to take one section: companions, breakwater, ending
## or help. It never writes a save.

var out := "user://choice_shots"
var only := ""
var game: Node
var main: Control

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
	game.save_path = "user://choice_shots_save.json"
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String) -> void:
	await _wait(0.3)
	await RenderingServer.frame_post_draw
	var size := get_viewport().get_visible_rect().size
	var path := "%s/%s_%dx%d.png" % [out, name, int(size.x), int(size.y)]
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

func _want(section: String) -> bool:
	return only == "" or only == section

func _run() -> void:
	await _wait(0.5)
	if _want("companions"):
		for who in ["bram", "odile"]:
			await _scene("guardian" if who == "bram" else "spellcaster", func():
				game.set_flag("moth")
				game.set_flag("lantern1")
				game.state["lanterns"] = 1
				var o := World.object_by_id(who)
				game.state["hero"]["pos"] = [o["pos"].x + 1, o["pos"].y]
				game._reveal_around(o["pos"]))
			main.adventure._use_object(World.object_by_id(who))
			await _wait(0.8)
			await shot("companions_from_" + who)
			if who == "odile":
				main.get_child(-1).find_child("ChooseOdile", true, false).pressed.emit()
				await _wait(0.5)
				await shot("companion_line_odile")
	if _want("breakwater"):
		await _scene("spellcaster", func():
			for f in ["moth", "lantern1", "lantern2", "ferryman"]:
				game.set_flag(f)
			game.state["lanterns"] = 2
			game.state["companion"] = "odile"
			game.state["hero"]["pos"] = [34, 6]
			game._reveal_around(Vector2i(34, 6)))
		main._scenes_read["lantern3_before"] = true
		main.adventure._use_object(World.object_by_id("lantern_breakwater"))
		await _wait(0.8)
		await shot("breakwater_return")
	if _want("ending"):
		await _scene("guardian", func():
			game.state["companion"] = "odile"
			game.state["lanterns"] = 3
			game.state["ending"] = "beacon"
			game.state["hero"]["xp"] = Progression.LEVEL_XP[4])
		main.show_ending()
		await _wait(0.5)
		await shot("ending_saved_levelup")
		var view: Button = null
		for b in main.find_children("*", "Button", true, false):
			if b.text == "View hero":
				view = b
		view.pressed.emit()
		await _wait(0.5)
		await shot("hero_sheet_saved_levelup")
	if _want("help"):
		await _scene("guardian", func(): pass)
		main.show_help()
		await _wait(0.5)
		await shot("help")
	print("choice shots done")
	Sound.release_and_quit()
