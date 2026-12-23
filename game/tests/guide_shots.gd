extends Node
## Renders the map guidance in the sidebar and on the map, and saves
## screenshots: Goal next to the hero, the bars during the ending choice, the
## mark on a shown candle, the sidebar's touch areas, the three states of the
## Town dot and the minimap's mark on the tide road during the ledger scene.
##
## It needs a window, because headless runs do not render. Run from the game
## folder at each logical size, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/guide_shots_main.gd \
##     -- --out=/tmp/guide_shots
## It never writes a save, and it builds only the adventure screen.
## `guide_shots_main.gd` starts it once the autoloads exist.

const Adventure := preload("res://ui/adventure.gd")
const Dialogue := preload("res://ui/dialogue.gd")

var out := "user://guide_shots"
## With --only=goal, candle, sidebar, dot or ledger, only that part.
var only := ""
var game: Node
var holder: Control
var adv: Control
var _extra: Array = []

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--only="):
			only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://guide_shots_save.json"
	_run.call_deferred()

func _scene(hero_class: String, hero: Vector2i, setup: Callable) -> void:
	for n in _extra:
		if is_instance_valid(n):
			n.queue_free()
	_extra = []
	if adv:
		adv.queue_free()
		await get_tree().process_frame
	game.new_game(hero_class, 1234)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	adv = Adventure.new()
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0
	holder.add_child(adv)
	await get_tree().process_frame
	adv.map.hero_px = adv.map._center(hero)
	adv.map.center_on(adv.map.hero_px, true)
	adv._refresh()

func _add(n: Control) -> void:
	_extra.append(n)
	holder.add_child(n)

func shot(name: String, wait: float = 0.6) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	var path := "%s/%s.png" % [out, name]
	img.save_png(path)
	print("shot ", path, " ", img.get_size())

## The heaviest sidebar: seven stacks, a companion, a level-up waiting and a
## journey, so the action panel shows.
func _heavy() -> void:
	game.set_flag("moth")
	game.state["companion"] = "bram"
	game.state["hero"]["xp"] = 700
	game.state["hero"]["mp"] = 12
	game.state["army"] = []
	for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "quay_guard", "briar_scout"]:
		game.state["army"].append({"type": t, "count": 1240})

## Draws each touch area in the sidebar over the screen: the visible control
## in blue and the area that takes a tap in orange.
func _draw_hit_areas() -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var targets: Array = [adv._tracker, adv._look_buttons[0], adv._look_buttons[1]]
	layer.draw.connect(func():
		for t in targets:
			var c := t as Control
			var r := c.get_global_rect()
			layer.draw_rect(r, Color(0.3, 0.6, 1.0, 0.9), false, 1.0)
			var h: Rect2 = adv.hit_rect(c)
			layer.draw_rect(h, Color(1.0, 0.45, 0.1, 0.25))
			layer.draw_rect(h, Color(1.0, 0.45, 0.1, 1.0), false, 2.0)
			layer.draw_string(layer.get_theme_default_font(), h.position + Vector2(4, 14), "%dx%d" % [h.size.x, h.size.y], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1)))
	_add(layer)

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	if only in ["", "goal"]:
		await _goal()
	if only in ["", "candle"]:
		await _candle()
	if only in ["", "sidebar"]:
		await _sidebar()
	if only in ["", "dot"]:
		await _dot()
	if only in ["", "ledger"]:
		await _ledger()
	Sound.release_and_quit()

func _goal() -> void:
	var w := int(get_viewport().get_visible_rect().size.x)
	# Goal next to the hero: the first tap says that a second tap uses it.
	await _scene("guardian", Vector2i(8, 2), func():
		game.state["done"]["candle_steps"] = true
		game.state["done"]["glade_wisps"] = true)
	adv.look_at_goal()
	await shot("%d_goal_next_to_hero" % w)

	# The ending choice hides the objective and the hint line.
	await _scene("guardian", Vector2i(34, 6), func():
		game.set_flag("moth")
		game.state["companion"] = "bram"
		game.state["lanterns"] = 3
		game.set_flag("ferryman")
		game.state["pending_story"] = "lantern3_after")
	var d := Dialogue.new()
	d.setup(World.pages("lantern3_after", game.state))
	_add(d)
	await shot("%d_ending_choice_without_bars" % w, 1.0)

func _candle() -> void:
	var w := int(get_viewport().get_visible_rect().size.x)
	# A tap on the candles shows the Morrow candle and rings it.
	for reduced in [false, true]:
		Sound.reduced_motion = reduced
		await _scene("spellcaster", Vector2i(31, 5), func():
			game.set_flag("moth")
			game.state["lanterns"] = 2
			game.set_flag("lantern2")
			game.state["companion"] = "odile"
			game.set_flag("memory_candle_steps")
			game.set_flag("memory_candle_pell")
			game._reveal_around(Vector2i(29, 9)))
		adv.show_candle()
		await shot("%d_candle_shown%s" % [w, "_reduced_motion" if reduced else ""], 0.5)
	Sound.reduced_motion = false

func _sidebar() -> void:
	var w := int(get_viewport().get_visible_rect().size.x)
	# The sidebar's touch areas, plain and in the heaviest state.
	await _scene("guardian", World.START, func(): game.set_flag("moth"))
	await shot("%d_sidebar" % w)
	_draw_hit_areas()
	await shot("%d_sidebar_hit_areas" % w, 0.2)
	await _scene("guardian", World.START, _heavy)
	adv.map._tap(adv.map._center(Vector2i(12, 7)) - adv.map.cam)
	adv.map._tap(adv.map._center(Vector2i(12, 7)) - adv.map.cam)
	await shot("%d_sidebar_heavy" % w)
	_draw_hit_areas()
	await shot("%d_sidebar_heavy_hit_areas" % w, 0.2)

func _dot() -> void:
	var w := int(get_viewport().get_visible_rect().size.x)
	# The Town dot: nothing to buy, a purchase that keeps the reserve whole,
	# and only purchases that use the reserve. The cheapest purchase decides.
	game.new_game("guardian", 1234)
	var town: Dictionary = game.state["town"]
	var cheapest := 1 << 30
	for k in Town.BUILDINGS:
		if Town.can_build(town, k):
			cheapest = mini(cheapest, int(Town.BUILDINGS[k]["cost"]))
	for t in town["pool"]:
		if int(town["pool"][t]) > 0:
			cheapest = mini(cheapest, int(Creatures.t(t)["cost"]))
	var reserve := int(town["reserve"])
	for st in [["none", cheapest - 1], ["dot", reserve + cheapest], ["outline", reserve + cheapest - 1]]:
		await _scene("guardian", World.START, func():
			game.set_flag("moth")
			game.state["gold"] = st[1])
		print("%s: %d gold, %s" % [st[0], st[1], game.town_spend()])
		await shot("%d_town_dot_%s" % [w, st[0]], 0.3)

func _ledger() -> void:
	var w := int(get_viewport().get_visible_rect().size.x)
	# The ledger scene: the minimap rings the tide road that the mill raised.
	for reduced in [false, true]:
		Sound.reduced_motion = reduced
		await _scene("guardian", Vector2i(21, 3), func():
			game.set_flag("moth")
			game.state["companion"] = "bram"
			game.set_flag("bridge_mended")
			game.state["lanterns"] = 2
			game.set_flag("lantern2")
			game.state["pending_story"] = "lantern2_after")
		var ledger := Dialogue.new()
		ledger.setup(World.pages("lantern2_after", game.state))
		_add(ledger)
		await shot("%d_ledger_tide_road%s" % [w, "_reduced_motion" if reduced else ""], 0.9)
	Sound.reduced_motion = false
