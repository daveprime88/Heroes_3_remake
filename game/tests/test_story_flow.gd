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
	# A pending victory scene plays its lantern moment first. Skip it.
	for c in main.get_children():
		if c.has_meta("lantern_moment") and not c.is_queued_for_deletion():
			c.skip()
			await _wait(c.HOLD + 0.1)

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

## A lantern scene that was open when the app stopped ends on Fight or Not
## yet, as it does on the map. No battle exists until Fight. Not yet returns
## to the map with nothing pending. Fight starts one battle, also when two
## taps arrive in one frame.
func test_resumed_lantern_scene_asks_fight_or_not_yet() -> void:
	for answer in ["Not yet", "Fight"]:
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
		eq(game.state.get("battle", {}), {}, "no battle before the player chooses")
		var b := _button_in(main, answer)
		check(b != null, "the resumed scene offers %s" % answer)
		if b == null:
			return
		check(b.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s waits before it takes a tap" % answer)
		if answer == "Not yet":
			b.pressed.emit()
			await _frames()
			eq(game.state.get("battle", {}), {}, "Not yet starts no battle")
			check(main.screen == main.adventure and _button_in(main, "Fight") == null, "Not yet returns to the map")
			eq(_saved()["pending_story"], "", "nothing pending after Not yet")
			continue
		b.pressed.emit()
		var first: Control = main.screen
		b.pressed.emit()
		await _frames()
		eq(game.state.get("battle", {}).get("setup", {}).get("object_id", ""), "lantern_market", "Fight starts the battle")
		check(main.screen == first and main.screen.has_method("_toggle_log"), "two presses on Fight open one battle screen")
	_kill()

## The mill and breakwater scenes ask the same after a restart as the market
## scene: no battle until Fight, and the breakwater panel keeps its moth
## reminder. Fight starts that lantern's battle.
func test_every_resumed_lantern_scene_asks_before_the_battle() -> void:
	for n in [2, 3]:
		var lamp := {}
		for o in World.OBJECTS:
			if o["type"] == "lantern" and int(o["lantern"]) == n:
				lamp = o
		_new_save("spellcaster", 60 + n)
		for f in ["moth", "lantern1", "companion"] + (["lantern2", "ferryman"] if n == 3 else []):
			game.set_flag(f)
		game.state["lanterns"] = n - 1
		game.state["companion"] = "bram"
		game.state["pending_story"] = "lantern%d_before" % n
		game.save()
		await _continue_game()
		var d := _dialogue()
		check(d != null, "lantern %d: the scene is shown again" % n)
		if d == null:
			return
		await _finish(d)
		eq(game.state.get("battle", {}), {}, "lantern %d: no battle before Fight" % n)
		eq(main.get_child(-1).find_child("Protect", true, false) != null, lamp.has("protect"), "lantern %d: the reminder" % n)
		var b := _button_in(main, "Fight")
		check(b != null, "lantern %d: Fight is offered" % n)
		if b == null:
			return
		b.pressed.emit()
		await _frames()
		eq(game.state.get("battle", {}).get("setup", {}).get("object_id", ""), lamp["id"], "lantern %d: Fight starts its battle" % n)
	_kill()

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

## The families' page of the homecoming shows four rows with their marks and
## lines. With the longest line of each family, every row fits the story box
## on each screen, and no line is cut. The next page shows text again.
func test_the_families_page_fits_the_longest_lines() -> void:
	_new_save("guardian", 23)
	for f in ["moth", "lantern1", "lantern2", "lantern3", "ferryman", "memory_candle_pell", "memory_candle_quill"]:
		game.set_flag(f)
	game.state["lanterns"] = 3
	game.state["companion"] = "bram"
	game.state["ending"] = "beacon"
	game.state["homes"] = {"candle_steps": true}
	game.state["pending_story"] = "ending"
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null, "the homecoming shows")
	if d == null:
		return
	var at := -1
	for i in d.pages.size():
		if d.pages[i].has("families"):
			at = i
	check(at > 0, "the homecoming has a families page")
	d.index = at
	d._show()
	for width in [1600, 1560, 1280]:
		main.size = Vector2(width, 720)
		await _frames(3)
		var screen := Rect2(Vector2.ZERO, Vector2(width, 720))
		check(screen.encloses(d._box.get_global_rect()), "width=%d: the story box fits the screen" % width)
		check(not d._text.visible and d._hint.visible, "width=%d: rows in place of the text, and the hint" % width)
		var rows: Array = d.find_children("Family_*", "HBoxContainer", true, false)
		eq(rows.size(), 4, "width=%d: four rows" % width)
		for i in rows.size():
			var r: Rect2 = (rows[i] as Control).get_global_rect()
			check(d._box.get_global_rect().encloses(r), "width=%d: %s is inside the box" % [width, rows[i].name])
			if i > 0:
				check(not (rows[i - 1] as Control).get_global_rect().intersects(r), "width=%d: rows do not overlap" % width)
			var line: Label = rows[i].find_child("Line", false, false)
			check(line != null and line.get_line_count() <= 3 and line.get_visible_line_count() == line.get_line_count(),
				"width=%d: the %s line shows whole" % [width, rows[i].name])
		var marks := {}
		for m in d.find_children("*", "CenterContainer", true, false):
			marks[String(m.get_parent().name) + "/" + String(m.name)] = true
		for want in ["Family_candle_steps/MemoryCold", "Family_candle_steps/HearthLit", "Family_candle_pell/MemoryLit",
				"Family_candle_pell/HearthCold", "Family_candle_morrow/MemoryCold", "Family_candle_quill/MemoryLit"]:
			check(marks.has(want), "width=%d: mark %s" % [width, want])
	d.index = at + 1
	d._show()
	await _frames(2)
	check(d._text.visible and d.find_children("Family_*", "HBoxContainer", true, false).is_empty(), "the next page shows text again")
	_kill()

## After the last choice the view moves up to the lighthouse. The boat that
## the flotilla's moth lights lead in, the lamp and the lights between them
## then sit between the goal bar and the story box, even on the tall families
## page. Continue during the homecoming frames the harbour the same way.
func test_the_homecoming_shows_above_the_story_box() -> void:
	for resume in [false, true]:
		for width in [1600, 1280]:
			_new_save("guardian", 29)
			for f in ["moth", "lantern1", "lantern2", "lantern3", "ferryman"]:
				game.set_flag(f)
			game.state["lanterns"] = 3
			game.state["companion"] = "bram"
			game.state["hero"]["pos"] = [34, 6]
			for c in [Vector2i(34, 6), Vector2i(33, 2), Vector2i(30, 4)]:
				game._reveal_around(c)
			if resume:
				game.state["ending"] = "flotilla"
				game.state["pending_story"] = "ending"
			else:
				game.state["pending_story"] = "lantern3_after"
			game.save()
			await _continue_game()
			main.size = Vector2(width, 720)
			await _frames(3)
			var d := _dialogue()
			if d != null and not resume:
				# The lantern moment leaves the view on the breakwater lantern.
				main.adventure.map.cam = main.adventure.map.cam_for(Vector2i(35, 6))
				await _wait(0.7)
				d._choose("ending_flotilla")
				await _frames(2)
				d = _dialogue()
			check(d != null, "resume=%s width=%d: the homecoming shows" % [resume, width])
			if d == null:
				_kill()
				continue
			# The view glides for 0.3 seconds.
			await _wait(0.5)
			for i in d.pages.size():
				if d.pages[i].has("families"):
					d.index = i
			d._show()
			await _frames(3)
			var mv: Control = main.adventure.map
			var origin: Vector2 = mv.get_global_rect().position
			var top: Rect2 = main.adventure._top.get_global_rect()
			var box: Rect2 = d._box.get_global_rect()
			var band := Rect2(Vector2(origin.x, top.end.y), Vector2(mv.size.x, box.position.y - top.end.y))
			var foot: Vector2 = mv.HOMECOMING[mv.FLOTILLA_BOAT] * mv.TILE - mv.cam + origin
			check(band.encloses(Rect2(foot - Vector2(30, 60), Vector2(60, 62))),
				"resume=%s width=%d: the flotilla's boat at %s shows between the goal bar and the story box %s" % [resume, width, foot, band])
			var lamp: Vector2 = mv._prop_point(mv._prop_by_kind("lighthouse"), 0.4, 0.15) + origin
			check(band.has_point(lamp), "resume=%s width=%d: the lighthouse lamp at %s shows" % [resume, width, lamp])
			for l in mv.flotilla_lights():
				var at: Vector2 = l["at"] - mv.cam + origin
				check(band.has_point(at), "resume=%s width=%d: a moth light at %s shows" % [resume, width, at])
			_kill()

## A save from before this change, with three lanterns and no ending, asks for
## the ending on Continue.
func test_three_lanterns_without_an_ending_asks_again() -> void:
	_new_save("guardian", 23)
	game.state["lanterns"] = 3
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null and _read(d).contains("One more choice") and d.pages.back().has("choices"), "the ending choice is shown")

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
## The companion is chosen on the cards.
func test_ledger_guess_and_companion_survive_a_kill() -> void:
	_new_save("guardian", 26)
	game.state["pending_story"] = "lantern2_after"
	game.state["lanterns"] = 2
	game.save()
	await _continue_game()
	await _finish(_dialogue(), "guess_hester")
	eq(_saved()["guess"], "hester", "guess saved")
	# A save from before the companion cards had Odile's scene open.
	game.state["pending_story"] = "odile"
	game.save()
	await _continue_game()
	var ov := _companions()
	check(ov != null, "the companion cards open again")
	if ov == null:
		return
	ov.find_child("ChooseOdile", true, false).pressed.emit()
	await _frames()
	await _finish(_dialogue())
	var s := _saved()
	eq(s["companion"], "odile", "companion saved")
	eq(s["pending_story"], "", "nothing pending")

func _companions() -> Control:
	for c in main.get_children():
		if c.has_meta("companions") and not c.is_queued_for_deletion():
			return c
	return null

## A save with the market lantern lit and the hero between the travellers.
func _at_market(cls: String, seed_value: int) -> void:
	_new_save(cls, seed_value)
	game.set_flag("moth")
	game.set_flag("lantern1")
	game.state["lanterns"] = 1
	game.state["hero"]["pos"] = [9, 18]
	game._reveal_around(Vector2i(9, 18))
	game.save()

## Reaching either traveller opens one panel with both on cards. Each card
## shows its route and the number its companion gives, from the rules, and
## the morale that both give. Choose waits for the delay of a story choice,
## recruits exactly one companion once, and the companion then speaks one
## line. The meeting takes two taps, one fewer than the old scene. Continue
## keeps the choice.
func test_either_traveller_shows_both_companions() -> void:
	for pair in [["bram", "odile"], ["odile", "bram"]]:
		var met: String = pair[0]
		var pick: String = pair[1]
		_at_market("guardian", 41)
		await _continue_game()
		var alone := Progression.stats(game.state)
		main.adventure._use_object(World.object_by_id(met))
		await _frames()
		check(_dialogue() == null, "no story page before the cards, from %s" % met)
		var ov := _companions()
		check(ov != null, "the cards open from %s" % met)
		if ov == null:
			return
		var want := {}
		for comp in World.COMPANIONS:
			var sim: Dictionary = game.state.duplicate(true)
			sim["companion"] = comp
			var st := Progression.stats(sim)
			want[comp] = {"defence": int(st["defense"]) - int(alone["defense"]),
				"tiles": (int(st["max_mp"]) - int(alone["max_mp"])) / int(World.COST["="]),
				"morale": int(st["morale"]) - int(alone["morale"])}
		eq(want["bram"]["defence"], 1, "Bram gives one defence in the rules")
		eq(want["odile"]["tiles"], 4, "Odile gives four road tiles in the rules")
		for comp in World.COMPANIONS:
			var name: String = String(World.PEOPLE[comp]["name"]).get_slice(",", 0)
			var card: Node = ov.find_child("Card" + name, true, false)
			check(card != null, "a card for %s, from %s" % [name, met])
			if card == null:
				return
			check(card.find_child("Route", true, false) != null, "%s's route" % name)
			var big: int = want[comp]["defence"] if comp == "bram" else want[comp]["tiles"]
			var fig: Label = card.find_child("Figure", true, false)
			eq(fig.text, "+%d" % big, "%s's figure" % name)
			eq(fig.get_theme_font("font"), UpgradeCard.figure_font(), "%s's figure uses the clear figure typeface" % name)
			eq(card.find_child("Morale", true, false).find_child("Count", true, false).text, "+%d Morale" % want[comp]["morale"], "%s's morale" % name)
			var choose: Button = card.find_child("Choose" + name, true, false)
			check(choose != null and choose.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s's Choose waits before it takes a tap" % name)
		var pick_name := String(World.PEOPLE[pick]["name"]).get_slice(",", 0)
		var b: Button = ov.find_child("Choose" + pick_name, true, false)
		b.pressed.emit()
		b.pressed.emit()
		ov.find_child("Choose" + String(World.PEOPLE[met]["name"]).get_slice(",", 0), true, false).pressed.emit()
		await _frames()
		var s := _saved()
		eq(s["companion"], pick, "one companion, picked from %s" % met)
		eq(s["pending_story"], pick, "the companion's line is pending")
		var joined := 0
		for line in s["journal"]:
			if String(line).contains("joined you"):
				joined += 1
		eq(joined, 1, "one companion joins after three presses")
		var d := _dialogue()
		check(d != null and d.pages.size() == 1 and d.pages[0]["who"] == pick, "%s speaks one line" % pick)
		check(_companions() == null, "the cards close")
		if d == null:
			return
		await _finish(d)
		eq(_saved()["pending_story"], "", "nothing pending after the line")
		await _continue_game()
		check(_companions() == null and _dialogue() == null, "Continue asks nothing more")
		eq(game.state["companion"], pick, "Continue keeps %s" % pick)
		check(Progression.stats(game.state)["morale"] == alone["morale"] + 1, "the companion's morale counts")
	_kill()

## Not yet closes the cards with no companion and nothing pending, and both
## travellers wait. While the cards are open, Back closes nothing and Continue
## opens them again.
func test_not_yet_keeps_both_travellers() -> void:
	_at_market("spellcaster", 42)
	await _continue_game()
	main.adventure._use_object(World.object_by_id("odile"))
	await _frames()
	check(_companions() != null, "the cards open")
	check(String(_saved()["pending_story"]) in World.COMPANIONS, "the open cards are saved")
	main._on_back()
	await _frames()
	check(_companions() != null, "Back makes no choice")
	await _continue_game()
	var ov := _companions()
	check(ov != null, "Continue opens the cards again")
	if ov == null:
		return
	var later := _button_in(ov, "Not yet")
	check(later != null and later.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Not yet waits before it takes a tap")
	later.pressed.emit()
	await _frames()
	check(_companions() == null and _dialogue() == null, "Not yet returns to the map")
	eq(_saved()["companion"], "", "no companion")
	eq(_saved()["pending_story"], "", "nothing pending")
	main.adventure._use_object(World.object_by_id("bram"))
	await _frames()
	check(_companions() != null, "both travellers wait")
	_kill()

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

## A new level cannot hide the homecoming. The ending shows no upgrade
## button. The saved level-ups wait in the hero sheet, which View hero opens
## and a gold dot marks. Both are still there after a restart, and each tap
## spends exactly one saved choice.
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
	check(_control("Choose upgrade") == null, "the ending offers no upgrade of its own")
	check(main.screen.find_child("SavedDot", true, false) != null, "a gold dot on View hero")
	_control("View hero").pressed.emit()
	var sheet: Node = main.get_child(-1)
	check(sheet.has_meta("hero_sheet"), "View hero opens the sheet")
	var row: Node = sheet.find_child("SavedLevelUp", true, false)
	check(row != null, "the sheet holds the saved level-ups")
	eq(_labels_with("2 saved level-ups"), 1, "the sheet counts them")
	_control("Choose now").pressed.emit()
	check(_levelup_open() and _control("Choose later") != null, "the reward is optional")
	main._on_back()
	await _frames()
	check(not _levelup_open() and main.get_child(-1).has_meta("hero_sheet"), "Back saves both choices and shows the sheet")
	await _continue_game()
	check(not _levelup_open(), "Continue shows the same homecoming")
	for remaining in [1, 0]:
		_control("View hero").pressed.emit()
		_control("Choose now").pressed.emit()
		for label in main.get_child(-1).find_children("*", "Label", true, false):
			check(not label.text.contains("in town"), "no visit to a closed town promised")
		var choose := _control("Choose")
		choose.pressed.emit()
		choose.pressed.emit()
		await _frames()
		eq(Progression.pending_levels(_saved()), remaining, "only one upgrade per choice")
		check(main.screen.has_meta("ending") and not _levelup_open(), "return to the painting after every pick")
		check(main.get_child(-1).has_meta("hero_sheet"), "the sheet opens again on the new numbers")
		eq(_control("Choose now") != null, remaining > 0, "Choose now while a level-up is saved")
		main._on_back()
		await _frames()
	await _continue_game()
	check(main.screen.find_child("SavedDot", true, false) == null, "no dot once every level-up is chosen")
	_control("View hero").pressed.emit()
	check(main.get_child(-1).has_meta("hero_sheet"), "inspect the final army")
	check(main.get_child(-1).find_child("SavedLevelUp", true, false) == null, "no empty reward row")
	_control("Spellbook").pressed.emit()
	check(main.get_child(-1).find_child("Spellbook", true, false) != null, "review learned spells after the ending")
	for step in 2:
		main._on_back()
		await _frames()
	check(main.get_child(-1).has_meta("ending"), "Back returns to the finished campaign")

## The hero sheet on the map shows no saved level-up, because play goes on and
## each level-up opens at once.
func test_the_map_sheet_has_no_saved_level_up() -> void:
	_new_save("guardian", 57)
	game.state["hero"]["xp"] = Progression.LEVEL_XP[2]
	game.save()
	await _continue_game()
	var sheet: Control = HeroSheet.build()
	main.add_child(sheet)
	check(sheet.find_child("SavedLevelUp", true, false) == null, "no saved level-up on the map")
	_kill()

## The saved level-up's cards open on a plain dim, not over the sheet's text.
## The sheet comes back when the cards close with Choose later or Back.
func test_saved_level_up_cards_hide_the_sheet() -> void:
	_new_save("guardian", 58)
	game.state["hero"]["xp"] = Progression.LEVEL_XP[2]
	game.state["lanterns"] = 3
	game.state["ending"] = "beacon"
	game.save()
	await _continue_game()
	_control("View hero").pressed.emit()
	var sheet: Control = main.get_child(-1)
	check(sheet.has_meta("hero_sheet"), "View hero opens the sheet")
	for close in ["Choose later", "Back"]:
		_control("Choose now").pressed.emit()
		check(_levelup_open() and not sheet.visible, "the sheet hides under the cards, before %s" % close)
		if close == "Back":
			main._on_back()
		else:
			_control(close).pressed.emit()
		await _frames()
		check(not _levelup_open() and sheet.visible, "%s shows the sheet again" % close)
	eq(Progression.pending_levels(_saved()), 2, "nothing chosen")
	_kill()

var HeroSheet: Script = load("res://ui/hero_sheet.gd")

func _button_in(node: Node, prefix: String) -> Button:
	if node == null:
		return null
	for b in node.find_children("*", "Button", true, false):
		if String(b.text).begins_with(prefix) and not b.is_queued_for_deletion():
			return b
	return null

## Taps at a point on the canvas through the engine's own input. With
## `twice`, two whole taps arrive in one frame, as after a stalled frame on the
## phone.
func _tap(canvas_pos: Vector2, twice := false) -> void:
	var root: Window = game.get_tree().root
	var pos: Vector2 = root.get_final_transform() * canvas_pos
	for i in (2 if twice else 1):
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = pos
			e.global_position = pos
			root.push_input(e)

func _wait(seconds: float) -> void:
	await game.get_tree().create_timer(seconds).timeout

## Two taps on a story choice in one frame apply its reward once: the chest
## gold, the chest journal, the scholar's lesson and the candle's memory.
func test_a_double_tap_on_a_choice_applies_it_once() -> void:
	_new_save("guardian", 27)
	game.set_flag("moth")
	game.state["pending_story"] = "chest"
	game.save()
	var gold := int(game.state["gold"])
	await _continue_game()
	await _wait(0.7)
	var b := _button_in(_dialogue(), "Take the gold")
	check(b != null, "the chest offers the gold")
	if b != null:
		_tap(b.get_global_rect().get_center(), true)
		await _frames()
		eq(int(game.state["gold"]), gold + 300, "chest gold after two taps in one frame")
		eq(int(_saved()["gold"]), gold + 300, "chest gold on disk after two taps in one frame")
	_new_save("spellcaster", 28)
	game.set_flag("moth")
	game.state["pending_story"] = "chest"
	game.save()
	await _continue_game()
	b = _button_in(_dialogue(), "Read the journal")
	check(b != null, "the chest offers the journal")
	if b != null:
		b.pressed.emit()
		b.pressed.emit()
		await _frames()
		eq(int(game.state["hero"]["xp"]), World.CHEST_XP, "chest experience after two presses")
	_new_save("guardian", 29)
	game.save()
	await _continue_game()
	main.show_adventure()
	await _frames()
	main._scholar(World.object_by_id("scholar_road"))
	await _frames()
	b = _button_in(_dialogue(), "Logistics")
	check(b != null, "the scholar offers Logistics")
	if b != null:
		b.pressed.emit()
		b.pressed.emit()
		await _frames()
		eq(int(game.state["hero"]["skills_taught"].get("logistics", 0)), 1, "lessons after two presses")
	main._candle("candle_pell")
	await _frames()
	b = _button_in(_dialogue(), "Cast Glimmer")
	check(b != null, "the candle offers Glimmer")
	if b != null:
		b.pressed.emit()
		b.pressed.emit()
		await _frames()
		var open := 0
		for c in main.get_children():
			if c.get_script() == Dialogue and not c.is_queued_for_deletion():
				open += 1
		eq(open, 1, "memory scenes open after two presses")
	_kill()

## Two taps in one frame on the last page of a story end it once.
func test_a_double_tap_on_the_last_page_ends_the_story_once() -> void:
	_new_save("guardian", 36)
	game.save()
	await _continue_game()
	main.show_adventure()
	await _frames()
	var count := {"n": 0}
	main.story("mine", func(_e): count["n"] += 1)
	await _frames()
	var d := _dialogue()
	check(d != null, "the mine story is shown")
	if d == null:
		return
	await _wait(0.3)
	_tap(d.get_global_rect().get_center(), true)
	await _frames()
	eq(count["n"], 1, "story endings after two taps on its last page")
	_kill()

## The ending choice is the only page of its scene, so it opens under the
## finger that skipped the lantern moment. A tap on a choice before the delay
## picks nothing, so the permanent ending needs a tap that the player makes
## after she sees the choice.
func test_a_quick_tap_picks_no_ending() -> void:
	_new_save("guardian", 5)
	game.state["companion"] = "bram"
	game.state["lanterns"] = 3
	game.save()
	await _continue_game()
	main.show_adventure()
	await _frames()
	main.story("lantern3_after")
	await _frames()
	var d := _dialogue()
	check(d != null and d.pages.size() == 1 and d.pages[0].has("choices"), "the scene is one page with the choice")
	if d == null:
		return
	var picked := ["<none>"]
	d.finished.connect(func(e): picked[0] = e)
	for gap in [0.12, 0.25, 0.5]:
		d._show()
		await _frames()
		var under := _button_in(d, "A travelling")
		check(under != null, "the choice is in view")
		if under == null:
			return
		await _wait(gap - 0.05)
		_tap(under.get_global_rect().get_center())
		await _frames()
		eq(picked[0], "<none>", "choice after a tap %.2f s after it appears" % gap)
		eq(game.state.get("ending", ""), "", "ending after a tap %.2f s after it appears" % gap)
	d._show()
	await _wait(0.7)
	var b := _button_in(d, "A travelling")
	_tap(b.get_global_rect().get_center())
	await _frames()
	eq(picked[0], "ending_flotilla", "a tap after the choice is in view picks it")
	_kill()

func _fresh_main() -> void:
	_kill()
	main = Main.new()
	main.size = Vector2(1600, 720)
	game.get_tree().root.add_child(main)
	await _frames()

func _labels_with(text: String) -> int:
	var n := 0
	for l in main.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion() and l.text.contains(text):
			n += 1
	return n

## New adventure after the ending asks first. It names the finished adventure
## and any upgrades that were left for later, and Keep my game keeps them.
func test_new_adventure_after_the_ending_asks_first() -> void:
	_new_save("spellcaster", 33)
	game.state["ending"] = "flotilla"
	game.state["lanterns"] = 3
	game.state["hero"]["xp"] = Progression.LEVEL_XP[2]
	game.save()
	var before := FileAccess.get_file_as_string(game.save_path)
	await _fresh_main()
	main._confirm_new()
	await _frames()
	var keep := _button_in(main, "Keep my game")
	check(keep != null, "a finished adventure gets the confirmation")
	check(_button_in(main, "Begin as") == null, "no hero choice before the player answers")
	eq(_labels_with("This replaces your finished adventure: Thea, level 3, the flotilla ending. The 2 upgrades you have not chosen go too."), 1, "the summary")
	if keep != null:
		keep.pressed.emit()
		await _frames()
	eq(FileAccess.get_file_as_string(game.save_path), before, "the finished save after Keep my game")
	_kill()

## A damaged latest save with a good backup: New adventure reads the summary
## without loading the game, so no recovery notice covers the question and
## the files stay as they are. Continue then reports the damage once.
func test_new_adventure_reads_a_damaged_save_without_a_notice() -> void:
	_new_save("guardian", 34)
	game.save()
	game.state["day"] = 2
	game.save()
	var path := ProjectSettings.globalize_path(game.save_path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"se")
	f.close()
	game.state = {}
	await _fresh_main()
	main._confirm_new()
	await _frames()
	check(_button_in(main, "Keep my game") != null, "the question is shown")
	eq(_labels_with("day 1,"), 1, "the summary comes from the backup")
	eq(_labels_with(game.MSG_RECOVERED), 0, "recovery notices after New adventure")
	check(not FileAccess.file_exists(path + ".corrupt"), "New adventure renames no file")
	eq(game.state, {}, "New adventure loads no game")
	_button_in(main, "Keep my game").pressed.emit()
	await _frames()
	main._continue()
	await _frames()
	eq(_labels_with(game.MSG_RECOVERED), 1, "recovery notices after Continue")
	eq(int(game.state["day"]), 1, "Continue loads the backup")
	_kill()
	game.delete_save()

## Reaching a dark lantern shows its scene, then lets the player fight or step
## back, as before a guard. Not yet starts no battle. A return in the same
## session goes straight to Fight or Not yet, without the scene.
func test_lantern_scene_then_fight_or_not_yet() -> void:
	_new_save("guardian", 31)
	game.set_flag("moth")
	game.state["done"]["glade_wisps"] = true
	game.state["done"]["candle_steps"] = true
	game.state["hero"]["pos"] = [10, 18]
	game._reveal_around(Vector2i(10, 18))
	game.save()
	await _continue_game()
	for answer in ["Not yet", "Fight"]:
		main.adventure._use_object(World.object_by_id("lantern_market"))
		await _frames()
		var d := _dialogue()
		if answer == "Not yet":
			check(d != null, "the lantern scene opens")
			if d == null:
				return
			await _finish(d)
		else:
			check(d == null, "a return after Not yet skips the scene")
		eq(game.state.get("battle", {}), {}, "no battle before the player chooses")
		var b := _button_in(main, answer)
		check(b != null, "the choice offers %s" % answer)
		if b == null:
			return
		b.pressed.emit()
		await _frames()
	eq(game.state.get("battle", {}).get("setup", {}).get("object_id", ""), "lantern_market", "Fight starts the battle")
	check(main.screen != null and main.screen.has_method("_toggle_log"), "the battle screen is open")
	_kill()

## The Fight or Not yet panel opens where the scene's last tap landed. A second
## tap of a double tap presses neither button. A tap after the delay does.
func test_a_double_tap_on_a_scene_does_not_press_fight() -> void:
	_new_save("guardian", 31)
	game.set_flag("moth")
	game.state["done"]["glade_wisps"] = true
	game.state["done"]["candle_steps"] = true
	game.state["hero"]["pos"] = [10, 18]
	game._reveal_around(Vector2i(10, 18))
	game.save()
	await _continue_game()
	main.adventure._use_object(World.object_by_id("lantern_market"))
	await _frames()
	var d := _dialogue()
	check(d != null, "the lantern scene opens")
	if d == null:
		return
	await _finish(d)
	var fight := _button_in(main, "Fight")
	check(fight != null, "the panel offers Fight")
	if fight == null:
		return
	var spot: Vector2 = fight.get_global_rect().get_center()
	_tap(spot)
	await _frames()
	eq(game.state.get("battle", {}), {}, "a tap as the panel opens starts no battle")
	check(_button_in(main, "Fight") != null, "the panel stays open")
	await _wait(0.7)
	_tap(spot)
	await _frames()
	eq(game.state.get("battle", {}).get("setup", {}).get("object_id", ""), "lantern_market", "a later tap on Fight starts the battle")
	_kill()

## At the breakwater the Fight or Not yet panel shows a Lantern Moth and says
## to keep the moths alive, on the first visit and on a return that skips the
## scene. After a restart the scene plays once more.
func test_a_return_to_the_breakwater_keeps_the_moth_reminder() -> void:
	_new_save("spellcaster", 32)
	for f in ["moth", "lantern1", "lantern2", "ferryman"]:
		game.set_flag(f)
	game.state["lanterns"] = 2
	game.state["companion"] = "odile"
	game.state["hero"]["pos"] = [34, 6]
	game._reveal_around(Vector2i(34, 6))
	game.save()
	await _continue_game()
	var lamp := World.object_by_id("lantern_breakwater")
	for visit in ["first", "return", "after a restart"]:
		main.adventure._use_object(lamp)
		await _frames()
		var d := _dialogue()
		eq(d != null, visit != "return", "the breakwater scene on the %s visit" % visit)
		if d != null:
			await _finish(d)
		var keep: Node = main.get_child(-1).find_child("Protect", true, false)
		check(keep != null, "the panel shows the moths on the %s visit" % visit)
		if keep != null:
			eq(keep.find_children("*", "Label", true, false)[0].text, "Keep the Lantern Moths alive.", "the reminder on the %s visit" % visit)
			check(keep.find_children("*", "TextureRect", true, false).size() == 1, "a Lantern Moth picture on the %s visit" % visit)
		var b := _button_in(main, "Not yet")
		check(b != null, "Not yet on the %s visit" % visit)
		if b == null:
			return
		b.pressed.emit()
		await _frames()
		eq(game.state.get("battle", {}), {}, "no battle after the %s visit" % visit)
		if visit == "return":
			await _continue_game()
	check(not main._scenes_read.is_empty(), "the scene counts as read")
	main._start("guardian")
	await _frames()
	check(main._scenes_read.is_empty(), "a new adventure plays every scene again")
	_kill()

## How to play holds more than one screen of text. Its scroll bar has a width,
## so the player sees that more lies below and can drag the bar.
func test_a_long_panel_shows_its_scroll_bar() -> void:
	_new_save("guardian", 5)
	game.save()
	await _continue_game()
	main.show_help()
	await _frames(4)
	var ov: Node = main.get_child(main.get_child_count() - 1)
	var scrolls := ov.find_children("*", "ScrollContainer", true, false)
	check(not scrolls.is_empty(), "How to play scrolls")
	if scrolls.is_empty():
		return
	var bar: VScrollBar = scrolls[0].get_v_scroll_bar()
	check(bar.max_value > bar.page + 1, "How to play needs more than one screen: %d of %d" % [bar.page, bar.max_value])
	check(bar.visible and bar.size.x >= 8, "the scroll bar is %.1f wide" % bar.size.x)
	_kill()

## How to play matches what the map and the town show. A picture of the route
## arrows stands for the words about colours. It names the Auto-send switch
## and the town, not a tab, says that moving away in battle is safe, and stays
## within the 10 lines and 232 words that it had before.
func test_how_to_play_matches_the_map_and_the_town() -> void:
	var lines: Array = Main.HELP
	var words := 0
	for line in lines:
		words += String(line).split(" ", false).size()
	check(lines.size() <= 10 and words <= 232, "How to play has %d lines and %d words" % [lines.size(), words])
	var all := "\n".join(lines)
	for gone in ["dots", "outline", "under Troops", "open Troops", "open Steward"]:
		check(not all.contains(gone), "How to play leaves out '%s'" % gone)
	for kept in ["Auto-send", "in town", "Moving past or away from an enemy is safe", "Glimmer"]:
		check(all.contains(kept), "How to play says '%s'" % kept)
	_new_save("guardian", 5)
	game.save()
	await _continue_game()
	main.show_help()
	await _frames()
	var pic: Node = main.get_child(-1).find_child("RoutePicture", true, false)
	check(pic != null, "the route arrows are drawn")
	if pic != null:
		var words_in_pic := []
		for l in pic.find_children("*", "Label", true, false):
			words_in_pic.append(l.text)
		eq(words_in_pic, ["Today", "Another day"], "the arrows carry one word each")
	_kill()

## Two taps on Continue after a win arrive in one frame, as after a stalled
## frame on the phone. The map, the lantern moment and the lantern's victory
## scene open once, and the first tap at once shows that the map is on its way.
func test_a_double_tap_on_continue_leaves_the_battle_once() -> void:
	_new_save("guardian", 33)
	game.set_flag("moth")
	game.save()
	await _continue_game()
	main.start_battle("lantern_market")
	await _frames()
	var bs: Control = main.screen
	var left := {"n": 0}
	bs.done.connect(func(_r): left["n"] += 1)
	bs.battle.outcome = "win"
	bs._show_result()
	await _frames()
	var b := _button_in(bs._result_panel, "Continue")
	check(b != null, "the result offers Continue")
	if b == null:
		return
	_tap(b.get_global_rect().get_center(), true)
	check(b.disabled and b.text == "Returning to the map…", "the first tap shows the way back: %s" % b.text)
	await _frames(4)
	eq(left["n"], 1, "battle exits after two taps in one frame")
	eq(_moments().size(), 1, "lantern moments open")
	await _wait(LanternMoment.DURATION + 0.3)
	var open := 0
	for c in main.get_children():
		if c.get_script() == Dialogue and not c.is_queued_for_deletion():
			open += 1
	eq(open, 1, "victory scenes open")
	_kill()

# --- The lantern moment ----------------------------------------------------

var LanternMoment: Script = load("res://ui/lantern_moment.gd")

func _moments() -> Array:
	return main.get_children().filter(func(c): return c.get_script() == LanternMoment and not c.is_queued_for_deletion())

## Wins the market lantern battle on a real main screen and presses Continue.
## The hero has `xp` experience before the battle.
func _win_market_lantern(seed_value: int, xp: int = 0) -> void:
	_new_save("guardian", seed_value)
	game.set_flag("moth")
	game.state["hero"]["xp"] = xp
	game.save()
	await _continue_game()
	main.start_battle("lantern_market")
	await _frames()
	var bs: Control = main.screen
	for s in bs.battle.stacks:
		if s["side"] == "enemy":
			s["count"] = 0
	bs.battle.outcome = "win"
	bs._show_result()
	await _frames()
	var b := _button_in(bs._result_panel, "Continue")
	check(b != null, "the result offers Continue")
	if b != null:
		b.pressed.emit()
	await _frames(4)

## After the lantern battle the map shows the lantern dark, glides to it and
## lights it. The victory scene opens only after the moment, and a level-up
## waits for the scene.
func test_the_victory_scene_opens_after_the_lantern_moment() -> void:
	await _win_market_lantern(60, Progression.LEVEL_XP[1] - 1)
	check(Progression.pending_levels(game.state) > 0, "the battle gives a new level")
	eq(int(game.state["lanterns"]), 1, "the save holds the lit lantern")
	eq(_saved()["pending_story"], "lantern1_after", "the scene is pending in the save")
	var map: Control = main.adventure.map
	var lamp := World.object_by_id("lantern_market")
	check(_moments().size() == 1 and map.lantern_moment_playing(), "the moment plays")
	eq(map._lanterns(), 0, "the map shows the lantern dark first")
	check(_dialogue() == null, "no scene during the moment")
	check(not _levelup_open(), "no level-up during the moment")
	var seen := {}
	var start := Time.get_ticks_msec()
	var t := 0.0
	while not _moments().is_empty() and t < 4.0:
		check(_dialogue() == null, "no scene before the moment ends")
		if map.lantern_moment_playing():
			seen[map._lanterns()] = true
		await _wait(0.05)
		t = (Time.get_ticks_msec() - start) / 1000.0
	check(seen.has(0) and seen.has(1), "the map showed the lantern dark, then lit: %s" % [seen.keys()])
	check(t >= LanternMoment.DURATION - 0.2 and t <= LanternMoment.DURATION + 0.4, "the moment lasts about 2 s: %.2f s" % t)
	check(map.cam.distance_to(map.cam_for(lamp["pos"])) < 1.0, "the view ends on the lantern")
	eq(map._lanterns(), 1, "the map stays lit")
	await _frames()
	var d := _dialogue()
	check(d != null and d.index == 0, "the victory scene opens at its first page")
	check(not _levelup_open(), "the level-up waits for the scene")
	if d != null:
		await _finish(d)
		check(_levelup_open(), "the level-up opens after the scene")
	_kill()

## A tap during the moment shows the lit map at once and orders nothing: no
## walk, no route and no page turn. The scene opens after a short pause.
func test_a_tap_during_the_lantern_moment_starts_nothing() -> void:
	await _win_market_lantern(61)
	var map: Control = main.adventure.map
	var lamp := World.object_by_id("lantern_market")
	var hero: Vector2i = game.hero_pos()
	var mp := int(game.state["hero"]["mp"])
	check(map.lantern_moment_playing(), "the moment plays")
	await _wait(LanternMoment.TAP_GRACE_MS / 1000.0 + 0.05)
	# The tap lands on the hero's neighbour tile, where a second tap would walk.
	var spot: Vector2 = map.get_global_rect().position + map.cell_center(hero + Vector2i(1, 0)) - map.cam
	_tap(spot, true)
	await _frames()
	check(not map.lantern_moment_playing(), "the tap shows the lit map")
	eq(map._lanterns(), 1, "the lantern is lit")
	check(map.cam.distance_to(map.cam_for(lamp["pos"])) < 1.0, "the view is on the lantern")
	check(map.preview.is_empty(), "no route after the tap")
	eq(game.hero_pos(), hero, "the hero stays")
	eq(int(game.state["hero"]["mp"]), mp, "no moves spent")
	check(_dialogue() == null, "the scene waits for the pause")
	_tap(spot)
	main._on_back()
	await _frames()
	check(_dialogue() == null, "a second tap and Back start nothing")
	check(not main.get_children().any(func(c): return c is Control and c.has_meta("closable")), "Back opens no menu")
	await _wait(LanternMoment.HOLD + 0.2)
	var d := _dialogue()
	check(d != null and d.index == 0, "the scene opens at its first page")
	check(_moments().is_empty(), "the moment is gone")
	check(map.preview.is_empty(), "still no route")
	eq(game.state.get("battle", {}), {}, "no battle")
	_kill()

## With reduced motion the map shows the lit lantern at once, under one short
## fade, and then the scene opens.
func test_reduced_motion_shows_the_lit_lantern_at_once() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	await _win_market_lantern(62)
	var map: Control = main.adventure.map
	var lamp := World.object_by_id("lantern_market")
	check(not map.lantern_moment_playing(), "no dark lantern with reduced motion")
	eq(map._lanterns(), 1, "the lit lantern at once")
	check(map.cam.distance_to(map.cam_for(lamp["pos"])) < 1.0, "the view is on the lantern at once")
	check(_dialogue() == null, "the scene waits for the fade")
	await _wait(LanternMoment.FADE + 0.2)
	check(_dialogue() != null, "the scene opens after the fade")
	Sound.reduced_motion = was
	_kill()

# --- Level-up cards and the ending recap -------------------------------------

var UpgradeCard: Script = load("res://ui/upgrade_card.gd")
var EndingRecap: Script = load("res://ui/ending_recap.gd")

## Every upgrade has a picture and a large figure, and its text is one short
## line. A stat shows its real numbers before and after.
func test_each_upgrade_has_a_picture() -> void:
	_new_save("spellcaster", 70)
	for key in Progression.UPGRADES:
		var pic: Control = UpgradeCard.picture(key, 84)
		check(pic != null, key + " has a picture")
		if pic != null:
			pic.free()
		var f: Dictionary = UpgradeCard.figure(game.state, key)
		check(String(f["to"]) != "" and String(f["unit"]) != "", key + " has a figure")
		var line: String = UpgradeCard.short_line(game.state, key)
		check(line != "" and line.length() <= 72 and not line.contains("\n"), key + " has one short line: " + line)
	var before := Progression.stats(game.state)
	eq(UpgradeCard.figure(game.state, "attack"), {"from": str(before["attack"]), "to": str(before["attack"] + 1), "unit": "Attack"}, "attack figure")
	eq(UpgradeCard.figure(game.state, "knowledge")["to"], str(before["max_mana"] + 10), "mana figure")
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	game.save()
	await _continue_game()
	await _frames()
	var ov: Node = main.get_child(-1)
	check(ov.has_meta("levelup"), "the level-up is open")
	var offers := Progression.offers(game.state, 2)
	var pics := ov.find_children("Picture", "", true, false)
	eq(pics.size(), offers.size(), "a picture on each card")
	var figures := ov.find_children("Figure", "", true, false)
	eq(figures.size(), offers.size(), "a large figure on each card")
	for i in figures.size():
		var f: Dictionary = UpgradeCard.figure(game.state, offers[i])
		eq(figures[i].text, f["to"] if f["from"] == "" else "%s → %s" % [f["from"], f["to"]], "figure on card %d" % i)
		check(figures[i].get_theme_font_size("font_size") >= 40, "the figure is large")
	_kill()

## The recap counts what the save holds: lanterns, battles won, hearths lit,
## memories found and the companion. A save without homes counts none.
func test_ending_recap_matches_the_save() -> void:
	_new_save("guardian", 71)
	game.state["lanterns"] = 3
	game.state["ending"] = "beacon"
	game.state["battles_won"] = 7
	game.state["companion"] = "bram"
	game.state["homes"] = {"candle_steps": true, "candle_pell": true}
	for id in ["candle_steps", "candle_pell", "candle_quill"]:
		game.set_flag("memory_" + id)
	game.save()
	await _continue_game()
	check(main.screen.has_meta("ending"), "Continue shows the ending")
	var recap: Node = main.screen.find_child("Recap", true, false)
	check(recap != null, "the ending shows the recap")
	if recap == null:
		return
	var candles := World.OBJECTS.filter(func(o): return o["type"] == "candle").size()
	var want := {"Lanterns": "3", "Battleswon": "7", "Hearthslit": "2/%d" % World.FAMILIES.size(), "Memories": "3/%d" % candles}
	for cell in want:
		var c: Node = recap.find_child(cell, true, false)
		var n: Node = c.find_child("Count", true, false) if c != null else null
		eq(n.text if n != null else "", want[cell], cell + " count")
	check(recap.find_child("Bram", true, false) != null, "the companion's portrait")
	var invite: Label = recap.find_child("Invite", true, false)
	check(invite != null and invite.text.contains("Odile") and invite.text.contains("Thea"), "the road not taken: %s" % (invite.text if invite else ""))
	var old: Dictionary = game.state.duplicate(true)
	old.erase("homes")
	old["companion"] = ""
	var c2: Dictionary = EndingRecap.counts(old)
	eq(c2["hearths"], 0, "a save without homes")
	eq(c2["memories"], 3, "memories without homes")
	check(EndingRecap.invite(old).contains("Bram or Odile"), "no companion: either one")
	_kill()

# --- Opening and hints -----------------------------------------------------

## Walks the hero to `cell` as a second tap on the map would, without waiting
## between steps. It also turns off the change of day, so a test that ends
## the day can walk again at once. The walk's hint waits two frames with a
## clear map, so this waits four.
func _walk_to(cell: Vector2i) -> void:
	var adv: Control = main.adventure
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0
	var found: Dictionary = game.find_path(game.hero_pos(), cell, true)
	check(not found["path"].is_empty(), "a way leads to %s" % cell)
	await adv._walk(found["path"], found["costs"], found.get("target", {}))
	await _frames(4)

## Gives the hero exactly the moves that the way to `cell` costs.
func _moves_for(cell: Vector2i) -> void:
	var found: Dictionary = game.find_path(game.hero_pos(), cell, true)
	game.state["hero"]["mp"] = int(found["costs"].back())

## From Begin as, each hero reaches the map after at most three taps on story
## pages. The map then shows the move hint and nothing covers it.
func test_a_new_adventure_reaches_the_map_after_three_taps() -> void:
	for cls in ["guardian", "spellcaster"]:
		await _fresh_main()
		main._start(cls)
		await _frames()
		var taps := 0
		while _dialogue() != null and taps < 10:
			await _wait(0.25)
			_tap(Vector2(600, 520))
			await _frames()
			taps += 1
		check(taps <= 3, "%s taps %d story pages before the map, at most 3" % [cls, taps])
		var adv: Control = main.adventure
		check(adv != null and not adv._overlay_open(), "%s: the map is in front" % cls)
		if adv == null:
			continue
		eq(adv._info.text, adv.HINT, "%s: the first hint says how to move" % cls)
		eq(_saved().get("hints", null), {}, "%s: a new save starts with no hints" % cls)
		check(not adv._town_glow, "%s: the Town button does not glow yet" % cls)
	_kill()

## The town hint waits for the first walk. That walk goes to the Arden candle,
## so the hint waits until the candle's question closes, and then shows on a
## clear map. It shows once, and the Town button glows until the town opens.
## With reduced motion the glow holds still.
func test_town_hint_shows_once_after_the_first_walk() -> void:
	_new_save("guardian", 40)
	game.state["hero"]["mp"] = 60
	game.save()
	await _continue_game()
	var adv: Control = main.adventure
	eq(adv._info.text, adv.HINT, "the move hint comes first")
	check(game.town_can_spend(), "the town can build and hire at the start")
	check(not game.hint_shown("town"), "no town hint before a walk")
	await _walk_to(World.object_by_id("candle_steps")["pos"])
	var d := _dialogue()
	check(d != null and _read(d).contains("as if it remembers something"), "the first walk opens the candle")
	check(not game.hint_shown("town"), "no town hint under the candle")
	eq(adv._info.text, adv.HINT, "the hint line waits under the candle")
	if d == null:
		return
	await _finish(d, "")
	await _frames(3)
	check(adv._info.text.begins_with(adv.HINTS["town"]), "the town hint once the candle closes: " + adv._info.text)
	check(_saved()["hints"].get("move", false) and _saved()["hints"].get("town", false), "the save records both hints")
	check(not adv._overlay_open(), "the hint covers nothing")
	await _frames(3)
	check(adv._town_glow, "the Town button glows")
	eq(adv._town_btn.get_theme_stylebox("normal").border_color, UI.GOLD, "the Town button has a gold frame")
	var pulse := {}
	for i in 12:
		pulse[adv._town_btn.self_modulate] = true
		await _wait(0.05)
	check(pulse.size() > 1, "the Town button pulses")
	# Leave it kept the Arden memory unseen, and the candle is no longer the
	# goal, so this walk names it once in place of a second town hint.
	await _walk_to(Vector2i(5, 8))
	check(not adv._info.text.begins_with(adv.HINTS["town"]), "the town hint shows once: " + adv._info.text)
	check(adv._info.text.contains("Arden steps"), "the walk names the Arden candle: " + adv._info.text)
	var saved_motion: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	await _frames(2)
	for i in 4:
		await _wait(0.05)
		eq(adv._town_btn.self_modulate, Color.WHITE, "with reduced motion the frame holds still")
	check(adv._town_glow, "with reduced motion the frame stays")
	Sound.reduced_motion = saved_motion
	main.show_town(false)
	await _frames(3)
	check(not adv._town_glow, "the frame goes once the town opens")
	eq(adv._town_btn.self_modulate, Color.WHITE, "the pulse stops once the town opens")
	check(_saved()["hints"].get("town_opened", false), "the save records the visit")
	_kill()

## A player who opens the town before the hint never gets it.
func test_no_town_hint_after_a_visit() -> void:
	_new_save("spellcaster", 44)
	game.state["hero"]["mp"] = 60
	game.save()
	await _continue_game()
	main.show_town(false)
	await _frames()
	for c in main.get_children():
		if c.has_meta("town"):
			c.queue_free()
	await _walk_to(Vector2i(6, 9))
	eq(main.adventure._info.text, main.adventure.HINT, "no town hint")
	check(not game.hint_shown("town"), "the town hint is not recorded")
	_kill()

## The first walk that leaves the hero out of moves points at End day, once.
## It comes before the town hint, and only one hint shows at a time.
func test_end_day_hint_when_the_hero_is_out_of_moves() -> void:
	_new_save("spellcaster", 41)
	game.save()
	await _continue_game()
	var adv: Control = main.adventure
	_moves_for(Vector2i(6, 9))
	await _walk_to(Vector2i(6, 9))
	check(game.out_of_moves(), "the hero is out of moves")
	check(adv._info.text.begins_with(adv.HINTS["end_day"]), "the End day hint: " + adv._info.text)
	check(not game.hint_shown("town"), "one hint at a time")
	await _frames(2)
	check(adv._end_day_glow, "the End day button glows while its hint shows")
	eq(adv._end_day_btn.get_theme_stylebox("normal").border_color, UI.GOLD, "the End day button has a gold frame")
	check(not adv._town_glow, "the Town button does not glow")
	adv._end_day()
	await _frames(2)
	check(not game.out_of_moves(), "moves come back after End day")
	check(not adv._end_day_glow, "the glow stops after End day")
	eq(adv._end_day_btn.self_modulate, Color.WHITE, "the pulse stops after End day")
	game.state["hero"]["mp"] = 60
	await _walk_to(Vector2i(5, 8))
	check(adv._info.text.begins_with(adv.HINTS["town"]), "the town hint comes next: " + adv._info.text)
	_moves_for(Vector2i(6, 9))
	await _walk_to(Vector2i(6, 9))
	check(game.out_of_moves(), "out of moves again")
	eq(adv._info.text, adv.HINT, "the End day hint shows once")
	_kill()

## The first Fight or Not yet panel says what Not yet does, inside the panel,
## where the player is looking and the dark backdrop does not dim it. The hint
## line keeps its plain words and names the guards both times. The next panel
## has no hint. The panel's title and body name the guards with the same words
## as the hint line.
func test_guard_hint_at_the_first_guards() -> void:
	_new_save("guardian", 42)
	game.state["hero"]["pos"] = [8, 6]
	game._reveal_around(Vector2i(8, 6))
	game.state["hero"]["mp"] = 60
	game.save()
	await _continue_game()
	var adv: Control = main.adventure
	await _walk_to(Vector2i(8, 3))
	eq(adv._info.text, "Guards ahead: a pack of fog wisps. Fight now, or back away.", "the hint line")
	check(_saved()["hints"].get("guard", false), "the save records the guard hint")
	var not_yet := _button_in(main, "Not yet")
	check(not_yet != null, "the guard panel offers Not yet")
	if not_yet == null:
		return
	var panel: Node = main.get_child(main.get_child_count() - 1)
	eq(_texts_in(panel, adv.HINTS["guard"]), 1, "the panel gives the guard hint")
	var col: Node = not_yet.get_parent().get_parent()
	var own_line: Array = col.find_children("*", "Label", true, false).filter(func(l): return l.text == adv.HINTS["guard"])
	eq(own_line.size(), 1, "the guard hint has its own line in the column with Not yet")
	eq(_texts_in(panel, "Fog wisps in the glade"), 1, "the panel's title")
	eq(_texts_in(panel, "a pack of fog wisps"), 1, "the panel's body uses the hint line's words")
	eq(_texts_in(panel, "A few"), 0, "no second count word")
	not_yet.pressed.emit()
	await _frames()
	await _walk_to(Vector2i(7, 7))
	await _walk_to(Vector2i(8, 3))
	check(adv._info.text.contains("Fight now, or back away."), "the line names the guards again: " + adv._info.text)
	panel = main.get_child(main.get_child_count() - 1)
	check(_button_in(panel, "Not yet") != null, "the second panel opens")
	eq(_texts_in(panel, adv.HINTS["guard"]), 0, "the second panel has no guard hint")
	eq(_labels_with(adv.HINTS["guard"]), 0, "the guard hint shows once")
	_kill()

## The labels under `node` that contain `text`.
func _texts_in(node: Node, text: String) -> int:
	var n := 0
	for l in node.find_children("*", "Label", true, false):
		if l.text.contains(text):
			n += 1
	return n
## A save from before hints existed, already past the first day, still hears
## about a candle whose memory is unseen. A walk past the candle names it on
## the hint line. Recording that name keeps the beginner hints shown.
func test_an_old_save_past_day_one_still_names_a_candle() -> void:
	_new_save("spellcaster", 44)
	game.set_flag("moth")
	game.state["lanterns"] = 2
	game.state["companion"] = "odile"
	game.state["guess"] = "callum"
	game.set_flag("memory_candle_pell")
	game.state["hero"]["pos"] = [31, 5]
	game.state["hero"]["mp"] = 60
	for cell in [Vector2i(31, 5), Vector2i(31, 8)]:
		game._reveal_around(cell)
	game.state.erase("hints")
	game.state["day"] = 5
	game.save()
	check(not game.hint_shown("near_candle_morrow"), "the candle name is still to come")
	check(game.hint_shown("town"), "the town hint counts as shown")
	await _continue_game()
	var adv: Control = main.adventure
	check(adv != null and _dialogue() == null, "the old save opens the map with no scene")
	if adv == null:
		return
	await _walk_to(Vector2i(31, 8))
	eq(game.hero_pos(), Vector2i(31, 8), "the walk reaches its end")
	check(adv._info.text.contains("Morrow steps"), "the hint line names the candle: " + adv._info.text)
	check(game.hint_shown("near_candle_morrow"), "the candle name is recorded")
	var hints: Dictionary = _saved().get("hints", {})
	for k in game.BEGINNER_HINTS:
		check(hints.get(k, false), "the save keeps the %s hint as shown" % k)
	check(game.hint_shown("town") and game.hint_shown("guard"), "the beginner hints stay shown")
	_kill()


## A save from before hints existed loads. A player on day 5 of it knows the
## map, so no hint shows and the Town button does not glow. On day 1 every
## hint is still to come, and the first one it shows is recorded. The saves
## of builds before hints load with no hint state. A hint state that is not a
## dictionary is refused.
func test_an_old_save_without_hints_loads() -> void:
	_new_save("guardian", 43)
	game.state.erase("hints")
	game.state["day"] = 5
	game.state["hero"]["mp"] = 60
	game.save()
	check(not FileAccess.get_file_as_string(game.save_path).contains("\"hints\""), "the save has no hint state")
	await _continue_game()
	var adv: Control = main.adventure
	check(adv != null, "the old save opens the map")
	if adv == null:
		return
	eq(adv._info.text, adv.HINT, "the move hint")
	for k in ["move", "town", "end_day", "guard", "town_opened"]:
		check(game.hint_shown(k), "day 5: the %s hint counts as shown" % k)
	await _walk_to(Vector2i(6, 9))
	eq(adv._info.text, adv.HINT, "day 5: no town hint after a walk")
	check(not adv._town_glow, "day 5: the Town button does not glow")
	check(not _saved().has("hints"), "day 5: nothing to record")
	_new_save("guardian", 43)
	game.state.erase("hints")
	game.state["hero"]["mp"] = 60
	game.save()
	await _continue_game()
	adv = main.adventure
	await _walk_to(Vector2i(6, 9))
	check(adv._info.text.begins_with(adv.HINTS["town"]), "day 1: the town hint: " + adv._info.text)
	eq(_saved().get("hints", {}).get("town", false), true, "day 1: the first hint is saved")
	_kill()
	var dir := "res://tests/old_saves/"
	var without := 0
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var text := FileAccess.get_file_as_string(dir + f)
		# Version 0.5.0 and later write their hint state.
		if text.contains("\"hints\""):
			continue
		without += 1
		var w := FileAccess.open(game.save_path, FileAccess.WRITE)
		w.store_string(text)
		w.close()
		check(game.load_game(), f + " loads")
		var played := int(game.state["day"]) > 1 or int(game.state["lanterns"]) > 0
		eq(game.hint_shown("town"), played, f + ": the hints count as shown once a day has ended or a lantern is lit")
	eq(without, 4, "old saves without a hint state")
	var bad: Dictionary = game.state.duplicate(true)
	bad["hints"] = []
	eq(game._check_state(bad), "hints", "a hint state that is not a dictionary")
	game.state = {}

## A player who chooses Leave it at the Arden candle still meets each hero's
## backstory, the flood and the eight years before the mill. The intro gives
## the flood, and Mote's scene, which every player sees, gives the backstory.
## Mote's first page says what Mote is and does not say that the hero carries
## a flame.
func test_leave_it_at_the_candle_keeps_every_clue() -> void:
	for cls in ["guardian", "spellcaster"]:
		await _fresh_main()
		main._start(cls)
		await _frames()
		var seen := ""
		var d := _dialogue()
		if d != null:
			seen += _read(d) + "\n"
			await _finish(d)
		var adv: Control = main.adventure
		game.state["hero"]["mp"] = 99
		await _walk_to(World.object_by_id("candle_steps")["pos"])
		d = _dialogue()
		check(d != null and _button_in(d, "Leave it") != null, "%s: the candle asks Glimmer or Leave it" % cls)
		if d == null:
			continue
		await _finish(d, "")
		await _frames(3)
		check(not game.flag("memory_candle_steps"), "%s: no memory seen" % cls)
		check(_dialogue() == null, "%s: Leave it opens no scene" % cls)
		check(adv._info.text.begins_with(adv.HINTS["town"]), "%s: the town hint once the candle closes" % cls)
		# The glade's guards are beaten, as after a won fight.
		game.state["done"]["glade_wisps"] = true
		game.state["hero"]["mp"] = 99
		await _walk_to(World.object_by_id("moth")["pos"])
		d = _dialogue()
		check(d != null and _read(d).begins_with("I am Mote, a memory moth"), "%s: Mote says what Mote is first" % cls)
		if d == null:
			continue
		seen += _read(d)
		check(not seen.contains("You carry a candle flame"), "%s: nobody says the hero carries a flame" % cls)
		check(seen.contains("great flood, eight years ago"), "%s: the flood and the eight years" % cls)
		if cls == "guardian":
			check(seen.contains("I counted every family onto Callum's ferry"), "Wren's ferry count")
		else:
			check(seen.contains("I lit those lanterns every dusk for eleven years"), "Thea's lamplighter years")
		await _finish(d)
	_kill()

## The troops page at a signal post is not the town's buildings, so it leaves
## the town hint and the Town glow to come. The Town button counts.
func test_a_signal_post_does_not_count_as_a_town_visit() -> void:
	_new_save("guardian", 45)
	game.save()
	await _continue_game()
	main.show_town(false, true)
	await _frames()
	check(not game.hint_shown("town_opened"), "the signal post's troops page")
	for c in main.get_children():
		if c.has_meta("town"):
			c.queue_free()
	await _frames()
	main.show_town(false)
	await _frames()
	check(game.hint_shown("town_opened"), "the Town button")
	_kill()

## When the mill scene ends, the map names the Tide Compass and what it gives,
## in place of a page in the middle of the reveal.
func test_the_ledger_scene_ends_with_the_compass_toast() -> void:
	_new_save("spellcaster", 46)
	game.state["lanterns"] = 2
	game.state["companion"] = "odile"
	game.state["pending_story"] = "lantern2_after"
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null and not _read(d).contains("+1 luck"), "the scene has no page of numbers")
	if d == null:
		return
	await _finish(d, "guess_callum")
	eq(main.adventure._toast.text, "Found the Tide Compass: +1 Luck, +8 Movement.", "the toast")
	_kill()

## A find on the map names what it adds in the words of its equipment card,
## from the rules: the hook's Knowledge shows as 10 Mana.
func test_a_find_on_the_map_says_what_its_card_says() -> void:
	_new_save("guardian", 47)
	game.save()
	await _continue_game()
	var want := {"cloak": "Found the Fogwoven Cloak: +2 Defence.", "lamp": "Found the Lamplighter's Hook: +1 Power, +10 Mana."}
	for a in want:
		var o := World.object_by_id("relic_" + a)
		var r: String = game.interact(o)
		eq(r, "@find:" + a, "the %s is found" % a)
		main._on_reached(r, o)
		eq(main.adventure._toast.text, want[a], "the %s toast" % a)
	_kill()

## Begin on the hero choice replaces the title with the map and the intro.
## The title and the hero choice close in the same frame. Closing them in that
## order logs no engine error, which the test runner would report.
func test_begin_from_the_hero_choice_opens_the_intro() -> void:
	await _fresh_main()
	main.show_title()
	await _frames()
	main._choose_hero()
	await _frames()
	var begin := _button_in(main, "Begin as")
	check(begin != null, "the hero choice offers Begin")
	if begin == null:
		return
	begin.pressed.emit()
	await _frames(4)
	check(main.adventure != null and is_instance_valid(main.adventure), "Begin opens the map")
	var d := _dialogue()
	check(d != null and _read(d).contains("all three harbour lanterns went dark"), "Begin opens the intro")
	eq(main.get_children().filter(func(c): return c.has_meta("title") or c.has_meta("closable")).size(), 0,
		"the title and the hero choice are gone")
	_kill()

## At the desktop size, the ending column keeps a margin above and below in
## its longest case: the beacon, Bram, all four hearths and upgrades waiting.
func test_the_longest_ending_fits_at_the_desktop_size() -> void:
	for cls in ["guardian", "spellcaster"]:
		_kill()
		game.new_game(cls, 99)
		game.state["pending_story"] = ""
		game.state["lanterns"] = 3
		game.state["ending"] = "beacon"
		game.state["companion"] = "bram" if cls == "guardian" else "odile"
		game.state["battles_won"] = 12
		game.state["day"] = 14
		game.state["homes"] = {"candle_steps": true, "candle_pell": true, "candle_morrow": true, "candle_quill": true}
		for id in World.FAMILIES:
			game.set_flag("memory_" + id)
		game.state["hero"]["xp"] = 720
		main = Main.new()
		main.size = Vector2(1280, 720)
		game.get_tree().root.add_child(main)
		main.show_ending()
		await _frames(4)
		var page: Control = main.screen
		page.size = Vector2(1280, 720)
		await _frames(2)
		var col: Control = page.column
		var top: float = col.position.y + (col.get_parent() as Control).position.y
		check(top >= 16.0 and top + col.size.y <= page.size.y - 16.0,
			"%s: the ending column fits with a margin at %s: %d to %d" % [cls, page.size, int(top), int(top + col.size.y)])
	_kill()

## The hearth offer after a candle memory puts its choices above the story
## box, so a tap where the player tapped to continue declines nothing, even
## seconds later. On each screen no choice touches the box of the memory
## page. Not now keeps the gold and says on the map that the candle offers
## again.
func test_a_late_tap_after_a_memory_declines_no_hearth() -> void:
	for width in [1600, 1560, 1280]:
		_new_save("spellcaster", 70)
		game.state["gold"] = 2040
		game.glimmer_candle("candle_morrow")
		game.save()
		await _continue_game()
		main.size = Vector2(width, 720)
		main.show_adventure()
		await _frames()
		main.story("memory_morrow")
		await _frames(3)
		var d := _dialogue()
		check(d != null and d.pages.size() == 2, "width=%d: the memory and the offer" % width)
		if d == null:
			return
		var memory_box: Rect2 = d._box.get_global_rect()
		var picked := ["<none>"]
		d.finished.connect(func(e): picked[0] = e)
		await _wait(0.3)
		_tap(memory_box.get_center())
		await _frames(3)
		check(d.pages[d.index].has("choices"), "width=%d: one tap shows the offer" % width)
		var buttons: Array = d._choices.get_children()
		eq(buttons.size(), 2, "width=%d: two choices" % width)
		for b in buttons:
			var r: Rect2 = (b as Control).get_global_rect()
			check(not r.intersects(memory_box), "width=%d: %s at %s is clear of the memory's box %s" % [width, b.text, r, memory_box])
			check(Rect2(Vector2.ZERO, Vector2(width, 720)).encloses(r), "width=%d: %s is on screen" % [width, b.text])
			check(r.size.y >= UI.TOUCH, "width=%d: %s is tall enough to tap" % [width, b.text])
		# The playtest's second tap came four seconds later, on the same spot.
		await _wait(0.7)
		for spot in [memory_box.get_center(), Vector2(840, 650), memory_box.end - Vector2(60, 20)]:
			_tap(spot)
			await _frames()
		eq(picked[0], "<none>", "width=%d: late taps on the box pick nothing" % width)
		eq(int(game.state["gold"]), 2040, "width=%d: no gold spent" % width)
		var not_now := _button_in(d, "Not now")
		_tap(not_now.get_global_rect().get_center())
		await _frames(2)
		eq(picked[0], "", "width=%d: Not now declines" % width)
		eq(int(_saved()["gold"]), 2040, "width=%d: Not now keeps the gold" % width)
		eq(main.adventure._toast.text, main.HEARTH_LATER, "width=%d: the map says the candle offers again" % width)
	_kill()

## The Fight or Not yet panel after a lantern scene sits above the story box,
## so a late tap where the player tapped to continue presses neither button.
## On each screen the whole panel shows.
func test_the_panel_after_a_lantern_scene_is_clear_of_the_story_box() -> void:
	for n in [1, 3]:
		for width in [1600, 1560, 1280]:
			_new_save("guardian", 71)
			for f in ["moth", "lantern1", "companion", "lantern2", "ferryman"].slice(0, 1 if n == 1 else 5):
				game.set_flag(f)
			game.state["lanterns"] = n - 1
			game.state["companion"] = "" if n == 1 else "bram"
			game.save()
			await _continue_game()
			main.size = Vector2(width, 720)
			main.show_adventure()
			await _frames()
			var key := "lantern%d_before" % n
			main.story(key, main._follow_up(key))
			await _frames(3)
			var d := _dialogue()
			if d == null:
				check(false, "lantern %d: the scene shows" % n)
				return
			var box: Rect2 = d._box.get_global_rect()
			await _finish(d)
			await _frames(2)
			var screen := Rect2(Vector2.ZERO, Vector2(width, 720))
			for answer in ["Fight", "Not yet"]:
				var b := _button_in(main, answer)
				check(b != null, "lantern %d width=%d: %s is offered" % [n, width, answer])
				if b == null:
					continue
				var r: Rect2 = b.get_global_rect()
				check(not r.intersects(box), "lantern %d width=%d: %s at %s is clear of the box %s" % [n, width, answer, r, box])
			var panel: Control = _button_in(main, "Fight").get_parent().get_parent().get_parent()
			check(screen.encloses(panel.get_global_rect()), "lantern %d width=%d: the panel %s shows whole" % [n, width, panel.get_global_rect()])
			_kill()

## The homecoming keeps the candles on the map blue until the page that says
## they turn gold. That page turns them gold, and they stay gold on the pages
## after it. A replay after a restart does the same. The families page shows
## a gold candle for each family. Both endings have the page.
func test_the_candles_turn_gold_on_the_homecoming_page() -> void:
	for e in ["beacon", "flotilla"]:
		var gold_pages: Array = World.STORY["ending_" + e].filter(func(p): return p.get("gold_candles", false))
		eq(gold_pages.size(), 1, "%s: one page turns the candles gold" % e)
		check(gold_pages.size() == 1 and String(gold_pages[0]["text"]).contains("turns gold"), "%s: the page says so" % e)
		_new_save("guardian", 72)
		for f in ["moth", "lantern1", "lantern2", "lantern3", "ferryman", "memory_candle_pell"]:
			game.set_flag(f)
		game.state["lanterns"] = 3
		game.state["companion"] = "bram"
		game.state["ending"] = e
		game.state["pending_story"] = "ending"
		game.save()
		await _continue_game()
		var d := _dialogue()
		check(d != null, "%s: the homecoming plays" % e)
		if d == null:
			return
		var mv: Control = main.adventure.map
		eq(mv.homecoming_gold(), 0.0, "%s: blue candles on the first page" % e)
		var at := -1
		for i in d.pages.size():
			if d.pages[i].get("gold_candles", false):
				at = i
		check(at > 0, "%s: the gold page comes after the first" % e)
		var before: bool = Sound.reduced_motion
		Sound.reduced_motion = false
		d.index = at
		d._show()
		await _frames(2)
		check(mv.homecoming_gold() > 0.0 and mv.homecoming_gold() < 1.0, "%s: the candles turn gold over a moment: %s" % [e, mv.homecoming_gold()])
		await _wait(mv.CANDLES_TURN + 0.2)
		eq(mv.homecoming_gold(), 1.0, "%s: the candles are gold" % e)
		d.index = at + 1
		d._show()
		await _frames(2)
		eq(mv.homecoming_gold(), 1.0, "%s: the candles stay gold on the families page" % e)
		var icons: Array = d.find_children("*", "Control", true, false).filter(func(c): return c.get("kind") == "candle_gold")
		eq(icons.size(), 4, "%s: a gold candle for each family" % e)
		eq(d.find_children("*", "Control", true, false).filter(func(c): return c.get("kind") == "candle").size(), 0, "%s: no blue candle on the families page" % e)
		Sound.reduced_motion = before
	_kill()

## The level-up page hides what is behind it, so nothing competes with its
## lines: on the recap its backdrop is solid, and on the map it is dark. On
## each screen the whole page shows.
func test_the_level_up_page_hides_what_is_behind_it() -> void:
	for width in [1600, 1560, 1280]:
		_new_save("spellcaster", 73)
		game.state["hero"]["xp"] = Progression.LEVEL_XP[2]
		game.state["lanterns"] = 3
		game.state["ending"] = "beacon"
		game.save()
		await _continue_game()
		main.size = Vector2(width, 720)
		_control("View hero").pressed.emit()
		_control("Choose now").pressed.emit()
		await _frames(3)
		var ov: Control = main.get_child(-1)
		check(ov.has_meta("levelup"), "width=%d: the level-up opens on the recap" % width)
		var back := ov.get_child(0) as ColorRect
		check(back != null and back.color.a >= 1.0, "width=%d: a solid backdrop on the recap" % width)
		var screen := Rect2(Vector2.ZERO, Vector2(width, 720))
		for c in ov.find_children("*", "Control", true, false):
			if c is Label or c is Button:
				check(screen.encloses((c as Control).get_global_rect()), "width=%d: %s shows whole" % [width, c.name])
		_kill()
	_new_save("spellcaster", 74)
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	game.save()
	await _continue_game()
	await _frames(3)
	var ov: Control = null
	for c in main.get_children():
		if c.has_meta("levelup") and not c.is_queued_for_deletion():
			ov = c
	check(ov != null, "the level-up opens on the map")
	if ov != null:
		check((ov.get_child(0) as ColorRect).color.a >= 0.89, "a dark backdrop on the map")
	_kill()

## The level sting plays when the level-up page opens. The choice is silent,
## so one level-up plays the sting once.
func test_one_level_up_plays_the_level_sting_once() -> void:
	_new_save("spellcaster", 76)
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	game.save()
	await _continue_game()
	await _frames(3)
	var ov: Control = null
	for c in main.get_children():
		if c.has_meta("levelup") and not c.is_queued_for_deletion():
			ov = c
	check(ov != null, "the level-up opens")
	if ov == null:
		return
	var opened := int(Sound._last_sfx.get("level", -1))
	check(opened >= 0, "the sting plays when the page opens")
	await _wait(0.2)
	var chooses := ov.find_children("*", "Button", true, false).filter(func(b): return b.text == "Choose")
	check(chooses.size() > 0, "the page offers a choice")
	if chooses.size() > 0:
		chooses[0].pressed.emit()
		await _frames(3)
		eq(game.state["hero"]["picks"].size(), 1, "the choice is made")
		eq(int(Sound._last_sfx.get("level", -1)), opened, "the choice plays no second sting")
	_kill()

## Begin answers at once: the button reads Setting out, and the rest of the
## hero choice takes no tap, while the map is built. Two presses start one
## adventure. Back does not close the choice once Begin is pressed.
func test_begin_says_setting_out_while_the_map_is_built() -> void:
	await _fresh_main()
	main.show_title()
	await _frames()
	main._choose_hero()
	await _frames()
	var begin := _button_in(main, "Begin as Wren")
	check(begin != null, "the hero choice offers Begin as Wren")
	if begin == null:
		return
	var choose: Node = main.get_child(-1)
	begin.pressed.emit()
	eq(begin.text, main.SETTING_OUT, "the button says that the adventure starts")
	check(begin.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the pressed button takes no second tap")
	for b in choose.find_children("*", "Button", true, false):
		if b != begin:
			check(b.disabled, "%s waits while the map is built" % b.text)
	check(not choose.has_meta("closable"), "Back does not close the choice")
	main._on_back()
	check(choose.is_inside_tree() and not choose.is_queued_for_deletion(), "Back leaves the choice in place")
	begin.pressed.emit()
	await _frames(4)
	check(main.adventure != null and is_instance_valid(main.adventure), "Begin opens the map")
	var open := main.get_children().filter(func(c): return c.get_script() == Dialogue and not c.is_queued_for_deletion())
	eq(open.size(), 1, "one intro after two presses")
	eq(game.state["hero"]["class"], "guardian", "Wren begins")
	_kill()


## Taps that go on after the last page of a scene do not plan or start a
## walk. A tap elsewhere plans its walk at once and ends the guard, so the
## next tap on the old spot plans the walk as usual.
func test_taps_after_a_scene_do_not_walk() -> void:
	_new_save("guardian", 41)
	game.state["hero"]["mp"] = 60
	game.save()
	await _continue_game()
	var adv: Control = main.adventure
	var hero: Vector2i = game.hero_pos()
	var goal := Vector2i(-1, -1)
	for step in [Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3), Vector2i(3, 3)]:
		var cell: Vector2i = hero + step
		if not game.find_path(hero, cell, true)["path"].is_empty() and game.object_at(cell).is_empty():
			goal = cell
			break
	check(goal.x >= 0, "a free cell near the hero")
	var spot: Vector2 = adv.map.get_global_transform_with_canvas() * (adv.map._center(goal) - adv.map.cam)
	main.story("intro")
	await _frames(3)
	var d := _dialogue()
	check(d != null, "the intro opens")
	if d == null:
		return
	while _dialogue() != null:
		await _wait(0.25)
		_tap(spot)
		await _frames()
	for i in 3:
		await _wait(0.25)
		_tap(spot)
		await _frames()
	check(adv.map.preview.is_empty(), "the taps after the scene plan no walk")
	eq(game.hero_pos(), hero, "the hero stays put")
	check(adv.journey.is_empty(), "no journey is set")
	var other := Vector2(-1, -1)
	for step in [Vector2i(-3, 0), Vector2i(0, -3), Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, -3)]:
		var cell: Vector2i = hero + step
		var at: Vector2 = adv.map.get_global_transform_with_canvas() * (adv.map._center(cell) - adv.map.cam)
		if other.x < 0 and cell != goal and at.distance_to(spot) > 2.0 * adv.map.TAP_GUARD_RADIUS \
				and not game.find_path(hero, cell, true)["path"].is_empty() and game.object_at(cell).is_empty():
			other = at
	check(other.x >= 0, "another free cell near the hero")
	_tap(other)
	await _frames()
	check(not adv.map.preview.is_empty() and adv.map.preview_goal != goal, "a tap elsewhere plans its walk at once")
	_tap(spot)
	await _frames()
	check(adv.map.preview_goal == goal and not adv.map.preview.is_empty(), "then a tap on the old spot plans the walk")
	eq(game.hero_pos(), hero, "one tap only plans it")
	_kill()

## While the first candle asks its question, the goal line still names the
## candle. It names the glade once the player answers, with either choice.
func test_the_goal_waits_for_the_candle_question() -> void:
	for effect in ["glimmer", ""]:
		_new_save("spellcaster", 42)
		game.state["hero"]["mp"] = 60
		game.save()
		await _continue_game()
		var adv: Control = main.adventure
		await _walk_to(World.object_by_id("candle_steps")["pos"])
		var d := _dialogue()
		check(d != null and _read(d).contains("as if it remembers something"), "the walk opens the candle")
		if d == null:
			return
		check(adv._objective.text.contains("blue candle on the Arden steps"), "under the question the goal is the candle: " + adv._objective.text)
		await _finish(d, effect)
		await _frames(3)
		var memory := _dialogue()
		if memory != null:
			await _finish(memory, "")
			await _frames(3)
		check(adv._objective.text.contains("starry glade"), "after '%s' the goal is the glade: %s" % [effect, adv._objective.text])
		check(_saved()["done"].has("candle_steps"), "after '%s' the save marks the candle" % effect)
	_kill()

## Each level-up card says how much mana the choice gives now, and the
## choice gives exactly that. A card that gives none says nothing.
func test_level_up_cards_say_what_mana_they_give() -> void:
	for gap in [-1, 3, 0]:
		for pick in 2:
			_new_save("spellcaster", 75)
			game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
			var top: int = game.stats()["max_mana"]
			game.state["hero"]["mana"] = 0 if gap < 0 else top - gap
			game.save()
			await _continue_game()
			await _frames(3)
			var ov: Control = null
			for c in main.get_children():
				if c.has_meta("levelup") and not c.is_queued_for_deletion():
					ov = c
			check(ov != null, "the level-up opens")
			if ov == null:
				return
			var chooses := ov.find_children("*", "Button", true, false).filter(func(b): return b.text == "Choose")
			eq(chooses.size(), 2, "two cards")
			var b: Button = chooses[pick]
			var line: Node = b.get_parent().get_node_or_null("Mana")
			var shown := 0
			if line != null:
				var words: String = line.get_child(1).text
				check(words.ends_with(" mana now"), "the card names mana: " + words)
				shown = int(words.trim_prefix("+").get_slice(" ", 0))
				check(shown > 0, "a card shows only a gain")
			var before: int = game.state["hero"]["mana"]
			b.pressed.emit()
			await _frames(2)
			eq(int(game.state["hero"]["mana"]) - before, shown, "mana %d, card %d: the card says what the choice gives" % [before, pick])
			if gap < 0:
				check(shown == 10, "from empty every card gives 10 mana")
			_kill()

## A level-up that opens when a scene ends keeps its Choose buttons clear of
## the story box, so a late tap where the player tapped to continue picks no
## lesson. The playtest tapped about every 2.5 s near (840, 560) on the box.
## Every level and offer of both heroes fits above the box on each screen.
func test_a_late_tap_after_a_scene_picks_no_level_up() -> void:
	for width in [1600, 1560, 1280]:
		_new_save("guardian", 76)
		game.save()
		await _continue_game()
		main.size = Vector2(width, 720)
		await _frames()
		main.story("moth")
		await _frames(3)
		var d := _dialogue()
		check(d != null, "width=%d: the scene shows" % width)
		if d == null:
			return
		var box: Rect2 = d._box.get_global_rect()
		game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
		while _dialogue() != null:
			await _wait(0.3)
			_tap(box.get_center())
			await _frames()
		await _frames(3)
		check(_levelup_open(), "width=%d: the level-up opens after the scene" % width)
		await _wait(2.5)
		var spots: Array = [Vector2(840, 530), Vector2(840, 560), Vector2(840, 650)]
		for fy in [0.1, 0.2, 0.3, 0.4, 0.5, 0.85]:
			for fx in [0.1, 0.35, 0.5, 0.65, 0.9]:
				spots.append(box.position + box.size * Vector2(fx, fy))
		for spot in spots:
			_tap(spot)
			await _frames()
		eq(game.state["hero"]["picks"].size(), 0, "width=%d: late taps on the box pick no lesson" % width)
		check(_levelup_open(), "width=%d: the level-up stays open" % width)
		_kill()
	var box_top: float = 720.0 - 16.0 - Dialogue.BOX_MIN_HEIGHT
	for cls in ["guardian", "spellcaster"]:
		for lvl in range(2, 7):
			for width in [1600, 1560, 1280]:
				_new_save(cls, 77)
				game.state["hero"]["xp"] = Progression.LEVEL_XP[lvl - 1]
				for i in lvl - 2:
					Progression.choose(game.state, Progression.offers(game.state, i + 2)[i % 2])
				game.save()
				await _continue_game()
				main.size = Vector2(width, 720)
				await _frames(3)
				var ov: Control = null
				for c in main.get_children():
					if c.has_meta("levelup") and not c.is_queued_for_deletion():
						ov = c
				check(ov != null, "%s level %d width=%d: the level-up opens" % [cls, lvl, width])
				if ov == null:
					continue
				var screen := Rect2(Vector2.ZERO, Vector2(width, 720))
				for b in ov.find_children("*", "Button", true, false):
					var r: Rect2 = (b as Control).get_global_rect()
					check(r.end.y <= box_top, "%s level %d width=%d: %s ends at %d, above the box at %d" % [cls, lvl, width, b.text, int(r.end.y), int(box_top)])
					check(r.size.y >= UI.TOUCH, "%s level %d width=%d: %s is tall enough" % [cls, lvl, width, b.text])
				for c in ov.find_children("*", "Control", true, false):
					if c is Label or c is Button:
						check(screen.encloses((c as Control).get_global_rect()), "%s level %d width=%d: %s shows whole at %s" % [cls, lvl, width, c.name, (c as Control).get_global_rect()])
				_kill()

## The playtest tapped five times, 2.5 s apart, on a three-page scene. The
## last two taps fell on the map where the story box had been: the first
## planned a walk and the second started it. Those taps now leave the hero
## in place and plan nothing. The sidebar takes a tap at once.
func test_taps_at_the_playtest_pace_after_a_scene_do_not_walk() -> void:
	_new_save("guardian", 41)
	game.state["hero"]["mp"] = 60
	game.save()
	await _continue_game()
	main.size = Vector2(1600, 720)
	main.show_adventure()
	await _frames(3)
	var adv: Control = main.adventure
	adv.walk_step_time = 0.0
	var hero: Vector2i = game.hero_pos()
	main.story("intro")
	await _frames(3)
	var d := _dialogue()
	check(d != null, "the intro opens")
	if d == null:
		return
	var box: Rect2 = d._box.get_global_rect()
	# A free cell under the story box that the hero can reach.
	var spot := Vector2(-1, -1)
	var to_map: Transform2D = adv.map.get_global_transform().affine_inverse()
	for fy in [0.5, 0.3, 0.7, 0.15, 0.85]:
		for fx in [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8, 0.1]:
			var p: Vector2 = box.position + box.size * Vector2(fx, fy)
			var local: Vector2 = to_map * p
			if spot.x >= 0 or not Rect2(Vector2.ZERO, adv.map.size).has_point(local):
				continue
			var cell := Vector2i(((local + adv.map.cam) / adv.map.TILE).floor())
			if cell != hero and game.is_explored(cell) and game.object_at(cell).is_empty() \
					and not game.find_path(hero, cell, true)["path"].is_empty():
				spot = p
	check(spot.x >= 0, "a free cell under the story box")
	if spot.x < 0:
		return
	while _dialogue() != null:
		await _wait(0.3)
		_tap(spot)
		await _frames()
	# The map guards the spot of the last taps. Nothing covers the sidebar.
	check(not adv.map.guarded_spots.is_empty(), "the map guards the spot of the last taps")
	check(adv.map.get_children().filter(func(c): return c is Control).is_empty(), "nothing covers the map or the sidebar")
	for i in 2:
		await _wait(2.5)
		_tap(spot)
		await _frames()
	await _wait(0.3)
	eq(game.hero_pos(), hero, "two late taps leave the hero in place")
	check(adv.journey.is_empty(), "two late taps set no journey")
	check(not adv.map.walking, "the hero does not walk")
	check(adv.map.preview.is_empty(), "the late taps on the guarded spot plan no way")
	# 3 seconds after the last late tap the guard ends, so a target under the
	# spot takes taps again.
	await _wait(3.2)
	_tap(spot)
	await _frames()
	check(not adv.map.preview.is_empty(), "3 seconds after the last late tap, a tap on the spot plans its way")
	eq(game.hero_pos(), hero, "one tap only plans it")
	_kill()

## The map ignores taps on the spots where the player tapped a scene, but
## nowhere else. After Mote's last page, two quick taps on a gold pile walk
## there at once: the first shows the way and the second sets off.
func test_two_quick_taps_on_gold_after_the_last_page_walk_there() -> void:
	for width in [1600, 1560, 1280]:
		_new_save("spellcaster", 42)
		game.state["done"]["glade_wisps"] = true
		game.state["hero"]["pos"] = [9, 2]
		game._reveal_around(Vector2i(9, 2))
		game.save()
		await _continue_game()
		main.size = Vector2(width, 720)
		main.show_adventure()
		await _frames(3)
		var adv: Control = main.adventure
		var gold := World.object_by_id("gold_north")
		var before := int(game.state["gold"])
		main.story("moth")
		await _frames(3)
		var d := _dialogue()
		check(d != null, "width=%d: Mote speaks" % width)
		if d == null:
			return
		var box: Rect2 = d._box.get_global_rect()
		var spot: Vector2 = d._hint.get_global_rect().get_center()
		while _dialogue() != null:
			await _wait(0.3)
			_tap(spot)
			await _frames()
		var mv: Control = adv.map
		var at: Vector2 = mv.get_global_transform() * (mv.cell_center(gold["pos"]) - mv.cam)
		check(not box.has_point(at) and at.distance_to(spot) > 120.0, "width=%d: the gold at %s is clear of the box" % [width, at])
		_tap(at)
		await _frames()
		check(not mv.preview.is_empty() and mv.preview_goal == gold["pos"], "width=%d: the first tap shows the way to the gold" % width)
		await _wait(0.15)
		_tap(at)
		await _frames()
		for i in 60:
			if not mv.walking and game.state["done"].has("gold_north"):
				break
			await _wait(0.1)
		check(game.state["done"].has("gold_north"), "width=%d: the second tap walks to the gold and takes it" % width)
		eq(int(game.state["gold"]), before + int(gold["amount"]), "width=%d: the gold is paid" % width)
		_kill()

## The playtest once declined a hearth with taps that were meant for the
## memory. The offer's choices sit above the story box. After Not now, late
## taps where the player tapped to continue, and on Not now itself, plan no
## way and light no hearth. A fresh tap elsewhere shows its way at once.
func test_late_taps_after_not_now_to_a_hearth_stay_put() -> void:
	for width in [1600, 1280]:
		_new_save("guardian", 79)
		game.state["gold"] = 2040
		game.state["hero"]["pos"] = [28, 9]
		game._reveal_around(Vector2i(28, 9))
		game.glimmer_candle("candle_morrow")
		game.save()
		await _continue_game()
		main.size = Vector2(width, 720)
		main.show_adventure()
		await _frames(3)
		var adv: Control = main.adventure
		adv.walk_step_time = 0.0
		var mv: Control = adv.map
		var hero: Vector2i = game.hero_pos()
		main.story("memory_morrow")
		await _frames(3)
		var d := _dialogue()
		check(d != null and d.pages[-1].has("choices"), "width=%d: the memory ends on the offer" % width)
		if d == null:
			return
		var picked := ["<none>"]
		d.finished.connect(func(e): picked[0] = e)
		var spot: Vector2 = d._box.get_global_rect().get_center()
		while not d.pages[d.index].has("choices"):
			await _wait(0.3)
			_tap(spot)
			await _frames()
		for gap in [0.3, 0.7]:
			await _wait(gap)
			_tap(spot)
			await _frames()
		eq(picked[0], "<none>", "width=%d: late taps on the box pick nothing" % width)
		var not_now := _button_in(d, "Not now")
		var no_spot: Vector2 = not_now.get_global_rect().get_center()
		_tap(no_spot)
		await _frames(2)
		eq(picked[0], "", "width=%d: Not now declines" % width)
		for gap in [0.1, 0.3, 2.5, 2.5]:
			await _wait(gap)
			for s in [spot, no_spot]:
				_tap(s)
				await _frames()
		await _wait(0.2)
		eq(game.hero_pos(), hero, "width=%d: the late taps leave the hero in place" % width)
		check(mv.preview.is_empty() and adv.journey.is_empty(), "width=%d: the late taps plan no way" % width)
		check(_dialogue() == null, "width=%d: the late taps open nothing" % width)
		eq(int(game.state["gold"]), 2040, "width=%d: no gold spent" % width)
		check(not game.state.get("homes", {}).get("candle_morrow", false), "width=%d: no hearth lit" % width)
		# A reachable cell away from both spots: one tap shows its way at once.
		var fresh := Vector2(-1, -1)
		var to_map: Transform2D = mv.get_global_transform().affine_inverse()
		for dy in [-2, 2, -3, 3]:
			for dx in [-2, 2, -1, 1, 0]:
				var cell := hero + Vector2i(dx, dy)
				var p: Vector2 = mv.get_global_transform() * (mv.cell_center(cell) - mv.cam)
				if fresh.x >= 0 or not Rect2(Vector2.ZERO, mv.size).has_point(to_map * p):
					continue
				if p.distance_to(spot) < 120 or p.distance_to(no_spot) < 120 or not game.is_explored(cell) \
						or not game.object_at(cell).is_empty() or game.find_path(hero, cell, true)["path"].is_empty():
					continue
				fresh = p
		check(fresh.x >= 0, "width=%d: a free cell away from the guarded spots" % width)
		if fresh.x >= 0:
			_tap(fresh)
			await _frames()
			check(not mv.preview.is_empty(), "width=%d: a fresh tap elsewhere shows the way at once" % width)
			eq(game.hero_pos(), hero, "width=%d: one tap does not walk" % width)
		_kill()

## A page counts its time on screen from the first frame that draws it. On a
## slow phone the map and the first page of the intro take seconds to build,
## and a tap made meanwhile arrives after them. It does not skip the page.
func test_a_tap_during_a_slow_first_frame_skips_no_page() -> void:
	await _fresh_main()
	var d: Control = Dialogue.new()
	d.setup([{"who": "narrator", "text": "One"}, {"who": "narrator", "text": "Two"}, {"who": "narrator", "text": "Three"}])
	main.add_child(d)
	await _frames()
	# The frame that builds the map takes this long, and then it is drawn.
	OS.delay_msec(400)
	RenderingServer.frame_post_draw.emit()
	_tap(d._box.get_global_rect().get_center())
	await _frames()
	eq(d.index, 0, "a tap from the slow frame keeps the first page")
	await _wait(0.3)
	_tap(d._box.get_global_rect().get_center())
	await _frames()
	eq(d.index, 1, "a tap after the page shows turns it")
	_kill()

## The tester tapped Tap to continue on a memory, then the same spot again.
## For every candle and both heroes, a second tap 0.3 s, 1 s and 4 s later
## declines and pays no hearth.
func test_late_taps_after_any_memory_decline_no_hearth() -> void:
	for cls in ["guardian", "spellcaster"]:
		for o in World.OBJECTS.filter(func(x): return x["type"] == "candle"):
			_new_save(cls, 78)
			game.state["gold"] = 2040
			game.glimmer_candle(o["id"])
			game.save()
			await _continue_game()
			main.story(o["memory"])
			await _frames(3)
			var d := _dialogue()
			check(d != null and d.pages[-1].has("choices"), "%s %s: the memory ends on the offer" % [cls, o["id"]])
			if d == null:
				continue
			var picked := ["<none>"]
			d.finished.connect(func(e): picked[0] = e)
			var spots: Array = [d._hint.get_global_rect().get_center(), d._box.get_global_rect().get_center(), Vector2(840, 650)]
			# Tap to continue until the offer shows.
			while not d.pages[d.index].has("choices"):
				await _wait(0.3)
				_tap(spots[0])
				await _frames()
			for gap in [0.3, 0.7, 3.0]:
				await _wait(gap)
				for s in spots:
					_tap(s)
					await _frames()
			eq(picked[0], "<none>", "%s %s: late taps pick nothing" % [cls, o["id"]])
			eq(int(game.state["gold"]), 2040, "%s %s: no gold spent" % [cls, o["id"]])
			check(not game.state.get("homes", {}).get(o["id"], false), "%s %s: no hearth lit" % [cls, o["id"]])
			_kill()

## The map says once that a declined hearth waits at its candle. A second
## Not now, at the same candle or another, says nothing more.
func test_the_hearth_waits_line_shows_once() -> void:
	_new_save("guardian", 79)
	game.state["gold"] = 2040
	game.glimmer_candle("candle_morrow")
	game.glimmer_candle("candle_quill")
	game.save()
	await _continue_game()
	for id in ["candle_morrow", "candle_quill"]:
		main.adventure._toast.text = ""
		main.story(World.object_by_id(id)["memory"])
		await _frames(3)
		var d := _dialogue()
		check(d != null, "%s: the memory shows" % id)
		if d == null:
			return
		await _finish(d, "")
		await _frames(2)
		eq(main.adventure._toast.text, main.HEARTH_LATER if id == "candle_morrow" else "", "%s: the line after Not now" % id)
	_kill()

## The recap counts the memories under a gold candle, as the families page
## shows them after the boats come home.
func test_the_recap_shows_a_gold_candle() -> void:
	_new_save("spellcaster", 80)
	game.state["lanterns"] = 3
	game.state["ending"] = "flotilla"
	var recap: Control = EndingRecap.build(game.state)
	var kinds: Array = recap.find_children("*", "Control", true, false).map(func(c): return c.get("kind"))
	check("candle_gold" in kinds, "the recap has a gold candle")
	check(not "candle" in kinds, "the recap has no blue candle")
	recap.free()
	_kill()

# --- The morning report after a stop (playtest F08) ---------------------------

## Opens the map of the saved game on a new main screen, as after Begin.
func _open_map() -> Control:
	main = Main.new()
	main.size = Vector2(1600, 720)
	game.get_tree().root.add_child(main)
	main.show_adventure()
	await _frames(3)
	return main.adventure

## A stop soon after the morning report, before the player does anything
## more, still shows the report on Continue. Both nights here bring only
## gold, whose report is the shortest. After a Camp and walk on night the
## walk starts as the report ends, and saves only when it stops. The
## replayed report shows once: after it, Continue shows none.
func test_a_stop_just_after_the_morning_report_shows_it_again_once() -> void:
	for kind in ["end day", "camp and walk on"]:
		_new_save("guardian", 5)
		game.set_flag("moth")
		game.state["hero"]["mp"] = 0
		game.save()
		var adv := await _open_map()
		if kind == "camp and walk on":
			var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(9, 3), true)
			await adv._walk(found["path"], found["costs"], {})
			check(not adv.journey.is_empty(), "%s: a journey waits for the night" % kind)
			adv.walk_on()
		else:
			adv._end_day()
		await _frames(2)
		check(adv.day_changing(), "%s: the report shows" % kind)
		if not adv.day_changing():
			_kill()
			continue
		eq(adv._day_change.entries.size(), 1, "%s: the night brought only gold: %s" % [kind, adv._day_change.entries])
		adv._day_change.finish()
		await _frames(1)
		if kind == "camp and walk on":
			check(adv.map.walking, "the walk is under way")
		check(not game.state.has("report_day"), "%s: the game forgets the report" % kind)
		eq(_saved().get("report_day", 0), 2, "%s: the save keeps the report's day" % kind)
		# The app stops here.
		await _continue_game()
		await _frames(3)
		var again: Control = main.adventure
		check(again.day_changing(), "%s: Continue shows the report again" % kind)
		if again.day_changing():
			eq(again._day_change.day, 2, "%s: the report of day 2" % kind)
			again._day_change.finish()
			await _frames(1)
		eq(_saved().get("report_day", 0), 0, "%s: once replayed, the save forgets it" % kind)
		await _continue_game()
		await _frames(3)
		check(not main.adventure.day_changing(), "%s: a second Continue shows no report" % kind)
		_kill()

## A level-up that Continue shows over the map comes first. The morning report
## waits under it and shows once the level-up is chosen.
func test_a_saved_level_up_comes_before_the_replayed_report() -> void:
	_new_save("guardian", 6)
	game.state["day"] = 3
	game.state["town"]["last_day"] = 3
	game.state["town"]["news"] = ["Day 3: +500 gold.", "Hester hired 4 Quay Guards for the garrison."]
	game.state["report_day"] = 3
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	game.save()
	await _continue_game()
	await _frames(3)
	check(_levelup_open(), "the level-up shows")
	check(not main.adventure.day_changing(), "the report waits under the level-up")
	eq(game.state.get("report_day", 0), 3, "the report is still due")
	var choose := _control("Choose")
	if choose == null:
		check(false, "a Choose button")
		_kill()
		return
	choose.pressed.emit()
	await _frames(3)
	check(not _levelup_open(), "the level-up is chosen")
	check(main.adventure.day_changing(), "the report shows after the level-up")
	if main.adventure.day_changing():
		eq(main.adventure._day_change.day, 3, "the report of day 3")
		main.adventure._day_change.finish()
		await _frames(1)
	eq(_saved().get("report_day", 0), 0, "the save forgets the report")
	_kill()

# --- A planned journey after Continue -------------------------------------------

## A journey that stopped for the night is in the save. Continue shows its way
## on the map again and offers Camp and walk on, and Walk on goes on to the
## same goal. When the journey ends, the save forgets it. A save without the
## key, or with a key that this version cannot read, has no journey.
func test_a_planned_journey_is_there_after_continue() -> void:
	_new_save("guardian", 8)
	game.set_flag("moth")
	game.state["hero"]["mp"] = 10
	game.save()
	var adv := await _open_map()
	adv.walk_step_time = 0.0
	var goal := Vector2i(9, 3)
	var found: Dictionary = game.find_path(game.hero_pos(), goal, true)
	await adv._walk(found["path"], found["costs"], {})
	await _frames(1)
	check(not adv.journey.is_empty(), "the walk stopped short with a journey")
	var stood: Vector2i = game.hero_pos()
	eq(_saved().get("journey", {}).get("goal", []), [goal.x, goal.y], "the save holds the goal")
	var label: String = adv.journey["label"]
	# The app stops here.
	await _continue_game()
	await _frames(2)
	var again: Control = main.adventure
	eq(game.hero_pos(), stood, "the hero stands where the walk stopped")
	eq(again.journey.get("goal", Vector2i(-1, -1)), goal, "the journey's goal is back")
	eq(again.journey.get("label", ""), label, "the journey's name is back")
	eq(again.map.preview_goal, goal, "the map shows the way again")
	check(not again.map.preview.get("path", []).is_empty(), "the way has steps")
	check(again._action.visible, "the sidebar offers the journey")
	eq(again._action_btn.text, "Camp and walk on", "the journey action")
	again.walk_step_time = 0.0
	again.day_change_scale = 0.0
	await again.walk_on()
	await _frames(2)
	eq(game.hero_pos(), goal, "Walk on reached the goal")
	check(again.journey.is_empty(), "the journey ended")
	check(not _saved().has("journey"), "the save forgets the journey")
	_kill()
	for bad in [{"goal": "far"}, {"goal": [99, 2]}, {"goal": [9, 3], "target_id": "no_such_place"}, "x"]:
		_new_save("guardian", 8)
		game.state["journey"] = bad
		game.save()
		await _continue_game()
		await _frames(2)
		check(main.adventure.journey.is_empty(), "%s: no journey" % [bad])
		check(not game.state.has("journey"), "%s: the game drops the key" % [bad])
		_kill()

## A level-up saved at the ending is named in words beside View hero, not
## only by the gold dot. The words fit beside the button at every phone width
## and go once no level-up waits.
func test_a_level_up_at_the_ending_is_named_beside_view_hero() -> void:
	_new_save("guardian", 57)
	game.state["hero"]["xp"] = Progression.LEVEL_XP[2]
	game.state["lanterns"] = 3
	game.state["ending"] = "beacon"
	game.state["pending_story"] = "ending"
	game.save()
	await _continue_game()
	await _finish(_dialogue())
	for width in [1600, 1560, 1280]:
		main.size = Vector2(width, 720)
		await _frames(2)
		var note: Label = main.screen.find_child("LevelUpWaits", true, false)
		var hero := _control("View hero")
		check(note != null and note.is_visible_in_tree(), "%d: the words show" % width)
		check(hero != null and hero.size.y >= 56, "%d: View hero is a full touch target" % width)
		if note == null or hero == null:
			break
		eq(note.text, "Level-up waiting", "%d: the words" % width)
		var n := note.get_global_rect()
		var h := hero.get_global_rect()
		check(n.end.x <= h.position.x and absf(n.get_center().y - h.get_center().y) < 2.0,
			"%d: the words stand beside the button" % width)
		check(Rect2(Vector2.ZERO, main.size).encloses(h) and n.position.x >= 0, "%d: both on the screen" % width)
	check(main.screen.find_child("SavedDot", true, false) != null, "the gold dot stays")
	game.state["hero"]["xp"] = 0
	main.show_ending()
	await _frames(2)
	check(main.screen.find_child("LevelUpWaits", true, false) == null, "no words when no level-up waits")
	check(_control("View hero") != null, "View hero is still there")
	_kill()

## The sidebar's candle row follows the map during the homecoming. While the
## map holds the candles blue, a candle whose memory the player never saw
## stays unlit in the row too. The page that turns the map's candles gold
## turns the row gold, and the row is drawn again once the map's candles are
## half way gold.
func test_the_sidebar_candles_wait_for_the_homecoming_page() -> void:
	_new_save("guardian", 72)
	for f in ["moth", "lantern1", "lantern2", "lantern3", "ferryman", "memory_candle_pell"]:
		game.set_flag(f)
	game.state["lanterns"] = 3
	game.state["companion"] = "bram"
	game.state["ending"] = "beacon"
	game.state["pending_story"] = "ending"
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null, "the homecoming plays")
	if d == null:
		_kill()
		return
	var adv: Control = main.adventure
	var mv: Control = adv.map
	var unseen := ""
	for o in World.OBJECTS:
		if o["type"] == "candle" and o["id"] != "candle_pell":
			unseen = o["id"]
	check(adv.candle_burns("candle_pell"), "a seen candle burns on the first page")
	check(not adv.candle_burns(unseen), "an unseen candle waits on the first page, as on the map")
	var drawn: Array = []
	adv._tracker.draw.connect(func(): drawn.append(mv.homecoming_gold()))
	var at := -1
	for i in d.pages.size():
		if d.pages[i].get("gold_candles", false):
			at = i
	var before: bool = Sound.reduced_motion
	Sound.reduced_motion = false
	d.index = at
	d._show()
	await _wait(mv.CANDLES_TURN + 0.2)
	check(adv.candle_burns(unseen), "the gold page turns the unseen candle gold")
	check(drawn.any(func(g): return g >= 0.5), "the row is drawn once the map's candles are gold: %s" % [drawn])
	Sound.reduced_motion = before
	_kill()

## A journey that the player cancels with ✕ stays cancelled after a stop and
## Continue.
func test_a_cancelled_journey_stays_cancelled_after_continue() -> void:
	_new_save("guardian", 8)
	game.set_flag("moth")
	game.state["hero"]["mp"] = 10
	game.save()
	var adv := await _open_map()
	adv.walk_step_time = 0.0
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(12, 2), true)
	await adv._walk(found["path"], found["costs"], {})
	await _frames(1)
	check(not adv.journey.is_empty(), "the walk stopped short with a journey")
	adv.cancel_journey()
	await _frames(1)
	check(not _saved().has("journey"), "the save forgets the cancelled journey")
	# The app stops here.
	await _continue_game()
	await _frames(2)
	check(main.adventure.journey.is_empty(), "no journey after Continue")
	check(main.adventure.map.preview.is_empty(), "the map shows no way")
	_kill()

## After Continue, the hint line of a journey that comes back names the
## button that the sidebar shows: Camp and walk on for a hero out of moves,
## Walk on for a hero who can still step toward the goal.
func test_a_journey_after_continue_names_the_button_it_shows() -> void:
	_new_save("guardian", 8)
	game.set_flag("moth")
	game.state["hero"]["mp"] = 10
	game.save()
	var adv := await _open_map()
	adv.walk_step_time = 0.0
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(12, 2), true)
	await adv._walk(found["path"], found["costs"], {})
	await _frames(1)
	# The app stops here, with the hero out of moves for today.
	await _continue_game()
	await _frames(2)
	var again: Control = main.adventure
	check(not again.journey.is_empty(), "the journey is back")
	eq(again._action_btn.text, "Camp and walk on", "the button")
	check(again._info.text.begins_with("Tap Camp and walk on"), "the hint names the button: " + again._info.text)
	# The same journey on a new day, with the moves full again.
	game.state["hero"]["mp"] = int(game.stats()["max_mp"])
	game.save()
	await _continue_game()
	await _frames(2)
	again = main.adventure
	eq(again._action_btn.text, "Walk on", "the button on a new day")
	check(again._info.text.begins_with("Walk on to"), "the hint names the button: " + again._info.text)
	_kill()

# --- Level-up spell lines and the families' names ---------------------------

## The level-up page with one card that offers `want`, for a spellcaster with
## 4 mana who learnt Mend at level 2. Returns the overlay, or null when no
## seed offers it.
func _levelup_offering(want: String) -> Control:
	for seed_value in range(1, 300):
		_new_save("spellcaster", seed_value)
		game.state["hero"]["picks"] = [{"level": 2, "offers": ["spell:mend", "attack"], "pick": "spell:mend"}]
		game.state["hero"]["xp"] = Progression.LEVEL_XP[2]
		game.state["hero"]["mana"] = 4
		if want in Progression.offers(game.state, 3):
			break
	if not want in Progression.offers(game.state, 3):
		return null
	game.save()
	await _continue_game()
	await _frames(3)
	for c in main.get_children():
		if c.has_meta("levelup") and not c.is_queued_for_deletion():
			return c
	return null

## On a Power card each spell that Power makes stronger has its own line: a
## small painting of the spell and its change on one unbroken line, such as
## "Mend 29 → 36 health". The mana that the level-up gives now keeps its own
## line, and every line stays inside the card at each screen size.
func test_a_power_card_gives_each_spell_its_own_line() -> void:
	var ov: Control = await _levelup_offering("power")
	check(ov != null, "a level-up offers Power")
	if ov == null:
		return
	var power := Progression.stats(game.state)["power"] as int
	var want := {"ember": "Ember Bolt %d → %d damage" % [Creatures.spell_amount("ember", power), Creatures.spell_amount("ember", power + 1)],
		"mend": "Mend %d → %d health" % [Creatures.spell_amount("mend", power), Creatures.spell_amount("mend", power + 1)]}
	for width in [1600, 1560, 1280]:
		main.size = Vector2(width, 720)
		await _frames(3)
		var spells: Control = ov.find_child("Spells", true, false)
		check(spells != null, "width=%d: the Power card lists its spells" % width)
		if spells == null:
			continue
		var card := spells.get_parent().get_parent() as Control
		for sp in want:
			var row: Control = spells.find_child("Spell_" + sp, false, false)
			check(row != null, "width=%d: %s has its own line" % [width, sp])
			if row == null:
				continue
			check(row.get_child(0).get_script() == load("res://ui/spell_picture.gd"), "width=%d: %s shows its painting" % [width, sp])
			var l: Label = row.find_child("Change", false, false)
			eq(l.text, want[sp], "width=%d: %s's change" % [width, sp])
			eq(l.get_line_count(), 1, "width=%d: %s's change stays on one line" % [width, sp])
			check(card.get_global_rect().encloses(l.get_global_rect()), "width=%d: %s's line is inside the card" % [width, sp])
		var choose: Button = card.find_children("*", "Button", true, false)[0]
		var mana: Control = card.find_child("Mana", true, false)
		check(mana != null and mana.get_global_rect().position.y >= spells.get_global_rect().end.y, "width=%d: +mana now has its own line under the spells" % width)
		check(choose.get_global_rect().position.y >= spells.get_global_rect().end.y, "width=%d: Choose stays under the spells" % width)
		check(Rect2(Vector2.ZERO, Vector2(width, 720)).encloses(card.get_global_rect()), "width=%d: the card fits the screen" % width)
	_kill()

## A Knowledge card names its figure "Maximum mana", so it never reads as the
## mana that the level-up gives now, which keeps its own line.
func test_a_knowledge_card_says_maximum_mana() -> void:
	var ov: Control = await _levelup_offering("knowledge")
	check(ov != null, "a level-up offers Knowledge")
	if ov == null:
		return
	var unit: Label = null
	for l in ov.find_children("Unit", "Label", true, false):
		if l.text.contains("mana"):
			unit = l
	check(unit != null and unit.text == "Maximum mana", "the Knowledge figure says Maximum mana: %s" % (unit.text if unit else "none"))
	var lines := ov.find_children("Mana", "", true, false)
	check(not lines.is_empty() and lines[0].get_child(1).text.ends_with(" mana now"), "+mana now keeps its own line")
	_kill()

## The families' page names each family in large type beside its two marks,
## and leaves more room between the families, at each screen size.
func test_the_families_page_names_each_family() -> void:
	_new_save("guardian", 23)
	for f in ["moth", "lantern1", "lantern2", "lantern3", "ferryman", "memory_candle_pell", "memory_candle_quill"]:
		game.set_flag(f)
	game.state["lanterns"] = 3
	game.state["companion"] = "bram"
	game.state["ending"] = "beacon"
	game.state["homes"] = {"candle_steps": true}
	game.state["pending_story"] = "ending"
	game.save()
	await _continue_game()
	var d := _dialogue()
	check(d != null, "the homecoming shows")
	if d == null:
		return
	for i in d.pages.size():
		if d.pages[i].has("families"):
			d.index = i
	d._show()
	for width in [1600, 1560, 1280]:
		main.size = Vector2(width, 720)
		await _frames(3)
		var rows: Array = d.find_children("Family_*", "HBoxContainer", true, false)
		eq(rows.size(), 4, "width=%d: four rows" % width)
		for i in rows.size():
			var id := String(rows[i].name).trim_prefix("Family_")
			var name: Label = rows[i].find_child("Name", false, false)
			check(name != null, "width=%d: %s has a name" % [width, id])
			if name == null:
				continue
			eq(name.text, World.FAMILIES[id]["house"], "width=%d: the name" % width)
			var line: Label = rows[i].find_child("Line", false, false)
			check(name.get_theme_font_size("font_size") >= line.get_theme_font_size("font_size") + 3, "width=%d: %s's name is larger than its line" % [width, id])
			check(name.get_global_rect().end.x + 8.0 <= line.get_global_rect().position.x, "width=%d: %s's name stands clear of its line" % [width, id])
			if i > 0:
				var gap: float = (rows[i] as Control).get_global_rect().position.y - (rows[i - 1] as Control).get_global_rect().end.y
				check(gap >= 12.0, "width=%d: %.0f px between two families" % [width, gap])
	_kill()
