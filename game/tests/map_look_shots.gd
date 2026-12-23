extends Node
## Screenshots of what the player's choices show on the map: the warm window
## of each paid hearth, the harbour after each ending, the glints on the
## first unused chest, scholar and mine, and the morning report.
##
## It needs a window, because headless runs do not render. Run from a copy
## of the game folder with a private HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/map_look_shots_main.gd -- --out=/tmp/map_look
## Add --only=hearths, --only=ending, --only=glints or --only=morning for
## one group. Each file name starts with the window width.
## It never writes a save.

var out := "user://map_look_shots"
var only := ""
var game: Node
var main: Control
var tag := ""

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
	game.save_path = "user://map_look_shots_save.json"
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait: float = 0.5) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	var path := "%s/%s%s.png" % [out, tag, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

## A new main screen on the map in a fresh game, with `setup` applied and the
## hero on `hero`. The view centres on `look`.
func _scene(hero_class: String, hero: Vector2i, look: Vector2, setup: Callable) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	game.new_game(hero_class, 1234)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	main.show_adventure()
	await get_tree().process_frame
	var mv: Control = main.adventure.map
	mv.hero_px = mv._center(hero)
	mv.center_on(look * 72.0, true)
	main.adventure._refresh()
	await _wait(0.3)

func _reveal(cells: Array) -> void:
	for c in cells:
		game._reveal_around(c)

func _dialogue() -> Control:
	for c in main.get_children():
		if c.get_script() == preload("res://ui/dialogue.gd") and not c.is_queued_for_deletion():
			return c
	return null

func _run() -> void:
	tag = "%d_" % int(get_viewport().get_visible_rect().size.x)
	if only in ["", "hearths"]:
		await _hearths()
	if only in ["", "ending"]:
		await _ending()
	if only in ["", "glints"]:
		await _glints()
	if only in ["", "morning"]:
		await _morning()
	print("map look shots done")
	Sound.release_and_quit()

## The harbour houses with no, two and every hearth paid, with the harbour
## lantern dark and then lit, and the Arden house by the castle.
func _hearths() -> void:
	var paid := [[], ["candle_pell", "candle_morrow"], ["candle_steps", "candle_pell", "candle_morrow", "candle_quill"]]
	for lit in [2, 3]:
		for homes in paid:
			await _scene("spellcaster", Vector2i(28, 8), Vector2(29.5, 8.0), func():
				game.set_flag("moth")
				game.state["lanterns"] = lit
				game.state["companion"] = "odile"
				for h in homes:
					game.state["homes"][h] = true
				_reveal([Vector2i(24, 10), Vector2i(31, 3), Vector2i(31, 13), Vector2i(31, 8)]))
			await shot("hearths_%d_paid_lanterns_%d" % [homes.size(), lit])
	await _scene("guardian", Vector2i(5, 8), Vector2(6.5, 7.5), func():
		game.set_flag("memory_candle_steps")
		game.state["homes"]["candle_steps"] = true
		_reveal([Vector2i(5, 5)]))
	await shot("hearths_arden_paid")

## The harbour while Mote asks for the ending, then after each choice with
## the first homecoming page open.
func _ending() -> void:
	for ending in ["", "beacon", "flotilla"]:
		await _scene("guardian", Vector2i(34, 6), Vector2(31.0, 5.5), func():
			game.set_flag("moth")
			game.set_flag("ferryman")
			game.state["companion"] = "bram"
			game.state["lanterns"] = 3
			game.state["ending"] = ending
			game.set_flag("memory_candle_steps")
			game.set_flag("memory_candle_morrow")
			game.state["homes"]["candle_pell"] = true
			game.state["homes"]["candle_morrow"] = true
			_reveal([Vector2i(30, 3), Vector2i(30, 9), Vector2i(33, 2), Vector2i(33, 9)]))
		if ending == "":
			main.story("lantern3_after")
			await _wait(0.8)
			await shot("ending_choice")
		else:
			await shot("ending_%s_map" % ending)
			main.story("ending")
			await shot("ending_%s_first_page" % ending)
			var d := _dialogue()
			if d:
				d.index = d.pages.size() - 1
				for i in d.pages.size():
					if d.pages[i].has("families"):
						d.index = i
				d._show()
				await shot("ending_%s_families" % ending)
				d.queue_free()
	# The longest line of each family: Arden warm, Pell and Quill seen, and
	# Morrow neither.
	game.state["homes"] = {"candle_steps": true}
	game.state["flags"].erase("memory_candle_morrow")
	game.set_flag("memory_candle_pell")
	game.set_flag("memory_candle_quill")
	main.story("ending")
	await _wait(0.2)
	var dl := _dialogue()
	for i in dl.pages.size():
		if dl.pages[i].has("families"):
			dl.index = i
	dl._show()
	await shot("ending_families_longest_lines")
	dl.queue_free()

## The night before a new week, with the steward building and hiring: the
## morning report shows the recruits ready to hire, the troops hired in town
## and the new building with what it gives.
func _morning() -> void:
	await _scene("guardian", World.START, Vector2(World.START) + Vector2(0.5, 0.5), func():
		game.state["day"] = 7
		game.state["town"]["last_day"] = 7
		game.state["mines"] = 1
		game.state["gold"] = 2600
		game.state["town"]["auto_build"] = true
		game.state["town"]["auto_recruit"] = true
		game.state["town"]["built"]["briar"] = true
		game.state["hero"]["mp"] = 0)
	var adv: Control = main.adventure
	adv.day_change_scale = 1.0
	adv._end_day()
	var dc: Control = adv._day_change
	dc.set_process(false)
	dc.advance(0.75 - dc.t)
	await shot("morning_report", 0.2)
	dc.finish()

## The first unused chest and scholar glint near the start. The first view
## holds the most glints that fit on the screen at once. The salt mine
## glints too, but it is too far east to share the view with the chest. The
## last two show the glints with reduced motion, then none once the player
## has used the chest and the scholar.
func _glints() -> void:
	var setup := func():
		game.set_flag("moth")
		_reveal([Vector2i(4, 12), Vector2i(11, 7), Vector2i(8, 10), Vector2i(17, 15), Vector2i(14, 14)])
	await _scene("guardian", Vector2i(8, 10), Vector2(9.0, 10.6), setup)
	await shot("glints_chest_and_scholar", 0.9)
	main.adventure.map.center_on(Vector2(16.0, 14.0) * 72.0, true)
	await shot("glints_mine", 0.9)
	Sound.reduced_motion = true
	await _scene("guardian", Vector2i(8, 10), Vector2(9.0, 10.6), setup)
	await shot("glints_reduced_motion")
	Sound.reduced_motion = false
	await _scene("guardian", Vector2i(8, 10), Vector2(9.0, 10.6), func():
		setup.call()
		game.state["done"]["chest_crossroads"] = true
		game.state["done"]["scholar_road"] = true)
	await shot("glints_none_after_use")
