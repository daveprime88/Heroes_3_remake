extends "res://tests/test_case.gd"

func _setup(seed_value: int = 7) -> Dictionary:
	return {
		"player": [{"type": "quay_guard", "count": 12}, {"type": "briar_scout", "count": 6}, {"type": "hillrunner", "count": 2}],
		"enemy": [{"type": "fog_wisp", "count": 10}, {"type": "coal_sprite", "count": 5}],
		"hero": {"attack": 1, "defense": 1, "power": 2, "mana": 20, "luck": 1, "morale": 1, "spells": ["glimmer", "ember"]},
		"seed": seed_value, "obstacles": 4,
	}

## Plays a battle to the end by always choosing quick combat.
func _auto(data: Dictionary) -> Battle:
	var b := Battle.new()
	b.setup(data)
	b.start()
	b.apply({"t": "auto"})
	return b

func test_same_seed_and_commands_give_identical_events() -> void:
	var a := _auto(_setup(11))
	var b := _auto(_setup(11))
	eq(a.outcome, b.outcome, "outcome")
	eq(JSON.stringify(Game._to_json(a.events)), JSON.stringify(Game._to_json(b.events)), "event stream")
	eq(a.rng.state, b.rng.state, "next random draw after the battle")

func test_replay_rebuilds_a_battle_mid_fight() -> void:
	var b := Battle.new()
	b.setup(_setup(5))
	b.start()
	var s := b.active()
	check(s["side"] == "player", "player acts first with faster or equal stacks")
	b.apply({"t": "defend"})
	b.apply({"t": "wait"})
	var r := Battle.replay(_setup(5), b.commands)
	eq(JSON.stringify(Game._to_json(r.stacks)), JSON.stringify(Game._to_json(b.stacks)), "stacks after replay")
	eq(r.active_id, b.active_id, "active stack after replay")
	eq(r.rng.state, b.rng.state, "random state after replay")

func test_retaliation_happens_once_per_round() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "hillrunner", "count": 5}, {"type": "hillrunner", "count": 5}],
		"enemy": [{"type": "reed_drake", "count": 4}], "hero": {}, "seed": 3, "obstacles": 0})
	var drake: Dictionary = b.stacks[2]
	drake["pos"] = Vector2i(2, 3)
	b.stacks[0]["pos"] = Vector2i(1, 3)
	b.stacks[1]["pos"] = Vector2i(1, 2)
	b.start()
	var first := b.active()
	b.apply({"t": "attack", "target": 2, "from": [first["pos"].x, first["pos"].y]})
	var retaliations := b.events.filter(func(e): return e["t"] == "attack" and e["kind"] == "retaliate")
	eq(retaliations.size(), 1, "first attack draws one retaliation")
	check(not drake["reaction"], "the drake used its reaction")
	var second := b.active()
	if second["side"] == "player":
		b.apply({"t": "attack", "target": 2, "from": [second["pos"].x, second["pos"].y]})
		retaliations = b.events.filter(func(e): return e["t"] == "attack" and e["kind"] == "retaliate")
		eq(retaliations.size(), 1, "second attack in the same round draws no retaliation")

func test_steadfast_guard_strikes_back_every_time() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}],
		"enemy": [{"type": "fog_wisp", "count": 3}, {"type": "fog_wisp", "count": 3}], "hero": {}, "seed": 4, "obstacles": 0})
	b.stacks[0]["pos"] = Vector2i(5, 3)
	b.stacks[1]["pos"] = Vector2i(6, 3)
	b.stacks[2]["pos"] = Vector2i(4, 3)
	b.start()
	var rets := b.events.filter(func(e): return e["t"] == "attack" and e["kind"] == "retaliate" and e["id"] == 0)
	eq(rets.size(), 2, "the Quay Guard strikes back at both wisp attacks")

func test_walking_away_never_provokes_a_strike() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "briar_scout", "count": 5}],
		"enemy": [{"type": "reed_drake", "count": 2}], "hero": {}, "seed": 9, "obstacles": 0})
	b.stacks[0]["pos"] = Vector2i(5, 3)
	b.stacks[1]["pos"] = Vector2i(6, 3)
	b.stacks[0]["haste"] = 0
	b.round_no = 1
	b.active_id = 0
	var before: int = b.stacks[0]["count"]
	b._do_move(b.stacks[0], Vector2i(2, 3))
	eq(b.stacks[0]["count"], before, "scout count after leaving the drake's reach")
	eq(b.events.filter(func(e): return e["t"] == "attack").size(), 0, "no attack events from moving")

func test_shooter_cannot_shoot_when_an_enemy_is_adjacent() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "briar_scout", "count": 5}],
		"enemy": [{"type": "fog_wisp", "count": 2}], "hero": {}, "seed": 2, "obstacles": 0})
	b.stacks[1]["pos"] = Vector2i(1, b.stacks[0]["pos"].y)
	check(not b.can_shoot(b.stacks[0]), "adjacent enemy blocks shooting")
	b.stacks[1]["pos"] = Vector2i(8, 3)
	check(b.can_shoot(b.stacks[0]), "distant enemy allows shooting")

func test_preview_bounds_contain_the_actual_result() -> void:
	for seed_value in range(1, 25):
		var b := Battle.new()
		b.setup({"player": [{"type": "quay_guard", "count": 12}],
			"enemy": [{"type": "fog_wisp", "count": 9}], "hero": {"attack": 1}, "seed": seed_value, "obstacles": 0})
		b.stacks[0]["pos"] = Vector2i(4, 3)
		b.stacks[1]["pos"] = Vector2i(6, 3)
		b.round_no = 1
		b.active_id = 0
		var p := b.preview(0, 1, Vector2i(5, 3), "melee")
		b.apply({"t": "attack", "target": 1, "from": [5, 3]})
		var hit: Dictionary = b.events.filter(func(e): return e["t"] == "attack" and e["kind"] == "melee")[0]
		check(hit["kills"] >= p["kmin"] and hit["kills"] <= p["kmax"],
			"seed %d: %d kills outside preview %d-%d" % [seed_value, hit["kills"], p["kmin"], p["kmax"]])

func test_glimmer_mark_makes_the_next_hit_ignore_defence() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}],
		"enemy": [{"type": "reed_drake", "count": 5}], "hero": {"mana": 10, "spells": ["glimmer"]}, "seed": 1, "obstacles": 0})
	var before := b.damage_range(b.stacks[0], b.stacks[1], "melee")
	b.stacks[1]["marked"] = true
	var after := b.damage_range(b.stacks[0], b.stacks[1], "melee")
	check(after.x > before.x, "marked target takes more damage (%s vs %s)" % [after, before])

## A counter-strike keeps the mark for the player's own next attack. The
## guards' counter-strike on marked wisps meets their defence and leaves the
## mark in place.
func test_counter_strike_keeps_the_glimmer_mark() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}],
		"enemy": [{"type": "fog_wisp", "count": 10}], "hero": {"mana": 10, "spells": ["glimmer"]}, "seed": 21, "obstacles": 0})
	b.stacks[1]["pos"] = Vector2i(6, 3)
	b.start()
	eq(b.active_id, 0, "the guards decide after the wisps' first blow")
	b.apply({"t": "spell", "spell": "glimmer", "target": 1})
	check(b.stacks[1]["marked"], "Glimmer marks the wisps")
	var plain := b.damage_range(b.stacks[0], b.stacks[1], "retaliate")
	check(b.damage_range(b.stacks[0], b.stacks[1], "melee").x > plain.x * 1.0, "the guards' own attack ignores the defence")
	b.stacks[1]["marked"] = false
	eq(b.damage_range(b.stacks[0], b.stacks[1], "retaliate"), plain, "a counter-strike meets the defence")
	b.stacks[1]["marked"] = true
	var before: int = b.log_lines.size()
	b.apply({"t": "defend"})
	var retaliated := false
	for line in b.log_lines.slice(before):
		if String(line).contains("strike back at"):
			retaliated = true
			check(not String(line).contains("Glimmer pierced"), "a counter-strike used the mark: " + line)
	check(retaliated, "the guards struck back in round 2")
	eq(b.active_id, 0, "the guards' turn in round 2")
	check(b.stacks[1]["marked"], "the wisps are still marked for the guards' own attack")

func test_hero_casts_only_once_per_round_and_pays_mana() -> void:
	var b := Battle.new()
	b.setup(_setup(3))
	b.start()
	var target: int = b.side_alive("enemy")[0]["id"]
	check(b.apply({"t": "spell", "spell": "ember", "target": target}), "first spell is legal")
	eq(int(b.hero["mana"]), 16, "mana after Ember Bolt")
	check(not b.apply({"t": "spell", "spell": "glimmer", "target": target}), "second spell in the same round is refused")

func test_defeat_of_protected_moths_loses_the_battle() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 30}, {"type": "moth_swarm", "count": 1}],
		"enemy": [{"type": "storm_spirit", "count": 6}], "hero": {}, "seed": 8, "obstacles": 0, "protect": "moth_swarm"})
	b.stacks[1]["count"] = 0
	b._check_outcome()
	eq(b.outcome, "lose", "outcome when the moths fall")

func test_morale_gives_at_most_one_bonus_action_per_round() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "hillrunner", "count": 5}], "enemy": [{"type": "bell_warden", "count": 20}],
		"hero": {"morale": 12}, "seed": 6, "obstacles": 0})
	b.start()
	var cell: Vector2i = b.stacks[0]["pos"]
	b.apply({"t": "move", "to": [cell.x + 1, cell.y]})
	var rallies := b.events.filter(func(e): return e["t"] == "morale")
	eq(rallies.size(), 1, "rally events in round 1")
	check(b.active_id == 0, "the rallied stack acts again")
	cell = b.stacks[0]["pos"]
	b.apply({"t": "move", "to": [cell.x + 1, cell.y]})
	rallies = b.events.filter(func(e): return e["t"] == "morale")
	eq(rallies.size(), 1, "still one rally in round 1")

## Log lines with `verb` between two stack names, such as "shoot" or "attacks".
func _attack_lines(b: Battle, verb: String) -> Array:
	return b.log_lines.filter(func(l): return String(l).contains(" %s " % verb))

## A player reads "6 Briar Scouts shoot 2 Coal Sprites", the size of each
## stack before the shot lands, never the survivors' count of zero.
func test_log_names_each_stack_by_its_count_before_the_hit() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "briar_scout", "count": 6}], "enemy": [{"type": "coal_sprite", "count": 2}],
		"hero": {}, "seed": 4, "obstacles": 0})
	b.start()
	check(b.apply({"t": "shoot", "target": 1}), "the scouts may shoot")
	var hit: Dictionary = b.events.filter(func(e): return e["t"] == "attack")[0]
	var line: String = _attack_lines(b, "shoot")[0]
	check(line.begins_with("6 Briar Scouts shoot 2 Coal Sprites for %d damage." % hit["dmg"]), "shot line: " + line)
	var tail := "Both fall." if hit["count"] == 0 else ("1 falls, 1 remains." if hit["kills"] == 1 else "None fall.")
	check(line.ends_with(tail), "casualties after the shot: " + line)
	for l in b.log_lines:
		check(not String(l).contains(" 0 "), "no line names an empty stack: " + l)

## One creature reads as one: "1 Hillrunner attacks", and the stack that
## strikes back is named by the count that survived the first blow.
func test_single_creatures_and_retaliation_read_naturally() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "hillrunner", "count": 1}], "enemy": [{"type": "reed_drake", "count": 3}],
		"hero": {}, "seed": 3, "obstacles": 0})
	b.stacks[0]["pos"] = Vector2i(4, 3)
	b.stacks[1]["pos"] = Vector2i(5, 3)
	b.round_no = 1
	b.active_id = 0
	check(b.apply({"t": "attack", "target": 1, "from": [4, 3]}), "the rider may attack")
	var melee: String = _attack_lines(b, "attacks")[0]
	check(melee.begins_with("1 Hillrunner attacks 3 Reed Drakes for "), "melee line: " + melee)
	var hit: Dictionary = b.events.filter(func(e): return e["t"] == "attack" and e["kind"] == "melee")[0]
	var back_lines := b.log_lines.filter(func(l): return String(l).contains("back at"))
	if hit["count"] > 0:
		var who := Creatures.group_text("reed_drake", hit["count"])
		var verb := "strikes back at" if hit["count"] == 1 else "strike back at"
		eq(back_lines.size(), 1, "one retaliation line")
		check(String(back_lines[0]).begins_with("%s %s 1 Hillrunner for " % [who, verb]), "retaliation line: " + str(back_lines))
		var ret: Dictionary = b.events.filter(func(e): return e["t"] == "attack" and e["kind"] == "retaliate")[0]
		check(String(back_lines[0]).ends_with("It falls." if ret["kills"] == 1 else "It survives."), "one rider falls or survives: " + str(back_lines))

## A lucky blow says so at the start of its line and keeps the same grammar.
func test_lucky_strike_line_explains_the_double_damage() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "briar_scout", "count": 1}], "enemy": [{"type": "fog_wisp", "count": 30}],
		"hero": {"luck": 13}, "seed": 5, "obstacles": 0})
	b.start()
	check(b.apply({"t": "shoot", "target": 1}), "the scout may shoot")
	var line: String = _attack_lines(b, "shoots")[0]
	check(line.begins_with("Lucky strike! Double damage. 1 Briar Scout shoots 30 Fog Wisps for "), "lucky line: " + line)

## Starfall's log names each stack before the stars land, as in "Starfall
## hits 6 Fog Wisps for 16 damage. 2 fall, 4 remain."
func test_spell_log_names_each_stack_before_the_damage() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}], "enemy": [{"type": "fog_wisp", "count": 6}, {"type": "fog_wisp", "count": 1}],
		"hero": {"power": 2, "mana": 20, "spells": ["starfall"]}, "seed": 2, "obstacles": 0})
	b.start()
	check(b.apply({"t": "spell", "spell": "starfall", "target": -1}), "Starfall is legal")
	check(b.log_lines.has("Starfall hits 6 Fog Wisps for 16 damage. 2 fall, 4 remain."), "line for the large stack: " + str(b.log_lines))
	check(b.log_lines.has("Starfall hits 1 Fog Wisp for 16 damage. It falls."), "line for the single wisp: " + str(b.log_lines))

## The forecast that the battle screen shows before Starfall commits matches
## what the spell then does to every enemy stack.
func test_spell_forecast_matches_the_cast() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}],
		"enemy": [{"type": "fog_wisp", "count": 9}, {"type": "storm_spirit", "count": 2}, {"type": "coal_sprite", "count": 1}],
		"hero": {"power": 3, "mana": 20, "spells": ["starfall"]}, "seed": 2, "obstacles": 0})
	b.start()
	var forecast := b.spell_forecast("starfall", -1)
	eq(forecast.size(), 3, "every enemy stack is in the forecast")
	b.apply({"t": "spell", "spell": "starfall", "target": -1})
	for f in forecast:
		eq(b.stack_by_id(f["id"])["count"], f["count"], "stack %d after Starfall" % f["id"])

## Mend on a stack that has lost nothing would spend 4 mana and the hero's
## spell for the round on nothing, so the rules refuse it and record nothing.
func test_mend_refuses_an_unhurt_stack() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}], "enemy": [{"type": "fog_wisp", "count": 6}],
		"hero": {"power": 1, "mana": 20, "spells": ["mend"]}, "seed": 2, "obstacles": 0})
	b.start()
	check(not b.spell_has_target("mend"), "no stack needs Mend")
	check(not b.apply({"t": "spell", "spell": "mend", "target": 0}), "Mend on an unhurt stack")
	eq(int(b.hero["mana"]), 20, "mana after the refused Mend")
	eq(b.commands.size(), 0, "a refused spell leaves no command to replay")
	b.stacks[0]["count"] = 7
	check(b.spell_has_target("mend"), "a wounded stack needs Mend")
	check(b.apply({"t": "spell", "spell": "mend", "target": 0}), "Mend on a wounded stack")
	eq(b.stacks[0]["count"], 10, "guards after Mend")
	check(b.log_lines.has("Mend restores 22 health to 7 Quay Guards. 3 stand again."), "Mend line: " + str(b.log_lines))

## A stack that fell has left its hex, and another stack may stand there now.
## Mend never raises it, so two stacks can never share a hex.
func test_mend_cannot_raise_a_fallen_stack() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 4}],
		"enemy": [{"type": "fog_wisp", "count": 6}], "hero": {"power": 3, "mana": 20, "spells": ["mend"]}, "seed": 2, "obstacles": 0})
	b.start()
	var scout: Dictionary = b.stacks[1]
	scout["count"] = 0
	b.stacks[2]["pos"] = scout["pos"]
	check(not b.spell_target_ok("mend", 1), "a fallen stack is not a Mend target")
	check(not b.apply({"t": "spell", "spell": "mend", "target": 1}), "Mend on a fallen stack")
	eq(scout["count"], 0, "the scouts stay fallen")
	var cells := {}
	for s in b.side_alive("player") + b.side_alive("enemy"):
		check(not cells.has(s["pos"]), "two stacks share hex %s" % s["pos"])
		cells[s["pos"]] = true

## Plural names come from one helper that every screen can share.
func test_group_text_uses_the_right_number() -> void:
	eq(Creatures.group_text("fog_wisp", 1), "1 Fog Wisp", "one wisp")
	eq(Creatures.group_text("fog_wisp", 6), "6 Fog Wisps", "six wisps")
	eq(Creatures.group_text("moth_swarm", 1), "1 Lantern Moth", "one moth")
	eq(Creatures.group_text("moth_swarm", 20), "20 Lantern Moths", "twenty moths")

# --- Quick combat for the player's side (playtest F20) -------------------------

## Wren's first fight, as the game sets it up: her starting army against the
## glade wisps, with `rule` for Quick combat.
func _glade(seed_value: int, rule: int) -> Dictionary:
	return {
		"player": [{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 7}, {"type": "hillrunner", "count": 2}],
		"enemy": [{"type": "fog_wisp", "count": 6}, {"type": "fog_wisp", "count": 5}],
		"hero": {"attack": 2, "defense": 2, "power": 1, "mana": 10, "morale": 1, "spells": ["glimmer", "ward"]},
		"seed": seed_value, "obstacles": 3, "quick_rules": rule,
	}

## Under the earlier rule the fast Hillrunners rode into the reach of both
## wisp stacks on their first turn and fell. Now they wait out of reach until
## the wisps come, so Quick combat loses far fewer of them, and still wins.
func test_quick_combat_keeps_the_riders_out_of_reach_at_first() -> void:
	var lost := {1: 0, 2: 0}
	var wins := {1: 0, 2: 0}
	for seed_value in range(1, 41):
		for rule in [1, 2]:
			var b := _auto(_glade(seed_value, rule))
			lost[rule] += int(b.losses("player").get("hillrunner", 0))
			wins[rule] += 1 if b.outcome == "win" else 0
			if rule == 2 and seed_value == 1:
				# The riders' first turn ends where no wisp can strike them.
				var b2 := Battle.new()
				b2.setup(_glade(1, 2))
				b2.start()
				b2.auto_player = true
				var rider: Dictionary = b2.stacks[2]
				while b2.active_id != rider["id"]:
					b2.active_id = -1
					b2._next_turn()
				b2._ai_turn(rider)
				for w in b2.side_alive("enemy"):
					var near := false
					for c in b2.reach(w):
						near = near or Hex.adjacent(c, rider["pos"])
					check(not near, "wisps %d cannot reach the riders at %s" % [w["id"], rider["pos"]])
	eq(wins[2], wins[1], "Quick combat wins as often")
	check(lost[2] * 3 <= lost[1], "riders lost: %d now, %d before" % [lost[2], lost[1]])

## A stack that a wall of obstacles parts from the last enemy walks round the
## wall. Before, both stacks could hold their ground until the turn limit.
func test_quick_combat_walks_round_a_wall_to_the_last_enemy() -> void:
	var data := {
		"player": [{"type": "quay_guard", "count": 13}],
		"enemy": [{"type": "reed_drake", "count": 4}, {"type": "coal_sprite", "count": 8}, {"type": "dusk_moth", "count": 6}],
		"enemy_bonus": {"atk": 1, "def": 1}, "obstacles": 5, "seed": 868, "mark_rules": 2, "quick_rules": 2,
		"hero": {"archery": 0, "attack": 2, "defense": 3, "luck": 0, "mana": 21, "morale": 2, "power": 1, "spells": ["glimmer", "ward"]},
	}
	var b := _auto(data)
	check(b.outcome != "", "the battle ends, after %d rounds" % b.round_no)

## A battle that an earlier build saved replays under the Quick combat rule
## that the player saw. A new battle records the new rule.
func test_an_earlier_battle_keeps_its_quick_combat_rule() -> void:
	game.new_game("guardian", 3)
	var b: Battle = game.begin_battle("glade_wisps")
	eq(int(game.state["battle"]["setup"].get("quick_rules", 0)), 2, "a new battle records rule 2")
	eq(b.quick_rules, 2, "a new battle plays rule 2")
	game.state["battle"]["setup"].erase("quick_rules")
	game.state["battle"]["commands"] = [{"t": "auto"}]
	var r: Battle = game.resume_battle()
	eq(r.quick_rules, 1, "a battle from an earlier build plays rule 1")
	var old: Dictionary = game.state["battle"]["setup"].duplicate(true)
	old["quick_rules"] = 1
	eq(JSON.stringify(Game._to_json(r.events)), JSON.stringify(Game._to_json(Battle.replay(old, [{"t": "auto"}]).events)), "the same events as rule 1")
	game.state["battle"] = {}
