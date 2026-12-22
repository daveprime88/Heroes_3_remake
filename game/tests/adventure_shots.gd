extends Node
## Screenshots of the adventure sidebar, minimap and journeys in set states,
## so a reviewer can check the layout at each phone size without playing.
##
## It needs a window, because headless runs do not render. Run from the game
## folder, for example at the Pixel 6a logical size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/adventure_shots_main.gd \
##     -- --out=/tmp/adventure_shots
## It never writes a save. `adventure_shots_main.gd` starts it.

const Adventure := preload("res://ui/adventure.gd")

var out := "user://adventure_shots"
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
	game.save_path = "user://adventure_shots_save.json"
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

func _big_army() -> void:
	game.state["army"] = [
		{"type": "quay_guard", "count": 86}, {"type": "briar_scout", "count": 41},
		{"type": "hillrunner", "count": 17}, {"type": "bell_warden", "count": 6},
		{"type": "moth_swarm", "count": 20}, {"type": "quay_guard", "count": 1240},
		{"type": "briar_scout", "count": 3}]

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)

	# Day one with the starting army.
	await _scene("spellcaster", World.START, func(): pass)
	await shot("01_start")

	# A far place late in the day: the route shows the camp and the arrival day.
	game.state["hero"]["mp"] = 12
	game.changed.emit()
	adv.map._tap(adv.map._o(Vector2i(12, 7)) + Vector2(36, 36))
	await shot("02_far_preview", 0.3)
	adv.map._tap(adv.map._o(Vector2i(12, 7)) + Vector2(36, 36))
	while adv.map.walking:
		await get_tree().process_frame
	await shot("03_out_of_moves", 0.3)
	adv.walk_on()
	while adv.map.walking:
		await get_tree().process_frame
	await shot("04_after_camp_and_walk_on", 0.3)

	# A guardian at level 5 with a large army, two companions and a relic,
	# standing at the signal post on the mill road.
	await _scene("guardian", Vector2i(21, 8), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["companion"] = "bram"
		game.set_flag("bridge_mended")
		game.state["hero"]["xp"] = 500
		game.state["hero"]["artifacts"] = ["cloak"]
		game.state["town"]["garrison"] = {"quay_guard": 24, "hillrunner": 4}
		_big_army.call()
		game.state["army"].resize(5))
	await shot("05_big_army_at_post")
	adv._use_object(World.object_by_id("post_mill"))
	await shot("06_troops_joined", 0.4)
	adv.open_sheet(1)
	await shot("07_sheet_on_a_stack", 0.4)
	for c in holder.get_children():
		if c.has_meta("hero_sheet"):
			c.queue_free()
	# Seven stacks, the most an army holds.
	_big_army.call()
	game.changed.emit()
	await shot("08_seven_stacks", 0.3)

	# A small army deep in the fog, with the objective far away.
	await _scene("spellcaster", Vector2i(10, 16), func():
		game.set_flag("moth")
		game.state["army"] = [{"type": "quay_guard", "count": 3}])
	adv.look_at_goal()
	await shot("09_small_army_goal", 0.6)
	adv.minimap.look_requested.emit(Vector2(30, 10) * 72.0)
	await shot("10_minimap_pan", 0.3)

	# The coast with the long tide road to the harbour as a journey.
	await _scene("guardian", Vector2i(21, 10), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["companion"] = "odile"
		game.state["hero"]["mp"] = 10)
	adv.map.preview = game.find_path(game.hero_pos(), Vector2i(31, 15))
	adv.map.preview_goal = Vector2i(31, 15)
	adv.journey = {"goal": Vector2i(31, 15), "target_id": "", "label": "the harbour road", "expected": 1 << 30}
	adv._refresh()
	await shot("11_journey_waiting")
	Sound.release_and_quit()
