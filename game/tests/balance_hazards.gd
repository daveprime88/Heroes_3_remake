extends SceneTree
## Checks for map hazards that the scripted routes cannot show, because the
## routes never lose at these places. Each check prints PASS when the hazard is
## absent and HAZARD when it is present. It changes nothing.
##
## Run from the game folder, with HOME pointing at a scratch folder:
##   Godot --headless --path . --script res://tests/balance_hazards.gd

var game: Node

func _initialize() -> void:
	game = root.get_node("Game")
	game.save_enabled = false
	_glade_wisps_after_a_defeat()
	_cloak_without_the_moth_guard()
	_optional_guards_on_the_main_road()
	quit(0)

func _report(ok: bool, name: String, detail: String) -> void:
	print("%s %s: %s" % ["PASS" if ok else "HAZARD", name, detail])

## Puts the hero on `from`, steps to `to` and returns what step_to said.
func _step(from: Vector2i, to: Vector2i) -> String:
	game.state["hero"]["pos"] = [from.x, from.y]
	game.state["hero"]["mp"] = 999
	return game.step_to(to, game.step_cost(from, to))

## Loses a battle against `guard_id` with a single Quay Guard.
func _lose_to(guard_id: String) -> void:
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	var b: Battle = game.begin_battle(guard_id)
	b.apply({"t": "auto"})
	game.finish_battle(b)

## After losing to the glade wisps, can the hero walk inside their zone to the
## moth and take it without a second fight?
func _glade_wisps_after_a_defeat() -> void:
	game.new_game("guardian", 1)
	var r := _step(Vector2i(8, 4), Vector2i(8, 3))
	_lose_to("glade_wisps")
	var r2 := _step(Vector2i(8, 3), Vector2i(8, 2))
	var moth: Dictionary = game.object_at(Vector2i(9, 1))
	var res := ""
	if r2 == "moved" and not moth.is_empty():
		res = game.interact(moth)
	var bypass: bool = game.flag("moth") and not game.state["done"].has("glade_wisps")
	_report(not bypass, "glade wisps", "enter=%s, step after defeat=%s, moth=%s, wisps beaten=%s" % [
		r, r2, res, game.state["done"].has("glade_wisps")])

## Does the moth guard protect the Fogwoven Cloak? The cloak at (21,19) has a
## free neighbour at (22,19), outside the guard's zone.
func _cloak_without_the_moth_guard() -> void:
	game.new_game("guardian", 2)
	var r := _step(Vector2i(23, 19), Vector2i(22, 19))
	var cloak: Dictionary = game.object_at(Vector2i(21, 19))
	if r == "moved" and not cloak.is_empty():
		game.interact(cloak)
	var free: bool = "cloak" in game.state["hero"]["artifacts"] and not game.state["done"].has("moth_guard")
	_report(not free, "moth guard", "step=%s, cloak taken without a fight=%s" % [r, free])

## Are the mill road drakes and the harbour squall on the only road? This
## lights the first two lanterns, then asks for the path to each next goal.
func _optional_guards_on_the_main_road() -> void:
	game.new_game("guardian", 3)
	game.set_flag("moth")
	game.state["lanterns"] = 2
	game.state["companion"] = "bram"
	game.set_flag("bridge_mended")
	game.set_flag("ferryman")
	for pair in [["mill_drakes", Vector2i(19, 9), Vector2i(21, 2)],
			["harbour_storm", Vector2i(27, 11), Vector2i(32, 15)]]:
		var p: Dictionary = game.find_path(pair[1], pair[2])
		var through := false
		for step in p["path"]:
			var g: Dictionary = game.guard_near(step)
			if not g.is_empty() and g["id"] == pair[0]:
				through = true
		_report(through, pair[0], "the shortest path from %s to %s %s its zone" % [
			pair[1], pair[2], "enters" if through else "avoids"])
