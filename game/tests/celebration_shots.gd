extends Node
## Saves screenshots of the four reward moments: the lantern lit on the map,
## the battle result in pictures, the level-up cards and the ending recap.
##
## It needs a window, because headless runs do not render. Run from a copy of
## the game folder with a private HOME, for example at the Pixel 6a size:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/celebration_shots_main.gd -- --out=/tmp/celebrations
## It never writes a save.

const LanternMoment := preload("res://ui/lantern_moment.gd")

var out := "user://celebration_shots"
var game: Node
var main: Control
var shot_i := 0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://celebration_shots_save.json"
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, settle := 0.3) -> void:
	if settle > 0.0:
		await _wait(settle)
	await RenderingServer.frame_post_draw
	shot_i += 1
	var vp := get_viewport().get_visible_rect().size
	var path := "%s/%02d_%s_%dx%d.png" % [out, shot_i, name, int(vp.x), int(vp.y)]
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

func _fresh(hero_class: String, seed_value: int) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	game.new_game(hero_class, seed_value)
	game.state["pending_story"] = ""
	main = load("res://ui/main.gd").new()
	get_tree().root.add_child(main)

func _moment() -> Node:
	for c in main.get_children():
		if c.get_script() == LanternMoment and not c.is_queued_for_deletion():
			return c
	return null

## The lantern moment after the market lantern battle, held still at set
## times so each phase can be seen.
func _lantern_moment(reduced: bool) -> void:
	await _fresh("guardian", 1234)
	game.set_flag("moth")
	for id in ["glade_wisps", "candle_steps"]:
		game.state["done"][id] = true
	game.state["hero"]["pos"] = [10, 18]
	game._reveal_around(Vector2i(10, 18))
	game._reveal_around(Vector2i(11, 20))
	main.show_adventure()
	await _wait(0.6)
	# Move the view away from the lantern, so the glide shows.
	main.adventure.map.cam += Vector2(-260, -200)
	main.adventure.map.cam = main.adventure.map.clamp_cam(main.adventure.map.cam)
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = reduced
	main.start_battle("lantern_market")
	await _wait(0.3)
	var bs: Control = main.screen
	for s in bs.battle.stacks:
		if s["side"] == "enemy":
			s["count"] = 0
	bs.battle.outcome = "win"
	bs._show_result()
	await shot("result_lantern_win", 1.3)
	main._after_battle(bs._res)
	var m := _moment()
	m.set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	var times := [0.02, 0.5, 1.1, 1.4, 1.75] if not reduced else [0.0, 0.15]
	var at := 0.0
	for t in times:
		m._process(t - at)
		at = t
		await shot("lantern_moment_%s_%.2fs" % ["reduced" if reduced else "play", t], 0.0)
	m.set_process(true)
	await _wait(LanternMoment.DURATION)
	await shot("lantern_moment_then_scene")
	Sound.reduced_motion = was

## A won battle at `id` with every enemy defeated and `lost` creatures lost
## from the first stack, or a defeat.
func _result(id: String, xp: int, win: bool, name: String, lost: int = 3) -> void:
	await _fresh("guardian", 77)
	game.state["army"] = [{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 7}, {"type": "hillrunner", "count": 2}]
	game.state["hero"]["xp"] = xp
	main.show_adventure()
	await _wait(0.3)
	main.start_battle(id)
	await _wait(0.3)
	var bs: Control = main.screen
	for s in bs.battle.stacks:
		if s["side"] == "enemy":
			s["count"] = 0 if win else maxi(1, int(s["start_count"]) - 2)
	for s in bs.battle.stacks:
		if s["side"] == "player":
			s["count"] = maxi(0, int(s["start_count"]) - lost) if win else 0
			if win:
				break
	bs.battle.outcome = "win" if win else "lose"
	bs._show_result()
	await shot(name, 1.4)

func _levelup(hero_class: String, xp: int, picks: Array, name: String) -> void:
	await _fresh(hero_class, 1234)
	game.state["hero"]["xp"] = xp
	for p in picks:
		var lvl: int = game.state["hero"]["picks"].size() + 2
		var o := Progression.offers(game.state, lvl)
		Progression.choose(game.state, o[p])
	main.show_adventure()
	await _wait(0.6)
	await shot(name)

## The first seed whose level 2 offers a spell, so a spell card shows.
func _spell_card() -> void:
	for s in range(1, 200):
		game.new_game("spellcaster", s)
		if String(Progression.offers(game.state, 2)[0]).begins_with("spell:"):
			await _fresh("spellcaster", s)
			game.state["hero"]["xp"] = 60
			main.show_adventure()
			await _wait(0.6)
			await shot("levelup_spell_card")
			return

func _ending() -> void:
	await _fresh("spellcaster", 1234)
	game.state["lanterns"] = 3
	game.state["ending"] = "flotilla"
	game.state["companion"] = "odile"
	game.state["battles_won"] = 9
	game.state["homes"] = {"candle_steps": true, "candle_pell": true, "candle_morrow": true}
	for id in ["candle_steps", "candle_pell", "candle_morrow", "candle_quill"]:
		game.set_flag("memory_" + id)
	game.state["hero"]["xp"] = 480
	for i in 3:
		var lvl: int = game.state["hero"]["picks"].size() + 2
		Progression.choose(game.state, Progression.offers(game.state, lvl)[0])
	main.show_ending()
	await shot("ending_recap", 0.6)
	await _fresh("guardian", 99)
	game.state["lanterns"] = 3
	game.state["ending"] = "beacon"
	game.state["battles_won"] = 6
	game.state["hero"]["xp"] = 720
	main.show_ending()
	await shot("ending_recap_no_companion_upgrades_waiting", 0.6)

func _run() -> void:
	await _wait(0.5)
	await _lantern_moment(false)
	await _lantern_moment(true)
	await _result("glade_wisps", 0, true, "result_win_level_up")
	await _result("glade_wisps", 300, true, "result_win_no_level", 0)
	await _result("bridge_sentries", 0, false, "result_defeat")
	await _levelup("spellcaster", 60, [], "levelup_spellcaster_2")
	await _levelup("guardian", 160, [0], "levelup_guardian_3")
	await _levelup("spellcaster", 300, [0, 1], "levelup_spellcaster_4")
	await _spell_card()
	await _ending()
	print("celebration shots done")
	Sound.release_and_quit()
