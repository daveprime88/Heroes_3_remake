extends SceneTree
## Captures screenshots and short frame sequences of the battle screen, so a
## developer can review the fight's look and timing without a phone.
##
## Needs a window, because a headless run draws nothing. From the game folder:
##   Godot --audio-driver Dummy --rendering-method gl_compatibility \
##     --resolution 1600x720 --script res://tests/battle_capture.gd -- \
##     --out=/tmp/battle --battle=lantern_breakwater [--reduced]
## Saving is turned off, so a real game's save is untouched. The battle uses a
## fixed seed, so two runs with the same arguments capture the same fight.

## Loaded at run time: the autoloads it uses do not exist yet when this script compiles.
var BattleScreen: Script

var out := "user://battle_capture"
var object_id := "lantern_breakwater"
var reduced := false
var bs: Control
var game: Node
var sound: Node

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--battle="):
			object_id = arg.substr(9)
		elif arg == "--reduced":
			reduced = true
	DirAccess.make_dir_recursive_absolute(out)
	game = root.get_node("Game")
	sound = root.get_node("Sound")
	game.save_enabled = false
	game.save_path = "user://battle_capture_save.json"
	sound.reduced_motion = reduced
	sound.fast_battles = false
	# Low-processor mode draws only on request, which would stall the captures.
	OS.low_processor_usage_mode = false
	game.new_game("spellcaster", 4242)
	game.state["army"] = [{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 9},
		{"type": "hillrunner", "count": 4}, {"type": "bell_warden", "count": 2}]
	var b: Battle = game.begin_battle(object_id)
	# Every spell, so the capture can show each one.
	b.hero["spells"] = ["glimmer", "ember", "mend", "ward", "haste", "starfall"]
	b.hero["mana"] = 60
	b.hero["power"] = 2
	var host := Control.new()
	host.theme = load("res://ui/ui.gd").theme()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	BattleScreen = load("res://ui/battle_screen.gd")
	bs = BattleScreen.new()
	bs.setup(b, object_id)
	host.add_child(bs)
	_run.call_deferred()

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func shot(name: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("shot ", name)
	return img

## Saves `n` frames taken every `step` seconds as one contact sheet.
func sequence(name: String, n: int, step: float) -> void:
	var frames: Array[Image] = []
	for i in n:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("%s/%s_%02d.png" % [out, name, i])
		frames.append(img)
		await _wait(step)
	var w := frames[0].get_width() / 2
	var h := frames[0].get_height() / 2
	var cols := 4
	var sheet := Image.create(w * cols, h * int(ceil(n / float(cols))), false, frames[0].get_format())
	for i in n:
		var f := frames[i]
		f.resize(w, h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(f, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png("%s/%s.png" % [out, name])
	print("sequence ", name)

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

func until_player_turn() -> void:
	for i in 200:
		if bs._can_act() or bs.battle.outcome != "":
			return
		await _wait(0.05)

## The empty reachable hex nearest to the enemy line, for a move preview.
func forward_cell() -> Vector2i:
	var act: Dictionary = bs.battle.active()
	var best := Vector2i(-1, -1)
	for c in bs.battle.reach(act):
		if c != act["pos"] and bs.battle.stack_at(c).is_empty() and (best.x < 0 or c.x > best.x):
			best = c
	return best

func melee_target() -> Dictionary:
	var act: Dictionary = bs.battle.active()
	var reach: Dictionary = bs.battle.reach(act)
	for e in bs.battle.enemies_of(act):
		for n in Hex.neighbors(e["pos"]):
			if n == act["pos"] or reach.has(n):
				return e
	return {}

func press(text: String) -> void:
	for n in bs.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and (n.text.begins_with(text) or n.accessibility_name == text) and not n.disabled:
			await tap(n.get_global_rect().get_center())
			await _wait(0.15)
			return
	print("missing button ", text)

func _run() -> void:
	await _wait(0.6)
	await until_player_turn()
	await shot("01_turn")
	var cell := forward_cell()
	if cell.x >= 0:
		await tap(bs._px(cell))
		await _wait(0.2)
		await shot("02_move_preview")
		await tap(bs._px(cell))
		await sequence("03_move_sequence", 8, 0.06)
	await until_player_turn()
	# Spells: the spellbook, Ember Bolt's targeting and its flight.
	await press("Spells")
	await _wait(0.3)
	await shot("04_spellbook")
	await press("Ember Bolt")
	await _wait(0.2)
	await shot("05_spell_targets")
	var enemies: Array = bs.battle.side_alive("enemy")
	if not enemies.is_empty():
		var p: Vector2 = bs._px(enemies[0]["pos"])
		await tap(p)
		await _wait(0.2)
		await shot("06_spell_preview")
		await tap(p)
		await sequence("07_ember_sequence", 12, 0.06)
	# Play turns until the capture has a melee blow, a shot, an enemy turn,
	# a skip and Starfall. Stacks with nothing in reach walk forward.
	var got := {}
	for turn in 40:
		await until_player_turn()
		if bs.battle.outcome != "" or got.size() >= 5:
			break
		var act: Dictionary = bs.battle.active()
		var melee := melee_target()
		if not got.has("starfall") and bs.battle.round_no >= 2 and bs.battle.can_cast("starfall"):
			got["starfall"] = true
			await press("Spells")
			await _wait(0.3)
			await shot("08_spellbook_round2")
			await press("Starfall")
			await shot("08b_starfall_preview")
			await tap(bs._px(bs.battle.side_alive("enemy")[0]["pos"]))
			await sequence("09_starfall_sequence", 16, 0.05)
		elif bs.battle.can_shoot(act) and not got.has("shot"):
			got["shot"] = true
			var p: Vector2 = bs._px(bs.battle.side_alive("enemy")[0]["pos"])
			await tap(p)
			await _wait(0.25)
			await shot("10_shot_preview")
			await tap(p)
			await sequence("11_shot_sequence", 12, 0.05)
		elif not melee.is_empty():
			var p: Vector2 = bs._px(melee["pos"])
			await tap(p)
			await _wait(0.25)
			if not got.has("melee"):
				got["melee"] = true
				await shot("12_melee_preview")
				await tap(p)
				await sequence("13_melee_sequence", 16, 0.05)
			else:
				await tap(p)
		elif bs.battle.can_shoot(act):
			var p: Vector2 = bs._px(bs.battle.side_alive("enemy")[0]["pos"])
			await tap(p)
			await tap(p)
		else:
			var step := forward_cell()
			if step.x >= 0:
				await tap(bs._px(step))
				await tap(bs._px(step))
			else:
				await press("Defend")
		await _wait(0.05)
		if bs._playing and not got.has("enemy"):
			got["enemy"] = true
			await sequence("14_enemy_turn_sequence", 12, 0.06)
		elif bs._playing and not got.has("skip"):
			# A tap during the enemy's moves skips to the next decision and gives no order.
			got["skip"] = true
			var before: int = bs.battle.commands.size()
			await tap(Vector2(bs.size.x / 2, bs.size.y / 2))
			await _wait(0.05)
			print("skip check: playing=%s commands before=%d after=%d" % [bs._playing, before, bs.battle.commands.size()])
			await shot("15_after_skip")
	print("captured: ", got.keys())
	await until_player_turn()
	await shot("16_midfight")
	if bs.battle.outcome == "":
		await press("Quick combat")
		await press("Quick combat")
	for i in 400:
		if bs._result_shown:
			break
		await _wait(0.05)
	await _wait(0.6)
	await shot("17_result")
	print("capture done: outcome=%s rounds=%d" % [bs.battle.outcome, bs.battle.round_no])
	await root.get_node("Sound").release()
	quit()
