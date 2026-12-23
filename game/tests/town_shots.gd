extends Node
## Renders the town screen in set states and saves screenshots, so a reviewer
## can check the painting, the panel and the restored lights without playing.
##
## It needs a window, because headless runs do not render. Run from the game
## folder at each landscape size, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/town_shots_main.gd \
##     -- --out=/tmp/town_shots
## Add --still to render with reduced motion. Add --inset=left,top,right,bottom
## to shrink the screen the way Android safe margins do. Add --only=steward,
## --only=troops, --only=hero or --only=digits to take only those pictures.
## It never writes a save.
##
## A run that waits more than WATCHDOG seconds for one picture asks the
## renderer to draw once more. If that frame does not come within WATCHDOG
## seconds either, the run stops with exit code 1 and names the picture, so a
## hidden or sleeping window cannot hang it.

const TownScreen := preload("res://ui/town_screen.gd")
const WATCHDOG := 30.0

var out := "user://town_shots"
var game: Node
var holder: Control
var ts: Control
var tag := ""
var inset := Vector4.ZERO
var only := ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--only="):
			only = arg.substr(7)
		if arg.begins_with("--inset="):
			var p := arg.substr(8).split(",")
			inset = Vector4(float(p[0]), float(p[1]), float(p[2]), float(p[3]))
		if arg == "--still":
			get_node("/root/Sound").reduced_motion = true
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	# With vsync on, a window that macOS hides or puts to sleep can stop
	# presenting frames, and frame_post_draw then never arrives.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://town_shots_save.json"
	var vs := get_viewport().get_visible_rect().size
	tag = "%dx%d" % [int(vs.x - inset.x - inset.z), int(vs.y - inset.y - inset.w)]
	if inset != Vector4.ZERO:
		tag += "_inset"

	_run.call_deferred()

func _open(at_town: bool, at_post: bool, setup: Callable) -> void:
	if ts:
		ts.queue_free()
		await get_tree().process_frame
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	setup.call()
	ts = TownScreen.new()
	ts.at_town = at_town
	ts.at_post = at_post
	holder.add_child(ts)

var _waiting := ""
var _since := 0.0
var _retried := false

func _process(delta: float) -> void:
	if _waiting == "":
		return
	_since += delta
	if _since > WATCHDOG and not _retried:
		printerr("town shots: no frame for %s after %d s, drawing again" % [_waiting, int(WATCHDOG)])
		_retried = true
		_since = 0.0
		DisplayServer.window_move_to_foreground()
		RenderingServer.force_draw()
	elif _since > WATCHDOG:
		printerr("town shots: no frame for %s after %d s" % [_waiting, int(2 * WATCHDOG)])
		_waiting = ""
		get_tree().quit(1)

func shot(name: String, wait: float = 1.2) -> void:
	_waiting = name
	_since = 0.0
	_retried = false
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	_waiting = ""
	var img := get_tree().root.get_texture().get_image()
	var path := "%s/%s_%s.png" % [out, tag, name]
	img.save_png(path)
	print("shot ", path, " ", img.get_size())

## Day one: nothing restored but the barracks.
func _start() -> void:
	game.state["gold"] = 1500

## The end of the adventure: every lantern, building and family home.
func _restored() -> void:
	game.state["day"] = 24
	game.state["town"]["last_day"] = 24
	game.state["gold"] = 4200
	game.state["lanterns"] = 3
	game.state["mines"] = 1
	for k in Town.BUILDINGS:
		Town.restore(game.state["town"], k)
	game.state["homes"] = {"candle_steps": true, "candle_pell": true, "candle_quill": true, "candle_morrow": true}
	game.state["town"]["garrison"] = {"quay_guard": 12, "briar_scout": 8, "hillrunner": 4, "bell_warden": 2}
	game.state["town"]["pool"] = {"quay_guard": 6, "briar_scout": 4, "hillrunner": 2, "bell_warden": 1}
	game.state["hero"]["xp"] = 500
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"},
		{"level": 3, "offers": ["spell:haste", "fortune"], "pick": "spell:haste"},
		{"level": 4, "offers": ["power", "defense"], "pick": "power"},
		{"level": 5, "offers": ["spell:starfall", "knowledge"], "pick": "spell:starfall"}]
	game.state["hero"]["artifacts"] = ["compass"]

## Midway: the first lantern lit, a few buildings and one home.
func _midway() -> void:
	game.state["day"] = 9
	game.state["town"]["last_day"] = 9
	game.state["gold"] = 1200
	game.state["lanterns"] = 1
	for k in ["hall", "market", "inn"]:
		Town.restore(game.state["town"], k)
	game.state["homes"] = {"candle_steps": true}
	game.state["town"]["garrison"] = {"quay_guard": 8}

## Several dwellings with recruits ready and a few guards in the garrison.
func _several() -> void:
	game.state["day"] = 9
	game.state["town"]["last_day"] = 9
	game.state["gold"] = 2500
	for k in ["hall", "briar", "stables"]:
		Town.restore(game.state["town"], k)
	game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 6, "hillrunner": 4}
	game.state["town"]["garrison"] = {"quay_guard": 4}

## Keep in town holds half, and nobody waits in the garrison yet.
func _several_kept() -> void:
	_several()
	game.state["town"]["keep"] = "half"
	game.state["town"]["garrison"] = {}

## Every dwelling is empty until the next week.
func _several_none_ready() -> void:
	_several()
	game.state["town"]["pool"] = {}
	game.state["town"]["garrison"] = {}

## The army has seven groups, so a new kind cannot join it.
func _army_full() -> void:
	_restored()
	game.state["army"] = [{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5},
		{"type": "hillrunner", "count": 3}, {"type": "moth_swarm", "count": 6}, {"type": "quay_guard", "count": 4},
		{"type": "briar_scout", "count": 2}, {"type": "hillrunner", "count": 1}]
	game.state["town"]["garrison"] = {"bell_warden": 2, "quay_guard": 6}

## The Troops tab in each state that changes what it shows.
func _troops_shots() -> void:
	for gold in [1500, 700, 100, 40]:
		await _open(true, false, func(): game.state["gold"] = gold)
		ts.show_page("troops")
		await shot("10_troops_day1_%d_gold" % gold, 1.0)
	await _open(true, false, _several)
	ts.show_page("troops")
	await shot("11_troops_several", 1.0)
	ts._scroll.scroll_vertical = 100000
	await shot("11a_troops_several_end", 0.5)
	ts._hire_some("briar_scout", 3, true)
	await shot("11b_troops_after_hire", 0.6)
	ts._scroll.scroll_vertical = 100000
	await shot("11c_troops_after_hire_end", 0.5)
	ts.open_hire_picker("hillrunner")
	await shot("11d_troops_picker", 0.5)
	ts.handle_back()
	ts.open_unit("briar_scout")
	await shot("11e_troops_unit_look", 0.5)
	ts.handle_back()
	await _open(true, false, _several_kept)
	ts.show_page("troops")
	ts._hire_some("quay_guard", 1, true)
	await shot("12_troops_kept_hire", 0.8)
	await _open(false, false, _several)
	ts.show_page("troops")
	await shot("13_troops_away_from_town", 0.8)
	await _open(true, false, _several_none_ready)
	ts.show_page("troops")
	await shot("14_troops_none_ready", 0.8)
	await _open(true, false, _army_full)
	ts.show_page("troops")
	await shot("15_troops_army_full", 0.8)
	await _open(true, false, func():
		_several()
		game.state["town"]["keep"] = "quarter"
		game.state["town"]["garrison"] = {"quay_guard": 8, "briar_scout": 5})
	ts.show_page("troops")
	await shot("16_troops_keep_quarter", 0.8)
	ts._hire_some("briar_scout", 3, true)
	await shot("16a_troops_keep_after_hire", 0.8)

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_left = inset.x
	holder.offset_top = inset.y
	holder.offset_right = -inset.z
	holder.offset_bottom = -inset.w
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	add_child(holder)

	if only == "steward":
		await _steward_shots()
		print("town shots done")
		Sound.release_and_quit()
		return
	if only == "troops":
		await _troops_shots()
		print("town shots done")
		Sound.release_and_quit()
		return
	if only == "hero":
		await _hero_shots()
		print("town shots done")
		Sound.release_and_quit()
		return
	if only == "digits":
		await _digits_shot()
		print("town shots done")
		Sound.release_and_quit()
		return

	await _open(false, false, _start)
	await shot("01_start_steward", 2.0)
	ts.show_page("buildings")
	await shot("02a_start_buildings_top")
	ts.focus_building("inn")
	await shot("02_start_buildings")
	ts._scroll.scroll_vertical = 100000
	await shot("02b_start_buildings_waiting", 0.5)
	ts.open_building("hall")
	await shot("02c_closer_look_ready", 0.5)
	ts.open_building("belltower")
	await shot("02d_closer_look_locked", 0.5)
	ts.open_building("forge")
	await shot("02e_closer_look_short", 0.5)
	ts.handle_back()
	game.state["gold"] = 1200
	ts.request_build("inn")
	await shot("03_reserve_question", 0.6)
	ts.handle_back()
	ts.show_page("troops")
	await shot("03b_start_troops", 0.6)
	ts.show_page("hero")
	await shot("03c_start_hero", 0.6)

	await _open(true, false, _midway)
	await shot("04_midway_steward", 2.0)
	game.state["town"]["auto_build"] = true
	game.state["town"]["auto_recruit"] = true
	ts.show_page("steward")
	await shot("04b_midway_steward_auto", 1.0)
	ts.show_page("buildings")
	await shot("04c_midway_buildings", 0.6)
	ts.open_building("market")
	await shot("04d_closer_look_built", 0.5)
	ts.open_building("briar")
	await shot("04e_closer_look_dwelling", 0.5)
	ts._dialog.find_child("Benefit", true, false).get_node("Unit").tapped.emit("briar_scout")
	await shot("04f_unit_look_from_building", 0.5)
	ts.handle_back()
	await shot("04g_back_to_the_building", 0.5)
	ts.handle_back()
	ts._scroll.scroll_vertical = 100000
	await shot("04h_midway_buildings_end", 0.5)

	await _open(true, false, _restored)
	await shot("05_restored_steward", 2.0)
	ts.show_page("troops")
	await shot("06_restored_troops")
	ts.open_unit("bell_warden")
	await shot("06a_unit_look", 0.5)
	ts.handle_back()
	ts._scroll.scroll_vertical = 100000
	await shot("06b_restored_troops_send", 0.5)
	ts.show_page("hero")
	await shot("07_restored_hero")
	ts._scroll.scroll_vertical = 100000
	await shot("07a_restored_hero_scrolled", 0.5)
	ts.open_unit("quay_guard", 14)
	await shot("07c_hero_unit_look", 0.5)
	ts.handle_back()
	ts._open_spellbook()
	await shot("07b_restored_spellbook", 0.5)
	ts.handle_back()
	ts.show_page("buildings")
	await shot("08_restored_buildings")
	ts._scroll.scroll_vertical = 100000
	await shot("08a_restored_buildings_end", 0.5)
	ts.open_building("library")
	await shot("08b_closer_look_spells", 0.5)
	ts.handle_back()
	# Large counts: exact numbers in the tiles and a long count in the picker.
	await _open(true, false, func():
		_restored()
		game.state["gold"] = 90000
		game.state["town"]["pool"] = {"quay_guard": 1234, "briar_scout": 4}
		game.state["army"] = [{"type": "quay_guard", "count": 1049}, {"type": "briar_scout", "count": 15100}, {"type": "hillrunner", "count": 7}])
	ts.show_page("troops")
	await shot("09_big_counts_troops", 1.0)
	ts.open_hire_picker("quay_guard")
	await shot("09a_big_counts_picker", 0.5)
	ts.handle_back()
	ts._scroll.scroll_vertical = 100000
	await shot("09b_big_counts_army", 0.5)
	await _steward_shots()
	await _troops_shots()
	await _hero_shots()
	print("town shots done")
	Sound.release_and_quit()

## The Hero page in the states that change its choice cards: level 1, three
## level-ups earned and none chosen, and the same choice taken at two levels.
func _hero_shots() -> void:
	await _open(true, false, _start)
	ts.show_page("hero")
	ts._reveal(ts._scroll.find_child("FirstPick", true, false))
	await shot("h01_level1_end", 1.0)
	await _open(true, false, func(): game.state["hero"]["xp"] = 300)
	ts.show_page("hero")
	ts._reveal(ts._scroll.find_child("WaitingPick", true, false))
	await shot("h02_levels_waiting", 1.0)
	ts.open_waiting()
	await shot("h02a_waiting_look", 0.8)
	ts.handle_back()
	await _open(true, false, func():
		game.state["hero"]["xp"] = 300
		game.state["hero"]["picks"] = [
			{"level": 2, "offers": ["attack", "power"], "pick": "attack"},
			{"level": 3, "offers": ["defense", "attack"], "pick": "attack"},
			{"level": 4, "offers": ["attack", "fortune"], "pick": "attack"}])
	ts.show_page("hero")
	ts._reveal(ts._scroll.find_child("Picks", true, false))
	await shot("h03_same_choice_three_times", 1.0)
	ts.open_pick(1)
	await shot("h03a_same_choice_look", 0.8)
	ts.handle_back()

## Level-up cards as the level-up panel shows them, so a reviewer can read
## every digit of the figure typeface: Archery "0 → 1", Knowledge "10 → 20",
## and a third card whose figure is set to the ten digits.
func _digits_shot() -> void:
	const Card := preload("res://ui/upgrade_card.gd")
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	var row := UI.hbox(16)
	row.add_child(Card.build(game.state, "archery", func(): pass))
	row.add_child(Card.build(game.state, "knowledge", func(): pass))
	var all := Card.build(game.state, "attack", func(): pass)
	all.find_child("Figure", true, false).text = "0 1 2 3 4 5 6 7 8 9"
	row.add_child(all)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(row)
	holder.add_child(c)
	await shot("digits", 1.0)
	c.queue_free()

## The steward page in the states a player meets: day one with enough gold
## and with little, each job on, a busy town and a finished one. The help
## panel behind "?" follows the day-one and busy states.
func _steward_shots() -> void:
	await _open(false, false, _start)
	await shot("s01_day1", 2.0)
	if ts.has_method("open_steward_help"):
		ts.open_steward_help()
		await shot("s01a_day1_help", 0.6)
		ts.handle_back()
	await _open(false, false, func(): game.state["gold"] = 300)
	await shot("s02_day1_little_gold", 1.5)
	await _open(false, false, func():
		game.state["gold"] = 1500
		game.state["town"]["auto_recruit"] = true)
	await shot("s03_auto_hire", 1.5)
	await _open(true, false, func():
		_midway()
		game.state["town"]["pool"] = {"quay_guard": 8}
		game.state["town"]["auto_build"] = true
		game.state["town"]["auto_recruit"] = true
		game.state["town"]["auto_send"] = true)
	await shot("s04_midway_all_jobs", 1.5)
	if ts.has_method("open_steward_help"):
		ts.open_steward_help()
		await shot("s04a_midway_help", 0.6)
		ts.handle_back()
	await _open(true, false, func():
		_midway()
		game.state["gold"] = 0
		game.state["town"]["reserve"] = 2000
		game.state["town"]["plan"] = "defence"
		game.state["town"]["auto_build"] = true)
	await shot("s05_build_waits_for_gold", 1.5)
	await _open(true, false, func():
		_restored()
		game.set_flag("ferryman")
		game.state["town"]["auto_build"] = true
		game.state["town"]["auto_recruit"] = true)
	await shot("s06_restored_all_built", 1.5)
