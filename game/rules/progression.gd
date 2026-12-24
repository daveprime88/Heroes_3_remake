class_name Progression
extends RefCounted
## Hero classes, levels and level-up choices. Pure functions over the save dictionary.

# Experience needed to reach each level. Index 0 is level 1.
const LEVEL_XP := [0, 60, 160, 300, 480, 720, 1000, 1400]

const CLASSES := {
	"guardian": {
		"title": "Guardian", "name": "Wren",
		"blurb": "A harbour captain with a steady shield arm. Her troops hit harder and hold longer. She still casts.",
		"base": {"attack": 2, "defense": 2, "power": 1, "knowledge": 1},
		"spells": ["glimmer", "ward"],
		"skills": {"leadership": 1},
		"army": [{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 7}, {"type": "hillrunner", "count": 2}],
		"bias": ["attack", "defense", "leadership", "archery", "fortune"],
		"speciality": "army",
	},
	"spellcaster": {
		"title": "Spellcaster", "name": "Thea",
		"blurb": "A lamplighter who reads the stars. Her spells are strong from the first fight. Her troops are fewer.",
		"base": {"attack": 0, "defense": 1, "power": 2, "knowledge": 2},
		"spells": ["glimmer", "ember"],
		"skills": {},
		"army": [{"type": "quay_guard", "count": 11}, {"type": "briar_scout", "count": 6}, {"type": "hillrunner", "count": 1}],
		"bias": ["power", "knowledge", "spell", "fortune", "logistics"],
		"speciality": "magic",
	},
}

# Every upgrade states what it changes in the next fight or on the next day.
const UPGRADES := {
	"attack": {"name": "+1 Attack", "text": "Every stack deals about 5% more damage."},
	"defense": {"name": "+1 Defence", "text": "Every stack takes about 3% less damage."},
	"power": {"name": "+1 Power", "text": "Ember Bolt +8 damage, Mend +7 health, Starfall +5 damage."},
	"knowledge": {"name": "+1 Knowledge", "text": "+10 maximum mana. That is about two more spells per fight."},
	"leadership": {"name": "Leadership", "text": "+1 morale. Each stack has an 8% higher chance to act twice in a round."},
	"fortune": {"name": "Fortune", "text": "+1 luck. Each attack has an 8% higher chance to deal double damage."},
	"archery": {"name": "Archery", "text": "Briar Scouts and other shooters deal 20% more damage."},
	"logistics": {"name": "Logistics", "text": "+8 movement each day. Travel up to 4 more road tiles."},
	"spell:mend": {"name": "Learn Mend", "text": "Heal a stack in battle and bring fallen creatures back."},
	"spell:haste": {"name": "Learn Tailwind", "text": "Move up to 3 extra hexes now. Gain 3 speed for the next turn order."},
	"spell:ember": {"name": "Learn Ember Bolt", "text": "A direct damage spell for one enemy stack."},
	"spell:ward": {"name": "Learn Lantern Ward", "text": "A stack takes 40% less damage for 2 rounds."},
	"spell:starfall": {"name": "Learn Starfall", "text": "Damage every enemy stack at once."},
}

const SKILL_CAP := 3

static func level_for_xp(xp: int) -> int:
	var lvl := 1
	for i in range(LEVEL_XP.size()):
		if xp >= LEVEL_XP[i]:
			lvl = i + 1
	return lvl

static func xp_to_next(xp: int) -> int:
	var lvl := level_for_xp(xp)
	if lvl >= LEVEL_XP.size():
		return 0
	return LEVEL_XP[lvl] - xp

## Derived hero stats from the base class, the level picks, skills and town.
static func stats(state: Dictionary) -> Dictionary:
	var h: Dictionary = state["hero"]
	var cls: Dictionary = CLASSES[h["class"]]
	var s := {"attack": 0, "defense": 0, "power": 0, "knowledge": 0,
		"leadership": 0, "fortune": 0, "archery": 0, "logistics": 0, "spells": []}
	for k in cls["base"]:
		s[k] = cls["base"][k]
	for k in cls["skills"]:
		s[k] += cls["skills"][k]
	for sp in cls["spells"]:
		s["spells"].append(sp)
	for p in h.get("picks", []):
		_apply_upgrade(s, String(p["pick"]))
	for sp in state.get("town", {}).get("spells", []) + h.get("learned", []):
		if not sp in s["spells"]:
			s["spells"].append(sp)
	for k in h.get("skills_taught", {}):
		s[k] += int(h["skills_taught"][k])
	for a in h.get("artifacts", []):
		for k in ARTIFACTS[a]["bonus"]:
			s[k] += ARTIFACTS[a]["bonus"][k]
	var town_built: Dictionary = state.get("town", {}).get("built", {})
	if town_built.has("forge"):
		s["attack"] += 1
	var companion: String = state.get("companion", "")
	if companion == "bram":
		s["defense"] += 1
	if companion == "odile":
		s["logistics"] += 1
	s["morale"] = s["leadership"] + (1 if town_built.has("inn") else 0) + (1 if companion != "" else 0)
	s["luck"] = s["fortune"]
	s["max_mana"] = 10 * s["knowledge"]
	s["max_mp"] = 36 + 8 * s["logistics"]
	return s

static func _apply_upgrade(s: Dictionary, key: String) -> void:
	if key.begins_with("spell:"):
		var sp: String = key.substr(6)
		if not sp in s["spells"]:
			s["spells"].append(sp)
	elif s.has(key):
		s[key] += 1

const ARTIFACTS := {
	"compass": {"name": "Tide Compass", "bonus": {"fortune": 1, "logistics": 1}},
	"cloak": {"name": "Fogwoven Cloak", "bonus": {"defense": 2}},
	"lamp": {"name": "Lamplighter's Hook", "bonus": {"power": 1, "knowledge": 1}},
}

## Army, luck and travel upgrades. Spells, Power and Knowledge are magic.
const ARMY_KEYS := ["attack", "defense", "leadership", "fortune", "archery", "logistics"]
const SKILL_KEYS := ["leadership", "fortune", "archery", "logistics"]
# Power only matters to a hero who knows one of these spells.
const POWER_SPELLS := ["ember", "mend", "starfall"]

## "magic" for a spell, Power or Knowledge. "army" for combat, luck and travel.
static func lane(key: String) -> String:
	return "army" if key in ARMY_KEYS else "magic"

## "Magic", "Army" or "Travel": the label for an upgrade card.
static func lane_label(key: String) -> String:
	if key == "logistics":
		return "Travel"
	return "Magic" if lane(key) == "magic" else "Army"

## "spell", "power" or "knowledge" for a magic key, or the key itself.
static func _kind(key: String) -> String:
	return "spell" if key.begins_with("spell:") else key

## The two choices offered at a new level: the class speciality first, then
## the other lane. Deterministic for a given seed and save, so reloading
## cannot reroll the offer. The magic offer avoids the kind offered at the
## previous level, and the army offer avoids the previous army upgrade, so
## consecutive levels feel different.
static func offers(state: Dictionary, level: int) -> Array:
	var s := stats(state)
	var cls: Dictionary = CLASSES[state["hero"]["class"]]
	var before: Array = []
	for p in state["hero"].get("picks", []):
		if int(p["level"]) == level - 1:
			before = p["offers"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(state.get("seed", 1)) * 31 + level

	var spells := []
	for key in UPGRADES:
		if key.begins_with("spell:"):
			var sp: String = key.substr(6)
			if not sp in s["spells"] and not (sp == "starfall" and level < 4):
				spells.append(key)
	var kinds := ["knowledge"]
	if not spells.is_empty():
		kinds.push_front("spell")
	for sp in POWER_SPELLS:
		if sp in s["spells"]:
			kinds.append("power")
			break
	var last_kinds := []
	for k in before:
		last_kinds.append(_kind(k))
	var fresh_kinds := kinds.filter(func(k): return not k in last_kinds)
	var kind: String = _weighted(rng, fresh_kinds if not fresh_kinds.is_empty() else kinds, cls["bias"], {"spell": 1})
	# Starfall is the strongest spell, so it turns up more often once it unlocks.
	var magic: String = _weighted(rng, spells, [], {"spell:starfall": 1}) if kind == "spell" else kind

	var army_pool := []
	for key in ARMY_KEYS:
		if key in SKILL_KEYS and int(s[key]) >= SKILL_CAP:
			continue
		army_pool.append(key)
	var fresh_army := army_pool.filter(func(k): return not k in before)
	var army: String = _weighted(rng, fresh_army if not fresh_army.is_empty() else army_pool, cls["bias"])

	return [magic, army] if cls["speciality"] == "magic" else [army, magic]

## Picks one of `keys`. Each key has weight 1, plus 1 if it is in the class
## bias, plus any amount in `extra`.
static func _weighted(rng: RandomNumberGenerator, keys: Array, bias: Array, extra: Dictionary = {}) -> String:
	var weights := []
	var total := 0
	for k in keys:
		var w: int = 1 + (1 if k in bias else 0) + int(extra.get(k, 0))
		weights.append(w)
		total += w
	var roll := rng.randi_range(1, total)
	for i in range(keys.size()):
		roll -= weights[i]
		if roll <= 0:
			return keys[i]
	return keys[-1]

## Number of level-ups the player has earned but not yet chosen.
static func pending_levels(state: Dictionary) -> int:
	var h: Dictionary = state["hero"]
	return level_for_xp(int(h["xp"])) - 1 - h.get("picks", []).size()

## The save key, under "hero", of the spells whose card the player has seen
## in the spellbook.
const SEEN_SPELLS := "seen_spells"

## The spells the hero knows whose card the player has not yet seen in the
## spellbook, in the order of `stats()`. A building, a level-up and a shrine
## all add a spell this way. A save without the seen list marks nothing.
static func unseen_spells(state: Dictionary) -> Array:
	var h = state.get("hero")
	if not h is Dictionary or not h.get(SEEN_SPELLS) is Array:
		return []
	var seen: Array = h[SEEN_SPELLS]
	var out := []
	for sp in stats(state)["spells"]:
		if not sp in seen:
			out.append(sp)
	return out

## Starts the seen list of a new game or of a save from before the list
## existed: every spell the hero knows now counts as seen.
static func start_seen_spells(state: Dictionary) -> void:
	var h = state.get("hero")
	if h is Dictionary and not h.get(SEEN_SPELLS) is Array:
		h[SEEN_SPELLS] = stats(state)["spells"].duplicate()

## Records that the player has seen every spell card, as an open spellbook
## shows all six. Returns true if a spell was new.
static func see_spells(state: Dictionary) -> bool:
	var fresh := unseen_spells(state)
	if fresh.is_empty():
		return false
	state["hero"][SEEN_SPELLS].append_array(fresh)
	return true

static func choose(state: Dictionary, key: String) -> bool:
	if pending_levels(state) <= 0:
		return false
	var h: Dictionary = state["hero"]
	var level: int = h["picks"].size() + 2
	var o := offers(state, level)
	if not key in o:
		return false
	h["picks"].append({"level": level, "offers": o, "pick": key})
	var s := stats(state)
	h["mana"] = mini(int(h["mana"]) + 10, int(s["max_mana"]))
	return true

## Retraining swaps the pick at one level for the other offer at that level.
## It is free in town, so an unhelpful choice never locks the player in.
static func retrain(state: Dictionary, index: int) -> bool:
	var picks: Array = state["hero"]["picks"]
	if index < 0 or index >= picks.size():
		return false
	picks[index]["pick"] = _other_offer(picks[index])
	# Mana above the new maximum would carry a lost Knowledge point into battle.
	var h: Dictionary = state["hero"]
	if h.has("mana"):
		h["mana"] = mini(int(h["mana"]), int(stats(state)["max_mana"]))
	return true

# --- Plain-language previews ------------------------------------------------

## Hero stats that the upgrades change, with the names the player sees.
const STAT_NAMES := {
	"attack": "Attack", "defense": "Defence", "power": "Power", "knowledge": "Knowledge",
	"morale": "Morale", "luck": "Luck", "archery": "Archery", "max_mana": "Mana", "max_mp": "Movement",
}

# What one more point does, after the "from → to" figure in a preview.
const EFFECTS := {
	"attack": "Every stack deals about 5% more damage.",
	"defense": "Every stack takes about 3% less damage.",
	"knowledge": "That is about two more spells in each fight.",
	"leadership": "Each stack has an 8% higher chance to act twice in a round.",
	"fortune": "Each attack has an 8% higher chance to deal double damage.",
	"archery": "Briar Scouts and other shooters deal 20% more damage.",
	"logistics": "Travel up to 4 more road tiles each day.",
}

# The stat that shows each upgrade in a preview.
const SHOWN_AS := {
	"attack": "attack", "defense": "defense", "power": "power", "knowledge": "max_mana",
	"leadership": "morale", "fortune": "luck", "archery": "archery", "logistics": "max_mp",
}

## Short phrases for the difference between two `stats()` results, such as
## "+1 Morale", "Learn Tailwind" or "Lose Mend". A spell that the hero still
## knows from another source is not lost.
static func stat_changes(before: Dictionary, after: Dictionary) -> Array:
	var out := []
	for k in STAT_NAMES:
		var d := int(after[k]) - int(before[k])
		if d != 0:
			out.append("%s%d %s" % ["+" if d > 0 else "", d, STAT_NAMES[k]])
	for sp in after["spells"]:
		if not sp in before["spells"]:
			out.append("Learn " + Creatures.SPELLS[sp]["name"])
	for sp in before["spells"]:
		if not sp in after["spells"]:
			out.append("Lose " + Creatures.SPELLS[sp]["name"])
	return out

## Every source of `spell` other than the level pick at `skip`, in words the
## player knows: "your training", "the Lamp Study", "a shrine" or "your
## level 3 choice". Empty if that pick is the only source.
static func spell_sources(state: Dictionary, spell: String, skip: int = -1) -> Array:
	var h: Dictionary = state["hero"]
	var out := []
	if spell in CLASSES[h["class"]]["spells"]:
		out.append("your training")
	var town: Dictionary = state.get("town", {})
	if spell in town.get("spells", []):
		var named := false
		for k in Town.BUILDINGS:
			if town.get("built", {}).has(k) and spell in Town.BUILDINGS[k].get("spells", []):
				out.append("the " + Town.BUILDINGS[k]["name"])
				named = true
		if not named:
			out.append("Saltmere")
	if spell in h.get("learned", []):
		out.append("a shrine")
	var picks: Array = h.get("picks", [])
	for i in range(picks.size()):
		if i != skip and String(picks[i]["pick"]) == "spell:" + spell:
			out.append("your level %d choice" % int(picks[i]["level"]))
	return out

static func _spell_of(key: String) -> String:
	return key.substr(6) if key.begins_with("spell:") else ""

static func _other_offer(p: Dictionary) -> String:
	return p["offers"][0] if p["pick"] == p["offers"][1] else p["offers"][1]

## What swapping the level pick at `index` would do. Runs the real retrain on
## a copy, so the save is untouched. Returns:
##   changes: phrases as in stat_changes(), in the order shown to the player.
##   gains, losses: the same phrases split by direction.
##   worth_it: false when the swap gains nothing, so the screen can hide it.
##   no_loss: true when the swap gains something and loses nothing. This happens
##     when the current pick is a spell that the hero now also gets elsewhere.
##   pick_also_from, other_also_from: other sources of a spell in the current
##     pick or the alternative, as in spell_sources().
##   text: one plain sentence for the player.
static func swap_preview(state: Dictionary, index: int) -> Dictionary:
	var picks: Array = state["hero"].get("picks", [])
	if index < 0 or index >= picks.size():
		return {}
	var p: Dictionary = picks[index]
	var sim: Dictionary = state.duplicate(true)
	var before := stats(sim)
	retrain(sim, index)
	var changes := stat_changes(before, stats(sim))
	var gains := []
	var losses := []
	for c in changes:
		if c.begins_with("-") or c.begins_with("Lose "):
			losses.append(c)
		else:
			gains.append(c)
	var pick_spell := _spell_of(String(p["pick"]))
	var other_spell := _spell_of(_other_offer(p))
	var pick_from := spell_sources(state, pick_spell, index) if pick_spell != "" else []
	var other_from := spell_sources(state, other_spell, index) if other_spell != "" else []
	var out := {"changes": changes, "gains": gains, "losses": losses,
		"worth_it": not gains.is_empty(), "no_loss": not gains.is_empty() and losses.is_empty(),
		"pick_also_from": pick_from, "other_also_from": other_from}
	if gains.is_empty() and not other_from.is_empty():
		out["text"] = "You already know %s from %s. This swap would gain nothing." % [
			Creatures.SPELLS[other_spell]["name"], " and ".join(other_from)]
	elif gains.is_empty():
		out["text"] = "This swap would gain nothing."
	elif out["no_loss"] and not pick_from.is_empty():
		out["text"] = "You also know %s from %s, so you keep it. Swapping gains %s and loses nothing." % [
			Creatures.SPELLS[pick_spell]["name"], " and ".join(pick_from), ", ".join(gains)]
	elif out["no_loss"]:
		out["text"] = "Swapping gains %s and loses nothing." % ", ".join(gains)
	else:
		out["text"] = "Swapping: %s." % ", ".join(changes)
	return out

## Indices of level picks that can be swapped for a gain without losing
## anything, oldest first. Empty for most saves.
static func lossless_swaps(state: Dictionary) -> Array:
	var out := []
	for i in range(state["hero"].get("picks", []).size()):
		if swap_preview(state, i).get("no_loss", false):
			out.append(i)
	return out

## A short, non-blocking hint for the oldest swap that loses nothing, such as
## "The Lamp Study also teaches Mend. In town, swap your level 3 choice for
## +1 Defence and keep Mend." Empty when there is none.
static func swap_hint(state: Dictionary) -> String:
	var found := lossless_swaps(state)
	if found.is_empty():
		return ""
	var i: int = found[0]
	var p: Dictionary = state["hero"]["picks"][i]
	var pv := swap_preview(state, i)
	var spell := _spell_of(String(p["pick"]))
	var gains := ", ".join(pv["gains"])
	if spell == "" or pv["pick_also_from"].is_empty():
		return "In town, swap your level %d choice for %s and lose nothing." % [int(p["level"]), gains]
	var name: String = Creatures.SPELLS[spell]["name"]
	return "You also know %s from %s. In town, swap your level %d choice for %s and keep %s." % [
		name, " and ".join(pv["pick_also_from"]), int(p["level"]), gains, name]

## One or two plain sentences that say what choosing `key` now would change,
## with the hero's real numbers. For a level-up card.
static func upgrade_preview(state: Dictionary, key: String) -> String:
	var before := stats(state)
	var sim: Dictionary = state.duplicate(true)
	sim["hero"]["picks"].append({"level": 0, "offers": [key, key], "pick": key})
	var after := stats(sim)
	var sp := _spell_of(key)
	if sp != "":
		var info: Dictionary = Creatures.SPELLS[sp]
		var line := "%s costs %d mana." % [info["name"], int(info["cost"])]
		var amount := Creatures.spell_amount(sp, int(before["power"]))
		if amount > 0:
			line += " With your Power of %d it %s %d %s." % [int(before["power"]),
				"restores" if sp == "mend" else "deals", amount, "health" if sp == "mend" else "damage"]
		else:
			line += " " + String(info["text"])
		var builds := []
		for k in Town.BUILDINGS:
			if sp in Town.BUILDINGS[k].get("spells", []):
				builds.append("the " + Town.BUILDINGS[k]["name"])
		if not builds.is_empty() and state.get("ending", "") == "":
			line += " %s also teaches it. If you learn it there later, you can swap this choice in town for free." % _upper_first(" or ".join(builds))
		return line
	var stat: String = SHOWN_AS.get(key, key)
	var signed := stat in ["morale", "luck"]
	var line := "%s %s → %s." % [STAT_NAMES[stat], _num(before[stat], signed), _num(after[stat], signed)]
	if key == "power":
		var parts := []
		for s in POWER_SPELLS:
			if s in before["spells"]:
				parts.append("%s %d → %d %s" % [Creatures.SPELLS[s]["name"], Creatures.spell_amount(s, int(before["power"])),
					Creatures.spell_amount(s, int(after["power"])), "health" if s == "mend" else "damage"])
		line += (" " + ", ".join(parts) + ".") if not parts.is_empty() else " No spell you know uses Power yet."
	elif EFFECTS.has(key):
		line += " " + EFFECTS[key]
	return line

static func _num(v, signed: bool) -> String:
	return ("+%d" % int(v)) if signed and int(v) > 0 else str(int(v))

static func _upper_first(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)
