class_name Creatures
extends RefCounted
## Creature and spell tables. Pure data, shared by the rules, the views and the tests.

# Stats follow a small tactical scale: a stack of 10 guards should trade evenly
# with a stack of 10 wisps that has the first strike.
#   tier: recruitment tier and the AI's value weight.
#   hp: health of one creature. dmg: damage range of one creature.
#   speed: hexes per turn and turn order. shots: 0 means melee only.
#   traits: steadfast = strikes back after every melee attack, not only the first.
#           flyer = ignores obstacles and other stacks while moving.
#           flank = +25% damage against shooters.
#           slow = a hit lowers the target's speed by 2 for one round.
#           ward = takes half damage from spells.
#           drain = recovers health equal to half the damage it deals.
#   one, many: names for one creature and for several, where "name" plus "s" is wrong.
#   cost: gold for one recruit. needs: materials for one recruit, by key in
#         `Materials.TABLE`. Kinds without "needs" cost gold alone.
const TYPES := {
	"quay_guard": {"name": "Quay Guard", "tier": 1, "hp": 10, "atk": 4, "def": 6, "dmin": 2, "dmax": 3,
		"speed": 4, "shots": 0, "traits": ["steadfast"], "side": "player", "cost": 60,
		"blurb": "Plants a spear. Strikes back after every melee attack."},
	"briar_scout": {"name": "Briar Scout", "tier": 2, "hp": 8, "atk": 6, "def": 3, "dmin": 2, "dmax": 4,
		"speed": 5, "shots": 8, "traits": [], "side": "player", "cost": 90,
		"blurb": "Shoots from cover. Weak when an enemy stands next to it."},
	"hillrunner": {"name": "Hillrunner", "tier": 3, "hp": 18, "atk": 7, "def": 5, "dmin": 3, "dmax": 6,
		"speed": 8, "shots": 0, "traits": ["flank"], "side": "player", "cost": 160, "needs": {"bronze": 1},
		"blurb": "Fast rider. Hits shooters hard."},
	"bell_warden": {"name": "Bell Warden", "tier": 4, "hp": 40, "atk": 9, "def": 11, "dmin": 6, "dmax": 9,
		"speed": 3, "shots": 0, "traits": ["steadfast", "ward"], "side": "player", "cost": 420, "needs": {"bronze": 2},
		"blurb": "Slow bronze sentinel. Spells only half hurt it."},
	"moth_swarm": {"name": "Lantern Moths", "one": "Lantern Moth", "many": "Lantern Moths", "tier": 2, "hp": 8, "atk": 3, "def": 6, "dmin": 1, "dmax": 2,
		"speed": 7, "shots": 0, "traits": ["flyer"], "side": "player", "cost": 0,
		"blurb": "Gentle moths that carry the lantern flames. Keep them alive."},

	"fog_wisp": {"name": "Fog Wisp", "tier": 1, "hp": 6, "atk": 3, "def": 2, "dmin": 1, "dmax": 3,
		"speed": 6, "shots": 0, "traits": [], "side": "enemy", "cost": 0,
		"blurb": "A cold drift of fog. Quick, but frail."},
	"coal_sprite": {"name": "Coal Sprite", "tier": 2, "hp": 7, "atk": 5, "def": 2, "dmin": 2, "dmax": 3,
		"speed": 5, "shots": 6, "traits": [], "side": "enemy", "cost": 0,
		"blurb": "Throws embers from range. Fragile up close."},
	"dusk_moth": {"name": "Dusk Moth", "tier": 2, "hp": 9, "atk": 5, "def": 3, "dmin": 2, "dmax": 4,
		"speed": 7, "shots": 0, "traits": ["flyer", "drain"], "side": "enemy", "cost": 0,
		"blurb": "A moth turned grey by hunger. Heals as it bites."},
	"reed_drake": {"name": "Reed Drake", "tier": 3, "hp": 24, "atk": 7, "def": 7, "dmin": 4, "dmax": 6,
		"speed": 4, "shots": 0, "traits": ["slow"], "side": "enemy", "cost": 0,
		"blurb": "A marsh lizard. Its bite slows the target."},
	"storm_spirit": {"name": "Storm Spirit", "tier": 4, "hp": 30, "atk": 9, "def": 6, "dmin": 5, "dmax": 8,
		"speed": 7, "shots": 0, "traits": ["flyer"], "side": "enemy", "cost": 0,
		"blurb": "A squall with a face. Flies over everything."},
}

# Spells cost mana in battle. Story uses outside battle are always free, so a
# player who spent all mana in a fight can still solve the mystery.
#   target: enemy, ally, all_enemies or none.
const SPELLS := {
	"glimmer": {"name": "Glimmer", "cost": 2, "target": "enemy",
		"text": "Marks an enemy stack. The next allied attack on it ignores its defence. Outside battle, it reveals memories in candle flames."},
	"ember": {"name": "Ember Bolt", "cost": 4, "target": "enemy",
		"text": "Deals 10 + 8 per Power damage to one enemy stack."},
	"mend": {"name": "Mend", "cost": 4, "target": "ally",
		"text": "Restores 15 + 7 per Power health to an allied stack. Can bring fallen creatures back."},
	"ward": {"name": "Lantern Ward", "cost": 3, "target": "ally",
		"text": "An allied stack takes 40% less damage for 2 rounds."},
	"haste": {"name": "Tailwind", "cost": 3, "target": "ally",
		"text": "An allied stack gains +3 speed for 2 rounds, starting now."},
	"starfall": {"name": "Starfall", "cost": 9, "target": "all_enemies",
		"text": "Deals 6 + 5 per Power damage to every enemy stack."},
}

static func t(type_key: String) -> Dictionary:
	return TYPES[type_key]

## The price of one recruit: its gold and its materials.
static func price(type_key: String) -> Dictionary:
	var info: Dictionary = TYPES[type_key]
	var out := {"gold": int(info["cost"])}
	out.merge(info.get("needs", {}))
	return out

## The creature name for a group of `count`: "Fog Wisp" for one, "Fog Wisps" otherwise.
static func group_name(type_key: String, count: int) -> String:
	var t: Dictionary = TYPES[type_key]
	if count == 1:
		return t.get("one", t["name"])
	return t.get("many", t["name"] + "s")

## A count with its name, such as "1 Fog Wisp" or "6 Fog Wisps".
static func group_text(type_key: String, count: int) -> String:
	return "%d %s" % [count, group_name(type_key, count)]

static func has_trait(type_key: String, trait_name: String) -> bool:
	return trait_name in TYPES[type_key]["traits"]

static func spell_amount(spell_key: String, power: int) -> int:
	match spell_key:
		"ember": return 10 + 8 * power
		"mend": return 15 + 7 * power
		"starfall": return 6 + 5 * power
	return 0
