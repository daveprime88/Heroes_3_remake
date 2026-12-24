extends "res://tests/test_case.gd"
## The battle screen's input rules, driven without a window. Taps go through
## _gui_input() exactly as a touch would. Animations never advance here, so a
## tap during playback always finds the screen still playing.

var BattleScreen: Script = load("res://ui/battle_screen.gd")
var XpBar: Script = load("res://ui/xp_bar.gd")
var Pictures: Script = load("res://ui/result_pictures.gd")
var BookChecks: Script = load("res://tests/book_checks.gd")

func _data(player: Array, enemy: Array) -> Dictionary:
	return {
		"player": player, "enemy": enemy,
		"hero": {"attack": 1, "defense": 1, "power": 2, "mana": 30, "luck": 0, "morale": 0,
			"spells": ["glimmer", "ember", "mend", "starfall"]},
		"seed": 21, "obstacles": 0,
	}

## A started battle on a screen in the tree. `moves` places stacks by id
## before the first round, so a test can put an enemy within reach.
func _screen(data: Dictionary, moves: Dictionary = {}) -> Control:
	var b := Battle.new()
	b.setup(data)
	for id in moves:
		b.stacks[id]["pos"] = moves[id]
	b.start()
	var bs: Control = BattleScreen.new()
	bs.setup(b, "glade_wisps")
	bs.size = Vector2(1600, 720)
	game.get_tree().root.add_child(bs)
	bs._layout()
	_finish(bs)
	return bs

func _press(bs: Control, pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	bs._gui_input(e)

func _tap(bs: Control, pos: Vector2) -> void:
	_press(bs, pos, true)
	_press(bs, pos, false)

## Skips any playback, the way a player's tap would.
func _finish(bs: Control) -> void:
	if bs._playing:
		_tap(bs, Vector2(10, 10))

func _close(bs: Control) -> void:
	game.get_tree().root.remove_child(bs)
	bs.free()

func test_tap_during_playback_skips_and_gives_no_order() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}]))
	check(bs._can_act(), "the player decides first")
	bs._command({"t": "defend"})
	var enemy: Dictionary = bs.battle.side_alive("enemy")[0]
	var before: int = bs.battle.commands.size()
	check(bs._playing, "the enemy's turn is playing")
	# The tap lands on the enemy, where a second tap would otherwise attack.
	_tap(bs, bs._px(enemy["pos"]))
	check(not bs._playing, "a tap finishes the playback")
	eq(bs.battle.commands.size(), before, "commands after a skipping tap")
	eq(bs.sel_kind, "", "selection after a skipping tap")
	_close(bs)

func test_attack_needs_two_taps_and_preview_matches_rules() -> void:
	var data := _data([{"type": "hillrunner", "count": 4}], [{"type": "fog_wisp", "count": 30}])
	var bs := _screen(data, {1: Vector2i(4, 3)})
	var act: Dictionary = bs.battle.active()
	var enemy: Dictionary = bs.battle.stack_by_id(1)
	var p: Vector2 = bs._px(enemy["pos"])
	_tap(bs, p)
	eq(bs.battle.commands.size(), 0, "commands after the first tap")
	eq(bs.sel_kind, "attack", "the first tap previews an attack")
	var expect: Dictionary = bs.battle.preview(act["id"], enemy["id"], bs.sel_cell, "melee")
	eq(bs._pv["text"], bs._kill_label(expect, enemy), "kill label on the field")
	check(String(bs._pv.get("react", "")).begins_with("Counter"), "a surviving wisp shows its counter-strike")
	_tap(bs, p)
	eq(bs.battle.commands.size(), 1, "commands after the second tap")
	eq(bs.battle.commands[0]["t"], "attack", "the confirmed order")
	_close(bs)

func test_preview_never_promises_a_counter_from_a_target_that_falls() -> void:
	var data := _data([{"type": "hillrunner", "count": 20}], [{"type": "fog_wisp", "count": 1}])
	var bs := _screen(data, {1: Vector2i(4, 3)})
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	eq(bs._pv["text"], "Defeated", "label for a certain kill")
	eq(bs._pv.get("react", ""), "", "counter label for a certain kill")
	check(bs._info.text.contains("cannot strike back"), "hint says it cannot strike back: " + bs._info.text)
	_close(bs)

func test_shot_preview_has_no_counter_strike() -> void:
	var bs := _screen(_data([{"type": "briar_scout", "count": 6}], [{"type": "fog_wisp", "count": 10}]))
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	eq(bs.sel_kind, "shoot", "a shooter previews a shot")
	eq(bs._pv.get("react", ""), "", "counter label for a shot")
	check(bs._info.text.contains("No counter-strike"), "hint for a shot: " + bs._info.text)
	_close(bs)

func test_spell_targeting_refuses_the_wrong_side() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 6}], [{"type": "fog_wisp", "count": 8}])
	var bs := _screen(data)
	var ally: Dictionary = bs.battle.stack_by_id(1)
	var enemy: Dictionary = bs.battle.stack_by_id(2)
	bs.spell_mode = "ember"
	check(not bs._spell_target_ok("ember", ally), "Ember Bolt cannot target an ally")
	check(bs._spell_target_ok("ember", enemy), "Ember Bolt can target an enemy")
	check(not bs._spell_target_ok("mend", enemy), "Mend cannot target an enemy")
	_tap(bs, bs._px(ally["pos"]))
	_tap(bs, bs._px(ally["pos"]))
	eq(bs.battle.commands.size(), 0, "commands after tapping an ally with Ember Bolt")
	eq(bs.sel_target, -1, "no ally is selected for Ember Bolt")
	_tap(bs, bs._px(enemy["pos"]))
	eq(bs.sel_target, enemy["id"], "the first tap on an enemy selects it")
	eq(bs.battle.commands.size(), 0, "the first tap does not cast")
	_tap(bs, bs._px(enemy["pos"]))
	eq(bs.battle.commands.size(), 1, "the second tap casts")
	_close(bs)

func test_spell_deaths_wait_for_the_spell() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 1}, {"type": "fog_wisp", "count": 40}])
	var bs := _screen(data)
	var first: int = bs.battle.events.size()
	bs.battle.apply({"t": "spell", "spell": "ember", "target": 1})
	eq(bs.battle.events[first]["t"], "death", "the rules log the death before the spell")
	bs._ev_i = first + 1
	check(bs._killed_by_next_spell(1), "the screen holds the death until the spell lands")
	check(not bs._killed_by_next_spell(2), "a stack the spell missed is not held")
	_close(bs)

## Previews, prompts, the Quick combat question and the moths' first line only
## read the rules. A breakwater battle played through the screen with all of
## them gives the same events as a replay of its saved setup and orders.
func test_screen_leaves_the_rules_events_unchanged() -> void:
	game.new_game("guardian", 77)
	var b: Battle = game.begin_battle("lantern_breakwater")
	var bs: Control = BattleScreen.new()
	bs.setup(b, "lantern_breakwater")
	bs.size = Vector2(1600, 720)
	game.get_tree().root.add_child(bs)
	bs._layout()
	_finish(bs)
	for turn in 12:
		if b.outcome != "" or not bs._can_act():
			break
		for e in b.enemies_of(b.active()):
			_tap(bs, bs._px(e["pos"]))
			bs.handle_back()
		bs._quick()
		bs.handle_back()
		bs._refresh_hud()
		var cmd := {"t": "wait"} if turn % 3 == 0 and not b.waited_this_round.has(b.active_id) else {"t": "defend"}
		if turn == 4:
			cmd = {"t": "spell", "spell": "ward", "target": b.active_id}
		bs._command(cmd)
		_finish(bs)
	bs._quick()
	bs._quick()
	_finish(bs)
	check(b.outcome != "", "the battle ends")
	var again := Battle.replay(game.state["battle"]["setup"], game.state["battle"]["commands"])
	eq(b.commands, again.commands, "orders")
	eq(JSON.stringify(b.events), JSON.stringify(again.events), "events of the screen's battle and of the replay")
	eq(b.log_lines, again.log_lines, "log lines")
	_close(bs)
	game.new_game("guardian", 5)

func test_screen_plays_a_battle_to_the_end() -> void:
	var data := _data([{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 9}, {"type": "hillrunner", "count": 4}],
		[{"type": "fog_wisp", "count": 8}, {"type": "coal_sprite", "count": 4}])
	var bs := _screen(data)
	bs._quick()
	bs._quick()
	_finish(bs)
	check(bs.battle.outcome != "", "quick combat finishes the battle")
	check(bs._result_shown, "the result is on its way")
	eq(bs._projectile, {}, "no projectile left after the skip")
	for s in bs.battle.stacks:
		eq(bs.disp[s["id"]]["count"], s["count"], "shown count of stack %d" % s["id"])
	_close(bs)

## Plays recorded events one at a time until an enemy stack's turn starts,
## the way the tweens would if the screen had frames.
func _play_until_enemy_turn(bs: Control) -> void:
	while bs._ev_i < bs.battle.events.size():
		var e: Dictionary = bs.battle.events[bs._ev_i]
		if bs._anim:
			bs._anim.kill()
		bs._play_next()
		if e["t"] == "turn" and bs.battle.stack_by_id(e["id"])["side"] == "enemy":
			return

## The hint line says whose turn it is: "Your turn: 10 Quay Guards." when the
## player decides, and "Enemy turn: ..." while an enemy stack acts.
func test_hint_says_whose_turn_it_is() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}]))
	check(bs._info.text.begins_with("Your turn: 10 Quay Guards."), "player's turn hint: " + bs._info.text)
	bs._command({"t": "defend"})
	_play_until_enemy_turn(bs)
	check(bs._info.text.begins_with("Enemy turn: 6 Fog Wisps."), "enemy's turn hint: " + bs._info.text)
	_close(bs)

## The turn prompt offers an attack only when the acting stack can reach an
## enemy. Fast Hillrunners at the far edge of the field cannot, so the prompt
## offers Wait and a move, as at the start of the glade battle.
func test_turn_prompt_offers_wait_when_no_enemy_is_in_reach() -> void:
	var bs := _screen(_data([{"type": "hillrunner", "count": 2}], [{"type": "fog_wisp", "count": 6}]))
	eq(bs.battle.active()["type"], "hillrunner", "the Hillrunners act first")
	eq(bs._info.text, "Your turn: 2 Hillrunners. No enemy in reach. Wait to act later this round, or tap a glowing hex to move.",
		"prompt with no enemy in reach")
	_close(bs)
	bs = _screen(_data([{"type": "hillrunner", "count": 2}], [{"type": "fog_wisp", "count": 6}]), {1: Vector2i(5, 3)})
	eq(bs._info.text, "Your turn: 2 Hillrunners. Tap an enemy to attack, or a glowing hex to move.", "prompt with an enemy in reach")
	_close(bs)

## Wait and Defend are named only as the rules allow them. A stack that has
## waited this round cannot wait again, so the prompt offers Defend, with the
## damage cut that the rules apply until the stack's next turn.
func test_turn_prompt_offers_defend_after_a_wait() -> void:
	var bs := _screen(_data([{"type": "hillrunner", "count": 2}], [{"type": "fog_wisp", "count": 6}]))
	var a: Dictionary = bs.battle.active()
	bs.battle.waited_this_round[a["id"]] = true
	eq(bs._turn_prompt(a), "Your turn: 2 Hillrunners. No enemy in reach. Tap a glowing hex to move, or defend to take 30% less damage until its next turn.",
		"prompt after a wait")
	eq(roundi((1.0 - Battle.DEFEND_FACTOR) * 100), 30, "the rules' Defend cut")
	# Hemmed in by its own troops, the stack can neither move nor reach anyone.
	var walls := []
	for n in Hex.neighbors(a["pos"]):
		walls.append(n)
	for n in walls:
		bs.battle.obstacles[n] = true
	eq(bs._turn_prompt(a), "Your turn: 2 Hillrunners. No enemy in reach. Defend to take 30% less damage until its next turn.",
		"prompt with no wait and no move")
	bs.battle.waited_this_round.clear()
	eq(bs._turn_prompt(a), "Your turn: 2 Hillrunners. No enemy in reach. Wait to act later this round, or defend to take 30% less damage until its next turn.",
		"prompt with a wait and no move")
	_close(bs)

## A spell leaves the same stack to act. The prompt says so, and the board
## stays open for its order.
func test_turn_prompt_after_a_spell_says_the_troops_can_act() -> void:
	var bs := _screen(_data([{"type": "hillrunner", "count": 2}], [{"type": "fog_wisp", "count": 6}]))
	bs._command({"t": "spell", "spell": "glimmer", "target": 1})
	_finish(bs)
	check(bs._can_act(), "the player still decides")
	check(bs._info.text.begins_with("Your turn: 2 Hillrunners. Your troops can still act. No enemy in reach."), "prompt after a spell: " + bs._info.text)
	bs._command({"t": "wait"})
	_finish(bs)
	check(not bs._info.text.contains("can still act"), "the next decision has the plain prompt: " + bs._info.text)
	_close(bs)

## A tap on an enemy out of reach gives the reason first, then the numbers.
func test_out_of_reach_tap_gives_the_reason_first() -> void:
	var bs := _screen(_data([{"type": "hillrunner", "count": 2}], [{"type": "fog_wisp", "count": 6}]))
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	check(bs._info.text.begins_with("Out of reach this turn. 6 Fog Wisps: attack 3"), "hint for an enemy out of reach: " + bs._info.text)
	eq(bs.sel_kind, "", "nothing is selected")
	eq(bs.battle.commands.size(), 0, "no order")
	_close(bs)

## The longest turn prompts and the out-of-reach hint stay within two lines on
## a 1280×720 screen, so the bottom bar keeps its band.
func test_long_turn_prompts_fit_a_1280_screen() -> void:
	var data := _data([{"type": "moth_swarm", "count": 20}, {"type": "quay_guard", "count": 114}], [{"type": "fog_wisp", "count": 6}])
	var bs := _screen_sized(data, Vector2(1280, 720))
	var texts := [
		"Your turn: 114 Quay Guards. Your troops can still act. No enemy in reach. Tap a glowing hex to move, or defend to take 30% less damage until its next turn.",
		"Your turn: 20 Lantern Moths. Your troops can still act. No enemy in reach. Wait to act later this round, or tap a glowing hex to move.",
		"Out of reach this turn. " + bs._describe(bs.battle.stack_by_id(2)),
		"Out of reach this turn. " + bs._describe(bs.battle.stack_by_id(1)),
	]
	for t in texts:
		bs._info.text = t
		var bar := _settled_bar(bs)
		check(bar.size.y <= 66.0 and bs._info.get_line_count() <= 2, "%d px, %d lines: %s" % [bar.size.y, bs._info.get_line_count(), t])
	_close_sized(bs)

## Choosing Starfall in the spellbook casts nothing. It shows the mana cost
## and the exact losses over every enemy stack, and a tap on an enemy casts.
func test_starfall_forecasts_before_it_commits() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}, {"type": "fog_wisp", "count": 1}])
	var bs := _screen(data)
	bs._open_spells()
	bs._pick_spell("starfall")
	eq(bs.battle.commands.size(), 0, "commands after choosing Starfall")
	eq(int(bs.battle.hero["mana"]), 30, "mana after choosing Starfall")
	check(bs._info.text.begins_with("Starfall costs 9 of 30 mana and hits all 2 enemy stacks for 16 damage each. 3 creatures fall."),
		"forecast hint: " + bs._info.text)
	var labels := {}
	for m in bs._pv["multi"]:
		labels[m["target"]] = m["text"]
	eq(labels, {1: "Kills 2", 2: "Defeated"}, "labels over the enemy stacks")
	_tap(bs, bs._px(bs.battle.stack_by_id(0)["pos"]))
	eq(bs.battle.commands.size(), 0, "a tap on an ally does not cast Starfall")
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	eq(bs.battle.commands.size(), 1, "a tap on an enemy casts Starfall")
	eq(bs.battle.commands[0]["spell"], "starfall", "the cast spell")
	_close(bs)

## Android Back closes the spellbook, then the log, then cancels a spell that
## waits for a target. It never casts or spends mana, and it reports false
## when there is nothing left to close.
func test_back_closes_overlays_and_cancels_targeting() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}]))
	bs._open_spells()
	check(bs._spell_popup != null, "the spellbook is open")
	check(bs.handle_back(), "Back closes the spellbook")
	check(bs._spell_popup == null, "the spellbook is closed")
	bs._toggle_log()
	check(bs.handle_back(), "Back closes the log")
	check(not bs._log_panel.visible, "the log is closed")
	bs._open_spells()
	bs._pick_spell("starfall")
	check(bs.handle_back(), "Back cancels the Starfall forecast")
	eq(bs.spell_mode, "", "spell mode after Back")
	eq(bs._pv, {}, "field labels after Back")
	eq(bs.battle.commands.size(), 0, "commands after Back")
	eq(int(bs.battle.hero["mana"]), 30, "mana after Back")
	check(bs._info.text.begins_with("Your turn:"), "the turn hint returns: " + bs._info.text)
	check(not bs.handle_back(), "Back has nothing left to close")
	_close(bs)

## Mend is greyed out in the spellbook while every stack is unhurt, and a tap
## on an unhurt stack explains why instead of selecting it.
func test_mend_ignores_unhurt_stacks() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 6}], [{"type": "fog_wisp", "count": 6}])
	var bs := _screen(data)
	check(not bs.battle.spell_has_target("mend"), "no stack needs Mend")
	bs.battle.stacks[1]["count"] = 4
	bs.spell_mode = "mend"
	var guards: Dictionary = bs.battle.stack_by_id(0)
	_tap(bs, bs._px(guards["pos"]))
	eq(bs.sel_target, -1, "an unhurt stack is not selected")
	check(bs._info.text.contains("unhurt"), "hint for an unhurt stack: " + bs._info.text)
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	eq(bs.sel_target, 1, "the wounded scouts are selected")
	eq(bs._pv["text"], "+2", "label for two scouts that stand again")
	_close(bs)

## At the breakwater the top bar shows the moths' picture and count in the
## words of the Fight panel, and a gold shield with the rounds of ward left.
## Once the ward has faded the shield is empty and the chip says so.
func test_moth_objective_shows_count_and_ward() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}, {"type": "moth_swarm", "count": 20}], [{"type": "fog_wisp", "count": 6}])
	data["protect"] = "moth_swarm"
	var bs := _screen(data)
	check(bs._objective != null, "the screen has an objective")
	bs._update_objective()
	eq(bs._objective.text, "Keep alive: 20/20", "objective at the start")
	eq(bs._objective_ward.text, "4 rounds", "ward at the start")
	check(bs._objective_shield.full, "the shield is gold at the start")
	var marks: Array = bs._order_row.find_children("ProtectMark", "", true, false)
	eq(marks.size(), 1, "one gold shield in the turn order, on the moths")
	bs.disp[1]["ward"] = 0
	bs.disp[1]["count"] = 13
	bs._update_objective()
	eq(bs._objective.text, "Keep alive: 13/20", "objective after a loss")
	eq(bs._objective_ward.text, "No shield", "ward after it fades")
	check(not bs._objective_shield.full, "the shield is empty after the ward fades")
	_close(bs)

## The moths' first turn says what they are for, once in a game: keep at
## least one alive, and their shield cuts damage by the rules' ward factor.
## The board stays open, and the line lasts until the player gives an order.
func test_first_moth_turn_gives_their_job_once() -> void:
	game.new_game("guardian", 5)
	check(not game.hint_shown("protect"), "a new game has not shown the moths' job")
	var data := _data([{"type": "moth_swarm", "count": 20}, {"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}])
	data["protect"] = "moth_swarm"
	var bs := _screen(data)
	eq(bs.battle.active()["type"], "moth_swarm", "the moths act first")
	eq(roundi((1.0 - Battle.WARD_FACTOR) * 100), 40, "the rules' ward cut")
	eq(bs._info.text, "Your turn: 20 Lantern Moths. Keep at least one gold moth alive. Their shield cuts damage by 40%.", "the moths' first prompt")
	check(game.hint_shown("protect"), "the game records the line")
	check(bs._protected(bs.battle.stack_by_id(0)), "the moths carry the gold shield")
	check(not bs._protected(bs.battle.stack_by_id(1)), "the guards do not")
	check(not bs._protected(bs.battle.stack_by_id(2)), "an enemy does not")
	bs.handle_back()
	bs._refresh_hud()
	check(bs._info.text.contains("gold moth"), "the line stays until an order: " + bs._info.text)
	var cell: Vector2i = bs.battle.reach(bs.battle.active()).keys().filter(func(c): return c != bs.battle.active()["pos"])[0]
	_tap(bs, bs._px(cell))
	eq(bs.sel_kind, "move", "the board stays open for a move")
	bs._command({"t": "defend"})
	_finish(bs)
	check(not bs._info.text.contains("gold moth"), "the next prompt is plain: " + bs._info.text)
	_close(bs)
	bs = _screen(data)
	check(bs._info.text.begins_with("Your turn: 20 Lantern Moths.") and not bs._info.text.contains("gold moth"), "a second battle has the plain prompt: " + bs._info.text)
	_close(bs)
	bs = _screen_sized(data, Vector2(1280, 720))
	bs._info.text = "Your turn: 20 Lantern Moths. " + bs._protect_line()
	var bar := _settled_bar(bs)
	check(bar.size.y <= 66.0 and bs._info.get_line_count() <= 2, "the line fits at 1280: %d px, %d lines" % [bar.size.y, bs._info.get_line_count()])
	_close_sized(bs)

## A lost breakwater battle at `hero` class, with `mana` and `spells` at the
## start of the fight.
func _lost_breakwater(cls: String, mana: int, spells: Array) -> Control:
	game.new_game(cls, 5)
	game.state["hero"]["mana"] = mana
	var b: Battle = game.begin_battle("lantern_breakwater")
	b.setup_data["hero"]["spells"] = spells
	var bs: Control = BattleScreen.new()
	bs.setup(b, "lantern_breakwater")
	bs.size = Vector2(1280, 720)
	game.get_tree().root.add_child(bs)
	bs._layout()
	_finish(bs)
	b.outcome = "lose"
	bs._show_result()
	return bs

## After a lost breakwater battle the advice to renew the moths' shield comes
## only when the hero knows Lantern Ward and starts the next try with the mana
## for it. Otherwise it says to hold the moths back and attack the shooters.
func test_moth_defeat_advice_fits_the_hero() -> void:
	var cost := int(Creatures.SPELLS["ward"]["cost"])
	var cases := [
		["guardian", cost, ["glimmer", "ward"], "Keep the Lantern Moths behind your guards. Cast Lantern Ward on them when their shield fades."],
		["guardian", cost - 1, ["glimmer", "ward"], "Hold the Lantern Moths back behind your guards, and attack the Coal Sprites that shoot."],
		["spellcaster", 30, ["glimmer", "ember"], "Hold the Lantern Moths back behind your guards, and attack the Coal Sprites that shoot."],
	]
	for c in cases:
		var bs := _lost_breakwater(c[0], c[1], c[2])
		var row: Node = bs._result_panel.find_child("ProtectAdvice", true, false)
		check(row != null, "%s: the defeat panel advises on the moths" % [c])
		var shown := _texts(bs._result_panel)
		check(c[3] in shown, "%s: advice %s" % [c, shown])
		check(_find(bs._result_panel, "Button", "Try again") != null, "%s: the retry stays" % [c])
		_close(bs)
	game.new_game("guardian", 5)

## A battle without a stack to protect has no objective chip in the top bar.
func test_plain_battle_has_no_objective() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}]))
	check(bs._objective == null, "no objective in a plain battle")
	_close(bs)

## During playback the chip follows the rounds on screen, not the rules, which
## may already be a round ahead. The shown ward drops when the round banner plays.
func test_moth_ward_follows_the_shown_round() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}, {"type": "moth_swarm", "count": 20}], [{"type": "fog_wisp", "count": 6}])
	data["protect"] = "moth_swarm"
	var bs := _screen(data)
	# The moths act first, then the wisps, then the guards. The guards' order starts round 2.
	bs._command({"t": "defend"})
	_finish(bs)
	eq(bs.battle.round_no, 1, "round before the guards act")
	bs._command({"t": "defend"})
	eq(bs.battle.stack_by_id(1)["ward"], 3, "the rules' ward in round 2")
	bs._update_objective()
	eq(bs._objective_ward.text, "4 rounds", "ward before round 2 plays")
	while bs._ev_i < bs.battle.events.size():
		var e: Dictionary = bs.battle.events[bs._ev_i]
		if bs._anim:
			bs._anim.kill()
		bs._play_next()
		if e["t"] == "round":
			break
	bs._update_objective()
	eq(bs._objective_ward.text, "3 rounds", "ward after the round banner")
	_close(bs)

## A started battle on a screen inside a host of `size` with the game's theme,
## so the layout uses that size and the game's fonts, not the test window's.
func _screen_sized(data: Dictionary, size: Vector2) -> Control:
	var b := Battle.new()
	b.setup(data)
	b.start()
	var host := Control.new()
	host.theme = UI.theme()
	host.size = size
	game.get_tree().root.add_child(host)
	var bs: Control = BattleScreen.new()
	bs.setup(b, "glade_wisps")
	host.add_child(bs)
	_finish(bs)
	return bs

func _close_sized(bs: Control) -> void:
	var host := bs.get_parent()
	game.get_tree().root.remove_child(host)
	host.free()

## Where the bottom bar settles once its containers sort: its band, grown to
## the height its contents need, in the direction the bar grows. The tests run
## without frames, so this sorts the bar and runs one _process() by hand.
func _settled_bar(bs: Control) -> Rect2:
	var bar: Control = bs._btn_wait.get_parent()
	bar.notification(Container.NOTIFICATION_SORT_CHILDREN)
	bs._info.update_minimum_size()
	bs._process(0.0)
	# The label caches its minimum size until the next frame, which never comes here.
	bs._info.update_minimum_size()
	var band := Rect2(bar.position, bar.size)
	var h := maxf(band.size.y, bar.get_combined_minimum_size().y)
	var top := band.position.y if bar.grow_vertical == Control.GROW_DIRECTION_END else band.end.y - h
	return Rect2(band.position.x, top, band.size.x, h)

## A tapped Briar Scout's description needs three lines at 19 px on a
## 1280×720 screen. A three-line hint would make the bottom bar 95 px tall and
## push it and every button 23 px past the bottom edge. The hint steps down to
## a smaller font, so the bar keeps its band at the bottom of the screen.
func test_long_hint_keeps_the_bottom_bar_on_a_1280_screen() -> void:
	var data := _data([{"type": "briar_scout", "count": 9}, {"type": "quay_guard", "count": 14}], [{"type": "fog_wisp", "count": 6}])
	var bs := _screen_sized(data, Vector2(1280, 720))
	bs._info.text = bs._describe(bs.battle.stack_by_id(0))
	var bar := _settled_bar(bs)
	check(Rect2(0, 0, 1280, 720).encloses(bar), "the bottom bar %s stays on a 1280×720 screen" % bar)
	check(bar.size.y <= 66.0, "the bar keeps its height: %d px" % bar.size.y)
	check(bs._info.get_line_count() <= 2, "the hint takes %d lines" % bs._info.get_line_count())
	_close_sized(bs)

## A hint too long for two lines even at the smallest size makes the bar taller.
## The bar then grows up into the field and keeps its 10 px gap at the bottom.
func test_bottom_bar_grows_up_not_off_the_screen() -> void:
	var bs := _screen_sized(_data([{"type": "quay_guard", "count": 14}], [{"type": "fog_wisp", "count": 6}]), Vector2(1280, 720))
	var long: String = bs._describe(bs.battle.stack_by_id(0))
	bs._info.text = " ".join([long, long, long])
	var bar := _settled_bar(bs)
	check(bar.size.y > 66.0, "the test text needs a taller bar: %d px" % bar.size.y)
	check(Rect2(0, 0, 1280, 720).encloses(bar), "the taller bar %s stays on screen" % bar)
	eq(bar.end.y, 710.0, "bottom edge of the taller bar")
	_close_sized(bs)

## The speed button changes its own label and the playback speed. It moves no
## control: the bars, the buttons and the board keep their rectangles.
func test_speed_toggle_moves_nothing() -> void:
	var sound: Node = game.get_node("/root/Sound")
	var was_fast: bool = sound.fast_battles
	var was_path: String = sound.settings_path
	sound.settings_path = "user://test_battle_screen_settings.json"
	sound.fast_battles = false
	var bs := _screen_sized(_data([{"type": "quay_guard", "count": 14}], [{"type": "fog_wisp", "count": 6}]), Vector2(1280, 720))
	bs._update_speed_label()
	var rects := func() -> Array:
		var out := [bs.field_origin]
		for bar in [bs._order_row.get_parent(), bs._btn_wait.get_parent()]:
			bar.notification(Container.NOTIFICATION_SORT_CHILDREN)
			out.append(bar.get_global_rect())
		for c in [bs._btn_wait, bs._btn_defend, bs._btn_spell, bs._btn_auto, bs._btn_speed, bs._info]:
			out.append(c.get_global_rect())
		return out
	var before: Array = rects.call()
	bs._btn_speed.pressed.emit()
	eq(bs._btn_speed.text, "Speed ×2", "label after the toggle")
	eq(bs._speed(), 2.2, "playback speed after the toggle")
	eq(rects.call(), before, "rectangles after the toggle")
	bs._btn_speed.pressed.emit()
	eq(bs._btn_speed.text, "Speed ×1", "label after the second toggle")
	_close_sized(bs)
	DirAccess.remove_absolute(sound.settings_path)
	sound.settings_path = was_path
	sound.fast_battles = was_fast

## The busiest top bar in the game's own breakwater battle: seven turn-order
## slots, the moth objective and a two-digit round, with a grown army of
## three-digit stacks. It fits a 1280-wide screen, so the Log button stays on it.
func test_busiest_top_bar_fits_a_1280_screen() -> void:
	var data := _data([{"type": "quay_guard", "count": 114}, {"type": "briar_scout", "count": 109},
		{"type": "hillrunner", "count": 104}, {"type": "bell_warden", "count": 102}, {"type": "moth_swarm", "count": 20}],
		World.object_by_id("lantern_breakwater")["army"])
	data["protect"] = "moth_swarm"
	var bs := _screen_sized(data, Vector2(1280, 720))
	bs._update_objective()
	bs._round_label.text = "Round 12"
	eq(bs._order_row.get_child_count(), 7, "turn-order slots beside the objective")
	var need: float = bs._order_row.get_parent().get_combined_minimum_size().x
	check(need <= 1280.0 - 32.0, "the top bar needs %d px of 1248" % need)
	_close_sized(bs)

## Advances the playback by one sixtieth of a second, the way a frame would,
## so tween callbacks such as a blow's impact run as they do in the game.
func _step(bs: Control) -> void:
	bs._anim.custom_step(1.0 / 60.0)

## The round and mana that the events from `start` up to the screen's
## position show, starting from `round` and `mana`.
func _shown_by_events(bs: Control, start: int, round: int, mana: int) -> Array:
	for j in range(start, bs._ev_i):
		var e: Dictionary = bs.battle.events[j]
		if e["t"] == "round":
			round = e["n"]
		elif e["t"] == "spell":
			mana -= int(Creatures.SPELLS[e["spell"]]["cost"])
	return [round, mana]

## Quick combat resolves the whole fight in the rules at once. While it plays,
## the round label, the mana, the log strip and the turn order follow the
## events shown so far: no later round, spent mana or Victory line before its
## event plays. At the end they match the rules' final state and losses.
func test_quick_combat_hud_follows_the_shown_events() -> void:
	var data := _data([{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 9}, {"type": "hillrunner", "count": 4}],
		[{"type": "fog_wisp", "count": 8}, {"type": "coal_sprite", "count": 4}])
	var bs := _screen(data)
	var round: int = bs.battle.round_no
	var mana := int(bs.battle.hero["mana"])
	var first_line_count: int = bs.battle.log_lines.size()
	var saw_hit := false
	var start: int = bs.battle.events.size()
	bs._quick()
	bs._quick()
	check(bs.battle.outcome != "", "the rules finish the fight at once")
	check(bs.battle.round_no > round, "the fight lasts more than the shown round")
	var spells := 0
	for e in bs.battle.events.slice(start):
		spells += 1 if e["t"] == "spell" else 0
	check(spells > 0, "quick combat casts a spell, so the mana check means something")
	var frames := 0
	while bs._playing and frames < 20000:
		_step(bs)
		frames += 1
		var want := _shown_by_events(bs, start, round, mana)
		var at := "at event %d of %d" % [bs._ev_i, bs.battle.events.size()]
		if not bs._playing:
			break
		eq(bs._round_label.text, "Round %d" % want[0], "round label " + at)
		eq(bs._mana_label.text, "Mana %d" % want[1], "mana label " + at)
		var last: Dictionary = bs.battle.events[bs._ev_i - 1]
		check(bs._log_seen <= int(last["log_end"]), "no future lines " + at)
		check(not bs._log_label.text.contains("Victory!"), "no early outcome " + at)
		if bs._log_seen > first_line_count and bs._log_label.text.contains("damage"):
			saw_hit = true
		check(bs._log_label.text.ends_with(bs.battle.log_lines[bs._log_seen - 1]), "the latest line is visible " + at)
		for id in bs._shown_order(9):
			check(bs.disp[id]["count"] > 0, "turn order lists stack %d after it fell on screen %s" % [id, at])
		if not failures.is_empty():
			break
	check(not bs._playing, "playback ends")
	check(saw_hit, "the log reports damage before Quick combat finishes")
	eq(bs._round_label.text, "Round %d" % bs.battle.round_no, "round label at the end")
	eq(bs._mana_label.text, "Mana %d" % int(bs.battle.hero["mana"]), "mana label at the end")
	check(bs._log_label.text.ends_with("Victory!") or bs._log_label.text.ends_with("The army falls back."), "log strip at the end: " + bs._log_label.text)
	var shown_losses := {}
	for s in bs.battle.stacks:
		eq(bs.disp[s["id"]]["count"], s["count"], "shown count of stack %d at the end" % s["id"])
		var lost: int = s["start_count"] - bs.disp[s["id"]]["count"]
		if lost > 0:
			var side: Dictionary = shown_losses.get(s["side"], {})
			side[s["type"]] = side.get(s["type"], 0) + lost
			shown_losses[s["side"]] = side
	eq(shown_losses.get("player", {}), bs.battle.losses("player"), "player losses on screen and in the result")
	eq(shown_losses.get("enemy", {}), bs.battle.losses("enemy"), "enemy losses on screen and in the result")
	_close(bs)

## A stack that falls before its turn keeps its turn-order slot until the field
## shows it fall, so the bar does not give away a coming death.
func test_turn_order_keeps_a_stack_until_it_falls_on_screen() -> void:
	var data := _data([{"type": "hillrunner", "count": 20}], [{"type": "fog_wisp", "count": 1}, {"type": "fog_wisp", "count": 40}])
	data["hero"]["spells"] = []
	var bs := _screen(data, {1: Vector2i(4, 3)})
	var start: int = bs.battle.events.size()
	bs._command({"t": "auto"})
	var fell := -1
	var acted := false
	for j in range(start, bs.battle.events.size()):
		var e: Dictionary = bs.battle.events[j]
		if e["t"] == "death" and e["id"] == 1:
			fell = j
			break
		acted = acted or (e["t"] == "turn" and e["id"] == 1)
	check(fell >= 0, "the single wisp falls in this fight")
	check(not acted, "the single wisp falls before its turn")
	var frames := 0
	while bs._playing and bs.disp[1]["count"] > 0 and frames < 20000:
		check(bs._shown_order(9).has(1), "the wisp keeps its slot at event %d" % bs._ev_i)
		_step(bs)
		frames += 1
	check(bs.disp[1]["count"] == 0, "the field shows the wisp fall")
	check(not bs._shown_order(9).has(1), "the wisp leaves the turn order once it falls on screen")
	_close(bs)

## Speed changes only how long playback takes. The same fight at ×1 and ×2
## shows the same round, mana, log strip and counts after every event, and ×2
## plays it about 2.2 times as fast.
func test_speed_changes_only_the_timing() -> void:
	var sound: Node = game.get_node("/root/Sound")
	var was_fast: bool = sound.fast_battles
	var shown := {}
	var took := {}
	for fast in [false, true]:
		sound.fast_battles = fast
		var bs := _screen(_data([{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 9}],
			[{"type": "fog_wisp", "count": 8}, {"type": "coal_sprite", "count": 4}]))
		bs._command({"t": "auto"})
		var states := []
		var t := 0.0
		var last := -1
		while bs._playing and t < 600.0:
			bs._anim.custom_step(1.0 / 120.0)
			t += 1.0 / 120.0
			if bs._ev_i != last:
				last = bs._ev_i
				var counts := []
				for s in bs.battle.stacks:
					counts.append(bs.disp[s["id"]]["count"])
				states.append([bs._ev_i, bs._round_label.text, bs._mana_label.text, bs._log_label.text, counts])
		check(not bs._playing, "playback ends at fast=%s" % fast)
		shown[fast] = states
		took[fast] = t
		_close(bs)
	sound.fast_battles = was_fast
	eq(shown[true], shown[false], "what the screen shows at ×2 and ×1")
	var ratio: float = took[false] / took[true]
	check(ratio > 1.9 and ratio < 2.3, "×1 takes %.2f s and ×2 %.2f s, a ratio of %.2f" % [took[false], took[true], ratio])

# --- Help after a defeat ---------------------------------------------------

## A lost battle against the glade wisps. `prepare` changes the game before
## the checkpoint, so the defeat restores its town and army.
func _lost_screen(prepare: Callable) -> Control:
	game.new_game("guardian", 5)
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	game.state["gold"] = 1500
	prepare.call(game.state)
	var b: Battle = game.begin_battle("glade_wisps")
	var bs: Control = BattleScreen.new()
	bs.setup(b, "glade_wisps")
	bs.size = Vector2(1280, 720)
	game.get_tree().root.add_child(bs)
	bs._layout()
	_finish(bs)
	b.outcome = "lose"
	bs._show_result()
	return bs

func _find(node: Node, cls: String, text: String) -> Node:
	if node.is_class(cls) and not node.is_queued_for_deletion() and String(node.get("text")) == text:
		return node
	for c in node.get_children():
		var hit := _find(c, cls, text)
		if hit:
			return hit
	return null

func _texts(node: Node) -> Array:
	var out := []
	if node is Label:
		out.append(node.text)
	for c in node.get_children():
		out += _texts(c)
	return out

func _town(state: Dictionary) -> Dictionary:
	return {"gold": state["gold"], "army": state["army"].duplicate(true), "town": state["town"].duplicate(true)}

## Ready troops: the review shows who joins and stays. Not now and Back
## decline without a change. Send them moves the troops once.
func test_defeat_offers_ready_troops_and_every_decline_is_safe() -> void:
	var bs := _lost_screen(func(s):
		s["town"]["garrison"] = {"quay_guard": 8}
		s["town"]["keep"] = "quarter")
	var before := _town(game.state)
	var help: Button = _find(bs._result_panel, "Button", "Review help · 6 Quay Guards")
	check(help != null, "the defeat panel offers help")
	check(_find(bs._result_panel, "Button", "Try again") != null, "plain retry stays")
	check(_find(bs._result_panel, "Button", "Back to the map") != null, "the map stays")
	help.pressed.emit()
	eq(_town(game.state), before, "opening the review changes nothing")
	var shown := _texts(bs._help_panel)
	check("These troops wait in town. Sending them is free." in shown, "free transfer: %s" % [shown])
	check("Join your army: 6 Quay Guards" in shown, "troops that join: %s" % [shown])
	check("Stay in town: 2 Quay Guards" in shown, "troops that stay: %s" % [shown])
	(_find(bs._help_panel, "Button", "Not now") as Button).pressed.emit()
	check(bs._help_panel == null, "Not now closes the review")
	eq(_town(game.state), before, "Not now changes nothing")
	bs._open_help()
	check(bs.handle_back(), "Back closes the review")
	check(bs._help_panel == null, "the review is closed after Back")
	eq(_town(game.state), before, "Back changes nothing")
	check(bs.handle_back(), "Back on the result panel is handled")
	eq(_town(game.state), before, "Back on the result panel changes nothing")
	bs._open_help()
	(_find(bs._help_panel, "Button", "Send them") as Button).pressed.emit()
	eq(game.state["army"], [{"type": "quay_guard", "count": 7}], "six guards joined")
	eq(game.state["town"]["garrison"], {"quay_guard": 2}, "two guards stay")
	eq(game.state["gold"], 1500, "no gold spent")
	var after := _town(game.state)
	bs._accept_help()
	bs._open_help()
	eq(_town(game.state), after, "a second acceptance does nothing")
	check(bs._help_panel == null, "help is offered once per defeat")
	check("6 Quay Guards joined your army." in _texts(bs._result_panel), "the panel says who joined")
	check(bs._result_panel.find_child("Help", true, false) == null, "the help button is gone")
	var emitted := []
	bs.done.connect(func(r): emitted.append(r))
	(_find(bs._result_panel, "Button", "Try again") as Button).pressed.emit()
	eq(emitted, [{"retry": "glade_wisps"}], "Try again retries the battle")
	_close(bs)

## A hire that uses bell bronze names it in the cost, and hires only what
## the stock covers. Accepting spends the bronze.
func test_defeat_help_names_the_bell_bronze_it_uses() -> void:
	var bs := _lost_screen(func(s):
		s["town"]["pool"] = {"hillrunner": 4}
		s["town"]["garrison"] = {}
		s["stock"] = {"timber": 0, "stone": 0, "bronze": 1})
	bs._open_help()
	var shown := _texts(bs._help_panel)
	check("Hire: 1 Hillrunner" in shown, "one Hillrunner for one bronze: %s" % [shown])
	check("Cost: 160 gold and 1 bell bronze. You keep 1340." in shown, "the cost names the bronze: %s" % [shown])
	bs._accept_help()
	eq(Materials.have(game.state, "bronze"), 0, "the bronze is spent")
	eq(int(game.state["gold"]), 1340, "and the gold")
	_close(bs)

## No ready troops: the review gives the hire, the full cost and the gold
## left. Acceptance charges that amount above the reserve and saves.
func test_defeat_can_hire_help_above_the_reserve_and_saves() -> void:
	var bs := _lost_screen(func(s):
		s["town"]["pool"] = {"quay_guard": 8}
		s["town"]["garrison"] = {})
	var before := _town(game.state)
	bs._open_help()
	var shown := _texts(bs._help_panel)
	check("No troops wait in town. Hester can hire some with gold above your 500 reserve." in shown, "hire reason: %s" % [shown])
	check("Hire: 8 Quay Guards" in shown, "the hire: %s" % [shown])
	check("Cost: 480 gold. You keep 1020." in shown, "the cost: %s" % [shown])
	check("Join your army: 8 Quay Guards" in shown, "troops that join: %s" % [shown])
	check("Stay in town: none" in shown, "troops that stay: %s" % [shown])
	eq(_town(game.state), before, "the review buys nothing")
	bs.handle_back()
	eq(_town(game.state), before, "Back buys nothing")
	bs._open_help()
	var path := "user://help_after_defeat_test.json"
	game.save_path = path
	game.save_enabled = true
	(_find(bs._help_panel, "Button", "Hire and send") as Button).pressed.emit()
	game.save_enabled = false
	eq(game.state["gold"], 1020, "charged the quoted cost")
	eq(game.state["army"], [{"type": "quay_guard", "count": 9}], "eight guards joined")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(saved is Dictionary and int(saved.get("gold", 0)) == 1020, "the save holds the purchase")
	game.delete_save()
	game.save_path = game.SAVE_PATH
	var after := _town(game.state)
	bs._accept_help()
	eq(_town(game.state), after, "a second acceptance charges nothing")
	_close(bs)

## The help button says what the offer brings, from the offer itself: the
## troops that would join, by name for one kind and as a number of troops for
## several. The three buttons fit a 1280-wide screen.
func test_the_help_button_names_what_the_offer_brings() -> void:
	var cases := [
		[{"garrison": {"quay_guard": 8}, "keep": "quarter"}, "Review help · 6 Quay Guards"],
		[{"garrison": {}, "pool": {"quay_guard": 8}}, "Review help · 8 Quay Guards"],
		[{"garrison": {"quay_guard": 8, "briar_scout": 4}, "keep": "none"}, "Review help · 12 troops"],
	]
	for c in cases:
		var town: Dictionary = c[0]
		var bs := _lost_screen(func(s):
			for k in town:
				s["town"][k] = town[k].duplicate() if town[k] is Dictionary else town[k])
		var offer := Town.help_offer(game.state)
		var help: Button = bs._result_panel.find_child("Help", true, false)
		check(help != null, "%s: a help button" % c[1])
		if help != null:
			eq(help.text, c[1], "the help button")
			var n := 0
			for t in offer["join"]:
				n += int(offer["join"][t])
			check(help.text.contains(str(n)), "%s: the number comes from the offer, %d" % [help.text, n])
			var panel := help.get_parent().get_parent().get_parent() as Control
			panel.reset_size()
			check(panel.get_combined_minimum_size().x <= 1280.0 - 40.0, "%s: the panel fits 1280 px: %.0f" % [help.text, panel.get_combined_minimum_size().x])
			check(help.custom_minimum_size.y >= 56.0, "the help button is a full touch target")
		_close(bs)

## Android Back on a defeat takes no decision: it lights Try again and Back to
## the map for a moment and leaves the panel, the game and the help as they
## were. After a win Back lights nothing.
func test_back_on_a_defeat_lights_both_ways_on() -> void:
	var bs := _lost_screen(func(s): s["town"]["garrison"] = {"quay_guard": 8})
	var before := _town(game.state)
	var emitted := []
	bs.done.connect(func(r): emitted.append(r))
	var retry: Button = _find(bs._result_panel, "Button", "Try again")
	var leave: Button = _find(bs._result_panel, "Button", "Back to the map")
	var help: Button = bs._result_panel.find_child("Help", true, false)
	eq(retry.modulate, Color.WHITE, "Try again is plain before Back")
	check(bs.handle_back(), "Back on the defeat panel is handled")
	check(retry.modulate.r > 1.2 and retry.modulate.g > 1.2, "Back lights Try again: %s" % retry.modulate)
	check(leave.modulate.r > 1.2 and leave.modulate.g > 1.2, "Back lights Back to the map: %s" % leave.modulate)
	check(help != null and help.modulate == Color.WHITE, "Back leaves the help button plain")
	eq(emitted, [], "Back takes no decision")
	check(bs._result_panel != null and bs._help_panel == null, "the defeat panel stays and the help stays closed")
	check(not retry.disabled and not leave.disabled, "both ways on still take a tap")
	eq(_town(game.state), before, "Back changes nothing in the game")
	_close(bs)
	# After a win there is one way on, and Back lights nothing.
	bs = _lost_screen(func(_s): pass)
	bs.battle.outcome = "win"
	bs._res = {"outcome": "win", "lost": {}, "killed": {}, "xp": 0, "story": ""}
	bs._build_result()
	var go: Button = _find(bs._result_panel, "Button", "Continue")
	bs.handle_back()
	eq(go.modulate, Color.WHITE, "after a win Back lights nothing")
	_close(bs)

## Steps every running tween in the tree by `sec`, as frames would.
func _step_tweens(sec: float) -> void:
	for tw in game.get_tree().get_processed_tweens():
		if tw.is_valid() and tw.is_running():
			tw.custom_step(sec)

## A second Back while the two ways on still fade lights them again at once.
## The fade of the first Back stops, so it cannot pull the light back down,
## and the buttons end plain.
func test_a_second_back_lights_both_ways_on_again() -> void:
	var bs := _lost_screen(func(s): s["town"]["garrison"] = {"quay_guard": 8})
	var retry: Button = _find(bs._result_panel, "Button", "Try again")
	var leave: Button = _find(bs._result_panel, "Button", "Back to the map")
	bs.handle_back()
	_step_tweens(0.75)
	check(retry.modulate.r < BattleScreen.LIT.r - 0.2, "the first light fades: %s" % retry.modulate)
	bs.handle_back()
	_step_tweens(0.05)
	eq(retry.modulate, BattleScreen.LIT, "a second Back lights Try again again")
	eq(leave.modulate, BattleScreen.LIT, "a second Back lights Back to the map again")
	_step_tweens(2.0)
	eq(retry.modulate, Color.WHITE, "Try again ends plain")
	eq(leave.modulate, Color.WHITE, "Back to the map ends plain")
	_close(bs)

## Without ready troops or spare gold the panel keeps its plain choices.
func test_defeat_without_possible_help_has_no_help_button() -> void:
	var bs := _lost_screen(func(s):
		s["gold"] = 520
		s["town"]["garrison"] = {})
	check(bs._result_panel.find_child("Help", true, false) == null, "no help button")
	check(_find(bs._result_panel, "Button", "Try again") != null, "plain retry")
	check(_find(bs._result_panel, "Button", "Back to the map") != null, "back to the map")
	_close(bs)

## All six entries stay readable before the hero learns them. The pictures
## show a preview on hover and release, while aiming costs no mana.
func test_illustrated_book_separates_browsing_aiming_and_casting() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 7}]))
	var sound := game.get_node("/root/Sound")
	var still: bool = sound.reduced_motion
	sound.reduced_motion = false
	bs._btn_spell.pressed.emit()
	var book: Control = bs._spell_popup.find_child("Spellbook", true, false)
	eq(book.cards.size(), 6, "every spell has an entry")
	for label in ["Offensive", "Defensive", "Buffs", "Modifiers"]:
		check(_find(book, "Label", label) != null, "the book has a " + label + " section")
	for key in Creatures.SPELLS:
		var card: Button = book.cards[key]
		eq(card.accessibility_name, Creatures.SPELLS[key]["name"], "spell name " + key)
		eq(card.action_mode, BaseButton.ACTION_MODE_BUTTON_RELEASE, "the player can drag off " + key)
		check(not card.keep_pressed_outside, key + " is cancelled outside the card")
		check(card.get_node("Illustration").spell == key, key + " has its own image")
		eq(book._description(key).count("."), 2, key + " has two sentences")
		eq(int(card.position.x > 600), int(key in ["ember", "starfall", "glimmer"]), key + " page")
	check(book.cards["ward"].disabled and book.cards["ward"].accessibility_description.contains("Lamp Study"), "how to learn Ward")
	check(book.cards["mend"].disabled and book.cards["mend"].accessibility_description.contains("full health"), "a heal cannot be wasted")
	var bolt: Button = book.cards["ember"]
	check(not bolt.disabled and bolt.accessibility_description.contains("26 damage"), "damage uses the current Power")
	var image := bolt.get_node("Illustration")
	bolt.mouse_entered.emit()
	check(image._active and image._loop, "hover repeats the preview")
	bolt.mouse_exited.emit()
	check(not image._loop, "leaving lets the preview finish")
	bolt.pressed.emit()
	eq(bs.spell_mode, "ember", "release selects the target mode")
	eq(bs.battle.commands.size(), 0, "choosing spends no mana")
	var enemy: Vector2 = bs._px(bs.battle.stack_by_id(1)["pos"])
	_tap(bs, enemy)
	eq(bs.battle.hero["mana"], 30, "preview spends nothing")
	_tap(bs, enemy)
	_finish(bs)
	eq(bs.battle.hero["mana"], 26, "one cast spends four mana")
	check(not bs._btn_spell.disabled, "the book can be read after a cast")
	bs._open_spells()
	book = bs._spell_popup.find_child("Spellbook", true, false)
	check(book.cards["ember"].disabled and book.cards["ember"].accessibility_description.contains("next round"), "no second cast")
	check(bs.handle_back() and bs._spell_popup == null, "Back leaves the book without a command")
	sound.reduced_motion = still
	_close(bs)

## A hero short of mana can still read every spell and see why a cast is
## unavailable. Reading the book leaves the current order intact.
func test_book_explains_costs_at_zero_mana() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 7}])
	data["hero"]["mana"] = 0
	var bs := _screen(data)
	bs._open_spells()
	var book: Control = bs._spell_popup.find_child("Spellbook", true, false)
	for key in data["hero"]["spells"]:
		var b: Button = book.cards[key]
		check(b.disabled and b.accessibility_description.contains("Not enough mana"), key + " is readable and unavailable")
	bs.handle_back()
	check(bs._can_act() and bs.battle.commands.is_empty(), "the player retains control")
	_close(bs)

## A unit that dies to Ember Bolt remains in the log and on the field
## until impact. Opening the log during the flight cannot spoil the result.
func test_log_and_count_reveal_the_same_spell_hit() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 1}, {"type": "fog_wisp", "count": 8}])
	var bs := _screen(data)
	bs._command({"t": "spell", "spell": "ember", "target": 1})
	bs._toggle_log()
	check(not bs._log_text.text.contains("Ember Bolt"), "opening the log before the spell lands")
	var frames := 0
	while bs._playing and frames < 300:
		_step(bs)
		frames += 1
		eq(bs._log_text.text.contains("Ember Bolt"), bs.disp[1]["count"] == 0, "log and casualties on frame %d" % frames)
		if not failures.is_empty():
			break
	check(not bs._playing and bs._log_label.text.contains("Ember Bolt"), "the hit stays in the log")
	_close(bs)

## A player may use Quick combat once and still want time to study the
## next battle. Only explicitly pressing Speed changes that preference.
func test_quick_combat_keeps_the_next_battle_at_the_chosen_speed() -> void:
	var sound := game.get_node("/root/Sound")
	var old: bool = sound.fast_battles
	sound.fast_battles = false
	var data := _data([{"type": "quay_guard", "count": 15}], [{"type": "fog_wisp", "count": 2}])
	var bs := _screen(data)
	bs._quick()
	bs._quick()
	eq(bs._btn_speed.text, "Speed ×2", "this battle plays quickly")
	_finish(bs)
	_close(bs)
	bs = _screen(data)
	eq(bs._btn_speed.text, "Speed ×1", "the next battle uses the saved preference")
	_close(bs)
	sound.fast_battles = old

## Counterattacks near the north edge leave both messages below the turn
## order for their entire rise. The bottom row stays above the log.
func test_top_and_bottom_hits_stay_in_the_field() -> void:
	var data := _data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 7}])
	for width in [1280, 1560, 1600]:
		var bs := _screen_sized(data, Vector2(width, 720))
		bs._layout()
		bs._float(bs._px(Vector2i(1, 0)), "Strikes back", UI.DIM)
		bs._float(bs._px(Vector2i(2, 0)), "Lucky! -14", UI.RED)
		bs._float(bs._px(Vector2i(5, Hex.ROWS - 1)), "Defend", UI.BLUE)
		var font := bs.get_theme_default_font()
		for age in [0.0, 0.5, 1.099]:
			var points := []
			for f in bs._floaters:
				f["t"] = age
				var p: Vector2 = bs._floating_position(f)
				check(p.y - font.get_ascent(32) >= 66.0 and p.y + font.get_descent(32) <= 612.0, "field baseline %s at %d" % [p, width])
				points.append(p)
			check(absf(points[0].y - points[1].y) >= 36, "two lines above adjacent units")
		_close_sized(bs)

## Plays the next event with no animation time.
func _play_one(bs: Control) -> Dictionary:
	var e: Dictionary = bs.battle.events[bs._ev_i]
	if bs._anim:
		bs._anim.kill()
	bs._play_next()
	return e

## While the battle log is open, the field gives no order. A tap outside the
## log closes it, and a tap inside it changes nothing.
func test_open_log_takes_the_field_taps() -> void:
	for w in [1600, 1560, 1280]:
		var data := _data([{"type": "hillrunner", "count": 4}], [{"type": "fog_wisp", "count": 30}])
		var bs := _screen_sized(data, Vector2(w, 720))
		bs._toggle_log()
		var panel: Rect2 = bs._log_panel.get_rect()
		var cell := Vector2i(1, 0)
		var q: Vector2 = bs._px(cell)
		check(bs.battle.reach(bs.battle.active()).has(cell) and not panel.has_point(q), "%d: (1,0) is a reachable cell outside the log" % w)
		_tap(bs, panel.get_center())
		check(bs._log_panel.visible, "%d: a tap inside the log keeps it open" % w)
		_tap(bs, q)
		check(not bs._log_panel.visible, "%d: a tap outside the log closes it" % w)
		eq(bs.sel_kind, "", "%d: selection after the tap that closed the log" % w)
		_tap(bs, q)
		eq(bs.battle.commands.size(), 0, "%d: orders after the log closed and one more tap" % w)
		_close_sized(bs)

## A tap on one of the player's own stacks clears an attack preview from the
## field and disarms Quick combat, so the next single tap on the enemy or on
## Quick combat asks again.
func test_own_stack_tap_clears_the_selection() -> void:
	var bs := _screen(_data([{"type": "hillrunner", "count": 4}, {"type": "quay_guard", "count": 5}], [{"type": "fog_wisp", "count": 30}]), {2: Vector2i(4, 3)})
	_tap(bs, bs._px(bs.battle.stack_by_id(2)["pos"]))
	eq(bs.sel_kind, "attack", "the enemy tap previews an attack")
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	eq(bs._pv, {}, "field labels after an own-stack tap")
	eq(bs.sel_target, -1, "target ring after an own-stack tap")
	bs._quick()
	check(bs._auto_armed, "the first tap arms Quick combat")
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	check(not bs._auto_armed, "an own-stack tap disarms Quick combat")
	bs._quick()
	check(not bs.battle.auto_player, "one more tap on Quick combat asks again")
	eq(bs.battle.commands.size(), 0, "orders after the taps")
	_close(bs)
	bs = _screen(_data([{"type": "briar_scout", "count": 6}, {"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 10}]))
	eq(bs.battle.active()["type"], "briar_scout", "the scouts act first")
	var enemy: Dictionary = bs.battle.side_alive("enemy")[0]
	_tap(bs, bs._px(enemy["pos"]))
	eq(bs.sel_kind, "shoot", "the first enemy tap previews a shot")
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	_tap(bs, bs._px(enemy["pos"]))
	eq(bs.battle.commands.size(), 0, "orders after one enemy tap that followed an own-stack tap")
	_close(bs)

## When a blow can kill nobody, the hint gives the damage range in place of
## "kills 0", and the counter-strike stays in the hint and on the field.
func test_preview_gives_damage_when_nothing_falls() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 1}], [{"type": "reed_drake", "count": 3}]), {1: Vector2i(3, 3)})
	eq(bs.battle.active()["type"], "quay_guard", "the guard acts first")
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	eq(bs.sel_kind, "attack", "the tap previews an attack")
	var p: Dictionary = bs.battle.preview(0, 1, bs.sel_cell, "melee")
	eq(p["kmax"], 0, "no drake can fall")
	var dmg: String = bs._range(p["dmin"], p["dmax"])
	check(bs._info.text.begins_with("Attack 3 Reed Drakes: %s damage, none fall. It strikes back: you lose " % dmg), "attack hint: " + bs._info.text)
	check(not bs._info.text.contains("kills"), "no kill count in the hint: " + bs._info.text)
	eq(bs._pv["text"], dmg + " dmg", "damage label on the field")
	check(String(bs._pv.get("react", "")).begins_with("Counter: lose "), "the counter label stays: %s" % bs._pv)
	_close(bs)
	bs = _screen(_data([{"type": "briar_scout", "count": 1}], [{"type": "reed_drake", "count": 1}]))
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	p = bs.battle.preview(0, 1, bs.battle.stack_by_id(0)["pos"], "ranged")
	eq(p["kmax"], 0, "the drake cannot fall to one arrow")
	check(bs._info.text.begins_with("Shoot 1 Reed Drake: %s damage, it survives. No counter-strike." % bs._range(p["dmin"], p["dmax"])), "shot hint: " + bs._info.text)
	_close(bs)
	bs = _screen(_data([{"type": "hillrunner", "count": 4}], [{"type": "fog_wisp", "count": 30}]), {1: Vector2i(4, 3)})
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	check(bs._info.text.begins_with("Attack 30 Fog Wisps: kills "), "a blow that kills keeps the kill count: " + bs._info.text)
	_close(bs)

## An Ember Bolt that can kill nobody gives its damage and that none fall, in
## the words of an attack, and the label on the field agrees with the hint.
func test_ember_preview_gives_damage_when_nothing_falls() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "storm_spirit", "count": 3}, {"type": "storm_spirit", "count": 1}]))
	for id in [1, 2]:
		var st: Dictionary = bs.battle.stack_by_id(id)
		var h: Dictionary = bs.battle.spell_forecast("ember", id)[0]
		eq(h["kills"], 0, "Ember Bolt cannot kill a Storm Spirit")
		bs._pick_spell("ember")
		_tap(bs, bs._px(st["pos"]))
		var effect := "it survives" if st["count"] == 1 else "none fall"
		eq(bs._info.text, "Cast Ember Bolt on %s: %d damage, %s. Tap again to cast." % [bs._name(st), h["dmg"], effect], "Ember hint")
		eq(bs._pv["text"], "%d dmg" % h["dmg"], "Ember label on the field")
		bs.handle_back()
	eq(bs.battle.commands.size(), 0, "no order")
	_close(bs)

## How much of the other figures the pills in `place` hide.
func _cover(bs: Control, place: Array, target: int) -> float:
	var area := 0.0
	for p in place:
		for f: Rect2 in bs._figure_rects(target):
			area += (p["rect"] as Rect2).intersection(f).get_area()
	return area

## The kill label and the counter label over a target with another stack
## touching it from above move under the target's feet, where they hide no
## other figure. In a group of touching stacks on the top row they go beside
## the target, below the top bar, where they hide almost nothing.
func test_preview_labels_avoid_touching_stacks() -> void:
	for w in [1280, 1560, 1600]:
		var data := _data([{"type": "hillrunner", "count": 4}], [{"type": "fog_wisp", "count": 30}, {"type": "dusk_moth", "count": 5}])
		var bs := _screen_sized(data, Vector2(w, 720))
		bs._layout()
		bs.battle.stacks[1]["pos"] = Vector2i(4, 2)
		bs.battle.stacks[2]["pos"] = Vector2i(4, 1)
		bs._sync_all()
		eq(bs.battle.active()["type"], "hillrunner", "%d: the Hillrunners act" % w)
		_tap(bs, bs._px(Vector2i(4, 2)) + Vector2(-bs.R * 0.6, 0))
		eq(bs.sel_target, 1, "%d: the wisps are the target" % w)
		check(bs._pv.get("react", "") != "", "%d: the preview has a counter label" % w)
		var font: Font = bs.get_theme_default_font()
		var lines := [[bs._pv["text"], UI.RED, 22], [bs._pv["react"], UI.RED, 17]]
		var place: Array = bs._pill_layout(font, 1, lines)
		var above: Array = bs._pills_at(font, bs._feet(1).x, bs._feet(1).y - bs._sprite_size("fog_wisp").y - 16.0, -32.0, lines)
		check(_cover(bs, above, 1) > 0.0, "%d: over the head the labels would hide the moths" % w)
		eq(_cover(bs, place, 1), 0.0, "%d: the chosen labels hide no other figure" % w)
		for p in place:
			var r: Rect2 = p["rect"]
			check(r.position.y >= 84.0 and r.end.y <= 720.0 - 112.0 and r.position.x >= 0.0 and r.end.x <= w, "%d: label %s stays in the field" % [w, r])
		_close_sized(bs)
		# The same group on the top row, with a third stack touching from below.
		data = _data([{"type": "hillrunner", "count": 4}], [{"type": "fog_wisp", "count": 30}, {"type": "dusk_moth", "count": 5}, {"type": "coal_sprite", "count": 6}])
		bs = _screen_sized(data, Vector2(w, 720))
		bs._layout()
		bs.battle.stacks[1]["pos"] = Vector2i(5, 0)
		bs.battle.stacks[2]["pos"] = Vector2i(4, 1)
		bs.battle.stacks[3]["pos"] = Vector2i(5, 1)
		bs._sync_all()
		_tap(bs, bs._px(Vector2i(5, 0)) + Vector2(0, -bs.R * 0.9))
		eq(bs.sel_target, 1, "%d: the wisps on the top row are the target" % w)
		lines = [[bs._pv["text"], UI.RED, 22], [bs._pv.get("react", "Counter"), UI.RED, 17]]
		place = bs._pill_layout(font, 1, lines)
		var under: Array = bs._pills_at(font, bs._feet(1).x, bs._feet(1).y + 40.0, 32.0, lines)
		var area := 0.0
		for p in place:
			area += (p["rect"] as Rect2).get_area()
		check(_cover(bs, under, 1) > 0.25 * area, "%d: under the feet the labels would hide the row below" % w)
		check(_cover(bs, place, 1) < 0.05 * area, "%d: the top-row labels hide %d px² of %d" % [w, _cover(bs, place, 1), area])
		for p in place:
			var r: Rect2 = p["rect"]
			check(r.position.y >= 84.0 and r.end.y <= 720.0 - 112.0, "%d: top-row label %s stays below the top bar" % [w, r])
		_close_sized(bs)

## The counter-strike label has no minus sign in front of a range.
func test_counter_label_reads_as_a_loss() -> void:
	var bs := _screen(_data([{"type": "hillrunner", "count": 4}], [{"type": "fog_wisp", "count": 30}]), {1: Vector2i(4, 3)})
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	var react: String = bs._pv.get("react", "")
	check(react.begins_with("Counter: lose "), "counter label: " + react)
	check(not react.contains("-"), "counter label without a minus sign: " + react)
	_close(bs)

## With luck, the preview hint gives the chance of a lucky double blow, which
## the kill range leaves out. Without luck it says nothing about luck.
func test_preview_hint_names_the_luck_chance() -> void:
	var data := _data([{"type": "hillrunner", "count": 4}], [{"type": "fog_wisp", "count": 30}])
	var bs := _screen(data, {1: Vector2i(4, 3)})
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	check(not bs._info.text.contains("Luck"), "no luck note without luck: " + bs._info.text)
	_close(bs)
	data["hero"]["luck"] = 2
	bs = _screen(data, {1: Vector2i(4, 3)})
	_tap(bs, bs._px(bs.battle.stack_by_id(1)["pos"]))
	check(bs._info.text.contains("Luck may double it (16%)."), "attack hint with luck 2: " + bs._info.text)
	var hint: String = bs._info.text
	_close(bs)
	bs = _screen_sized(data, Vector2(1280, 720))
	bs._info.text = hint
	var bar := _settled_bar(bs)
	check(bar.size.y <= 66.0 and bs._info.get_line_count() <= 2, "the luck hint fits the bar at 1280: %d px, %d lines" % [bar.size.y, bs._info.get_line_count()])
	_close_sized(bs)
	data = _data([{"type": "briar_scout", "count": 6}], [{"type": "fog_wisp", "count": 10}])
	data["hero"]["luck"] = 1
	bs = _screen(data)
	_tap(bs, bs._px(bs.battle.side_alive("enemy")[0]["pos"]))
	check(bs._info.text.contains("Luck may double it (8%)."), "shot hint with luck 1: " + bs._info.text)
	_close(bs)

## In Quick combat the enemy-turn hint does not promise the player a turn.
func test_quick_combat_enemy_hint_skips_to_the_result() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 6}], [{"type": "fog_wisp", "count": 12}]))
	bs._quick()
	bs._quick()
	check(bs.battle.auto_player, "Quick combat runs")
	var found := false
	while bs._ev_i < bs.battle.events.size():
		var e := _play_one(bs)
		if e["t"] == "turn" and bs.battle.stack_by_id(e["id"])["side"] == "enemy":
			found = true
			check(bs._info.text.ends_with("Tap to skip to the result."), "enemy hint in Quick combat: " + bs._info.text)
			break
	check(found, "an enemy turn played in Quick combat")
	_close(bs)

## With one stack fallen and the rest unhurt, the spellbook says that Mend
## cannot raise a fallen stack, not that everyone is at full health.
func test_mend_reason_after_a_whole_stack_falls() -> void:
	var b := Battle.new()
	b.setup(_data([{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5}], [{"type": "fog_wisp", "count": 6}]))
	b.start()
	var book = load("res://ui/spellbook.gd").new()
	book.setup(b, func(_k): pass, func(): pass)
	eq(book._reason("mend", true), "Everyone is at full health", "Mend reason with every stack unhurt")
	b.stacks[1]["count"] = 0
	b.stacks[1]["top_hp"] = 0
	check(not b.spell_has_target("mend"), "the rules refuse Mend on the fallen scouts")
	eq(book._reason("mend", true), "Mend cannot raise a fallen stack", "Mend reason after the scouts fell")
	book.free()

## At the last player turn of a round, the bar still shows who acts next: the
## two fast wisp stacks that open the next round, each stack once.
func test_order_bar_shows_the_next_round_at_the_end_of_a_round() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5}, {"type": "bell_warden", "count": 2}],
		[{"type": "fog_wisp", "count": 6}, {"type": "fog_wisp", "count": 6}]))
	var seen := 0
	for i in 8:
		if bs.battle.outcome != "":
			break
		if bs.battle.queue.is_empty() and bs.battle.waited.is_empty():
			seen += 1
			bs._refresh_hud()
			var ids: Array = bs.battle.turn_order(9)
			eq(ids[0], bs.battle.active_id, "round %d: the acting stack comes first" % bs.battle.round_no)
			check(ids.has(3) and ids.has(4), "round %d, last turn: bar order %s lists both wisp stacks" % [bs.battle.round_no, ids])
			eq(ids.size(), bs.battle.side_alive("player").size() + bs.battle.side_alive("enemy").size(), "round %d: each living stack once" % bs.battle.round_no)
			eq(bs._order_row.get_child_count(), ids.size(), "round %d: bar slots" % bs.battle.round_no)
		bs._command({"t": "defend"})
		_finish(bs)
	check(seen > 0, "the test reached the last turn of a round")
	_close(bs)

# --- Result in pictures ----------------------------------------------------

## A won battle at `id`. The hero starts with `xp`. Each enemy stack loses
## `enemy_lost` creatures, or all of them when it is negative, and the first
## player stack loses `player_lost`.
func _won_screen(id: String, xp: int, enemy_lost: int, player_lost: int) -> Control:
	game.new_game("guardian", 5)
	game.state["army"] = [{"type": "quay_guard", "count": 12}, {"type": "briar_scout", "count": 6}, {"type": "hillrunner", "count": 2}]
	game.state["hero"]["xp"] = xp
	var b: Battle = game.begin_battle(id)
	var bs: Control = BattleScreen.new()
	bs.setup(b, id)
	bs.size = Vector2(1280, 720)
	game.get_tree().root.add_child(bs)
	bs._layout()
	_finish(bs)
	for s in b.stacks:
		if s["side"] == "enemy":
			s["count"] = 0 if enemy_lost < 0 else maxi(0, int(s["start_count"]) - enemy_lost)
	for s in b.stacks:
		if s["side"] == "player":
			s["count"] = maxi(0, int(s["start_count"]) - player_lost)
			break
	b.outcome = "win"
	bs._show_result()
	return bs

func _stacks(bs: Control, side: String) -> Array:
	return bs.battle.stacks.filter(func(s): return s["side"] == side)

## The result shows one tile for each stack on both sides, with the number
## each stack lost, and keeps every line of text and the Continue button.
func test_result_has_a_tile_for_each_stack() -> void:
	var bs := _won_screen("glade_wisps", 0, -1, 3)
	var mine: Node = bs._result_panel.find_child("PlayerTiles", true, false)
	var theirs: Node = bs._result_panel.find_child("EnemyTiles", true, false)
	check(mine != null and theirs != null, "both rows of tiles")
	if mine == null or theirs == null:
		_close(bs)
		return
	eq(mine.get_child_count(), _stacks(bs, "player").size(), "a tile for each of the player's stacks")
	eq(theirs.get_child_count(), _stacks(bs, "enemy").size(), "a tile for each enemy stack")
	var lost := []
	for t in mine.get_children():
		lost.append(t.lost)
	eq(lost, [3, 0, 0], "the number each player stack lost")
	for i in theirs.get_child_count():
		var s: Dictionary = _stacks(bs, "enemy")[i]
		eq(theirs.get_child(i).lost, int(s["start_count"]), "enemy stack %d is defeated" % i)
		eq(theirs.get_child(i).count, 0, "enemy stack %d has none left" % i)
	var shown := _texts(bs._result_panel)
	check("Victory" in shown, "the heading: %s" % [shown])
	check("Your losses: 3 Quay Guards" in shown, "your losses line: %s" % [shown])
	check(shown.any(func(t): return t.begins_with("Enemy losses: ")), "the enemy losses line")
	check("Experience: +%d" % bs._res["xp"] in shown, "the experience line: %s" % [shown])
	check(_find(bs._result_panel, "Button", "Continue") != null, "Continue stays")
	check(bs._result_panel.find_child("Lantern", true, false) == null, "a plain battle shows no lantern")
	_close(bs)

## The "Level up!" mark is there only when the battle's experience reaches a
## new level. The bar fills from the experience before the battle.
func test_level_mark_only_when_the_level_rises() -> void:
	var bs := _won_screen("glade_wisps", Progression.LEVEL_XP[1] - 1, -1, 0)
	check(int(bs._res["xp"]) > 0, "the battle gives experience")
	var bar: Node = bs._result_panel.find_child("Experience", true, false)
	check(bar != null, "the experience row")
	var mark: Control = bs._result_panel.find_child("LevelMark", true, false)
	check(mark != null, "the level mark from 59 experience")
	eq(_find(bs._result_panel, "Label", "Level up!") != null, true, "the mark says Level up!")
	# The mark shows when the bar has filled.
	var filling: Control = null
	for n in bs._result_panel.find_children("*", "Control", true, false):
		if n.has_method("final_fill"):
			filling = n
	if mark != null and filling != null:
		eq(mark.modulate.a, 0.0, "the mark waits for the bar")
		filling._process(XpBar.FILL_TIME + 0.01)
		eq(mark.modulate.a, 1.0, "the mark shows once the bar is full")
	_close(bs)
	# With reduced motion the bar is full at once, and so is the mark.
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	bs = _won_screen("glade_wisps", Progression.LEVEL_XP[1] - 1, -1, 0)
	mark = bs._result_panel.find_child("LevelMark", true, false)
	check(mark != null and mark.modulate.a == 1.0, "with reduced motion the mark shows at once")
	Sound.reduced_motion = was
	_close(bs)
	bs = _won_screen("glade_wisps", Progression.LEVEL_XP[3], 1, 0)
	var gain := int(bs._res["xp"])
	check(gain > 0 and Progression.LEVEL_XP[3] + gain < Progression.LEVEL_XP[4], "a small win: +%d" % gain)
	check(bs._result_panel.find_child("LevelMark", true, false) == null, "no level mark without a new level")
	var xp_bar: Control = null
	for n in bs._result_panel.find_children("*", "Control", true, false):
		if n.has_method("final_fill"):
			xp_bar = n
	check(xp_bar != null, "the experience bar")
	if xp_bar != null:
		eq(xp_bar.xp_from, Progression.LEVEL_XP[3], "the bar starts at the experience before the battle")
		eq(xp_bar.xp_to, Progression.LEVEL_XP[3] + gain, "the bar ends at the experience after it")
	_close(bs)

## When one battle gives two levels, the bar names the level the hero
## reaches, and the mark says so. One level names the next level.
func test_two_levels_at_once_name_the_level_reached() -> void:
	var bar: Control = XpBar.new(299, 505)
	eq(bar.levels_gained(), 2, "299 to 505 experience gives two levels")
	eq(bar.right_label(), "Level 5", "the right end names level 5")
	bar.free()
	bar = XpBar.new(299, 350)
	eq(bar.right_label(), "Level 4", "one level names the next level")
	bar.free()
	bar = XpBar.new(310, 350)
	eq(bar.right_label(), "Level 5", "no new level names the next level")
	bar.free()
	var row: Control = Pictures.xp_row(206, 299, 505)
	eq(_find(row, "Label", "2 levels up!") != null, true, "the mark says 2 levels up!")
	row.free()

## The first tap on Quick combat says what it costs: the hero may spend mana,
## and losses stay after a win. The mana sentence comes only when the fight
## on its own would cast. The question changes nothing in the battle.
func test_quick_combat_asks_with_its_costs() -> void:
	var data := _data([{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 9}], [{"type": "fog_wisp", "count": 8}])
	var bs := _screen(data)
	var events: int = bs.battle.events.size()
	bs._quick()
	eq(bs._info.text, "Fight automatically? Your hero may spend mana. Losses stay after a win. Tap again.", "the question with spells")
	eq(bs.battle.events.size(), events, "events after the question")
	eq(bs.battle.commands.size(), 0, "orders after the question")
	eq(int(bs.battle.hero["mana"]), 30, "mana after the question")
	check(not bs.battle.auto_player, "the army waits for the second tap")
	bs._quick()
	check(bs.battle.auto_player, "the second tap starts Quick combat")
	_close(bs)
	data["hero"]["spells"] = []
	bs = _screen(data)
	bs._quick()
	eq(bs._info.text, "Fight automatically? Losses stay after a win. Tap again.", "the question without spells")
	_close(bs)

## A win that spent mana shows a blue drop with the mana before and after.
## A win that spent none, and a defeat, which gives the mana back, show none.
func test_result_shows_the_mana_a_win_spent() -> void:
	var bs := _won_screen("glade_wisps", 0, -1, 0)
	check(bs._result_panel.find_child("Mana", true, false) == null, "no mana row when no mana was spent")
	_close(bs)
	game.new_game("guardian", 5)
	game.state["hero"]["mana"] = 10
	var b: Battle = game.begin_battle("glade_wisps")
	b.apply({"t": "auto"})
	eq(b.outcome, "win", "Quick combat wins the glade")
	check(int(b.hero["mana"]) < 10, "Quick combat spent mana: %d left" % int(b.hero["mana"]))
	bs = BattleScreen.new()
	bs.setup(b, "glade_wisps")
	bs.size = Vector2(1280, 720)
	game.get_tree().root.add_child(bs)
	bs._layout()
	_finish(bs)
	bs._show_result()
	var row: Node = bs._result_panel.find_child("Mana", true, false)
	check(row != null, "the result has a mana row")
	if row != null:
		check(row.get_child(0).get("kind") == "mana", "the row starts with a mana drop")
		eq((row.get_child(1) as Label).text, "Mana: 10 → %d" % int(b.hero["mana"]), "mana before and after")
	eq(int(game.state["hero"]["mana"]), int(b.hero["mana"]), "the hero keeps the mana that is left")
	_close(bs)
	bs = _lost_screen(func(s): s["gold"] = 520)
	bs.battle.hero["mana"] = 0
	bs._build_result()
	check(bs._result_panel.find_child("Mana", true, false) == null, "no mana row after a defeat")
	_close(bs)

## A lantern battle shows the lantern, lit after a win.
func test_lantern_battle_result_shows_the_lantern() -> void:
	var bs := _won_screen("lantern_market", 0, -1, 0)
	var lamp: Node = bs._result_panel.find_child("Lantern", true, false)
	check(lamp != null, "the lantern on the result")
	if lamp != null:
		eq(lamp.kind, "lantern", "the lantern is lit")
	_close(bs)

## A defeat shows the same tiles, and its buttons in the same order.
func test_defeat_result_has_tiles_and_the_same_buttons() -> void:
	var bs := _lost_screen(func(s): s["gold"] = 520)
	var mine: Node = bs._result_panel.find_child("PlayerTiles", true, false)
	check(mine != null and mine.get_child_count() == _stacks(bs, "player").size(), "a tile for each stack after a defeat")
	check(bs._result_panel.find_child("Experience", true, false) == null, "no experience bar after a defeat")
	var names := []
	for b in bs._result_panel.find_children("*", "Button", true, false):
		names.append(b.text)
	eq(names, ["Try again", "Back to the map"], "the buttons in order")
	_close(bs)

## A battle that an earlier build saved mid-fight still ends with a working
## result: tiles for every stack and the button back to the map.
func test_an_old_saved_battle_ends_with_a_result_in_pictures() -> void:
	var dir := "res://tests/old_saves/"
	var path := "user://celebration_old_battle.json"
	var was: String = game.save_path
	game.save_path = path
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var w := FileAccess.open(path, FileAccess.WRITE)
		w.store_string(FileAccess.get_file_as_string(dir + f))
		w.close()
		check(game.load_game(), f + " loads")
		var id: String = game.state["battle"]["setup"]["object_id"]
		var b: Battle = game.resume_battle()
		if b.outcome == "":
			b.apply({"t": "auto"})
		var bs: Control = BattleScreen.new()
		bs.setup(b, id)
		bs.size = Vector2(1280, 720)
		game.get_tree().root.add_child(bs)
		bs._layout()
		_finish(bs)
		bs._show_result()
		check(bs._result_panel != null, f + ": the result opens")
		if bs._result_panel != null:
			var mine: Node = bs._result_panel.find_child("PlayerTiles", true, false)
			var theirs: Node = bs._result_panel.find_child("EnemyTiles", true, false)
			eq(mine.get_child_count() if mine else -1, _stacks(bs, "player").size(), f + ": player tiles")
			eq(theirs.get_child_count() if theirs else -1, _stacks(bs, "enemy").size(), f + ": enemy tiles")
			var leave := "Continue" if b.outcome == "win" else "Back to the map"
			var btn: Button = _find(bs._result_panel, "Button", leave)
			check(btn != null and not btn.disabled, f + ": %s can be pressed" % leave)
		_close(bs)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	game.save_path = was
	game.new_game("guardian", 5)

# --- The mill's battlefield and crowded count plates -----------------------

## The mill road and the mill lantern have their own field: not the glade's
## painting, with a windmill in it and a well among the obstacles.
func test_the_mill_battles_have_their_own_field() -> void:
	var expect := {"glade_wisps": "glade", "mill_drakes": "mill", "lantern_mill": "mill",
		"bridge_sentries": "meadow", "moth_guard": "meadow", "lantern_market": "market",
		"lantern_breakwater": "shore"}
	for id in expect:
		var bs: Control = BattleScreen.new()
		bs.setup(Battle.new(), id)
		eq(bs.terrain, expect[id], id + " terrain")
		bs.free()
	check(BattleScreen.OBSTACLE_ART.has("mill"), "the mill has its own obstacles")
	check("well" in BattleScreen.OBSTACLE_ART["mill"], "a well stands on the mill road")
	check(BattleScreen.OBSTACLE_ART["mill"] != BattleScreen.OBSTACLE_ART["glade"], "not the glade's obstacles")
	var Art: Script = load("res://assets/art/art.gd")
	check((Art.battlefield("mill") as AtlasTexture).atlas != (Art.battlefield("glade") as AtlasTexture).atlas,
		"the mill has its own painting, not the glade's")

## Two stacks that stand face to face in one row keep their count plates
## apart. A stack alone, or with stacks on both sides, keeps its plate at its
## front corner.
func test_count_plates_of_stacks_face_to_face_do_not_touch() -> void:
	var bs := _screen(_data([{"type": "quay_guard", "count": 12}, {"type": "briar_scout", "count": 6}],
		[{"type": "fog_wisp", "count": 20}, {"type": "fog_wisp", "count": 3}]))
	# Placed after the first turns, as the field shows them while the player decides.
	var cells := [Vector2i(5, 3), Vector2i(1, 5), Vector2i(6, 3), Vector2i(9, 1)]
	for i in cells.size():
		bs.battle.stacks[i]["pos"] = cells[i]
		bs.battle.stacks[i]["count"] = bs.battle.stacks[i]["start_count"]
	bs._sync_all()
	var guard: Dictionary = bs.battle.stacks[0]
	var wisp: Dictionary = bs.battle.stacks[2]
	var a: Rect2 = bs._plate_rect(bs.disp[0]["pos"], bs._plate_side(guard))
	var b: Rect2 = bs._plate_rect(bs.disp[2]["pos"], bs._plate_side(wisp))
	# At their front corners the two plates would stand a few pixels apart, and
	# a long count or a ward shield would join them. Apart, a hex lies between.
	var gap := maxf(b.position.x - a.end.x, a.position.x - b.end.x)
	check(gap >= bs.R, "the plates stand a hex apart: %.0f px" % gap)
	eq(bs._plate_side(bs.battle.stacks[1]), bs._rest_face(bs.battle.stacks[1]), "a lone stack keeps its plate at the front")
	# With a stack on both sides, the guard's plate stays at the front.
	bs.battle.stacks[3]["pos"] = Vector2i(4, 3)
	bs._sync_all()
	eq(bs._plate_side(guard), bs._rest_face(guard), "a stack between two others keeps its plate at the front")

# --- Redraws at rest ------------------------------------------------------------

## A battle at rest redraws at most 30 times a second, so a phone does not draw
## every frame while the player thinks. A touch makes it redraw on every frame
## for a moment, so a tap's highlight shows at once. Reduced motion keeps the
## same pace, because the active ring still pulses. Once ambient motion has
## settled the troops hold still and nothing redraws. Anything that moves
## redraws every frame.
func test_a_battle_at_rest_redraws_at_most_30_times_a_second() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}]))
	check(bs._can_act() and not bs._playing, "the player's turn, at rest")
	bs._schedule_redraw(0.0)
	Calm.pretend_idle(5000)
	var asked := 0
	for i in 60:
		if bs._schedule_redraw(1.0 / 60.0):
			asked += 1
	check(asked >= 28 and asked <= 31, "at rest: %d redraws in 60 frames of a 60 Hz second" % asked)
	Calm.touched()
	asked = 0
	for i in 10:
		if bs._schedule_redraw(1.0 / 60.0):
			asked += 1
	eq(asked, 10, "just after a touch every frame redraws")
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	Calm.pretend_idle(5000)
	asked = 0
	for i in 60:
		if bs._schedule_redraw(1.0 / 60.0):
			asked += 1
	check(asked >= 28 and asked <= 31, "reduced motion: %d redraws in 60 frames" % asked)
	Sound.reduced_motion = was
	Calm.pretend_idle(Calm.SETTLE_AFTER_MS + 1000)
	asked = 0
	for i in 60:
		if bs._schedule_redraw(1.0 / 60.0):
			asked += 1
	eq(asked, 0, "settled: no redraws at rest")
	var t: float = bs._time
	bs._process(0.1)
	eq(bs._time, t, "settled: the troops hold still")
	bs.fx.burst(Vector2(400, 300), Color.WHITE, 4, 50.0, 0.5, 3.0)
	asked = 0
	for i in 10:
		if bs._schedule_redraw(1.0 / 60.0):
			asked += 1
	eq(asked, 10, "a burst of sparks redraws every frame")
	Calm.touched()
	_close(bs)

## A battle at rest redraws on every second frame of a 60 Hz screen, also when
## the frame times jitter a little round 1/60 s.
func test_a_battle_at_rest_keeps_its_pace_when_frame_times_jitter() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	var bs := _screen(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 6}]))
	bs._schedule_redraw(0.0)
	Calm.pretend_idle(5000)
	var asked := 0
	for i in 60:
		if bs._schedule_redraw(0.0166 if i % 2 == 0 else 0.0167):
			asked += 1
	check(asked >= 29 and asked <= 31, "60 frames of about 1/60 s: %d redraws" % asked)
	Calm.touched()
	_close(bs)

# --- The mill's windmill and forecasts in a crowd --------------------------

## The windmill in the mill painting stands beside the field at the three
## screen sizes, clear of every hex, so no stack, count plate or obstacle can
## stand on it. The painting still covers the screen, and some of the
## windmill shows.
func test_the_mill_windmill_stands_clear_of_the_field() -> void:
	var data := _data([{"type": "quay_guard", "count": 12}], [{"type": "reed_drake", "count": 4}])
	for w in [1600, 1560, 1280]:
		var bs := _screen_sized(data, Vector2(w, 720))
		bs.setup(bs.battle, "mill_drakes")
		bs._layout()
		if not bs.has_method("_windmill_rect"):
			check(false, "%d: the screen knows where the windmill is" % w)
			_close_sized(bs)
			continue
		var bg: Rect2 = bs._bg_rect()
		check(bg.position.x <= 0.0 and bg.end.x >= w and bg.position.y <= 0.0 and bg.end.y >= 720.0, "%d: the painting covers the screen: %s" % [w, bg])
		var mill: Rect2 = bs._windmill_rect()
		check(mill.position.x < w - 100.0, "%d: at least 100 px of the windmill shows: %s" % [w, mill])
		check(mill.size.y > 300.0, "%d: the windmill keeps its painted size: %s" % [w, mill])
		var hex_right: float = bs._px(Vector2i(Hex.COLS - 1, 1)).x + sqrt(3.0) * bs.R / 2.0
		check(mill.position.x >= hex_right, "%d: the windmill starts at %.0f, right of the field at %.0f" % [w, mill.position.x, hex_right])
		for x in Hex.COLS:
			for y in Hex.ROWS:
				var c: Vector2 = bs._px(Vector2i(x, y))
				for face in [-1.0, 1.0]:
					check(not bs._figure_rect("storm_spirit", c, face).intersects(mill), "%d: a stack on %d,%d stands clear of the windmill" % [w, x, y])
		_close_sized(bs)

## Everything that a forecast pill must never cover, worked out from the
## figures as drawn: the upper part of every figure with its face, every count
## plate and the gold shield of the stack to protect.
func _faces_plates_shields(bs: Control) -> Array:
	var out := []
	for s in bs.battle.stacks:
		if not bs.battle.alive(s):
			continue
		var c: Vector2 = bs.disp[s["id"]]["pos"]
		var sz: Vector2 = bs._sprite_size(s["type"])
		var feet := c + Vector2(0, bs.R * 0.42)
		out.append(Rect2(feet.x - sz.x / 2.0, feet.y - sz.y, sz.x, sz.y * 0.6))
		var side: float = bs._plate_side(s)
		var plate: Rect2 = bs._plate_rect(c, side)
		out.append(plate)
		if bs._protected(s):
			var at := plate.position.x - 14.0 if side > 0 else plate.end.x + 14.0
			out.append(Rect2(at - 15.0, plate.get_center().y - 15.0, 30.0, 30.0))
	return out

## Checks the pills of the current forecast at width `w`: `want` pills, each
## inside the field's band, none over another or over a face, a count plate
## or a shield. A pill takes no tap, so the hex under it answers as before.
func _check_pills(bs: Control, w: int, what: String, want: int) -> void:
	if not bs.has_method("_forecast_layout"):
		check(false, "%d %s: the screen plans its forecast pills" % [w, what])
		return
	var pills: Array = bs._forecast_layout()
	eq(pills.size(), want, "%d %s: pills" % [w, what])
	var keep := _faces_plates_shields(bs)
	for i in pills.size():
		var r: Rect2 = pills[i]["rect"]
		check(r.position.y >= 84.0 and r.end.y <= 720.0 - 112.0 and r.position.x >= 0.0 and r.end.x <= w,
			"%d %s: %s stays in the field" % [w, what, pills[i]["text"]])
		for k: Rect2 in keep:
			check(not r.intersects(k), "%d %s: %s at %s covers nothing at %s" % [w, what, pills[i]["text"], r, k])
		for j in i:
			check(not r.intersects(pills[j]["rect"]), "%d %s: %s and %s apart" % [w, what, pills[i]["text"], pills[j]["text"]])
		var under := Vector2i(bs._cell_at(r.get_center()))
		var pv: Dictionary = bs._pv
		bs._pv = {}
		eq(Vector2i(bs._cell_at(r.get_center())), under, "%d %s: the hex under %s takes the tap" % [w, what, pills[i]["text"]])
		bs._pv = pv

## A forecast never covers a face, a count plate or the gold shield: the
## four Starfall pills over a column of stacks and over a crowd of four in
## the top rows, Starfall and an attack beside the moths with their shield,
## and an attack on a stack in a crowded top row.
func test_forecasts_never_cover_a_face_a_plate_or_a_shield() -> void:
	for w in [1600, 1560, 1280]:
		var data := _data([{"type": "quay_guard", "count": 18}, {"type": "briar_scout", "count": 2}, {"type": "moth_swarm", "count": 20}],
			[{"type": "storm_spirit", "count": 3}, {"type": "coal_sprite", "count": 10}, {"type": "dusk_moth", "count": 6}, {"type": "fog_wisp", "count": 12}])
		data["protect"] = "moth_swarm"
		var bs := _screen_sized(data, Vector2(w, 720))
		bs._layout()
		var place := func(cells: Dictionary) -> void:
			for id in cells:
				bs.battle.stacks[id]["pos"] = cells[id]
			bs._sync_all()
		place.call({3: Vector2i(10, 0), 4: Vector2i(10, 2), 5: Vector2i(10, 4), 6: Vector2i(10, 6)})
		bs.battle.active_id = 0
		bs._pick_spell("starfall")
		_check_pills(bs, w, "Starfall over a column", 4)
		bs.handle_back()
		place.call({3: Vector2i(6, 0), 4: Vector2i(7, 0), 5: Vector2i(6, 1), 6: Vector2i(7, 1)})
		bs._pick_spell("starfall")
		_check_pills(bs, w, "Starfall over a crowd in the top rows", 4)
		bs.handle_back()
		place.call({2: Vector2i(7, 3), 3: Vector2i(8, 3), 4: Vector2i(7, 4), 5: Vector2i(8, 2), 6: Vector2i(7, 2)})
		bs._pick_spell("starfall")
		_check_pills(bs, w, "Starfall beside the shield", 4)
		bs.handle_back()
		bs.battle.active_id = 2
		_tap(bs, bs._px(Vector2i(7, 4)))
		eq(bs.sel_target, 4, "%d: the moths aim at the sprites" % w)
		_check_pills(bs, w, "an attack beside the shield", 2)
		bs.handle_back()
		place.call({0: Vector2i(5, 1), 2: Vector2i(1, 5), 3: Vector2i(6, 0), 4: Vector2i(7, 0), 5: Vector2i(6, 1), 6: Vector2i(7, 1)})
		bs.battle.active_id = 0
		_tap(bs, bs._px(Vector2i(6, 0)))
		eq(bs.sel_target, 3, "%d: the guards aim at the storm spirits" % w)
		_check_pills(bs, w, "an attack on the top row in a crowd", 2)
		_close_sized(bs)

## True when the pills `group` of one forecast could stand somewhere within
## 120 px of the middle of their stack's figure, one under the other, inside
## the screen and the field's band, without covering anything in `keep`.
func _clear_spot_near(bs: Control, w: int, c: Vector2, group: Array, keep: Array) -> bool:
	for dx in range(-120, 121, 8):
		for dy in range(-120, 121, 8):
			var ok := true
			for i in group.size():
				var q: Rect2 = group[i]["rect"]
				q.position = Vector2(c.x + dx, c.y - 40.0 + dy + 32.0 * i) - q.size / 2.0
				if q.position.x < 0.0 or q.end.x > w or q.position.y < 84.0 or q.end.y > 720.0 - 112.0:
					ok = false
				for k: Rect2 in keep:
					ok = ok and not q.intersects(k)
				if not ok:
					break
			if ok:
				return true
	return false

## Two armies of seven kinds, crowded into the upper rows, with large counts.
## Each Starfall pill and each shot or attack forecast stands clear of every
## face, count plate and shield, unless no place near its stack is clear of
## them, of the ghost of the acting stack and of the other pills.
func test_a_crowd_of_fourteen_stacks_keeps_its_faces_clear() -> void:
	var kinds := ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "fog_wisp", "coal_sprite"]
	var foes := ["storm_spirit", "coal_sprite", "dusk_moth", "fog_wisp", "reed_drake", "moth_swarm", "bell_warden"]
	var rng := RandomNumberGenerator.new()
	var avoidable := 0
	var pills := 0
	for w in [1600, 1560, 1280]:
		for trial in 6:
			rng.seed = trial * 977 + w
			var player := []
			var enemy := []
			for i in 7:
				player.append({"type": kinds[i], "count": rng.randi_range(1, 999)})
				enemy.append({"type": foes[i], "count": rng.randi_range(1, 999)})
			var data := _data(player, enemy)
			data["protect"] = "moth_swarm"
			data["hero"]["mana"] = 99
			var bs := _screen_sized(data, Vector2(w, 720))
			bs._layout()
			var cells := []
			for x in range(3, 10):
				for y in 4:
					cells.append(Vector2i(x, y))
			for i in range(cells.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var t: Vector2i = cells[i]
				cells[i] = cells[j]
				cells[j] = t
			for id in bs.battle.stacks.size():
				bs.battle.stacks[id]["pos"] = cells[id]
			bs._sync_all()
			var keep := _faces_plates_shields(bs)
			bs.battle.active_id = 1
			bs._pick_spell("starfall")
			var layout: Array = bs._forecast_layout()
			for i in layout.size():
				pills += 1
				var others := keep.duplicate()
				for j in layout.size():
					if j != i:
						others.append(layout[j]["rect"])
				if _covers(layout[i]["rect"], others):
					var owner: int = layout[i].get("target", bs._pv["multi"].filter(func(m): return m["text"] == layout[i]["text"])[0]["target"])
					var strict: Array = bs._keep_clear()
					for j in layout.size():
						if j != i:
							strict.append(layout[j]["rect"])
					if _clear_spot_near(bs, w, bs.disp[owner]["pos"], [layout[i]], strict):
						avoidable += 1
						check(false, "%d crowd %d: Starfall's %s covers a face, a plate, a shield or a pill" % [w, trial, layout[i]["text"]])
			bs.handle_back()
			for e in range(7, 14):
				bs.battle.active_id = 1
				_tap(bs, bs._px(bs.battle.stacks[e]["pos"]))
				if bs._pv.is_empty():
					bs.handle_back()
					continue
				layout = bs._forecast_layout()
				var hit := false
				for p in layout:
					pills += 1
					hit = hit or _covers(p["rect"], keep)
				if hit and _clear_spot_near(bs, w, bs.disp[bs._pv["target"]]["pos"], layout, bs._keep_clear()):
					avoidable += 1
					check(false, "%d crowd %d: the forecast on stack %d covers a face, a plate or a shield" % [w, trial, e])
				bs.handle_back()
			_close_sized(bs)
	check(pills > 300, "the crowds show many forecasts: %d" % pills)
	eq(avoidable, 0, "forecasts that cover a face, a plate or a shield where a clear place was near")

func _covers(r: Rect2, keep: Array) -> bool:
	for k: Rect2 in keep:
		if r.intersects(k):
			return true
	return false

## In a battle the spellbook covers the whole field on an opaque backdrop,
## with the same layout as in town, at 1600, 1560 and 1280. Choosing a spell
## closes the book and shows its targets on the field. Android Back closes
## the book without an order.
func test_the_battle_spellbook_covers_the_field() -> void:
	for w in [1600, 1560, 1280]:
		var bs := _screen_sized(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 7}]), Vector2(w, 720))
		bs._open_spells()
		eq(BookChecks.problems(bs._spell_popup, bs.get_parent().get_global_rect()), [], "width %d" % w)
		check(bs.handle_back() and bs._spell_popup == null, "width %d: Back closes the book" % w)
		eq(bs.battle.commands.size(), 0, "width %d: Back gives no order" % w)
		bs._open_spells()
		var book: Control = bs._spell_popup.find_child("Spellbook", true, false)
		book.cards["ember"].pressed.emit()
		check(bs._spell_popup == null, "width %d: a chosen spell closes the book" % w)
		eq(bs.spell_mode, "ember", "width %d: the field asks for a target" % w)
		eq(bs.battle.commands.size(), 0, "width %d: choosing casts nothing" % w)
		_close_sized(bs)

## On a phone with a cutout the battle keeps to the safe area, and its
## painting reaches into the strip beside the cutout. The spellbook's backdrop
## covers that strip too, while its pages stay inside the safe area.
func test_the_battle_spellbook_backdrop_covers_the_strip_beside_a_cutout() -> void:
	var bs := _screen_sized(_data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 7}]), Vector2(1232, 720))
	var host: Control = bs.get_parent()
	var window: Rect2 = host.get_viewport().get_visible_rect()
	host.position = Vector2(window.size.x - 1232.0, 0)
	await game.get_tree().process_frame
	bs._open_spells()
	eq(BookChecks.problems(bs._spell_popup, host.get_global_rect()), [], "the book in the safe area, the backdrop over the window")
	var back: Control = bs._spell_popup.get_node("Backdrop")
	check(back.get_global_rect().position.x <= 0.0, "the backdrop covers the strip beside the cutout: %s" % back.get_global_rect())
	# A half turn moves the cutout to the other side without a new window size.
	host.position = Vector2.ZERO
	await game.get_tree().process_frame
	eq(BookChecks.problems(bs._spell_popup, host.get_global_rect()), [], "after a half turn")
	check(back.get_global_rect().end.x >= window.end.x, "the backdrop covers the strip on the other side: %s" % back.get_global_rect())
	_close_sized(bs)

## A spell new to the spellbook puts a gold mark on Spells. Opening the book
## removes it, also for the next battle.
func test_spells_carries_a_mark_for_a_new_spell() -> void:
	game.new_game("spellcaster", 41)
	Town.restore(game.state["town"], "study")
	var data := _data([{"type": "quay_guard", "count": 10}], [{"type": "fog_wisp", "count": 7}])
	data["hero"]["spells"] = game.stats()["spells"]
	var bs := _screen_sized(data, Vector2(1280, 720))
	var mark: Control = bs._btn_spell.get_node("NewMark")
	check(mark.visible, "Spells carries the mark")
	check(bs._btn_spell.get_global_rect().encloses(mark.get_global_rect()), "the mark sits on the button")
	bs._open_spells()
	var book: Control = bs._spell_popup.find_child("Spellbook", true, false)
	eq(book.fresh, ["mend", "ward"], "the book marks the Lamp Study's spells")
	check(not mark.visible, "the open book removes the mark from Spells")
	bs.handle_back()
	_close_sized(bs)
	var again := _screen_sized(data, Vector2(1280, 720))
	check(not again._btn_spell.get_node("NewMark").visible, "the next battle has no mark")
	_close_sized(again)
