extends Node
## Screenshots of the fixes after the emulator playtest of 0.6.0: the day's
## news below the detour hint after a busy night, the claim toast after a
## camp battle and after a level-up, the Steward card on the morning that
## Hester first waits for a material, and the hint line after a tap on a
## candle clears a planned route, also after a rest.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/r4_playtest_shots_main.gd \
##     -- --out=/tmp/r4_playtest_shots
## It never writes a save.

const TownScreen := preload("res://ui/town_screen.gd")
const Adventure := preload("res://ui/adventure.gd")
const Journey := preload("res://ui/journey.gd")

var out := "user://r4_playtest_shots"
var tag := ""
var game: Node
var holder: Control
var main: Control

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_node("/root/Sound").reduced_motion = true
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://r4_playtest_shots_save.json"
	var vs := get_viewport().get_visible_rect().size
	tag = "%dx%d" % [int(vs.x), int(vs.y)]
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait := 0.6) -> void:
	await _wait(wait)
	for i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/%s_%s.png" % [out, tag, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

## Removes the last screen, and gives a new holder for the next one.
func _clear() -> void:
	if main != null and is_instance_valid(main):
		main.free()
	main = null
	for c in get_children():
		c.free()
	await get_tree().process_frame
	var ground := ColorRect.new()
	ground.color = Color.BLACK
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)

func _new_game(cls := "guardian") -> void:
	game.new_game(cls, 1234)
	game.state["pending_story"] = ""

func _adventure(hero: Vector2i) -> Control:
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	var adv: Control = Adventure.new()
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0
	holder.add_child(adv)
	adv.map.hero_px = adv.map._center(hero)
	adv.map.center_on(adv.map.hero_px, true)
	game.changed.emit()
	await _wait(0.3)
	return adv

func _tap_cell(adv: Control, cell: Vector2i) -> void:
	var mv: Control = adv.map
	var px: Vector2 = mv._center(cell) - mv.cam
	if not Rect2(Vector2(40, 90), mv.size - Vector2(80, 180)).has_point(px):
		mv.center_on(mv._center(cell), true)
		px = mv._center(cell) - mv.cam
	mv._tap(px)

func _run() -> void:
	await _busy_night()
	await _claim_toast()
	await _steward_waits()
	await _cleared_route()
	await _cleared_route_after_a_rest()
	print("done")
	get_tree().quit()

## Item 3 (F04): after a camp on the mill road, the storm spirits come into
## view. The night's news names the building and the hire, then the
## materials, and ends with a whole item or "and more".
func _busy_night() -> void:
	await _clear()
	_new_game()
	game.set_flag("moth")
	game.set_flag("lantern1")
	game.set_flag("companion")
	game.set_flag("bridge_mended")
	game.state["companion"] = "bram"
	game.state["lanterns"] = 2
	game.state["day"] = 5
	game.state["gold"] = 2500
	game.state["town"]["last_day"] = 5
	for site in ["sawmill", "quarry", "foundry"]:
		game.state["done"][site] = true
	game.state["town"]["auto_build"] = true
	game.state["town"]["auto_recruit"] = true
	game.state["town"]["reserve"] = 0
	game.state["hero"]["mp"] = 0
	var adv := await _adventure(Vector2i(22, 8))
	var goal: Vector2i = World.object_by_id("ferryman")["pos"]
	_tap_cell(adv, goal)
	_tap_cell(adv, goal)
	await adv.walk_on()
	await shot("03_detour_with_a_busy_night")

## Item 4 (F05): the claim toast after a camp battle, a second after the map
## shows, and after the level-up that the battle brought.
func _claim_toast() -> void:
	await _clear()
	_new_game()
	game.state["hero"]["pos"] = [21, 15]
	game._reveal_around(Vector2i(21, 15))
	game.state["done"]["foundry_camp"] = true
	game.claim_site("foundry")
	main = load("res://ui/main.gd").new()
	holder.add_child(main)
	await get_tree().process_frame
	main._after_battle({"outcome": "win", "claimed": "foundry"})
	await shot("04a_claim_toast_after_a_battle", 1.0)
	print("toast seconds left: %.1f" % main.adventure._toast_t)
	# A level-up waits: the toast shows after the choice.
	game.state["done"]["quarry_camp"] = true
	game.claim_site("quarry")
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	main._after_battle({"outcome": "win", "claimed": "quarry"})
	await shot("04b_level_up_first", 1.0)
	for c in main.get_children():
		if c.has_meta("levelup") and not c.is_queued_for_deletion():
			await _wait(0.5)
			for b in c.find_children("*", "Button", true, false):
				if String(b.text).begins_with("Choose"):
					b.pressed.emit()
					break
			break
	await shot("04c_claim_toast_after_the_level_up", 1.0)

## Item 5 (F06): Thea with Auto-build on and the reserve at 0 ends days until
## the morning report says that Hester waits. The map shows the report's
## line, and the Steward card names the same building and material.
func _steward_waits() -> void:
	await _clear()
	_new_game("spellcaster")
	game.state["town"]["auto_build"] = true
	game.state["town"]["reserve"] = 0
	var news: Array = []
	for i in range(20):
		news = game.end_day()
		if news.any(func(n): return not Town.parse_waits_news(String(n)).is_empty()):
			break
	var adv := await _adventure(World.START)
	adv._say(Journey.news_summary(news, int(game.state["day"])), "")
	await shot("05a_morning_report_waits")
	await _clear()
	var ts: Control = TownScreen.new()
	ts.at_town = true
	holder.add_child(ts)
	await get_tree().process_frame
	ts.show_page("steward")
	await shot("05b_steward_card_waits", 0.8)

## Item 6 (F07): a route is planned, then a tap on the candle next to the
## hero clears it. The hint line gives its idle words.
func _cleared_route() -> void:
	await _clear()
	_new_game()
	game.state["hero"]["mp"] = 20
	var adv := await _adventure(Vector2i(28, 11))
	_tap_cell(adv, Vector2i(26, 11))
	await shot("06a_route_planned")
	_tap_cell(adv, World.object_by_id("candle_quill")["pos"])
	await shot("06b_after_the_candle_tap")

## Item 6 (F07) after a rest: the hint line shows the route's words with the
## day's news below them. A tap on the candle clears the route, and the hint
## line gives its idle words above the same news.
func _cleared_route_after_a_rest() -> void:
	await _clear()
	_new_game()
	game.state["hero"]["mp"] = 20
	var adv := await _adventure(Vector2i(28, 11))
	_tap_cell(adv, Vector2i(26, 11))
	game.state["hero"]["mp"] = 0
	adv._end_day()
	await shot("06c_route_after_a_rest")
	_tap_cell(adv, World.object_by_id("candle_quill")["pos"])
	await shot("06d_after_the_candle_tap_after_a_rest")
