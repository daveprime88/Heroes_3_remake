extends "res://tests/test_case.gd"
## The story flow through the real screens, with the save on disk. Each test
## writes a save, throws the screens away as a killed app would, and presses
## Continue on a new main screen.

var Main: Script = load("res://ui/main.gd")
var Dialogue: Script = load("res://ui/dialogue.gd")
var main: Control

func _frames(n: int = 2) -> void:
	for i in n:
		await game.get_tree().process_frame

## Stops the app: the screens go, and only the save on disk is left.
func _kill() -> void:
	if main != null and is_instance_valid(main):
		main.free()
	main = null
	game.state = {}

func _continue_game() -> void:
	_kill()
	main = Main.new()
	main.size = Vector2(1600, 720)
	game.get_tree().root.add_child(main)
	main._continue()
	await _frames()

func _dialogue() -> Control:
	for c in main.get_children():
		if c.get_script() == Dialogue and not c.is_queued_for_deletion():
			return c
	return null

func _levelup_open() -> bool:
	for c in main.get_children():
		if c.has_meta("levelup") and not c.is_queued_for_deletion():
			return true
	return false

## Reads every page of the open dialogue and returns its text.
func _read(d: Control) -> String:
	var out := []
	for p in d.pages:
		out.append(String(p["text"]))
	return "\n".join(out)

## Taps through to the end, or picks `effect` on the page with choices.
func _finish(d: Control, effect: String = "") -> void:
	if effect != "":
		d._choose(effect)
	else:
		d.index = d.pages.size()
		d._show()
	await _frames()

func _saved() -> Dictionary:
	return game._from_json(JSON.parse_string(FileAccess.get_file_as_string(game.save_path)))

func _new_save(cls: String, seed_value: int) -> void:
	game.new_game(cls, seed_value)
	game.state["pending_story"] = ""

## A lantern scene that was open when the app stopped still leads to the battle.
func test_resumed_lantern_scene_leads_to_battle() -> void:
	_new_save("guardian", 21)
	game.set_flag("moth")
	game.state["pending_story"] = "lantern1_before"
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null, "the scene is shown again")
	if d == null:
		return
	check(_read(d).contains("call its flame home"), "Mote's lantern line")
	await _finish(d)
	eq(game.state.get("battle", {}).get("setup", {}).get("object_id", ""), "lantern_market", "the battle started")
	check(main.screen != null and main.screen.has_method("_toggle_log"), "the battle screen is open")

## A kill after the last win, before Continue on the result screen, still asks
## for the ending. A kill during the homecoming replays it, and then the
## ending screen stays.
func test_last_win_then_kill_still_asks_for_the_ending() -> void:
	_new_save("spellcaster", 22)
	for f in ["moth", "lantern1", "lantern2", "ferryman"]:
		game.set_flag(f)
	game.state["lanterns"] = 2
	game.state["companion"] = "odile"
	game.state["army"] = [{"type": "bell_warden", "count": 80}, {"type": "briar_scout", "count": 60}]
	var b: Battle = game.begin_battle("lantern_breakwater")
	b.apply({"t": "auto"})
	eq(game.finish_battle(b)["outcome"], "win", "the last fight is won")
	await _continue_game()
	var d := _dialogue()
	check(d != null and d.pages.back().has("choices"), "the ending choice is shown")
	if d == null:
		return
	await _finish(d, "ending_flotilla")
	eq(_saved()["ending"], "flotilla", "ending saved")
	eq(_saved()["pending_story"], "ending", "homecoming pending")
	await _continue_game()
	d = _dialogue()
	check(d != null and _read(d).contains("scatter over the water"), "the homecoming replays")
	check(d != null and _read(d).contains("The marsh path will need a lantern"), "Odile at the ending")
	if d == null:
		return
	await _finish(d)
	eq(_saved()["pending_story"], "", "nothing pending after the homecoming")
	check(main.screen != null and not main.screen.has_meta("title") and main.screen != main.adventure, "the ending screen is shown")

## A save from before this change, with three lanterns and no ending, asks for
## the ending on Continue.
func test_three_lanterns_without_an_ending_asks_again() -> void:
	_new_save("guardian", 23)
	game.state["lanterns"] = 3
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null and _read(d).contains("How should the harbour keep its light?"), "the ending choice is shown")

## The level-up waits until the victory scene ends.
func test_level_up_waits_for_the_victory_scene() -> void:
	_new_save("spellcaster", 24)
	game.set_flag("moth")
	game.state["hero"]["xp"] = 200
	game.state["pending_story"] = "lantern1_after"
	game.save()
	await _continue_game()
	check(_dialogue() != null, "the victory scene is shown")
	check(not _levelup_open(), "no level-up on top of the scene")
	await _finish(_dialogue())
	check(_levelup_open(), "the level-up opens after the scene")

## Hester's offer comes back after a kill. Paying saves once, and a later
## visit shows the lit hearth instead of a second charge.
func test_home_offer_survives_a_kill_and_charges_once() -> void:
	_new_save("guardian", 25)
	game.state["gold"] = 1000
	game.glimmer_candle("candle_pell")
	game.state["pending_story"] = "memory_pell"
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null and d.pages.back().get("choices", []).size() == 2, "the offer is shown again")
	if d == null:
		return
	await _finish(d, "home:candle_pell")
	var s := _saved()
	eq(int(s["gold"]), 700, "300 gold paid")
	eq(s.get("homes", {}), {"candle_pell": true}, "home saved")
	eq(s["pending_story"], "", "nothing pending")
	game.state["pending_story"] = "memory_pell"
	game.save()
	await _continue_game()
	d = _dialogue()
	check(d != null and not d.pages.back().has("choices"), "no second offer")
	check(d != null and _read(d).contains("A fire burns in the Pell hearth"), "the hearth is lit")
	if d != null:
		await _finish(d)
	eq(int(_saved()["gold"]), 700, "no second charge")

## The ledger guess and the companion choice are saved with the scene's end.
func test_ledger_guess_and_companion_survive_a_kill() -> void:
	_new_save("guardian", 26)
	game.state["pending_story"] = "lantern2_after"
	game.state["lanterns"] = 2
	game.save()
	await _continue_game()
	await _finish(_dialogue(), "guess_hester")
	eq(_saved()["guess"], "hester", "guess saved")
	game.state["pending_story"] = "odile"
	game.save()
	await _continue_game()
	await _finish(_dialogue(), "recruit_odile")
	var s := _saved()
	eq(s["companion"], "odile", "companion saved")
	eq(s["pending_story"], "", "nothing pending")

## The chest pays once, even if the app stops while its choice is open.
func test_chest_pays_once_after_a_kill() -> void:
	_new_save("guardian", 27)
	game.set_flag("moth")
	game.state["pending_story"] = "chest"
	game.save()
	var gold := int(game.state["gold"])
	await _continue_game()
	await _finish(_dialogue(), "chest_gold")
	var s := _saved()
	eq(int(s["gold"]), gold + 300, "chest gold once")
	check(s["done"].has("chest_crossroads"), "chest taken")
	await _continue_game()
	check(_dialogue() == null, "the chest is not offered again")
	_kill()

## Puts the hero at Callum's story with `gold`, after his reveal, as if the
## app stopped while the story was open.
func _at_callum(gold: int) -> void:
	_new_save("guardian", 28)
	for f in ["moth", "lantern1", "lantern2", "ferryman"]:
		game.set_flag(f)
	game.state["lanterns"] = 2
	game.state["gold"] = gold
	game.state["pending_story"] = "ferryman"
	game.save()

## Hester's list of cold hearths comes back after a kill until the player
## answers. With 700 gold and four cold hearths, one tap lights Arden and Pell
## and leaves 100 gold. The payment, the answer and the cleared story are in
## one save, so another visit to Callum neither charges nor asks again.
func test_hearths_offer_survives_a_kill_and_charges_once() -> void:
	_at_callum(700)
	await _continue_game()
	var d := _dialogue()
	check(d != null and d.pages.back()["who"] == "hester", "Hester's list ends Callum's story")
	await _continue_game()
	d = _dialogue()
	check(d != null and d.pages.back().get("choices", []).size() == 2, "the list is offered again after a kill")
	if d == null:
		return
	await _finish(d, "hearths:candle_steps,candle_pell")
	var s := _saved()
	eq(int(s["gold"]), 100, "two hearths paid")
	eq(s.get("homes", {}), {"candle_steps": true, "candle_pell": true}, "Arden and Pell lit")
	check(s["flags"].get(World.HEARTHS_FLAG, false), "the answer is saved")
	eq(s["pending_story"], "", "nothing pending")
	game.state["pending_story"] = "ferryman"
	game.save()
	await _continue_game()
	d = _dialogue()
	check(d != null and d.pages.back()["who"] != "hester", "no second list on another visit")
	if d != null:
		await _finish(d)
	eq(int(_saved()["gold"]), 100, "no second charge")

## Declining Hester's list is free and saved with the end of the story. The
## list does not come back, but each candle still offers its own hearth.
func test_hearths_decline_is_free_and_final() -> void:
	_at_callum(1500)
	await _continue_game()
	var d := _dialogue()
	if d == null:
		check(false, "Callum's story is shown")
		return
	await _finish(d, "hearths_later")
	var s := _saved()
	eq(int(s["gold"]), 1500, "no charge")
	eq(s.get("homes", {}), {}, "no hearth lit")
	check(s["flags"].get(World.HEARTHS_FLAG, false), "the answer is saved")
	eq(s["pending_story"], "", "nothing pending")
	game.glimmer_candle("candle_quill")
	game.state["pending_story"] = "memory_quill"
	game.save()
	await _continue_game()
	d = _dialogue()
	check(d != null and d.pages.back().get("choices", []).size() == 2, "the Quill candle still offers its hearth")
	_kill()

func _control(title: String) -> Button:
	for node in main.find_children("*", "Button", true, false):
		if node.text == title and node.is_visible_in_tree() and not node.is_queued_for_deletion():
			return node
	return null

## A new level cannot hide the homecoming. Both upgrades are still available
## after a restart and each tap spends exactly one pending choice.
func test_final_rewards_can_wait_until_after_the_homecoming() -> void:
	_new_save("spellcaster", 56)
	game.state["hero"]["xp"] = Progression.LEVEL_XP[2]
	game.state["lanterns"] = 3
	game.state["ending"] = "beacon"
	game.state["pending_story"] = "ending"
	game.save()
	await _continue_game()
	await _finish(_dialogue())
	check(main.screen.has_meta("ending") and not _levelup_open(), "the painting comes first")
	eq(Progression.pending_levels(_saved()), 2, "two upgrades saved")
	_control("Choose upgrade").pressed.emit()
	check(_levelup_open() and _control("Decide later") != null, "the reward is optional")
	main._on_back()
	await _frames()
	check(not _levelup_open(), "Back saves both choices for later")
	await _continue_game()
	check(not _levelup_open(), "Continue shows the same homecoming")
	for remaining in [1, 0]:
		_control("Choose upgrade").pressed.emit()
		for label in main.get_child(-1).find_children("*", "Label", true, false):
			check(not label.text.contains("in town"), "no visit to a closed town promised")
		var choose := _control("Choose")
		choose.pressed.emit()
		choose.pressed.emit()
		await _frames()
		eq(Progression.pending_levels(_saved()), remaining, "only one upgrade per choice")
		check(main.screen.has_meta("ending") and not _levelup_open(), "return to the painting after every pick")
	await _continue_game()
	check(_control("Choose upgrade") == null, "no empty reward panel")
	_control("View hero").pressed.emit()
	check(main.get_child(-1).has_meta("hero_sheet"), "inspect the final army")
	_control("Spellbook").pressed.emit()
	check(main.get_child(-1).find_child("Spellbook", true, false) != null, "review learned spells after the ending")
	for step in 2:
		main._on_back()
		await _frames()
	check(main.get_child(-1).has_meta("ending"), "Back returns to the finished campaign")
