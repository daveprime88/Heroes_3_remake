class_name Town
extends RefCounted
## Saltmere's buildings and the steward. Pure functions over the save dictionary.
##
## Income arrives each morning: gold from the town and materials from the
## claimed sites. If asked, the steward then builds at most one building and
## hires troops. `last_day` records the day already processed, so loading a
## save and ending the same day again cannot pay, build or recruit twice. The
## steward never spends gold below the reserve the player set, and never
## trades. She skips a building whose materials are short and builds the next
## one in the plan. A new dwelling brings its first week of recruits at once,
## because the adventure often ends before the first new week.
##
## A building's price is its gold `cost` and its materials `needs`, by key in
## `Materials.TABLE`. `Materials.shortfall()` decides every purchase.

const BASE_INCOME := 500

const BUILDINGS := {
	"hall": {"name": "Town Hall", "cost": 1500, "needs": {"timber": 1, "stone": 2}, "req": [], "income": 250,
		"text": "+250 gold each day."},
	"inn": {"name": "Seaside Inn", "cost": 1000, "needs": {"timber": 1}, "req": [],
		"text": "+1 morale for the army. Travellers bring news."},
	"barracks": {"name": "Quay Barracks", "cost": 600, "req": [], "unit": "quay_guard", "growth": 8,
		"text": "+8 Quay Guards each week."},
	"briar": {"name": "Briar Range", "cost": 800, "needs": {"timber": 2}, "req": ["barracks"], "unit": "briar_scout", "growth": 6,
		"text": "+6 Briar Scouts each week."},
	"stables": {"name": "Hill Stables", "cost": 1400, "needs": {"timber": 1, "stone": 1}, "req": ["briar"], "unit": "hillrunner", "growth": 4,
		"text": "+4 Hillrunners each week."},
	"belltower": {"name": "Bell Tower", "cost": 1400, "needs": {"stone": 3, "bronze": 1}, "req": ["stables"], "unit": "bell_warden", "growth": 2,
		"text": "+2 Bell Wardens each week."},
	"granary": {"name": "Harbour Granary", "cost": 1500, "needs": {"timber": 1, "stone": 1}, "req": ["barracks"],
		"text": "+50% weekly troops of every kind."},
	"forge": {"name": "Anchor Forge", "cost": 1600, "needs": {"stone": 2, "bronze": 1}, "req": ["barracks"],
		"text": "+1 attack for the hero's army."},
	"study": {"name": "Lamp Study", "cost": 1000, "needs": {"stone": 1}, "req": [], "spells": ["mend", "ward"],
		"text": "Teaches Mend and Lantern Ward."},
	"library": {"name": "Star Library", "cost": 2400, "needs": {"timber": 1, "stone": 2}, "req": ["study"], "spells": ["haste", "starfall"],
		"text": "Teaches Tailwind and Starfall."},
	"lookout": {"name": "Gull Lookout", "cost": 900, "needs": {"timber": 2}, "req": [],
		"text": "The hero sees 2 tiles further through the fog."},
	"market": {"name": "Moonlit Market", "cost": 0, "req": [], "income": 300, "story": true,
		"text": "+300 gold each day. Reopens when the first lantern is lit."},
}

const PLANS := {
	"growth": {"name": "Growth", "order": ["hall", "briar", "stables", "granary", "inn", "lookout", "study", "forge", "belltower", "library"],
		"why": "Growth builds income first, so every later building comes sooner."},
	"defence": {"name": "Defence", "order": ["briar", "stables", "belltower", "forge", "granary", "hall", "inn", "study", "lookout", "library"],
		"why": "Defence builds troop dwellings first, so the army grows fastest."},
	"magic": {"name": "Magic", "order": ["study", "briar", "stables", "hall", "library", "inn", "granary", "forge", "lookout", "belltower"],
		"why": "Magic builds the Lamp Study first, so the hero learns spells sooner."},
}

## Once the Hill Stables stand, the Defence plan keeps this much stone and
## bell bronze: the stone for the Bell Tower, and the bronze for the Tower
## and its first Bell Warden. Hester's other buildings and troops leave it in
## stock. The player's own purchases may use it.
const DEFENCE_KEEPS := {"stone": 3, "bronze": 3}
const DEFENCE_TOWER := "belltower"
const DEFENCE_UNIT := "bell_warden"

const RESERVES := [0, 500, 1000, 2000]
const KEEP_OPTIONS := {"none": 0.0, "quarter": 0.25, "half": 0.5}

static func new_town() -> Dictionary:
	return {
		"built": {"barracks": true},
		"pool": {"quay_guard": 8},
		"garrison": {},
		"plan": "growth",
		"auto_build": false,
		"auto_recruit": false,
		"auto_send": false,
		"reserve": 500,
		"keep": "none",
		"spells": [],
		"last_day": 1,
		"news": [],
	}

static func income(town: Dictionary) -> int:
	var g := BASE_INCOME
	for k in town["built"]:
		g += int(BUILDINGS[k].get("income", 0))
	return g

static func can_build(town: Dictionary, key: String) -> bool:
	var b: Dictionary = BUILDINGS[key]
	if town["built"].has(key) or b.get("story", false):
		return false
	for r in b["req"]:
		if not town["built"].has(r):
			return false
	return true

## The next building in the plan's order that the town can build, with a
## reason, whatever it costs. Returns {} when every building in the plan is
## complete.
static func next_building(town: Dictionary) -> Dictionary:
	var plan: Dictionary = PLANS[town["plan"]]
	for k in plan["order"]:
		if can_build(town, k):
			return {"key": k, "cost": BUILDINGS[k]["cost"], "reason": plan["why"]}
	return {}

## The price of a building: its gold and its materials.
static func price(key: String) -> Dictionary:
	var b: Dictionary = BUILDINGS[key]
	var out := {"gold": int(b["cost"])}
	out.merge(b.get("needs", {}))
	return out

## The building the steward builds next: the first in the plan's order that
## the town can build and whose materials are in stock, after what the plan
## keeps. Gold may still be short. She then saves gold for it. Returns {} when
## no building in the plan has its materials.
static func steward_next(state: Dictionary) -> Dictionary:
	var town: Dictionary = state["town"]
	var plan: Dictionary = PLANS[town["plan"]]
	for k in plan["order"]:
		if can_build(town, k) and Materials.can_pay(state, Materials.materials_of(price(k)), false, kept_for(state, k)):
			return {"key": k, "cost": BUILDINGS[k]["cost"], "reason": plan["why"]}
	return {}

## The buildings that the steward passes over because a material is short,
## in plan order, before the one she builds next: [{"key", "missing"}], where
## "missing" holds the shortfall by material.
static func steward_skipped(state: Dictionary) -> Array:
	var town: Dictionary = state["town"]
	var nb := steward_next(state)
	var out := []
	for k in PLANS[town["plan"]]["order"]:
		if k == nb.get("key", ""):
			break
		if not can_build(town, k):
			continue
		var lack := Materials.shortfall(state, Materials.materials_of(price(k)), false, kept_for(state, k))
		if not lack.is_empty():
			out.append({"key": k, "missing": lack})
	return out

## What the steward waits for on a morning when Auto-build is on and she
## builds nothing: the first building that she passes over for its materials
## (`steward_skipped`) whose gold the money above the reserve covers. Returns
## {"key": building, "missing": {material: n}}, or {} when she waits for
## nothing or only for gold. When the stock holds some of a missing material
## that the plan keeps (`kept_for`), the result also has "kept": {material:
## n}, what of it the stock holds, and "aim", what she keeps it for, such as
## "a Bell Warden". "missing" then counts what must arrive before she builds:
## the building's need and the whole keep, less the stock.
## `process_days()` asks after its build step.
static func steward_waits(state: Dictionary) -> Dictionary:
	for e in steward_skipped(state):
		if int(BUILDINGS[e["key"]]["cost"]) <= spendable(state):
			var keep := kept_for(state, e["key"])
			var kept := {}
			for k in e["missing"]:
				var n := mini(int(keep.get(k, 0)), Materials.have(state, k))
				if n > 0:
					kept[k] = n
					e["missing"][k] = int(price(e["key"])[k]) + int(keep[k]) - Materials.have(state, k)
			if not kept.is_empty():
				e["kept"] = kept
				e["aim"] = keep_aim(state["town"])
			return e
	return {}

## What the Defence plan keeps its materials for: "the Bell Tower" until the
## Tower stands, then "a Bell Warden".
static func keep_aim(town: Dictionary) -> String:
	return "a Bell Warden" if town["built"].has(DEFENCE_TOWER) else "the Bell Tower"

## The news line of a morning on which the steward waits, from
## `steward_waits()`, such as "Hester waits for 2 timber for the Briar Range."
## When she keeps some of what is missing, the line says so first: "Hester
## keeps 2 bell bronze for a Bell Warden and waits for 1 bell bronze for the
## Anchor Forge." `parse_waits_news()` reads it back.
static func waits_news(wait: Dictionary) -> String:
	var keeps := ""
	if not wait.get("kept", {}).is_empty():
		keeps = "keeps %s for %s and " % [Materials.price_text(wait["kept"]), wait["aim"]]
	return "Hester %swaits for %s for the %s." % [keeps, Materials.price_text(wait["missing"]), BUILDINGS[wait["key"]]["name"]]

## A news line from `waits_news()` as {"key", "missing"} and, when the line
## says what Hester keeps, "kept" and "aim". {} for any other line.
static func parse_waits_news(line: String) -> Dictionary:
	var m := RegEx.create_from_string("^Hester (?:keeps (.+) for (the Bell Tower|a Bell Warden) and )?waits for (.+) for the (.+)\\.$").search(line)
	if m == null:
		return {}
	var missing := Materials.parse_amounts(m.get_string(3))
	var key := ""
	for b in BUILDINGS:
		if BUILDINGS[b]["name"] == m.get_string(4):
			key = b
	if missing.is_empty() or key == "":
		return {}
	var out := {"key": key, "missing": missing}
	if m.get_string(1) != "":
		var kept := Materials.parse_amounts(m.get_string(1))
		if kept.is_empty():
			return {}
		out["kept"] = kept
		out["aim"] = m.get_string(2)
	return out

## The materials that the steward leaves in stock when she buys `what`, a
## building key or a troop kind. Only the Defence plan keeps any, from the
## day the Hill Stables stand: DEFENCE_KEEPS until the Bell Tower stands, then
## a Bell Warden's price until the army or the garrison has a Bell Warden. The
## Bell Tower and the Bell Warden themselves may use it.
static func kept_for(state: Dictionary, what: String) -> Dictionary:
	var town: Dictionary = state["town"]
	if town["plan"] != "defence" or not town["built"].has("stables") or what == DEFENCE_TOWER or what == DEFENCE_UNIT:
		return {}
	if not town["built"].has(DEFENCE_TOWER):
		return DEFENCE_KEEPS
	if int(town["garrison"].get(DEFENCE_UNIT, 0)) > 0 or int(town.get("sent", {}).get(DEFENCE_UNIT, 0)) > 0:
		return {}
	for a in state.get("army", []):
		if a["type"] == DEFENCE_UNIT:
			return {}
	return Materials.materials_of(Creatures.price(DEFENCE_UNIT))

static func spendable(state: Dictionary) -> int:
	return maxi(0, int(state["gold"]) - int(state["town"]["reserve"]))

static func build(state: Dictionary, key: String, respect_reserve: bool) -> bool:
	var town: Dictionary = state["town"]
	if not can_build(town, key):
		return false
	var p := price(key)
	if not Materials.can_pay(state, p, respect_reserve):
		return false
	Materials.pay(state, p)
	var first := recruits_when_built(town, key)
	_complete(town, key)
	if first > 0:
		var unit: String = BUILDINGS[key]["unit"]
		town["pool"][unit] = int(town["pool"].get(unit, 0)) + first
	return true

## The recruits that wait to be hired as soon as `key` is built: one week of
## its growth, with the Harbour Granary's bonus if the town has the granary.
## Returns 0 for a building that is already built or houses no troops. The
## troop kind is BUILDINGS[key]["unit"].
static func recruits_when_built(town: Dictionary, key: String) -> int:
	var b: Dictionary = BUILDINGS[key]
	if not b.has("unit") or town["built"].has(key):
		return 0
	return _week_of(town, key)

static func _week_of(town: Dictionary, key: String) -> int:
	var mult := 1.5 if town["built"].has("granary") else 1.0
	return int(BUILDINGS[key]["growth"] * mult)

static func _complete(town: Dictionary, key: String) -> void:
	town["built"][key] = true
	for sp in BUILDINGS[key].get("spells", []):
		if not sp in town["spells"]:
			town["spells"].append(sp)

static func restore(town: Dictionary, key: String) -> void:
	_complete(town, key)

static func weekly_growth(town: Dictionary) -> Dictionary:
	var out := {}
	for k in town["built"]:
		var b: Dictionary = BUILDINGS[k]
		if b.has("unit"):
			out[b["unit"]] = _week_of(town, k)
	return out

## Reject a stale quantity in full. A confirmation covers only the count
## and price the player saw, even if the pool or treasury has changed since.
static func hire(state: Dictionary, type_key: String, count: int, respect_reserve: bool) -> bool:
	var town: Dictionary = state["town"]
	if count <= 0 or not Creatures.TYPES.has(type_key) or count > int(town["pool"].get(type_key, 0)):
		return false
	var each := Creatures.price(type_key)
	if int(each["gold"]) <= 0 or Materials.how_many(state, each, respect_reserve, count) < count:
		return false
	Materials.pay(state, Materials.times(each, count))
	town["pool"][type_key] = int(town["pool"][type_key]) - count
	town["garrison"][type_key] = int(town["garrison"].get(type_key, 0)) + count
	return true

## The most of one kind that waits in the pool and that the gold and the
## materials pay for. With `respect_reserve`, only gold above the reserve
## counts. `keep` holds materials that the purchase must leave in stock.
static func most_units(state: Dictionary, type_key: String, respect_reserve: bool, keep: Dictionary = {}) -> int:
	var waiting := int(state["town"]["pool"].get(type_key, 0))
	var each := Creatures.price(type_key)
	if int(each["gold"]) <= 0:
		return 0
	return Materials.how_many(state, each, respect_reserve, waiting, keep)

## Recruits from the pool into the garrison, strongest tier first, as many
## of each kind as the gold and the materials pay for. Spends only gold above
## the reserve when `respect_reserve` is true. With `steward`, it leaves what
## the plan keeps (`kept_for`).
static func recruit_all(state: Dictionary, respect_reserve: bool, steward := false) -> Dictionary:
	var town: Dictionary = state["town"]
	var bought := {}
	var types: Array = town["pool"].keys()
	types.sort_custom(func(a, b): return Creatures.t(a)["tier"] > Creatures.t(b)["tier"])
	for t in types:
		var n := most_units(state, t, respect_reserve, kept_for(state, t) if steward else {})
		if hire(state, t, n, respect_reserve):
			bought[t] = n
	return bought

## Buys one unit of a material at the Moonlit Market for gold. Only the
## player trades, and only once the market is open. The trade may use the
## reserve, as every purchase by the player may. Returns true if it bought.
static func trade(state: Dictionary, key: String) -> bool:
	if not Materials.market_open(state) or not Materials.MARKET.has(key):
		return false
	var p := {"gold": int(Materials.MARKET[key])}
	if not Materials.can_pay(state, p, false):
		return false
	Materials.pay(state, p)
	Materials.add(state, key, 1)
	return true

## Runs every day from last_day + 1 up to `day`. Returns a list of news lines.
static func process_days(state: Dictionary, day: int) -> Array:
	var town: Dictionary = state["town"]
	var news := []
	while int(town["last_day"]) < day:
		town["last_day"] = int(town["last_day"]) + 1
		var d: int = town["last_day"]
		var inc := income(town)
		state["gold"] = int(state["gold"]) + inc
		news.append("Day %d: +%d gold." % [d, inc])
		news.append_array(Materials.collect(state))
		if (d - 1) % 7 == 0:
			var g := weekly_growth(town)
			for t in g:
				town["pool"][t] = int(town["pool"].get(t, 0)) + g[t]
			news.append("A new week. Fresh recruits wait at the dwellings.")
		if town["auto_build"]:
			var nb := steward_next(state)
			var first := 0 if nb.is_empty() else recruits_when_built(town, nb["key"])
			if not nb.is_empty() and build(state, nb["key"], true):
				# The views keep only the first sentence of this line, so the
				# new recruits go in that sentence.
				var b: Dictionary = BUILDINGS[nb["key"]]
				var came := ", and %s arrived" % Creatures.group_text(b["unit"], first) if first > 0 else ""
				news.append("Hester built the %s%s. %s" % [b["name"], came, b["text"]])
			else:
				var wait := steward_waits(state)
				if not wait.is_empty():
					news.append(waits_news(wait))
		if town["auto_recruit"]:
			var bought := recruit_all(state, true, true)
			for t in bought:
				news.append("Hester hired %s for the garrison." % Creatures.group_text(t, bought[t]))
	town["news"] = (town["news"] + news).slice(-12)
	return news

## Troops that would leave the garrison when the hero calls for reinforcements.
## Count the troops sent since each stack was last empty. Applying the share
## to only the remaining defenders would send more on every tap or retry.
static func reinforcements(town: Dictionary) -> Dictionary:
	var share: float = KEEP_OPTIONS[town["keep"]]
	var out := {}
	for t in town["garrison"]:
		var have: int = town["garrison"][t]
		var sent := int(town.get("sent", {}).get(t, 0))
		var stay := ceili((have + sent) * share)
		if have - stay > 0:
			out[t] = have - stay
	return out

## Moves reinforcements into the hero's army. They join the first stack of
## the same kind, once, even when the army has two stacks of that kind. The
## army holds at most 7 stacks, so extra kinds stay in the garrison.
static func call_reinforcements(state: Dictionary) -> Dictionary:
	var town: Dictionary = state["town"]
	var moved := {}
	var r := reinforcements(town)
	for t in r:
		var joined := false
		for a in state["army"]:
			if a["type"] == t:
				a["count"] = int(a["count"]) + r[t]
				joined = true
				break
		if not joined:
			if state["army"].size() >= 7:
				continue
			state["army"].append({"type": t, "count": r[t]})
		town["garrison"][t] = int(town["garrison"][t]) - r[t]
		var sent: Dictionary = town.get("sent", {})
		if town["garrison"][t] == 0:
			sent.erase(t)
		else:
			sent[t] = int(sent.get(t, 0)) + int(r[t])
		town["sent"] = sent
		moved[t] = r[t]
	return moved

## Help the player can accept after a lost battle. The offer runs the same
## hire and transfer rules on a copy, so the price and the troop counts are
## what acceptance would do. Troops that already wait in the garrison come
## first and cost nothing. Only when none of them can join does the offer hire
## recruits, with gold above the reserve and only of kinds the army has room for.
## The kept share, the reserve and the 7-stack limit apply as usual, and the
## automation switches stay as the player set them.
## "materials" holds the materials that the hires use, by key.
## Returns {} when no troops would join the army.
static func help_offer(state: Dictionary) -> Dictionary:
	var trial := _trial(state)
	var hired := {}
	var joined := call_reinforcements(trial)
	if joined.is_empty():
		trial = _trial(state)
		hired = _hire_for_army(trial)
		if hired.is_empty():
			return {}
		joined = call_reinforcements(trial)
		if joined.is_empty():
			return {}
	var stay := {}
	for t in trial["town"]["garrison"]:
		if int(trial["town"]["garrison"][t]) > 0:
			stay[t] = int(trial["town"]["garrison"][t])
	var spend := {}
	for k in Materials.keys():
		var n := Materials.have(state, k) - Materials.have(trial, k)
		if n > 0:
			spend[k] = n
	return {"hire": hired, "cost": int(state["gold"]) - int(trial["gold"]), "join": joined,
		"stay": stay, "gold_after": int(trial["gold"]), "materials": spend}

## Carries out an offer from help_offer() and returns the troops that joined.
## Charges nothing and moves nothing unless the town would still give exactly
## this offer, so a second tap or an old panel cannot buy twice.
static func accept_help(state: Dictionary, offer: Dictionary) -> Dictionary:
	if offer.is_empty() or help_offer(state) != offer:
		return {}
	for t in offer["hire"]:
		if not hire(state, t, int(offer["hire"][t]), true):
			return {}
	return call_reinforcements(state)

static func _trial(state: Dictionary) -> Dictionary:
	return {"gold": int(state["gold"]), "town": state["town"].duplicate(true), "army": state["army"].duplicate(true),
		"stock": Materials.stock(state).duplicate()}

## Hires like recruit_all(), but skips kinds that could not join a full army
## and kinds of which the kept share would keep every recruit in town.
static func _hire_for_army(state: Dictionary) -> Dictionary:
	var town: Dictionary = state["town"]
	var kinds := []
	for a in state["army"]:
		kinds.append(a["type"])
	var bought := {}
	var types: Array = town["pool"].keys()
	types.sort_custom(func(a, b): return Creatures.t(a)["tier"] > Creatures.t(b)["tier"])
	for t in types:
		if not t in kinds:
			if kinds.size() >= 7:
				continue
		var n := most_units(state, t, true)
		var have := int(town["garrison"].get(t, 0)) + n
		if have - ceili((have + int(town.get("sent", {}).get(t, 0))) * KEEP_OPTIONS[town["keep"]]) <= 0:
			continue
		if hire(state, t, n, true):
			bought[t] = n
			if not t in kinds:
				kinds.append(t)
	return bought
