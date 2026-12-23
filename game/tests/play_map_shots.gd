extends Node
## Screenshots of the map fixes from the 0.5.0 playtest: the morning report
## after a stop, troops that join at dawn, the joined badges, Rest anyway,
## the floating labels and Goal into the fog.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example at the Pixel 6a size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/play_map_shots_main.gd \
##     -- --out=/tmp/play_map_shots
## It never writes a save. `play_map_shots_main.gd` starts it.

const Adventure := preload("res://ui/adventure.gd")

var out := "user://play_map_shots"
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
	game.save_path = "user://play_map_shots_save.json"
	_run.call_deferred()

## A fresh adventure screen. `keep` keeps the game as it is, as Continue does.
func _scene(hero_class: String, hero: Vector2i, setup: Callable, keep := false) -> void:
	for c in holder.get_children():
		c.queue_free()
	await get_tree().process_frame
	if not keep:
		game.new_game(hero_class, 1234)
		game.state["pending_story"] = ""
		setup.call()
		game.state["hero"]["pos"] = [hero.x, hero.y]
		game._reveal_around(hero)
	adv = Adventure.new()
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0 if not keep else 1.0
	holder.add_child(adv)
	await get_tree().process_frame
	adv.map.hero_px = adv.map._center(game.hero_pos())
	adv.map.center_on(adv.map.hero_px, true)
	game.changed.emit()

func shot(name: String, wait: float = 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	var path := "%s/%s%s.png" % [out, tag, name]
	img.save_png(path)
	print("shot ", path, " ", img.get_size())

func _busy_night_at_the_post() -> void:
	game.state["town"]["auto_send"] = true
	game.state["town"]["garrison"] = {"hillrunner": 1}
	game.state["hero"]["mp"] = 0
	game.state["day"] = 7
	game.state["town"]["last_day"] = 7
	game.state["town"]["auto_build"] = true
	game.state["town"]["auto_recruit"] = true

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	Sound.reduced_motion = false

	# F14: the hero camped beside the post with Auto-send on. The report shows
	# first, and the troops join after it.
	await _scene("spellcaster", Vector2i(10, 10), _busy_night_at_the_post)
	adv.day_change_scale = 1.0
	adv._end_day()
	await shot("f14_1_report", 1.2)
	adv._day_change.finish()
	await shot("f14_2_joined_at_dawn", 0.4)

	# F08: the app stopped during that report. Continue shows it again.
	await _scene("spellcaster", Vector2i(10, 10), _busy_night_at_the_post)
	adv.day_change_scale = 1.0
	adv._end_day()
	var saved: String = game.snapshot()
	game.restore_snapshot(saved)
	await _scene("", Vector2i.ZERO, func(): pass, true)
	await shot("f08_report_after_continue", 1.4)
	if adv.day_changing():
		adv._day_change.finish()
	await shot("f08_after_the_report", 0.4)

	# F07: a walk past the post gives a badge, and the next morning has none.
	await _scene("spellcaster", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"hillrunner": 2})
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(13, 10), true)
	await adv._walk(found["path"], found["costs"], {})
	await shot("f07_1_badge_today", 3.2)
	game.state["hero"]["mp"] = 0
	adv._end_day()
	await shot("f07_2_no_badge_next_day", 0.4)

	# F15 and F16: End day armed, then Call them to the army. The button reads
	# End day again, and +1 Hillrunner floats over the hero.
	await _scene("spellcaster", Vector2i(10, 10), func(): game.state["town"]["garrison"] = {"hillrunner": 1})
	game.state["hero"]["mp"] = 36
	adv._end_day()
	await shot("f15_1_rest_anyway_armed", 0.3)
	adv._on_action()
	await shot("f15_2_disarmed_and_f16_label_at_hero", 0.3)

	# F16: a toast with no place, on its plate under the objective bar.
	await _scene("guardian", Vector2i(30, 9), func():
		game.set_flag("moth")
		game.set_flag("lantern1")
		game.set_flag("lantern2")
		game.state["lanterns"] = 2
		game.state["companion"] = "odile")
	adv.toast("Hester lit 4 hearths.")
	await shot("f16_hearths_plate", 0.4)

	# F17: the harbour lies in the fog after the mill.
	Sound.reduced_motion = true
	await _scene("guardian", Vector2i(21, 3), func():
		game.set_flag("moth")
		game.set_flag("lantern1")
		game.set_flag("companion")
		game.set_flag("bridge_mended")
		game.state["lanterns"] = 2
		game.state["companion"] = "bram"
		game.state["hero"]["mp"] = 3)
	adv.look_at_goal()
	await shot("f17_goal_into_the_fog", 0.4)
	Sound.reduced_motion = false
	get_tree().quit()
