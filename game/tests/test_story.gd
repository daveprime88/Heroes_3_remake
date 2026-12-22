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

## Wren and Thea each get their own lines in the intro, a scene in the middle
## of the story, and the ending.
func test_each_hero_has_own_lines() -> void:
	game.new_game("guardian", 3)
	var wren := _texts(World.pages("intro", game.state)) + _texts(World.pages("lantern2_after", game.state)) + _texts(World.pages("ending_common", game.state))
	check(wren.contains("counted every family"), "Wren's intro names the ferry count")
	check(wren.contains("my tally"), "Wren knows the ledger")
	check(wren.contains("counted home"), "Wren's ending closes the count")
	check(not wren.contains("eleven years"), "Wren never gets Thea's lines")
	game.new_game("spellcaster", 3)
	var thea := _texts(World.pages("intro", game.state)) + _texts(World.pages("lantern1_after", game.state)) + _texts(World.pages("ending_common", game.state))
	check(thea.contains("eleven years"), "Thea's intro names the eleven years")
	check(thea.contains("lifted the flame out"), "Thea sees that someone took the flame")
	check(thea.contains("light the lanterns again"), "Thea's ending")
	check(not thea.contains("my tally"), "Thea never gets Wren's lines")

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
		all += World.FAMILIES[id]["ready"] + World.FAMILIES[id]["seen"]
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
