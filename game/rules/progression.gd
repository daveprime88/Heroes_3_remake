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
	},
	"spellcaster": {
		"title": "Spellcaster", "name": "Thea",
		"blurb": "A lamplighter who reads the stars. Her spells are strong from the first fight. Her troops are fewer.",
		"base": {"attack": 0, "defense": 1, "power": 2, "knowledge": 2},
		"spells": ["glimmer", "ember"],
		"skills": {},
		"army": [{"type": "quay_guard", "count": 11}, {"type": "briar_scout", "count": 6}, {"type": "hillrunner", "count": 1}],
		"bias": ["power", "knowledge", "spell", "fortune", "logistics"],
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
	"logistics": {"name": "Logistics", "text": "+8 movement each day. That is about 3 more road tiles."},
	"spell:mend": {"name": "Learn Mend", "text": "Heal a stack in battle and bring fallen creatures back."},
	"spell:haste": {"name": "Learn Tailwind", "text": "Give a stack +3 speed so it strikes first."},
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
	"compass": {"name": "Tide Compass", "text": "+1 luck and +8 movement each day.", "bonus": {"fortune": 1, "logistics": 1}},
	"cloak": {"name": "Fogwoven Cloak", "text": "+2 defence.", "bonus": {"defense": 2}},
	"lamp": {"name": "Lamplighter's Hook", "text": "+1 power and +1 knowledge.", "bonus": {"power": 1, "knowledge": 1}},
}

## The two choices offered at a new level. Deterministic for a given seed and level,
## so reloading a save cannot reroll the offer.
static func offers(state: Dictionary, level: int) -> Array:
	var s := stats(state)
	var cls: Dictionary = CLASSES[state["hero"]["class"]]
	var pool := []
	for key in UPGRADES:
		if key.begins_with("spell:"):
			var sp: String = key.substr(6)
			if sp in s["spells"]:
				continue
			if sp == "starfall" and level < 4:
				continue
		elif s.has(key) and key in ["leadership", "fortune", "archery", "logistics"] and s[key] >= SKILL_CAP:
			continue
		pool.append(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(state.get("seed", 1)) * 31 + level
	# The first offer comes from the class bias, the second from everything else.
	var biased := []
	for key in pool:
		var tag: String = "spell" if key.begins_with("spell:") else key
		if tag in cls["bias"]:
			biased.append(key)
	var first: String = biased[rng.randi_range(0, biased.size() - 1)] if not biased.is_empty() else pool[0]
	pool.erase(first)
	var second: String = pool[rng.randi_range(0, pool.size() - 1)]
	return [first, second]

## Number of level-ups the player has earned but not yet chosen.
static func pending_levels(state: Dictionary) -> int:
	var h: Dictionary = state["hero"]
	return level_for_xp(int(h["xp"])) - 1 - h.get("picks", []).size()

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
	var p: Dictionary = picks[index]
	var other: String = p["offers"][0] if p["pick"] == p["offers"][1] else p["offers"][1]
	p["pick"] = other
	return true
