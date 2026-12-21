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
