extends Node
## Scripted visual playtest. Drives the real UI with simulated taps and saves
## screenshots, so a developer can review each screen without a phone.
##
## Run with a window (screenshots need rendering), for example at the Pixel 6a
## logical size:
##   Godot --path . --resolution 1600x720 -- --playtest=/tmp/shots
## It saves to user://playtest_save.json, so a real game's save is untouched.

var out := ""
var main: Control
var shot_i := 0
var notes: Array = []

func start(m: Control, dir: String) -> void:
	main = m
	out = dir
	Game.save_path = "user://playtest_save.json"
	# Low-processor mode draws only on request, so waiting for a drawn frame
	# would never return on a still screen.
	OS.low_processor_usage_mode = false
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	shot_i += 1
	var path := "%s/%02d_%s.png" % [out, shot_i, name]
	img.save_png(path)
	print("shot ", path)

func tap(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame

func find_button(text_start: String) -> Button:
	var found: Button = null
	for n in main.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with(text_start) and not b.disabled:
			found = b
	return found

func press(text_start: String) -> bool:
	var b := find_button(text_start)
	if b == null:
		notes.append("missing button: " + text_start)
		print("missing button: ", text_start)
		return false
	await tap(b.get_global_rect().get_center())
	await _wait(0.2)
	return true

func dialogue_open() -> Node:
	for c in main.get_children():
		if c.get_script() == preload("res://ui/dialogue.gd"):
			return c
	return null

## Taps through story pages until a page with choices or the end.
func click_through(max_pages: int = 20) -> void:
	for i in range(max_pages):
		var d := dialogue_open()
		if d == null:
			return
		if not d.pages[d.index].get("choices", []).is_empty():
			return
		await tap(Vector2(main.size.x / 2, main.size.y - 120))
		await _wait(0.25)

func map_tap(cell: Vector2i) -> void:
	var adv: Control = main.adventure
	var mv: Control = adv.map
	var view := Rect2(Vector2(40, 90), mv.size - Vector2(80, 180))
	if not view.has_point((Vector2(cell) + Vector2(0.5, 0.5)) * mv.TILE - mv.cam):
		mv.center_on((Vector2(cell) + Vector2(0.5, 0.5)) * mv.TILE, true)
		await _wait(0.1)
	var px: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * mv.TILE - mv.cam
	await tap(mv.get_global_rect().position + px)

## Taps a map tile twice (preview, then walk) and waits for the walk to end.
func walk_to(cell: Vector2i) -> void:
	await map_tap(cell)
	await _wait(0.2)
	var kids := []
	for c in main.get_children():
		kids.append("%s(%s,%s)" % [c.name, c.get_class(), c.visible])
	print("main children: ", kids)
	print("walk_to %s: hero %s, info '%s', dialogue %s, walking %s" % [cell, Game.hero_pos(), main.adventure._info.text, dialogue_open() != null, main.adventure.map.walking])
	await map_tap(cell)
	await _wait(0.3)
	while main.adventure and main.adventure.map.walking:
		await _wait(0.1)
	await _wait(0.4)

func battle_screen() -> Control:
	return main.screen if main.screen and main.screen.has_method("_tap_enemy") else null

func _run() -> void:
	print("playtest start, in tree: ", is_inside_tree())
	await _wait(1.0)
	await shot("title")
	await press("New adventure")
	await _wait(0.4)
	if find_button("Start again"):
		await shot("confirm_new")
		await press("Start again")
		await _wait(0.4)
	await shot("hero_choice")
	await press("Begin as Wren")
	await _wait(0.5)
	await shot("intro_dialogue")
	await click_through()
	await _wait(0.4)
	await shot("map_start")
	await map_tap(Vector2i(6, 7))
	await _wait(0.3)
	await shot("map_path_preview")
	await map_tap(Vector2i(6, 7))
	await _wait(0.3)
	while main.adventure.map.walking:
		await _wait(0.1)
	await _wait(0.5)
	await shot("candle_choice")
	await press("Cast Glimmer")
	await _wait(0.4)
	await shot("candle_memory")
	await click_through()
	# The memory ends with Hester's optional offer to ready the house.
	if find_button("Not now"):
		await shot("home_offer")
		await press("Not now")
	await walk_to(Vector2i(8, 3))
	await shot("guard_confirm")
	await press("Fight")
	await _wait(1.5)
	await shot("battle_start")
	var bs := battle_screen()
	if bs:
		var act: Dictionary = bs.battle.active()
		var enemies: Array = bs.battle.side_alive("enemy")
		if not act.is_empty() and not enemies.is_empty():
			var e: Dictionary = enemies[0]
			var p: Vector2 = bs._px(e["pos"])
			await tap(p)
			await _wait(0.3)
			await shot("battle_preview")
			await tap(p)
			await _wait(3.0)
			await shot("battle_after_first_order")
		await press("Quick combat")
		await press("Quick combat")
		for i in range(60):
			if find_button("Continue") != null:
				break
			await _wait(0.25)
		await shot("battle_result")
		await press("Continue")
	await _wait(0.8)
	await shot("after_battle")
	for i in range(3):
		if main.get_children().any(func(c): return c.has_meta("levelup")):
			await shot("levelup")
			await press("Choose")
		await click_through()
		await _wait(0.3)
	await walk_to(Vector2i(9, 1))
	await _wait(0.4)
	await shot("moth")
	await click_through()
	await _wait(0.5)
	await press("Town")
	await _wait(0.6)
	await shot("town_steward")
	var tabs: TabContainer = main.find_children("*", "TabContainer", true, false)[0]
	tabs.current_tab = 1
	await _wait(0.3)
	await shot("town_buildings")
	await press("Back to the map")
	await _wait(0.3)
	await press("Journal")
	await _wait(0.3)
	await shot("journal")
	print("playtest notes: ", notes)
	print("playtest done")
	get_tree().quit()
