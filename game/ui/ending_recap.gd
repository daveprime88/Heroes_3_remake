extends RefCounted
## The adventure in pictures for the ending screen: the lanterns lit, the
## battles won, the hearths lit and the candle memories found, each with a
## count, and the companion's portrait. One line under it suggests the road
## not taken for another run. It reads only keys that every save has, or
## reads a missing key as empty.

const TownIcon := preload("res://ui/town_icon.gd")
const RewardIcon := preload("res://ui/reward_icon.gd")

const ICON := 44.0

## The counts the recap shows, from save `state`.
static func counts(state: Dictionary) -> Dictionary:
	var memories := 0
	var candles := 0
	for o in World.OBJECTS:
		if o["type"] == "candle":
			candles += 1
			if state.get("flags", {}).get("memory_" + String(o["id"]), false):
				memories += 1
	var hearths := 0
	for k in World.FAMILIES:
		if state.get("homes", {}).get(k, false):
			hearths += 1
	return {"lanterns": int(state.get("lanterns", 0)), "battles": int(state.get("battles_won", 0)),
		"hearths": hearths, "homes": World.FAMILIES.size(), "memories": memories, "candles": candles,
		"companion": String(state.get("companion", ""))}

## A line that invites another run along a road this one did not take.
static func invite(state: Dictionary) -> String:
	var hero: String = state.get("hero", {}).get("class", "")
	var other_hero: String = Progression.CLASSES["spellcaster" if hero == "guardian" else "guardian"]["name"]
	match String(state.get("companion", "")):
		"bram": return "Play again: take the marsh path with Odile, or begin as %s." % other_hero
		"odile": return "Play again: mend the bridge with Bram, or begin as %s." % other_hero
	return "Play again: travel with Bram or Odile, or begin as %s." % other_hero

static func build(state: Dictionary) -> VBoxContainer:
	var c := counts(state)
	var col := UI.vbox(6)
	col.name = "Recap"
	var row := UI.hbox(10)
	row.name = "RecapRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_cell("Lanterns", RewardIcon.new("lantern", ICON), str(c["lanterns"])))
	row.add_child(_cell("Battles won", TownIcon.new("melee", ICON), str(c["battles"])))
	row.add_child(_cell("Hearths lit", RewardIcon.new("hearth", ICON), "%d/%d" % [c["hearths"], c["homes"]]))
	# The families are home, so the candle is gold, as on the families page.
	row.add_child(_cell("Memories", RewardIcon.new("candle_gold", ICON), "%d/%d" % [c["memories"], c["candles"]]))
	if c["companion"] != "" and World.PEOPLE.has(c["companion"]):
		var name: String = String(World.PEOPLE[c["companion"]]["name"]).get_slice(",", 0)
		row.add_child(_cell(name, UI.portrait(c["companion"], int(ICON)), ""))
	col.add_child(row)
	var line := UI.label(invite(state), 17, UI.DIM, true)
	line.name = "Invite"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(line)
	return col

## One picture with its count beside it and a small name under both.
static func _cell(caption: String, pic: Control, count: String) -> VBoxContainer:
	var cell := UI.vbox(0)
	cell.name = caption.replace(" ", "")
	var top := UI.hbox(4)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(pic)
	if count != "":
		var n := UI.heading(count, 24)
		n.name = "Count"
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(n)
	cell.add_child(top)
	var cap := UI.label(caption, 14, UI.DIM)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(cap)
	return cell
