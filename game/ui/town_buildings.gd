extends RefCounted
## What each town building gives, as pictures and short words. Every number
## comes from `Town.BUILDINGS`, so the pictures cannot drift from the rules.

const Picture := preload("res://ui/building_picture.gd")
const Icon := preload("res://ui/town_icon.gd")
const Tile := preload("res://ui/unit_tile.gd")
const SpellPicture := preload("res://ui/spell_picture.gd")

## The four buildings whose gift is not troops, gold or spells. `number` is
## the part of the building's rule text that the row repeats.
const ICONS := {
	"inn": {"icon": "morale", "number": "+1 morale", "value": "+1 morale"},
	"forge": {"icon": "attack", "number": "+1 attack", "value": "+1 attack"},
	"lookout": {"icon": "sight", "number": "2 tiles", "value": "+2 tiles"},
	"granary": {"icon": "growth", "number": "+50%", "value": "+50% recruits"},
}

## One short line under the benefit row.
const LINES := {
	"hall": "More gold every morning.",
	"inn": "Troops may act twice in battle.",
	"barracks": "Spear guards to hire.",
	"briar": "Archers to hire.",
	"stables": "Fast riders to hire.",
	"belltower": "Bronze guards to hire.",
	"granary": "More recruits at every dwelling.",
	"forge": "Every group of troops hits harder.",
	"study": "The hero learns 2 spells.",
	"library": "The hero learns 2 strong spells.",
	"lookout": "See further through the fog.",
	"market": "Opens with the first lantern.",
}

## The short line once the building stands, where it differs from LINES.
const BUILT_LINES := {
	"market": "More gold every morning.",
}

## The short line under the benefit row, for this town.
static func line(key: String, town: Dictionary) -> String:
	if town["built"].has(key) and BUILT_LINES.has(key):
		return BUILT_LINES[key]
	return benefit(key)["line"]

## How many troops a troop building that is not built yet has ready to hire
## as soon as it stands. The rules give the number. Zero for any other building.
static func first_recruits(town: Dictionary, key: String) -> int:
	return Town.recruits_when_built(town, key)

## What the building gives: {kind, value, line} and, by kind, `unit`,
## `spells` or `icon`. Kinds: unit, income, spells, icon.
static func benefit(key: String) -> Dictionary:
	var b: Dictionary = Town.BUILDINGS[key]
	var out := {"line": LINES.get(key, b["text"])}
	if b.has("unit"):
		out.merge({"kind": "unit", "unit": b["unit"], "value": "+%d a week" % int(b["growth"])})
	elif b.has("income"):
		out.merge({"kind": "income", "value": "+%d a day" % int(b["income"])})
	elif b.has("spells"):
		var names := []
		for sp in b["spells"]:
			names.append(Creatures.SPELLS[sp]["name"])
		out.merge({"kind": "spells", "spells": b["spells"], "value": " and ".join(names)})
	else:
		var ic: Dictionary = ICONS[key]
		out.merge({"kind": "icon", "icon": ic["icon"], "value": ic["value"], "number": ic["number"]})
	return out

## The look of a building's picture for this game: "built", "story",
## "locked", "short" when the gold or a material falls short, or "ready".
static func state(st: Dictionary, key: String) -> String:
	var town: Dictionary = st["town"]
	if town["built"].has(key):
		return "built"
	if Town.BUILDINGS[key].get("story", false):
		return "story"
	if not Town.can_build(town, key):
		return "locked"
	if not Materials.can_pay(st, Town.price(key), false):
		return "short"
	return "ready"

## The buildings this one still waits for.
static func missing(town: Dictionary, key: String) -> Array:
	var out := []
	for r in Town.BUILDINGS[key]["req"]:
		if not town["built"].has(r):
			out.append(r)
	return out

## The full explanation in the closer look. It ends with what the building
## needs to be useful, in plain words.
static func explain(key: String, town: Dictionary) -> String:
	var b: Dictionary = Town.BUILDINGS[key]
	if b.has("unit"):
		var u: String = b["unit"]
		var n := int(b["growth"])
		var say := "%s arrive here at the start of each week. Hire them on the Troops page, then send them to the hero." % _cap(Creatures.group_text(u, n))
		if town["built"].has("granary"):
			say += " The Harbour Granary makes it %d." % int(n * 1.5)
		else:
			say += " With the Harbour Granary, %d arrive instead." % int(n * 1.5)
		return say + " %s: %s" % [Creatures.t(u)["name"], Creatures.t(u)["blurb"]]
	if b.has("spells"):
		var parts := []
		for sp in b["spells"]:
			parts.append("%s: %s" % [Creatures.SPELLS[sp]["name"], Creatures.SPELLS[sp]["text"]])
		return "The hero learns these spells as soon as it stands. They cost no gold to learn. " + " ".join(parts)
	match key:
		"hall":
			return "The Town Hall collects taxes. Saltmere earns %d more gold every morning, so every later building comes sooner." % int(b["income"])
		"market":
			return "The old market opens again by itself when the first lantern is lit. It costs no gold. Then it brings %d more gold every morning." % int(b["income"])
		"inn":
			return "Travellers rest here and cheer the army. The army gets +1 morale. In battle, each point of morale gives every group of troops a %d%% chance to act twice in a round." % roundi(Battle.MORALE_CHANCE_PER_POINT * 100.0)
		"forge":
			return "The smiths sharpen every blade. The hero's army gets +1 attack, so every group of troops deals about 5% more damage."
		"lookout":
			return "Watchers on the tower spot danger early. On the map, the hero sees 2 tiles further through the fog, so guards and treasure show sooner."
		"granary":
			var g := 8
			for k in Town.BUILDINGS:
				if Town.BUILDINGS[k].get("unit", "") == "quay_guard":
					g = int(Town.BUILDINGS[k]["growth"])
			return "Food for more recruits. Every troop building gives half as many again each week. The Quay Barracks gives %d Quay Guards instead of %d." % [int(g * 1.5), g]
	return String(b["text"])

static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)

## A building's picture in a state, at a size.
static func picture(key: String, look: String, w: float, h: float) -> Control:
	var p := Picture.new(key, look, w, h)
	p.name = "Picture_" + key
	return p

## The benefit as a row: a picture or icon, then the number. Spell buildings
## show each spell's picture with its name. `big` is for the closer look.
## A creature picture in the row is a UnitTile, so the caller can connect its
## `tapped` signal to show the creature's strengths. Each spell's picture and
## name sit in a cell with the meta "spell", which the caller can make a tap
## target. `small` gives the
## picture that height instead, for a card with little room. A small row
## shows spell paintings without their names.
static func benefit_row(key: String, big := false, small := 0.0) -> HBoxContainer:
	var info := benefit(key)
	var px := 64.0 if big else 52.0
	if small > 0.0:
		px = small
	var row := UI.hbox(10)
	row.name = "Benefit"
	row.set_meta("kind", info["kind"])
	match info["kind"]:
		"unit":
			var t := Tile.new(info["unit"], 0, px)
			t.name = "Unit"
			row.add_child(t)
		"income":
			var c := TextureRect.new()
			c.texture = UI.Art.coins()
			c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			c.custom_minimum_size = Vector2(px, px)
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.name = "Coins"
			row.add_child(c)
		"icon":
			var ic := Icon.new(info["icon"], px * 0.86)
			ic.name = "Icon"
			row.add_child(ic)
		"spells":
			for sp in info["spells"]:
				var cell := UI.vbox(2)
				cell.name = "SpellCell_" + sp
				cell.set_meta("spell", sp)
				var pic: Control = SpellPicture.new(sp, true)
				pic.custom_minimum_size = Vector2(px * 1.7, px * 0.9)
				pic.name = "Spell_" + sp
				cell.add_child(pic)
				# A small row shows the paintings alone. The look names them.
				if small > 0.0:
					row.add_child(cell)
					continue
				var n := UI.label(Creatures.SPELLS[sp]["name"], 17 if big else 16, UI.BLUE)
				n.autowrap_mode = TextServer.AUTOWRAP_OFF
				n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				cell.add_child(n)
				row.add_child(cell)
			return row
	var v := UI.label(info["value"], 28 if big else (20 if small > 0.0 else 22), UI.GOLD)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.name = "Value"
	row.add_child(v)
	return row
