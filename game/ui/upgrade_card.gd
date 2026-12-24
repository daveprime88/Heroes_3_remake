extends RefCounted
## A level-up choice as a card: a picture of what it changes, the number that
## changes in large type, and one short line. A spell shows its painting.
## Power shows each spell that it makes stronger on its own line instead.

const TownIcon := preload("res://ui/town_icon.gd")
const RewardIcon := preload("res://ui/reward_icon.gd")
const SpellPicture := preload("res://ui/spell_picture.gd")

## The drawn icon for each upgrade that is not a spell: the script and its kind.
const ICONS := {
	"attack": ["town", "attack"], "defense": ["town", "defence"],
	"leadership": ["town", "morale"], "archery": ["town", "shots"],
	"power": ["reward", "power"], "knowledge": ["town", "book"],
	"fortune": ["reward", "luck"], "logistics": ["reward", "movement"],
}

const SPELL_REACH := {"enemy": "One enemy stack.", "all_enemies": "Every enemy stack.", "ally": "One of your stacks."}

## The spells without damage or healing show what they do in large type:
## Tailwind adds HASTE_SPEED speed, as in `Battle.speed()`, and Lantern Ward
## takes damage down by `Battle.WARD_FACTOR`. Both last EFFECT_ROUNDS rounds.
const SPELL_EFFECTS := {"haste": "speed", "ward": "less damage"}
const HASTE_SPEED := 3
const EFFECT_ROUNDS := 2

static var _figures: Font

## The typeface of the large figures on a level-up card and on the town's
## Hero page: the story typeface, bold, with lining figures. In it a one has a
## flag and a foot, so "0 → 1" and "11" never read as a capital I.
static func figure_font() -> Font:
	if _figures == null:
		var ts := TextServerManager.get_primary_interface()
		var f := FontVariation.new()
		f.base_font = UI.STORY
		f.variation_opentype = {ts.name_to_tag("wght"): 700}
		f.opentype_features = {ts.name_to_tag("lnum"): 1}
		_figures = f
	return _figures

## A large gold figure such as "2 → 3", in `figure_font`.
static func figure_label(text: String, px: int) -> Label:
	var l := UI.heading(text, px)
	l.add_theme_font_override("font", figure_font())
	return l

## The card's heading, such as "Archery" or "+1 Attack". A number at its start
## is in `figure_font`, so "+1" never reads as "+I". The rest keeps the
## display typeface.
static func title(text: String, px: int) -> Control:
	var cut := text.find(" ")
	if cut <= 0 or not text.substr(0, cut).trim_prefix("+").is_valid_int():
		return UI.heading(text, px)
	var row := UI.hbox(6)
	row.name = "Title"
	var n := figure_label(text.substr(0, cut), px + 2)
	n.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(n)
	var rest := UI.heading(text.substr(cut + 1), px)
	rest.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(rest)
	return row

## The picture for upgrade `key`, `px` tall, or null for an unknown key.
static func picture(key: String, px: float) -> Control:
	if key.begins_with("spell:"):
		var spell: String = key.substr(6)
		if not SpellPicture.FRAMES.has(spell):
			return null
		var art: Control = SpellPicture.new(spell, true)
		art.custom_minimum_size = Vector2(roundf(px * 1.7), px)
		return art
	var icon: Array = ICONS.get(key, [])
	if icon.is_empty():
		return null
	return TownIcon.new(icon[1], px) if icon[0] == "town" else RewardIcon.new(icon[1], px)

## The number that choosing `key` changes, as text for the card:
## {"from": "2", "to": "3", "unit": "Attack"}. A new spell has no "from". It
## shows its damage or healing at the hero's Power, or else what it does,
## such as "+3 speed". The mana cost is on the line under it.
static func figure(state: Dictionary, key: String) -> Dictionary:
	var before := Progression.stats(state)
	if key.begins_with("spell:"):
		var spell: String = key.substr(6)
		var amount := Creatures.spell_amount(spell, int(before["power"]))
		if amount > 0:
			return {"from": "", "to": str(amount), "unit": "health" if spell == "mend" else "damage"}
		if spell == "ward":
			return {"from": "", "to": "%d%%" % roundi((1.0 - Battle.WARD_FACTOR) * 100.0), "unit": SPELL_EFFECTS[spell]}
		if spell == "haste":
			return {"from": "", "to": "+%d" % HASTE_SPEED, "unit": SPELL_EFFECTS[spell]}
		return {"from": "", "to": str(int(Creatures.SPELLS[spell]["cost"])), "unit": "mana"}
	var sim: Dictionary = state.duplicate(true)
	sim["hero"]["picks"].append({"level": 0, "offers": [key, key], "pick": key})
	var after := Progression.stats(sim)
	var stat: String = Progression.SHOWN_AS.get(key, key)
	var signed := stat in ["morale", "luck"]
	return {"from": _num(before[stat], signed), "to": _num(after[stat], signed), "unit": Progression.STAT_NAMES[stat]}

## One short line under the number. For a hero strength it is the preview
## without the figure that the card shows in large type. For a spell it says
## what the spell reaches and what it costs, or what it does.
static func short_line(state: Dictionary, key: String) -> String:
	if key.begins_with("spell:"):
		var info: Dictionary = Creatures.SPELLS[key.substr(6)]
		if Creatures.spell_amount(key.substr(6), 0) > 0:
			return "%s Costs %d mana." % [SPELL_REACH.get(info["target"], ""), int(info["cost"])]
		if SPELL_EFFECTS.has(key.substr(6)):
			return "%s, for %d rounds. Costs %d mana." % [String(SPELL_REACH.get(info["target"], "")).trim_suffix("."),
				EFFECT_ROUNDS, int(info["cost"])]
		return String(info["text"]).get_slice(". ", 0).trim_suffix(".") + "."
	var text := Progression.upgrade_preview(state, key)
	var cut := text.find(". ")
	return text.substr(cut + 2) if cut >= 0 else text

## The spells that choosing `key` makes stronger, one for each line of the
## card: [{"spell": "mend", "text": "Mend 36 → 43 health"}]. Only Power
## changes spells. Empty for any other upgrade, or for a hero who knows no
## spell that uses Power.
static func spell_changes(state: Dictionary, key: String) -> Array:
	if key != "power":
		return []
	var before := Progression.stats(state)
	var sim: Dictionary = state.duplicate(true)
	sim["hero"]["picks"].append({"level": 0, "offers": [key, key], "pick": key})
	var after := Progression.stats(sim)
	var out := []
	for sp in Progression.POWER_SPELLS:
		if sp in before["spells"]:
			out.append({"spell": sp, "text": "%s %d → %d %s" % [Creatures.SPELLS[sp]["name"],
				Creatures.spell_amount(sp, int(before["power"])), Creatures.spell_amount(sp, int(after["power"])),
				"health" if sp == "mend" else "damage"]})
	return out

## One line for each spell in `changes`: the spell's small painting and its
## change, which never breaks across lines.
static func spell_lines(changes: Array) -> VBoxContainer:
	var col := UI.vbox(6)
	col.name = "Spells"
	for c in changes:
		var row := UI.hbox(10)
		row.name = "Spell_" + String(c["spell"])
		var art: Control = SpellPicture.new(c["spell"], true)
		art.custom_minimum_size = Vector2(54, 34)
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(art)
		var l := UI.label(c["text"], 19, UI.INK)
		l.name = "Change"
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		col.add_child(row)
	return col

## The word under a card's large figure. A card counts the mana pool as
## "Maximum mana", so it never reads as the mana that the level-up gives now.
static func unit_text(key: String, unit: String) -> String:
	return "Maximum mana" if Progression.SHOWN_AS.get(key, key) == "max_mana" else unit

static func _num(v, signed: bool) -> String:
	return ("+%d" % int(v)) if signed and int(v) > 0 else str(int(v))

## The town building that also teaches the spell of upgrade `key`, as a
## short line, or "" for an upgrade that is not such a spell or once the
## adventure is complete.
static func town_line(state: Dictionary, key: String) -> String:
	if not key.begins_with("spell:") or state.get("ending", "") != "":
		return ""
	for b in Town.BUILDINGS:
		if key.substr(6) in Town.BUILDINGS[b].get("spells", []):
			return "The %s in town teaches it too." % Town.BUILDINGS[b]["name"]
	return ""

## The whole card. `on_choose` runs when the player taps the button, which
## reads `button_text`. An empty `button_text` leaves the button out.
static func build(state: Dictionary, key: String, on_choose: Callable, button_text := "Choose") -> PanelContainer:
	var up: Dictionary = Progression.UPGRADES[key]
	var card := UI.vbox(8)
	card.custom_minimum_size = Vector2(380, 0)
	card.add_child(UI.label(Progression.lane_label(key), 17, UI.BLUE))
	card.add_child(title(up["name"], 24))
	var row := UI.hbox(16)
	row.custom_minimum_size.y = 92
	var art := picture(key, 84)
	if art != null:
		art.name = "Picture"
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(art)
	var f := figure(state, key)
	var nums := UI.vbox(0)
	nums.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var big := figure_label(f["to"] if f["from"] == "" else "%s → %s" % [f["from"], f["to"]], 48)
	big.name = "Figure"
	nums.add_child(big)
	var unit := UI.label(unit_text(key, f["unit"]), 18, UI.DIM)
	unit.name = "Unit"
	nums.add_child(unit)
	row.add_child(nums)
	card.add_child(row)
	var changes := spell_changes(state, key)
	if changes.is_empty():
		var line := UI.label(short_line(state, key), 18, UI.INK, true)
		line.name = "Line"
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(line)
	else:
		var spells := spell_lines(changes)
		spells.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(spells)
	var town := town_line(state, key)
	if town != "":
		var also := UI.label(town, 16, UI.DIM, true)
		also.name = "Town"
		card.add_child(also)
	if button_text != "":
		card.add_child(UI.large_button(button_text, on_choose))
	return UI.panel(card)
