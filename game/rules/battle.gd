class_name Battle
extends RefCounted
## Deterministic hex battle rules. No nodes, no animation.
##
## The view sends commands with apply(). Each call appends plain dictionaries to
## `events` and lines to `log_lines`. Given the same setup, seed and commands,
## the rules produce the same events, so playback speed and skipped animations
## cannot change a result. Saving the setup and the command list is enough to
## rebuild a battle exactly after Android stops the app mid-fight.

const PLACEMENT := {
	1: [3], 2: [2, 4], 3: [1, 3, 5], 4: [0, 2, 4, 6], 5: [0, 1, 3, 5, 6],
	6: [0, 1, 2, 4, 5, 6], 7: [0, 1, 2, 3, 4, 5, 6],
}
const DEFEND_FACTOR := 0.7
const WARD_FACTOR := 0.6
const LUCK_CHANCE_PER_POINT := 0.08
const MORALE_CHANCE_PER_POINT := 0.08
## The moths need cover while the slowest guards cross the field.
const PROTECT_WARD_ROUNDS := 4

var stacks: Array = []
var obstacles := {}
var round_no := 0
var queue: Array = []
var waited: Array = []
var waited_this_round := {}
var bonus_used := {}
var active_id := -1
var rng := RandomNumberGenerator.new()
var hero := {}
var enemy_bonus := {"atk": 0, "def": 0}
var hero_cast_round := 0
var events: Array = []
var log_lines: Array = []
var outcome := ""
var commands: Array = []
var auto_player := false
var protect_type := ""
var setup_data := {}
## Whether a counter-strike leaves Glimmer's mark in place. Under
## `mark_rules` 1, which earlier builds used, a counter-strike spends the mark.
var counter_keeps_mark := true
## How Quick combat moves the player's melee stacks. Under `quick_rules` 1,
## which earlier builds used, a stack with no enemy in reach walks as far
## toward the enemy as it can, even into the reach of every enemy at once.
var quick_rules := 2

# --- Setup ---------------------------------------------------------------

## `data` keys: player (Array of {type, count}), enemy (same), hero (Dictionary),
## seed (int), obstacles (int count), enemy_bonus ({atk, def}), protect (type key),
## mark_rules (int, 2 if absent), quick_rules (int, 2 if absent).
func setup(data: Dictionary) -> void:
	setup_data = data.duplicate(true)
	counter_keeps_mark = int(data.get("mark_rules", 2)) >= 2
	quick_rules = int(data.get("quick_rules", 2))
	rng.seed = int(data.get("seed", 1))
	hero = data.get("hero", {}).duplicate(true)
	for k in ["attack", "defense", "power", "mana", "luck", "morale", "archery"]:
		if not hero.has(k):
			hero[k] = 0
	if not hero.has("spells"):
		hero["spells"] = []
	enemy_bonus = data.get("enemy_bonus", {"atk": 0, "def": 0})
	protect_type = data.get("protect", "")
	_place(data.get("player", []), "player", 0)
	_place(data.get("enemy", []), "enemy", Hex.COLS - 1)
	_make_obstacles(int(data.get("obstacles", 4)))
	for st in stacks:
		if st["type"] == protect_type and st["side"] == "player":
			st["ward"] = PROTECT_WARD_ROUNDS

func _place(army: Array, side: String, col: int) -> void:
	var rows: Array = PLACEMENT[clampi(army.size(), 1, 7)]
	for i in range(mini(army.size(), 7)):
		var a: Dictionary = army[i]
		var t := Creatures.t(a["type"])
		stacks.append({
			"id": stacks.size(), "side": side, "type": a["type"],
			"count": int(a["count"]), "start_count": int(a["count"]), "top_hp": t["hp"],
			"pos": Vector2i(col, rows[i]), "reaction": true, "defending": false,
			"marked": false, "shots": t["shots"], "haste": 0, "slowed": 0, "ward": 0,
		})

func _make_obstacles(n: int) -> void:
	var tries := 0
	while obstacles.size() < n and tries < 200:
		tries += 1
		var c := Vector2i(rng.randi_range(3, Hex.COLS - 4), rng.randi_range(0, Hex.ROWS - 1))
		if obstacles.has(c):
			continue
		obstacles[c] = true
		# Keep the field open: every stack must still be able to reach the far side.
		if not _field_connected():
			obstacles.erase(c)

func _field_connected() -> bool:
	var start := Vector2i(0, 3)
	var all := Hex.reachable(start, 99, obstacles, false)
	for r in range(Hex.ROWS):
		if not all.has(Vector2i(Hex.COLS - 1, r)) or not all.has(Vector2i(0, r)):
			return false
	return true

## Rebuilds a battle from saved setup data and the list of player commands.
static func replay(data: Dictionary, cmds: Array) -> Battle:
	var b := Battle.new()
	b.setup(data)
	b.start()
	for c in cmds:
		b.apply(c)
	return b

func start() -> void:
	_log("The battle begins.")
	advance()

# --- Queries -------------------------------------------------------------

func stack_by_id(id: int) -> Dictionary:
	return stacks[id] if id >= 0 and id < stacks.size() else {}

func active() -> Dictionary:
	return stack_by_id(active_id)

func alive(s: Dictionary) -> bool:
	return s.get("count", 0) > 0

func side_alive(side: String) -> Array:
	var out := []
	for s in stacks:
		if s["side"] == side and alive(s):
			out.append(s)
	return out

func stack_at(c: Vector2i) -> Dictionary:
	for s in stacks:
		if alive(s) and s["pos"] == c:
			return s
	return {}

func speed(s: Dictionary) -> int:
	var v: int = Creatures.t(s["type"])["speed"]
	if s["haste"] > 0:
		v += 3
	if s["slowed"] > 0:
		v -= 2
	return maxi(1, v)

func is_flyer(s: Dictionary) -> bool:
	return Creatures.has_trait(s["type"], "flyer")

func blocked_for(s: Dictionary) -> Dictionary:
	var b := obstacles.duplicate()
	for o in stacks:
		if alive(o) and o["id"] != s["id"]:
			b[o["pos"]] = true
	return b

func reach(s: Dictionary) -> Dictionary:
	return Hex.reachable(s["pos"], speed(s), blocked_for(s), is_flyer(s))

func path_for(s: Dictionary, to: Vector2i) -> Array:
	if is_flyer(s):
		return [s["pos"], to]
	return Hex.path(s["pos"], to, blocked_for(s), false)

func enemies_of(s: Dictionary) -> Array:
	return side_alive("enemy" if s["side"] == "player" else "player")

func can_shoot(s: Dictionary) -> bool:
	if s["shots"] <= 0:
		return false
	for e in enemies_of(s):
		if Hex.adjacent(e["pos"], s["pos"]):
			return false
	return true

func total_hp(s: Dictionary) -> int:
	if s["count"] <= 0:
		return 0
	return (s["count"] - 1) * Creatures.t(s["type"])["hp"] + s["top_hp"]

# --- Damage --------------------------------------------------------------

func _attack_stat(s: Dictionary) -> int:
	var v: int = Creatures.t(s["type"])["atk"]
	return v + (int(hero["attack"]) if s["side"] == "player" else int(enemy_bonus.get("atk", 0)))

func _defense_stat(s: Dictionary) -> int:
	var v: int = Creatures.t(s["type"])["def"]
	return v + (int(hero["defense"]) if s["side"] == "player" else int(enemy_bonus.get("def", 0)))

## Multiplier from every fixed modifier. `kind` is melee, ranged or retaliate.
func _multiplier(att: Dictionary, def: Dictionary, kind: String) -> float:
	var a := _attack_stat(att)
	# Glimmer's mark waits for an attack the player chooses. A counter-strike
	# meets the full defence.
	var d := 0 if def["marked"] and (kind != "retaliate" or not counter_keeps_mark) else _defense_stat(def)
	var m: float
	if a >= d:
		m = minf(3.0, 1.0 + 0.05 * (a - d))
	else:
		m = maxf(0.3, 1.0 - 0.025 * (d - a))
	var at := Creatures.t(att["type"])
	if at["shots"] > 0 and kind != "ranged":
		m *= 0.5
	if kind == "ranged" and att["side"] == "player" and int(hero["archery"]) > 0:
		m *= 1.0 + 0.2 * int(hero["archery"])
	if Creatures.has_trait(att["type"], "flank") and Creatures.t(def["type"])["shots"] > 0:
		m *= 1.25
	if def["defending"]:
		m *= DEFEND_FACTOR
	if def["ward"] > 0:
		m *= WARD_FACTOR
	return m

func damage_range(att: Dictionary, def: Dictionary, kind: String) -> Vector2i:
	var t := Creatures.t(att["type"])
	var m := _multiplier(att, def, kind)
	return Vector2i(maxi(1, int(att["count"] * t["dmin"] * m)), maxi(1, int(att["count"] * t["dmax"] * m)))

## Creatures that `dmg` points of damage would kill in stack `s`.
func kills_for(s: Dictionary, dmg: int) -> int:
	var hp: int = Creatures.t(s["type"])["hp"]
	var left := total_hp(s) - dmg
	if left <= 0:
		return s["count"]
	return s["count"] - int(ceil(float(left) / hp))

## Preview of an attack before the player confirms it.
## Returns kills on the target, then the counter-strike range on the attacker.
func preview(att_id: int, target_id: int, from: Vector2i, kind: String) -> Dictionary:
	var att := stack_by_id(att_id).duplicate()
	var def := stack_by_id(target_id).duplicate()
	var out := {"kmin": 0, "kmax": 0, "rmin": 0, "rmax": 0}
	att["pos"] = from
	var dr := damage_range(att, def, kind)
	out["dmin"] = dr.x
	out["dmax"] = dr.y
	out["kmin"] = kills_for(def, dr.x)
	out["kmax"] = kills_for(def, dr.y)
	if kind == "melee" and (def["reaction"] or _steadfast(def)):
		# Worst case for the attacker: the target lost the fewest creatures.
		var worst := def.duplicate()
		_apply_damage_to(worst, dr.x)
		var best := def.duplicate()
		_apply_damage_to(best, dr.y)
		if alive(worst):
			out["rmax"] = kills_for(att, damage_range(worst, att, "retaliate").y)
		if alive(best):
			out["rmin"] = kills_for(att, damage_range(best, att, "retaliate").x)
	return out

func _apply_damage_to(s: Dictionary, dmg: int) -> int:
	var hp: int = Creatures.t(s["type"])["hp"]
	var before: int = s["count"]
	var left := total_hp(s) - dmg
	if left <= 0:
		s["count"] = 0
		s["top_hp"] = 0
	else:
		s["count"] = int(ceil(float(left) / hp))
		s["top_hp"] = left - (s["count"] - 1) * hp
	return before - s["count"]

# --- Commands ------------------------------------------------------------

## Applies one player command. Returns false and changes nothing if it is not legal now.
## Commands use plain arrays for cells so that they survive a JSON save.
func apply(cmd: Dictionary) -> bool:
	if outcome != "":
		return false
	var s := active()
	if s.is_empty() or (s["side"] != "player" and not cmd.get("t") == "auto"):
		return false
	var ok := false
	match cmd.get("t", ""):
		"move":
			var to := _cell(cmd["to"])
			if reach(s).has(to) and to != s["pos"]:
				_do_move(s, to)
				_end_turn(s, true)
				ok = true
		"attack":
			var target := stack_by_id(int(cmd["target"]))
			var from := _cell(cmd["from"])
			if _legal_melee(s, target, from):
				if _do_move(s, from):
					_melee(s, target)
				_end_turn(s, true)
				ok = true
		"shoot":
			var target := stack_by_id(int(cmd["target"]))
			if can_shoot(s) and alive(target) and target["side"] != s["side"]:
				_shoot(s, target)
				_end_turn(s, true)
				ok = true
		"wait":
			if not waited_this_round.has(s["id"]):
				waited_this_round[s["id"]] = true
				waited.push_front(s["id"])
				_log("%s %s." % [_who(s), _agree(s["count"], "waits", "wait")])
				_record({"t": "wait", "id": s["id"]})
				active_id = -1
				ok = true
		"defend":
			s["defending"] = true
			_log("%s %s and will take 30%% less damage." % [_who(s), _agree(s["count"], "braces", "brace")])
			_record({"t": "defend", "id": s["id"]})
			_end_turn(s, false)
			ok = true
		"spell":
			ok = _cast(String(cmd["spell"]), int(cmd.get("target", -1)))
		"auto":
			auto_player = true
			_log("Quick combat: the army fights on its own.")
			ok = true
	if ok:
		commands.append(cmd.duplicate(true))
		advance()
	return ok

func _cell(v) -> Vector2i:
	if v is Vector2i:
		return v
	return Vector2i(int(v[0]), int(v[1]))

func _legal_melee(s: Dictionary, target: Dictionary, from: Vector2i) -> bool:
	if not alive(target) or target["side"] == s["side"]:
		return false
	if not Hex.adjacent(from, target["pos"]):
		return false
	return from == s["pos"] or reach(s).has(from)

func can_cast(spell: String) -> bool:
	if hero_cast_round == round_no or not spell in hero["spells"]:
		return false
	return int(hero["mana"]) >= int(Creatures.SPELLS[spell]["cost"])

## True if `spell` may target stack `target_id`. A spell for all enemies ignores
## the target. Every targeted spell needs a living stack, so Mend cannot raise a
## stack whose hex another stack may now hold, and Mend needs a wounded stack.
func spell_target_ok(spell: String, target_id: int) -> bool:
	var target := stack_by_id(target_id)
	match Creatures.SPELLS[spell]["target"]:
		"all_enemies", "none":
			return true
		"enemy":
			return alive(target) and target["side"] == "enemy"
		"ally":
			if not alive(target) or target["side"] != "player":
				return false
			return spell != "mend" or mend_result(target)["heal"] > 0
	return false

## A repeated mark wastes mana and a short ward can replace a longer one.
## Keep old commands replayable, but never offer these targets for a new cast.
func spell_would_help(spell: String, target_id: int) -> bool:
	if not spell_target_ok(spell, target_id):
		return false
	match spell:
		"glimmer": return not stack_by_id(target_id)["marked"]
		"ward": return stack_by_id(target_id)["ward"] < 2
	return true

## True if at least one stack could benefit, regardless of the hero's mana.
func spell_has_target(spell: String) -> bool:
	if Creatures.SPELLS[spell]["target"] in ["all_enemies", "none"]:
		return true
	for s in stacks:
		if spell_would_help(spell, s["id"]):
			return true
	return false

## Health that Mend would restore to `s` and the creatures that would stand again.
func mend_result(s: Dictionary) -> Dictionary:
	var hp: int = Creatures.t(s["type"])["hp"]
	var amount := Creatures.spell_amount("mend", int(hero["power"]))
	var total := mini(int(s["start_count"]) * hp, total_hp(s) + amount)
	return {"heal": total - total_hp(s), "back": int(ceil(float(total) / hp)) - int(s["count"])}

## The exact result of a damage spell before it is cast, one entry per stack hit:
## {id, before, dmg, kills, count}. Spell damage has no random part.
func spell_forecast(spell: String, target_id: int) -> Array:
	var amount := Creatures.spell_amount(spell, int(hero["power"]))
	var targets := []
	match spell:
		"ember":
			if spell_target_ok(spell, target_id):
				targets.append(stack_by_id(target_id))
		"starfall":
			targets = side_alive("enemy")
	var out := []
	for t in targets:
		var dmg := _spell_damage_amount(t, amount)
		var k := kills_for(t, dmg)
		out.append({"id": t["id"], "before": t["count"], "dmg": dmg, "kills": k, "count": t["count"] - k})
	return out

func _spell_damage_amount(target: Dictionary, amount: int) -> int:
	if Creatures.has_trait(target["type"], "ward"):
		return int(amount / 2.0)
	return amount

func _cast(spell: String, target_id: int) -> bool:
	if not can_cast(spell) or not spell_target_ok(spell, target_id):
		return false
	var info: Dictionary = Creatures.SPELLS[spell]
	var target := stack_by_id(target_id)
	hero["mana"] = int(hero["mana"]) - int(info["cost"])
	hero_cast_round = round_no
	var power := int(hero["power"])
	var amount := Creatures.spell_amount(spell, power)
	var ev := {"t": "spell", "spell": spell, "target": target_id, "amount": amount, "hits": []}
	match spell:
		"glimmer":
			target["marked"] = true
			_log("Glimmer marks %s. The next allied attack ignores %s defence." % [_who(target), _agree(target["count"], "its", "their")])
		"ember":
			ev["hits"].append(_spell_damage(info["name"], target, amount))
		"starfall":
			for e in side_alive("enemy"):
				ev["hits"].append(_spell_damage(info["name"], e, amount))
		"mend":
			var who := _who(target)
			var gain := mend_result(target)
			var hp: int = Creatures.t(target["type"])["hp"]
			var total: int = total_hp(target) + int(gain["heal"])
			target["count"] = int(ceil(float(total) / hp))
			target["top_hp"] = total - (target["count"] - 1) * hp
			var line := "Mend restores %d health to %s." % [gain["heal"], who]
			if gain["back"] > 0:
				line += " %d %s again." % [gain["back"], _agree(gain["back"], "stands", "stand")]
			_log(line)
			ev["count"] = target["count"]
		"ward":
			target["ward"] = 2
			_log("Lantern Ward shields %s for 2 rounds." % _who(target))
		"haste":
			target["haste"] = 2
			_log("Tailwind speeds %s for 2 rounds." % _who(target))
	_record(ev)
	_check_outcome()
	return true

func _spell_damage(spell_name: String, target: Dictionary, amount: int) -> Dictionary:
	var dmg := _spell_damage_amount(target, amount)
	var before: int = target["count"]
	var who := _who(target)
	var k := _apply_damage_to(target, dmg)
	_log("%s hits %s for %d damage. %s" % [spell_name, who, dmg, _casualties(before, k)])
	if not alive(target):
		_record({"t": "death", "id": target["id"]})
	return {"id": target["id"], "dmg": dmg, "kills": k, "count": target["count"]}

# --- Actions -------------------------------------------------------------

## Moves `s` to `to`. Moving never provokes a strike in this adventure.
## Returns false if `s` could not move.
func _do_move(s: Dictionary, to: Vector2i) -> bool:
	if to == s["pos"]:
		return true
	var path := path_for(s, to)
	if path.is_empty():
		return false
	_record({"t": "move", "id": s["id"], "path": path})
	s["pos"] = to
	return true

func _melee(att: Dictionary, def: Dictionary) -> void:
	_strike(att, def, "melee")
	# The only reaction in this adventure: one strike back after a melee attack.
	# A steadfast stack strikes back after every melee attack in the round.
	if alive(def) and alive(att) and (def["reaction"] or _steadfast(def)):
		def["reaction"] = false
		_strike(def, att, "retaliate")

func _steadfast(s: Dictionary) -> bool:
	return Creatures.has_trait(s["type"], "steadfast")

func _shoot(att: Dictionary, def: Dictionary) -> void:
	att["shots"] -= 1
	_strike(att, def, "ranged")

func _strike(att: Dictionary, def: Dictionary, kind: String) -> void:
	# The log names both stacks by their counts before this blow lands.
	var actor := _who(att)
	var att_before: int = att["count"]
	var target := _who(def)
	var def_before: int = def["count"]
	var dr := damage_range(att, def, kind)
	var dmg := rng.randi_range(dr.x, dr.y)
	var lucky := false
	if att["side"] == "player" and int(hero["luck"]) > 0:
		if rng.randf() < LUCK_CHANCE_PER_POINT * int(hero["luck"]):
			dmg *= 2
			lucky = true
	var pierced: bool = def["marked"] and att["side"] != def["side"] \
			and (kind != "retaliate" or not counter_keeps_mark)
	if pierced:
		def["marked"] = false
	var kills := _apply_damage_to(def, dmg)
	var drained := 0
	if Creatures.has_trait(att["type"], "drain") and alive(att):
		var hp: int = Creatures.t(att["type"])["hp"]
		var cap: int = att["start_count"] * hp
		var total := mini(cap, total_hp(att) + int(dmg / 2.0))
		var before: int = att["count"]
		att["count"] = int(ceil(float(total) / hp))
		att["top_hp"] = total - (att["count"] - 1) * hp
		drained = att["count"] - before
	if Creatures.has_trait(att["type"], "slow") and alive(def):
		def["slowed"] = 2
	var verbs: Array = {"melee": ["attacks", "attack"], "ranged": ["shoots", "shoot"],
		"retaliate": ["strikes back at", "strike back at"]}[kind]
	var line := "%s %s %s for %d damage. %s" % [actor, _agree(att_before, verbs[0], verbs[1]), target, dmg, _casualties(def_before, kills)]
	if lucky:
		line = "Lucky strike! Double damage. " + line
	if pierced:
		line += " Glimmer pierced %s armour." % _agree(def_before, "its", "their")
	if drained > 0:
		line += " %d %s to the swarm." % [drained, _agree(drained, "returns", "return")]
	_log(line)
	_record({"t": "attack", "id": att["id"], "target": def["id"], "kind": kind,
		"dmg": dmg, "kills": kills, "lucky": lucky, "count": def["count"], "self_count": att["count"]})
	if not alive(def):
		_record({"t": "death", "id": def["id"]})
	_check_outcome()

# --- Turn flow -----------------------------------------------------------

func _new_round() -> void:
	round_no += 1
	queue.clear()
	waited.clear()
	waited_this_round.clear()
	var alive_list := []
	for s in stacks:
		if alive(s):
			s["reaction"] = true
			for k in ["haste", "slowed", "ward"]:
				if s[k] > 0 and round_no > 1:
					s[k] -= 1
			alive_list.append(s)
	alive_list.sort_custom(func(a, b):
		var sa := speed(a)
		var sb := speed(b)
		if sa != sb:
			return sa > sb
		if a["side"] != b["side"]:
			return a["side"] == "player"
		return a["id"] < b["id"])
	for s in alive_list:
		queue.append(s["id"])
	_log("Round %d." % round_no)
	_record({"t": "round", "n": round_no})

## Turn order for the rest of this round.
func upcoming(limit: int = 10) -> Array:
	var out := []
	if active_id >= 0:
		out.append(active_id)
	for id in queue + waited:
		if alive(stack_by_id(id)):
			out.append(id)
	return out.slice(0, limit)

## The next turn of each living stack, for the order bar: the rest of this
## round, then the stacks that have already acted, in the order that the next
## round gives them.
func turn_order(limit: int = 10) -> Array:
	var out := upcoming(stacks.size())
	var later := []
	for s in stacks:
		if alive(s) and not out.has(s["id"]):
			later.append(s)
	# The same order as _new_round(), with haste and slow one round shorter.
	var next_speed := func(s: Dictionary) -> int:
		var v: int = Creatures.t(s["type"])["speed"]
		if s["haste"] > 1:
			v += 3
		if s["slowed"] > 1:
			v -= 2
		return maxi(1, v)
	later.sort_custom(func(a, b):
		var sa: int = next_speed.call(a)
		var sb: int = next_speed.call(b)
		if sa != sb:
			return sa > sb
		if a["side"] != b["side"]:
			return a["side"] == "player"
		return a["id"] < b["id"])
	for s in later:
		out.append(s["id"])
	return out.slice(0, limit)

func _next_turn() -> void:
	while outcome == "":
		if queue.is_empty():
			if waited.is_empty():
				_new_round()
				continue
			active_id = waited.pop_front()
		else:
			active_id = queue.pop_front()
		var s := active()
		if alive(s):
			s["defending"] = false
			_record({"t": "turn", "id": active_id})
			return

func _end_turn(s: Dictionary, may_rally: bool) -> void:
	_check_outcome()
	if outcome != "":
		return
	if may_rally and alive(s) and s["side"] == "player" and int(hero["morale"]) > 0:
		if bonus_used.get(s["id"], 0) != round_no:
			if rng.randf() < MORALE_CHANCE_PER_POINT * int(hero["morale"]):
				bonus_used[s["id"]] = round_no
				_log("High morale! %s %s again." % [_who(s), _agree(s["count"], "acts", "act")])
				_record({"t": "morale", "id": s["id"]})
				_record({"t": "turn", "id": s["id"]})
				return
	active_id = -1

## Runs enemy turns (and player turns in quick combat) until the player must decide.
func advance() -> void:
	var guard := 0
	while outcome == "" and guard < 2000:
		guard += 1
		if active_id == -1:
			_next_turn()
			if outcome != "":
				break
		var s := active()
		if s["side"] == "player" and not auto_player:
			return
		_ai_turn(s)

func _check_outcome() -> void:
	if outcome != "":
		return
	if protect_type != "":
		for s in stacks:
			if s["type"] == protect_type and s["side"] == "player" and not alive(s):
				outcome = "lose"
	if side_alive("enemy").is_empty():
		outcome = "win"
	elif side_alive("player").is_empty():
		outcome = "lose"
	if outcome != "":
		active_id = -1
		_log("Victory!" if outcome == "win" else "The army falls back.")
		_record({"t": "end", "outcome": outcome})

# --- AI ------------------------------------------------------------------

func _value(s: Dictionary, dmg: float) -> float:
	var t := Creatures.t(s["type"])
	var killed := minf(dmg, float(total_hp(s)))
	return killed / t["hp"] * (1.0 + t["tier"]) + (5.0 if dmg >= total_hp(s) else 0.0)

func _avg(dr: Vector2i) -> float:
	return (dr.x + dr.y) / 2.0

func _ai_turn(s: Dictionary) -> void:
	if s["side"] == "player" and auto_player:
		_ai_cast()
		if outcome != "":
			return
	# The stack the player must protect holds back in quick combat.
	if s["side"] == "player" and s["type"] == protect_type:
		s["defending"] = true
		_record({"t": "defend", "id": s["id"]})
		_end_turn(s, false)
		return
	var foes := enemies_of(s)
	if foes.is_empty():
		_check_outcome()
		return
	if can_shoot(s):
		var best: Dictionary = {}
		var best_v := -1.0
		for f in foes:
			var v := _value(f, _avg(damage_range(s, f, "ranged")))
			if v > best_v:
				best_v = v
				best = f
		_shoot(s, best)
		_end_turn(s, true)
		return
	var r := reach(s)
	var best_cell := Vector2i(-1, -1)
	var best_target: Dictionary = {}
	var best_score := -INF
	for f in foes:
		for c in Hex.neighbors(f["pos"]):
			if not r.has(c):
				continue
			var gain := _value(f, _avg(damage_range(s, f, "melee")))
			var risk := 0.0
			if f["reaction"] or _steadfast(f):
				risk = 0.5 * _value(s, _avg(damage_range(f, s, "retaliate")))
			var score: float = gain - risk - 0.01 * r[c]
			if score > best_score:
				best_score = score
				best_cell = c
				best_target = f
	if not best_target.is_empty():
		if _do_move(s, best_cell):
			_melee(s, best_target)
		_end_turn(s, true)
		return
	# Nobody in reach: close the distance, or hold if already as close as possible.
	var goal_cell: Vector2i = s["pos"]
	if s["side"] == "player" and auto_player and quick_rules >= 2:
		goal_cell = _quick_approach(s, r, foes)
	else:
		var goal_d := 999
		for c in r:
			for f in foes:
				var d := Hex.distance(c, f["pos"])
				if d < goal_d or (d == goal_d and c == s["pos"]):
					goal_d = d
					goal_cell = c
	if goal_cell == s["pos"]:
		s["defending"] = true
		_log("%s %s ground." % [_who(s), _agree(s["count"], "holds its", "hold their")])
		_record({"t": "defend", "id": s["id"]})
	else:
		_do_move(s, goal_cell)
	_end_turn(s, true)

## The rounds in which Quick combat keeps a player's melee stack out of
## the enemy's reach while it closes in. Later it walks straight on, so no
## battle can stall.
const QUICK_WARY_ROUNDS := 3

## Where a player's melee stack in Quick combat goes when no enemy is in
## reach. In the first QUICK_WARY_ROUNDS it goes as close to the enemy as it
## can without standing where an enemy melee stack could strike it next turn,
## so a fast stack waits for the enemy to come and does not meet every enemy
## alone. If no such cell is closer, it goes as close as it can. Closeness
## counts the steps around obstacles and other stacks, so a stack that a
## wall separates from the enemy walks round it and does not hold forever.
func _quick_approach(s: Dictionary, r: Dictionary, foes: Array) -> Vector2i:
	var struck := {}
	if round_no <= QUICK_WARY_ROUNDS:
		for f in foes:
			if can_shoot(f):
				continue
			var fr := reach(f)
			fr[f["pos"]] = 0
			for c in fr:
				for n in Hex.neighbors(c):
					struck[n] = true
	# Steps from each enemy to every cell, round what blocks this stack.
	var walks: Array = []
	var blocked := blocked_for(s)
	for f in foes:
		walks.append(Hex.reachable(f["pos"], 99, blocked, false))
	var best: Vector2i = s["pos"]
	var best_key := _approach_key(s, best, foes, walks, struck)
	for c in r:
		var key := _approach_key(s, c, foes, walks, struck)
		if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
			best_key = key
			best = c
	return best

## (1 if an enemy could strike `c` next turn, else 0; steps to the nearest
## enemy). A flyer counts straight steps. A cell that no walk reaches counts
## its straight steps plus 100.
func _approach_key(s: Dictionary, c: Vector2i, foes: Array, walks: Array, struck: Dictionary) -> Vector2i:
	var d := 9999
	for i in foes.size():
		var straight := Hex.distance(c, foes[i]["pos"])
		if is_flyer(s):
			d = mini(d, straight)
		else:
			d = mini(d, int(walks[i].get(c, 100 + straight)))
	return Vector2i(1 if struck.has(c) else 0, d)

## Quick combat casts once a round. A Guardian starts with support spells
## only, so it can shield allies or mark a target when direct damage is unavailable.
func _ai_cast() -> void:
	var targets := side_alive("enemy")
	if targets.is_empty():
		return
	for spell in ["starfall", "ember"]:
		if can_cast(spell):
			targets.sort_custom(func(a, b): return total_hp(a) > total_hp(b))
			_cast(spell, targets[0]["id"])
			return
	if can_cast("ward"):
		# Shield the stack the player must protect first, then the largest stack.
		var best: Dictionary = {}
		for s in side_alive("player"):
			if s["ward"] > 0:
				continue
			if s["type"] == protect_type:
				best = s
				break
			if best.is_empty() or total_hp(s) > total_hp(best):
				best = s
		if not best.is_empty():
			_cast("ward", best["id"])
			return
	if can_cast("glimmer"):
		# Weight armour by health so a nearly defeated enemy rarely takes the mark.
		targets.sort_custom(func(a, b): return _defense_stat(a) * total_hp(a) > _defense_stat(b) * total_hp(b))
		for t in targets:
			if not t["marked"]:
				_cast("glimmer", t["id"])
				return

# --- Results -------------------------------------------------------------

func losses(side: String) -> Dictionary:
	var out := {}
	for s in stacks:
		if s["side"] == side:
			var lost: int = s["start_count"] - s["count"]
			if lost > 0:
				out[s["type"]] = out.get(s["type"], 0) + lost
	return out

func experience() -> int:
	var xp := 0
	for s in stacks:
		if s["side"] == "enemy":
			xp += (s["start_count"] - s["count"]) * Creatures.t(s["type"])["hp"]
	return xp

func survivors() -> Array:
	var out := []
	for s in stacks:
		if s["side"] == "player" and s["count"] > 0 and s["type"] != "moth_swarm":
			out.append({"type": s["type"], "count": s["count"]})
	return out

## The stack as the log names it, by its current count.
func _who(s: Dictionary) -> String:
	return Creatures.group_text(s["type"], s["count"])

## `one` for a count of 1, `many` otherwise, so a verb agrees with its stack.
static func _agree(count: int, one: String, many: String) -> String:
	return one if count == 1 else many

## What a hit did to a stack of `before` creatures, as one short sentence.
static func _casualties(before: int, kills: int) -> String:
	if kills <= 0:
		return "It survives." if before == 1 else "None fall."
	if kills >= before:
		if before <= 2:
			return "It falls." if before == 1 else "Both fall."
		return "All %d fall." % before
	return "%d %s, %d %s." % [kills, _agree(kills, "falls", "fall"), before - kills, _agree(before - kills, "remains", "remain")]

## A single spell can write several lines. A silent turn writes none.
## Playback uses this count to reveal each result when its effect lands.
func _record(event: Dictionary) -> void:
	event["log_end"] = log_lines.size()
	events.append(event)

func _log(line: String) -> void:
	log_lines.append(line)
