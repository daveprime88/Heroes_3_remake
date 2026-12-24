extends Node
## Screenshots of the fixes after the 0.6.0 reviews: the reserve question
## before a market purchase in the town and on the map, the morning line that
## says what Hester keeps, the materials hint, the detour hint beside the
## day's news, the missing material on a troop card, "Maximum mana" on the
## Hero tab, the Defence keep on the Steward tab, and the spellbook's
## backdrop over the strip beside a cutout in a battle, in the town and from
## the hero sheet.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/r3_fix_shots_main.gd \
##     -- --out=/tmp/r3_fix_shots
## The cutout pictures leave a strip of CUTOUT units on the left, as Android
## safe margins do, on a grey ground, so a backdrop that does not reach the
## edge of the window shows. It never writes a save.

const TownScreen := preload("res://ui/town_screen.gd")
const Adventure := preload("res://ui/adventure.gd")
const DayChange := preload("res://ui/day_change.gd")
const BattleScreen := preload("res://ui/battle_screen.gd")
const CUTOUT := 64.0

var out := "user://r3_fix_shots"
var tag := ""
var game: Node
var holder: Control
var ground: ColorRect

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_node("/root/Sound").reduced_motion = true
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://r3_fix_shots_save.json"
	var vs := get_viewport().get_visible_rect().size
	tag = "%dx%d" % [int(vs.x), int(vs.y)]
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait := 0.6) -> void:
	await _wait(wait)
	for i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/%s_%s.png" % [out, tag, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

## An empty holder for the next screen. With `cutout`, it leaves a strip on
## the left of the window, as the main screen does beside a phone's cutout.
func _fresh_holder(cutout := false) -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame
	ground = ColorRect.new()
	ground.color = Color(0.5, 0.5, 0.5) if cutout else Color.BLACK
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_left = CUTOUT if cutout else 0.0
	add_child(holder)

func _new_game(cls := "guardian") -> void:
	game.new_game(cls, 1234)
	game.state["pending_story"] = ""

func _town(page: String, at_town := true) -> Control:
	var ts: Control = TownScreen.new()
	ts.at_town = at_town
	holder.add_child(ts)
	await get_tree().process_frame
	ts.show_page(page)
	await get_tree().process_frame
	return ts

func _adventure(hero: Vector2i) -> Control:
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	var adv: Control = Adventure.new()
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0
	holder.add_child(adv)
	adv.map.hero_px = adv.map._center(hero)
	adv.map.center_on(adv.map.hero_px, true)
	game.changed.emit()
	await _wait(0.3)
	return adv

func _tap_cell(adv: Control, cell: Vector2i) -> void:
	var mv: Control = adv.map
	var px: Vector2 = mv._center(cell) - mv.cam
	if not Rect2(Vector2(40, 90), mv.size - Vector2(80, 180)).has_point(px):
		mv.center_on(mv._center(cell), true)
		px = mv._center(cell) - mv.cam
	mv._tap(px)

func _run() -> void:
	await _market_questions()
	await _keep_line()
	await _materials_hint()
	await _detour_hint()
	await _troops_lack()
	await _hero_mana()
	await _steward_keep()
	await _spellbooks()
	print("done")
	get_tree().quit()

## Item 2: each market Buy that would dip into the reserve asks first.
func _market_questions() -> void:
	# A building card: 600 gold and a reserve of 500, 1 timber for 200 gold.
	await _fresh_holder()
	_new_game()
	game.state["gold"] = 600
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["market"] = true
	game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1}
	var ts := await _town("buildings")
	var trade: Button = ts._cards["stables"].find_child("Trade_timber", true, false)
	ts._reveal(ts._cards["stables"])
	await shot("02a_market_card_before_tap")
	trade.pressed.emit()
	await shot("02b_market_card_reserve_question")
	# A closer look: 3 stone for 600 gold with 900 gold.
	await _fresh_holder()
	_new_game()
	game.state["gold"] = 900
	for k in ["briar", "stables", "market"]:
		game.state["town"]["built"][k] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 1}
	ts = await _town("buildings")
	ts.open_building("belltower")
	await shot("02c_market_look_before_tap")
	(ts._dialog.find_child("Trade_stone", true, false) as Button).pressed.emit()
	await shot("02d_market_look_reserve_question")
	# The panel of gold and materials in the town.
	await _fresh_holder()
	_new_game()
	game.state["gold"] = 600
	game.state["town"]["built"]["market"] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	ts = await _town("steward")
	ts.open_stock()
	await _wait(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.2)
	(ts.get_node("StockPanel").find_child("Buy_timber", true, false) as Button).pressed.emit()
	await shot("02e_market_town_panel_reserve_question", 0.2)
	# The same panel on the map: 1 bell bronze for 350 gold with 700 gold.
	await _fresh_holder()
	_new_game()
	game.state["gold"] = 700
	game.state["town"]["built"]["market"] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	var adv := await _adventure(World.START)
	adv.open_stock()
	await _wait(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.2)
	(adv.get_node("StockPanel").find_child("Buy_bronze", true, false) as Button).pressed.emit()
	await shot("02f_market_map_panel_reserve_question", 0.2)

## Item 4: the morning line says what Hester keeps for a Bell Warden.
func _keep_line() -> void:
	await _fresh_holder()
	_new_game()
	var s: Dictionary = game.state
	s["gold"] = 5000
	s["stock"] = {"timber": 0, "stone": 2, "bronze": 2}
	s["town"]["plan"] = "defence"
	s["town"]["auto_build"] = true
	for k in ["briar", "stables", "belltower", "granary", "hall", "inn", "study", "lookout", "library"]:
		Town.restore(s["town"], k)
	var adv := await _adventure(World.START)
	var news := Town.process_days(s, int(s["town"]["last_day"]) + 1)
	var report := DayChange.items(news, {}, s)
	var dc: Control = DayChange.new()
	dc.setup(int(s["town"]["last_day"]), report, false, false, true)
	adv.add_child(dc)
	await shot("04_morning_line_keeps_for_a_warden", 1.5)

## Item 5: the one-time materials hint, in the words of the building cards.
func _materials_hint() -> void:
	await _fresh_holder()
	_new_game()
	for k in ["move", "end_day", "town"]:
		game.mark_hint(k)
	game.state["town"]["plan"] = "defence"
	game.state["town"]["built"]["briar"] = true
	game.state["gold"] = 5000
	game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1}
	var adv := await _adventure(World.START)
	adv._offer_hint("")
	await shot("05_materials_hint")

## Item 7: after a camp, the storm spirits come into view, and the detour
## line leaves room for the day's news below it.
func _detour_hint() -> void:
	await _fresh_holder()
	_new_game()
	game.set_flag("moth")
	game.set_flag("lantern1")
	game.set_flag("companion")
	game.set_flag("bridge_mended")
	game.state["companion"] = "bram"
	game.state["lanterns"] = 2
	game.state["day"] = 5
	game.state["hero"]["mp"] = 0
	var adv := await _adventure(Vector2i(22, 8))
	var goal: Vector2i = World.object_by_id("ferryman")["pos"]
	_tap_cell(adv, goal)
	_tap_cell(adv, goal)
	await adv.walk_on()
	await shot("07a_detour_after_a_camp_with_news")
	# The way round the reed drakes on the mill road, counted in moves.
	await _fresh_holder()
	_new_game()
	game.state["hero"]["mp"] = 8
	adv = await _adventure(Vector2i(19, 9))
	_tap_cell(adv, Vector2i(19, 1))
	_tap_cell(adv, Vector2i(19, 1))
	await shot("07b_detour_moves_longer")

## Item 8: the material that a troop card lacks, in 18-unit type.
func _troops_lack() -> void:
	await _fresh_holder()
	_new_game()
	game.state["gold"] = 4200
	for k in Town.BUILDINGS:
		Town.restore(game.state["town"], k)
	game.state["town"]["pool"] = {"quay_guard": 6, "briar_scout": 4, "hillrunner": 2, "bell_warden": 1}
	game.state["town"]["garrison"] = {"quay_guard": 12, "briar_scout": 8, "hillrunner": 4, "bell_warden": 2}
	game.state["stock"] = {"timber": 4, "stone": 4, "bronze": 0}
	await _town("troops")
	await shot("08_troops_missing_bronze")

## Item 9: the Knowledge choice on the Hero tab says "Maximum mana".
func _hero_mana() -> void:
	await _fresh_holder()
	_new_game("spellcaster")
	game.state["hero"]["xp"] = Progression.LEVEL_XP[3]
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["knowledge", "attack"], "pick": "knowledge"},
		{"level": 3, "offers": ["power", "spell:haste"], "pick": "power"}]
	var ts := await _town("hero")
	await get_tree().process_frame
	var pick: Control = ts._scroll.find_child("Pick_0", true, false)
	ts._scroll.scroll_vertical = int(pick.global_position.y - ts._scroll.get_child(0).global_position.y) - 40
	await shot("09_hero_tab_maximum_mana")

## Item 3: the Steward tab names the stone that the Defence plan keeps.
func _steward_keep() -> void:
	await _fresh_holder()
	_new_game()
	game.state["gold"] = 3000
	game.state["town"]["plan"] = "defence"
	game.state["town"]["auto_build"] = true
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["stables"] = true
	game.state["stock"] = {"timber": 5, "stone": 3, "bronze": 3}
	await _town("steward")
	await shot("03a_steward_keeps_stone_and_bronze")
	game.state["stock"] = {"timber": 5, "stone": 0, "bronze": 3}
	await _fresh_holder()
	await _town("steward")
	await shot("03b_steward_skips_and_keeps")

## Item 10: the spellbook's backdrop covers the strip beside a cutout in a
## battle, in the town and from the hero sheet.
func _spellbooks() -> void:
	await _fresh_holder(true)
	_new_game("spellcaster")
	var b := Battle.new()
	b.setup({"player": [{"type": "quay_guard", "count": 10}], "enemy": [{"type": "fog_wisp", "count": 7}],
		"hero": {"attack": 1, "defense": 1, "power": 2, "mana": 30, "luck": 0, "morale": 0,
			"spells": ["glimmer", "ember", "mend", "starfall"]}, "seed": 21, "obstacles": 0})
	b.start()
	var bs: Control = BattleScreen.new()
	bs.setup(b, "glade_wisps")
	holder.add_child(bs)
	await _wait(0.5)
	for i in 20:
		if not bs._playing:
			break
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = Vector2(10, 10)
			bs._gui_input(e)
		await _wait(0.2)
	await shot("10a_battle_cutout_field")
	bs._open_spells()
	await shot("10b_battle_cutout_spellbook")
	await _fresh_holder(true)
	_new_game("spellcaster")
	var ts := await _town("hero")
	ts._open_spellbook()
	await shot("10c_town_cutout_spellbook")
	await _fresh_holder(true)
	_new_game("spellcaster")
	var adv := await _adventure(World.START)
	var sheet: Control = adv.open_sheet(-1)
	await get_tree().process_frame
	for button in sheet.find_children("*", "Button", true, false):
		if button.text == "Spellbook":
			button.pressed.emit()
	await shot("10d_hero_sheet_cutout_spellbook")
