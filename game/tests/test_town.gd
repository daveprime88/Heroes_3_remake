extends "res://tests/test_case.gd"

func _state(gold: int) -> Dictionary:
	return {"gold": gold, "town": Town.new_town(), "army": [{"type": "quay_guard", "count": 5}]}

## Even after the first weekly refill, a new town has spent no gold and
## has left every available recruit for the player to choose.
func test_new_game_leaves_every_purchase_and_transfer_to_the_player() -> void:
	var s := _state(1500)
	var t: Dictionary = s["town"]
	for key in ["auto_build", "auto_recruit", "auto_send"]:
		eq(t[key], false, key + " starts off")
	Town.process_days(s, 8)
	eq(s["gold"], 1500 + 7 * Town.BASE_INCOME, "seven days of income")
	eq(t["built"], {"barracks": true}, "no construction")
	eq(t["pool"], {"quay_guard": 16}, "two weeks of guards")
	eq(t["garrison"], {}, "no recruiting")
	eq(t["reserve"], 500, "a reserve for later orders")

## An exact order moves only those recruits to the garrison. It leaves
## other kinds, the army and every automation switch alone.
func test_hire_part_of_one_stack_then_call_it() -> void:
	var s := _state(1500)
	var t: Dictionary = s["town"]
	t["pool"]["briar_scout"] = 3
	check(Town.hire(s, "quay_guard", 4, true), "the player hires four guards")
	eq(s["gold"], 1260, "four guards cost 240 gold")
	eq(t["pool"], {"quay_guard": 4, "briar_scout": 3}, "remaining troops")
	eq(t["garrison"], {"quay_guard": 4}, "recruits wait in town")
	eq(s["army"][0]["count"], 5, "no automatic transfer")
	eq(Town.call_reinforcements(s), {"quay_guard": 4}, "the player sends all four")
	eq(s["army"][0]["count"], 9, "one combined army stack")
	Town.process_days(s, 2)
	eq(s["gold"], 1760, "no further spending")

## A second order from an old panel cannot buy more guards than remain,
## take money below the reserve without consent or leave a partial order.
func test_hire_rejects_invalid_orders_without_charging() -> void:
	var s := _state(700)
	var before := s.duplicate(true)
	for n in [-1, 0, 4, 9, 10000000]:
		check(not Town.hire(s, "quay_guard", n, true), "invalid or over budget: " + str(n))
	check(not Town.hire(s, "unknown", 1, false), "unknown unit")
	check(not Town.hire(s, "briar_scout", 1, false), "unavailable unit")
	eq(s, before, "failed orders changed nothing")
	check(Town.hire(s, "quay_guard", 6, false), "player released the reserve")
	before = s.duplicate(true)
	check(not Town.hire(s, "quay_guard", 6, false), "stale order")
	eq(s, before, "a repeated order has no effect")
	s["gold"] = 59
	check(not Town.hire(s, "quay_guard", 1, false), "cannot borrow from tomorrow")

## Each switch changes only its own task. A plan or reserve alone is never
## permission to spend, and switching off takes effect at the next dawn.
func test_automation_can_be_selected_one_task_at_a_time() -> void:
	var s := _state(1260)
	var t: Dictionary = s["town"]
	t["plan"] = "magic"
	t["pool"]["quay_guard"] = 4
	t["auto_build"] = true
	Town.process_days(s, 2)
	eq(s["gold"], 760, "the Lamp Study cost 1000 after income")
	check(t["built"].has("study") and t["garrison"].is_empty(), "only building is enabled")
	t["auto_build"] = false
	t["reserve"] = 1000
	t["auto_recruit"] = true
	Town.process_days(s, 3)
	eq(t["garrison"], {"quay_guard": 4}, "only hiring is enabled")
	eq(s["gold"], 1020, "the new reserve holds")
	t["auto_recruit"] = false
	Town.process_days(s, 8)
	eq(s["gold"], 3520, "orders stopped")
	eq(t["pool"]["quay_guard"], 8, "new recruits wait for the player")

## Over many days the steward's spending never takes gold below the reserve.
func test_steward_never_spends_the_reserve() -> void:
	for plan in Town.PLANS:
		var s := _state(3000)
		s["town"]["plan"] = plan
		s["town"]["reserve"] = 1000
		s["town"]["auto_build"] = true
		s["town"]["auto_recruit"] = true
		for day in range(2, 40):
			var before: int = s["gold"] + Town.income(s["town"])
			Town.process_days(s, day)
			check(int(s["gold"]) >= 1000 or int(s["gold"]) == before,
				"%s day %d: gold %d fell below the reserve" % [plan, day, s["gold"]])

## Processing the same day twice, as after a reload, pays and recruits once.
func test_reprocessing_a_day_changes_nothing() -> void:
	var s := _state(5000)
	s["town"]["auto_build"] = true
	s["town"]["auto_recruit"] = true
	Town.process_days(s, 8)
	var snap := JSON.stringify(s)
	Town.process_days(s, 8)
	eq(JSON.stringify(s), snap, "state after a second pass over day 8")

## Each plan names a next building with a cost and a reason.
func test_next_building_has_cost_and_reason() -> void:
	for plan in Town.PLANS:
		var t := Town.new_town()
		t["plan"] = plan
		var nb := Town.next_building(t)
		check(not nb.is_empty(), "%s plan suggests a building" % plan)
		check(int(nb["cost"]) > 0 and String(nb["reason"]) != "", "%s suggestion has a cost and a reason" % plan)

## Pausing the steward stops building and recruiting but still collects income.
func test_paused_steward_only_collects_income() -> void:
	var s := _state(4000)
	s["town"]["auto_build"] = false
	s["town"]["auto_recruit"] = false
	Town.process_days(s, 2)
	eq(int(s["gold"]), 4000 + Town.BASE_INCOME, "gold after one paused day")
	eq(s["town"]["built"].size(), 1, "buildings after one paused day")

## The keep setting holds part of the garrison in town when the hero calls for troops.
func test_reinforcements_respect_the_keep_setting() -> void:
	var s := _state(0)
	s["town"]["garrison"] = {"quay_guard": 8, "briar_scout": 4}
	s["town"]["keep"] = "half"
	var moved := Town.call_reinforcements(s)
	eq(moved.get("quay_guard", 0), 4, "guards sent")
	eq(int(s["town"]["garrison"]["quay_guard"]), 4, "guards kept")
	eq(int(s["army"][0]["count"]), 9, "guards joined the existing stack")
	eq(int(s["army"][1]["count"]), 2, "scouts formed a new stack")

## A new week adds troops to the dwellings once.
func test_weekly_growth_arrives_on_day_eight() -> void:
	var s := _state(0)
	s["town"]["auto_recruit"] = false
	s["town"]["auto_build"] = false
	Town.process_days(s, 7)
	eq(int(s["town"]["pool"]["quay_guard"]), 8, "pool before the new week")
	Town.process_days(s, 8)
	eq(int(s["town"]["pool"]["quay_guard"]), 16, "pool after the new week")

## A second call or a defeat cannot drain the guards the player left in town.
## The same share applies after a reload and after new recruits arrive.
func test_repeat_calls_keep_the_same_garrison_share() -> void:
	var s := _state(2400)
	var town: Dictionary = s["town"]
	town["keep"] = "quarter"
	Town.recruit_all(s, true)
	eq(Town.call_reinforcements(s), {"quay_guard": 6}, "first call")
	eq(Town.call_reinforcements(s), {}, "calling again sends nobody")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(s))
	eq(Town.call_reinforcements(loaded), {}, "reload keeps the two defenders")
	town["pool"]["quay_guard"] = 4
	Town.recruit_all(s, true)
	eq(Town.call_reinforcements(s), {"quay_guard": 3}, "only three of the next four leave")
	eq(int(town["garrison"]["quay_guard"]), 3, "a quarter of twelve stay")

## Reducing the garrison share releases the difference immediately. After the
## last defender leaves, a fresh group uses only the current setting.
func test_changing_the_share_releases_guards_without_an_extra_day() -> void:
	var s := _state(0)
	var town: Dictionary = s["town"]
	town["garrison"] = {"quay_guard": 8}
	town["keep"] = "half"
	eq(Town.call_reinforcements(s), {"quay_guard": 4}, "half stay")
	town["keep"] = "quarter"
	eq(Town.call_reinforcements(s), {"quay_guard": 2}, "two more leave")
	town["keep"] = "none"
	eq(Town.call_reinforcements(s), {"quay_guard": 2}, "everyone joins")
	town["garrison"]["quay_guard"] = 4
	town["keep"] = "half"
	eq(Town.call_reinforcements(s), {"quay_guard": 2}, "only the new guards count")

## Ready troops come first and cost nothing. The offer shows who joins and who
## stays under the kept share, and changes nothing until the player accepts.
func test_help_offer_sends_ready_troops_for_free() -> void:
	var s := _state(900)
	var t: Dictionary = s["town"]
	t["garrison"] = {"quay_guard": 8, "briar_scout": 4}
	t["pool"] = {"quay_guard": 8}
	t["keep"] = "quarter"
	var before := s.duplicate(true)
	var offer := Town.help_offer(s)
	eq(s, before, "a quote changes nothing")
	eq(offer["hire"], {}, "nothing to hire")
	eq(offer["cost"], 0, "sending is free")
	eq(offer["join"], {"quay_guard": 6, "briar_scout": 3}, "troops that join")
	eq(offer["stay"], {"quay_guard": 2, "briar_scout": 1}, "troops that stay")
	eq(Town.accept_help(s, offer), offer["join"], "acceptance moves what the offer showed")
	eq(s["gold"], 900, "no gold spent")
	eq(s["army"], [{"type": "quay_guard", "count": 11}, {"type": "briar_scout", "count": 3}], "army after help")
	eq(t["garrison"], {"quay_guard": 2, "briar_scout": 1}, "garrison after help")
	eq(t["pool"], {"quay_guard": 8}, "no hiring while troops were ready")
	for key in ["auto_build", "auto_recruit", "auto_send"]:
		eq(t[key], false, key + " stays off")

## With no ready troops, the offer hires above the reserve, and the price and
## counts match what acceptance does. The kept share still applies.
func test_help_offer_hires_above_the_reserve_when_none_are_ready() -> void:
	var s := _state(1500)
	var t: Dictionary = s["town"]
	t["pool"] = {"quay_guard": 30, "briar_scout": 4}
	t["keep"] = "half"
	var before := s.duplicate(true)
	var offer := Town.help_offer(s)
	eq(s, before, "a quote changes nothing")
	eq(offer["hire"], {"briar_scout": 4, "quay_guard": 10}, "strongest first, within 1000 gold above the reserve")
	eq(offer["cost"], 4 * 90 + 10 * 60, "full cost")
	eq(offer["gold_after"], 540, "gold after the hire")
	eq(offer["join"], {"briar_scout": 2, "quay_guard": 5}, "half of the recruits join")
	eq(offer["stay"], {"briar_scout": 2, "quay_guard": 5}, "half stay to defend the town")
	eq(Town.accept_help(s, offer), offer["join"], "acceptance moves what the offer showed")
	eq(s["gold"], 540, "charged exactly the quoted cost")
	check(int(s["gold"]) >= int(t["reserve"]), "the reserve is untouched")
	eq(t["garrison"], offer["stay"], "garrison after help")

## Help buys no kind of which the kept share would keep every recruit. With
## Half kept, one Hillrunner and one Briar Scout would both stay in town, so
## the offer buys only the guards, of which some join.
func test_help_buys_only_kinds_that_join_the_army() -> void:
	var s := _state(1500)
	var t: Dictionary = s["town"]
	t["keep"] = "half"
	t["pool"] = {"quay_guard": 3, "hillrunner": 1, "briar_scout": 1}
	var offer := Town.help_offer(s)
	eq(offer.get("hire", {}), {"quay_guard": 3}, "the kinds bought")
	eq(offer.get("join", {}), {"quay_guard": 1}, "the guards that join")
	eq(offer.get("cost", 0), 3 * 60, "the price")
	eq(Town.accept_help(s, offer), offer["join"], "acceptance moves what the offer showed")
	eq(s["gold"], 1500 - 3 * 60, "charged exactly the quoted cost")

## A second tap, an old panel or a changed treasury cannot charge again.
func test_help_cannot_be_accepted_twice_or_when_stale() -> void:
	var s := _state(1500)
	s["town"]["pool"] = {"quay_guard": 10}
	var offer := Town.help_offer(s)
	check(not Town.accept_help(s, offer).is_empty(), "first acceptance")
	var after := s.duplicate(true)
	eq(Town.accept_help(s, offer), {}, "second acceptance")
	eq(s, after, "nothing changes on the second acceptance")
	var s2 := _state(1500)
	s2["town"]["pool"] = {"quay_guard": 10}
	var old := Town.help_offer(s2)
	s2["gold"] = 1400
	var changed := s2.duplicate(true)
	eq(Town.accept_help(s2, old), {}, "an offer for a different treasury")
	eq(s2, changed, "a stale offer charges nothing")
	eq(Town.accept_help(s2, {}), {}, "an empty offer")

## No offer when the reserve leaves too little gold, when the army has no room
## for the only recruits, or when the kept share keeps every ready troop.
func test_no_help_offer_when_nothing_would_join() -> void:
	var poor := _state(550)
	eq(Town.help_offer(poor), {}, "50 gold above the reserve buys no guard")
	var full := _state(5000)
	full["army"] = []
	for k in ["moth_swarm", "fog_wisp", "coal_sprite", "dusk_moth", "reed_drake", "storm_spirit", "bell_warden"]:
		full["army"].append({"type": k, "count": 1})
	eq(Town.help_offer(full), {}, "seven stacks leave no room for guards")
	var kept := _state(0)
	kept["town"]["garrison"] = {"quay_guard": 1}
	kept["town"]["keep"] = "half"
	eq(Town.help_offer(kept), {}, "the last guard stays to defend the town")
