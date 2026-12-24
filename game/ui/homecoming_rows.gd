extends RefCounted
## The families' homecoming as four rows on one story page. Each row has a
## gold candle mark, full if the hero saw the family's memory, a hearth mark, lit if
## Hester lit the family's hearth, the family's name in large type, and the
## family's line. A short caption over each column of marks names it. The rows
## come from `World.families_page()`.

const RewardIcon := preload("res://ui/reward_icon.gd")

## The size of a mark and the width of its column.
const MARK := 40.0
const COLUMN := 64.0
## The tint of a mark for something the player did not do.
const FADED := Color(0.55, 0.62, 0.8, 0.35)
## A gold candle stays gold when it fades.
const FADED_GOLD := Color(1, 1, 1, 0.4)
const TEXT_PX := 21
## The family's name beside its marks, and the width of that column.
const NAME_PX := 25
const NAME_COLUMN := 128.0
## Space between two families.
const ROW_GAP := 14

## The rows for `rows`. `fill` turns a line's placeholders into words, such
## as {hero} into the hero's name.
static func build(rows: Array, fill: Callable) -> VBoxContainer:
	var col := UI.vbox(ROW_GAP)
	col.name = "Families"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := UI.hbox(0)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for cap in ["Memory", "Hearth"]:
		var l := UI.label(cap, 15, UI.DIM)
		l.custom_minimum_size.x = COLUMN
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(l)
	col.add_child(head)
	for r in rows:
		var row := UI.hbox(0)
		row.name = "Family_" + String(r["id"])
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# The families are home, so every candle has turned gold. A memory that
		# the hero did not see shows faded.
		row.add_child(_mark("candle_gold", bool(r["seen"]), "Memory"))
		row.add_child(_mark("hearth", bool(r["warm"]), "Hearth"))
		var gap := Control.new()
		gap.custom_minimum_size.x = 10
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gap)
		var name := UI.heading(String(World.FAMILIES.get(r["id"], {}).get("house", "")), NAME_PX)
		name.name = "Name"
		name.custom_minimum_size.x = NAME_COLUMN
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name)
		var after := Control.new()
		after.custom_minimum_size.x = 14
		after.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(after)
		var line := UI.prose(String(fill.call(String(r["text"]))), TEXT_PX)
		line.name = "Line"
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		col.add_child(row)
	return col

## A mark in its column: full colour if `done`, faded if not. Its name ends
## in Lit or Cold to match.
static func _mark(kind: String, done: bool, what: String) -> CenterContainer:
	var box := CenterContainer.new()
	box.custom_minimum_size = Vector2(COLUMN, MARK)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.name = what + ("Lit" if done else "Cold")
	var icon := RewardIcon.new(kind, MARK)
	if not done:
		icon.modulate = FADED_GOLD if kind == "candle_gold" else FADED
	box.add_child(icon)
	return box
