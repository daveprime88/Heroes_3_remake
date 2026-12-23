extends RefCounted
## What the Troops tab of the town shows for each kind of troop that Saltmere
## can raise: its dwelling, its state, the number its Hire button offers and
## one short line. Every number comes from `Town`, `Creatures` and the town
## forecasts, so the cards cannot drift from the rules.

const Picture := preload("res://ui/town_troops_picture.gd")
const Forecast := preload("res://ui/town_forecast.gd")

## One short line under each card's numbers. The unit look gives the rest.
const LINES := {
	"quay_guard": "Guard. Always strikes back.",
	"briar_scout": "Archer. Shoots from afar.",
	"hillrunner": "Fast rider. Hits shooters hard.",
	"bell_warden": "Bronze giant. Resists spells.",
}

## The kinds the town can raise, in the order of their dwellings in
## `Town.BUILDINGS`.
static func kinds() -> Array:
	var out := []
	for k in Town.BUILDINGS:
		var b: Dictionary = Town.BUILDINGS[k]
		if b.has("unit") and not b["unit"] in out:
			out.append(b["unit"])
	return out

## The building that houses a kind, or "" for a kind no building raises.
static func dwelling(t: String) -> String:
	for k in Town.BUILDINGS:
		if Town.BUILDINGS[k].get("unit", "") == t:
			return k
	return ""

## The recruits a kind gains each week: from the town when its dwelling
## stands, else what the dwelling would give once built.
static func growth(town: Dictionary, t: String) -> int:
	var dw := dwelling(t)
	if dw == "":
		return 0
	if town["built"].has(dw):
		return int(Town.weekly_growth(town).get(t, 0))
	return Town.recruits_when_built(town, dw)

static func line(t: String) -> String:
	return LINES.get(t, String(Creatures.t(t)["blurb"]))

## How many of a kind the player can hire with the gold above the reserve.
static func safe_count(state: Dictionary, t: String) -> int:
	var waiting := int(state["town"]["pool"].get(t, 0))
	var each := int(Creatures.t(t)["cost"])
	return waiting if each <= 0 else mini(waiting, Town.spendable(state) / each)

## The state of a kind's card:
## ready    some are waiting and the gold above the reserve buys at least one
## reserve  some are waiting, but even one takes gold from the reserve
## short    some are waiting, but the gold does not buy one
## none     its dwelling stands and nobody waits until the next week
## locked   its dwelling is not built
static func state(st: Dictionary, t: String) -> String:
	var town: Dictionary = st["town"]
	var waiting := int(town["pool"].get(t, 0))
	if waiting <= 0:
		return "none" if town["built"].has(dwelling(t)) else "locked"
	if safe_count(st, t) > 0:
		return "ready"
	if Forecast.hire_max(st, t) > 0:
		return "reserve"
	return "short"

## The number the card's Hire button offers, and so the number the picker
## starts at: all that the gold above the reserve buys, else all that the
## whole purse buys, else one.
static func hire_count(st: Dictionary, t: String) -> int:
	var n := safe_count(st, t)
	if n > 0:
		return n
	return maxi(1, Forecast.hire_max(st, t))

## A kind's picture in a state, at a size.
static func picture(t: String, look: String, w: float, h: float) -> Control:
	var p := Picture.new(t, look, w, h)
	p.name = "Troop_" + t
	return p
