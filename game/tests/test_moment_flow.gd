extends "res://tests/test_case.gd"
## The lantern moment, the level-up and what the map shows around them,
## through the real screens with the save on disk. `run_story_tests.gd` runs
## it with the flow suites.

var Main: Script = load("res://ui/main.gd")
var Dialogue: Script = load("res://ui/dialogue.gd")
var LanternMoment: Script = load("res://ui/lantern_moment.gd")
var main: Control

func _frames(n: int = 2) -> void:
	for i in n:
		await game.get_tree().process_frame

func _wait(seconds: float) -> void:
	await game.get_tree().create_timer(seconds).timeout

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

func _new_save(cls: String, seed_value: int) -> void:
	game.new_game(cls, seed_value)
	game.state["pending_story"] = ""

func _saved() -> Dictionary:
	return game._from_json(JSON.parse_string(FileAccess.get_file_as_string(game.save_path)))

func _dialogue() -> Control:
	for c in main.get_children():
		if c.get_script() == Dialogue and not c.is_queued_for_deletion():
			return c
	return null

func _levelup() -> Control:
	for c in main.get_children():
		if c.has_meta("levelup") and not c.is_queued_for_deletion():
			return c
	return null

func _moments() -> Array:
	return main.get_children().filter(func(c): return c.get_script() == LanternMoment and not c.is_queued_for_deletion())

func _button_in(node: Node, prefix: String) -> Button:
	if node == null:
		return null
	for b in node.find_children("*", "Button", true, false):
		if String(b.text).begins_with(prefix) and not b.is_queued_for_deletion():
			return b
	return null

## Taps at a point on the canvas through the engine's own input.
func _tap(canvas_pos: Vector2) -> void:
	var root: Window = game.get_tree().root
	var pos: Vector2 = root.get_final_transform() * canvas_pos
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e)

## Wins the market lantern battle on a real main screen and presses Continue.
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

## While the map shows the new lantern dark, the sidebar shows it dark too,
## and its income leaves out the market that the lantern reopens. Both change
## when the map lights the lantern.
func test_the_sidebar_waits_for_the_lantern_moment() -> void:
	await _win_market_lantern(80)
	var adv: Control = main.adventure
	var map: Control = adv.map
	check(map.lantern_moment_playing(), "the moment plays")
	var full := Town.income(game.state["town"])
	var before := full - int(Town.BUILDINGS["market"]["income"])
	await _frames(2)
	eq(adv.tracker_lit(), 0, "the sidebar shows no lantern lit during the moment")
	eq(adv.gold_income(), before, "the income before the market opens")
	var t := 0.0
	while not _moments().is_empty() and t < 4.0:
		await _wait(0.05)
		t += 0.05
	await _frames(2)
	eq(adv.tracker_lit(), 1, "the sidebar shows the lantern lit after the moment")
	eq(adv.gold_income(), full, "the income with the market")
	_kill()

## A tap in the first moments of the lantern moment, such as the second tap
## of a double tap on Continue, does not skip it. A later tap does.
func test_a_quick_tap_does_not_skip_the_lantern_moment() -> void:
	await _win_market_lantern(81)
	var map: Control = main.adventure.map
	check(map.lantern_moment_playing(), "the moment plays")
	var m: Control = _moments()[0] if not _moments().is_empty() else null
	if m == null:
		return
	_tap(m.get_global_rect().get_center())
	await _frames(2)
	check(map.lantern_moment_playing(), "a quick tap leaves the moment playing")
	await _wait(LanternMoment.TAP_GRACE_MS / 1000.0)
	_tap(m.get_global_rect().get_center())
	await _frames(2)
	check(not map.lantern_moment_playing(), "a tap after the grace shows the lit map")
	eq(map._lanterns(), 1, "the lantern is lit")
	_kill()

## With reduced motion, taps during the moment do not hold it back. The scene
## opens after the short fade, however often the player taps.
func test_taps_with_reduced_motion_do_not_delay_the_scene() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	await _win_market_lantern(82)
	var start := Time.get_ticks_msec()
	var opened := -1
	while Time.get_ticks_msec() - start < 2000:
		for m in _moments():
			m.skip()
		if _dialogue() != null:
			opened = Time.get_ticks_msec() - start
			break
		await _wait(0.1)
	check(opened >= 0 and opened < 1000, "the scene opened %d ms after the moment began, while the player tapped" % opened)
	Sound.reduced_motion = was
	_kill()

## A stop on the result or during the lantern moment loses nothing: Continue
## plays the moment again, and then the victory scene opens.
func test_continue_replays_the_lantern_moment() -> void:
	await _win_market_lantern(83)
	eq(_saved()["pending_story"], "lantern1_after", "the save holds the pending scene")
	await _continue_game()
	check(_moments().size() == 1, "the moment plays after Continue")
	var map: Control = main.adventure.map
	eq(map._lanterns(), 0, "the map shows the lantern dark first")
	check(_dialogue() == null, "no scene during the moment")
	var t := 0.0
	while not _moments().is_empty() and t < 4.0:
		await _wait(0.05)
		t += 0.05
	await _frames()
	var d := _dialogue()
	check(d != null and d.index == 0, "the victory scene opens after the moment")
	_kill()

## The level-up can open under the finger that closed the last page. A tap on
## a Choose button in its first moments picks nothing. A later tap picks.
func test_a_quick_tap_on_the_level_up_picks_nothing() -> void:
	_new_save("guardian", 84)
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	game.save()
	await _continue_game()
	await _frames()
	var ov := _levelup()
	check(ov != null, "the level-up is open")
	if ov == null:
		return
	var b := _button_in(ov, "Choose")
	check(b != null, "a card has a Choose button")
	if b == null:
		return
	_tap(b.get_global_rect().get_center())
	await _frames(2)
	eq(game.state["hero"]["picks"].size(), 0, "picks after a quick tap")
	await _wait(Dialogue.CHOICE_DELAY_MS / 1000.0 + 0.05)
	_tap(b.get_global_rect().get_center())
	await _frames(2)
	eq(game.state["hero"]["picks"].size(), 1, "picks after a tap once the cards are in view")
	_kill()

## When the mill scene ends with a level-up waiting, the Tide Compass toast
## waits until the upgrade is chosen, so the level-up does not hide it.
func test_the_compass_toast_waits_for_the_level_up() -> void:
	_new_save("spellcaster", 85)
	game.state["lanterns"] = 2
	game.state["companion"] = "odile"
	game.save()
	await _continue_game()
	await _frames()
	check(_levelup() == null, "no level-up before the scene")
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	check(Progression.pending_levels(game.state) > 0, "a level-up waits")
	main.story("lantern2_after")
	await _frames()
	var d := _dialogue()
	check(d != null, "the mill scene shows")
	if d == null:
		return
	d._choose("guess_callum")
	await _frames(3)
	var ov := _levelup()
	check(ov != null, "the level-up opens after the scene")
	check(not (main.adventure._toast_t > 0.0 and main.adventure._toast.text.begins_with("Found the")), "no toast under the level-up")
	if ov == null:
		return
	var b := _button_in(ov, "Choose")
	b.pressed.emit()
	await _frames(3)
	eq(main.adventure._toast.text, "Found the Tide Compass: +1 Luck, +8 Movement.", "the toast after the choice")
	check(main.adventure._toast_t > 3.0, "the toast has its full time")
	_kill()

## After a camp battle, the claim toast shows for 6 seconds of map time. Its
## time waits for the new map's first frames, and for a level-up page or a
## story page that the battle opened, so it never runs out behind them.
func test_the_claim_toast_waits_for_the_map_and_its_pages() -> void:
	_new_save("guardian", 94)
	game.save()
	await _continue_game()
	var want := "+2 bell bronze. Bell Foundry works for Saltmere: +1 each morning."
	# A plain win: the toast has its 6 seconds when the map first shows it.
	game.state["done"]["foundry"] = true
	main._after_battle({"outcome": "win", "claimed": "foundry"})
	var adv: Control = main.adventure
	await _frames(1)
	eq(adv._toast.text, want, "the claim's toast")
	eq(adv._toast_t, 6.0, "its time has not started before the map shows it")
	await _wait(1.0)
	check(adv._toast_t > 4.5 and adv._toast_t < 5.6, "a second later about 5 seconds are left: %.2f" % adv._toast_t)
	# A level-up opens after the battle. The toast shows after the choice.
	game.state["hero"]["xp"] = Progression.LEVEL_XP[1]
	main._after_battle({"outcome": "win", "claimed": "quarry"})
	adv = main.adventure
	await _frames(3)
	var ov := _levelup()
	check(ov != null, "the level-up opens")
	check(not adv._toast.text.begins_with("+2 stone"), "no claim toast under the level-up")
	if ov != null:
		await _wait(0.5)
		_button_in(ov, "Choose").pressed.emit()
		await _frames(1)
		eq(adv._toast.text, "+2 stone. Quarry works for Saltmere: +2 each morning.", "the toast after the choice")
		check(adv._toast_t > 5.9, "it has its full time: %.2f" % adv._toast_t)
	# A story page opens after the battle. The toast waits behind it.
	main._after_battle({"outcome": "win", "claimed": "sawmill", "story": "intro"})
	adv = main.adventure
	await _frames(2)
	var d := _dialogue()
	check(d != null, "the story page opens")
	await _wait(0.8)
	if adv._toast.text.begins_with("+2 timber"):
		eq(adv._toast_t, 6.0, "the toast's time waits while the page shows")
	if d != null:
		d.index = d.pages.size()
		d._show()
	await _frames(3)
	eq(adv._toast.text, "+2 timber. Sawmill works for Saltmere: +2 each morning.", "the toast after the page")
	check(adv._toast_t > 5.8, "it starts once the page has closed: %.2f" % adv._toast_t)
	await _wait(1.0)
	check(adv._toast_t < 5.5, "then its time runs: %.2f" % adv._toast_t)
	adv.toast("")
	_kill()

## After a return from the background, the game draws every frame for 3
## seconds and counts the return as a touch. Then the low-processor mode
## that was set before comes back, so a screen at rest settles as before. A
## second return within the 3 seconds extends them.
func test_a_return_draws_every_frame_for_three_seconds() -> void:
	_new_save("guardian", 95)
	game.save()
	await _continue_game()
	var Calm: Script = load("res://ui/calm.gd")
	var before := OS.low_processor_usage_mode
	for mode in [true, false]:
		OS.low_processor_usage_mode = mode
		Calm.pretend_idle(70000)
		check(Calm.settled(), "the map has settled")
		main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		check(not OS.low_processor_usage_mode, "mode %s: the game draws every frame after the return" % mode)
		check(not Calm.settled(), "mode %s: the return counts as a touch" % mode)
		await _wait(1.5)
		main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		await _wait(2.0)
		check(not OS.low_processor_usage_mode, "mode %s: a second return extends the 3 seconds" % mode)
		await _wait(1.4)
		eq(OS.low_processor_usage_mode, mode, "the mode from before the return comes back")
	OS.low_processor_usage_mode = before
	_kill()

## On a slow phone the return can come late in a long frame. The 3 seconds
## of the wake timer then count from the start of that frame, so the timer
## ends a little before 3 seconds of the clock have passed. The mode still
## comes back. A pause and a return inside the 3 seconds also end with the
## mode from before the first return.
func test_the_mode_comes_back_after_a_return_in_a_slow_frame() -> void:
	_new_save("guardian", 96)
	game.save()
	await _continue_game()
	var Calm: Script = load("res://ui/calm.gd")
	var before := OS.low_processor_usage_mode
	OS.low_processor_usage_mode = true
	await _frames(1)
	OS.delay_msec(300)
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not OS.low_processor_usage_mode, "the game draws every frame after the return")
	await _wait(4.0)
	check(OS.low_processor_usage_mode, "the low-processor mode comes back after a return in a slow frame")
	check(not Calm.waking(), "the wake has ended")
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _wait(1.0)
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _wait(0.5)
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not OS.low_processor_usage_mode, "a second return draws every frame")
	await _wait(3.5)
	check(OS.low_processor_usage_mode, "after a pause inside the 3 seconds, the mode comes back")
	OS.low_processor_usage_mode = before
	_kill()

# --- Upgrade cards --------------------------------------------------------------

var UpgradeCard: Script = load("res://ui/upgrade_card.gd")

## The large number on each card is the number that the choice gives. Each
## hero strength on offer is chosen on a copy of the save, and the copy's
## stats must show the card's figure.
func test_each_card_shows_the_number_the_choice_gives() -> void:
	var covered := {}
	for cls in ["guardian", "spellcaster"]:
		for seed_value in range(1, 13):
			_new_save(cls, seed_value)
			game.state["hero"]["xp"] = Progression.LEVEL_XP[-1]
			while Progression.pending_levels(game.state) > 0:
				var level: int = game.state["hero"]["picks"].size() + 2
				var offers := Progression.offers(game.state, level)
				for key in offers:
					if String(key).begins_with("spell:"):
						continue
					var copy: Dictionary = game.state.duplicate(true)
					check(Progression.choose(copy, key), "%s can be chosen at level %d" % [key, level])
					var stat: String = Progression.SHOWN_AS[key]
					var v := int(Progression.stats(copy)[stat])
					var shown := ("+%d" % v) if stat in ["morale", "luck"] and v > 0 else str(v)
					eq(UpgradeCard.figure(game.state, key)["to"], shown, "%s %s at level %d: the card's figure" % [cls, key, level])
					covered[key] = true
				Progression.choose(game.state, offers[0])
	var missing := Progression.SHOWN_AS.keys().filter(func(k): return not covered.has(k))
	eq(missing, [], "hero strengths never offered in the sweep")

## A spell without damage or healing shows what it does in large type, and
## its mana cost on the line under it. A spell that a town building teaches
## names the building, until the adventure is complete.
func test_spell_cards_show_the_effect_and_the_building() -> void:
	_new_save("guardian", 90)
	eq(UpgradeCard.figure(game.state, "spell:haste"), {"from": "", "to": "+3", "unit": "speed"}, "Tailwind")
	eq(UpgradeCard.figure(game.state, "spell:ward"), {"from": "", "to": "40%", "unit": "less damage"}, "Lantern Ward")
	eq(UpgradeCard.short_line(game.state, "spell:haste"), "One of your stacks, for 2 rounds. Costs 3 mana.", "Tailwind's line")
	eq(UpgradeCard.town_line(game.state, "spell:mend"), "The Lamp Study in town teaches it too.", "Mend's building")
	eq(UpgradeCard.town_line(game.state, "spell:haste"), "The Star Library in town teaches it too.", "Tailwind's building")
	eq(UpgradeCard.town_line(game.state, "attack"), "", "a hero strength names no building")
	game.state["ending"] = "beacon"
	eq(UpgradeCard.town_line(game.state, "spell:mend"), "", "no building once the adventure is complete")

## The panel before a fight puts its size word on the whole army and names
## every kind in it, not only the first.
func test_the_guard_panel_names_every_kind() -> void:
	_new_save("guardian", 91)
	game.save()
	await _continue_game()
	for id in ["lantern_mill", "lantern_breakwater"]:
		var o := World.object_by_id(id)
		check(o["army"].size() >= 3, "%s has several kinds" % id)
		main._confirm_guard(o)
		await _frames()
		var ov: Node = main.get_child(-1)
		var line := ""
		for l in ov.find_children("*", "Label", true, false):
			if String(l.text).begins_with("Guarding the lantern:"):
				line = l.text
		for a in o["army"]:
			var name := Creatures.group_name(a["type"], int(a["count"])).to_lower()
			check(line.contains(name), "%s: the line names %s: %s" % [id, name, line])
		ov.free()
	_kill()

## The panel before a camp at a material site names the site and shows,
## before the fight, the material's picture, what comes at once and what
## comes each morning. A camp that guards no site shows no reward.
func test_a_site_camp_panel_shows_what_winning_brings() -> void:
	_new_save("guardian", 92)
	game.save()
	await _continue_game()
	for id in ["sawmill_camp", "quarry_camp", "foundry_camp"]:
		var camp := World.object_by_id(id)
		var site := Materials.guarded_site(camp)
		var key: String = site["resource"]
		main._confirm_guard(camp)
		await _frames()
		var ov: Node = main.get_child(-1)
		var texts: Array = ov.find_children("*", "Label", true, false).map(func(l): return String(l.text))
		var site_name := String(Materials.TABLE[key]["site_name"]).to_lower()
		check(texts.any(func(t): return t.begins_with("Guarding the %s:" % site_name)), "%s: the panel names the %s: %s" % [id, site_name, texts])
		var reward: Node = ov.find_child("SiteReward", true, false)
		check(reward != null, "%s: the reward shows" % id)
		if reward != null:
			var pic: TextureRect = reward.find_child("Picture_" + key, true, false)
			check(pic != null and pic.texture != null, "%s: the %s picture shows" % [id, key])
			var words: Array = reward.find_children("*", "Label", true, false).map(func(l): return String(l.text))
			eq(words, ["+%d %s at once" % [int(site["first"]), Materials.TABLE[key]["many"]], "Then +%d every morning" % int(site["daily"])],
				"%s: the reward's words" % id)
		ov.free()
	main._confirm_guard(World.object_by_id("lantern_mill"))
	await _frames()
	check(main.get_child(-1).find_child("SiteReward", true, false) == null, "a lantern shows no site reward")
	main.get_child(-1).free()
	_kill()

## A find and a claimed site rise from the hero with the material's
## picture and the number. A log page shows its experience. Walking onto a
## site that Saltmere owns says what it sends.
func test_a_find_and_a_claim_rise_with_their_picture() -> void:
	_new_save("guardian", 93)
	game.save()
	await _continue_game()
	var adv: Control = main.adventure
	eq(Main.gain_text({"timber": 1}), "+1 timber", "a timber find")
	eq(Main.gain_text({"bronze": 2}), "+2 bell bronze", "a bronze find")
	eq(Main.gain_text({"xp": 20}), "+20 xp", "a log page")
	main._on_reached("@got:stone_cross", {})
	eq(adv._toast.text, "+1 stone", "the stone find's toast")
	check(adv._toast_icon.visible and adv._toast_icon.texture == ResourceArt.texture("stone"), "the toast shows the stone")
	eq(adv._toast_at, adv.map.hero_px, "the toast rises from the hero")
	var page := World.object_by_id("page_glade")
	main._on_reached(game.interact(page), page)
	eq(adv._toast.text, "+20 XP · 40 to level 2\n" + String(page["clue"]), "the log page's toast")
	check(adv._toast_icon.texture == ResourceArt.texture("log_page"), "the toast shows the log page")
	await _frames()
	main._on_reached("@claim:sawmill", {})
	eq(adv._toast.text, "+2 timber. Sawmill works for Saltmere: +2 each morning.", "the claim's toast")
	check(adv._toast_icon.texture == ResourceArt.texture("timber"), "the claim shows the timber")
	main._on_reached("@site:foundry", {})
	eq(adv._toast.text, "The bell foundry sends 1 bell bronze each morning.", "a visit to an owned site")
	check(adv._toast_icon.texture == ResourceArt.texture("bronze"), "the visit shows the bell bronze")
	adv.toast("")
	_kill()

## The experience line of a find says what is left to the next level, or
## that the find reached one.
func test_the_experience_line_counts_to_the_next_level() -> void:
	eq(Main.xp_line(0, 20), "+20 XP · 40 to level 2", "a page at the start")
	eq(Main.xp_line(140, 160), "+20 XP · Level 3 ready", "a page that reaches level 3")
	eq(Main.xp_line(170, 290), "+120 XP · 10 to level 4", "the chest at level 3")
	eq(Main.xp_line(40, 160), "+120 XP · Level 3 ready", "the chest across two levels")
	eq(Main.xp_line(1400, 1420), "+20 XP · Highest level", "a page at the highest level")

## Each log page has one short clue in the log's voice that points at a camp
## or a find that the player can still use. A page whose place is done shows
## no clue.
func test_each_log_page_gives_one_clue() -> void:
	_new_save("guardian", 94)
	for id in ["page_glade", "page_mill", "page_harbour"]:
		var page := World.object_by_id(id)
		var clue: String = World.clue(page, game.state)
		check(clue.begins_with("Log: ") and clue.length() <= 100 and clue.split(". ").size() <= 2, "%s: %s" % [id, clue])
		check(not World.object_by_id(String(page["clue_at"])).is_empty(), id + " points at a place on the map")
		game.state["done"][page["clue_at"]] = true
		eq(World.clue(page, game.state), "", id + ": no clue once its place is done")
	game.state = {}

## A log page that reaches a level says so at the hero first. The level-up
## opens after a short pause, and the page's clue rises after the choice.
func test_a_page_that_reaches_a_level_says_so_before_the_level_up() -> void:
	_new_save("guardian", 95)
	game.state["hero"]["xp"] = 45
	game.save()
	await _continue_game()
	await _frames()
	var adv: Control = main.adventure
	var page := World.object_by_id("page_glade")
	main._on_reached(game.interact(page), page)
	eq(adv._toast.text, "+20 XP · Level 2 ready", "the line names the level")
	eq(adv._toast_at, adv.map.hero_px, "the line rises from the hero")
	await _frames(3)
	check(_levelup() == null, "the level-up waits while the line shows")
	check(adv.map.taps_ignored_until > Time.get_ticks_msec(), "a tap in the pause gives no order")
	await _wait(Main.LEVEL_PAUSE_MS / 1000.0 + 0.2)
	var ov := _levelup()
	check(ov != null, "the level-up opens after the pause")
	if ov == null:
		_kill()
		return
	_button_in(ov, "Choose").pressed.emit()
	await _frames(3)
	eq(adv._toast.text, String(page["clue"]), "the clue rises after the choice")
	eq(adv._toast_at, adv.map.hero_px, "the clue rises from the hero")
	check(adv._toast_t > Main.CLUE_SECONDS - 0.5, "the clue stays as long as a clue without a level-up: %.1f s" % adv._toast_t)
	_kill()

## A tap in the pause before a log page's level-up can open the town, the
## menu, the hero sheet or the change of day, or leave for the title. The
## level-up then waits until the map is clear, and it never opens over the
## title.
func test_the_level_up_after_a_page_waits_until_the_map_is_clear() -> void:
	var page := World.object_by_id("page_glade")
	for way in ["town", "menu", "sheet", "end day", "title"]:
		_new_save("guardian", 97)
		game.state["hero"]["xp"] = 45
		game.state["hero"]["mp"] = 0
		game.save()
		await _continue_game()
		await _frames()
		main._on_reached(game.interact(page), page)
		var cover: Control = null
		match way:
			"town":
				main.show_town(false)
				cover = main.get_child(-1)
			"menu":
				main._on_back()
				cover = main.get_child(-1)
			"sheet":
				cover = main.adventure.open_sheet(-1)
			"end day":
				main.adventure.day_change_scale = 10.0
				main.adventure._end_day()
				check(main.adventure.day_changing(), "end day: the day changes")
			"title":
				main.show_title()
		await _wait(Main.LEVEL_PAUSE_MS / 1000.0 + 0.3)
		check(_levelup() == null, "%s: the level-up waits after the pause" % way)
		if way == "title":
			check(main.screen.has_meta("title"), "title: the title stays clear")
			_kill()
			continue
		if way == "end day":
			main.adventure._day_change.finish()
		else:
			check(cover != null and cover != main.adventure, "%s: something covers the map" % way)
			cover.queue_free()
		await _wait(0.6)
		check(_levelup() != null, "%s: the level-up opens once the map is clear" % way)
		_kill()

## The chest's experience rises from the hero with what is left to the next
## level.
func test_the_chest_shows_its_experience_at_the_hero() -> void:
	_new_save("guardian", 96)
	game.state["hero"]["xp"] = 170
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["attack", "defense"], "pick": "attack"},
		{"level": 3, "offers": ["attack", "defense"], "pick": "defense"}]
	game.save()
	await _continue_game()
	await _frames()
	main.story("chest")
	await _frames()
	var d := _dialogue()
	check(d != null, "the chest opens")
	if d == null:
		_kill()
		return
	d._choose("chest_xp")
	await _frames(3)
	eq(main.adventure._toast.text, "+120 XP · 10 to level 4", "the chest's line")
	check(_levelup() == null, "no level yet")
	_kill()

## How to play names the three materials and where to read more.
func test_how_to_play_names_the_materials() -> void:
	var all := "\n".join(Main.HELP)
	for word in ["timber", "stone", "bell bronze"]:
		check(all.contains(word), "How to play names %s" % word)
