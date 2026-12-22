extends "res://tests/test_case.gd"
## Story rules without a window: page conditions, the ledger, Hester's homes,
## and the scenes that a win saves for Continue.

const Bot := preload("res://tests/bot.gd")

func _texts(pages: Array) -> String:
	var out := []
	for p in pages:
		out.append(String(p["who"]) + ": " + String(p["text"]))
	return "\n".join(out)

## Wins a battle for `object_id` with an army that cannot lose.
func _win(object_id: String) -> Dictionary:
	game.state["army"] = [{"type": "bell_warden", "count": 80}, {"type": "briar_scout", "count": 60}]
	var b: Battle = game.begin_battle(object_id)
	b.apply({"t": "auto"})
	return game.finish_battle(b)

## Wren and Thea each get their own lines in the first candle or Mote's scene,
## a scene in the middle of the story, and the ending.
func test_each_hero_has_own_lines() -> void:
	game.new_game("guardian", 3)
	var wren := _texts(World.pages("memory_arden", game.state)) + _texts(World.pages("moth", game.state)) \
		+ _texts(World.pages("lantern2_after", game.state)) + _texts(World.pages("ending_common", game.state))
	check(wren.contains("counted every family onto Callum's ferry"), "Wren's first candle names the ferry count")
	check(wren.contains("eight years to count them home"), "Wren waits to count them home")
	check(wren.contains("my tally"), "Wren knows the ledger")
	check(wren.contains("counted home"), "Wren's ending closes the count")
	check(not wren.contains("eleven years"), "Wren never gets Thea's lines")
	game.new_game("spellcaster", 3)
	var thea := _texts(World.pages("memory_arden", game.state)) + _texts(World.pages("moth", game.state)) \
		+ _texts(World.pages("lantern1_after", game.state)) + _texts(World.pages("ending_common", game.state))
	check(thea.contains("I lit those lanterns every dusk for eleven years"), "Thea tells Mote she was the lamplighter")
	check(thea.contains("lifted the flame out"), "Thea sees that someone took the flame")
	check(thea.contains("light the lanterns again"), "Thea's ending")
	check(not thea.contains("my tally"), "Thea never gets Wren's lines")
	check(not thea.contains("counted every family"), "Thea never gets Wren's count")

## A new adventure reaches the map after at most three story pages for either
## hero. The pages give the mystery, who asks for help and the first goal, and
## no hero's backstory or the steward's orders.
func test_intro_has_at_most_three_pages() -> void:
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 30)
		var pages := World.pages("intro", game.state)
		check(pages.size() <= 3, "%s sees %d intro pages, at most 3" % [cls, pages.size()])
		var txt := _texts(pages)
		for part in ["three of Saltmere's harbour lanterns went dark", "cold blue candle", "empty house",
				"hester: ", "Old Callum, the ferryman", "Arden steps, just north of the road"]:
			check(txt.contains(part), "%s intro gives '%s'" % [cls, part])
		for cut in ["hero: ", "eleven years", "counted every family", "rents", "orders"]:
			check(not txt.contains(cut), "%s intro leaves out '%s'" % [cls, cut])
		for p in pages:
			check(not p.has("choices"), "%s intro asks for no choice" % cls)

## Every scene the player can meet before the first lantern is lit shows at
## most four pages, for each hero, with or without a companion, before and
## after Mote joins, with and without the gold for Hester's offer.
func test_scenes_before_the_first_lantern_fit_four_pages() -> void:
	var early := ["intro", "memory_arden", "candle_plain", "moth", "chest", "well", "well_dry", "waypoint",
		"town_far", "bridge_broken", "sign_marsh", "lantern1_before", "lantern1_after",
		"defeat_hint_glade_wisps", "defeat_hint_default"]
	for key in early:
		check(World.has_story(key), "%s exists" % key)
		for cls in ["guardian", "spellcaster"]:
			for comp in ["", "bram", "odile"]:
				for moth in [false, true]:
					for gold in [0, 5000]:
						game.new_game(cls, 31)
						game.state["companion"] = comp
						game.state["gold"] = gold
						if moth:
							game.set_flag("moth")
						var n := World.pages(key, game.state).size()
						check(n <= 4, "%s shows %d pages to %s with '%s' (moth %s, gold %d)" % [key, n, cls, comp, moth, gold])

## Mote's scene keeps every clue that Callum's story and the ending need.
func test_mote_keeps_the_clues() -> void:
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 32)
		var txt := _texts(World.pages("moth", game.state))
		for clue in ["I am Mote", "keep old memories and turn them into light", "carry the lantern flames out to sea",
				"somebody asked", "burned the memory of who asked", "their hand was warm", "old market road",
				"my glow can open it"]:
			check(txt.contains(clue), "%s: Mote's scene keeps '%s'" % [cls, clue])
	var callum := _texts(World.STORY["ferryman"])
	check(callum.contains("asked the moths to carry the lantern flames out"), "Callum answers who asked")
	check(callum.contains("A warm hand. So it was you"), "Mote remembers the warm hand")

## The Bram route with the beacon ending: Bram speaks at the mill, the ledger,
## Callum and the ending, Odile never does, and each family whose memory the
## hero saw gets a homecoming line.
func test_bram_and_beacon_story_path() -> void:
	game.new_game("guardian", 1234)
	var bot = Bot.new(game, "bram", "beacon")
	check(bot.play(), "the Bram route reaches the ending")
	eq(game.state["ending"], "beacon", "ending")
	var all := ""
	for k in ["bridge_mend", "lantern2_before", "lantern2_after", "ferryman"]:
		all += _texts(World.pages(k, game.state))
	var ending := World.ending_pages(game.state)
	all += _texts(ending)
	check(all.contains("bram: Bridge held"), "Bram at the mill and the ending")
	check(all.contains("bram: Somebody kept this dry"), "Bram at the ledger")
	check(all.contains("bram: Next time, ask for help"), "Bram at Callum")
	check(not all.contains("odile:"), "Odile stays in town")
	check(_texts(ending).contains("The beacon blazes"), "beacon pages")
	check(_texts(ending).contains("Maisie Arden"), "the Arden memory gets a homecoming line")
	eq(ending.back()["who"], "mote", "Mote has the last word")

## The Odile route with the flotilla ending, from the other hero.
func test_odile_and_flotilla_story_path() -> void:
	game.new_game("spellcaster", 99)
	var bot = Bot.new(game, "odile", "flotilla")
	check(bot.play(), "the Odile route reaches the ending")
	eq(game.state["ending"], "flotilla", "ending")
	var all := ""
	for k in ["bridge_broken", "sign_marsh", "lantern2_before", "lantern2_after", "ferryman"]:
		all += _texts(World.pages(k, game.state))
	var ending := _texts(World.ending_pages(game.state))
	check(all.contains("odile: Wet boots, as promised"), "Odile at the mill")
	check(all.contains("Step where I step"), "Odile at the marsh")
	check(all.contains("odile: The ink on the last page"), "Odile at the ledger")
	check(all.contains("odile: You crossed the marsh"), "Odile at Callum")
	check(ending.contains("odile: The marsh path will need a lantern"), "Odile at the ending")
	check(ending.contains("scatter over the water"), "flotilla pages")
	check(not (all + ending).contains("bram:"), "Bram stays in town")

## The mill win gives the Tide Compass exactly once and saves the ledger scene
## as pending, so a kill on the result screen cannot lose either.
func test_ledger_gives_the_compass_once() -> void:
	game.new_game("guardian", 4)
	game.state["lanterns"] = 1
	game.state["companion"] = "bram"
	game.state["army"] = [{"type": "bell_warden", "count": 80}, {"type": "briar_scout", "count": 60}]
	var b: Battle = game.begin_battle("lantern_mill")
	b.apply({"t": "auto"})
	eq(game.finish_battle(b)["outcome"], "win", "outcome")
	eq(game.state["pending_story"], "lantern2_after", "ledger scene pending after the win")
	var snap: String = game.snapshot()
	game.restore_snapshot(snap)
	eq(game.state["hero"]["artifacts"].count("compass"), 1, "one compass")
	check(game.finish_battle(b).is_empty(), "no second reward")
	eq(game.state["hero"]["artifacts"].count("compass"), 1, "still one compass")
	check(Progression.stats(game.state)["fortune"] >= 1, "the compass adds luck")

## Each guess at the ledger gets its own answer from Callum, and no guess
## costs or gives anything.
func test_callum_answers_each_guess_without_penalty() -> void:
	for guess in ["callum", "hester", "families"]:
		game.new_game("spellcaster", 6)
		var before: String = game.snapshot()
		game.apply_effect("guess_" + guess)
		eq(game.state["guess"], guess, "guess saved")
		var txt := _texts(World.pages("ferryman", game.state))
		var answers := 0
		for line in ["You've worked it out", "Hester? She'd have", "I wish they were home", "So you found the list"]:
			if txt.contains(line):
				answers += 1
		eq(answers, 1, "one answer for %s" % guess)
		var after: Dictionary = game.state.duplicate(true)
		var old: Dictionary = JSON.parse_string(before)
		eq(int(after["gold"]), int(old["gold"]), "gold after the %s guess" % guess)
		eq(int(after["hero"]["xp"]), int(old["hero"]["xp"]), "xp after the %s guess" % guess)
	game.new_game("guardian", 6)
	game.state.erase("guess")
	check(_texts(World.pages("ferryman", game.state)).contains("So you found the list"), "an old save with no guess")

## Readying a house costs 300 gold once. A second request is free, and the
## story never asks for the payment again.
func test_ready_home_charges_once() -> void:
	game.new_game("guardian", 7)
	game.state["gold"] = 1000
	game.glimmer_candle("candle_pell")
	var offer: Dictionary = World.pages("memory_pell", game.state).back()
	eq(offer["choices"][0]["effect"], "home:candle_pell", "the memory ends with the offer")
	game.apply_effect("home:candle_pell")
	eq(int(game.state["gold"]), 700, "gold after paying")
	check(game.ready_home("candle_pell"), "already ready")
	game.apply_effect("home:candle_pell")
	eq(int(game.state["gold"]), 700, "no second charge")
	eq(game.state.get("homes", {}), {"candle_pell": true}, "homes keyed by candle id")
	check(not World.pages("memory_pell", game.state).back().has("choices"), "no offer once ready")
	check(_texts(World.homecoming_pages(game.state)).contains("a fire in the grate"), "homecoming line for a ready house")

## Without the gold, the offer explains the price and asks for nothing.
func test_ready_home_without_gold() -> void:
	game.new_game("guardian", 7)
	game.state["gold"] = 120
	check(not game.ready_home("candle_morrow"), "not enough gold")
	eq(int(game.state["gold"]), 120, "no charge")
	var page: Dictionary = World.home_page("candle_morrow", game.state)
	check(not page.has("choices"), "no choice without the gold")
	check(String(page["text"]).contains("Come back any time"), "says the offer stays")
	game.state.erase("homes")
	check(not game.ready_home("candle_morrow"), "an old save with no homes field")

## The story text has no deadline that the days could contradict, no cut
## names, and each page fits the phone dialogue box.
func test_story_text_rules() -> void:
	var all := ""
	for key in World.STORY:
		for p in World.STORY[key]:
			all += String(p["text"]) + "\n"
			check(String(p["text"]).length() <= 200, "%s page fits: %s" % [key, p["text"]])
			for ch in p.get("choices", []):
				check(String(ch["text"]).length() <= 100, "%s choice fits: %s" % [key, ch["text"]])
	for id in World.FAMILIES:
		for kind in ["arrive", "seen", "ready"]:
			var line: String = World.FAMILIES[id][kind]
			all += line + "\n"
			check(line.length() <= 200, "%s %s line fits: %s" % [id, kind, line])
	# The pages built from the save, at their longest.
	game.new_game("guardian", 8)
	game.set_flag("ferryman")
	game.state["gold"] = 99999
	game.state["town"]["reserve"] = 99999
	game.state["hero"]["xp"] = 0
	var built := [World.hearths_page(game.state), World.home_page("candle_morrow", game.state)]
	game.state["gold"] = 650
	built.append(World.hearths_page(game.state))
	built.append({"text": "", "choices": World.chest_choices(game.state)})
	game.state["hero"]["xp"] = 500
	game.state["town"]["built"]["inn"] = true
	built.append({"text": "", "choices": World.chest_choices(game.state)})
	game.state["flags"].erase("ferryman")
	game.state["gold"] = 10
	built.append(World.home_page("candle_morrow", game.state))
	for p in built:
		check(String(p["text"]).length() <= 200, "built page fits: %s" % p["text"])
		for ch in p.get("choices", []):
			check(String(ch["text"]).length() <= 100, "built choice fits: %s" % ch["text"])
	for banned in ["fog keeper", "three days ago", "tonight", "In your next fight"]:
		check(not all.contains(banned), "no '%s'" % banned)

## A lantern win saves its scene as pending. A guard win leaves nothing pending.
func test_win_saves_the_victory_scene() -> void:
	game.new_game("guardian", 11)
	game.set_flag("moth")
	_win("lantern_market")
	eq(game.state["pending_story"], "lantern1_after", "market scene pending")
	game.state["pending_story"] = ""
	_win("glade_wisps")
	eq(game.state["pending_story"], "", "nothing pending after a guard")

## A player who follows only the objective sees one memory and lights no
## hearth. Every family still gets its own homecoming line, and no line repeats.
func test_every_family_comes_home_without_optional_visits() -> void:
	game.new_game("guardian", 12)
	game.state["ending"] = "beacon"
	var ending := _texts(World.ending_pages(game.state))
	for id in World.FAMILIES:
		check(ending.contains(World.FAMILIES[id]["arrive"]), "%s arrives" % World.FAMILIES[id]["house"])
	var lines := {}
	for id in World.FAMILIES:
		for kind in ["arrive", "seen", "ready"]:
			check(not lines.has(World.FAMILIES[id][kind]), "%s %s line is its own" % [id, kind])
			lines[World.FAMILIES[id][kind]] = true
	eq(World.homecoming_pages(game.state).size(), 4, "one line for each family")

## A memory the hero saw, or a hearth Hester lit, replaces that family's plain
## arrival. A lit hearth wins over a memory. The other families are unchanged.
func test_what_the_hero_did_changes_each_family_line() -> void:
	game.new_game("spellcaster", 13)
	game.state["gold"] = 1000
	game.glimmer_candle("candle_steps")
	game.glimmer_candle("candle_morrow")
	game.ready_home("candle_morrow")
	var lines := []
	for p in World.homecoming_pages(game.state):
		lines.append(String(p["text"]))
	eq(lines, [World.FAMILIES["candle_steps"]["seen"], World.FAMILIES["candle_pell"]["arrive"],
		World.FAMILIES["candle_morrow"]["ready"], World.FAMILIES["candle_quill"]["arrive"]], "the family lines in order")
	check(lines[0].contains("waves back"), "the hero answers Maisie's wave")

## Before Callum's story, nothing tells the player that the families are coming
## home: not the first candle, its offer, the journal, or the lit hearth.
func test_hearths_keep_the_mystery_until_callum() -> void:
	game.new_game("guardian", 14)
	game.state["gold"] = 1500
	game.glimmer_candle("candle_steps")
	var early := _texts(World.pages("intro", game.state)) + _texts(World.pages("memory_arden", game.state))
	check(early.contains("in case anyone ever comes back"), "the offer is only in case")
	check(World.pages("ferryman", game.state).back()["who"] != "hester", "no list of hearths before the reveal")
	game.apply_effect("home:candle_steps")
	for id in ["candle_pell", "candle_morrow", "candle_quill"]:
		game.glimmer_candle(id)
	var told := early + _texts(World.pages("memory_arden", game.state)) + "\n".join(game.state["journal"])
	for spoiler in ["homecoming", "coming home", "comes home", "come home", "sail home", "return"]:
		check(not told.contains(spoiler), "no '%s' before Callum" % spoiler)
	game.set_flag("ferryman")
	check(World.home_page("candle_pell", game.state)["text"].contains("before the family comes home"), "the offer names the homecoming after Callum")

## With 700 gold, the 500 reserve and four cold hearths, Hester's list offers
## Arden and Pell for 600 gold and says that 100 gold is left. One tap pays
## once, records the answer and leaves the other candles' own offers.
func test_hester_lights_what_the_gold_covers() -> void:
	game.new_game("guardian", 15)
	game.set_flag("ferryman")
	game.state["gold"] = 700
	var page: Dictionary = World.pages("ferryman", game.state).back()
	eq(page["who"], "hester", "Hester's list ends Callum's story")
	check(String(page["text"]).contains("Arden, Pell, Morrow and Quill"), "names every cold hearth")
	check(String(page["text"]).contains("covers two"), "says how many the gold covers")
	eq(page["choices"][0]["effect"], "hearths:candle_steps,candle_pell", "the first two in order")
	check(String(page["choices"][0]["text"]).contains("600 gold, leaves 100 gold, below your 500 reserve"), "price and what is left: " + String(page["choices"][0]["text"]))
	eq(page["choices"][1]["effect"], "hearths_later", "a free answer")
	game.apply_effect(page["choices"][0]["effect"])
	eq(int(game.state["gold"]), 100, "600 gold paid")
	eq(game.state["homes"], {"candle_steps": true, "candle_pell": true}, "Arden and Pell lit")
	check(World.hearths_page(game.state).is_empty(), "no second list")
	game.apply_effect(page["choices"][0]["effect"])
	eq(int(game.state["gold"]), 100, "a repeated answer charges nothing")
	check("\n".join(game.state["journal"]).contains("lit the Arden and Pell hearths"), "one journal line")
	game.state["gold"] = 400
	eq(World.home_page("candle_morrow", game.state)["choices"][0]["effect"], "home:candle_morrow", "the Morrow candle still offers")
	check(not World.home_page("candle_pell", game.state).has("choices"), "the Pell candle shows its lit hearth")

## Declining costs nothing and the list never returns. Hester offers nothing
## when the gold covers no hearth or every hearth is lit.
func test_hester_offers_only_what_spends_gold() -> void:
	game.new_game("guardian", 16)
	game.set_flag("ferryman")
	game.state["gold"] = 1500
	var page := World.hearths_page(game.state)
	check(String(page["choices"][0]["text"]).begins_with("Light all four hearths (1200 gold, leaves 300 gold"), "all four: " + String(page["choices"][0]["text"]))
	game.apply_effect("hearths_later")
	eq(int(game.state["gold"]), 1500, "declining is free")
	eq(game.state["homes"], {}, "nothing lit")
	check(World.hearths_page(game.state).is_empty(), "no list after an answer")
	game.state["flags"].erase(World.HEARTHS_FLAG)
	game.state["gold"] = 299
	check(World.hearths_page(game.state).is_empty(), "no list without gold for one hearth")
	game.state["gold"] = 5000
	game.state["homes"] = {"candle_steps": true, "candle_pell": true, "candle_morrow": true, "candle_quill": true}
	check(World.hearths_page(game.state).is_empty(), "no list when every hearth is lit")
	game.state["homes"] = {"candle_steps": true, "candle_pell": true, "candle_morrow": true}
	page = World.hearths_page(game.state)
	check(String(page["text"]).contains("Quill hearth is still cold"), "one hearth: " + String(page["text"]))
	check(String(page["choices"][0]["text"]).begins_with("Light the Quill hearth (300 gold"), "one hearth choice")
	game.state["homes"] = {"candle_steps": true, "candle_pell": true}
	page = World.hearths_page(game.state)
	check(String(page["choices"][0]["text"]).begins_with("Light both hearths (600 gold"), "two hearths: " + String(page["choices"][0]["text"]))

## The chest says what each choice gives in this save, also when it is found
## late: after the inn stands, or with too little experience for a level.
func test_chest_promise_fits_a_late_find() -> void:
	game.new_game("guardian", 17)
	var c := World.chest_choices(game.state)
	check(String(c[0]["text"]).contains("repairs the Seaside Inn"), "early gold repairs the inn")
	check(String(c[1]["text"]).contains("enough for a level now"), "early journal gives a level")
	check(World.pages("chest", game.state).back().get("choices", []).size() == 2, "the chest page has the choices")
	game.state["hero"]["xp"] = 500
	game.state["town"]["built"]["inn"] = true
	c = World.chest_choices(game.state)
	check(String(c[1]["text"]).contains("needs 100 more"), "late journal: " + String(c[1]["text"]))
	check(String(c[0]["text"]).contains("keep all 1300 gold"), "late gold: " + String(c[0]["text"]))
	var gold := int(game.state["gold"])
	game.apply_effect("chest_gold")
	eq(int(game.state["gold"]), gold + 1300, "the whole purse")
	check(not "\n".join(game.state["journal"]).contains("spent the chest's gold on the Seaside Inn"), "the journal matches")
	game.state["hero"]["xp"] = 1400
	check(String(World.chest_choices(game.state)[1]["text"]).ends_with("+120 experience."), "no level promise at the top level")

## Odile's line before the mill fight is about the marsh crossing, not the
## drakes the hero is about to fight.
func test_odile_promise_is_about_the_crossing() -> void:
	game.new_game("spellcaster", 18)
	game.state["companion"] = "odile"
	var txt := _texts(World.pages("lantern2_before", game.state))
	check(txt.contains("marsh crossing"), "names the crossing")
	check(not txt.contains("No drakes"), "no promise about the mill")

## The Music credits speak to the player. They keep every licence notice from
## the audio notes and leave out the notes meant for developers.
func test_music_credits_keep_the_notices_without_developer_notes() -> void:
	var settings: Control = load("res://ui/settings.gd").new()
	var text: String = settings._credits_text("Music")
	settings.free()
	for dev in ["tools/score/", "in this folder", "Show them in the game", "`"]:
		check(not text.contains(dev), "developer note '%s' on the credits page" % dev)
	var notes := FileAccess.get_file_as_string("res://assets/audio/CREDITS.md")
	for line in notes.split("\n"):
		if line.begins_with("> "):
			check(text.contains(line.substr(2)), "the notice line is kept: " + line)

## Both Settings switches look the same when they are on, also under the
## finger that just turned one on.
func test_settings_switches_share_one_on_style() -> void:
	var holder := Control.new()
	holder.theme = UI.theme()
	holder.size = Vector2(1600, 720)
	game.get_tree().root.add_child(holder)
	var settings: Control = load("res://ui/settings.gd").new()
	holder.add_child(settings)
	var switches := settings.find_children("*", "CheckButton", true, false)
	eq(switches.size(), 2, "switches")
	for s in switches:
		var b := s as CheckButton
		check(b.get_theme_stylebox("hover_pressed") == b.get_theme_stylebox("pressed"), "%s: on looks the same under the finger" % b.text)
	game.get_tree().root.remove_child(holder)
	holder.free()
