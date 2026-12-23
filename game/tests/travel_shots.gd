extends Node
## Screenshots of the travel messages on the map: the journey box and the
## hint line after a stop, during a walk and on a journey to a crossing, so a
## reviewer can check them at each phone size without playing.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example at the Pixel 6a size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/travel_shots_main.gd \
##     -- --out=/tmp/travel_shots
## It never writes a save. `travel_shots_main.gd` starts it.

const Adventure := preload("res://ui/adventure.gd")

var out := "user://travel_shots"
var tag := ""
var game: Node
var holder: Control
var adv: Control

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
	game.save_path = "user://travel_shots_save.json"
	_run.call_deferred()

func _scene(hero_class: String, hero: Vector2i, setup: Callable) -> void:
	for c in holder.get_children():
		c.queue_free()
	await get_tree().process_frame
	game.new_game(hero_class, 1234)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	adv = Adventure.new()
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0
	holder.add_child(adv)
	await get_tree().process_frame
	adv.map.hero_px = adv.map._center(hero)
	adv.map.center_on(adv.map.hero_px, true)
	game.changed.emit()

func shot(name: String, wait: float = 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	var path := "%s/%s%s.png" % [out, tag, name]
	img.save_png(path)
	print("shot ", path, " ", img.get_size())

func _walk(goal: Vector2i) -> void:
	var found: Dictionary = game.find_path(game.hero_pos(), goal, true)
	await adv._walk(found["path"], found["costs"], found.get("target", {}))

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)

	# Two moves left: the next grass step costs 3, but a road
	# step beside the hero costs 2, so the journey says "Camp to continue".
	await _scene("guardian", Vector2i(6, 9), func(): game.state["hero"]["mp"] = 2)
	await _walk(Vector2i(8, 6))
	await shot("01_camp_to_continue", 0.3)

	# Every move used: "Out of moves".
	await _scene("guardian", World.START, func(): game.state["hero"]["mp"] = 10)
	await _walk(Vector2i(13, 10))
	await shot("02_out_of_moves", 0.3)

	# The next morning, while the hero walks on: yesterday's advice is gone.
	adv.walk_step_time = 0.3
	adv.walk_on()
	await shot("03_walking_next_day", 0.45)
	while adv.map.walking:
		await get_tree().process_frame

	# A journey to the marsh names the marsh path.
	await _scene("guardian", Vector2i(11, 4), func():
		game.state["companion"] = "odile"
		game.set_flag("moth")
		game.state["hero"]["mp"] = 3)
	await _walk(Vector2i(15, 3))
	await shot("04_marsh_journey", 0.3)
	Sound.release_and_quit()
