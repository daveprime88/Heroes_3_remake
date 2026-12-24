class_name Materials
extends RefCounted
## The building materials of the adventure, and prices that mix gold and
## materials. Pure functions over the save dictionary.
##
## The save keeps the materials by key in state["stock"], and the gold in
## state["gold"] as before. A save without "stock", as from version 0.5.0, has
## the START stock until its first change writes the key. A price is a
## dictionary of amounts by key, where the key "gold" is gold, such as
## {"gold": 1400, "stone": 3, "bronze": 1}. A new material needs a row in
## TABLE, its START stock and its MARKET price. Every screen reads these.

## Each material: its name for one unit and for several, the object id of the
## site that produces it, and the site's name.
const TABLE := {
	"timber": {"one": "timber", "many": "timber", "site": "sawmill", "site_name": "Sawmill"},
	"stone": {"one": "stone", "many": "stone", "site": "quarry", "site_name": "Quarry"},
	"bronze": {"one": "bell bronze", "many": "bell bronze", "site": "foundry", "site_name": "Bell Foundry"},
}

## The stock of a new adventure, and of a save from before materials existed.
## It pays for four buildings on each plan, among them the Briar Range and
## the Hill Stables, so a player who claims no site can still raise
## Hillrunners.
const START := {"timber": 4, "stone": 4, "bronze": 1}

## What the Moonlit Market charges in gold for one unit, once it is open.
const MARKET := {"timber": 200, "stone": 200, "bronze": 350}

## The building that must stand before the market trades.
const MARKET_BUILDING := "market"

static func keys() -> Array:
	return TABLE.keys()

## The stock by material. A save without the key has the START stock. The
## result is the save's own dictionary when the save has one.
static func stock(state: Dictionary) -> Dictionary:
	var s = state.get("stock")
	if s is Dictionary:
		return s
	return START.duplicate()

## How many units of `key` the save holds.
static func have(state: Dictionary, key: String) -> int:
	return int(stock(state).get(key, 0))

## Adds `n` units of `key`, which may be negative. The first change to a save
## without a stock writes the START stock first, so an old save gets it once.
static func add(state: Dictionary, key: String, n: int) -> void:
	if not state.get("stock") is Dictionary:
		state["stock"] = START.duplicate()
	state["stock"][key] = maxi(0, int(state["stock"].get(key, 0)) + n)

## The name of `n` units, such as "1 bell bronze" or "2 timber".
static func amount_text(key: String, n: int) -> String:
	var row: Dictionary = TABLE[key]
	return "%d %s" % [n, row["one"] if n == 1 else row["many"]]

## A lack as the building cards word it, such as "1 more timber needed".
static func more_needed_text(key: String, n: int) -> String:
	var row: Dictionary = TABLE[key]
	return "%d more %s needed" % [n, row["one"] if n == 1 else row["many"]]

## A price as words, such as "1,400 gold, 3 stone and 1 bell bronze".
static func price_text(price: Dictionary) -> String:
	var parts: Array[String] = []
	if int(price.get("gold", 0)) > 0:
		parts.append("%s gold" % grouped(int(price["gold"])))
	for k in keys():
		if int(price.get(k, 0)) > 0:
			parts.append(amount_text(k, int(price[k])))
	if parts.is_empty():
		return "nothing"
	if parts.size() == 1:
		return parts[0]
	return ", ".join(parts.slice(0, -1)) + " and " + parts[-1]

## The materials in `text` as written by `price_text()` for materials alone,
## such as "1 stone and 1 bell bronze", by key. Returns {} when a part names
## no material.
static func parse_amounts(text: String) -> Dictionary:
	var out := {}
	for part in text.replace(" and ", ", ").split(", "):
		var got := false
		for k in keys():
			var n := int(part.get_slice(" ", 0))
			if n > 0 and amount_text(k, n) == part:
				out[k] = n
				got = true
		if not got:
			return {}
	return out

## `n` with commas between groups of three digits.
static func grouped(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

## The materials of a price, without its gold.
static func materials_of(price: Dictionary) -> Dictionary:
	var out := {}
	for k in keys():
		if int(price.get(k, 0)) > 0:
			out[k] = int(price[k])
	return out

## A price `count` times over.
static func times(price: Dictionary, count: int) -> Dictionary:
	var out := {}
	for k in price:
		out[k] = int(price[k]) * count
	return out

## The gold that a purchase may spend: all of it, or only the gold above the
## reserve when `respect_reserve` is true.
static func gold_budget(state: Dictionary, respect_reserve: bool) -> int:
	var gold := int(state["gold"])
	if respect_reserve:
		return maxi(0, gold - int(state["town"]["reserve"]))
	return gold

## What the save lacks to pay `price`, by key, or {} when it can pay. This is
## the one test of affordability: the cards, the Town button, the forecast,
## every purchase and the help after a defeat all ask it. With
## `respect_reserve`, gold below the reserve does not count. `keep` holds
## materials that this purchase must leave in stock.
static func shortfall(state: Dictionary, price: Dictionary, respect_reserve: bool, keep: Dictionary = {}) -> Dictionary:
	var out := {}
	var gold := int(price.get("gold", 0))
	var budget := gold_budget(state, respect_reserve)
	if gold > budget:
		out["gold"] = gold - budget
	var s := stock(state)
	for k in keys():
		var need := int(price.get(k, 0))
		if need <= 0:
			continue
		var free := int(s.get(k, 0)) - int(keep.get(k, 0))
		if need > free:
			out[k] = need - maxi(0, free)
	return out

static func can_pay(state: Dictionary, price: Dictionary, respect_reserve: bool, keep: Dictionary = {}) -> bool:
	return shortfall(state, price, respect_reserve, keep).is_empty()

## Takes `price` from the save. The caller checks `can_pay` first.
static func pay(state: Dictionary, price: Dictionary) -> void:
	state["gold"] = int(state["gold"]) - int(price.get("gold", 0))
	for k in keys():
		if int(price.get(k, 0)) > 0:
			add(state, k, -int(price[k]))

## How many purchases of `each` the save can pay for, up to `limit`.
static func how_many(state: Dictionary, each: Dictionary, respect_reserve: bool, limit: int, keep: Dictionary = {}) -> int:
	var n := maxi(0, limit)
	var gold := int(each.get("gold", 0))
	if gold > 0:
		n = mini(n, gold_budget(state, respect_reserve) / gold)
	var s := stock(state)
	for k in keys():
		var need := int(each.get(k, 0))
		if need > 0:
			n = mini(n, maxi(0, int(s.get(k, 0)) - int(keep.get(k, 0))) / need)
	return n

# --- Sites and finds --------------------------------------------------------

## The sites on the map, in map order.
static func sites() -> Array:
	var out := []
	for o in World.OBJECTS:
		if o["type"] == "site":
			out.append(o)
	return out

## True if the hero has claimed the site `id`.
static func claimed(state: Dictionary, id: String) -> bool:
	return state.get("done", {}).has(id)

## What the claimed sites send each morning, by material.
static func daily(state: Dictionary) -> Dictionary:
	var out := {}
	for o in sites():
		if claimed(state, o["id"]):
			out[o["resource"]] = int(out.get(o["resource"], 0)) + int(o["daily"])
	return out

## Adds each claimed site's daily materials and returns one news line per
## site, such as "The Sawmill sent 2 timber." `Town.process_days()` calls
## this once for each morning.
static func collect(state: Dictionary) -> Array:
	var news := []
	for o in sites():
		if not claimed(state, o["id"]):
			continue
		var key: String = o["resource"]
		add(state, key, int(o["daily"]))
		news.append("The %s sent %s." % [TABLE[key]["site_name"], amount_text(key, int(o["daily"]))])
	return news

## The material and the amount in a news line from `collect()`, as
## {"key": ..., "amount": n}, or {} for any other line.
static func parse_news(line: String) -> Dictionary:
	var m := RegEx.create_from_string("^The (.+) sent (\\d+) (.+)\\.$").search(line)
	if m == null:
		return {}
	for k in keys():
		var n := int(m.get_string(2))
		if TABLE[k]["site_name"] == m.get_string(1) and amount_text(k, n) == "%d %s" % [n, m.get_string(3)]:
			return {"key": k, "amount": n}
	return {}

## The site that the guard `g` protects, or {}.
static func guarded_site(g: Dictionary) -> Dictionary:
	if g.get("type", "") != "guard":
		return {}
	for o in World.OBJECTS:
		if o["type"] == "site" and o.get("guard", "") == g.get("id", ""):
			return o
	return {}

## The site that produces `key`, or {}.
static func site_of(key: String) -> Dictionary:
	return World.object_by_id(String(TABLE.get(key, {}).get("site", "")))

## The find's gift by key: a material, "gold" or "xp".
static func gift(o: Dictionary) -> Dictionary:
	return o.get("gives", {})

## True if the market trades now.
static func market_open(state: Dictionary) -> bool:
	return state["town"]["built"].has(MARKET_BUILDING)
