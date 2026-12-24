extends Node
## Screenshots of the open points closed after the 0.5.0 playtests: the
## mill's battlefield, close stacks around the Lantern Moths, the first
## lantern moment, the sidebar at the ending and a level-up that waits there.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example at the Pixel 6a size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/open_points_shots_main.gd \
##     -- --out=/tmp/open_points_shots --tag=1600
## `--cutout=left` or `--cutout=right` adds a simulated display cutout. It
## never writes a save.

const BattleScreen := preload("res://ui/battle_screen.gd")

var out := "user://open_points_shots"
var tag := ""
var cutout := ""
var game: Node
var host: Control
var bs: Control
var main: Control

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--tag="):
			tag = arg.substr(6)
		if arg.begins_with("--cutout="):
			cutout = arg.substr(9)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://open_points_shots_save.json"
	get_node("/root/Sound").fast_battles = true
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var file := "%s/%s%s.png" % [out, name, ("_" + tag) if tag != "" else ""]
	get_viewport().get_texture().get_image().save_png(file)
	print("shot ", file)

## Opens battle `b` on a screen that fills the window, inside the safe area
## that a simulated cutout leaves.
func open(b: Battle, id: String) -> void:
	if host:
		host.queue_free()
		await get_tree().process_frame
	host = Control.new()
	host.theme = load("res://ui/ui.gd").theme()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if cutout == "left":
		host.offset_left = 80
	elif cutout == "right":
		host.offset_right = -80
	add_child(host)
	bs = BattleScreen.new()
	bs.setup(b, id)
	host.add_child(bs)
	await _wait(0.4)

func until_player_turn() -> void:
	for i in 300:
		if bs._can_act() or bs.battle.outcome != "":
			return
		await _wait(0.05)
	await _wait(0.2)

func begin(cls: String, id: String) -> Battle:
	game.new_game(cls, 4242)
	return game.begin_battle(id)

## Moves stacks to `cells` ({id: cell}), as the tests do.
func place(cells: Dictionary) -> void:
	for id in cells:
		bs.battle.stacks[id]["pos"] = cells[id]
	bs._sync_all()
	bs._refresh_hud()

func _run() -> void:
	await _wait(0.5)
	# F22: the glade, the mill road and the mill lantern.
	for id in ["glade_wisps", "mill_drakes", "lantern_mill", "bridge_sentries"]:
		await open(begin("guardian", id), id)
		await until_player_turn()
		await _wait(0.3)
		await shot("f22_" + id)
	# F21: enemies close round the Lantern Moths at the breakwater.
	await open(begin("spellcaster", "lantern_breakwater"), "lantern_breakwater")
	await until_player_turn()
	var moth := -1
	var foes: Array = []
	for s in bs.battle.stacks:
		if s["type"] == "moth_swarm":
			moth = s["id"]
		elif s["side"] == "enemy":
			foes.append(s["id"])
	var centre := Vector2i(6, 3)
	var cells := {moth: centre}
	var around: Array = Hex.neighbors(centre)
	for i in foes.size():
		cells[foes[i]] = around[i]
	cells[0] = Vector2i(2, 2)
	cells[1] = Vector2i(2, 4)
	cells[2] = Vector2i(5, 1)
	bs.battle.obstacles = {}
	place(cells)
	await _wait(0.4)
	await shot("f21_moths_ringed")
	cells = {moth: Vector2i(6, 4), foes[0]: Vector2i(6, 3), foes[1]: Vector2i(7, 4), foes[2]: Vector2i(6, 5), foes[3]: Vector2i(5, 4)}
	place(cells)
	await _wait(0.4)
	await shot("f21_moths_column")
	if host:
		host.queue_free()
		host = null
	await _first_lantern_moment()
	await _ending()
	Sound.release_and_quit()

## A fresh game on the main screen, inside the safe area of the cutout.
func _fresh(cls: String, seed_value: int) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	game.new_game(cls, seed_value)
	game.state["pending_story"] = ""
	main = load("res://ui/main.gd").new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if cutout == "left":
		main.offset_left = 80
	elif cutout == "right":
		main.offset_right = -80
	add_child(main)

## The map while the first lantern is lit after the market battle: the goal
## bar and the hint line wait until the scene after it.
func _first_lantern_moment() -> void:
	await _fresh("guardian", 1234)
	game.set_flag("moth")
	for id in ["glade_wisps", "candle_steps"]:
		game.state["done"][id] = true
	game.state["hero"]["pos"] = [10, 18]
	game._reveal_around(Vector2i(10, 18))
	main.show_adventure()
	await _wait(0.6)
	main.start_battle("lantern_market")
	await _wait(0.3)
	var b: Control = main.screen
	for s in b.battle.stacks:
		if s["side"] == "enemy":
			s["count"] = 0
	b.battle.outcome = "win"
	b._show_result()
	await _wait(1.3)
	main._after_battle(b._res)
	await _wait(0.7)
	await shot("first_lantern_moment")

## The ending: the map's sidebar with every candle gold, one memory seen, and
## the homecoming page with a level-up that waits beside View hero.
func _ending() -> void:
	await _fresh("guardian", 99)
	game.state["lanterns"] = 3
	game.state["ending"] = "beacon"
	game.state["battles_won"] = 6
	game.set_flag("memory_candle_steps")
	game.state["hero"]["xp"] = 720
	main.show_adventure()
	await _wait(0.8)
	await shot("ending_sidebar_candles")
	main.show_ending()
	await _wait(0.8)
	await shot("ending_level_up_waiting")
