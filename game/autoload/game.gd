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
## The player must know something about the save: it could not be written, or
## it was damaged and the game loaded another copy. The message says what to
## do. A run of failed saves emits once, until a save succeeds again.
signal save_problem(message: String)

const SAVE_PATH := "user://save.json"
## The scripted playtest writes its own save, so it never replaces a real game.
var save_path := SAVE_PATH
const SAVE_VERSION := 1

## Files next to `save_path`. A save is written to TMP, read back, and renamed
## over the save, and the save it replaces becomes BACKUP. A save or backup
## that cannot be loaded is renamed with DAMAGED added. Only delete_save
## removes it.
const TMP := ".tmp"
const BACKUP := ".bak"
const DAMAGED := ".corrupt"

const MSG_WRITE_FAILED := "The game could not save. Free some storage space on this device and keep playing. The game tries again after each move. If you close the game before it saves, you lose the moves since your last save."
const MSG_BAD_STATE := "The game could not save because of an error. Your last save is safe. Return to the title and choose Continue to go back to it."
const MSG_RECOVERED := "Your latest save was damaged, so the game loaded the save before it. You may need to repeat your last move."
const MSG_UNREADABLE := "Your saved game is damaged and cannot be loaded. The game kept a copy on this device. Start a new adventure to play again."

var state: Dictionary = {}
## Set by tests and the headless playtest to skip disk writes.
var save_enabled := true
## A save in progress from the title screen. The battle view reads it.
var pending_battle: Battle = null

## The slot whose last save failed. The game in memory is then newer than any
## file, so loading that slot keeps the game in memory.
var _unsaved_slot := ""
## The slot of a new adventure that is not on disk yet. Its first save drops
## the backup, so a restart can never bring back the previous adventure.
var _fresh_slot := ""
## The slot and text of the last write. Android can send focus-out and pause
## together, and an unchanged game is written once.
var _written := ["", ""]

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
		"stock": Materials.START.duplicate(),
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
		"hints": {},
		"stats": {"started": Time.get_unix_time_from_system()},
	}
	_state_replaced()
	var s := Progression.stats(state)
	state["hero"]["mana"] = s["max_mana"]
	state["hero"]["mp"] = s["max_mp"]
	Progression.start_seen_spells(state)
	_reveal_around(World.START)
	add_journal("The harbour lanterns went dark a month ago. Blue candles stand on four houses left empty by the great flood. The newest is on the Arden steps.")
	_fresh_slot = save_path
	save()
	changed.emit()

## True if Continue has a game to resume: a file in this slot, or a game in
## memory that could not be saved.
func has_save() -> bool:
	var path := _slot_file()
	for suffix in ["", TMP, BACKUP]:
		if FileAccess.file_exists(path + suffix):
			return true
	return _unsaved_slot == save_path and _check_state(state) == ""

## Writes the game and returns true if the save on disk now holds `state`.
## Returns false when saving is off. A failed save leaves the previous save
## and its backup unchanged.
func save() -> bool:
	if not save_enabled or state.is_empty():
		return false
	var problem := _check_state(state)
	if problem != "":
		push_warning("Save refused, the game state is invalid at %s." % problem)
		return _save_failed(MSG_BAD_STATE)
	var text := JSON.stringify(_to_json(state))
	var fresh := _fresh_slot == save_path
	if not fresh and _written == [save_path, text] and FileAccess.file_exists(save_path):
		return true
	var err := _write(text, fresh)
	if err != "":
		push_warning("Could not write save: %s." % err)
		return _save_failed(MSG_WRITE_FAILED)
	_written = [save_path, text]
	_unsaved_slot = ""
	_fresh_slot = ""
	return true

func _save_failed(message: String) -> bool:
	if _unsaved_slot != save_path:
		save_problem.emit(message)
	_unsaved_slot = save_path
	return false

## Returns "" on success, or what failed. Every step before the final rename
## leaves the previous save in place.
func _write(text: String, fresh: bool) -> String:
	var path := _slot_file()
	var f := FileAccess.open(path + TMP, FileAccess.WRITE)
	if f == null:
		return "open %s, error %d" % [path + TMP, FileAccess.get_open_error()]
	var stored := f.store_string(text)
	f.close()
	# A full disk can cut the file short without an error from the write.
	if not stored or FileAccess.get_file_as_string(path + TMP) != text:
		DirAccess.remove_absolute(path + TMP)
		return "read back %s" % (path + TMP)
	if fresh:
		# The backup of the previous adventure goes before the new adventure
		# replaces the save. A kill between the two steps leaves the previous
		# adventure as the save.
		if FileAccess.file_exists(path + BACKUP) and DirAccess.remove_absolute(path + BACKUP) != OK:
			return "remove %s" % (path + BACKUP)
	elif FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, path + BACKUP) != OK:
			return "rename %s to %s" % [path, path + BACKUP]
	# A kill before this rename can leave no save. load_game then takes TMP.
	if DirAccess.rename_absolute(path + TMP, path) != OK:
		return "rename %s to %s" % [path + TMP, path]
	return ""

## Loads the first file that passes `_check_state` and returns true. The
## order is the save, then a write that stopped before its last rename, then
## the backup. A save or backup that fails is renamed with DAMAGED added, and
## an unfinished write that fails is deleted. Emits `save_problem` if the game
## loads the backup or nothing. If the last save of this slot failed, the game
## in memory is newer than any file, so it stays and is saved again.
func load_game() -> bool:
	if _unsaved_slot == save_path and _check_state(state) == "":
		save()
		changed.emit()
		return true
	var path := _slot_file()
	var damaged := false
	for suffix in ["", TMP, BACKUP]:
		var file: String = path + suffix
		if not FileAccess.file_exists(file):
			continue
		var data = _read_state(file)
		if data == null:
			damaged = true
			if suffix == TMP:
				DirAccess.remove_absolute(file)
			else:
				DirAccess.rename_absolute(file, file + DAMAGED)
			continue
		state = data
		_state_replaced()
		# A save from before the seen spells existed shows no new spell. A
		# spell that the hero learns after this load does.
		Progression.start_seen_spells(state)
		_unsaved_slot = ""
		_fresh_slot = ""
		_written = ["", ""]
		if suffix == "":
			_written = [save_path, JSON.stringify(_to_json(state))]
		elif suffix == TMP:
			DirAccess.rename_absolute(file, path)
		else:
			save_problem.emit(MSG_RECOVERED)
		changed.emit()
		return true
	if damaged:
		save_problem.emit(MSG_UNREADABLE)
	return false

## The game that `load_game` would load, or null if none would load. It reads
## the files in the same order, but renames no file, emits no signal and
## leaves `state` as it is.
func peek_state():
	if _unsaved_slot == save_path and _check_state(state) == "":
		return state
	var path := _slot_file()
	for suffix in ["", TMP, BACKUP]:
		if FileAccess.file_exists(path + suffix):
			var data = _read_state(path + suffix)
			if data != null:
				return data
	return null

## Deletes the save, its backup, any unfinished write and any damaged copies.
func delete_save() -> void:
	var path := _slot_file()
	for suffix in ["", TMP, BACKUP, DAMAGED, BACKUP + DAMAGED]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	_written = ["", ""]
	if _unsaved_slot == save_path:
		_unsaved_slot = ""

func _slot_file() -> String:
	return ProjectSettings.globalize_path(save_path)

## The state in a file, or null if the file is not a complete, loadable save.
func _read_state(file: String):
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		push_warning("Save %s is not complete JSON." % file)
		return null
	var data: Dictionary = _from_json(json.data)
	var problem := _check_state(data)
	if problem != "":
		push_warning("Save %s is invalid at %s." % [file, problem])
		return null
	return data

## Returns "" if the rules can run on `s`, or the first key that would stop
## them. Numbers may be ints or floats, because JSON keeps no integer type.
## Saves from before guess, homes and hints existed have none of those keys.
## Saves from before materials existed have no "stock", and keep the START
## stock of `Materials` until it changes.
static func _check_state(s, in_checkpoint := false) -> String:
	if not s is Dictionary:
		return "the top level"
	for k in ["version", "seed", "day", "gold", "lanterns", "mines", "well_day", "battles_won", "battles_lost"]:
		if not _is_number(s.get(k)):
			return k
	if s["version"] < 1 or s["version"] > SAVE_VERSION:
		return "version"
	for k in ["companion", "explored", "pending_story", "ending"]:
		if not s.get(k) is String:
			return k
	for k in ["hero", "town", "done", "flags", "battle"]:
		if not s.get(k) is Dictionary:
			return k
	for k in ["army", "journal"]:
		if not s.get(k) is Array:
			return k
	if s.has("guess") and not s["guess"] is String:
		return "guess"
	if s.has("homes") and not s["homes"] is Dictionary:
		return "homes"
	if s.has("hints") and not s["hints"] is Dictionary:
		return "hints"
	if s.has("stock"):
		if not s["stock"] is Dictionary:
			return "stock"
		for k in s["stock"]:
			if not Materials.TABLE.has(k) or not _whole(s["stock"][k]):
				return "stock"
	var hero: Dictionary = s["hero"]
	if not hero.get("class") is String or not Progression.CLASSES.has(hero["class"]) or not hero.get("name") is String:
		return "hero.class"
	for k in ["xp", "mana", "mp"]:
		if not _is_number(hero.get(k)):
			return "hero." + k
	for k in ["picks", "artifacts", "learned"]:
		if not hero.get(k) is Array:
			return "hero." + k
	if not hero.get("skills_taught") is Dictionary:
		return "hero.skills_taught"
	# The rules look up each name below without a default.
	if not s["companion"] in ["", "bram", "odile"]:
		return "companion"
	if not s["ending"] in ["", "beacon", "flotilla"]:
		return "ending"
	for p in hero["picks"]:
		if not p is Dictionary or not _is_number(p.get("level")) or not p.get("offers") is Array \
				or not Progression.UPGRADES.has(p.get("pick")):
			return "hero.picks"
	for a in hero["artifacts"]:
		if not Progression.ARTIFACTS.has(a):
			return "hero.artifacts"
	for sp in hero["learned"]:
		if not Creatures.SPELLS.has(sp):
			return "hero.learned"
	if hero.has(Progression.SEEN_SPELLS):
		if not hero[Progression.SEEN_SPELLS] is Array:
			return "hero.seen_spells"
		for sp in hero[Progression.SEEN_SPELLS]:
			if not Creatures.SPELLS.has(sp):
				return "hero.seen_spells"
	for k in hero["skills_taught"]:
		if not k in Progression.SKILL_KEYS or not _is_number(hero["skills_taught"][k]):
			return "hero.skills_taught"
	var pos = hero.get("pos")
	if not pos is Array or pos.size() != 2 or not _is_number(pos[0]) or not _is_number(pos[1]):
		return "hero.pos"
	if not _whole(pos[0]) or not _whole(pos[1]) or pos[0] >= World.WIDTH or pos[1] >= World.HEIGHT:
		return "hero.pos"
	for unit in s["army"]:
		if not unit is Dictionary or not Creatures.TYPES.has(unit.get("type")) or not _whole(unit.get("count")) or unit["count"] < 1:
			return "army"
	var town: Dictionary = s["town"]
	for k in ["auto_build", "auto_recruit"]:
		if not town.get(k) is bool:
			return "town." + k
	if not town.get("auto_send", false) is bool:
		return "town.auto_send"
	if not town.get("built") is Dictionary:
		return "town.built"
	for building in town["built"]:
		if not Town.BUILDINGS.has(building):
			return "town.built"
	for k in ["pool", "garrison", "sent"]:
		if k == "sent" and not town.has(k):
			continue
		if not town.get(k) is Dictionary:
			return "town." + k
		for unit in town[k]:
			if not Creatures.TYPES.has(unit) or not _whole(town[k][unit]):
				return "town." + k
	for k in ["spells", "news"]:
		if not town.get(k) is Array:
			return "town." + k
	for sp in town["spells"]:
		if not Creatures.SPELLS.has(sp):
			return "town.spells"
	for k in ["reserve", "last_day"]:
		if not _is_number(town.get(k)):
			return "town." + k
	if not Town.PLANS.has(town.get("plan")):
		return "town.plan"
	if not Town.KEEP_OPTIONS.has(town.get("keep")):
		return "town.keep"
	if s["explored"] != "" and Marshalls.base64_to_raw(s["explored"]).size() != World.WIDTH * World.HEIGHT:
		return "explored"
	var battle: Dictionary = s["battle"]
	if not battle.is_empty():
		if not battle.get("setup") is Dictionary or not battle.get("commands") is Array \
				or not battle.get("checkpoint") is String:
			return "battle"
		var setup: Dictionary = battle["setup"]
		if not setup.get("object_id") is String or World.object_by_id(setup["object_id"]).is_empty() \
				or not setup.get("player") is Array or not setup.get("enemy") is Array \
				or not setup.get("hero") is Dictionary:
			return "battle.setup"
		for unit in setup["player"] + setup["enemy"]:
			if not unit is Dictionary or not Creatures.TYPES.has(unit.get("type")) or not _whole(unit.get("count")):
				return "battle.setup"
		# A defeat restores the checkpoint, so it must load as well as the save.
		if not in_checkpoint:
			var json := JSON.new()
			if json.parse(battle["checkpoint"]) != OK:
				return "battle.checkpoint"
			var problem := _check_state(_from_json(json.data), true)
			if problem != "":
				return "battle.checkpoint." + problem
	return ""

static func _whole(v) -> bool:
	return _is_number(v) and v >= 0 and v == floor(v)

static func _is_number(v) -> bool:
	return (v is int or v is float) and is_finite(v)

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

# --- Hints ---------------------------------------------------------------

## The hints that teach the controls. A save from before hints existed counts
## these as shown once its player has ended a day or lit a lantern. The names
## of nearby candles ("near_<id>") are not in this list, so such a save still
## hears about a candle whose memory is unseen.
const BEGINNER_HINTS := ["move", "town", "town_opened", "end_day", "guard"]

## True if the map has given the hint `key`. Only the value true counts, so a
## damaged hint value shows the hint again. Saves from before hints existed
## have no "hints" key. In such a save, a player who has ended a day or lit a
## lantern knows the map, so every beginner hint counts as shown. Otherwise
## every hint is still to come.
func hint_shown(key: String) -> bool:
	var hints = state.get("hints")
	if not hints is Dictionary:
		return key in BEGINNER_HINTS and not state.is_empty() \
			and (int(state.get("day", 1)) > 1 or int(state.get("lanterns", 0)) > 0)
	var v = hints.get(key, false)
	return v is bool and v

## Records that the map gave the hint `key`, so it never shows again. The
## first record in a save from before hints existed also writes down the
## beginner hints that already count as shown, so they stay shown.
func mark_hint(key: String) -> void:
	if state.is_empty() or hint_shown(key):
		return
	var hints = state.get("hints")
	if not hints is Dictionary:
		hints = {}
		for k in BEGINNER_HINTS:
			if hint_shown(k):
				hints[k] = true
	hints[key] = true
	state["hints"] = hints
	save()

## True if Saltmere can pay for a building, or for one troop waiting to be hired.
## A purchase in town may spend the reserve, so the whole treasury counts.
func town_can_spend() -> bool:
	return town_spend() != ""

## What Saltmere can buy now: "spare" if a building or one waiting troop costs
## no more than the gold above the reserve and the materials in stock,
## "reserve" if every such purchase would spend part of the reserve, and "" if
## the treasury and the stock pay for none. `Materials.shortfall()` decides,
## as it does for the purchase itself.
func town_spend() -> String:
	var town: Dictionary = state["town"]
	var prices: Array[Dictionary] = []
	for k in Town.BUILDINGS:
		if Town.can_build(town, k):
			prices.append(Town.price(k))
	for t in town["pool"]:
		if int(town["pool"][t]) > 0 and int(Creatures.t(t)["cost"]) > 0:
			prices.append(Creatures.price(t))
	var kind := ""
	for p in prices:
		if Materials.can_pay(state, p, true):
			return "spare"
		if Materials.can_pay(state, p, false):
			kind = "reserve"
	return kind

## True if the hero cannot pay for a step onto any open tile next to them.
## A hero with no open tile around them is not out of moves.
func out_of_moves() -> bool:
	var here := hero_pos()
	var mp := int(state["hero"]["mp"])
	var open := false
	for d in DIRS8:
		var p: Vector2i = here + d
		if not _on_map(p) or not passable(p):
			continue
		open = true
		if step_cost(here, p) <= mp:
			return false
	return open

## How many tiles from Saltmere's own tile the town sends troops. The hero
## starts two tiles from it, so troops hired on day 1 can join at once.
const TOWN_REACH := 2

## The station near the hero: "town" for Saltmere, "waypoint" for a signal
## post, or "". A signal post sends troops to any tile next to it, and
## Saltmere to any tile within TOWN_REACH.
func station_near() -> String:
	var here := hero_pos()
	for o in visible_objects():
		if o["type"] != "waypoint" and o["type"] != "town":
			continue
		var p: Vector2i = o["pos"]
		var reach := TOWN_REACH if o["type"] == "town" else 1
		if absi(p.x - here.x) <= reach and absi(p.y - here.y) <= reach:
			return o["type"]
	return ""

## With Auto-send on, a hero next to a station collects the spare troops
## without a stop, by the usual transfer rule. Returns the troops that joined,
## or {} when none did. The caller saves.
func send_in_passing() -> Dictionary:
	if not state["town"].get("auto_send", false) or station_near() == "":
		return {}
	return Town.call_reinforcements(state)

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
	if state["done"].has(o["id"]) and o["type"] in ["gold", "chest", "guard", "moth", "artifact", "scholar", "shrine", "recruit", "bridge", "find"]:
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

## True if the player has seen this guard. A guard under the fog must not
## shape a route, a label or a hint.
func guard_seen(o: Dictionary) -> bool:
	return o["type"] == "guard" and is_explored(o["pos"])

## Every guard whose zone includes `p`, in map order. With `seen_only`, only
## the guards the player has seen.
func guards_near(p: Vector2i, seen_only: bool = false) -> Array:
	var out := []
	for o in visible_objects():
		if o["type"] != "guard" or (seen_only and not guard_seen(o)):
			continue
		var d: Vector2i = o["pos"] - p
		if absi(d.x) <= 1 and absi(d.y) <= 1:
			out.append(o)
	return out

## Ids of the guards whose zone a walk along `path` from `from` would enter.
## A walk that starts inside a zone does not enter that zone again. Unless
## `seen_only` is false, only the guards the player has seen count.
func guards_on_path(from: Vector2i, path: Array, seen_only: bool = true) -> Array:
	var out := []
	var inside := guards_near(from, seen_only).map(func(g): return g["id"])
	for p in path:
		var here := guards_near(p, seen_only).map(func(g): return g["id"])
		for id in here:
			if not id in inside and not id in out:
				out.append(id)
		inside = here
	return out

## Main-quest objects that a guard protects. The hero must beat the guard
## before using the object, even from inside the guard's zone after a lost
## battle or after backing away from the fight. A site names its own guard
## under "guard" in `World.OBJECTS`, and the same rule binds it.
const QUEST_GUARDS := {"moth": "glade_wisps"}

## The guard that must be beaten before `o` can be used, or {}.
func quest_guard(o: Dictionary) -> Dictionary:
	var id: String = QUEST_GUARDS.get(o.get("id", ""), o.get("guard", ""))
	if id == "":
		return {}
	var g := World.object_by_id(id)
	return g if object_visible(g) else {}

## Claims the site `id` for Saltmere: its first materials arrive at once, and
## its daily materials each morning from tomorrow. Returns the materials that
## arrived, as {"key", "amount"}, or {} if the site was claimed before.
## The caller saves.
func claim_site(id: String) -> Dictionary:
	var o := World.object_by_id(id)
	if o.get("type", "") != "site" or state["done"].has(id):
		return {}
	state["done"][id] = true
	var key: String = o["resource"]
	Materials.add(state, key, int(o["first"]))
	add_journal("The %s works for Saltmere now. It sends %s each morning." % [
		Materials.TABLE[key]["site_name"], Materials.amount_text(key, int(o["daily"]))])
	return {"key": key, "amount": int(o["first"])}

const DIRS8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

## Packs a search entry into one int: distance, discovery order, tile index.
## Ties go to the tile found first, so equal routes come out the same way on
## every run. 11 bits hold any tile index or discovery order of the map.
const _IDX_BITS := 11
const _IDX_MASK := (1 << _IDX_BITS) - 1

## Tile costs, blocking objects and guard zones for one search, by tile index.
## A search reads them for every step it considers, so they are built once.
## The zones leave out each guard whose zone holds `start`. A hero who stands
## in a zone after backing away walks inside that zone without a fight.
func _search_grid(hide_unseen_guards: bool, start: Vector2i = Vector2i(-100, -100)) -> Dictionary:
	var n := World.WIDTH * World.HEIGHT
	assert(n <= _IDX_MASK + 1, "The map has more tiles than a search entry can index.")
	var cost := PackedInt32Array()
	cost.resize(n)
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			cost[y * World.WIDTH + x] = tile_cost(Vector2i(x, y))
	var objs := {}
	var zone := PackedByteArray()
	zone.resize(n)
	for o in visible_objects():
		if not blocks(o):
			continue
		if hide_unseen_guards and o["type"] == "guard" and not guard_seen(o):
			continue
		var p: Vector2i = o["pos"]
		var i := p.y * World.WIDTH + p.x
		if not objs.has(i):
			objs[i] = o
		if o["type"] == "guard" and (absi(p.x - start.x) > 1 or absi(p.y - start.y) > 1):
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var q := p + Vector2i(dx, dy)
					if q.x >= 0 and q.y >= 0 and q.x < World.WIDTH and q.y < World.HEIGHT:
						zone[q.y * World.WIDTH + q.x] = 1
	return {"cost": cost, "objs": objs, "zone": zone}

static func _on_map(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < World.WIDTH and p.y < World.HEIGHT

## Cheapest path by movement cost, 8-directional. A diagonal costs 1.4 times as much.
## `goal` may be an object tile: the path then ends next to it.
## With `hide_unseen_guards`, guards under the fog count as empty ground, so a
## route shown to the player never bends round a guard the player has not seen.
## Returns {path: Array[Vector2i] without the start, costs: Array[int] cumulative}.
func find_path(start: Vector2i, goal: Vector2i, hide_unseen_guards: bool = false) -> Dictionary:
	if start == goal or not _on_map(start) or not _on_map(goal):
		return {"path": [], "costs": []}
	var grid := _search_grid(hide_unseen_guards, start)
	var cost: PackedInt32Array = grid["cost"]
	var objs: Dictionary = grid["objs"]
	var zone: PackedByteArray = grid["zone"]
	var w := World.WIDTH
	var gi := goal.y * w + goal.x
	var target_obj: Dictionary = objs.get(gi, {})
	if cost[gi] <= 0 and target_obj.is_empty():
		return {"path": [], "costs": []}
	var has_target := not target_obj.is_empty()
	var n_tiles := w * World.HEIGHT
	var dist := PackedInt32Array()
	dist.resize(n_tiles)
	dist.fill(-1)
	var order := PackedInt32Array()
	order.resize(n_tiles)
	order.fill(-1)
	var prev := PackedInt32Array()
	prev.resize(n_tiles)
	var closed := PackedByteArray()
	closed.resize(n_tiles)
	var si := start.y * w + start.x
	dist[si] = 0
	order[si] = 0
	var next_order := 1
	var heap: Array[int] = [si]
	var found := false
	while not heap.is_empty():
		var key := _heap_pop(heap)
		var ci := key & _IDX_MASK
		var cd := key >> (_IDX_BITS * 2)
		if closed[ci] == 1 or cd != dist[ci]:
			continue
		closed[ci] = 1
		if ci == gi:
			found = true
			break
		var cx := ci % w
		var cy := ci / w
		for d in DIRS8:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= World.HEIGHT:
				continue
			var ni := ny * w + nx
			var c := cost[ni]
			if ni == gi and has_target:
				c = maxi(c, 2)
			elif c <= 0:
				continue
			elif objs.has(ni):
				# A path may lead through a guard. The walk stops when it reaches
				# the guard's zone, and the battle decides whether the road opens.
				if objs[ni]["type"] != "guard":
					continue
				c += 100
			# No corner cutting between two blocked tiles.
			if d.x != 0 and d.y != 0:
				if _cost_at(cost, cx + d.x, cy) <= 0 and _cost_at(cost, cx, cy + d.y) <= 0:
					continue
				c = int(round(c * 1.4))
			# The hero stops on entering a guard's zone, so paths avoid zones when they can.
			if zone[ni] == 1 and ni != gi:
				c += 20
			var nd: int = cd + c
			if dist[ni] < 0 or nd < dist[ni]:
				dist[ni] = nd
				prev[ni] = ci
				if order[ni] < 0:
					order[ni] = next_order
					next_order += 1
				_heap_push(heap, (nd << (_IDX_BITS * 2)) | (order[ni] << _IDX_BITS) | ni)
	if not found:
		return {"path": [], "costs": []}
	var path := []
	var at := gi
	while at != si:
		path.push_front(Vector2i(at % w, at / w))
		at = prev[at]
	if has_target:
		path.pop_back()
	var costs := []
	var total := 0
	var last := start
	for p in path:
		total += step_cost(last, p)
		costs.append(total)
		last = p
	return {"path": path, "costs": costs, "target": target_obj}

static func _cost_at(cost: PackedInt32Array, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= World.WIDTH or y >= World.HEIGHT:
		return -1
	return cost[y * World.WIDTH + x]

## A binary min-heap of packed search entries.
static func _heap_push(heap: Array[int], key: int) -> void:
	heap.append(key)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if heap[parent] <= key:
			break
		heap[i] = heap[parent]
		i = parent
	heap[i] = key

static func _heap_pop(heap: Array[int]) -> int:
	var top := heap[0]
	var last: int = heap.pop_back()
	var n := heap.size()
	if n == 0:
		return top
	var i := 0
	while true:
		var child := i * 2 + 1
		if child >= n:
			break
		if child + 1 < n and heap[child + 1] < heap[child]:
			child += 1
		if heap[child] >= last:
			break
		heap[i] = heap[child]
		i = child
	heap[i] = last
	return top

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
		return {"text": "Small wax prints lead north from the steps. Follow them to the starry glade.", "pos": Vector2i(9, 1)}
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
		# The ledger asks who leaves the candles, so the goal names nobody until
		# the player answers.
		if String(state.get("guess", "")) == "":
			return {"text": "Cross the tide road to the harbour.", "pos": Vector2i(32, 15)}
		return {"text": "Cross the tide road to the harbour. Find Old Callum at his boat.", "pos": Vector2i(32, 15)}
	return {"text": "Defend the Lantern Moths at the end of the breakwater. Light the last lantern.", "pos": Vector2i(35, 6)}

# --- Interactions --------------------------------------------------------

## Called when the hero reaches an object. Returns a story key to show, or "".
func interact(o: Dictionary) -> String:
	var id: String = o["id"]
	var keeper := quest_guard(o)
	if not keeper.is_empty():
		return "@battle:" + String(keeper["id"])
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
		"site":
			if claim_site(id).is_empty():
				return "@site:" + id
			save()
			return "@claim:" + id
		"find":
			state["done"][id] = true
			var gift: Dictionary = o["gives"]
			for k in gift:
				if k == "xp":
					add_xp(int(gift[k]))
				elif k == "gold":
					state["gold"] = int(state["gold"]) + int(gift[k])
				else:
					Materials.add(state, k, int(gift[k]))
			save()
			return "@got:" + id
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
			return "@find:" + String(o["artifact"])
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
		"memory_pell": "Glimmer showed old Pell packing his nets into a crate on the flood night.",
		"memory_morrow": "Glimmer showed the Morrow sisters counting the three lanterns from a deck.",
		"memory_quill": "Glimmer showed young Quill writing a letter to Saltmere: 'Leave the lights on.'",
	}
	add_journal(lines[key])
	save()
	return key

func apply_effect(effect: String) -> void:
	match effect:
		"chest_gold":
			# The chest pays once, even if its choice arrives twice.
			if state["done"].has("chest_crossroads"):
				return
			state["done"]["chest_crossroads"] = true
			# World.chest_choices() promises the same split for the same save.
			if state["town"]["built"].has("inn"):
				state["gold"] = int(state["gold"]) + World.CHEST_GOLD + int(Town.BUILDINGS["inn"]["cost"])
				add_journal("The Seaside Inn already stood, so the chest's whole purse went to Saltmere.")
			else:
				Town.restore(state["town"], "inn")
				state["gold"] = int(state["gold"]) + World.CHEST_GOLD
				add_journal("You spent the chest's gold on the Seaside Inn. The army's morale rose.")
		"chest_xp":
			if state["done"].has("chest_crossroads"):
				return
			state["done"]["chest_crossroads"] = true
			add_xp(World.CHEST_XP)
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
		"hearths_later":
			set_flag(World.HEARTHS_FLAG)
		_:
			if effect.begins_with("home:"):
				_ready_home(effect.substr(5))
			elif effect.begins_with("hearths:"):
				_light_hearths(effect.substr(8).split(",", false))
	save()
	changed.emit()

## Pays Hester to light a family's hearth. Returns true if the hearth is lit.
## A hearth is paid for once, and never without the gold. The town reads
## `state.get("homes", {})`, keyed by candle id.
func ready_home(candle_id: String) -> bool:
	var lit := _ready_home(candle_id)
	save()
	changed.emit()
	return lit

## ready_home() without the save, so a story effect writes its whole result,
## and the cleared pending story, in one save.
func _ready_home(candle_id: String) -> bool:
	if not World.FAMILIES.has(candle_id):
		return false
	if state.get("homes", {}).get(candle_id, false):
		return true
	if not _pay_hearth(candle_id):
		return false
	var house: String = World.FAMILIES[candle_id]["house"]
	if flag("ferryman"):
		add_journal("Hester's people are readying the %s house for the family coming home." % house)
	else:
		add_journal("Hester's people lit a hearth in the empty %s house, in case anyone ever comes back." % house)
	return true

func _pay_hearth(candle_id: String) -> bool:
	if int(state["gold"]) < World.HOME_COST:
		return false
	var homes: Dictionary = state.get("homes", {})
	state["gold"] = int(state["gold"]) - World.HOME_COST
	homes[candle_id] = true
	state["homes"] = homes
	return true

## Answers Hester's list of cold hearths by paying for the hearths that her
## offer named, in that order. A hearth already lit, or one the gold no longer
## covers, costs nothing. The answer is recorded even if nothing was paid.
func _light_hearths(candle_ids: PackedStringArray) -> void:
	set_flag(World.HEARTHS_FLAG)
	var lit := []
	for id in candle_ids:
		if World.FAMILIES.has(id) and not state.get("homes", {}).get(id, false) and _pay_hearth(id):
			lit.append(World.FAMILIES[id]["house"])
	if lit.size() == 1:
		add_journal("Hester's people lit the %s hearth for the family coming home." % lit[0])
	elif lit.size() > 1:
		add_journal("Hester's people lit the %s and %s hearths for the families coming home." % [", ".join(lit.slice(0, -1)), lit[-1]])

## Each scholar teaches once.
func learn_skill(scholar_id: String, skill: String) -> void:
	if state["done"].has(scholar_id):
		return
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
		"mark_rules": 2,
		"quick_rules": 2,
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
	# A setup without mark_rules comes from an earlier build. It replays under
	# the mark rules that the player saw.
	if not setup.has("mark_rules"):
		setup = setup.duplicate(true)
		setup["mark_rules"] = 1
	# The same holds for the way Quick combat moves the player's stacks.
	if not setup.has("quick_rules"):
		setup = setup.duplicate(true)
		setup["quick_rules"] = 1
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
		# A camp that guarded a site leaves the site to Saltmere.
		var site := Materials.guarded_site(o)
		if not site.is_empty() and not claim_site(site["id"]).is_empty():
			result["claimed"] = site["id"]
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
		# A spell card seen in the lost battle stays seen.
		var seen = state["hero"].get(Progression.SEEN_SPELLS)
		state = _from_json(JSON.parse_string(cp))
		_state_replaced()
		state["battles_lost"] = lost_count
		if seen is Array:
			state["hero"][Progression.SEEN_SPELLS] = seen
		# Older saves have no transfer preference. Leave their garrison intact.
		result["reinforced"] = Town.call_reinforcements(state) if state["town"].get("auto_send", false) else {}
		state["battle"] = {}
		result["story"] = "defeat_hint_" + id if World.STORY.has("defeat_hint_" + id) else "defeat_hint_default"
	save()
	changed.emit()
	return result
