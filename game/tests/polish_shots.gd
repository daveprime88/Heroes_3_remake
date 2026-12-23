extends Node
## Screenshots of the last small fixes before version 0.5.0, so a reviewer
## can check them without playing: the Auto-send lines in the town, a paid
## home beside an unpaid one in a dark and a lit district, the morning report
## after a new dwelling, a locked troop card, the Free gain hint, the
## companion panel and the town hint for a gold ring.
##
## It needs a window, because headless runs do not render. Run from a copy
## of the game folder with a private HOME, for example:
##   Godot --path . --resolution 1280x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/polish_shots_main.gd -- --out=/tmp/polish
## Add --only=town, --only=hearths, --only=morning or --only=story for one
## group. Each file name starts with the window width. It never writes a
## save. `polish_shots_main.gd` starts it.

const TownScreen := preload("res://ui/town_screen.gd")
const CompanionChoice := preload("res://ui/companion_choice.gd")

var out := "user://polish_shots"
var only := ""
var game: Node
var main: Control
var holder: Control
var ts: Control
var tag := ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--only="):
			only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://polish_shots_save.json"
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait: float = 0.6) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	var path := "%s/%s%s.png" % [out, tag, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

func _run() -> void:
	tag = "%d_" % int(get_viewport().get_visible_rect().size.x)
	if only in ["", "town"]:
		await _town()
	if only in ["", "hearths"]:
		await _hearths()
	if only in ["", "morning"]:
		await _morning()
	if only in ["", "story"]:
		await _story()
	print("polish shots done")
	Sound.release_and_quit()

# --- Town ---------------------------------------------------------------------

func _open_town(at_town: bool, setup: Callable) -> void:
	if holder == null:
		holder = Control.new()
		holder.theme = UI.theme()
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(holder)
	if ts:
		ts.queue_free()
		await get_tree().process_frame
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	setup.call()
	ts = TownScreen.new()
	ts.at_town = at_town
	holder.add_child(ts)

## The Auto-send lines on the Troops tab and in the steward help, the locked
## Briar Scout card, and the Free gain hint on the Hero tab.
func _town() -> void:
	await _open_town(true, func():
		game.state["gold"] = 1500
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 4})
	ts.show_page("troops")
	await shot("troops_auto_send_on", 1.0)
	await _open_town(true, func():
		game.state["gold"] = 1500
		game.state["town"]["auto_send"] = true
		game.state["town"]["keep"] = "none")
	ts.show_page("troops")
	await _wait(0.3)
	ts._hire_some("quay_guard", 2, true)
	await shot("troops_auto_send_after_hire", 0.8)
	# Nobody waits in town, so the troop cards come first.
	await _open_town(true, func(): game.state["gold"] = 1500)
	ts.show_page("troops")
	await shot("troops_locked_briar_scout", 1.0)
	await _open_town(true, func():
		game.state["gold"] = 1500
		game.state["town"]["auto_send"] = true)
	ts.show_page("steward")
	await _wait(0.4)
	ts.open_steward_help()
	await shot("steward_help_auto_send_on", 0.6)
	await _open_town(false, func():
		game.state["hero"]["xp"] = 60
		game.state["hero"]["picks"] = [{"level": 2, "offers": ["defense", "spell:mend"], "pick": "spell:mend"}]
		Town.restore(game.state["town"], "study"))
	ts.show_page("hero")
	await shot("hero_free_gain_hint", 0.8)
	ts.queue_free()
	ts = null

# --- Map ----------------------------------------------------------------------

## A new main screen on the map in a fresh game, with `setup` applied and the
## hero on `hero`. The view centres on `look`, in tiles.
func _scene(hero_class: String, hero: Vector2i, look: Vector2, setup: Callable) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	game.new_game(hero_class, 1234)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)
	main.show_adventure()
	await get_tree().process_frame
	var mv: Control = main.adventure.map
	mv.hero_px = mv._center(hero)
	mv.center_on(look * 72.0, true)
	main.adventure._refresh()
	await _wait(0.3)

## The Morrow house with its hearth paid beside the Quill house without, in
## the dark harbour (two lanterns) and the lit harbour (three lanterns), then
## with reduced motion, and the Arden cottage by the castle.
func _hearths() -> void:
	for still in [false, true]:
		Sound.reduced_motion = still
		for lit in [2, 3]:
			await _scene("spellcaster", Vector2i(28, 8), Vector2(30.0, 10.4), func():
				game.set_flag("moth")
				game.state["lanterns"] = lit
				game.state["companion"] = "odile"
				game.state["homes"]["candle_morrow"] = true
				for c in [Vector2i(24, 10), Vector2i(31, 8), Vector2i(31, 11), Vector2i(31, 13)]:
					game._reveal_around(c))
			await shot("hearth_morrow_paid_quill_unpaid_%s%s" % ["lit" if lit == 3 else "dark", "_still" if still else ""], 0.8)
	Sound.reduced_motion = false
	await _scene("guardian", Vector2i(5, 8), Vector2(6.5, 7.0), func():
		game.state["homes"]["candle_steps"] = true
		game._reveal_around(Vector2i(5, 5)))
	await shot("hearth_arden_paid", 0.8)

## The night that Hester builds the Briar Range: the morning report shows the
## dwelling, what it gives each week and its first recruits.
func _morning() -> void:
	await _scene("guardian", World.START, Vector2(World.START) + Vector2(0.5, 0.5), func():
		game.state["gold"] = 1000
		game.state["town"]["plan"] = "defence"
		game.state["town"]["auto_build"] = true
		game.state["hero"]["mp"] = 0)
	var adv: Control = main.adventure
	adv.day_change_scale = 1.0
	adv._end_day()
	var dc: Control = adv._day_change
	dc.set_process(false)
	dc.advance(0.75 - dc.t)
	await shot("morning_new_dwelling", 0.3)
	dc.finish()

# --- Story --------------------------------------------------------------------

## The two companions side by side, and the town hint when every purchase
## would spend part of the reserve.
func _story() -> void:
	await _scene("spellcaster", Vector2i(12, 8), Vector2(12.5, 8.5), func():
		game.set_flag("moth")
		game.set_flag("lantern1"))
	main._meet_travellers()
	await shot("companion_choice", 0.9)
	main.get_child(-1).queue_free()
	await get_tree().process_frame
	await _scene("guardian", World.START, Vector2(World.START) + Vector2(0.5, 0.5), func():
		game.mark_hint("move")
		# The cheapest purchase is one Quay Guard for 60 gold, so every
		# purchase would spend part of the reserve.
		game.state["gold"] = int(game.state["town"]["reserve"]) + 50)
	main.adventure._offer_hint("")
	if game.town_spend() != "reserve":
		printerr("polish shots: the Town mark is not a ring")
	await shot("town_hint_reserve_ring", 0.5)
