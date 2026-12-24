extends "res://tests/test_case.gd"
## Rules that keep a beginner's campaign winnable with quick combat.

## A Guardian starts without a damage spell. Quick combat must still use
## the hero's mana to protect allies and mark enemies.
func test_quick_combat_guardian_casts_support_spells() -> void:
	game.new_game("guardian", 4)
	var b: Battle = game.begin_battle("lantern_market")
	b.apply({"t": "auto"})
	var cast := {}
	for e in b.events:
		if e["t"] == "spell":
			cast[e["spell"]] = true
	check(cast.has("ward"), "quick combat casts Lantern Ward")
	check(cast.has("glimmer") or int(b.hero["mana"]) < 2, "quick combat casts Glimmer when mana remains")

## Losing the moths ends the battle, so quick combat shields them before
## spending mana on stronger allies.
func test_quick_combat_wards_the_protected_moths_first() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 30}, {"type": "moth_swarm", "count": 20}],
		"enemy": [{"type": "fog_wisp", "count": 2}], "hero": {"mana": 10, "spells": ["ward"]},
		"seed": 3, "obstacles": 0, "protect": "moth_swarm"})
	b.stacks[1]["ward"] = 0
	b.round_no = 1
	b._ai_cast()
	eq(int(b.stacks[1]["ward"]), 2, "ward on the moths")
	eq(int(b.stacks[0]["ward"]), 0, "no ward on the guards")

## The moths get four rounds of protection to give a small army time to
## reach the enemy. Normal casts still last two rounds.
func test_protected_moths_start_with_a_four_round_ward() -> void:
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 5}, {"type": "moth_swarm", "count": 20}],
		"enemy": [{"type": "fog_wisp", "count": 1}], "hero": {}, "seed": 2, "obstacles": 0, "protect": "moth_swarm"})
	eq(int(b.stacks[1]["ward"]), Battle.PROTECT_WARD_ROUNDS, "ward at the start")
	eq(Battle.PROTECT_WARD_ROUNDS, 4, "ward rounds")
	for r in range(4):
		b._new_round()
	check(int(b.stacks[1]["ward"]) > 0, "the moths are still warded in round 4")
	b._new_round()
	eq(int(b.stacks[1]["ward"]), 0, "the ward ends before round 5")

## With automatic transfers enabled, Hester sends the troops the garrison can spare into the
## restored army. A player who never visits a signal post still retries with
## more troops, instead of replaying the same losing fight.
func test_defeat_sends_spare_garrison_troops_to_the_army() -> void:
	game.new_game("spellcaster", 10)
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	game.state["town"]["auto_send"] = true
	game.state["town"]["keep"] = "quarter"
	game.state["town"]["garrison"] = {"quay_guard": 8}
	var b: Battle = game.begin_battle("lantern_market")
	b.apply({"t": "auto"})
	eq(b.outcome, "lose", "one guard loses")
	var res: Dictionary = game.finish_battle(b)
	# The player set aside two of the eight guards for Saltmere.
	eq(res.get("reinforced", {}), {"quay_guard": 6}, "troops sent")
	eq(int(game.state["army"][0]["count"]), 7, "army after the defeat")
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 2, "troops kept in Saltmere")
	eq(int(game.state["battles_lost"]), 1, "defeat counted")

## A defeat with an empty garrison sends nothing and leaves the restored army
## exactly as it was before the battle.
func test_defeat_with_an_empty_garrison_keeps_the_checkpoint_army() -> void:
	game.new_game("guardian", 11)
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	var b: Battle = game.begin_battle("lantern_market")
	b.apply({"t": "auto"})
	var res: Dictionary = game.finish_battle(b)
	eq(res.get("reinforced", {}), {}, "troops sent")
	eq(game.state["army"], [{"type": "quay_guard", "count": 1}], "army after the defeat")

## A player who saved a garrison for later must be able to retry without
## the loss silently moving those troops into the hero's army.
func test_defeat_keeps_manual_garrison_in_town() -> void:
	game.new_game("spellcaster", 10)
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	game.state["town"]["garrison"] = {"quay_guard": 8}
	var b: Battle = game.begin_battle("lantern_market")
	b.apply({"t": "auto"})
	var res: Dictionary = game.finish_battle(b)
	eq(res.get("reinforced"), {}, "no unsolicited troops")
	eq(game.state["army"][0]["count"], 1, "restored the checkpoint army")
	eq(game.state["town"]["garrison"]["quay_guard"], 8, "everyone stayed in town")

## The first Briar Scouts of a new Briar Range can join the army well before
## the first new week. A second pass over the same morning, as after a
## reload, adds no more.
func test_a_new_dwelling_strengthens_the_army_before_day_eight() -> void:
	game.new_game("guardian", 4)
	game.state["gold"] = 2000
	check(Town.build(game.state, "briar", true), "the Briar Range")
	eq(int(game.state["town"]["pool"].get("briar_scout", 0)), 6, "scouts ready on day 1")
	game.end_day()
	Town.process_days(game.state, int(game.state["day"]))
	eq(int(game.state["town"]["pool"]["briar_scout"]), 6, "no more scouts on day 2")
	check(Town.hire(game.state, "briar_scout", 6, true), "the player hires them")
	eq(Town.call_reinforcements(game.state).get("briar_scout", 0), 6, "the scouts join the army")

## The balance style that builds by hand follows the Defence plan with the
## steward off, so the simulation measures dwellings that the player builds.
## The start stock pays for the Briar Range and the Hill Stables, so both hand
## builders build the Stables. Only the one who buys at the market trades.
func test_the_hand_building_style_builds_dwellings_itself() -> void:
	const Player := preload("res://tests/balance_player.gd")
	const Run := preload("res://tests/balance_run.gd")
	for style in ["manual_build", "market_buyer"]:
		game.new_game("spellcaster", 3)
		var p = Player.new(game, "bram", Run.STYLES[style])
		check(p.play(), style + " reaches the ending: " + p.stuck_reason)
		for task in ["auto_build", "auto_recruit", "auto_send"]:
			eq(game.state["town"][task], false, style + ": " + task + " stays off")
		var built: Dictionary = game.state["town"]["built"]
		check(built.has("briar"), style + " built " + str(built.keys()))
		check(built.has("stables"), style + " built the Stables")
		eq(p.trades.is_empty(), style == "manual_build", style + " traded " + str(p.trades))

## The steward styles leave the town to Hester and claim each site that the
## hero's way passes near. On the Growth plan the start stock and the sites
## pay for the Hill Stables, and Hillrunners hired in town join the army.
func test_a_steward_style_claims_the_sites_it_passes_and_fields_hillrunners() -> void:
	const Player := preload("res://tests/balance_player.gd")
	const Run := preload("res://tests/balance_run.gd")
	game.new_game("guardian", 3)
	var p = Player.new(game, "bram", Run.STYLES["steward_growth"])
	check(p.play(), "the adventure reaches the ending: " + p.stuck_reason)
	for task in ["auto_build", "auto_recruit", "auto_send"]:
		eq(game.state["town"][task], true, task + " is on")
	eq(p.claims.map(func(c): return c["site"]), ["sawmill", "quarry", "foundry"], "the sites it passed")
	check(p.built_days.has("stables"), "Hester built the Hill Stables: " + str(p.built_days))
	check(int(p.town_joined.get("hillrunner", 0)) > 0, "Hillrunners joined from town: " + str(p.town_joined))
	eq(p.waits, [], "Hester never waited for a material")

## The simulator counts Hillrunners that join from the town, although the
## start army already holds Hillrunners. Before, the measure of the first
## day a higher-tier unit joins never counted a Hillrunner.
func test_the_simulator_counts_hillrunners_that_join_from_town() -> void:
	const Player := preload("res://tests/balance_player.gd")
	const Run := preload("res://tests/balance_run.gd")
	game.new_game("guardian", 4)
	var p = Player.new(game, "bram", Run.STYLES["bot"])
	for a in game.state["army"]:
		p.start_kinds.append(a["type"])
	check("hillrunner" in p.start_kinds, "the start army holds Hillrunners")
	p._note_army()
	check(not p.first_join.has("hillrunner"), "the start army is no join")
	game.state["town"]["garrison"]["hillrunner"] = 2
	p._note_army(Town.call_reinforcements(game.state))
	eq(p.first_join.get("hillrunner", -1), int(game.state["day"]), "the town's Hillrunners count as a join")
