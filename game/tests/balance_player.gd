extends RefCounted
## A scripted player with a configurable play style, for balance playtests.
##
## It drives the Game autoload the way the views do: walk, interact, choose
## story options, fight and retry after a defeat. A profile dictionary decides
## each choice a real player makes, so the same seeds can be replayed with a
## beginner's habits and with a careful player's habits. Every battle is
## recorded with its cause, so a report can say where and why a player loses.
##
## The player never waits for days to pass on purpose. A day passes only when
## the hero runs out of movement points.

const Tactics := preload("res://tests/balance_tactics.gd")

## Profile keys and their values:
##   chest:      "xp", "gold" or "skip". What the hero does with the crossroads chest.
##   reinforce:  "never"          never visits a signal post or the town for troops.
##               "after_defeat"   follows the defeat hint: fetches troops after a loss.
##               "before_lantern" fetches troops before each lantern fight (the old bot).
##               "always"         fetches troops before every fight it can see coming.
##   pickups:    "none", "near" or "all". "near" takes the closest optional object
##               that costs at most 40 movement points (about one day) from where
##               the hero stands, again and again, so it can chain across the map.
##               "all" takes every optional object it can reach.
##   level:      "first", "second" or "random". Which of the two level offers to take.
##   plan:       Town plan key: "growth", "defence" or "magic".
##   town:       "assisted" opts in to all three tasks for comparison with
##               previous balance runs. "manual" orders troops before a
##               trip to a signal post. "idle" never spends gold on town.
##               "help" accepts only the offer on the defeat screen.
##   build:      "none", or "plan" for a "manual" player who builds the plan's
##               next building by hand, above the reserve, before each order
##               of troops. The steward stays off.
##   combat:     "auto" for quick combat, or "careful" for the hand-played tactics in
##               balance_tactics.gd.
##   max_attempts: losses in a row at one fight before the player gives up.
##   sites:      ids of the sites to claim, or ["all"]. The player walks to a
##               site once its region is open and fights its camp. After
##               SITE_TRIES losses at one camp she leaves that site alone.
##   site_reach: 0, or the most moves that a wanted site may cost from where
##               the hero stands. With a reach, the player claims a site only
##               when she passes near it: she checks after each step and
##               turns aside to a wanted site within the reach.
##   finds:      "none", "near" or "all": take each loose find within
##               FIND_REACH[finds] moves of the hero, again and again. "all"
##               walks to every find that no guard blocks.
##   market:     "never", or "missing" to buy the materials that the next
##               building by hand lacks, once the market is open and the
##               gold above the reserve covers the materials and the building.
##   aim:        "", or "warden": a "manual" player who builds the Briar Range,
##               the Hill Stables and the Bell Tower first, keeps bell bronze
##               for a Bell Warden as the Defence plan does, and fetches the
##               first Bell Warden at once.
var profile := {
	"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first",
	"plan": "growth", "combat": "auto", "max_attempts": 8, "town": "assisted",
	"build": "none", "sites": [], "finds": "none", "market": "never", "aim": "",
	"site_reach": 0,
}

## Losses at one camp after which a player leaves its site alone.
const SITE_TRIES := 2
## The moves a find may cost from where the hero stands. Grass costs 3 a tile
## and road 2, so "near" is about four tiles off the way.
const FIND_REACH := {"near": 12, "all": 99}
## The buildings that a player who aims for a Bell Warden builds first.
const WARDEN_ROUTE := ["briar", "stables", "belltower"]

var game: Node
var companion := "bram"
var rng := RandomNumberGenerator.new()

## Results of the run.
var battles: Array = []       # One dictionary per battle attempt. See _record().
var log_lines: Array = []
var stuck_reason := ""        # Empty when the run reached the ending.
var steps := 0                # Map tiles walked.
var reinforce_calls := 0
var troops_called := 0
var passing_calls := 0         # Stations passed with Auto-send that sent troops.
var troops_passing := 0        # Troops that joined that way, also in troops_called.
var picked: Array = []        # Level-up choices, in order.
var pickups_taken: Array = []
var lost_to := {}             # Fight id -> losses in a row.
var gave_up := ""             # Fight id at which the player gave up, if any.
var fetched_since_loss := true # "after_defeat" fetches troops once after each loss.
var claims: Array = []         # {"site", "day"} for each site claimed.
var abandoned: Array = []      # Sites left alone after SITE_TRIES losses at the camp.
var trades: Array = []         # {"key", "day"} for each market trade.
var level_days: Array = []     # The day of each level-up, in order.
var first_join := {}           # Troop kind -> first day that town troops of it joined the army.
var start_kinds: Array = []    # Kinds in the army when the adventure starts.
var steward_stuck_days := 0    # Mornings when Auto-build was on and no plan building had its materials.
var steward_skip_days := 0     # Mornings when the steward skipped a building for its materials.
var bought_by_hand: Array = [] # Buildings the player built herself.
var built_days := {}           # Building -> the day it was built, by Hester or by hand.
var waits: Array = []          # {"day", "line"} for each morning Hester waited for a material.
var town_joined := {}          # Troop kind -> troops of that kind that joined the army from the town.

func _init(g: Node, companion_choice: String, p: Dictionary) -> void:
	game = g
	companion = companion_choice
	for k in p:
		profile[k] = p[k]

func say(line: String) -> void:
	log_lines.append("D%d %s" % [int(game.state["day"]), line])

## Plays from the current state to the ending. Returns true on the ending.
func play() -> bool:
	rng.seed = int(game.state["seed"]) * 7919 + 17
	for a in game.state["army"]:
		start_kinds.append(a["type"])
	game.state["town"]["plan"] = profile["plan"]
	if profile["town"] == "assisted":
		for task in ["auto_build", "auto_recruit", "auto_send"]:
			game.state["town"][task] = true
	var guard := 0
	while game.state["ending"] == "" and guard < 300:
		guard += 1
		if int(game.state["day"]) > 60:
			stuck_reason = "more than 60 days"
			return false
		if gave_up != "":
			stuck_reason = "gave up after %d losses at %s" % [profile["max_attempts"], gave_up]
			return false
		_level_up()
		var target := _next_target()
		if target.x < 0:
			stuck_reason = "no target: " + String(game.objective()["text"])
			return false
		if not _travel_and_interact(target):
			if stuck_reason == "":
				stuck_reason = "could not reach %s" % target
			return false
	if game.state["ending"] == "":
		stuck_reason = "loop limit"
		return false
	return true

# --- Choices ---------------------------------------------------------------

func _level_up() -> void:
	while Progression.pending_levels(game.state) > 0:
		var lvl: int = game.state["hero"]["picks"].size() + 2
		var o := Progression.offers(game.state, lvl)
		var pick: String = o[0]
		match profile["level"]:
			"second":
				pick = o[1]
			"random":
				pick = o[rng.randi_range(0, 1)]
		Progression.choose(game.state, pick)
		picked.append(pick)
		level_days.append(int(game.state["day"]))
		say("level %d: %s (offered %s)" % [lvl, pick, str(o)])

## Optional objects, in the order a player meets them on the map. A pickup is
## taken only once its region is open, which `find_path` decides. The loose
## finds count as pickups too.
const OPTIONAL := ["gold_west", "gold_north", "scholar_road", "chest_crossroads", "gold_market",
	"gold_mill", "mine_salt", "shrine_star", "relic_cloak", "candle_pell", "candle_morrow",
	"candle_quill", "scholar_harbour", "relic_lamp", "gold_harbour",
	"timber_road", "page_glade", "timber_glade", "stone_cross", "bronze_bridge", "stone_market",
	"bronze_market", "page_mill", "page_harbour"]

## The loose finds on the map.
static func finds() -> Array:
	var out := []
	for o in World.OBJECTS:
		if o["type"] == "find":
			out.append(o["id"])
	return out

func _next_target() -> Vector2i:
	var obj: Dictionary = game.objective()
	var text: String = obj["text"]
	if text.begins_with("Meet the two"):
		return World.object_by_id(companion)["pos"]
	if profile["chest"] != "skip" and not game.state["done"].has("chest_crossroads") and game.flag("moth"):
		return World.object_by_id("chest_crossroads")["pos"]
	var p := _pickup_target()
	if p.x >= 0:
		return p
	p = _find_target()
	if p.x >= 0:
		return p
	p = _site_target()
	if p.x >= 0:
		return p
	if _wants_reinforcements(text):
		var wp := _nearest_post()
		if wp.x >= 0:
			return wp
	return obj["pos"]

func _pickup_target() -> Vector2i:
	if profile["pickups"] == "none":
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_cost := 99999
	for id in OPTIONAL:
		var o := World.object_by_id(id)
		if id == "chest_crossroads" or not game.object_visible(o) or game.state["done"].has(id):
			continue
		var p: Dictionary = game.find_path(game.hero_pos(), o["pos"])
		if p["path"].is_empty() and not _adjacent(game.hero_pos(), o["pos"]):
			continue
		var cost: int = p["costs"].back() if not p["costs"].is_empty() else 0
		# find_path adds 100 for a path through a guard, so "near" never fights
		# for a pickup. "all" does.
		if profile["pickups"] == "near" and cost > 40:
			continue
		if cost < best_cost:
			best_cost = cost
			best = o["pos"]
	return best

## The nearest loose find within FIND_REACH moves, for a player who takes finds.
func _find_target() -> Vector2i:
	if profile["finds"] == "none":
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_cost := int(FIND_REACH[profile["finds"]]) + 1
	for id in finds():
		var o := World.object_by_id(id)
		if not game.object_visible(o) or not game.is_explored(o["pos"]):
			continue
		var cost := _walk_cost(o["pos"])
		if cost >= 0 and cost < best_cost:
			best_cost = cost
			best = o["pos"]
	return best

## The nearest wanted site whose region is open and whose camp still has a
## chance, or (-1, -1).
func _site_target() -> Vector2i:
	var wanted: Array = profile["sites"]
	if wanted.is_empty():
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_cost := 99999
	for o in Materials.sites():
		if not ("all" in wanted or o["id"] in wanted) or Materials.claimed(game.state, o["id"]) or o["id"] in abandoned:
			continue
		var cost := _walk_cost(o["pos"])
		if int(profile["site_reach"]) > 0 and cost > int(profile["site_reach"]):
			continue
		if cost >= 0 and cost < best_cost:
			best_cost = cost
			best = o["pos"]
	return best

## True when a player who claims sites she passes near has a wanted site
## within reach that is not `target`, so she turns aside to it.
func _site_aside(target: Vector2i) -> bool:
	if int(profile["site_reach"]) <= 0:
		return false
	var p := _site_target()
	return p.x >= 0 and p != target

## The moves from the hero to `pos`, or -1 if no way leads there.
func _walk_cost(pos: Vector2i) -> int:
	if _adjacent(game.hero_pos(), pos):
		return 0
	var p: Dictionary = game.find_path(game.hero_pos(), pos)
	if p["path"].is_empty():
		return -1
	return int(p["costs"].back())

## The building that a player who builds by hand wants next: the Warden
## route first for a player who aims for a Bell Warden, nothing more until her
## first Warden is hired, then the plan's next
## building whose materials are in stock, or with "market": "missing" the
## plan's next building whatever its materials.
func _hand_building() -> String:
	var town: Dictionary = game.state["town"]
	if profile["aim"] == "warden":
		for k in WARDEN_ROUTE:
			if Town.can_build(town, k):
				return k
		# The gold and bronze wait for the first Bell Warden.
		if not Town.kept_for(game.state, "").is_empty():
			return ""
	if profile["market"] == "missing":
		var nb := Town.next_building(town)
		return String(nb.get("key", ""))
	return String(Town.steward_next(game.state).get("key", ""))

## Buys at the market what `key` lacks, when the gold above the reserve pays
## for the materials and the building.
func _buy_missing(key: String) -> void:
	if profile["market"] != "missing" or not Materials.market_open(game.state):
		return
	var lack := Materials.materials_of(Materials.shortfall(game.state, Town.price(key), false))
	if lack.is_empty():
		return
	var cost := 0
	for k in lack:
		cost += int(Materials.MARKET[k]) * int(lack[k])
	if cost + int(Town.price(key)["gold"]) > Town.spendable(game.state):
		return
	for k in lack:
		for i in int(lack[k]):
			if Town.trade(game.state, k):
				trades.append({"key": k, "day": int(game.state["day"])})
	say("bought %s at the market" % str(lack))

func _wants_reinforcements(objective_text: String) -> bool:
	if not game.flag("moth"):
		return false
	if profile["town"] == "manual" and profile["reinforce"] != "never":
		# Town is accessible anywhere. The player must still travel to
		# Saltmere or a signal post to collect the new recruits.
		if profile["reinforce"] != "after_defeat" or not fetched_since_loss:
			if profile["build"] == "plan" or profile["aim"] == "warden":
				var key := _hand_building()
				if key != "":
					_buy_missing(key)
					if Town.build(game.state, key, true):
						bought_by_hand.append(key)
						built_days[key] = int(game.state["day"])
						say("built %s" % key)
			Town.recruit_all(game.state, true, profile["aim"] == "warden")
	var waiting := _troops_waiting()
	# A Bell Warden that waits in town is worth a trip at once.
	if profile["aim"] == "warden" and int(Town.reinforcements(game.state["town"]).get("bell_warden", 0)) > 0:
		return true
	match profile["reinforce"]:
		"before_lantern":
			var lantern_next: bool = objective_text.contains("lantern") or objective_text.contains("Defend")
			return lantern_next and waiting >= 6
		"always":
			return waiting >= 6
		"after_defeat":
			return waiting >= 1 and not fetched_since_loss
	return false

func _troops_waiting() -> int:
	var r := Town.reinforcements(game.state["town"])
	var n := 0
	for t in r:
		n += int(r[t])
	return n

## The nearest signal post or the town, by walking cost.
func _nearest_post() -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_len := 99999
	for o in game.visible_objects():
		if o["type"] == "waypoint" or o["type"] == "town":
			if game.hero_pos() == o["pos"] or _adjacent(game.hero_pos(), o["pos"]):
				return o["pos"]
			var p: Dictionary = game.find_path(game.hero_pos(), o["pos"])
			if p["path"].is_empty():
				continue
			var l: int = p["costs"].back()
			if l < best_len:
				best_len = l
				best = o["pos"]
	return best

func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1 and a != b

# --- Walking ---------------------------------------------------------------

func _travel_and_interact(target: Vector2i) -> bool:
	var tries := 0
	while tries < 60:
		tries += 1
		var at_goal: bool = game.hero_pos() == target or (_adjacent(game.hero_pos(), target) and not game.object_at(target).is_empty())
		if at_goal:
			return _interact(target)
		var p: Dictionary = game.find_path(game.hero_pos(), target)
		if p["path"].is_empty():
			stuck_reason = "no path from %s to %s" % [game.hero_pos(), target]
			return false
		var prev: Vector2i = game.hero_pos()
		# A walk that starts beside a station takes the troops there first.
		_collect_in_passing()
		for step in p["path"]:
			# A path through a guard's own tile: the player taps the guard to attack.
			var there: Dictionary = game.object_at(step)
			if not there.is_empty() and there["type"] == "guard":
				_fight(there["id"])
				return true
			var cost: int = game.step_cost(prev, step)
			var r: String = game.step_to(step, cost)
			if r == "tired":
				_end_day()
				# The map sends the troops at a station beside the camp at dawn.
				_collect_in_passing()
				break
			if r == "blocked":
				stuck_reason = "blocked at %s" % step
				return false
			steps += 1
			prev = step
			if r == "moved":
				_collect_in_passing()
				if _site_aside(target):
					return true
			if r == "guard":
				var g: Dictionary = game.guard_near(step)
				_fight(g["id"])
				# Win or lose, choose the next target again from the new state.
				return true
	stuck_reason = "could not reach %s in 60 legs" % target
	return false

## Ends the day and records what the steward could not build and which
## troops have joined the army.
func _end_day() -> void:
	var town: Dictionary = game.state["town"]
	if town["auto_build"] and not Town.next_building(town).is_empty():
		if Town.steward_next(game.state).is_empty():
			steward_stuck_days += 1
		elif not Town.steward_skipped(game.state).is_empty():
			steward_skip_days += 1
	var before: Dictionary = town["built"].duplicate()
	var news: Array = game.end_day()
	for k in town["built"]:
		if not before.has(k):
			built_days[k] = int(game.state["day"])
	for line in news:
		if String(line).begins_with("Hester"):
			say(String(line))
		if not Town.parse_waits_news(String(line)).is_empty():
			waits.append({"day": int(game.state["day"]), "line": String(line)})
	_note_army()

## Records the first day on which troops of each kind joined the army from
## the town: the kinds in `moved`, and any kind in the army that the hero did
## not start with. The start army holds Hillrunners, so a Hillrunner counts
## only when town troops of that kind join.
func _note_army(moved: Dictionary = {}) -> void:
	for t in moved:
		town_joined[t] = int(town_joined.get(t, 0)) + int(moved[t])
		if int(moved[t]) > 0 and not first_join.has(t):
			first_join[t] = int(game.state["day"])
	for a in game.state["army"]:
		if not first_join.has(a["type"]) and not a["type"] in start_kinds:
			first_join[a["type"]] = int(game.state["day"])

## The walk on the screen collects the spare troops at each station it passes
## while Auto-send is on, so this walk does the same.
func _collect_in_passing() -> void:
	var moved: Dictionary = game.send_in_passing()
	if moved.is_empty():
		return
	passing_calls += 1
	fetched_since_loss = true
	_note_army(moved)
	for t in moved:
		troops_called += int(moved[t])
		troops_passing += int(moved[t])
	say("troops joined in passing %s" % str(moved))

func _interact(target: Vector2i) -> bool:
	var o: Dictionary = game.object_at(target)
	if o.is_empty():
		return true
	var r: String = game.interact(o)
	if r.begins_with("@battle:"):
		_fight(r.substr(8))
		return true
	if r.begins_with("@candle:"):
		game.glimmer_candle(r.substr(8))
		if o["id"] != "candle_steps":
			pickups_taken.append(o["id"])
	elif r.begins_with("@scholar:"):
		game.learn_skill(o["id"], o["skills"][0])
		pickups_taken.append(o["id"])
	elif r == "@reinforce" or r == "@town":
		var moved := Town.call_reinforcements(game.state)
		var n := 0
		for t in moved:
			n += int(moved[t])
		reinforce_calls += 1
		fetched_since_loss = true
		troops_called += n
		_note_army(moved)
		say("reinforcements %s" % str(moved))
		# The old bot refilled mana in town. The town screen does the same.
		if r == "@town":
			game.state["hero"]["mana"] = game.stats()["max_mana"]
	elif r == "chest":
		game.apply_effect("chest_xp" if profile["chest"] == "xp" else "chest_gold")
		pickups_taken.append("chest_" + String(profile["chest"]))
	elif r == companion:
		game.apply_effect("recruit_" + companion)
	elif o["type"] in ["gold", "artifact", "shrine", "mine", "find"]:
		pickups_taken.append(o["id"])
	return true

# --- Battles ---------------------------------------------------------------

func _army_hp(army: Array) -> int:
	var hp := 0
	for a in army:
		hp += int(a["count"]) * int(Creatures.t(a["type"])["hp"])
	return hp

func _fight(object_id: String) -> bool:
	var army_before: Array = game.state["army"].duplicate(true)
	var level: int = game.level()
	var mana: int = int(game.state["hero"]["mana"])
	var b: Battle = game.begin_battle(object_id)
	if profile["combat"] == "auto":
		b.apply({"t": "auto"})
	else:
		Tactics.play(b)
	var res: Dictionary = game.finish_battle(b)
	var won: bool = res["outcome"] == "win"
	# With Auto-send on, a defeat sends the spare garrison to the army.
	_note_army(res.get("reinforced", {}))
	if res.has("claimed"):
		claims.append({"site": res["claimed"], "day": int(game.state["day"])})
	var attempt: int = int(lost_to.get(object_id, 0)) + 1
	_record(object_id, b, won, attempt, army_before, level, mana)
	say("battle %s attempt %d: %s, lost %s" % [object_id, attempt, res["outcome"], str(res["lost"])])
	if won:
		lost_to.erase(object_id)
		if String(res["story"]) == "lantern3_after":
			game.apply_effect("ending_beacon")
		return true
	lost_to[object_id] = attempt
	fetched_since_loss = false
	# A camp is optional. After SITE_TRIES losses the player leaves its site.
	var site := Materials.guarded_site(World.object_by_id(object_id))
	if not site.is_empty() and attempt >= SITE_TRIES:
		abandoned.append(site["id"])
		lost_to.erase(object_id)
		say("left the %s alone" % site["id"])
		return false
	if profile["town"] == "help":
		var offer := Town.help_offer(game.state)
		var moved := Town.accept_help(game.state, offer)
		if not moved.is_empty():
			reinforce_calls += 1
			_note_army(moved)
			for count in moved.values():
				troops_called += int(count)
			say("Get help for %d gold. %s" % [offer["cost"], moved])
	if attempt >= int(profile["max_attempts"]):
		gave_up = object_id
	return false

## Why a lost battle was lost, from the final battle state.
func _cause(b: Battle) -> String:
	if b.protect_type != "":
		for s in b.stacks:
			if s["type"] == b.protect_type and s["side"] == "player" and s["count"] <= 0:
				return "moths_fell"
	return "army_fell"

func _record(id: String, b: Battle, won: bool, attempt: int, army_before: Array, level: int, mana: int) -> void:
	var enemy_left := 0
	var enemy_start := 0
	for s in b.stacks:
		if s["side"] == "enemy":
			enemy_left += b.total_hp(s)
			enemy_start += int(s["start_count"]) * int(Creatures.t(s["type"])["hp"])
	var player_left := 0
	for s in b.stacks:
		if s["side"] == "player" and s["type"] != b.protect_type:
			player_left += b.total_hp(s)
	battles.append({
		"id": id, "attempt": attempt, "outcome": "win" if won else "lose",
		"cause": "" if won else _cause(b), "rounds": b.round_no, "day": int(game.state["day"]),
		"level": level, "mana": mana, "army_hp": _army_hp(army_before), "army": army_before,
		"player_hp_left": player_left, "enemy_hp": enemy_start, "enemy_hp_left": enemy_left,
		"spells": _spell_count(b), "lost": b.losses("player"),
	})

func _spell_count(b: Battle) -> int:
	var n := 0
	for e in b.events:
		if e.get("t") == "spell":
			n += 1
	return n
