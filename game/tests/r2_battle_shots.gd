extends Node
## Screenshots for the battle and reward-card review points: a mill fight
## with stacks on both sides, a crowded attack forecast and the four Starfall
## forecasts, level-up cards with spell lines and with Knowledge, the
## families page of the ending, and the defeat panel with help and after
## Android Back. Pass --only=<section> to take one section: mill, forecast,
## levelup, families or defeat.
##
## It needs a window, because a headless run draws nothing. Run from a copy of
## the game folder with a private HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/r2_battle_shots_main.gd -- --out=/tmp/r2_battle
## It never writes a save.

var out := "user://r2_battle_shots"
var only := ""
var game: Node
var host: Control
var bs: Control
var main: Control
var BattleScreen: Script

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
	game.save_path = "user://r2_battle_shots_save.json"
	get_node("/root/Sound").reduced_motion = true
	get_node("/root/Sound").fast_battles = true
	BattleScreen = load("res://ui/battle_screen.gd")
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait := 0.3) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	var vs := get_viewport().get_visible_rect().size
	var path := "%s/%dx%d_%s.png" % [out, int(vs.x), int(vs.y), name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

func _want(section: String) -> bool:
	return only == "" or only == section

func _clear() -> void:
	for n in [host, main]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	host = null
	main = null
	await get_tree().process_frame

## Opens battle `b` for object `id` on a screen that fills the window.
func open(b: Battle, id: String) -> void:
	await _clear()
	host = Control.new()
	host.theme = load("res://ui/ui.gd").theme()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().root.add_child(host)
	bs = BattleScreen.new()
	bs.setup(b, id)
	host.add_child(bs)
	await _wait(0.3)

func until_player_turn() -> void:
	for i in 300:
		if bs._can_act() or bs.battle.outcome != "":
			return
		await _wait(0.05)

## A new game at `cls` with the battle `id` begun, and `garrison` waiting in
## town before it starts. A defeat restores the town from that start.
func begin(cls: String, id: String, garrison := {}, gold := -1) -> Battle:
	game.new_game(cls, 4242)
	game.state["pending_story"] = ""
	game.state["town"]["garrison"] = garrison.duplicate()
	if gold >= 0:
		game.state["gold"] = gold
	return game.begin_battle(id)

## A battle from `data` with no obstacles, begun on the shore.
func made(player: Array, enemy: Array, spells: Array, mana: int) -> Battle:
	game.new_game("spellcaster", 4242)
	var b := Battle.new()
	b.setup({"player": player, "enemy": enemy, "seed": 7, "obstacles": 0,
		"hero": {"attack": 2, "defense": 2, "power": 4, "mana": mana, "spells": spells}})
	b.start()
	game.state["battle"] = {}
	return b

## Moves stacks to `cells` ({id: cell}) after the battle began.
func place(cells: Dictionary) -> void:
	for id in cells:
		bs.battle.stacks[id]["pos"] = cells[id]
	bs._sync_all()
	bs._refresh_hud()

## Makes stack `id` the next to act, as the field shows it.
func make_active(id: int) -> void:
	bs.battle.active_id = id
	bs._refresh_hud()
	bs.queue_redraw()

func _run() -> void:
	await _wait(0.5)
	if _want("mill"):
		await open(begin("guardian", "mill_drakes"), "mill_drakes")
		await until_player_turn()
		await shot("mill_drakes", 0.6)
		await open(begin("guardian", "lantern_mill"), "lantern_mill")
		await until_player_turn()
		await shot("mill_lantern", 0.6)
	if _want("forecast"):
		# Starfall over four enemies in the column at the right, as on the shore.
		var player := [{"type": "quay_guard", "count": 18}, {"type": "briar_scout", "count": 2}, {"type": "moth_swarm", "count": 20}]
		var enemy := [{"type": "storm_spirit", "count": 3}, {"type": "coal_sprite", "count": 10}, {"type": "dusk_moth", "count": 6}, {"type": "fog_wisp", "count": 12}]
		await open(made(player, enemy, ["starfall", "ember"], 30), "lantern_breakwater")
		place({3: Vector2i(10, 0), 4: Vector2i(10, 2), 5: Vector2i(10, 4), 6: Vector2i(10, 6)})
		await until_player_turn()
		bs._pick_spell("starfall")
		await shot("starfall_column")
		# Starfall over a crowd: four enemies that touch, two in the top row.
		bs.handle_back()
		place({3: Vector2i(6, 0), 4: Vector2i(7, 0), 5: Vector2i(6, 1), 6: Vector2i(7, 1)})
		bs._pick_spell("starfall")
		await shot("starfall_crowd")
		bs.handle_back()
		# An attack over a crowd in the top rows, from the guards beside them.
		place({0: Vector2i(5, 1), 3: Vector2i(6, 0), 4: Vector2i(7, 0), 5: Vector2i(6, 1), 6: Vector2i(7, 1)})
		make_active(0)
		await _wait(0.1)
		var target: Dictionary = bs.battle.stack_by_id(3)
		bs._tap(bs._px(target["pos"]))
		await shot("attack_top_row_crowd")
		bs.handle_back()
		# The moths attack a wisp in a crowd at mid-field, with the gold shield.
		place({0: Vector2i(3, 3), 2: Vector2i(8, 3), 3: Vector2i(9, 2), 4: Vector2i(10, 3), 5: Vector2i(9, 4), 6: Vector2i(8, 4)})
		make_active(2)
		await _wait(0.1)
		bs._tap(bs._px(Vector2i(8, 4)))
		await shot("attack_mid_crowd")
		bs.handle_back()
		# The breakwater: the moths with their gold shield beside the enemies.
		await open(begin("spellcaster", "lantern_breakwater"), "lantern_breakwater")
		await until_player_turn()
		var moths := -1
		var foes := []
		for s in bs.battle.stacks:
			if s["type"] == "moth_swarm":
				moths = s["id"]
			elif s["side"] == "enemy":
				foes.append(s["id"])
		var cells := {moths: Vector2i(7, 3)}
		var around := [Vector2i(8, 3), Vector2i(7, 4), Vector2i(8, 2), Vector2i(7, 2), Vector2i(6, 4)]
		for i in mini(foes.size(), around.size()):
			cells[foes[i]] = around[i]
		place(cells)
		bs.battle.hero["spells"] = bs.battle.hero["spells"] + ["starfall"]
		bs.battle.hero["mana"] = 30
		make_active(moths)
		await _wait(0.1)
		bs._tap(bs._px(Vector2i(7, 4)))
		await shot("attack_beside_the_shield")
		bs.handle_back()
		bs._pick_spell("starfall")
		await shot("starfall_beside_the_shield")
		bs.handle_back()
	if _want("levelup"):
		await _levelup_with("power", "spellcaster", ["spell:mend", "spell:ember"], "levelup_power")
		await _levelup_with("knowledge", "spellcaster", [], "levelup_knowledge")
	if _want("families"):
		await _families()
	if _want("defeat"):
		var b := begin("guardian", "glade_wisps", {"quay_guard": 8})
		await open(b, "glade_wisps")
		await until_player_turn()
		bs.battle.outcome = "lose"
		bs._show_result()
		await shot("defeat_help", 0.5)
		bs.handle_back()
		await shot("defeat_after_back", 0.15)
		await _wait(1.2)
		await shot("defeat_after_back_later", 0.1)
		bs._open_help()
		await shot("defeat_help_review", 0.4)
		bs._close_help()
		# Hester would hire with gold: the review names the cost.
		b = begin("guardian", "glade_wisps")
		await open(b, "glade_wisps")
		await until_player_turn()
		bs.battle.outcome = "lose"
		bs._show_result()
		bs._open_help()
		await shot("defeat_hire_review", 0.4)
		bs._close_help()
		# Two kinds wait in town.
		b = begin("guardian", "glade_wisps", {"quay_guard": 8, "briar_scout": 5})
		await open(b, "glade_wisps")
		await until_player_turn()
		bs.battle.outcome = "lose"
		bs._show_result()
		await shot("defeat_help_two_kinds", 0.5)
		# Nothing waits in town and no gold buys help.
		b = begin("guardian", "glade_wisps", {}, 0)
		await open(b, "glade_wisps")
		await until_player_turn()
		bs.battle.outcome = "lose"
		bs._show_result()
		await shot("defeat_no_help", 0.5)
	await _clear()
	print("r2 battle shots done")
	get_tree().quit()

## Opens the level-up page on the map with a choice of `want`, for a hero of
## `cls` who knows `spells`. It tries seeds until the offers include `want`.
func _levelup_with(want: String, cls: String, spells: Array, name: String) -> void:
	for seed in range(1, 400):
		game.new_game(cls, seed)
		game.state["pending_story"] = ""
		var picks := []
		var level := 2
		for sp in spells:
			picks.append({"level": level, "offers": [sp, "attack"], "pick": sp})
			level += 1
		game.state["hero"]["picks"] = picks
		game.state["hero"]["xp"] = Progression.LEVEL_XP[level - 1]
		game.state["hero"]["mana"] = 4
		if want in Progression.offers(game.state, level):
			break
	await _clear()
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	main.show_adventure()
	await shot(name, 1.0)

func _families() -> void:
	await _clear()
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	for f in ["moth", "lantern1", "lantern2", "lantern3", "ferryman", "memory_candle_steps", "memory_candle_morrow"]:
		game.set_flag(f)
	game.state["lanterns"] = 3
	game.state["companion"] = "bram"
	game.state["homes"] = {"candle_steps": true, "candle_morrow": true}
	game.state["ending"] = "flotilla"
	game.state["pending_story"] = "ending"
	game.state["hero"]["pos"] = [34, 6]
	for c in [Vector2i(34, 6), Vector2i(33, 2), Vector2i(30, 4), Vector2i(30, 9), Vector2i(30, 12)]:
		game._reveal_around(c)
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	main.show_adventure()
	await _wait(0.4)
	main._ending_sequence()
	await _wait(1.0)
	var d: Control = null
	for c in main.get_children():
		if c.get_script() == preload("res://ui/dialogue.gd") and not c.is_queued_for_deletion():
			d = c
	if d == null:
		print("no dialogue for the families page")
		return
	for i in 12:
		d.index = i
		d._show()
		if not d.find_children("Family_*", "HBoxContainer", true, false).is_empty():
			break
	await shot("families", 1.0)
