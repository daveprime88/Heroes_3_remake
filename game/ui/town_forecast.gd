extends RefCounted
## Previews for the town screen. Each preview runs the real rules in `Town` and
## `Progression` on a deep copy of the save, so the screen never keeps its own
## copy of a rule that could drift from the game.

const PREVIEW_DAYS := 14

## Gold the salt mines add each morning. `Game.end_day()` adds this before
## `Town.process_days()` runs, so the forecast adds it in the same order.
static func mine_income(state: Dictionary) -> int:
	return int(state.get("mines", 0)) * 200

static func daily_income(state: Dictionary) -> int:
	return Town.income(state["town"]) + mine_income(state)

## What the steward does on each of the next `count` days if the player does
## nothing else. Each entry has: day, income, built (keys), build_cost,
## hired ({type: count}), hire_cost, gold (after the day), stock (materials
## after the day, by key) and week (true when new recruits arrive that
## morning). The rules pay each claimed site, so the forecast agrees with
## them on when a site pays.
static func days(state: Dictionary, count: int = PREVIEW_DAYS) -> Array:
	var sim: Dictionary = state.duplicate(true)
	var out := []
	for i in range(count):
		var town: Dictionary = sim["town"]
		var day := int(sim["day"]) + 1
		var gold_before := int(sim["gold"])
		var built_before: Dictionary = town["built"].duplicate()
		var garrison_before: Dictionary = town["garrison"].duplicate()
		sim["day"] = day
		sim["gold"] = gold_before + mine_income(sim)
		var news := Town.process_days(sim, day)
		var built := []
		var build_cost := 0
		for k in town["built"]:
			if not built_before.has(k):
				built.append(k)
				build_cost += int(Town.BUILDINGS[k]["cost"])
		var hired := {}
		var hire_cost := 0
		for t in town["garrison"]:
			var n := int(town["garrison"][t]) - int(garrison_before.get(t, 0))
			if n > 0:
				hired[t] = n
				hire_cost += n * int(Creatures.t(t)["cost"])
		var gold := int(sim["gold"])
		out.append({
			"day": day,
			"income": gold - gold_before + build_cost + hire_cost,
			"built": built,
			"build_cost": build_cost,
			"hired": hired,
			"hire_cost": hire_cost,
			"gold": gold,
			"stock": Materials.stock(sim).duplicate(),
			"week": news.any(func(n): return String(n).begins_with("A new week")),
		})
	return out

## The steward's outlook: the next building, the day she can afford it and
## whether she spends anything tomorrow. Keys: next (Town.steward_next: the
## next building whose materials are in stock), skipped
## (Town.steward_skipped: the buildings she passes over and why),
## build_day (-1 if not within the preview), tomorrow (first entry of days()),
## spends_tomorrow, paused (true when Auto-build and Auto-hire are both off)
## and forecast (the full list).
static func outlook(state: Dictionary) -> Dictionary:
	var town: Dictionary = state["town"]
	var fc := days(state)
	# Hester chooses in the morning, after the sites have sent their materials.
	var dawn: Dictionary = state.duplicate(true)
	Materials.collect(dawn)
	var nb := Town.steward_next(dawn)
	var build_day := -1
	if not nb.is_empty():
		for e in fc:
			if nb["key"] in e["built"]:
				build_day = int(e["day"])
				break
	var t: Dictionary = fc[0]
	return {
		"next": nb,
		"skipped": Town.steward_skipped(dawn),
		"build_day": build_day,
		"tomorrow": t,
		"spends_tomorrow": not t["built"].is_empty() or not t["hired"].is_empty(),
		"paused": not town["auto_build"] and not town["auto_recruit"],
		"forecast": fc,
	}

## The building that the town screen marks as next: the pin over the
## painting, the Next tag and the first card on the Buildings page. With
## Auto-build off it is the plan's next building. With Auto-build on it is
## the building that Hester builds next (`Town.steward_next`): the first one
## that she builds in the forecast, else the one she saves for. It is never a
## building that she skips for its materials, so it is "" when every
## building left in the plan lacks a material. "" when the plan is complete.
static func marked_next(state: Dictionary) -> String:
	var plan_next := String(Town.next_building(state["town"]).get("key", ""))
	if not state["town"]["auto_build"] or plan_next == "":
		return plan_next
	var out := outlook(state)
	for e in out["forecast"]:
		if not e["built"].is_empty():
			return String(e["built"][0])
	return String(out["next"].get("key", ""))

## Gold that a purchase of `cost` takes from below the player's reserve.
## Zero means the reserve stays whole.
static func reserve_used(state: Dictionary, cost: int) -> int:
	var after := int(state["gold"]) - cost
	var reserve := int(state["town"]["reserve"])
	return clampi(reserve - after, 0, mini(cost, reserve))

## The reserve question's words for a market purchase of `n` of material
## `m`, with the exact amounts, in the words of the build and hire questions.
static func trade_question(state: Dictionary, m: String, n: int) -> String:
	var cost := n * int(Materials.MARKET[m])
	var gold := int(state["gold"])
	return "Buying %s costs %d gold. You have %d gold and keep %d in reserve. This uses %d gold of the reserve and leaves %d gold." % [
		Materials.amount_text(m, n), cost, gold, int(state["town"]["reserve"]), reserve_used(state, cost), gold - cost]

## What `Town.recruit_all()` would hire now, without hiring it.
## Returns {bought: {type: count}, cost: gold}.
static func hire_preview(state: Dictionary, respect_reserve: bool) -> Dictionary:
	var sim: Dictionary = state.duplicate(true)
	var bought := Town.recruit_all(sim, respect_reserve)
	return {"bought": bought, "cost": int(state["gold"]) - int(sim["gold"])}

## What swapping the pick at level index `index` would change, as short
## phrases such as "+1 Morale" or "Learn Tailwind". Uses the real retrain.
static func retrain_changes(state: Dictionary, index: int) -> Array:
	return Progression.swap_preview(state, index).get("changes", [])

## True when a family home is ready. The story writes `state["homes"]` with
## candle ids as keys. Any truthy value counts as ready.
static func home_ready(state: Dictionary, key: String) -> bool:
	var homes = state.get("homes", {})
	if typeof(homes) != TYPE_DICTIONARY or not homes.has(key):
		return false
	var v = homes[key]
	match typeof(v):
		TYPE_BOOL: return v
		TYPE_INT, TYPE_FLOAT: return v != 0
		TYPE_DICTIONARY, TYPE_ARRAY, TYPE_STRING: return not v.is_empty()
	return v != null

## The most of one kind the player can hire now with all their gold,
## reserve included, and the materials in stock.
static func hire_max(state: Dictionary, type_key: String) -> int:
	return Town.most_units(state, type_key, false)
