extends RefCounted
## Plans a walk that may take several days. Pure functions over a path's
## cumulative costs and the Game state, so the tests need no scene.
##
## A day ends when the next step costs more than the moves left. The hero then
## camps on the last tile reached, and the next day starts with full moves.
## Moves left at a camp are not carried over, which matches `Game.step_to()`.

## A new route may cost this many more moves than the planned route before the
## player must confirm it. A small change is the same road with a corner cut
## differently, so it does not need a question.
const DETOUR_SLACK := 2

## Splits a path into days.
## `costs` holds the cumulative cost of each step, as `Game.find_path()` gives.
## Returns:
##   day_of: the day of each step, 0 for today.
##   days: the number of camps before arrival. 0 means the hero arrives today.
##   camps: the index of the last step of each day before arrival. -1 means the
##          hero camps where it stands, because not even the first step fits.
##   today: the number of steps the hero walks today.
static func schedule(costs: Array, mp: int, max_mp: int) -> Dictionary:
	var day_of: Array = []
	var camps: Array = []
	var budget := mp
	var day_start := 0
	var prev := 0
	var day := 0
	for i in range(costs.size()):
		var c := int(costs[i])
		if c - day_start > budget:
			camps.append(i - 1)
			day += 1
			day_start = prev
			budget = max_mp
		day_of.append(day)
		prev = c
	var today := 0
	for d in day_of:
		if d == 0:
			today += 1
	return {"day_of": day_of, "days": day, "camps": camps, "today": today}

## When the hero arrives, with the calendar day when it is not today.
## The caller writes "Arrival " before it.
static func arrival_text(days: int, today_number: int) -> String:
	if days <= 0:
		return "today"
	if days == 1:
		return "tomorrow, day %d" % (today_number + 1)
	return "in %d days, on day %d" % [days, today_number + days]

## The tile a walk aims for: the object, or the last step when there is none.
static func goal_of(path: Array, target: Dictionary) -> Vector2i:
	if not target.is_empty():
		return target["pos"]
	if path.is_empty():
		return Vector2i(-1, -1)
	return path.back()

## True when the hero has reached the goal: it stands on the tile, or next to
## the object it was walking to.
static func arrived(hero: Vector2i, goal: Vector2i, target: Dictionary) -> bool:
	if hero == goal:
		return true
	if target.is_empty():
		return false
	return absi(goal.x - hero.x) <= 1 and absi(goal.y - hero.y) <= 1

## The part of a route after its first `walked` steps, with the costs counted
## from the tile where the hero stopped.
static func rest_of(route: Dictionary, walked: int) -> Dictionary:
	var costs: Array = route["costs"]
	var base := int(costs[walked - 1]) if walked > 0 else 0
	var out: Array = []
	for i in range(walked, costs.size()):
		out.append(int(costs[i]) - base)
	return {"path": route["path"].slice(walked), "costs": out}

## Cumulative move costs along `path`, starting from `from`.
static func costs_along(game: Node, from: Vector2i, path: Array) -> Array:
	var out: Array = []
	var sum := 0
	var prev := from
	for p in path:
		sum += int(game.step_cost(prev, p))
		out.append(sum)
		prev = p
	return out

## True when the route still starts beside the hero and every step is open.
## This is much cheaper than a new search, which matters on a phone.
static func route_open(game: Node, from: Vector2i, path: Array) -> bool:
	var prev := from
	for p in path:
		if absi(p.x - prev.x) > 1 or absi(p.y - prev.y) > 1 or not game.passable(p):
			return false
		prev = p
	return true

static func total(found: Dictionary) -> int:
	var costs: Array = found.get("costs", [])
	return int(costs.back()) if not costs.is_empty() else 0

## Ids of the seen guards whose zone a walk along `path` would enter, other
## than those in `expected`.
static func new_guards(game: Node, from: Vector2i, path: Array, expected: Array) -> Array:
	return game.guards_on_path(from, path, true).filter(func(id): return not id in expected)

## Plans again from `from` when the next step of `rest` is closed or enters
## the zone of a guard that the player had not seen when the walk began.
## Returns {"verdict": ..., "route": {path, costs}}. The verdict is one of:
##   go:     walk on along the new route. It is as short as `rest`, or the
##           best way still meets the new guard. Then entering its zone asks
##           the guard question, and the guard joins `expected`.
##   detour: the way round the guard or the obstacle is longer than `rest`
##           by more than DETOUR_SLACK, so the player confirms it.
##   closed: no way leads to `goal`.
static func replan(game: Node, from: Vector2i, goal: Vector2i, rest: Dictionary, expected: Array) -> Dictionary:
	var found: Dictionary = game.find_path(from, goal, true)
	if found["path"].is_empty():
		return {"verdict": "closed", "route": {"path": [], "costs": []}}
	var route := {"path": found["path"], "costs": found["costs"]}
	var fresh := new_guards(game, from, found["path"], expected)
	if not fresh.is_empty():
		expected.append_array(fresh)
		return {"verdict": "go", "route": route}
	if total(found) > total(rest) + DETOUR_SLACK:
		return {"verdict": "detour", "route": route}
	return {"verdict": "go", "route": route}

## Decides what happens to a stored journey when the player asks to walk on.
## `route` is the rest of the planned way and `expected` its cost when the
## journey last stopped. An open route is kept as it is. Only a closed one
## leads to a new search.
## Returns {"verdict": ..., "found": the new route}. The verdict is one of:
##   arrived: the hero already stands at the goal.
##   gone:    the object the journey aimed for has gone.
##   blocked: no route leads there any more.
##   detour:  the only route is longer than planned, so the player confirms it.
##   go:      the planned route, or one as short, is open.
static func reassess(game: Node, journey: Dictionary) -> Dictionary:
	var goal: Vector2i = journey["goal"]
	var target: Dictionary = {}
	var tid: String = journey.get("target_id", "")
	if tid != "":
		var o: Dictionary = World.object_by_id(tid)
		if o.is_empty() or not game.object_visible(o):
			return {"verdict": "gone", "found": {}}
		target = o
	var hero: Vector2i = game.hero_pos()
	if arrived(hero, goal, target):
		return {"verdict": "arrived", "found": {}}
	var route: Dictionary = journey.get("route", {})
	var path: Array = route.get("path", [])
	if not path.is_empty() and route_open(game, hero, path):
		return {"verdict": "go", "found": {"path": path, "costs": costs_along(game, hero, path)}}
	var found: Dictionary = game.find_path(hero, goal, true)
	if found["path"].is_empty():
		return {"verdict": "blocked", "found": found}
	if total(found) > int(journey.get("expected", 1 << 30)) + DETOUR_SLACK:
		return {"verdict": "detour", "found": found}
	return {"verdict": "go", "found": found}

## The separator between the items of `news_summary()`.
const NEWS_GAP := "  ·  "
## The last item of a news line that `fit_news()` shortened.
const NEWS_MORE := "and more"

## A short summary of the news from `Game.end_day()`, for the hint bar, as
## items joined by NEWS_GAP. Income lines are added up, so a long rest reads
## as one figure. What Hester did comes before what the sites sent, and each
## material is one short item, such as "+2 timber".
static func news_summary(news: Array, day: int) -> String:
	var gold := 0
	var hester: Array = []
	var other: Array = []
	var stock := {}
	var rx := RegEx.create_from_string("^Day \\d+: \\+(\\d+) gold\\.$")
	var mine := RegEx.create_from_string("^The salt mine sent (\\d+) gold\\.$")
	var hired := RegEx.create_from_string("^Hester hired (.+) for the garrison\\.$")
	var troops: Array = []
	for n in news:
		var line := String(n)
		var m := rx.search(line)
		if m:
			gold += int(m.get_string(1))
			continue
		m = mine.search(line)
		if m:
			gold += int(m.get_string(1))
			continue
		var sent := Materials.parse_news(line)
		if not sent.is_empty():
			stock[sent["key"]] = int(stock.get(sent["key"], 0)) + int(sent["amount"])
			continue
		# "Hester built the Town Hall. +250 gold each day." keeps its first sentence.
		if line.begins_with("Hester built"):
			line = line.split(". ")[0] + "."
		# Every troop that Hester hired goes into one sentence, so a busy
		# night still fits the hint line.
		m = hired.search(line)
		if m:
			troops.append(m.get_string(1))
			continue
		if line.begins_with("Hester "):
			hester.append(line)
		else:
			other.append(line)
	if not troops.is_empty():
		hester.append("Hester hired %s." % ", ".join(troops))
	var parts: Array = ["Day %d" % day]
	if gold > 0:
		parts.append("+%d gold" % gold)
	parts.append_array(hester)
	for k in Materials.keys():
		if int(stock.get(k, 0)) > 0:
			parts.append("+" + Materials.amount_text(k, int(stock[k])))
	parts.append_array(other)
	return NEWS_GAP.join(parts)

## `summary`, a line from `news_summary()`, cut to the items that `fits`
## accepts. A cut line ends with NEWS_MORE, so it never ends inside an item.
## The first item, the day, always stays.
static func fit_news(summary: String, fits: Callable) -> String:
	if fits.call(summary):
		return summary
	var items := summary.split(NEWS_GAP)
	for n in range(items.size() - 1, 0, -1):
		var line := NEWS_GAP.join(items.slice(0, n)) + NEWS_GAP + NEWS_MORE
		if fits.call(line):
			return line
	return items[0] + NEWS_GAP + NEWS_MORE

## The troops that would join the army now, without changing the state.
## The garrison setting decides how many stay, and the army holds at most
## seven stacks, as in `Town.call_reinforcements()`.
static func callable_troops(state: Dictionary) -> Dictionary:
	var copy := {"army": state["army"].duplicate(true), "town": state["town"].duplicate(true)}
	return Town.call_reinforcements(copy)

static func troops_text(troops: Dictionary) -> String:
	var parts: Array = []
	for t in troops:
		var n := int(troops[t])
		var name: String = Creatures.t(t)["name"]
		parts.append("%d %s" % [n, name if n == 1 else name + "s"])
	return ", ".join(parts)

## Calls the spare garrison troops into the army. Returns what the player
## needs to know: who joined, who stays and why.
static func call_troops(game: Node, place: String) -> Dictionary:
	var state: Dictionary = game.state
	var moved: Dictionary = Town.call_reinforcements(state)
	var res := call_report(state, place, moved)
	if not moved.is_empty():
		game.save()
		game.changed.emit()
	return res

## What a call that moved `moved` into the army means for the player, after
## the call: who joined, who stays and why. Returns {moved, stay, text}.
static func call_report(state: Dictionary, place: String, moved: Dictionary) -> Dictionary:
	var stay: Dictionary = {}
	for t in state["town"]["garrison"]:
		if int(state["town"]["garrison"][t]) > 0:
			stay[t] = int(state["town"]["garrison"][t])
	var lines: Array = []
	if moved.is_empty():
		var why := "Hester will hire more when she can." if state["town"]["auto_recruit"] else "Open Town and choose Troops to hire more."
		lines.append("No spare troops at %s. %s" % [place, why])
	else:
		lines.append("Joined the army at %s: %s." % [place, troops_text(moved)])
	if not stay.is_empty():
		var keep: String = state["town"]["keep"]
		var why := "your garrison setting" if keep != "none" else "the army has no room for more kinds"
		var full: Array = []
		for t in stay:
			var has := false
			for a in state["army"]:
				if a["type"] == t:
					has = true
			if not has and state["army"].size() >= 7:
				full.append(t)
		if not full.is_empty():
			why = "the army already has seven kinds of troops"
		lines.append("Waiting in Saltmere: %s (%s)." % [troops_text(stay), why])
	return {"moved": moved, "stay": stay, "text": " ".join(lines)}
