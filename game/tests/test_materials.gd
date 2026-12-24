extends "res://tests/test_case.gd"
## Timber, stone and bell bronze: the stock, prices, the steward, the market,
## the guarded sites, the finds and where they stand on the map.

const GameScript := preload("res://autoload/game.gd")
const Forecast := preload("res://ui/town_forecast.gd")

const SITES := ["sawmill", "quarry", "foundry"]

func _state(gold: int, stock = null) -> Dictionary:
	var s := {"gold": gold, "town": Town.new_town(), "army": [{"type": "quay_guard", "count": 5}], "done": {}}
	if stock != null:
		s["stock"] = stock
	return s

## The ids of every site, camp and find.
static func _new_objects() -> Array:
	var out := []
	for o in World.OBJECTS:
		if o["type"] in ["site", "find"]:
			out.append(o["id"])
			if o.has("guard"):
				out.append(o["guard"])
	return out

# --- Stock and prices ---------------------------------------------------------

## A new adventure starts with 4 timber, 3 stone and 1 bell bronze, and a
## save keeps them through the JSON round trip.
func test_a_new_adventure_has_the_start_stock() -> void:
	game.new_game("guardian", 21)
	eq(game.state["stock"], {"timber": 4, "stone": 3, "bronze": 1}, "start stock")
	game.restore_snapshot(game.snapshot())
	eq(game.state["stock"], {"timber": 4, "stone": 3, "bronze": 1}, "stock after a round trip")
	eq(typeof(game.state["stock"]["timber"]), TYPE_INT, "whole numbers after a round trip")

## A save from before materials existed has the start stock. It gets it
## once: the first change writes the key, and later changes count from it.
func test_an_old_save_gets_the_start_stock_once() -> void:
	var s := _state(1000)
	eq(Materials.stock(s), Materials.START, "stock of a save without the key")
	check(not s.has("stock"), "reading adds no key")
	Materials.add(s, "timber", -2)
	eq(s["stock"], {"timber": 2, "stone": 3, "bronze": 1}, "the first change writes the start stock")
	Materials.add(s, "timber", -2)
	eq(Materials.have(s, "timber"), 0, "no second gift of the start stock")
	Materials.add(s, "timber", -5)
	eq(Materials.have(s, "timber"), 0, "stock never goes below zero")

## A save from version 0.5.0 has no stock. It loads, resumes the battle it
## left, has the start stock, and plays on to the ending.
func test_a_save_from_0_5_0_plays_on_with_the_start_stock() -> void:
	const Player := preload("res://tests/balance_player.gd")
	const Run := preload("res://tests/balance_run.gd")
	var text := FileAccess.get_file_as_string("res://tests/old_saves/old050_spellcaster_odile_bot_lantern_mill_cmd4_defend.json")
	check(text.contains("\"hints\"") and not text.contains("\"stock\""), "a 0.5.0 save without stock")
	var was: String = game.save_path
	game.save_path = "user://materials_old050.json"
	var w := FileAccess.open(game.save_path, FileAccess.WRITE)
	w.store_string(text)
	w.close()
	check(game.load_game(), "the 0.5.0 save loads")
	check(not game.state.has("stock"), "loading adds no key")
	eq(Materials.stock(game.state), Materials.START, "the start stock")
	var b: Battle = game.resume_battle()
	eq(b.commands.size(), 4, "the four orders replay")
	b.apply({"t": "auto"})
	game.finish_battle(b)
	var p = Player.new(game, "odile", Run.STYLES["bot"])
	check(p.play(), "the adventure reaches the ending: " + p.stuck_reason)
	check(game.state.has("stock"), "the steward's first building wrote the stock")
	check(Materials.stock(game.state)["timber"] < Materials.START["timber"], "the steward spent timber: " + str(Materials.stock(game.state)))
	game.delete_save()
	game.save_path = was

## Every building and troop that costs materials names known materials, and
## the price text lists gold and each material.
func test_prices_name_known_materials() -> void:
	for k in Town.BUILDINGS:
		for m in Town.BUILDINGS[k].get("needs", {}):
			check(Materials.TABLE.has(m), "%s needs a known material %s" % [k, m])
	for t in Creatures.TYPES:
		for m in Creatures.TYPES[t].get("needs", {}):
			check(Materials.TABLE.has(m), "%s needs a known material %s" % [t, m])
	eq(Town.price("belltower"), {"gold": 1400, "stone": 3, "bronze": 1}, "Bell Tower price")
	eq(Town.BUILDINGS["belltower"]["req"], ["stables"], "the Bell Tower needs only the Hill Stables")
	eq(Creatures.price("hillrunner"), {"gold": 160, "bronze": 1}, "Hillrunner price")
	eq(Creatures.price("bell_warden"), {"gold": 420, "bronze": 2}, "Bell Warden price")
	eq(Creatures.price("quay_guard"), {"gold": 60}, "Quay Guards cost gold alone")
	eq(Creatures.price("briar_scout"), {"gold": 90}, "Briar Scouts cost gold alone")
	eq(Materials.price_text(Town.price("belltower")), "1,400 gold, 3 stone and 1 bell bronze", "price as words")
	eq(Materials.amount_text("bronze", 2), "2 bell bronze", "a bronze amount")

## A building that lacks a material is not built and nothing is charged. The
## shortfall names the material and how much is missing.
func test_a_building_needs_its_materials() -> void:
	var s := _state(5000, {"timber": 1, "stone": 0, "bronze": 0})
	s["town"]["built"]["briar"] = true
	var before := s.duplicate(true)
	check(not Town.build(s, "stables", false), "the Hill Stables need 2 timber and 1 stone")
	eq(s, before, "a refused build charges nothing")
	eq(Materials.shortfall(s, Town.price("stables"), false), {"timber": 1, "stone": 1}, "what is missing")
	Materials.add(s, "timber", 1)
	Materials.add(s, "stone", 1)
	check(Town.build(s, "stables", false), "the Hill Stables with their materials")
	eq(int(s["gold"]), 3600, "gold after the build")
	eq(s["stock"], {"timber": 0, "stone": 0, "bronze": 0}, "materials after the build")

## The reserve still counts for gold. A shortfall of gold alone names gold.
func test_gold_and_materials_are_checked_together() -> void:
	var s := _state(1200, {"timber": 5, "stone": 5, "bronze": 5})
	s["town"]["reserve"] = 500
	eq(Materials.shortfall(s, Town.price("study"), true), {"gold": 300}, "gold above the reserve is short")
	eq(Materials.shortfall(s, Town.price("study"), false), {}, "the whole treasury pays")
	check(not Town.build(s, "study", true), "the steward's purse is short")
	check(Town.build(s, "study", false), "the player may use the reserve")

## A Hillrunner needs 1 bell bronze and a Bell Warden 2. Hiring and the
## quantity limit stop at what the stock covers.
func test_higher_tiers_need_bell_bronze() -> void:
	var s := _state(10000, {"timber": 0, "stone": 0, "bronze": 3})
	s["town"]["pool"] = {"hillrunner": 4, "bell_warden": 2, "quay_guard": 8}
	eq(Town.most_units(s, "hillrunner", false), 3, "three bronze pay for three Hillrunners")
	eq(Town.most_units(s, "bell_warden", false), 1, "three bronze pay for one Bell Warden")
	eq(Town.most_units(s, "quay_guard", false), 8, "guards need no bronze")
	eq(Forecast.hire_max(s, "hillrunner"), 3, "the picker's limit agrees")
	check(not Town.hire(s, "hillrunner", 4, false), "four Hillrunners need four bronze")
	check(Town.hire(s, "bell_warden", 1, false), "one Bell Warden")
	eq(Materials.have(s, "bronze"), 1, "bronze after one Bell Warden")
	eq(int(s["gold"]), 9580, "gold after one Bell Warden")

## Hire all buys the strongest tier first and only what the stock covers.
func test_hire_all_stops_at_the_stock() -> void:
	var s := _state(10000, {"timber": 0, "stone": 0, "bronze": 3})
	s["town"]["pool"] = {"hillrunner": 4, "bell_warden": 2, "quay_guard": 2}
	var preview := Forecast.hire_preview(s, false)
	var bought := Town.recruit_all(s, false)
	eq(bought, {"bell_warden": 1, "hillrunner": 1, "quay_guard": 2}, "what Hire all buys")
	eq(preview["bought"], bought, "the preview before the second tap agrees")
	eq(Materials.have(s, "bronze"), 0, "all bronze used")
	eq(int(preview["cost"]), 420 + 160 + 120, "the total gold before the second tap")

# --- The steward ---------------------------------------------------------------

## The steward skips a building whose materials are short and builds the
## next one in the plan. She names what she skipped and why.
func test_the_steward_skips_a_building_without_its_materials() -> void:
	var s := _state(4000, {"timber": 0, "stone": 3, "bronze": 0})
	s["town"]["plan"] = "growth"
	s["town"]["auto_build"] = true
	eq(Town.next_building(s["town"])["key"], "hall", "the plan starts with the Town Hall")
	eq(Town.steward_next(s)["key"], "study", "the first plan building with its materials")
	var skipped := Town.steward_skipped(s)
	eq(skipped.map(func(e): return e["key"]), ["hall", "granary", "inn", "briar", "lookout"], "skipped buildings in plan order")
	eq(skipped[0]["missing"], {"timber": 1}, "why the Town Hall waits")
	Town.process_days(s, 2)
	check(s["town"]["built"].has("study"), "she built the Lamp Study")
	check(not s["town"]["built"].has("hall"), "she skipped the Town Hall")

## When gold is the only shortage, the steward keeps saving for the next
## building in the plan.
func test_the_steward_saves_gold_when_only_gold_is_short() -> void:
	var s := _state(600, {"timber": 3, "stone": 3, "bronze": 1})
	s["town"]["auto_build"] = true
	eq(Town.steward_next(s)["key"], "hall", "the Town Hall has its materials")
	Town.process_days(s, 2)
	eq(s["town"]["built"].size(), 1, "nothing built while gold is short")
	eq(Town.steward_next(s)["key"], "hall", "she still saves for the Town Hall")

## The steward never trades, and never spends materials she does not have.
func test_the_steward_never_trades() -> void:
	var s := _state(20000, {"timber": 0, "stone": 0, "bronze": 0})
	Town.restore(s["town"], "market")
	s["town"]["auto_build"] = true
	s["town"]["auto_recruit"] = true
	s["town"]["pool"]["hillrunner"] = 4
	Town.process_days(s, 6)
	eq(s["stock"], {"timber": 0, "stone": 0, "bronze": 0}, "no materials bought")
	eq(s["town"]["built"].keys(), ["barracks", "market"], "nothing built without materials")
	check(not s["town"]["garrison"].has("hillrunner"), "no Hillrunners without bronze")

## The chest's repair of the Seaside Inn and the market that the first
## lantern reopens cost no materials, even with an empty stock.
func test_the_chest_inn_and_the_market_cost_no_materials() -> void:
	game.new_game("guardian", 21)
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	check(not Materials.can_pay(game.state, Town.price("inn"), false), "the inn costs timber to build by hand")
	game.apply_effect("chest_gold")
	check(game.state["town"]["built"].has("inn"), "the chest repaired the Seaside Inn")
	Town.restore(game.state["town"], "market")
	check(Materials.market_open(game.state), "the Moonlit Market reopened")
	eq(game.state["stock"], {"timber": 0, "stone": 0, "bronze": 0}, "no materials spent")

## In the Defence plan, once the Hill Stables stand, the steward keeps 3
## bell bronze for the Bell Tower and its first Bell Warden. The Bell Tower
## comes straight after the Stables.
func test_the_defence_plan_keeps_bronze_for_the_bell_tower() -> void:
	eq(Town.PLANS["defence"]["order"].slice(0, 3), ["briar", "stables", "belltower"], "the Defence order")
	var s := _state(800, {"timber": 0, "stone": 2, "bronze": 3})
	s["town"]["plan"] = "defence"
	s["town"]["reserve"] = 0
	s["town"]["built"]["briar"] = true
	s["town"]["built"]["stables"] = true
	s["town"]["pool"] = {"hillrunner": 4}
	s["town"]["auto_recruit"] = true
	eq(Town.kept_for(s, "hillrunner"), {"bronze": 3}, "kept for the Tower and a Warden")
	eq(Town.kept_for(s, "belltower"), {}, "the Tower may use it")
	Town.process_days(s, 2)
	check(not s["town"]["garrison"].has("hillrunner"), "no Hillrunner takes the kept bronze")
	eq(Materials.have(s, "bronze"), 3, "bronze kept")
	check(Town.hire(s, "hillrunner", 1, false), "the player may still hire by hand")
	var t := _state(5000, {"timber": 0, "stone": 3, "bronze": 3})
	t["town"]["plan"] = "defence"
	t["town"]["built"]["briar"] = true
	t["town"]["built"]["stables"] = true
	t["town"]["auto_build"] = true
	t["town"]["auto_recruit"] = true
	Town.process_days(t, 2)
	check(t["town"]["built"].has("belltower"), "the steward builds the Bell Tower")
	eq(t["town"]["garrison"].get("bell_warden", 0), 1, "and hires its first Bell Warden")
	eq(Materials.have(t, "bronze"), 0, "with the kept bronze")
	eq(Town.kept_for(t, "hillrunner"), {}, "nothing kept once a Bell Warden is hired")

# --- The market -------------------------------------------------------------------

## Once the Moonlit Market is open, the player can buy one timber or stone
## for 200 gold and one bell bronze for 350 gold. Before, nothing sells.
func test_the_market_sells_materials_once_open() -> void:
	var s := _state(1000, {"timber": 0, "stone": 0, "bronze": 0})
	check(not Town.trade(s, "timber"), "no trade before the market opens")
	eq(int(s["gold"]), 1000, "nothing charged")
	Town.restore(s["town"], "market")
	check(Town.trade(s, "timber"), "timber")
	check(Town.trade(s, "stone"), "stone")
	check(Town.trade(s, "bronze"), "bell bronze")
	eq(int(s["gold"]), 1000 - 200 - 200 - 350, "prices")
	eq(s["stock"], {"timber": 1, "stone": 1, "bronze": 1}, "one of each")
	check(not Town.trade(s, "bronze"), "250 gold does not buy bronze")
	check(not Town.trade(s, "gold"), "gold is not a material")

# --- Sites ------------------------------------------------------------------------

## Each site has its own camp. While the camp stands, using the site starts
## that camp's battle, even from a tile outside the camp's zone.
func test_a_site_is_bound_to_its_camp() -> void:
	for id in SITES:
		game.new_game("guardian", 31)
		var o := World.object_by_id(id)
		var camp := World.object_by_id(o["guard"])
		check(not camp.is_empty() and camp["type"] == "guard", id + " has a camp")
		eq(Materials.guarded_site(camp)["id"], id, id + " is the site of its camp")
		eq(game.interact(o), "@battle:" + String(o["guard"]), id + " starts its camp's battle")
		check(not game.state["done"].has(id), id + " is not claimed")
		eq(game.state["stock"], Materials.START, id + " gave nothing")

## Beating the camp claims the site: 2 units at once, then the daily units
## each morning from the next morning, and the forecast agrees with the rules.
func test_beating_a_camp_claims_its_site() -> void:
	for id in SITES:
		game.new_game("guardian", 41)
		game.state["army"] = [{"type": "quay_guard", "count": 60}, {"type": "briar_scout", "count": 40}]
		var o := World.object_by_id(id)
		var key: String = o["resource"]
		var b: Battle = game.begin_battle(o["guard"])
		b.apply({"t": "auto"})
		var res: Dictionary = game.finish_battle(b)
		eq(res["outcome"], "win", id + ": the large army wins")
		eq(res.get("claimed", ""), id, id + ": claimed by the win")
		eq(Materials.have(game.state, key), int(Materials.START[key]) + 2, id + ": 2 at once")
		eq(game.interact(o), "@site:" + id, id + ": a second visit gives nothing more")
		eq(Materials.have(game.state, key), int(Materials.START[key]) + 2, id + ": nothing on a second visit")
		var fc := Forecast.days(game.state, 2)
		var news: Array = game.end_day()
		var daily := int(o["daily"])
		eq(Materials.have(game.state, key), int(Materials.START[key]) + 2 + daily, id + ": the first morning pays")
		check(news.has("The %s sent %s." % [Materials.TABLE[key]["site_name"], Materials.amount_text(key, daily)]), id + ": the morning news names it")
		eq(Materials.daily(game.state), {key: daily}, id + ": daily income")
		eq(Materials.parse_news(news[1] if news.size() > 1 else ""), {"key": key, "amount": daily}, id + ": the news line reads back")
		check(fc.size() == 2, id + ": a forecast")

## A lost camp battle claims nothing, and the camp still binds the site.
func test_a_lost_camp_battle_claims_nothing() -> void:
	game.new_game("spellcaster", 51)
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	var b: Battle = game.begin_battle("foundry_camp")
	b.apply({"t": "auto"})
	var res: Dictionary = game.finish_battle(b)
	eq(res["outcome"], "lose", "one guard loses")
	check(not res.has("claimed"), "no claim")
	check(not game.state["done"].has("foundry"), "the foundry is not claimed")
	eq(game.interact(World.object_by_id("foundry")), "@battle:foundry_camp", "the camp still binds the foundry")

# --- Finds --------------------------------------------------------------------------

## Each find gives its gift once and then leaves the map. A log page gives
## experience.
func test_each_find_gives_once() -> void:
	game.new_game("guardian", 61)
	var pages := 0
	for o in World.OBJECTS:
		if o["type"] != "find":
			continue
		var before: Dictionary = game.state.duplicate(true)
		eq(game.interact(o), "@got:" + String(o["id"]), o["id"] + " is taken")
		for k in o["gives"]:
			if k == "xp":
				pages += 1
				eq(int(game.state["hero"]["xp"]) - int(before["hero"]["xp"]), int(o["gives"][k]), o["id"] + " experience")
			else:
				eq(Materials.have(game.state, k) - Materials.have(before, k), int(o["gives"][k]), o["id"] + " " + k)
		check(not game.object_visible(o), o["id"] + " leaves the map")
		check(game.object_at(o["pos"]).is_empty(), o["id"] + " no longer blocks its tile")
	eq(pages, 3, "three log pages")

## The Town button's mark asks the same question as the purchase: a building
## whose gold is there but whose materials are not does not count.
func test_the_town_button_counts_materials() -> void:
	game.new_game("guardian", 71)
	game.state["gold"] = 5000
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	game.state["town"]["pool"] = {}
	eq(game.town_spend(), "", "nothing to buy without materials or recruits")
	game.state["town"]["pool"] = {"quay_guard": 1}
	eq(game.town_spend(), "spare", "a Quay Guard costs gold alone")
	game.state["town"]["pool"] = {"hillrunner": 2}
	eq(game.town_spend(), "", "a Hillrunner needs bronze")
	game.state["stock"]["bronze"] = 1
	eq(game.town_spend(), "spare", "with one bronze")

## Help after a defeat copies the stock to its trial, hires only what the
## stock covers and names the materials it uses.
func test_help_after_a_defeat_uses_the_stock() -> void:
	var s := _state(2000, {"timber": 0, "stone": 0, "bronze": 1})
	s["army"] = [{"type": "hillrunner", "count": 1}]
	s["town"]["pool"] = {"hillrunner": 4}
	var offer := Town.help_offer(s)
	eq(offer["hire"], {"hillrunner": 1}, "one Hillrunner for one bronze")
	eq(offer["materials"], {"bronze": 1}, "the bronze it uses")
	eq(Materials.have(s, "bronze"), 1, "the offer changes nothing")
	eq(Town.accept_help(s, offer), {"hillrunner": 1}, "accepted")
	eq(Materials.have(s, "bronze"), 0, "the bronze is spent")

# --- Saves ------------------------------------------------------------------------------

## A save with a damaged stock does not load. A save without one does.
func test_the_save_check_reads_the_stock() -> void:
	game.new_game("guardian", 81)
	var s: Dictionary = game.state.duplicate(true)
	eq(GameScript._check_state(s), "", "a new save passes")
	s.erase("stock")
	eq(GameScript._check_state(s), "", "a save without a stock passes")
	for bad in ["lots", {"timber": -1}, {"timber": 1.5}, {"amber": 1}]:
		s["stock"] = bad
		eq(GameScript._check_state(s), "stock", "a bad stock: %s" % str(bad))

# --- The map ---------------------------------------------------------------------

## The state of a hero who has opened every region with `companion`.
func _opened(companion: String) -> void:
	game.new_game("guardian", 91)
	for f in ["moth", "lantern1", "companion", "marsh_crossed", "ferryman"]:
		game.set_flag(f)
	if companion == "bram":
		game.set_flag("bridge_mended")
		game.state["done"]["bridge"] = true
	game.state["companion"] = companion
	game.state["lanterns"] = 2
	for id in ["glade_wisps", "bridge_sentries", "mill_drakes", "harbour_storm", "moth_guard"]:
		game.state["done"][id] = true

## Every site, camp and find stands on open ground that both companions can
## reach, and no camp zone covers another object.
func test_every_site_and_find_is_reachable_with_either_companion() -> void:
	for comp in ["bram", "odile"]:
		_opened(comp)
		for o in World.OBJECTS:
			if not o["id"] in _new_objects():
				continue
			check(World.COST.has(World.tile(o["pos"])), "%s stands on open ground" % o["id"])
			var p: Dictionary = game.find_path(World.START, o["pos"])
			check(not p["path"].is_empty(), "%s: %s is reachable from the start" % [comp, o["id"]])

## The finds and the camps never close a way. Every leg of the story's route
## costs the same moves with them on the map as on a map without them, for
## both companions, and no leg enters a new camp's zone.
func test_finds_and_camps_leave_the_story_route_open() -> void:
	var common := [
		[World.START, Vector2i(6, 7)], [Vector2i(6, 8), Vector2i(9, 1)], [Vector2i(9, 2), Vector2i(10, 19)],
		[Vector2i(10, 18), Vector2i(7, 18)], [Vector2i(10, 18), Vector2i(12, 18)],
		[Vector2i(21, 3), Vector2i(32, 15)], [Vector2i(31, 14), Vector2i(35, 6)],
		[Vector2i(21, 3), World.TOWN], [Vector2i(31, 14), Vector2i(21, 9)], [World.START, Vector2i(10, 13)],
	]
	var own := {
		"bram": [[Vector2i(10, 18), Vector2i(14, 10)], [Vector2i(15, 10), Vector2i(21, 2)]],
		"odile": [[Vector2i(10, 18), Vector2i(13, 3)], [Vector2i(15, 3), Vector2i(21, 2)]],
	}
	var camps := []
	for o in World.OBJECTS:
		if o["type"] == "site":
			camps.append(World.object_by_id(o["guard"])["pos"])
	for comp in ["bram", "odile"]:
		_opened(comp)
		var bare: Node = Bare.new()
		bare.save_enabled = false
		bare.hidden = _new_objects()
		bare.state = game.state.duplicate(true)
		bare._state_replaced()
		for leg in common + own[comp]:
			var a: Dictionary = game.find_path(leg[0], leg[1])
			var b: Dictionary = bare.find_path(leg[0], leg[1])
			check(not a["path"].is_empty(), "%s: a way from %s to %s" % [comp, leg[0], leg[1]])
			check(not b["path"].is_empty(), "%s: a way from %s to %s on the bare map" % [comp, leg[0], leg[1]])
			if a["path"].is_empty() or b["path"].is_empty():
				continue
			eq(int(a["costs"].back()), int(b["costs"].back()), "%s: moves from %s to %s" % [comp, leg[0], leg[1]])
			for step in a["path"]:
				for c in camps:
					check(absi(step.x - c.x) > 1 or absi(step.y - c.y) > 1, "%s: the way from %s to %s enters the camp zone at %s" % [comp, leg[0], leg[1], step])
		bare.free()

## No site, camp or find stands on the tile of a landmark's name plate,
## where its picture would hide the name. The points are where the map view
## draws "Saltmere", "Market", "Mill" and "Harbour".
func test_no_new_object_hides_a_landmark_name() -> void:
	for at in [Vector2(2.55, 8.45), Vector2(10.5, 20.12), Vector2(21.7, 3.12), Vector2(32.35, 7.05)]:
		var cell := Vector2i(at.floor())
		for o in World.OBJECTS:
			if o["id"] in _new_objects():
				check(o["pos"] != cell, "%s stands on the name plate at %s" % [o["id"], cell])

## A Game that leaves the objects in `hidden` off the map.
class Bare extends "res://autoload/game.gd":
	var hidden: Array = []
	func object_visible(o: Dictionary) -> bool:
		return not o["id"] in hidden and super(o)
