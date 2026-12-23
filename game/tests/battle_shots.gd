extends SceneTree
## Screenshots of the battle prompts, the Lantern Moths' marks, the Quick
## combat question and the battle results, for review without a phone.
##
## Needs a window, because a headless run draws nothing. From a copy of the
## game folder, with a private HOME:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/battle_shots.gd -- --out=/abs/folder
## Saving is turned off, so a real game's save is untouched.

## Loaded at run time: the autoloads it uses do not exist yet when this script compiles.
var BattleScreen: Script

var out := "user://battle_shots"
var game: Node
var sound: Node
var host: Control
var bs: Control

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	game = root.get_node("Game")
	sound = root.get_node("Sound")
	game.save_enabled = false
	game.save_path = "user://battle_shots_save.json"
	sound.reduced_motion = false
	sound.fast_battles = true
	OS.low_processor_usage_mode = false
	BattleScreen = load("res://ui/battle_screen.gd")
	_run.call_deferred()

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func tap(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await process_frame
	await process_frame

## Opens battle `b` on a screen that fills the window.
func open(b: Battle, id: String) -> void:
	if host:
		host.queue_free()
		await process_frame
	host = Control.new()
	host.theme = load("res://ui/ui.gd").theme()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	bs = BattleScreen.new()
	bs.setup(b, id)
	host.add_child(bs)
	await _wait(0.3)

func until_player_turn() -> void:
	for i in 300:
		if bs._can_act() or bs.battle.outcome != "":
			return
		await _wait(0.05)
	await _wait(0.2)

## A new game at `cls` with the battle `id` begun from its saved checkpoint.
func begin(cls: String, id: String, mana := -1) -> Battle:
	game.new_game(cls, 4242)
	if mana >= 0:
		game.state["hero"]["mana"] = mana
	return game.begin_battle(id)

## Moves stacks to `cells` ({id: cell}) after the battle began, as the tests do.
func place(cells: Dictionary) -> void:
	for id in cells:
		bs.battle.stacks[id]["pos"] = cells[id]
	bs._sync_all()
	bs._refresh_hud()

func _run() -> void:
	await _wait(0.5)
	# Item 3: the first glade turn, a tap out of reach, and the prompt after a spell.
	await open(begin("guardian", "glade_wisps"), "glade_wisps")
	await until_player_turn()
	await shot("03_glade_first_turn")
	var wisp: Dictionary = bs.battle.side_alive("enemy")[0]
	await tap(bs._px(wisp["pos"]))
	await _wait(0.2)
	await shot("03_out_of_reach_tap")
	bs.handle_back()
	bs._command({"t": "spell", "spell": "glimmer", "target": wisp["id"]})
	await until_player_turn()
	await _wait(0.4)
	await shot("03_after_a_spell")
	# Item 10: the Quick combat question.
	bs._quick()
	await _wait(0.2)
	await shot("10_quick_combat_question")
	# Item 15: an attack that kills nobody, over a group of touching stacks.
	var data := {"player": [{"type": "hillrunner", "count": 1}, {"type": "quay_guard", "count": 16}],
		"enemy": [{"type": "storm_spirit", "count": 1}, {"type": "dusk_moth", "count": 5}, {"type": "fog_wisp", "count": 5}, {"type": "coal_sprite", "count": 4}],
		"hero": {"attack": 2, "defense": 2, "power": 1, "mana": 10, "spells": ["glimmer", "ward"]}, "seed": 7, "obstacles": 0}
	var b := Battle.new()
	b.setup(data)
	b.start()
	game.state["battle"] = {}
	await open(b, "harbour_storm")
	place({2: Vector2i(3, 2), 3: Vector2i(3, 1), 4: Vector2i(4, 3), 5: Vector2i(8, 1)})
	await tap(bs._px(Vector2i(3, 2)) + Vector2(-bs.R * 0.5, -bs.R * 0.6))
	await _wait(0.3)
	await shot("15_no_kill_preview_in_a_group")
	bs.handle_back()
	place({2: Vector2i(5, 0), 3: Vector2i(4, 1), 4: Vector2i(5, 1)})
	await tap(bs._px(Vector2i(5, 0)) + Vector2(0, -bs.R * 0.9))
	await _wait(0.3)
	await shot("15_no_kill_preview_on_the_top_row")
	# Item 6: the moths' first turn, their shield after the ward fades, and the defeat advice.
	await open(begin("guardian", "lantern_breakwater"), "lantern_breakwater")
	await until_player_turn()
	while bs.battle.active()["type"] != "moth_swarm" and bs.battle.outcome == "":
		bs._command({"t": "defend"})
		await until_player_turn()
	await _wait(0.6)
	await shot("06_moth_first_turn")
	for s in bs.battle.stacks:
		if s["type"] == "moth_swarm":
			s["ward"] = 0
			bs.disp[s["id"]]["ward"] = 0
			bs.disp[s["id"]]["count"] = 13
	await _wait(0.3)
	await shot("06_moth_shield_gone")
	bs.battle.outcome = "lose"
	bs._show_result()
	await _wait(0.4)
	await shot("06_defeat_advice_with_ward")
	await open(begin("spellcaster", "lantern_breakwater"), "lantern_breakwater")
	await until_player_turn()
	bs.battle.outcome = "lose"
	bs._show_result()
	await _wait(0.4)
	await shot("06_defeat_advice_without_ward")
	# Item 10: a Quick combat win at the market that spends mana.
	await open(begin("guardian", "lantern_market", 10), "lantern_market")
	await until_player_turn()
	bs._quick()
	bs._quick()
	for i in 600:
		if bs._result_panel != null:
			break
		await _wait(0.05)
	await _wait(1.4)
	await shot("10_result_with_mana")
	quit()
