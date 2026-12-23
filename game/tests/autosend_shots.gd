extends Node
## Screenshots of troops that join on the road with Auto-send, so a reviewer
## can check the card at each phone size without playing.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example at the Pixel 6a size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/autosend_shots_main.gd \
##     -- --out=/tmp/autosend_shots
## It never writes a save. `autosend_shots_main.gd` starts it.

const Adventure := preload("res://ui/adventure.gd")

var out := "user://autosend_shots"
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
	game.save_path = "user://autosend_shots_save.json"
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

	# Auto-send on: the walk east along the road passes the signal post, and
	# Hester's guards and scouts join without a stop.
	await _scene("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8, "briar_scout": 6})
	await _walk(Vector2i(12, 10))
	await shot("01_joined_on_the_road", 0.45)

	# Half stays in town. The walk runs out of moves beside the post.
	await _scene("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["keep"] = "half"
		game.state["town"]["garrison"] = {"quay_guard": 8}
		game.state["hero"]["mp"] = 10)
	await _walk(Vector2i(13, 10))
	await shot("02_joined_then_out_of_moves", 0.45)

	# The largest card: four kinds join at once from a big garrison.
	await _scene("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["army"].append({"type": "bell_warden", "count": 2})
		game.state["town"]["garrison"] = {"quay_guard": 1240, "briar_scout": 160, "hillrunner": 24, "bell_warden": 6})
	await _walk(Vector2i(12, 10))
	await shot("03_four_kinds_join", 0.45)
	Sound.release_and_quit()
