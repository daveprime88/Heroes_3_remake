extends Node
## Renders the Hero page of the town for both heroes, at level 1 and at a high
## level, and saves screenshots. It needs a window, because headless runs do
## not render. Run from the game folder, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/town_hero_shots_main.gd \
##     -- --out=/tmp/hero_shots
## Add --before to skip the looks that the earlier Hero page did not have.
## It never writes a save.

const TownScreen := preload("res://ui/town_screen.gd")
const WATCHDOG := 30.0

var out := "user://hero_shots"
var before := false
var game: Node
var holder: Control
var ts: Control
var tag := ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg == "--before":
			before = true
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://hero_shots_save.json"
	var vs := get_viewport().get_visible_rect().size
	tag = "%dx%d" % [int(vs.x), int(vs.y)]
	_run.call_deferred()

var _waiting := ""
var _since := 0.0

func _process(delta: float) -> void:
	if _waiting == "":
		return
	_since += delta
	if _since > WATCHDOG:
		printerr("hero shots: no frame for %s after %d s" % [_waiting, int(WATCHDOG)])
		_waiting = ""
		get_tree().quit(1)

func shot(name: String, wait: float = 0.8) -> void:
	_waiting = name
	_since = 0.0
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	_waiting = ""
	var img := get_tree().root.get_texture().get_image()
	var path := "%s/%s_%s.png" % [out, tag, name]
	img.save_png(path)
	print("shot ", path, " ", img.get_size())

func _open(cls: String, setup: Callable) -> void:
	if ts:
		ts.queue_free()
		await get_tree().process_frame
	game.new_game(cls, 1234)
	game.state["pending_story"] = ""
	game.state["gold"] = 1500
	setup.call()
	ts = TownScreen.new()
	ts.at_town = true
	holder.add_child(ts)
	ts.show_page("hero")

## Wren late in the adventure: Bram and the moth travel with her, the Lamp
## Study and the Star Library stand, and her level 5 Starfall is now also
## taught in town, so that swap loses nothing.
func _wren_high() -> void:
	game.state["day"] = 18
	game.state["lanterns"] = 2
	for k in ["hall", "market", "inn", "study", "library", "briar", "stables"]:
		Town.restore(game.state["town"], k)
	game.state["hero"]["xp"] = 560
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"},
		{"level": 3, "offers": ["archery", "spell:haste"], "pick": "archery"},
		{"level": 4, "offers": ["defense", "power"], "pick": "defense"},
		{"level": 5, "offers": ["fortune", "spell:starfall"], "pick": "spell:starfall"}]
	game.state["hero"]["artifacts"] = ["compass", "cloak"]
	game.state["hero"]["mana"] = 4
	game.state["companion"] = "bram"
	game.set_flag("moth")

## Thea at the highest level with Odile. The Lamp Study teaches Mend, so the
## level 3 swap to Mend would gain nothing.
func _thea_high() -> void:
	game.state["day"] = 22
	game.state["lanterns"] = 3
	for k in ["hall", "market", "study"]:
		Town.restore(game.state["town"], k)
	game.state["hero"]["xp"] = 1450
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["power", "attack"], "pick": "power"},
		{"level": 3, "offers": ["spell:mend", "fortune"], "pick": "fortune"},
		{"level": 4, "offers": ["knowledge", "logistics"], "pick": "knowledge"},
		{"level": 5, "offers": ["spell:starfall", "archery"], "pick": "spell:starfall"},
		{"level": 6, "offers": ["spell:haste", "defense"], "pick": "defense"},
		{"level": 7, "offers": ["power", "leadership"], "pick": "power"},
		{"level": 8, "offers": ["knowledge", "logistics"], "pick": "logistics"}]
	game.state["hero"]["artifacts"] = ["lamp"]
	game.state["hero"]["mana"] = 30
	game.state["companion"] = "odile"
	game.set_flag("moth")

func _scroll_to(px: int) -> void:
	if ts._scroll != null:
		ts._scroll.scroll_vertical = px

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	add_child(holder)

	await _open("guardian", func(): pass)
	await shot("h01_wren_level1", 1.6)
	_scroll_to(100000)
	await shot("h01b_wren_level1_end")
	await _open("spellcaster", func(): pass)
	await shot("h02_thea_level1", 1.2)

	await _open("guardian", _wren_high)
	await shot("h03_wren_high", 1.2)
	_scroll_to(330)
	await shot("h03b_wren_high_picks")
	_scroll_to(100000)
	await shot("h03c_wren_high_end")
	if not before:
		ts.open_pick(0)
		await shot("h04_swap_attack", 0.8)
		ts.handle_back()
		ts.open_pick(3)
		await shot("h04b_swap_free_gain", 0.8)
		ts.handle_back()
		ts.open_hero()
		await shot("h05_hero_look", 0.8)
		ts.handle_back()
		ts._open_spellbook("starfall")
		await shot("h06_spellbook_at_starfall", 1.0)
		ts.handle_back()
	else:
		ts._open_spellbook()
		await shot("h06_spellbook", 1.0)
		ts.handle_back()

	await _open("spellcaster", _thea_high)
	await shot("h07_thea_high", 1.2)
	_scroll_to(330)
	await shot("h07b_thea_high_picks")
	_scroll_to(800)
	await shot("h07c_thea_high_more")
	_scroll_to(100000)
	await shot("h07d_thea_high_end")
	if not before:
		ts.open_pick(1)
		await shot("h08_swap_gains_nothing", 0.8)
		ts.handle_back()
		ts.open_hero()
		await shot("h09_thea_look", 0.8)
		ts.handle_back()
	print("hero shots done")
	Sound.release_and_quit()
