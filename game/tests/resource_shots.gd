extends Node
## Screenshots of timber, stone and bell bronze: the map with a site, its
## camp and a find, the panel before the camp's battle, the material counters
## and their panel, the morning report, the town's top bar, a building card
## that lacks a material, a troop card with bell bronze, an armed Build
## button and a purchase at the market.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/resource_shots_main.gd \
##     -- --out=/tmp/resource_shots
## It never writes a save. `resource_shots_main.gd` starts it.

const TownScreen := preload("res://ui/town_screen.gd")

var out := "user://resource_shots"
var tag := ""
var game: Node
var main: Control
var holder: Control
var ts: Control

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://resource_shots_save.json"
	var vs := get_viewport().get_visible_rect().size
	tag = "%dx%d_" % [int(vs.x), int(vs.y)]
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait := 0.5) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	var path := "%s/%s%s.png" % [out, tag, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

## A main screen on the map, in a fresh game with `setup` applied.
func _map(setup: Callable, hero := World.START) -> void:
	_clear()
	await get_tree().process_frame
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	main.show_adventure()
	await _wait(0.4)
	var adv: Control = main.adventure
	adv.map.hero_px = adv.map._center(game.hero_pos())
	adv.map.center_on(adv.map.hero_px, true)
	game.changed.emit()

## A town screen in a fresh game with `setup` applied.
func _town(setup: Callable) -> void:
	_clear()
	await get_tree().process_frame
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	setup.call()
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().root.add_child(holder)
	ts = TownScreen.new()
	ts.at_town = true
	holder.add_child(ts)
	await _wait(0.3)

func _clear() -> void:
	if main != null and is_instance_valid(main):
		main.queue_free()
		main = null
	if holder != null and is_instance_valid(holder):
		holder.queue_free()
		holder = null
		ts = null

## The market lantern lit and the market open, the sawmill claimed.
func _market_and_sawmill() -> void:
	game.set_flag("moth")
	game.set_flag("lantern1")
	game.state["lanterns"] = 1
	game.state["done"]["glade_wisps"] = true
	game.state["done"]["lantern_market"] = true
	game.state["done"]["sawmill_camp"] = true
	game.state["done"]["sawmill"] = true
	game.state["town"]["built"]["market"] = true

func _run() -> void:
	Sound.reduced_motion = false
	# The opening view: the sawmill, its camp and a timber find by the road.
	await _map(func(): pass)
	await shot("01_map_site_camp_find", 1.0)

	# The panel before the camp's battle names what the site gives.
	main._confirm_guard(World.object_by_id("sawmill_camp"))
	await shot("02_site_panel", 0.9)

	# The material counters and their panel, with the market open.
	await _map(func():
		_market_and_sawmill()
		game.state["gold"] = 2600
		game.state["stock"] = {"timber": 5, "stone": 1, "bronze": 0})
	await shot("03_sidebar_materials", 0.8)
	main.adventure.open_stock()
	await shot("04_stock_panel", 0.9)
	var buy: Button = main.adventure.find_child("Buy_bronze", true, false)
	if buy != null:
		await _wait(0.7)
		buy.pressed.emit()
		await shot("05_stock_panel_buy_armed", 0.3)

	# The morning after the sawmill and the quarry sent their materials.
	await _map(func():
		_market_and_sawmill()
		game.state["done"]["quarry_camp"] = true
		game.state["done"]["quarry"] = true
		game.state["hero"]["mp"] = 0)
	main.adventure.day_change_scale = 1.0
	main.adventure._end_day()
	await shot("06_morning_report", 1.3)
	if main.adventure.day_changing():
		main.adventure._day_change.finish()

	# A claim: its store and daily gift rise from the hero.
	await _map(func():
		_market_and_sawmill()
		game.state["stock"] = {"timber": 5, "stone": 3, "bronze": 1})
	main._claimed("sawmill")
	main._show_find()
	await shot("07_claim_toast", 0.4)

	# The town: the top bar with the materials and their income.
	await _town(func():
		_market_and_sawmill()
		game.state["gold"] = 3000
		game.state["town"]["built"]["briar"] = true
		game.state["stock"] = {"timber": 1, "stone": 3, "bronze": 1})
	ts.show_page("buildings")
	await shot("08_town_top_bar", 1.0)
	# The Hill Stables lack a timber: the card shows the sawmill and a purchase.
	ts.focus_building("stables")
	await shot("09_card_lacking_timber", 0.8)
	var trade: Button = ts._cards["stables"].find_child("Trade_timber", true, false) if ts._cards.has("stables") else null
	if trade != null:
		trade.pressed.emit()
		await shot("10_market_trade_armed", 0.3)
		await _wait(0.5)
		trade.pressed.emit()
		await shot("11_after_trade", 0.8)
		var build := _button_in(ts._cards["stables"], "Build ·")
		if build != null:
			build.pressed.emit()
			await shot("12_build_armed_with_materials", 0.3)
	ts.open_stock()
	await shot("13_town_stock_panel", 0.9)

	# A troop card that costs bell bronze.
	await _town(func():
		_market_and_sawmill()
		game.state["gold"] = 3000
		game.state["town"]["built"]["briar"] = true
		game.state["town"]["built"]["stables"] = true
		game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 6, "hillrunner": 4}
		game.state["stock"] = {"timber": 1, "stone": 3, "bronze": 2})
	ts.show_page("troops")
	await shot("14_troops_bronze", 1.0)
	var card: Control = null
	for c in ts.find_children("*", "PanelContainer", true, false):
		if c.get_meta("troop", "") == "hillrunner":
			card = c
	if card != null:
		# The whole card with its Hire button, at the bottom of the view.
		var inner: Control = ts._scroll.get_child(0)
		var top := card.global_position.y - inner.global_position.y
		ts._scroll.scroll_vertical = int(maxf(0.0, top + card.size.y - ts._scroll.size.y + 8.0))
		await shot("15_hillrunner_card", 0.6)
	ts.open_hire_picker("hillrunner", 4)
	await shot("16_hire_picker_bronze", 0.8)

	# The steward skips the Bell Tower for stone and keeps bell bronze.
	await _town(func():
		game.set_flag("moth")
		game.state["lanterns"] = 1
		game.state["town"]["built"]["market"] = true
		game.state["gold"] = 3000
		game.state["town"]["plan"] = "defence"
		game.state["town"]["auto_build"] = true
		game.state["town"]["built"]["briar"] = true
		game.state["town"]["built"]["stables"] = true
		game.state["stock"] = {"timber": 5, "stone": 0, "bronze": 3})
	ts.show_page("steward")
	await shot("17_steward_skips", 1.0)
	_clear()
	await _wait(0.2)
	get_tree().quit(0)

func _button_in(n: Node, start: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(start) and (b as Button).is_visible_in_tree():
			return b
	return null
