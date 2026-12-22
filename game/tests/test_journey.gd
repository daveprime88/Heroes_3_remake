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
		"Hester built the Town Hall. +250 gold each day.", "Hester recruited 8 Quay Guard into the garrison."]
	var s := Journey.news_summary(news, 5)
	check(s.begins_with("Day 5  ·  +950 gold"), "income is summed: " + s)
	check(s.contains("Hester built the Town Hall.") and not s.contains("+250 gold each day"), "the build keeps its first sentence: " + s)
	check(s.contains("Hester recruited 8"), "recruits are reported: " + s)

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
