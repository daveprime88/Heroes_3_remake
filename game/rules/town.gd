class_name Town
extends RefCounted
## Saltmere's buildings and the steward. Pure functions over the save dictionary.
##
## Income arrives each morning. If asked, the steward then builds at most
## one building and hires troops. `last_day` records the day already processed, so loading a save
## and ending the same day again cannot pay, build or recruit twice. The steward
## never spends gold below the reserve the player set. A new dwelling brings its
## first week of recruits at once, because the adventure often ends before the
## first new week.

const BASE_INCOME := 500

const BUILDINGS := {
	"hall": {"name": "Town Hall", "cost": 1500, "req": [], "income": 250,
		"text": "+250 gold each day."},
	"inn": {"name": "Seaside Inn", "cost": 1000, "req": [],
		"text": "+1 morale for the army. Travellers bring news."},
	"barracks": {"name": "Quay Barracks", "cost": 600, "req": [], "unit": "quay_guard", "growth": 8,
		"text": "+8 Quay Guards each week."},
	"briar": {"name": "Briar Range", "cost": 800, "req": ["barracks"], "unit": "briar_scout", "growth": 6,
		"text": "+6 Briar Scouts each week."},
	"stables": {"name": "Hill Stables", "cost": 1400, "req": ["briar"], "unit": "hillrunner", "growth": 4,
		"text": "+4 Hillrunners each week."},
	"belltower": {"name": "Bell Tower", "cost": 2800, "req": ["stables", "hall"], "unit": "bell_warden", "growth": 2,
		"text": "+2 Bell Wardens each week."},
	"granary": {"name": "Harbour Granary", "cost": 1500, "req": ["barracks"],
		"text": "+50% weekly troops of every kind."},
	"forge": {"name": "Anchor Forge", "cost": 1600, "req": ["barracks"],
		"text": "+1 attack for the hero's army."},
	"study": {"name": "Lamp Study", "cost": 1000, "req": [], "spells": ["mend", "ward"],
		"text": "Teaches Mend and Lantern Ward."},
	"library": {"name": "Star Library", "cost": 2400, "req": ["study"], "spells": ["haste", "starfall"],
		"text": "Teaches Tailwind and Starfall."},
	"lookout": {"name": "Gull Lookout", "cost": 900, "req": [],
		"text": "The hero sees 2 tiles further through the fog."},
	"market": {"name": "Moonlit Market", "cost": 0, "req": [], "income": 300, "story": true,
		"text": "+300 gold each day. Reopens when the first lantern is lit."},
}

const PLANS := {
	"growth": {"name": "Growth", "order": ["hall", "granary", "inn", "briar", "stables", "lookout", "study", "forge", "belltower", "library"],
		"why": "Growth builds income first, so every later building comes sooner."},
	"defence": {"name": "Defence", "order": ["briar", "stables", "forge", "granary", "belltower", "hall", "inn", "study", "lookout", "library"],
		"why": "Defence builds troop dwellings first, so the army grows fastest."},
	"magic": {"name": "Magic", "order": ["study", "hall", "library", "inn", "briar", "granary", "stables", "forge", "lookout", "belltower"],
		"why": "Magic builds the Lamp Study first, so the hero learns spells sooner."},
}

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

## The building the steward wants next under the current plan, with a reason.
## Returns {} when every building in the plan is complete.
static func next_building(town: Dictionary) -> Dictionary:
	var plan: Dictionary = PLANS[town["plan"]]
	for k in plan["order"]:
		if can_build(town, k):
			return {"key": k, "cost": BUILDINGS[k]["cost"], "reason": plan["why"]}
	return {}

static func spendable(state: Dictionary) -> int:
	return maxi(0, int(state["gold"]) - int(state["town"]["reserve"]))

static func build(state: Dictionary, key: String, respect_reserve: bool) -> bool:
	var town: Dictionary = state["town"]
	if not can_build(town, key):
		return false
	var cost: int = BUILDINGS[key]["cost"]
	var budget: int = spendable(state) if respect_reserve else int(state["gold"])
	if cost > budget:
		return false
	state["gold"] = int(state["gold"]) - cost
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
	var budget: int = spendable(state) if respect_reserve else int(state["gold"])
	var price: int = Creatures.t(type_key)["cost"]
	if price <= 0 or count > budget / price:
		return false
	state["gold"] = int(state["gold"]) - count * price
	town["pool"][type_key] = int(town["pool"][type_key]) - count
	town["garrison"][type_key] = int(town["garrison"].get(type_key, 0)) + count
	return true

## Recruits from the pool into the garrison, strongest tier first.
## Spends only gold above the reserve when `respect_reserve` is true.
static func recruit_all(state: Dictionary, respect_reserve: bool) -> Dictionary:
	var town: Dictionary = state["town"]
	var bought := {}
	var types: Array = town["pool"].keys()
	types.sort_custom(func(a, b): return Creatures.t(a)["tier"] > Creatures.t(b)["tier"])
	for t in types:
		var cost: int = Creatures.t(t)["cost"]
		var budget: int = spendable(state) if respect_reserve else int(state["gold"])
		var n := mini(int(town["pool"][t]), budget / cost)
		if hire(state, t, n, respect_reserve):
			bought[t] = n
	return bought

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
		if (d - 1) % 7 == 0:
			var g := weekly_growth(town)
			for t in g:
				town["pool"][t] = int(town["pool"].get(t, 0)) + g[t]
			news.append("A new week. Fresh recruits wait at the dwellings.")
		if town["auto_build"]:
			var nb := next_building(town)
			var first := 0 if nb.is_empty() else recruits_when_built(town, nb["key"])
			if not nb.is_empty() and build(state, nb["key"], true):
				# The views keep only the first sentence of this line, so the
				# new recruits go in that sentence.
				var b: Dictionary = BUILDINGS[nb["key"]]
				var came := ", and %s arrived" % Creatures.group_text(b["unit"], first) if first > 0 else ""
				news.append("Hester built the %s%s. %s" % [b["name"], came, b["text"]])
		if town["auto_recruit"]:
			var bought := recruit_all(state, true)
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

## Moves reinforcements into the hero's army. Joins existing stacks of the same
## kind. The army holds at most 7 stacks, so extra kinds stay in the garrison.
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
	return {"hire": hired, "cost": int(state["gold"]) - int(trial["gold"]), "join": joined,
		"stay": stay, "gold_after": int(trial["gold"])}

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
	return {"gold": int(state["gold"]), "town": state["town"].duplicate(true), "army": state["army"].duplicate(true)}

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
		var n := mini(int(town["pool"][t]), spendable(state) / int(Creatures.t(t)["cost"]))
		var have := int(town["garrison"].get(t, 0)) + n
		if have - ceili((have + int(town.get("sent", {}).get(t, 0))) * KEEP_OPTIONS[town["keep"]]) <= 0:
			continue
		if hire(state, t, n, true):
			bought[t] = n
			if not t in kinds:
				kinds.append(t)
	return bought
