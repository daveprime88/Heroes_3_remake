extends RefCounted
## A scripted player that drives the Game autoload from a new game to the ending.
## The tests use it to prove that the adventure can be finished on each route,
## and to measure how many days and battles a route takes.

var game: Node
var companion := "bram"
var ending := "beacon"
var log_lines: Array = []
var battles := 0
var defeats := 0
var max_days := 60
var verbose := false

func _init(g: Node, companion_choice: String, ending_choice: String) -> void:
	game = g
	companion = companion_choice
	ending = ending_choice

func say(line: String) -> void:
	log_lines.append("D%d %s" % [int(game.state["day"]), line])

## Plays until the ending or until something gets stuck. Returns true on the ending.
func play() -> bool:
	# These routes measure play with Hester in charge. The balance runner
	# also measures the default town and a player who hires by hand.
	for task in ["auto_build", "auto_recruit", "auto_send"]:
		game.state["town"][task] = true
	var guard := 0
	while game.state["ending"] == "" and guard < 400:
		guard += 1
		if int(game.state["day"]) > max_days:
			say("too many days")
			return false
		_level_up()
		var target := _next_target()
		if target.x < 0:
			say("no target for objective: " + game.objective()["text"])
			return false
		if not _travel_and_interact(target):
			return false
	return game.state["ending"] != ""

func _level_up() -> void:
	while Progression.pending_levels(game.state) > 0:
		var lvl: int = game.state["hero"]["picks"].size() + 2
		var o := Progression.offers(game.state, lvl)
		Progression.choose(game.state, o[0])
		say("level %d: %s" % [lvl, o[0]])

func _next_target() -> Vector2i:
	var obj: Dictionary = game.objective()
	var text: String = obj["text"]
	if text.begins_with("Meet the two"):
		return World.object_by_id(companion)["pos"]
	# Collect the crossroads chest and reinforcements before lantern fights.
	if not game.state["done"].has("chest_crossroads") and game.flag("moth"):
		return World.object_by_id("chest_crossroads")["pos"]
	var lantern_next: bool = text.contains("lantern") or text.contains("Defend")
	if lantern_next and _reinforcements_waiting() and game.flag("moth"):
		var wp := _nearest_waypoint()
		if wp.x >= 0:
			return wp
	return obj["pos"]

func _reinforcements_waiting() -> bool:
	var r := Town.reinforcements(game.state["town"])
	var n := 0
	for t in r:
		n += int(r[t])
	return n >= 6

func _nearest_waypoint() -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_len := 99999
	for o in game.visible_objects():
		if o["type"] == "waypoint" or o["type"] == "town":
			var p: Dictionary = game.find_path(game.hero_pos(), o["pos"])
			if p["path"].is_empty() and not _adjacent(game.hero_pos(), o["pos"]):
				continue
			var l: int = p["costs"].back() if not p["costs"].is_empty() else 0
			if l < best_len:
				best_len = l
				best = o["pos"]
	return best

func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1 and a != b

func _travel_and_interact(target: Vector2i) -> bool:
	var tries := 0
	while tries < 40:
		tries += 1
		var at_goal: bool = game.hero_pos() == target or (_adjacent(game.hero_pos(), target) and not game.object_at(target).is_empty())
		if at_goal:
			return _interact(target)
		var p: Dictionary = game.find_path(game.hero_pos(), target)
		if p["path"].is_empty():
			say("no path from %s to %s" % [game.hero_pos(), target])
			return false
		var prev: Vector2i = game.hero_pos()
		# A walk that starts beside a station takes the troops there first.
		if not game.send_in_passing().is_empty():
			say("troops joined at the start of a walk")
		for step in p["path"]:
			var cost: int = game.step_cost(prev, step)
			var r: String = game.step_to(step, cost)
			if r == "tired":
				game.end_day()
				break
			if r == "blocked":
				say("blocked at %s" % step)
				return false
			prev = step
			# The walk on the screen collects troops at each station it passes.
			if r == "moved" and not game.send_in_passing().is_empty():
				say("troops joined in passing")
			if r == "guard":
				var g: Dictionary = game.guard_near(step)
				if not _fight(g["id"]):
					game.end_day()
					# Retry the fight on the next day from inside the zone.
					_fight(g["id"]) or game.end_day()
				break
	say("could not reach %s" % target)
	return false

func _interact(target: Vector2i) -> bool:
	var o: Dictionary = game.object_at(target)
	if o.is_empty():
		return true
	var r: String = game.interact(o)
	if r.begins_with("@battle:"):
		var won := _fight(r.substr(8))
		if not won:
			game.end_day()
		return true
	if r.begins_with("@candle:"):
		game.glimmer_candle(r.substr(8))
	elif r.begins_with("@scholar:"):
		game.learn_skill(o["id"], o["skills"][0])
	elif r == "@reinforce" or r == "@town":
		var moved := Town.call_reinforcements(game.state)
		say("reinforcements %s" % str(moved))
		game.state["hero"]["mana"] = game.stats()["max_mana"] if r == "@town" else game.state["hero"]["mana"]
	elif r == "chest":
		game.apply_effect("chest_xp")
	elif r == companion:
		game.apply_effect("recruit_" + companion)
	return true

func _fight(object_id: String) -> bool:
	battles += 1
	var b: Battle = game.begin_battle(object_id)
	b.apply({"t": "auto"})
	var res: Dictionary = game.finish_battle(b)
	say("battle %s: %s, xp %d, lost %s" % [object_id, res["outcome"], res["xp"], str(res["lost"])])
	if res["outcome"] != "win":
		defeats += 1
		if verbose:
			for l in b.log_lines.slice(-25):
				print("        " + l)
		return false
	if String(res["story"]) == "lantern3_after":
		game.apply_effect("ending_" + ending)
	return true
