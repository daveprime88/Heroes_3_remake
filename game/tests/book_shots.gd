extends Node
## Screenshots of the full-screen spellbook from the town, the hero sheet and
## a battle, the gold mark of a new spell in its four places, a log page
## find with its experience line and clue, the chest's experience, and the
## morning report with the days until the next recruits.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/book_shots_main.gd \
##     -- --out=/tmp/book_shots
## It never writes a save. `book_shots_main.gd` starts it.

var out := "user://book_shots"
var tag := ""
var game: Node
var main: Control

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://book_shots_save.json"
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

## Thea after the glade, with the Lamp Study built since she last opened
## the spellbook, so Mend and Lantern Ward are new to her.
func _new_spells() -> void:
	game.set_flag("moth")
	game.state["done"]["glade_wisps"] = true
	game.state["town"]["built"]["study"] = true
	for sp in Town.BUILDINGS["study"]["spells"]:
		if not sp in game.state["town"]["spells"]:
			game.state["town"]["spells"].append(sp)

## The main scene on the map, in a fresh game with `setup` applied.
func _map(cls: String, setup: Callable, hero := World.START) -> void:
	_clear()
	await get_tree().process_frame
	game.new_game(cls, 1234)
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

func _clear() -> void:
	if main != null and is_instance_valid(main):
		main.queue_free()
		main = null

func _press(root: Node, text: String) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree() and not (b as Button).disabled:
			(b as Button).pressed.emit()
			return true
	print("missing button ", text)
	return false

func _battle_turn(bs: Control) -> void:
	for i in 300:
		if bs._can_act() or bs.battle.outcome != "":
			return
		await _wait(0.05)

func _run() -> void:
	Sound.reduced_motion = false

	# The sidebar: a gold mark before the spells while one is new.
	await _map("spellcaster", _new_spells)
	await shot("01_mark_sidebar", 0.8)
	# The hero sheet opens the book over the whole screen. The new cards
	# carry the mark.
	var sheet: Control = main.adventure.open_sheet(-1)
	await _wait(0.3)
	_press(sheet, "Spellbook")
	await shot("02_book_from_hero_sheet", 1.2)
	main.get_child(-1).queue_free()
	await shot("03_sidebar_after_book", 0.6)

	# The town's Hero page: the mark on the new spell cards, then the book.
	await _map("spellcaster", _new_spells)
	main.show_town(true)
	await _wait(0.4)
	var ts: Control = main.get_child(-1)
	ts.show_page("hero")
	await shot("04_mark_hero_tab", 0.9)
	_press(ts, "Spellbook")
	await shot("05_book_from_town", 1.2)
	ts.handle_back()
	await shot("06_hero_tab_after_book", 0.6)

	# A battle: the mark on Spells, then the book over the whole field, then
	# a chosen spell shows its targets.
	await _map("spellcaster", _new_spells, Vector2i(8, 2))
	main.start_battle("glade_wisps")
	await _wait(0.6)
	var bs: Control = main.screen
	await _battle_turn(bs)
	await shot("07_mark_spells_button", 0.6)
	bs._open_spells()
	await shot("08_book_in_battle", 1.2)
	var book: Control = bs._spell_popup.find_child("Spellbook", true, false)
	if book != null and not book.cards["ember"].disabled:
		book.cards["ember"].pressed.emit()
		await shot("09_battle_targets_after_choice", 0.6)
	bs._clear_selection()
	await shot("10_spells_button_after_book", 0.4)

	# A log page by the glade: its experience line and its clue at the hero.
	var page := World.object_by_id("page_glade")
	await _map("guardian", func(): game.state["hero"]["xp"] = 0, page["pos"])
	main._on_reached(game.interact(page), page)
	await shot("11_log_page_find", 0.6)
	# The same page when it reaches a level: the line says so first.
	await _map("guardian", func(): game.state["hero"]["xp"] = 45, page["pos"])
	main._on_reached(game.interact(page), page)
	await shot("12_log_page_level_ready", 0.5)
	# The level-up, and then the clue once it is chosen.
	await shot("13_level_up_after_page", 1.4)
	for c in main.get_children():
		if c.has_meta("levelup"):
			await _wait(0.8)
			_press(c, "Choose")
	await shot("14_clue_after_level_up", 0.6)
	# The chest's experience.
	await _map("guardian", func(): game.state["hero"]["xp"] = 30, World.object_by_id("chest_crossroads")["pos"])
	game.apply_effect("chest_xp")
	main._xp_found(World.CHEST_XP, "", ResourceArt.texture("log_page"))
	await shot("15_chest_xp", 0.5)

	# The morning report on day 3: the days until the next recruits.
	await _map("guardian", func():
		game.state["day"] = 2
		game.state["hero"]["mp"] = 0)
	main.adventure.day_change_scale = 1.0
	main.adventure._end_day()
	await shot("16_morning_recruits_in", 0.75)
	if main.adventure.day_changing():
		main.adventure._day_change.finish()
	_clear()
	await _wait(0.2)
	get_tree().quit(0)
