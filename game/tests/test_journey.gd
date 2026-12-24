extends "res://tests/test_case.gd"
## Journey planning, overnight checks and troop calls, without a scene.
## These rules decide how many days a journey takes and when the adventure
## screen must stop and ask the player.

const Journey := preload("res://ui/journey.gd")

func _fresh(cls: String = "guardian") -> void:
	game.new_game(cls, 77)
	game.state["pending_story"] = ""

## The day split matches `Game.step_to()`: a step that does not fit in the
## moves left waits for the next day, and unused moves are lost. Otherwise the
## preview would promise an arrival day that the walk cannot keep.
func test_schedule_splits_days_like_the_walk() -> void:
	var s := Journey.schedule([2, 4, 6, 8, 10, 12, 14], 5, 6)
	eq(s["day_of"], [0, 0, 1, 1, 1, 2, 2], "day of each step")
	eq(s["days"], 2, "camps before arrival")
	eq(s["camps"], [1, 4], "last step of each day")
	eq(s["today"], 2, "steps walked today")

## A hero with too few moves for even the first step camps where it stands,
## so the first camp mark sits on the hero and the arrival is tomorrow.
func test_schedule_camps_in_place_when_no_step_fits() -> void:
	var s := Journey.schedule([4, 8], 3, 36)
	eq(s["camps"], [-1], "camp in place")
	eq(s["days"], 1, "arrival tomorrow")
	eq(s["today"], 0, "no step today")

## Arrival text names the calendar day, so the player can plan around the
## weekly recruits.
func test_arrival_text_names_the_day() -> void:
	eq(Journey.arrival_text(0, 4), "today", "same day")
	eq(Journey.arrival_text(1, 4), "tomorrow, day 5", "next day")
	eq(Journey.arrival_text(3, 4), "in 3 days, on day 7", "later")

## The news summary adds up all income, so a rest reads as one gold figure,
## and it keeps what Hester built and recruited.
func test_news_summary_adds_income_and_keeps_events() -> void:
	var news := ["The salt mine sent 200 gold.", "Day 5: +750 gold.", "A new week. Fresh recruits wait at the dwellings.",
		"Hester built the Town Hall. +250 gold each day.", "Hester hired 8 Quay Guards for the garrison."]
	var s := Journey.news_summary(news, 5)
	check(s.begins_with("Day 5  ·  +950 gold"), "income is summed: " + s)
	check(s.contains("Hester built the Town Hall.") and not s.contains("+250 gold each day"), "the build keeps its first sentence: " + s)
	check(s.contains("Hester hired 8"), "recruits are reported: " + s)

## With the planned road still open, the journey goes on without a question.
func test_reassess_goes_on_when_the_road_is_open() -> void:
	_fresh()
	var goal := Vector2i(12, 7)
	var found: Dictionary = game.find_path(game.hero_pos(), goal)
	var r := Journey.reassess(game, {"goal": goal, "target_id": "", "expected": Journey.total(found)})
	eq(r["verdict"], "go", "verdict")
	eq(r["found"]["path"], found["path"], "the same route")

## If the only crossing closes overnight, the journey stops and says so. It
## never walks the hero somewhere else.
func test_reassess_reports_a_closed_road() -> void:
	_fresh()
	game.state["companion"] = "bram"
	game.set_flag("bridge_mended")
	game.state["hero"]["pos"] = [12, 10]
	var goal := Vector2i(18, 10)
	var found: Dictionary = game.find_path(game.hero_pos(), goal)
	check(not found["path"].is_empty(), "the bridge route exists first")
	game.state["flags"].erase("bridge_mended")
	var r := Journey.reassess(game, {"goal": goal, "target_id": "", "expected": Journey.total(found)})
	eq(r["verdict"], "blocked", "verdict without the bridge")

## A longer route needs the player's consent, because it can add days and
## pass different guards. A route as short as planned does not.
func test_reassess_asks_before_a_longer_detour() -> void:
	_fresh()
	game.state["companion"] = "odile"
	game.state["done"]["bridge_sentries"] = true
	game.set_flag("bridge_mended")
	game.state["hero"]["pos"] = [12, 9]
	var goal := Vector2i(18, 12)
	var found: Dictionary = game.find_path(game.hero_pos(), goal)
	game.state["flags"].erase("bridge_mended")
	var r := Journey.reassess(game, {"goal": goal, "target_id": "", "expected": Journey.total(found)})
	eq(r["verdict"], "detour", "verdict through the marsh")
	check(Journey.total(r["found"]) > Journey.total(found), "the detour is longer")

## An object that has gone ends the journey instead of walking to an empty tile.
func test_reassess_notices_a_gone_target() -> void:
	_fresh()
	game.state["done"]["gold_north"] = true
	var r := Journey.reassess(game, {"goal": Vector2i(12, 2), "target_id": "gold_north", "expected": 99})
	eq(r["verdict"], "gone", "verdict for picked-up gold")

## Standing next to the target object counts as arrival.
func test_reassess_counts_standing_beside_the_object_as_arrival() -> void:
	_fresh()
	game.state["hero"]["pos"] = [11, 8]
	var r := Journey.reassess(game, {"goal": Vector2i(12, 7), "target_id": "scholar_road", "expected": 99})
	eq(r["verdict"], "arrived", "verdict beside the scholar")

## The preview of a call changes nothing, so the sidebar can show it freely.
func test_callable_troops_changes_nothing() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 20}
	var before: String = game.snapshot()
	var c := Journey.callable_troops(game.state)
	eq(c, {"quay_guard": 20}, "all troops join by default")
	eq(game.snapshot(), before, "the state after the preview")

## A call moves the spare troops once and reports who joined and who stays.
## The player's garrison setting decides the share that stays.
func test_call_troops_respects_the_garrison_setting() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 20, "hillrunner": 4}
	game.state["town"]["keep"] = "half"
	var army_before := 0
	for a in game.state["army"]:
		if a["type"] == "quay_guard":
			army_before = int(a["count"])
	var res := Journey.call_troops(game, "the signal post")
	eq(res["moved"], {"quay_guard": 10, "hillrunner": 2}, "moved troops")
	eq(res["stay"], {"quay_guard": 10, "hillrunner": 2}, "troops that stay")
	var after := 0
	for a in game.state["army"]:
		if a["type"] == "quay_guard":
			after = int(a["count"])
	eq(after, army_before + 10, "quay guards in the army")
	check(res["text"].contains("10 Quay Guards") and res["text"].contains("garrison setting"), "the report names the troops and the reason: " + res["text"])

## An army with seven kinds of troops has no room for a new kind. The report
## says why those troops stay.
func test_call_troops_explains_a_full_army() -> void:
	_fresh()
	game.state["army"] = []
	for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "fog_wisp", "coal_sprite"]:
		game.state["army"].append({"type": t, "count": 1})
	game.state["town"]["keep"] = "none"
	game.state["town"]["garrison"] = {"reed_drake": 3}
	var res := Journey.call_troops(game, "Saltmere")
	eq(res["moved"], {}, "nothing moved")
	check(res["text"].contains("seven kinds"), "the report explains the full army: " + res["text"])

## Every troop in the army and the garrison.
func _troops(state: Dictionary) -> int:
	var n := 0
	for a in state["army"]:
		n += int(a["count"])
	for t in state["town"]["garrison"]:
		n += int(state["town"]["garrison"][t])
	return n

func _one_group_per_kind(army: Array, what: String) -> void:
	var seen := {}
	for a in army:
		check(not seen.has(a["type"]), "%s holds two groups of %s: %s" % [what, a["type"], army])
		seen[a["type"]] = true

## `Town.call_reinforcements()` adds the sent troops to every group of their
## kind, so an army with two groups of one kind would take them twice. No
## army that a game reaches holds two groups of one kind: a new game, a call,
## a won battle, a lost battle with Auto-send and every old save. So a call
## moves each troop exactly once.
func test_no_army_holds_two_groups_of_one_kind() -> void:
	for cls in ["guardian", "spellcaster"]:
		_fresh(cls)
		_one_group_per_kind(game.state["army"], cls + " at the start")
		game.state["town"]["garrison"] = {"quay_guard": 5, "briar_scout": 4, "hillrunner": 3, "bell_warden": 2}
		var before := _troops(game.state)
		Journey.call_troops(game, "Saltmere")
		_one_group_per_kind(game.state["army"], cls + " after a call")
		eq(_troops(game.state), before, cls + ": a call moves each troop once")
		eq(game.state["town"]["garrison"].values().reduce(func(a, b): return a + b, 0), 0, cls + ": the garrison sent everyone")
		# A won battle keeps one group for each group that fought.
		for a in game.state["army"]:
			a["count"] = int(a["count"]) * 20
		var b: Battle = game.begin_battle("glade_wisps")
		b.apply({"t": "auto"})
		eq(game.finish_battle(b)["outcome"], "win", cls + " wins the glade")
		_one_group_per_kind(game.state["army"], cls + " after a win")
		# A lost battle restores the checkpoint and Auto-send joins the garrison.
		game.state["army"] = [{"type": "quay_guard", "count": 1}]
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 6, "briar_scout": 3}
		before = _troops(game.state)
		b = game.begin_battle("lantern_market")
		b.apply({"t": "auto"})
		eq(game.finish_battle(b)["outcome"], "lose", cls + " loses the market")
		_one_group_per_kind(game.state["army"], cls + " after a defeat")
		eq(_troops(game.state), before, cls + ": the defeat call moves each troop once")
	var dir := "res://tests/old_saves/"
	var files := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".json"))
	check(files.size() >= 4, "old saves found")
	for f in files:
		var s: Dictionary = game._from_json(JSON.parse_string(FileAccess.get_file_as_string(dir + f)))
		_one_group_per_kind(s["army"], f)
		if not s["battle"].is_empty():
			var cp: Dictionary = game._from_json(JSON.parse_string(s["battle"]["checkpoint"]))
			_one_group_per_kind(cp["army"], f + " checkpoint")

## With Auto-send on, a hero next to a station collects the spare troops by
## the usual rule. Away from a station, or with Auto-send off, nothing moves.
func test_send_in_passing_needs_auto_send_and_a_station() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 8}
	game.state["town"]["keep"] = "half"
	game.state["hero"]["pos"] = [8, 10]
	eq(game.station_near(), "waypoint", "the signal post stands next to the hero")
	var before: String = game.snapshot()
	eq(game.send_in_passing(), {}, "Auto-send off sends nobody")
	eq(game.snapshot(), before, "nothing changed with Auto-send off")
	game.state["town"]["auto_send"] = true
	game.state["hero"]["pos"] = [6, 10]
	eq(game.station_near(), "", "no station next to the hero")
	eq(game.send_in_passing(), {}, "away from a station nobody joins")
	game.state["hero"]["pos"] = [8, 10]
	eq(game.send_in_passing(), {"quay_guard": 4}, "the kept share stays at the post")
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 4, "four wait in Saltmere")
	eq(game.send_in_passing(), {}, "a second step beside the post sends nobody")
	game.state["hero"]["pos"] = [3, 11]
	eq(game.station_near(), "town", "Saltmere stands next to the hero")

# --- Routes and guards ------------------------------------------------------

## Bram has mended the bridge and the first lantern burns, so the mill road
## and its guards are open.
func _bram_on_the_mill_road() -> void:
	_fresh()
	game.set_flag("moth")
	game.set_flag("lantern1")
	game.set_flag("companion")
	game.set_flag("bridge_mended")
	game.state["lanterns"] = 1
	game.state["companion"] = "bram"

## A guard under the fog must not bend the route shown to the player, or the
## shape of the route would give the guard away. The planned way past the
## glade is the same as if the glade wisps were not there at all, while the
## full search, which knows the wisps, goes round them.
func test_unseen_guard_does_not_shape_the_planned_route() -> void:
	_fresh()
	var goal := Vector2i(12, 1)
	check(not game.is_explored(Vector2i(9, 2)), "the glade wisps start under the fog")
	var shown: Dictionary = game.find_path(game.hero_pos(), goal, true)
	var full: Dictionary = game.find_path(game.hero_pos(), goal)
	game.state["done"]["glade_wisps"] = true
	var without: Dictionary = game.find_path(game.hero_pos(), goal)
	eq(shown["path"], without["path"], "the planned way past the glade")
	eq(shown["costs"], without["costs"], "its costs")
	check(shown["path"] != full["path"], "the full search takes another way")

## A tap on the fogged tile of a guard plans a walk onto that tile. The route
## names no target, so neither the route nor its label shows the guard.
func test_route_to_an_unseen_guard_tile_names_no_target() -> void:
	_fresh()
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(9, 2), true)
	check(not found["path"].is_empty(), "a way into the fog exists")
	eq(found["path"].back() if not found["path"].is_empty() else null, Vector2i(9, 2), "the route ends on the tile itself")
	eq(found.get("target", {}), {}, "the route's target")

## Once the player has seen every guard, the shown route is the full search's
## route, with the same steps and costs.
func test_seen_guards_plan_like_the_full_search() -> void:
	_bram_on_the_mill_road()
	game.set_flag("ferryman")
	game.state["lanterns"] = 2
	for y in range(0, World.HEIGHT, 4):
		for x in range(0, World.WIDTH, 4):
			game._reveal_around(Vector2i(x, y))
	for goal in [Vector2i(21, 2), Vector2i(32, 15), Vector2i(35, 6), Vector2i(21, 19), Vector2i(9, 1)]:
		var shown: Dictionary = game.find_path(game.hero_pos(), goal, true)
		var full: Dictionary = game.find_path(game.hero_pos(), goal)
		eq(shown["path"], full["path"], "the route to %s" % goal)
		eq(shown["costs"], full["costs"], "the costs to %s" % goal)

## Every route moves one tile at a time, never cuts a corner between two
## blocked tiles, steps only on open ground or onto a guard it must fight,
## and states the same costs as the walk spends. A wrong cost would make the
## preview promise the wrong arrival day.
func test_routes_are_legal_and_cost_what_the_walk_spends() -> void:
	_bram_on_the_mill_road()
	var routes := 0
	for y in range(World.HEIGHT):
		for x in range(0, World.WIDTH, 3):
			var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(x, y), true)
			if found["path"].is_empty():
				continue
			routes += 1
			var prev: Vector2i = game.hero_pos()
			for p in found["path"]:
				var d: Vector2i = p - prev
				check(absi(d.x) <= 1 and absi(d.y) <= 1, "step %s after %s is next to it" % [p, prev])
				if d.x != 0 and d.y != 0:
					check(game.tile_cost(prev + Vector2i(d.x, 0)) > 0 or game.tile_cost(prev + Vector2i(0, d.y)) > 0,
						"step %s cuts no corner" % p)
				var o: Dictionary = game.object_at(p)
				check(game.passable(p) or (not o.is_empty() and o["type"] == "guard"), "step %s is open ground or a guard" % p)
				prev = p
			eq(found["costs"], Journey.costs_along(game, game.hero_pos(), found["path"]), "costs to (%d, %d)" % [x, y])
	check(routes > 100, "enough routes were checked (%d)" % routes)

## A walk that starts inside a guard's zone, as after a retreat, does not
## enter that zone again. Entering another zone counts.
func test_guards_on_path_skips_the_zone_the_hero_stands_in() -> void:
	_fresh()
	game._reveal_around(Vector2i(9, 4))
	eq(game.guards_on_path(Vector2i(8, 3), [Vector2i(8, 2)]), [], "staying in the glade zone")
	eq(game.guards_on_path(Vector2i(8, 4), [Vector2i(8, 3)]), ["glade_wisps"], "entering the glade zone")
	eq(game.guards_on_path(Vector2i(8, 4), [Vector2i(8, 3)], true), ["glade_wisps"], "a seen guard counts")
	_fresh()
	eq(game.guards_on_path(Vector2i(8, 4), [Vector2i(8, 3)], true), [], "an unseen guard does not count")

## A way round a newly seen guard that costs much more needs the player's
## consent, as a detour after a rest does.
func test_replan_asks_before_a_long_way_round_a_new_guard() -> void:
	_bram_on_the_mill_road()
	var from := Vector2i(19, 6)
	game.state["hero"]["pos"] = [from.x, from.y]
	game._reveal_around(from)
	game.state["done"]["mill_drakes"] = true
	var straight: Dictionary = game.find_path(from, Vector2i(21, 2), true)
	game.state["done"].erase("mill_drakes")
	var expected: Array = []
	var r := Journey.replan(game, from, Vector2i(21, 2), straight, expected)
	eq(r["verdict"], "detour", "verdict beside the mill drakes")
	eq(game.guards_on_path(from, r["route"]["path"]), [], "the way round avoids the drakes")
	eq(expected, [], "no guard is added to the expected guards")

## When the best way still meets the new guard, the walk goes on and the
## guard's question stops it at the zone. The guard joins the expected guards
## so the walk does not plan again at every step.
func test_replan_walks_on_to_a_guard_that_blocks_the_only_way() -> void:
	_bram_on_the_mill_road()
	var from := Vector2i(13, 10)
	game.state["hero"]["pos"] = [from.x, from.y]
	game._reveal_around(from)
	game.state["done"]["bridge_sentries"] = true
	var straight: Dictionary = game.find_path(from, Vector2i(20, 10), true)
	game.state["done"].erase("bridge_sentries")
	var expected: Array = []
	var r := Journey.replan(game, from, Vector2i(20, 10), straight, expected)
	eq(r["verdict"], "go", "verdict at the bridge")
	eq(expected, ["bridge_sentries"], "the sentries become expected")

## With the only crossing closed, the walk stops with no route.
func test_replan_reports_a_closed_way() -> void:
	_bram_on_the_mill_road()
	game.state["flags"].erase("bridge_mended")
	var r := Journey.replan(game, Vector2i(12, 10), Vector2i(18, 10), {"path": [], "costs": []}, [])
	eq(r["verdict"], "closed", "verdict without the bridge")
	eq(r["route"]["path"], [], "no route")

## The moth is the main quest's first clue. A lost battle or "Not yet" leaves
## the hero inside the wisps' zone, and from there a tap on the moth asks for
## the fight instead of handing the moth over.
func test_moth_needs_the_glade_wisps_beaten_first() -> void:
	_fresh()
	game.state["hero"]["pos"] = [8, 2]
	var moth := World.object_by_id("moth")
	eq(game.interact(moth), "@battle:glade_wisps", "using the moth with the wisps there")
	check(not game.flag("moth"), "the moth has not joined")
	game.state["done"]["glade_wisps"] = true
	eq(game.interact(moth), "moth", "using the moth after the fight")
	check(game.flag("moth"), "the moth joins")

## Optional rewards keep their old rule: the Fogwoven Cloak can be taken
## from outside the moth guard's zone without a fight.
func test_optional_relic_needs_no_fight() -> void:
	_fresh()
	game.state["hero"]["pos"] = [22, 19]
	var r: String = game.interact(World.object_by_id("relic_cloak"))
	eq(r, "@find:cloak", "the cloak is found")
	check("cloak" in game.state["hero"]["artifacts"], "the hero has the cloak")

## Leaving a guard's reach is always safe. After a lost battle the hero
## stands in the zone and can walk out without a second fight.
func test_leaving_a_guard_zone_starts_no_fight() -> void:
	_fresh()
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	game.state["hero"]["pos"] = [8, 3]
	var b: Battle = game.begin_battle("glade_wisps")
	b.apply({"t": "auto"})
	game.finish_battle(b)
	eq(game.hero_pos(), Vector2i(8, 3), "the hero is back in the zone after the defeat")
	game.state["hero"]["mp"] = 99
	eq(game.step_to(Vector2i(8, 4), game.step_cost(Vector2i(8, 3), Vector2i(8, 4))), "moved", "stepping out of the zone")
	eq(game.step_to(Vector2i(8, 5), game.step_cost(Vector2i(8, 4), Vector2i(8, 5))), "moved", "walking on")

## The morning report as pictures: the gold adds up, the new recruits and
## Hester's hires each become one group of troops, and a building becomes its
## key and name. News with no picture stays a line.
func test_morning_report_items() -> void:
	const DayChange := preload("res://ui/day_change.gd")
	var news := ["The salt mine sent 200 gold.", "Day 8: +750 gold.", "A new week. Fresh recruits wait at the dwellings.",
		"Hester built the Town Hall. +250 gold each day.", "Hester hired 4 Quay Guards for the garrison.",
		"Hester hired 3 Briar Scouts for the garrison.", "Something new happened."]
	eq(DayChange.items(news, {"quay_guard": 8, "briar_scout": 6}), [
		{"kind": "gold", "amount": 950},
		{"kind": "recruits", "troops": {"quay_guard": 8, "briar_scout": 6}},
		{"kind": "built", "key": "hall", "name": "Town Hall"},
		{"kind": "hired", "troops": {"quay_guard": 4, "briar_scout": 3}},
		{"kind": "text", "text": "Something new happened."}], "items")
	eq(DayChange.items(["Day 3: +500 gold."], {}), [{"kind": "gold", "amount": 500}], "a quiet night")
	check(not DayChange.has_news([{"kind": "gold", "amount": 500}]), "a night with only gold has no other news")
	check(DayChange.has_news(DayChange.items(news, {})), "a busy night has news")

## What Hester did comes before what the sites sent, and each material is
## one short item. A line that does not fit keeps whole items and ends with
## "and more".
func test_news_summary_puts_hester_first_and_fits_whole_items() -> void:
	var s := Journey.news_summary(["Day 11: +1050 gold.", "The Sawmill sent 2 timber.", "The Quarry sent 2 stone.",
		"The Bell Foundry sent 1 bell bronze.", "Hester built the Seaside Inn. +1 morale for the army. Travellers bring news.",
		"Hester hired 8 Quay Guards for the garrison."], 11)
	eq(s, "Day 11  ·  +1050 gold  ·  Hester built the Seaside Inn.  ·  Hester hired 8 Quay Guards.  ·  +2 timber  ·  +2 stone  ·  +1 bell bronze", "summary")
	eq(Journey.fit_news(s, func(t: String) -> bool: return true), s, "a line that fits stays whole")
	var short := Journey.fit_news(s, func(t: String) -> bool: return t.length() <= 70)
	eq(short, "Day 11  ·  +1050 gold  ·  Hester built the Seaside Inn.  ·  and more", "a long line ends with whole items")
	eq(Journey.fit_news(s, func(t: String) -> bool: return false), "Day 11  ·  and more", "the day always stays")

## The hint line puts all of Hester's hires in one sentence, so a busy night
## fits.
func test_news_summary_joins_the_hires() -> void:
	var s := Journey.news_summary(["Day 8: +500 gold.", "Hester hired 4 Quay Guards for the garrison.",
		"Hester hired 3 Briar Scouts for the garrison.", "Hester hired 2 Hillrunners for the garrison."], 8)
	eq(s, "Day 8  ·  +500 gold  ·  Hester hired 4 Quay Guards, 3 Briar Scouts, 2 Hillrunners.", "summary")
