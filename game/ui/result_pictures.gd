extends RefCounted
## The pictures on the battle result: a tile for each stack with the number
## it lost, the experience as a bar toward the next level, the mana that the
## battle spent, and the lantern after a lantern battle.

const ResultTile := preload("res://ui/result_tile.gd")
const XpBar := preload("res://ui/xp_bar.gd")
const RewardIcon := preload("res://ui/reward_icon.gd")

const TILE := 76.0
const LEVEL_MARK := "Level up!"
## The mark when one battle gives more than one level, such as "2 levels up!".
const LEVELS_MARK := "%d levels up!"

## One tile for each stack of `side` in `battle`, in the order of the field.
static func army_row(battle: Battle, side: String) -> HBoxContainer:
	var row := UI.hbox(8)
	row.name = "PlayerTiles" if side == "player" else "EnemyTiles"
	for s in battle.stacks:
		if s["side"] == side:
			row.add_child(ResultTile.new(s["type"], int(s["start_count"]), int(s["count"]), TILE))
	return row

## "Experience: +N" with a bar from `before` to `after`. A "Level up!" mark
## shows when the bar fills, only if the hero reaches a new level. Two levels
## at once show "2 levels up!".
static func xp_row(gained: int, before: int, after: int) -> HBoxContainer:
	var row := UI.hbox(12)
	row.name = "Experience"
	var text := UI.label("Experience: +%d" % gained, 20, UI.BLUE)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var bar := XpBar.new(before, after, 250.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	if bar.level_rises():
		var levels: int = bar.levels_gained()
		var mark := UI.heading(LEVEL_MARK if levels == 1 else LEVELS_MARK % levels, 24 if levels == 1 else 21)
		mark.name = "LevelMark"
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.custom_minimum_size.x = 136
		mark.modulate.a = 0.0
		bar.filled.connect(func():
			if is_instance_valid(mark):
				mark.modulate.a = 1.0)
		row.add_child(mark)
	return row

## A blue drop with the hero's mana before and after the battle.
static func mana_row(before: int, after: int) -> HBoxContainer:
	var row := UI.hbox(10)
	row.name = "Mana"
	row.add_child(RewardIcon.new("mana", 30.0))
	var text := UI.label("Mana: %d → %d" % [before, after], 20, UI.BLUE)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	return row

## The lantern of a lantern battle: lit after a win, dark after a loss.
static func lantern(lit: bool) -> Control:
	var pic: Control = RewardIcon.new("lantern" if lit else "lantern_dark", 64.0)
	pic.name = "Lantern"
	return pic
