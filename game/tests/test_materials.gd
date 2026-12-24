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

## A new adventure starts with 4 timber, 4 stone and 1 bell bronze, and a
## save keeps them through the JSON round trip.
func test_a_new_adventure_has_the_start_stock() -> void:
	game.new_game("guardian", 21)
	eq(game.state["stock"], {"timber": 4, "stone": 4, "bronze": 1}, "start stock")
	game.restore_snapshot(game.snapshot())
	eq(game.state["stock"], {"timber": 4, "stone": 4, "bronze": 1}, "stock after a round trip")
	eq(typeof(game.state["stock"]["timber"]), TYPE_INT, "whole numbers after a round trip")

## A save from before materials existed has the start stock. It gets it
## once: the first change writes the key, and later changes count from it.
func test_an_old_save_gets_the_start_stock_once() -> void:
	var s := _state(1000)
	eq(Materials.stock(s), Materials.START, "stock of a save without the key")
	check(not s.has("stock"), "reading adds no key")
	Materials.add(s, "timber", -2)
	eq(s["stock"], {"timber": 2, "stone": 4, "bronze": 1}, "the first change writes the start stock")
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
	eq(Town.price("stables"), {"gold": 1400, "timber": 1, "stone": 1}, "Hill Stables price")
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
	var s := _state(5000, {"timber": 0, "stone": 0, "bronze": 0})
	s["town"]["built"]["briar"] = true
	var before := s.duplicate(true)
	check(not Town.build(s, "stables", false), "the Hill Stables need 1 timber and 1 stone")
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
	eq(skipped.map(func(e): return e["key"]), ["hall", "briar", "granary", "inn", "lookout"], "skipped buildings in plan order")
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
## stone for the Bell Tower and 3 bell bronze for the Tower and its first
## Bell Warden. The Bell Tower comes straight after the Stables.
func test_the_defence_plan_keeps_bronze_for_the_bell_tower() -> void:
	eq(Town.PLANS["defence"]["order"].slice(0, 3), ["briar", "stables", "belltower"], "the Defence order")
	var s := _state(800, {"timber": 0, "stone": 2, "bronze": 3})
	s["town"]["plan"] = "defence"
	s["town"]["reserve"] = 0
	s["town"]["built"]["briar"] = true
	s["town"]["built"]["stables"] = true
	s["town"]["pool"] = {"hillrunner": 4}
	s["town"]["auto_recruit"] = true
	eq(Town.kept_for(s, "hillrunner"), {"stone": 3, "bronze": 3}, "kept for the Tower and a Warden")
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

## A player who hires a Hillrunner by hand with the start bronze on the
## Defence plan leaves the Bell Tower short of bronze. Hester then keeps the
## Tower's 3 stone from her other buildings, so one found bell bronze is all
## that the Tower still needs.
func test_the_defence_plan_keeps_the_stone_for_the_bell_tower() -> void:
	var s := _state(20000, {"timber": 1, "stone": 3, "bronze": 1})
	s["town"]["plan"] = "defence"
	s["town"]["reserve"] = 0
	s["town"]["built"]["briar"] = true
	s["town"]["built"]["stables"] = true
	s["town"]["pool"] = {"hillrunner": 4}
	s["town"]["auto_build"] = true
	check(Town.hire(s, "hillrunner", 1, false), "the player hires a Hillrunner with the start bronze")
	eq(Town.kept_for(s, "granary"), {"stone": 3, "bronze": 3}, "the Granary leaves the stone")
	Town.process_days(s, 6)
	eq(Materials.have(s, "stone"), 3, "five mornings later the Tower's stone is still in stock")
	check(not s["town"]["built"].has("granary") and not s["town"]["built"].has("study"), "no building took the stone")
	Materials.add(s, "bronze", 1)
	Town.process_days(s, 7)
	check(s["town"]["built"].has("belltower"), "one found bell bronze is enough for the Bell Tower")
	eq(Town.kept_for(s, "granary"), {"bronze": 2}, "after the Tower only the Warden's bronze is kept")

## Every material number of the adventure in one place: the start stock, the
## price of each building and troop, each site's claim and daily amount, each
## find and the market. A change to one of them is a balance change that the
## simulator tables in build/review/r2-balance must measure again.
func test_the_material_numbers() -> void:
	eq(Materials.START, {"timber": 4, "stone": 4, "bronze": 1}, "start stock")
	eq(Materials.MARKET, {"timber": 200, "stone": 200, "bronze": 350}, "market prices")
	var needs := {}
	for k in Town.BUILDINGS:
		needs[k] = Town.BUILDINGS[k].get("needs", {})
	eq(needs, {
		"hall": {"timber": 1, "stone": 2}, "inn": {"timber": 1}, "barracks": {}, "briar": {"timber": 2},
		"stables": {"timber": 1, "stone": 1}, "belltower": {"stone": 3, "bronze": 1},
		"granary": {"timber": 1, "stone": 1}, "forge": {"stone": 2, "bronze": 1}, "study": {"stone": 1},
		"library": {"timber": 1, "stone": 2}, "lookout": {"timber": 2}, "market": {},
	}, "building materials")
	var troops := {}
	for t in Creatures.TYPES:
		if Creatures.TYPES[t]["side"] == "player" and int(Creatures.TYPES[t]["cost"]) > 0:
			troops[t] = Creatures.price(t)
	eq(troops, {"quay_guard": {"gold": 60}, "briar_scout": {"gold": 90}, "hillrunner": {"gold": 160, "bronze": 1},
		"bell_warden": {"gold": 420, "bronze": 2}}, "troop prices")
	var sites := {}
	for o in Materials.sites():
		sites[o["id"]] = [o["resource"], int(o["first"]), int(o["daily"]), o["guard"]]
	eq(sites, {"sawmill": ["timber", 2, 2, "sawmill_camp"], "quarry": ["stone", 2, 2, "quarry_camp"],
		"foundry": ["bronze", 2, 1, "foundry_camp"]}, "sites")
	var finds := {}
	for o in World.OBJECTS:
		if o["type"] == "find":
			finds[o["id"]] = o["gives"]
	eq(finds, {"timber_road": {"timber": 1}, "page_glade": {"xp": 20}, "timber_glade": {"timber": 1},
		"stone_cross": {"stone": 1}, "bronze_bridge": {"bronze": 1}, "stone_market": {"stone": 1},
		"bronze_market": {"bronze": 1}, "page_mill": {"xp": 20}, "page_harbour": {"xp": 20}}, "finds")
	var camps := {}
	for id in ["sawmill_camp", "quarry_camp", "foundry_camp"]:
		camps[id] = World.object_by_id(id)["army"]
	eq(camps, {"sawmill_camp": [{"type": "fog_wisp", "count": 6}],
		"quarry_camp": [{"type": "reed_drake", "count": 1}, {"type": "fog_wisp", "count": 2}],
		"foundry_camp": [{"type": "reed_drake", "count": 2}, {"type": "coal_sprite", "count": 2}]}, "camps")
	eq(Town.DEFENCE_KEEPS, {"stone": 3, "bronze": 3}, "the Defence plan keeps stone and bell bronze")

## Growth and Magic build the Briar Range and the Hill Stables straight after
## their first building, so a player who claims the bell foundry has
## Hillrunners to hire in a short campaign. Defence keeps its order.
func test_the_plans_build_the_dwellings_early() -> void:
	eq(Town.PLANS["growth"]["order"], ["hall", "briar", "stables", "granary", "inn", "lookout", "study", "forge", "belltower", "library"], "Growth")
	eq(Town.PLANS["defence"]["order"], ["briar", "stables", "belltower", "forge", "granary", "hall", "inn", "study", "lookout", "library"], "Defence")
	eq(Town.PLANS["magic"]["order"], ["study", "briar", "stables", "hall", "library", "inn", "granary", "forge", "lookout", "belltower"], "Magic")

## Plays the steward's mornings on the start stock with gold to spare and no
## site, until the first morning on which she waits for a material. Returns
## {"built": keys in the order she built them, "wait": that morning's line}.
func _steward_until_she_waits(plan: String) -> Dictionary:
	var s := _state(0, Materials.START.duplicate())
	s["town"]["plan"] = plan
	s["town"]["auto_build"] = true
	var built := []
	for day in range(2, 20):
		s["gold"] = 50000
		for line in Town.process_days(s, day):
			for k in Town.BUILDINGS:
				if String(line).begins_with("Hester built the %s" % Town.BUILDINGS[k]["name"]):
					built.append(k)
			if String(line).begins_with("Hester waits for "):
				return {"built": built, "wait": String(line)}
	return {"built": built, "wait": ""}

## Without any site, find or trade, the start stock pays for four buildings
## on every plan before Hester waits for a material. Defence reaches the Bell
## Tower on the start stock, and never spends the bell bronze on the Anchor
## Forge first.
func test_without_a_site_each_plan_builds_four_buildings_before_hester_waits() -> void:
	var growth := _steward_until_she_waits("growth")
	eq(growth["built"], ["hall", "briar", "stables", "study"], "Growth")
	eq(growth["wait"], "Hester waits for 1 timber and 1 stone for the Harbour Granary.", "Growth waits")
	var defence := _steward_until_she_waits("defence")
	eq(defence["built"], ["briar", "stables", "belltower", "inn"], "Defence")
	eq(defence["wait"], "Hester waits for 2 stone and 1 bell bronze for the Anchor Forge.", "Defence waits")
	var magic := _steward_until_she_waits("magic")
	eq(magic["built"], ["study", "briar", "stables", "hall"], "Magic")
	eq(magic["wait"], "Hester waits for 1 timber and 2 stone for the Star Library.", "Magic waits")
	# The Bell Tower comes on the third morning, before any other building.
	var s := _state(50000, Materials.START.duplicate())
	s["town"]["plan"] = "defence"
	s["town"]["auto_build"] = true
	Town.process_days(s, 4)
	eq(s["town"]["built"].keys(), ["barracks", "briar", "stables", "belltower"], "Defence after three mornings")

## On a morning when Hester has the gold for a building but lacks a
## material, the news says what she waits for, every such morning. A morning
## on which she builds, or lacks gold too, says nothing of the kind.
func test_hester_says_each_morning_that_she_waits_for_a_material() -> void:
	var s := _state(5000, {"timber": 0, "stone": 0, "bronze": 0})
	s["town"]["plan"] = "growth"
	s["town"]["auto_build"] = true
	eq(Town.steward_waits(s), {"key": "hall", "missing": {"timber": 1, "stone": 2}}, "she waits for the Town Hall")
	for day in [2, 3]:
		check(Town.process_days(s, day).has("Hester waits for 1 timber and 2 stone for the Town Hall."), "day %d names the wait" % day)
	Materials.add(s, "timber", 1)
	Materials.add(s, "stone", 2)
	var news := Town.process_days(s, 4)
	check(news.any(func(n): return String(n).begins_with("Hester built the Town Hall")), "she builds once the materials come")
	check(not news.any(func(n): return String(n).begins_with("Hester waits")), "no wait on a morning she builds")
	var poor := _state(100, {"timber": 0, "stone": 0, "bronze": 0})
	poor["town"]["auto_build"] = true
	eq(Town.steward_waits(poor), {}, "short of gold, she saves and does not wait for materials")
	check(not Town.process_days(poor, 2).any(func(n): return String(n).begins_with("Hester waits")), "no wait line when gold is short")
	var off := _state(5000, {"timber": 0, "stone": 0, "bronze": 0})
	check(not Town.process_days(off, 2).any(func(n): return String(n).begins_with("Hester waits")), "no wait line with Auto-build off")

## On the Defence plan after the Bell Tower stands, Hester keeps 2 bell
## bronze for a Bell Warden. When she waits for 1 more for the Anchor Forge,
## the stock shows 2, so the morning line says what she keeps before what
## she waits for. A saved morning reads the line back the same way.
func test_the_waiting_line_says_what_hester_keeps() -> void:
	const DayChange := preload("res://ui/day_change.gd")
	var s := _state(5000, {"timber": 0, "stone": 2, "bronze": 2})
	s["town"]["plan"] = "defence"
	s["town"]["auto_build"] = true
	for k in ["briar", "stables", "belltower", "granary", "hall", "inn", "study", "lookout", "library"]:
		Town.restore(s["town"], k)
	eq(Town.steward_waits(s), {"key": "forge", "missing": {"bronze": 1}, "kept": {"bronze": 2}, "aim": "a Bell Warden"},
		"she waits for 1 bell bronze and keeps 2")
	var news := Town.process_days(s, 2)
	var line := "Hester keeps 2 bell bronze for a Bell Warden and waits for 1 bell bronze for the Anchor Forge."
	check(news.has(line), "the news says what she keeps: %s" % [news])
	eq(Town.parse_waits_news(line), {"key": "forge", "missing": {"bronze": 1}, "kept": {"bronze": 2}, "aim": "a Bell Warden"},
		"the news line reads back")
	var report := DayChange.items(news, {}, s)
	eq(report.filter(func(e): return e["kind"] == "waits").map(func(e): return e["text"]),
		["Hester keeps 2 bell bronze for a Bell Warden and waits for 1 more. The bell foundry has it."], "the report's line")
	eq(DayChange.waits_line({"stone": 2, "bronze": 1}, s, {"bronze": 2}, "a Bell Warden"),
		"Hester keeps 2 bell bronze for a Bell Warden and waits for 2 stone and 1 more bell bronze.", "two materials, one of them kept")
	eq(DayChange.waits_line({"stone": 1}, _state(0), {"stone": 3}, "the Bell Tower"),
		"Hester keeps 3 stone for the Bell Tower and waits for 1 more. The quarry south of the fog has it.", "the Tower's stone")
	var plain := _state(5000, {"timber": 0, "stone": 0, "bronze": 0})
	plain["town"]["plan"] = "defence"
	for k in ["briar", "stables", "belltower", "granary", "hall", "inn", "study", "lookout", "library"]:
		Town.restore(plain["town"], k)
	eq(Town.steward_waits(plain), {"key": "forge", "missing": {"stone": 2, "bronze": 1}}, "with no bronze in stock the line names no keep")
	# With 1 bell bronze of the 2 that she keeps, 2 more must arrive.
	var one := plain.duplicate(true)
	one["stock"] = {"timber": 0, "stone": 2, "bronze": 1}
	eq(Town.steward_waits(one), {"key": "forge", "missing": {"bronze": 2}, "kept": {"bronze": 1}, "aim": "a Bell Warden"},
		"she keeps 1 and waits for 2 more")

## The morning report turns the wait into one line that names the material
## and where it comes from: the site while Saltmere does not own it, then the
## site that sends more each morning, and the market once it is open.
func test_the_morning_report_says_where_the_material_comes_from() -> void:
	const DayChange := preload("res://ui/day_change.gd")
	var s := _state(5000, {"timber": 0, "stone": 0, "bronze": 0})
	s["town"]["plan"] = "defence"
	s["town"]["auto_build"] = true
	var news := Town.process_days(s, 2)
	eq(news, ["Day 2: +500 gold.", "Hester waits for 2 timber for the Briar Range."], "the night's news")
	var report := DayChange.items(news, {}, s)
	eq(report[1], {"kind": "waits", "key": "briar", "missing": {"timber": 2},
		"text": "Hester waits for 2 timber. The sawmill north of Saltmere has it."}, "the report's line")
	check(DayChange.has_news(report), "the report holds for the line")
	Town.restore(s["town"], "market")
	eq(DayChange.waits_line({"timber": 2}, s), "Hester waits for 2 timber. The sawmill north of Saltmere and the market have it.", "with the market")
	s["done"]["sawmill"] = true
	eq(DayChange.waits_line({"timber": 2}, s), "Hester waits for 2 timber. The sawmill sends more each morning, and the market has it.", "an owned site")
	s["town"]["built"].erase("market")
	eq(DayChange.waits_line({"timber": 2}, s), "Hester waits for 2 timber. The sawmill sends more each morning.", "an owned site, market closed")
	# A line over DayChange.WAITS_CHARS names the sites alone, and then every
	# site and the market as places that have the materials.
	eq(DayChange.waits_line({"timber": 1, "stone": 1}, s), "Hester waits for 1 timber and 1 stone. The sawmill and the quarry have them.", "two materials, one site owned")
	eq(DayChange.waits_line({"stone": 3, "bronze": 1}, _state(0)), "Hester waits for 3 stone and 1 bell bronze. The quarry and the bell foundry have them.", "two sites")
	s["done"]["quarry"] = true
	eq(DayChange.waits_line({"timber": 1, "stone": 1}, s), "Hester waits for 1 timber and 1 stone. The sawmill and the quarry send more each morning.", "two owned sites")
	Town.restore(s["town"], "market")
	var fresh := _state(0)
	Town.restore(fresh["town"], "market")
	eq(DayChange.waits_line({"stone": 3, "bronze": 1}, fresh), "Hester waits for 3 stone and 1 bell bronze. The quarry, the bell foundry and the market have them.", "two sites and the market")
	eq(DayChange.waits_line({"bronze": 2}, s), "Hester waits for 2 bell bronze. The bell foundry east of the river and the market have it.", "one material keeps where its site lies")
	for k in [{"timber": 1, "stone": 2}, {"stone": 3, "bronze": 1}]:
		check(DayChange.waits_line(k, s).length() <= DayChange.WAITS_CHARS, "short enough: " + DayChange.waits_line(k, s))
	eq(Materials.parse_amounts("1 timber, 2 stone and 1 bell bronze"), {"timber": 1, "stone": 2, "bronze": 1}, "amounts read back")
	eq(Materials.parse_amounts("2 gold"), {}, "gold is no material")
	eq(DayChange.items(["Hester waits for 2 amber for the Briar Range."], {}, s), [{"kind": "text", "text": "Hester waits for 2 amber for the Briar Range."}], "an unknown material stays text")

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
