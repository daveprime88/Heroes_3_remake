extends RefCounted
## A creature's strengths as icons with numbers. The town's unit look and the
## army cards in the hero sheet on the map both use it, so a creature looks
## the same on every screen.

const TownIcon := preload("res://ui/town_icon.gd")

## Health, attack, defence, damage, speed, and shots or melee, in a grid of
## three columns. Each cell carries its stat as the meta "stat".
static func stat_grid(t: String, icon_px := 34.0, value_px := 22) -> GridContainer:
	var info := Creatures.t(t)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.name = "Stats"
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10)
	var shots := int(info["shots"])
	for s in [["health", str(int(info["hp"])), "Health"], ["attack", str(int(info["atk"])), "Attack"],
			["defence", str(int(info["def"])), "Defence"], ["damage", "%d–%d" % [int(info["dmin"]), int(info["dmax"])], "Damage"],
			["speed", str(int(info["speed"])), "Speed"],
			["shots" if shots > 0 else "melee", str(shots) if shots > 0 else "Melee", "Shots" if shots > 0 else "Fights close"]]:
		var cell := UI.hbox(8)
		cell.set_meta("stat", s[0])
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(TownIcon.new(s[0], icon_px))
		var txt := UI.vbox(0)
		txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var value := UI.label(s[1], value_px, UI.INK)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		txt.add_child(value)
		var what := UI.label(s[2], 16, UI.DIM)
		what.autowrap_mode = TextServer.AUTOWRAP_OFF
		txt.add_child(what)
		cell.add_child(txt)
		grid.add_child(cell)
	return grid
