extends RefCounted
## The facts on the town's Hero page as pictures, numbers and short words.
## Every number comes from `Progression.stats()`, so the page cannot drift
## from the rules. A level-up choice shows the same picture and figure as the
## level-up card in `upgrade_card.gd`.

const TownIcon := preload("res://ui/town_icon.gd")
const RewardIcon := preload("res://ui/reward_icon.gd")
const UpgradeCard := preload("res://ui/upgrade_card.gd")
const MapArt := preload("res://ui/map/sprites.gd")

## The one hint line of the page.
const HINT := "Tap a picture to look closer."
## The hint line when a swap gains something and loses nothing. It names the
## card by the tag that its picture carries.
const FREE_TAG := "Free gain"
const FREE_HINT := "Swap the %s card to get more and lose nothing." % FREE_TAG

## Each hero strength: the stat in `Progression.stats()`, the icon, the word
## under the number and what one point does, for the closer look.
const STATS := {
	"attack": {"icon": "attack", "word": "Attack", "text": "Each point: every stack deals about 5% more damage."},
	"defense": {"icon": "defence", "word": "Defence", "text": "Each point: every stack takes about 3% less damage."},
	"power": {"icon": "power", "word": "Power", "text": "Makes Ember Bolt, Mend and Starfall stronger."},
	"knowledge": {"icon": "book", "word": "Knowledge", "text": "10 mana for each point."},
	"mana": {"icon": "mana", "word": "Mana", "text": "Spells cost mana. Half of it returns each morning."},
	"morale": {"icon": "morale", "word": "Morale", "text": "Each point: 8% chance that a stack acts twice."},
	"luck": {"icon": "luck", "word": "Luck", "text": "Each point: 8% chance that an attack deals double damage."},
	"max_mp": {"icon": "movement", "word": "Movement", "text": "Moves on the map each day."},
}
## The four strengths on the hero's card. The closer look shows all of them.
const CARD_STATS := ["attack", "defense", "power", "mana"]
const LOOK_STATS := ["attack", "defense", "power", "knowledge", "mana", "morale", "luck", "max_mp"]

## The icons that `reward_icon.gd` draws. `town_icon.gd` draws the others.
const REWARD_KINDS := ["mana", "power", "luck", "movement"]

## One short line for each level-up choice, under its figure on the card.
const PICK_LINES := {
	"attack": "Every stack hits harder.",
	"defense": "Stacks take less damage.",
	"power": "Your spells grow stronger.",
	"knowledge": "More mana for spells.",
	"leadership": "Troops may act twice.",
	"fortune": "Lucky hits deal double damage.",
	"archery": "Shooters deal more damage.",
	"logistics": "Travel further each day.",
	"spell:mend": "Heal one of your stacks.",
	"spell:haste": "One stack moves faster.",
	"spell:ember": "Burn one enemy stack.",
	"spell:ward": "One stack takes less damage.",
	"spell:starfall": "Hit every enemy stack.",
}

## The skills that the hero sheet lists, with the stat that holds each level.
const SKILLS := ["leadership", "fortune", "archery", "logistics"]

## A drawn icon of `kind`, `px` square.
static func icon(kind: String, px: float) -> Control:
	return RewardIcon.new(kind, px) if kind in REWARD_KINDS else TownIcon.new(kind, px)

## The hero's value of `stat` as the page shows it. Mana shows what is left
## and the most it can hold, such as "4 / 10".
static func value(state: Dictionary, s: Dictionary, stat: String) -> String:
	match stat:
		"mana": return "%d / %d" % [int(state["hero"]["mana"]), int(s["max_mana"])]
		"morale", "luck": return ("+%d" % int(s[stat])) if int(s[stat]) > 0 else str(int(s[stat]))
	return str(int(s[stat]))

## One strength as an icon, the number, and the word under it, as in a
## creature's strengths. The cell carries its stat as the meta "stat".
static func stat_cell(stat: String, shown: String, icon_px := 34.0, value_px := 22) -> HBoxContainer:
	var cell := UI.hbox(7)
	cell.set_meta("stat", stat)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := icon(STATS[stat]["icon"], icon_px)
	cell.add_child(ic)
	var txt := UI.vbox(0)
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UI.label(shown, value_px, UI.INK)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.name = "Value"
	txt.add_child(v)
	var w := UI.label(STATS[stat]["word"], 16, UI.DIM)
	w.autowrap_mode = TextServer.AUTOWRAP_OFF
	txt.add_child(w)
	cell.add_child(txt)
	return cell

## The strengths in `stats` as a grid of cells, `columns` wide.
static func stat_grid(state: Dictionary, stats: Array, columns: int) -> GridContainer:
	var s := Progression.stats(state)
	var grid := GridContainer.new()
	grid.name = "Strengths"
	grid.columns = columns
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for stat in stats:
		var cell := stat_cell(stat, value(state, s, stat))
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
	return grid

## A copy of the save without the level choice at `index`, and without any
## later level that took the same choice. Its strengths are the hero's before
## that choice took effect, so a card can show what the choice added at its
## own level: with Attack at levels 2 and 4, the cards read "2 → 3" and
## "3 → 4", not "3 → 4" twice. Earlier choices, buildings, finds and
## companions count as they are now.
static func without(state: Dictionary, index: int) -> Dictionary:
	var sim: Dictionary = state.duplicate(true)
	var picks: Array = sim["hero"]["picks"]
	var key: String = picks[index]["pick"]
	for i in range(index, picks.size()):
		if picks[i]["pick"] == key:
			picks[i]["pick"] = ""
	return sim

## What `key` gives in place of the choice at `index`: {"from", "to", "unit"}
## as on the level-up card. For the chosen key it is what the choice gave at
## its own level, as `without` describes. The unit is the word under the
## figure on the level-up card, such as "Maximum mana".
static func figure(state: Dictionary, index: int, key: String) -> Dictionary:
	var f := UpgradeCard.figure(without(state, index), key)
	f["unit"] = UpgradeCard.unit_text(key, f["unit"])
	return f

## The figure as large text: "2 → 3", or "24" for a spell.
static func figure_text(f: Dictionary) -> String:
	return f["to"] if f["from"] == "" else "%s → %s" % [f["from"], f["to"]]

## The companions with the hero, as portrait keys, in the order the hero
## sheet lists them.
static func companions(state: Dictionary) -> Array:
	var out: Array = []
	if state.get("flags", {}).get("moth", false):
		out.append("mote")
	if String(state.get("companion", "")) != "":
		out.append(String(state["companion"]))
	return out

## A companion's short name, such as "Bram".
static func companion_name(c: String) -> String:
	return String(World.PEOPLE[c]["name"]).get_slice(",", 0) if World.PEOPLE.has(c) else c.capitalize()

## What the companion who travels with the hero adds, as [stat, "+1"] pairs,
## from the rules: the strengths with and without the companion. Mote adds
## no strength.
static func companion_gifts(state: Dictionary, c: String) -> Array:
	if String(state.get("companion", "")) != c:
		return []
	var sim: Dictionary = state.duplicate(true)
	sim["companion"] = ""
	return _gifts(state, sim)

## What a piece of equipment adds, as [stat, "+1"] pairs, from the rules:
## the strengths with and without it. Knowledge shows as mana.
static func equipment_gifts(state: Dictionary, key: String) -> Array:
	var sim: Dictionary = state.duplicate(true)
	sim["hero"]["artifacts"].erase(key)
	return _gifts(state, sim)

## What equipment `key` adds, in the words of its card, such as
## "+1 Power, +10 Mana". The map's hero sheet says the same.
static func equipment_text(state: Dictionary, key: String) -> String:
	var parts := []
	for g in equipment_gifts(state, key):
		parts.append("%s %s" % [g[1], STATS[g[0]]["word"]])
	return ", ".join(parts)

## The toast for a find on the road, such as "Found the Lamplighter's Hook:
## +1 Power, +10 Mana.", in the words of the equipment card. The find counts
## even before the save holds it.
static func find_text(state: Dictionary, key: String) -> String:
	var sim: Dictionary = state.duplicate(true)
	if not key in sim["hero"]["artifacts"]:
		sim["hero"]["artifacts"].append(key)
	return "Found the %s: %s." % [Progression.ARTIFACTS[key]["name"], equipment_text(sim, key)]

## The strengths that `more` has above `less`, as [stat, "+1"] pairs.
static func _gifts(more: Dictionary, less: Dictionary) -> Array:
	var a := Progression.stats(more)
	var b := Progression.stats(less)
	var out := []
	for stat in ["attack", "defense", "power", "max_mana", "morale", "luck", "max_mp"]:
		var d := int(a[stat]) - int(b[stat])
		if d != 0:
			out.append(["mana" if stat == "max_mana" else stat, ("+%d" % d) if d > 0 else str(d)])
	return out

# --- Cards ------------------------------------------------------------------

## A card frame in the colours of the building cards. A gold edge and a warm
## glow mark a swap that gains something and loses nothing, as they mark the
## plan's next building.
static func card_panel(child: Control, w: float, gold := false) -> PanelContainer:
	var card := PanelContainer.new()
	var box := UI.panel_box(Color(0.1, 0.12, 0.2, 0.92))
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	box.shadow_size = 4
	if gold:
		box.border_color = UI.GOLD
		box.set_border_width_all(2)
		box.shadow_color = Color(1.0, 0.74, 0.3, 0.5)
		box.shadow_size = 10
	card.add_theme_stylebox_override("panel", box)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.x = w
	card.add_child(child)
	return card

## A wrapping label that can shrink below the shared 260-pixel minimum.
static func words(text: String, px: int, color: Color, min_w := 100) -> Label:
	var l := UI.label(text, px, color, true)
	l.custom_minimum_size.x = min_w
	return l

## Before the first level-up: one quiet line with the two kinds of choice,
## an army upgrade or magic. The hero card above it shows the experience
## still needed. It takes no tap, so it has no frame and does not look like
## a card to tap.
static func first_pick_card(_state: Dictionary, w: float) -> PanelContainer:
	var row := UI.hbox(12)
	for k in ["attack", "power"]:
		var pic := UpgradeCard.picture(k, 52)
		pic.modulate = Color(1, 1, 1, 0.75)
		row.add_child(pic)
		if k == "attack":
			var o := UI.label("or", 17, UI.DIM)
			o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(o)
	var col := UI.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_child(words("First choice at level 2", 20, UI.INK, 120))
	col.add_child(words("An army upgrade or magic.", 16, UI.DIM, 120))
	row.add_child(col)
	var card := card_panel(row, w)
	var flat := StyleBoxEmpty.new()
	flat.content_margin_left = 10
	flat.content_margin_right = 10
	flat.content_margin_top = 4
	flat.content_margin_bottom = 4
	card.add_theme_stylebox_override("panel", flat)
	card.name = "FirstPick"
	return card

## A level-up that the hero has earned and not chosen: how many wait, the
## two choices of the first as pictures with their names, and Choose. A gold
## edge marks it, as it marks a free swap.
static func waiting_card(state: Dictionary, count: int, w: float, on_choose: Callable) -> PanelContainer:
	var lvl: int = state["hero"]["picks"].size() + 2
	var offers := Progression.offers(state, lvl)
	var col := UI.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(words("A level-up waits" if count == 1 else "%d level-ups wait" % count, 20, UI.GOLD, 120))
	var pics := UI.hbox(10)
	for i in range(offers.size()):
		var pic := UpgradeCard.picture(offers[i], 44)
		if pic != null:
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pics.add_child(pic)
		if i == 0:
			var o := UI.label("or", 17, UI.DIM)
			o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pics.add_child(o)
	col.add_child(pics)
	var names := []
	for k in offers:
		names.append(Progression.UPGRADES[k]["name"])
	col.add_child(words("Level %d: %s." % [lvl, " or ".join(names)], 16, UI.INK, 120))
	var row := UI.hbox(12)
	row.add_child(col)
	var b := UI.button("Choose", on_choose, 130)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	var card := card_panel(row, w, true)
	card.name = "WaitingPick"
	return card

## What a choice gives, as on the level-up card: the number in large type
## and what it counts below it.
static func figure_box(f: Dictionary) -> Control:
	var box := UI.vbox(0)
	box.name = "Figure"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var big := UpgradeCard.figure_label(figure_text(f), 32)
	big.autowrap_mode = TextServer.AUTOWRAP_OFF
	big.name = "Value"
	box.add_child(big)
	var unit := UI.label(f["unit"], 16, UI.DIM)
	unit.autowrap_mode = TextServer.AUTOWRAP_OFF
	box.add_child(unit)
	return box

## Something the hero found on the road: a chest, its name, and what it adds
## as icons with numbers.
static func equipment_card(state: Dictionary, a: String, w: float) -> PanelContainer:
	var row := UI.hbox(10)
	var chest := TextureRect.new()
	chest.texture = MapArt.scenery("chest")
	chest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chest.custom_minimum_size = Vector2(56, 56)
	chest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chest)
	var col := UI.vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := UI.label(Progression.ARTIFACTS[a]["name"], 18, UI.GOLD)
	UI.make_wrapping(n, 100)
	col.add_child(n)
	var gifts := HFlowContainer.new()
	gifts.add_theme_constant_override("h_separation", 14)
	gifts.add_theme_constant_override("v_separation", 4)
	for g in equipment_gifts(state, a):
		gifts.add_child(stat_cell(g[0], g[1], 24.0, 18))
	col.add_child(gifts)
	row.add_child(col)
	var card := card_panel(row, w)
	card.name = "Equipment_" + a
	return card
