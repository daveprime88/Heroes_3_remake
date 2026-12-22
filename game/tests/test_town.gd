extends "res://tests/test_case.gd"

func _state(gold: int) -> Dictionary:
	return {"gold": gold, "town": Town.new_town(), "army": [{"type": "quay_guard", "count": 5}]}

## The steward builds and recruits by default, with a protected reserve.
func test_defaults_build_and_recruit_with_a_reserve() -> void:
	var t := Town.new_town()
	check(t["auto_build"], "auto build is on by default")
	check(t["auto_recruit"], "auto recruit is on by default")
	check(int(t["reserve"]) > 0, "a reserve is set by default")

## Over many days the steward's spending never takes gold below the reserve.
func test_steward_never_spends_the_reserve() -> void:
	for plan in Town.PLANS:
		var s := _state(3000)
		s["town"]["plan"] = plan
		s["town"]["reserve"] = 1000
		for day in range(2, 40):
			var before: int = s["gold"] + Town.income(s["town"])
			Town.process_days(s, day)
			check(int(s["gold"]) >= 1000 or int(s["gold"]) == before,
				"%s day %d: gold %d fell below the reserve" % [plan, day, s["gold"]])

## Processing the same day twice, as after a reload, pays and recruits once.
func test_reprocessing_a_day_changes_nothing() -> void:
	var s := _state(5000)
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
