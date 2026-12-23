extends SceneTree
## Records real orders through the desktop UI, with taps marked for viewers.
## Run with --write-movie and --fixed-fps 30 in an isolated copy. Match
## project viewport and window sizes first, or the recorder crops the HUD.
## The default route begins after Thea's introduction. Pass --book for a
## separate test battle with all six spells available.

var game: Node
var sound: Node
var main: Control
var ring: Control
var mark := Vector2.ZERO
var age := 1.0
var failed := false
var frames := 0

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _run() -> void:
	game = root.get_node("Game")
	sound = root.get_node("Sound")
	game.save_enabled = false
	game.save_path = "user://feedback_save.json"
	sound.settings_path = "user://feedback_settings.json"
	sound.music_volume = sound.DEFAULT_MUSIC
	sound.sfx_volume = sound.DEFAULT_EFFECTS
	sound.reduced_motion = false
	sound.fast_battles = false
	main = load("res://ui/main.gd").new()
	root.add_child(main)
	var layer := CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	ring = Control.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.draw.connect(_draw_tap)
	layer.add_child(ring)
	process_frame.connect(_animate_tap)
	game.new_game("spellcaster", 2026)
	game.state["pending_story"] = ""
	if "--book" in OS.get_cmdline_user_args():
		await _book()
	else:
		main.show_adventure()
		await _journey()
	_log("finished")
	await sound.release()
	quit(1 if failed else 0)

func _animate_tap() -> void:
	frames += 1
	if age < 1.0:
		age = minf(age + 1.0 / 15.0, 1.0)
		ring.queue_redraw()

func _draw_tap() -> void:
	if age >= 1.0:
		return
	var r := 13.0 + 27.0 * age
	ring.draw_circle(mark, r, Color(0.06, 0.08, 0.09, 0.8 * (1 - age)), false, 7.5, true)
	ring.draw_circle(mark, r, Color(1, 0.87, 0.43, 1 - age), false, 4.0, true)
	ring.draw_circle(mark, 6, Color(1, 0.97, 0.83, 1 - age), true, -1, true)

func _log(what: String) -> void:
	print("%06.2f  %s" % [frames / 30.0, what])

func _check(ok: bool, message: String) -> void:
	if ok or failed:
		return
	failed = true
	var visible := []
	for node in main.find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and not node.disabled:
			visible.append(node.text if node.text != "" else node.accessibility_name)
	_log("FAIL " + message + "  " + str(visible))
	if is_instance_valid(main.adventure):
		_log(str(game.hero_pos()) + "  " + main.adventure._info.text)
	_log(str(game.state["town"]))
	abort.call_deferred()

func abort() -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://missed.png")
	await sound.release()
	quit(1)

func _hold(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * 30.0)):
		await process_frame

func _button(prefix: String) -> Button:
	var matches := main.find_children("*", "Button", true, false)
	matches.reverse()
	for b in matches:
		if not b.is_visible_in_tree() or b.disabled or b.is_queued_for_deletion():
			continue
		if not (b.text.begins_with(prefix) or b.accessibility_name == prefix):
			continue
		var pos: Vector2 = b.get_global_rect().get_center()
		var node: Node = b
		while node is Control and not node.is_queued_for_deletion():
			if node.clip_contents and not node.get_global_rect().has_point(pos):
				break
			node = node.get_parent()
		if not node is Control:
			return b
	return null

func _move(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	root.push_input(event, true)

func _tap(pos: Vector2, linger := 0.13) -> void:
	_check(root.get_visible_rect().has_point(pos), "tap outside viewport " + str(pos))
	_move(pos)
	await _hold(linger)
	mark = pos
	age = 0
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.global_position = pos
		event.pressed = down
		root.push_input(event, true)
		await _hold(0.1)

func _press(prefix: String, read := 1.3, linger := 0.13) -> void:
	var button := _button(prefix)
	if button == null:
		_check(false, "missing " + prefix)
		await _hold(2.0)
		return
	# Story choices take taps only after a delay in wall-clock time. A movie
	# runs faster than real time, so wait here without drawing extra frames.
	for i in 10:
		if button.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			break
		OS.delay_msec(200)
		await process_frame
	_log(prefix)
	await _tap(button.get_global_rect().get_center(), linger)
	await _hold(read)

func _visit(cell: Vector2i) -> void:
	var view: Control = main.adventure.map
	var world: Vector2 = view.cell_center(cell)
	if not Rect2(Vector2(20, 90), view.size - Vector2(40, 180)).has_point(world - view.cam):
		main.adventure.look_at_world(world)
		await _hold(0.6)
	_log("preview " + str(cell))
	await _tap(view.global_position + world - view.cam)
	await _hold(1.25)
	if main.get_child(-1) == main.adventure:
		await _tap(view.global_position + world - view.cam)
		await _hold(0.3)
	for n in 150:
		if not view.walking:
			break
		await process_frame
	await _hold(1.6)

func _end_day() -> void:
	await _press("End day", 0.8)
	if _button("Rest anyway") != null:
		await _press("Rest anyway", 0.3)
	await _hold(2.0)

func _journey() -> void:
	var town: Dictionary = game.state["town"]
	_log("a new adventure")
	_check(not town["auto_build"] and not town["auto_recruit"] and not town["auto_send"], "automatic orders at start")
	await _hold(2.5)
	await _visit(Vector2i(6, 7))
	await _press("Cast Glimmer", 0.2)
	for i in 5:
		if _button("Not now") != null:
			break
		var page := main.get_child(-1)
		_check(page.has_method("_choose"), "expected a memory")
		await _hold(2.95)
		await _tap(Vector2(836, 602))
	await _hold(2.1)
	await _press("Not now", 1.0)
	await _visit(World.TOWN)
	await _hold(1.1)
	await _press("Troops", 2.2)
	await _press("Hire Quay Guards", 1.5)
	await _press("Half", 2.1)
	await _press("Hire 4 for 240 gold", 2.15)
	_check(game.state["gold"] == 1260 and town["garrison"].get("quay_guard", 0) == 4 and game.state["army"][0]["count"] == 11, "four hired, none transferred")
	await _press("Send troops to the hero", 1.6)
	_check(game.state["army"][0]["count"] == 15, "four transferred")
	await _press("Steward", 1.75)
	await _press("Magic", 1.5)
	await _press("Auto-build: Off", 2.65)
	_check(town["auto_build"] and not town["auto_recruit"], "only building delegated")
	await _press("Back to the map", 1.1)
	await _end_day()
	_check(town["built"].has("study") and game.state["gold"] == 760, "Lamp Study at dawn")
	_log("Thea learned Mend and Lantern Ward. 760 gold.")
	await _press("Town", 1.15)
	await _press("More reserve", 1.7)
	await _press("Auto-hire: Off", 2.7)
	await _press("Back to the map", 0.9)
	await _end_day()
	_check(game.state["gold"] == 1020 and town["garrison"].get("quay_guard", 0) == 4 and game.state["army"][0]["count"] == 15, "reserve and transfer preference")
	_log("Hester hired 4 guards. 1,020 gold. They wait in town.")
	await _press("Call them to the army", 2.2)
	_check(game.state["army"][0]["count"] == 19, "second manual transfer")
	await _visit(Vector2i(8, 3))
	await _press("Fight", 1.6)
	await _cast_ember()
	await _hold(1.4)
	if _button("Quick combat") != null:
		await _press("Quick combat", 1.25)
		await _press("Quick combat", 0.2)
	for i in 360:
		if _button("Continue") != null:
			break
		await process_frame
	_check(_button("Continue") != null and game.state["battles_won"] == 1, "the glade is safe")
	await _hold(2.5)

func _cast_ember() -> void:
	var bs: Control = main.screen
	_check(bs.has_method("_pick_spell"), "battle did not start")
	await _press("Spells", 3.1)
	await _press("Ember Bolt", 1.4, 1.2)
	var enemy: Dictionary = bs.battle.side_alive("enemy")[0]
	var pos: Vector2 = bs._px(enemy["pos"])
	await _tap(pos)
	await _hold(1.6)
	await _tap(pos)
	await _hold(2.3)
	_check(bs.battle.commands.any(func(c): return c.get("spell") == "ember"), "Ember Bolt")

## The showcase uses the same late-game test army as battle_capture.gd.
## The short adventure above always uses the hero's actual spells and mana.
func _book() -> void:
	game.state["army"] = [{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 9},
		{"type": "hillrunner", "count": 4}, {"type": "bell_warden", "count": 2}]
	var battle: Battle = game.begin_battle("lantern_breakwater")
	battle.hero["spells"] = Creatures.SPELLS.keys()
	battle.hero["mana"] = 60
	battle.hero["power"] = 2
	main.show_battle(battle, "lantern_breakwater")
	await _hold(1.6)
	var bs: Control = main.screen
	var start: Rect2 = bs.get_global_rect()
	var before: Vector2 = bs._px(Vector2i(7, 3))
	await _press("Speed ×1", 1.3)
	_check(sound.fast_battles and start == bs.get_global_rect() and before == bs._px(Vector2i(7, 3)), "speed changed board geometry")
	await _press("Spells", 3.5)
	for title in ["Lantern Ward", "Tailwind", "Glimmer", "Ember Bolt"]:
		var b := _button(title)
		_check(b != null, "preview missing " + title)
		if b != null:
			_log(title)
			_move(b.get_global_rect().get_center())
			await _hold(1.5)
	await _press("Starfall", 2.6, 1.4)
	_check(battle.commands.is_empty(), "a preview spent mana")
	await _tap(bs._px(battle.side_alive("enemy")[0]["pos"]))
	await _hold(2.0)
	_check(battle.hero["mana"] == 51, "Starfall cost")
	await _press("Quick combat", 1.5)
	await _press("Quick combat", 0.1)
	for i in 720:
		if bs._result_shown:
			break
		await process_frame
	_check(bs._result_shown, "missing result")
	await _hold(2.2)
