extends Node
## Game state, save and resume, and the adventure rules that need the whole state.
##
## Everything the player can lose lives in `state`, a plain Dictionary that is
## saved as JSON. The views read it and call methods here. They never change
## it directly. Saves are written after every decision and when Android pauses
## the app, so a killed process resumes at the last decision.

signal changed
signal story(key: String)
signal battle_requested(object_id: String)

const SAVE_PATH := "user://save.json"
## The scripted playtest writes its own save, so it never replaces a real game.
var save_path := SAVE_PATH
const SAVE_VERSION := 1

var state: Dictionary = {}
## Set by tests and the headless playtest to skip disk writes.
var save_enabled := true
## A save in progress from the title screen. The battle view reads it.
var pending_battle: Battle = null

func _notification(what: int) -> void:
	# Android sends APPLICATION_PAUSED before it may stop the process.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save()

# --- New game, save, load -----------------------------------------------

func new_game(hero_class: String, seed_value: int = 0) -> void:
	if seed_value == 0:
		seed_value = int(Time.get_unix_time_from_system()) % 1000000 + 1
	var cls: Dictionary = Progression.CLASSES[hero_class]
	state = {
		"version": SAVE_VERSION,
		"seed": seed_value,
		"day": 1,
		"gold": 1500,
		"hero": {"class": hero_class, "name": cls["name"], "xp": 0, "picks": [], "mana": 0, "mp": 0,
			"pos": [World.START.x, World.START.y], "artifacts": [], "learned": [], "skills_taught": {}},
		"army": cls["army"].duplicate(true),
		"town": Town.new_town(),
		"done": {},
		"flags": {},
		"companion": "",
		"lanterns": 0,
		"explored": "",
		"journal": [],
		"battle": {},
		"pending_story": "intro",
		"mines": 0,
		"well_day": 0,
		"battles_won": 0,
		"battles_lost": 0,
		"ending": "",
		"guess": "",
		"homes": {},
		"stats": {"started": Time.get_unix_time_from_system()},
	}
	_state_replaced()
	var s := Progression.stats(state)
	state["hero"]["mana"] = s["max_mana"]
	state["hero"]["mp"] = s["max_mp"]
	_reveal_around(World.START)
	add_journal("The harbour lanterns went dark a month ago. Someone leaves a blue candle on a different empty doorstep each morning.")
	save()
	changed.emit()

func has_save() -> bool:
	return FileAccess.file_exists(save_path)

## Writes to a temporary file first and then renames it, so a process killed
## mid-write leaves the previous save intact.
func save() -> void:
	if not save_enabled or state.is_empty():
		return
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(_to_json(state)))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(save_path))

func load_game() -> bool:
	if not has_save():
		return false
	var text := FileAccess.get_file_as_string(save_path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return false
	state = _from_json(data)
	_state_replaced()
	changed.emit()
	return true

func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

## JSON has no integer or vector types. Numbers come back as floats, so loading
## converts whole floats back to ints for the rules, which compare with ints.
static func _to_json(v):
	if v is Vector2i:
		return [v.x, v.y]
	if v is Dictionary:
		var d := {}
		for k in v:
			d[str(k)] = _to_json(v[k])
		return d
	if v is Array:
		var a := []
		for x in v:
			a.append(_to_json(x))
		return a
	return v

static func _from_json(v):
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _from_json(v[k])
		return d
	if v is Array:
		var a := []
		for x in v:
			a.append(_from_json(x))
		return a
	return v

func snapshot() -> String:
	return JSON.stringify(_to_json(state))

func restore_snapshot(text: String) -> void:
	state = _from_json(JSON.parse_string(text))
	_state_replaced()
	changed.emit()

# --- Hero ----------------------------------------------------------------

func hero_pos() -> Vector2i:
	var p: Array = state["hero"]["pos"]
	return Vector2i(int(p[0]), int(p[1]))

func stats() -> Dictionary:
	return Progression.stats(state)

func level() -> int:
	return Progression.level_for_xp(int(state["hero"]["xp"]))

func add_xp(amount: int) -> void:
	state["hero"]["xp"] = int(state["hero"]["xp"]) + amount

func add_journal(line: String) -> void:
	if not line in state["journal"]:
		state["journal"].append(line)

func flag(name: String) -> bool:
	return state["flags"].get(name, false)

func set_flag(name: String) -> void:
	state["flags"][name] = true

# --- Map -----------------------------------------------------------------

func tile_cost(p: Vector2i) -> int:
	var t := World.tile(p)
	if not World.COST.has(t):
		return -1
	match t:
		"f":
			if not flag("moth"):
				return -1
		"b":
			if not flag("bridge_mended"):
				return -1
		"m":
			if state["companion"] != "odile":
				return -1
		"w":
			if int(state["lanterns"]) < 2:
				return -1
	return World.COST[t]

func object_visible(o: Dictionary) -> bool:
	if state["done"].has(o["id"]) and o["type"] in ["gold", "chest", "guard", "moth", "artifact", "scholar", "shrine", "recruit", "bridge"]:
		return false
	if o.has("when") and not flag(o["when"]):
		return false
	if o.has("until") and flag(o["until"]):
		return false
	return true

func visible_objects() -> Array:
	var out := []
	for o in World.OBJECTS:
		if object_visible(o):
			out.append(o)
	return out

func object_at(p: Vector2i) -> Dictionary:
	for o in visible_objects():
		if o["pos"] == p and o["type"] != "prints":
			return o
	return {}

## True if the object stops the hero. Prints are decoration only.
func blocks(o: Dictionary) -> bool:
	return o["type"] != "prints"

func passable(p: Vector2i) -> bool:
	return tile_cost(p) > 0 and object_at(p).is_empty()

## Guard whose zone includes `p`. The hero stopping next to a guard starts its battle.
func guard_near(p: Vector2i) -> Dictionary:
	for o in visible_objects():
		if o["type"] == "guard":
			var d: Vector2i = o["pos"] - p
			if absi(d.x) <= 1 and absi(d.y) <= 1:
				return o
	return {}

const DIRS8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

## Cheapest path by movement cost, 8-directional. A diagonal costs 1.4 times as much.
## `goal` may be an object tile: the path then ends next to it.
## Returns {path: Array[Vector2i] without the start, costs: Array[int] cumulative}.
func find_path(start: Vector2i, goal: Vector2i) -> Dictionary:
	var target_obj := object_at(goal)
	var goal_ok := passable(goal) or not target_obj.is_empty()
	if not goal_ok or start == goal:
		return {"path": [], "costs": []}
	var dist := {start: 0}
	var prev := {}
	var open := [start]
	var found := Vector2i(-1, -1)
	while not open.is_empty():
		var best_i := 0
		for i in range(1, open.size()):
			if dist[open[i]] < dist[open[best_i]]:
				best_i = i
		var cur: Vector2i = open[best_i]
		open.remove_at(best_i)
		if cur == goal:
			found = cur
			break
		for d in DIRS8:
			var n: Vector2i = cur + d
			var c := tile_cost(n)
			var there := object_at(n)
			if n == goal and not target_obj.is_empty():
				c = maxi(c, 2)
			elif c <= 0:
				continue
			elif not there.is_empty():
				# A path may lead through a guard. The walk stops when it reaches
				# the guard's zone, and the battle decides whether the road opens.
				if there["type"] != "guard":
					continue
				c += 100
			# No corner cutting between two blocked tiles.
			if d.x != 0 and d.y != 0:
				if tile_cost(cur + Vector2i(d.x, 0)) <= 0 and tile_cost(cur + Vector2i(0, d.y)) <= 0:
					continue
				c = int(round(c * 1.4))
			# The hero stops on entering a guard's zone, so paths avoid zones when they can.
			if not guard_near(n).is_empty() and n != goal:
				c += 20
			var nd: int = dist[cur] + c
			if not dist.has(n) or nd < dist[n]:
				dist[n] = nd
				prev[n] = cur
				if not n in open:
					open.append(n)
	if found.x < 0:
		return {"path": [], "costs": []}
	var path := []
	var cur2 := found
	while cur2 != start:
		path.push_front(cur2)
		cur2 = prev[cur2]
	if not target_obj.is_empty():
		path.pop_back()
	var costs := []
	var total := 0
	var last := start
	for p in path:
		total += step_cost(last, p)
		costs.append(total)
		last = p
	return {"path": path, "costs": costs, "target": target_obj}

## Movement points for one step between neighbouring tiles.
func step_cost(a: Vector2i, b: Vector2i) -> int:
	var c := tile_cost(b)
	if a.x != b.x and a.y != b.y:
		c = int(round(c * 1.4))
	return c

func sight_radius() -> int:
	return 4 + (2 if state["town"]["built"].has("lookout") else 0)

# Decoded copy of state["explored"]. The map asks for every visible tile on
# every frame, so decoding base64 each time would be far too slow.
var _explored_cache := PackedByteArray()
var _explored_src := ""

func _explored_bytes() -> PackedByteArray:
	var s: String = state.get("explored", "")
	if s == "":
		var b := PackedByteArray()
		b.resize(World.WIDTH * World.HEIGHT)
		return b
	if s.length() != _explored_src.length() or s != _explored_src:
		_explored_src = s
		_explored_cache = Marshalls.base64_to_raw(s)
	return _explored_cache

func is_explored(p: Vector2i) -> bool:
	if p.x < 0 or p.y < 0 or p.x >= World.WIDTH or p.y >= World.HEIGHT:
		return false
	if _explored_src == "":
		_explored_bytes()
	if _explored_cache.size() != World.WIDTH * World.HEIGHT:
		return false
	return _explored_cache[p.y * World.WIDTH + p.x] == 1

## Call after `state` is replaced, so the fog cache decodes the new save.
func _state_replaced() -> void:
	_explored_src = ""
	_explored_cache = PackedByteArray()

func _reveal_around(c: Vector2i) -> void:
	var b := _explored_bytes().duplicate()
	var r := sight_radius()
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			if x < 0 or y < 0 or x >= World.WIDTH or y >= World.HEIGHT:
				continue
			if Vector2(x - c.x, y - c.y).length() <= r + 0.5:
				b[y * World.WIDTH + x] = 1
	state["explored"] = Marshalls.raw_to_base64(b)
	_explored_src = state["explored"]
	_explored_cache = b

## Moves the hero one step. Returns what happened: "moved", "guard", "blocked" or "tired".
func step_to(p: Vector2i, cost: int) -> String:
	if int(state["hero"]["mp"]) < cost:
		return "tired"
	if not passable(p):
		return "blocked"
	var was_near := guard_near(hero_pos())
	state["hero"]["mp"] = int(state["hero"]["mp"]) - cost
	state["hero"]["pos"] = [p.x, p.y]
	if World.tile(p) == "m":
		set_flag("marsh_crossed")
	_reveal_around(p)
	# Only entering a zone starts a fight. After a retreat the hero stands in the
	# zone, and walking away must not start the same battle again.
	var near := guard_near(p)
	if not near.is_empty() and (was_near.is_empty() or was_near["id"] != near["id"]):
		return "guard"
	return "moved"

func end_day() -> Array:
	state["day"] = int(state["day"]) + 1
	var s := stats()
	state["hero"]["mp"] = s["max_mp"]
	state["hero"]["mana"] = mini(int(s["max_mana"]), int(state["hero"]["mana"]) + maxi(2, int(s["max_mana"]) / 2))
	state["gold"] = int(state["gold"]) + int(state["mines"]) * 200
	var news := Town.process_days(state, int(state["day"]))
	if int(state["mines"]) > 0:
		news.push_front("The salt mine sent %d gold." % (int(state["mines"]) * 200))
	save()
	changed.emit()
	return news

# --- Objectives ----------------------------------------------------------

## The current goal and where it is. The map shows the place through the fog
## without showing what guards it.
func objective() -> Dictionary:
	if state["ending"] != "":
		return {"text": "Saltmere's lanterns burn again. The adventure is complete.", "pos": World.TOWN}
	if not flag("moth"):
		if not state["done"].has("candle_steps"):
			return {"text": "Look at the blue candle on the Arden steps, north of the road.", "pos": Vector2i(6, 7)}
		return {"text": "Follow the wax prints north to the starry glade.", "pos": Vector2i(9, 1)}
	if int(state["lanterns"]) < 1:
		return {"text": "Take the old market road south through the thinning fog. Light the market lantern.", "pos": Vector2i(10, 19)}
	if state["companion"] == "":
		return {"text": "Meet the two travellers in the market. Choose who comes with you.", "pos": Vector2i(10, 18)}
	if int(state["lanterns"]) < 2:
		if state["companion"] == "bram" and not flag("bridge_mended"):
			return {"text": "Take Bram to the broken bridge east of Saltmere.", "pos": Vector2i(14, 10)}
		if state["companion"] == "odile" and not flag("marsh_crossed"):
			return {"text": "Follow Odile across the marsh path, north-east of the town.", "pos": Vector2i(14, 3)}
		return {"text": "Reach the mill in the north-east and light the second lantern.", "pos": Vector2i(21, 2)}
	if not flag("ferryman"):
		return {"text": "Cross the tide road to the harbour. Find Old Callum at his boat.", "pos": Vector2i(32, 15)}
	return {"text": "Defend the moths at the end of the breakwater. Light the last lantern.", "pos": Vector2i(35, 6)}

# --- Interactions --------------------------------------------------------

## Called when the hero reaches an object. Returns a story key to show, or "".
func interact(o: Dictionary) -> String:
	var id: String = o["id"]
	match o["type"]:
		"town":
			return "@town"
		"candle":
			state["done"][id] = true
			return "@candle:" + id
		"moth":
			set_flag("moth")
			state["done"][id] = true
			add_journal("Mote, a memory moth, joined you. Its glow opened the old market road.")
			save()
			return "moth"
		"guard":
			return "@battle:" + id
		"lantern":
			if int(state["lanterns"]) >= int(o["lantern"]):
				return ""
			return "@battle:" + id
		"chest":
			return "chest"
		"gold":
			state["done"][id] = true
			state["gold"] = int(state["gold"]) + int(o["amount"])
			save()
			return "@toast:+%d gold" % int(o["amount"])
		"well":
			if int(state["well_day"]) == int(state["day"]):
				return "well_dry"
			state["well_day"] = state["day"]
			state["hero"]["mana"] = stats()["max_mana"]
			save()
			return "well"
		"scholar":
			return "@scholar:" + id
		"waypoint":
			return "@reinforce"
		"recruit":
			return String(o["companion"])
		"bridge":
			if state["companion"] == "bram":
				set_flag("bridge_mended")
				add_journal("Bram mended the river bridge.")
				save()
				return "bridge_mend"
			return "bridge_broken"
		"sign":
			return String(o["text"])
		"mine":
			if not state["done"].has(id):
				state["done"][id] = true
				state["mines"] = int(state["mines"]) + 1
				save()
				return "mine"
			return ""
		"shrine":
			state["done"][id] = true
			if not o["spell"] in state["hero"]["learned"]:
				state["hero"]["learned"].append(o["spell"])
			save()
			return "shrine"
		"artifact":
			state["done"][id] = true
			state["hero"]["artifacts"].append(o["artifact"])
			save()
			var a: Dictionary = Progression.ARTIFACTS[o["artifact"]]
			return "@toast:Found the %s: %s" % [a["name"], a["text"]]
		"ferryman":
			if int(state["lanterns"]) < 2:
				return "@toast:Old Callum turns away. 'Not now. Not until you understand.'"
			set_flag("ferryman")
			add_journal("Old Callum left the candles for the families on their way home. The moths carried the lantern flames out to sea to guide the boats.")
			save()
			return "ferryman"
	return ""

## Candle memories need Glimmer. The story use is free, so it never costs mana.
func glimmer_candle(id: String) -> String:
	var o := World.object_by_id(id)
	set_flag("memory_" + id)
	var key: String = o["memory"]
	var lines := {
		"memory_arden": "Glimmer showed the Arden girl waving from a ferry rail during the great flood.",
		"memory_pell": "The Pells promised to come home when the harbour is safe.",
		"memory_morrow": "The Morrow sisters counted the three lanterns from a deck.",
		"memory_quill": "Young Quill wrote: 'We sail home at midwinter. Leave the lights on.'",
	}
	add_journal(lines[key])
	save()
	return key

func apply_effect(effect: String) -> void:
	match effect:
		"chest_gold":
			state["done"]["chest_crossroads"] = true
			Town.restore(state["town"], "inn")
			state["gold"] = int(state["gold"]) + 300
			add_journal("You spent the chest's gold on the Seaside Inn. The army's morale rose.")
		"chest_xp":
			state["done"]["chest_crossroads"] = true
			add_xp(120)
			add_journal("You studied the lamplighter's star charts.")
		"recruit_bram":
			state["companion"] = "bram"
			set_flag("companion")
			add_journal("Bram the millwright joined you. He can mend the river bridge.")
		"recruit_odile":
			state["companion"] = "odile"
			set_flag("companion")
			add_journal("Odile the marsh guide joined you. She knows the marsh path past the sentries.")
		"ending_beacon", "ending_flotilla":
			state["ending"] = effect.substr(7)
		"guess_callum", "guess_hester", "guess_families":
			state["guess"] = effect.substr(6)
		_:
			if effect.begins_with("home:"):
				ready_home(effect.substr(5))
	save()
	changed.emit()

## Pays Hester to ready a family's house before the homecoming. Returns true if
## the house is ready. A house is paid for once, and never without the gold.
## The town reads `state.get("homes", {})`, keyed by candle id.
func ready_home(candle_id: String) -> bool:
	if not World.FAMILIES.has(candle_id):
		return false
	var homes: Dictionary = state.get("homes", {})
	if homes.get(candle_id, false):
		return true
	if int(state["gold"]) < World.HOME_COST:
		return false
	state["gold"] = int(state["gold"]) - World.HOME_COST
	homes[candle_id] = true
	state["homes"] = homes
	add_journal("Hester's people are readying the %s house for the homecoming." % World.FAMILIES[candle_id]["house"])
	save()
	changed.emit()
	return true

func learn_skill(scholar_id: String, skill: String) -> void:
	state["done"][scholar_id] = true
	state["hero"]["skills_taught"][skill] = int(state["hero"]["skills_taught"].get(skill, 0)) + 1
	save()
	changed.emit()

# --- Battles -------------------------------------------------------------

func battle_setup(object_id: String) -> Dictionary:
	var o := World.object_by_id(object_id)
	var s := stats()
	var army: Array = state["army"].duplicate(true)
	if o.get("protect", "") != "":
		army.append({"type": o["protect"], "count": 20})
	return {
		"object_id": object_id,
		"player": army,
		"enemy": o["army"],
		"hero": {"name": state["hero"]["name"], "attack": s["attack"], "defense": s["defense"],
			"power": s["power"], "mana": state["hero"]["mana"], "luck": s["luck"],
			"morale": s["morale"], "archery": s["archery"], "spells": s["spells"]},
		"seed": int(state["seed"]) * 101 + int(state["battles_won"]) * 7 + int(state["battles_lost"]) * 13 + object_id.hash() % 1000,
		"obstacles": int(o.get("obstacles", 4)),
		"enemy_bonus": o.get("bonus", {"atk": 0, "def": 0}),
		"protect": o.get("protect", ""),
	}

## Saves the checkpoint before a battle. The battle itself is saved as its
## setup plus the commands so far, and replayed on resume.
func begin_battle(object_id: String) -> Battle:
	var setup := battle_setup(object_id)
	state["battle"] = {"setup": setup, "commands": [], "checkpoint": snapshot()}
	save()
	var b := Battle.new()
	b.setup(setup)
	b.start()
	return b

func record_command(cmd: Dictionary) -> void:
	if state["battle"].is_empty():
		return
	state["battle"]["commands"].append(cmd)
	save()

func resume_battle() -> Battle:
	if state.get("battle", {}).is_empty():
		return null
	var setup: Dictionary = state["battle"]["setup"]
	# JSON stored cells as arrays. The rules accept both forms.
	return Battle.replay(setup, state["battle"]["commands"])

## Applies a finished battle exactly once: the reward and the cleared battle
## record are written in the same save.
func finish_battle(b: Battle) -> Dictionary:
	if state.get("battle", {}).is_empty() or b.outcome == "":
		return {}
	var setup: Dictionary = state["battle"]["setup"]
	var id: String = setup["object_id"]
	var o := World.object_by_id(id)
	var result := {"outcome": b.outcome, "xp": 0, "lost": b.losses("player"), "killed": b.losses("enemy"), "story": ""}
	if b.outcome == "win":
		result["xp"] = b.experience()
		add_xp(result["xp"])
		state["army"] = b.survivors()
		state["hero"]["mana"] = int(b.hero["mana"])
		state["done"][id] = true
		state["battles_won"] = int(state["battles_won"]) + 1
		if o["type"] == "lantern":
			state["lanterns"] = int(o["lantern"])
			set_flag("lantern%d" % int(o["lantern"]))
			result["story"] = "lantern%d_after" % int(o["lantern"])
			if int(o["lantern"]) == 1:
				Town.restore(state["town"], "market")
				add_journal("The market lantern burns again. The Moonlit Market reopened.")
			elif int(o["lantern"]) == 2:
				if not "compass" in state["hero"]["artifacts"]:
					state["hero"]["artifacts"].append("compass")
				add_journal("The mill lantern raised the tide road. A passenger list names the families with candles. A Tide Compass marked the page.")
		state["battle"] = {}
		# The victory scene is saved with the reward, so Continue shows it even
		# if the app stops on the result screen.
		state["pending_story"] = result["story"]
	else:
		# Defeat restores the checkpoint from before the fight, then counts the loss.
		var cp: String = state["battle"]["checkpoint"]
		var lost_count := int(state["battles_lost"]) + 1
		state = _from_json(JSON.parse_string(cp))
		_state_replaced()
		state["battles_lost"] = lost_count
		# Use only spare troops. A retry respects the garrison share the player chose.
		result["reinforced"] = Town.call_reinforcements(state)
		state["battle"] = {}
		result["story"] = "defeat_hint_" + id if World.STORY.has("defeat_hint_" + id) else "defeat_hint_default"
	save()
	changed.emit()
	return result
