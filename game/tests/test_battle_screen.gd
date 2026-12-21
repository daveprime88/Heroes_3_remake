extends "res://tests/test_case.gd"
## The battle screen's input rules, driven without a window. Taps go through
## _gui_input() exactly as a touch would. Animations never advance here, so a
## tap during playback always finds the screen still playing.

var BattleScreen: Script = load("res://ui/battle_screen.gd")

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
