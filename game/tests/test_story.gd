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

## The scenes that every player sees, in story order. The candle memories are
## optional, so they are not in the list.
const MAIN_PATH := ["intro", "moth", "lantern1_before", "lantern1_after", "lantern2_before", "lantern2_after",
	"ferryman", "lantern3_before", "lantern3_after", "ending"]

## The text of the main path for a hero and companion, after `guess`, with the
## beacon ending. No candle memory is seen.
func _main_path(cls: String, comp: String, guess := "") -> String:
	game.new_game(cls, 3)
	game.state["companion"] = comp
	game.state["guess"] = guess
	game.state["ending"] = "beacon"
	var out := ""
	for key in MAIN_PATH:
		out += _texts(World.pages(key, game.state)) + "\n"
	return out

## Wren and Thea each get their own lines in scenes that every player sees:
## Mote's scene, a scene in the middle of the story, and the ending.
func test_each_hero_has_own_lines() -> void:
	var wren := _main_path("guardian", "bram")
	check(wren.contains("counted every family onto Callum's ferry"), "Mote's scene gives Wren's ferry count")
	check(wren.contains("Those flames lit the quay on the flood night"), "Wren answers Mote about the flames")
	check(not wren.contains("count them home"), "Wren does not tell of a homecoming before Callum")
	check(wren.contains("my tally"), "Wren knows the ledger")
	check(wren.contains("counted home"), "Wren's ending closes the count")
	check(not wren.contains("eleven years"), "Wren never gets Thea's lines")
	var thea := _main_path("spellcaster", "odile")
	check(thea.contains("I lit those lanterns every dusk for eleven years"), "Thea tells Mote she was the lamplighter")
	check(thea.contains("lifted the flame out"), "Thea sees that someone took the flame")
	check(thea.contains("light the lanterns again"), "Thea's ending")
	check(not thea.contains("my tally"), "Thea never gets Wren's lines")
	check(not thea.contains("counted every family"), "Thea never gets Wren's count")

## A new adventure reaches the map after at most three story pages for either
## hero. The pages give the mystery, the flood behind the empty houses, who
## asks for help and the first goal, and no hero's backstory or the steward's
## orders. The first page adds to the title's line and does not repeat it.
func test_intro_has_at_most_three_pages() -> void:
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 30)
		var pages := World.pages("intro", game.state)
		check(pages.size() <= 3, "%s sees %d intro pages, at most 3" % [cls, pages.size()])
		var txt := _texts(pages)
		for part in ["all three harbour lanterns went dark", "blue candles", "four houses left empty",
				"great flood, eight years ago", "hester: ", "Old Callum, the ferryman",
				"won't leave his boat or say why", "Arden steps, just north of the road"]:
			check(txt.contains(part), "%s intro gives '%s'" % [cls, part])
		for cut in ["hero: ", "eleven years", "counted every family", "rents", "orders", "Each morning", "different"]:
			check(not txt.contains(cut), "%s intro leaves out '%s'" % [cls, cut])
		for p in pages:
			check(not p.has("choices"), "%s intro asks for no choice" % cls)

## The most taps in each scene. A candle that nobody has seen first asks
## Glimmer or Leave it, so its memory counts one tap more. A scene whose
## picture already shows the event has no page that tells it again: the
## mended bridge, the drakes at the mill and the lit breakwater lantern.
const CAPS := {"intro": 3, "lantern2_before": 1, "lantern2_after": 4, "lantern3_before": 2, "lantern3_after": 1,
	"bridge_mend": 1, "ferryman": 6, "ending_common": 4, "ending": 7}
## Scenes that a player can meet before the first lantern is lit. Each fits
## four taps. Every other scene fits six, unless CAPS says fewer.
const EARLY := ["intro", "candle", "memory_arden", "moth", "chest", "well", "well_dry", "waypoint",
	"town_far", "bridge_broken", "sign_marsh", "lantern1_before", "lantern1_after",
	"defeat_hint_glade_wisps", "defeat_hint_default"]

func _taps(key: String, state: Dictionary) -> int:
	var n := World.pages(key, state).size()
	if key.begins_with("memory_"):
		n += World.pages("candle", state).size()
	return n

## Every scene fits its cap for each hero and companion, before and after Mote
## joins and Callum's story, with and without the gold for Hester's offers,
## and after each ledger guess. The first candle counts its Glimmer question.
## Every scene in the story has a cap.
func test_every_scene_fits_its_page_cap() -> void:
	var states := []
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 31)
		for comp in ["", "bram", "odile"]:
			for flags in [[], ["moth"], ["moth", "ferryman"]]:
				for gold in [0, 5000]:
					for guess in ["", "callum", "hester", "families"]:
						var st: Dictionary = game.state.duplicate(true)
						st["companion"] = comp
						st["gold"] = gold
						st["guess"] = guess
						st["ending"] = "flotilla"
						for f in flags:
							st["flags"][f] = true
						states.append(st)
	var keys: Array = World.STORY.keys()
	keys.append("ending")
	for key in keys:
		var cap: int = CAPS.get(key, 4 if key in EARLY else 6)
		var most := 0
		for st in states:
			var n := _taps(key, st)
			most = maxi(most, n)
			if n > cap:
				check(false, "%s takes %d taps for %s with '%s' (flags %s, gold %d, guess '%s'), at most %d" % [
					key, n, st["hero"]["class"], st["companion"], st["flags"].keys(), st["gold"], st["guess"], cap])
		check(most > 0 and most <= cap, "%s takes at most %d taps, cap %d" % [key, most, cap])
	game.new_game("guardian", 31)
	eq(World.pages("candle", game.state).back().get("choices", []).size(), 2, "the candle asks Glimmer or Leave it")

## Every clue that a later scene or choice needs is in a scene that every
## player sees before it, also when the player skips every candle memory.
## Each pair is a clue and the first line that needs it.
func test_every_clue_comes_before_it_is_needed() -> void:
	var common := [
		["all three harbour lanterns went dark", "One flame home"],
		["left empty by the great flood, eight years ago", "the passenger list from the flood ferry"],
		["left empty by the great flood, eight years ago", "Eight years I kept that list"],
		["four houses", "four candles"],
		["blames Old Callum", "Who do you think leaves the candles?"],
		["somebody asked my sisters and me to carry the lantern flames out to sea", "asked the moths to carry"],
		["their hand was warm", "So I held out my hand"],
		["sailing home from the far shore", "the boats come home"],
		["their hand was warm", "Yours is the warm hand"],
		["the candles are mine", "Eight years I kept that list"],
		["storm spirits brought a fog", "Storm spirits wheel over the moths"],
	]
	var wren := [
		["I counted every family onto Callum's ferry", "This is my tally from the flood night"],
		["I counted every family onto Callum's ferry", "You kept my tally"],
		["I counted every family onto Callum's ferry", "every family I counted out"],
	]
	var thea := [
		["I lit those lanterns every dusk for eleven years", "just as I left it"],
		["I lit those lanterns every dusk for eleven years", "light the lanterns again"],
	]
	for cls in ["guardian", "spellcaster"]:
		for comp in ["bram", "odile"]:
			var txt := _main_path(cls, comp)
			var with_comp := [["I told no one", "Callum should have asked for help"]] if comp == "bram" \
				else [["I told no one", "Callum carried that secret alone"]]
			for pair in common + with_comp + (wren if cls == "guardian" else thea):
				var at := txt.find(pair[0])
				var need := txt.find(pair[1])
				check(need >= 0, "%s with %s meets '%s'" % [cls, comp, pair[1]])
				check(at >= 0 and at < need, "%s with %s learns '%s' before '%s'" % [cls, comp, pair[0], pair[1]])

## The ledger guess changes a line from Callum at his boat and at the ending.
## Only the right guess gets his warm welcome.
func test_the_ending_remembers_the_guess() -> void:
	var seen := {}
	for guess in ["", "callum", "hester", "families"]:
		var txt := _main_path("guardian", "bram", guess)
		var at_boat := _texts(World.pages("ferryman", game.state))
		eq(at_boat.contains("still you came as a friend"), guess == "callum", "the welcome after the '%s' guess" % guess)
		var lines := 0
		for p in World.pages("ending_common", game.state):
			if p.has("guess"):
				lines += 1
				check(not seen.has(p["text"]), "the ending line for '%s' is its own" % guess)
				seen[p["text"]] = true
		eq(lines, 1, "one ending line about the '%s' guess" % guess)
		check(txt.contains("Eight years I kept that list"), "Callum's list at the ending after the '%s' guess" % guess)

## Each page of a scene that the story keeps short holds at most two sentences.
func test_short_scenes_have_short_pages() -> void:
	var re := RegEx.create_from_string("[.!?](\\s|$)")
	for key in ["intro", "candle", "moth", "lantern2_after", "ferryman", "lantern3_before", "ending_common"]:
		for p in World.STORY[key]:
			if p["who"] == "narrator" and key == "lantern3_before":
				continue
			var n := re.search_all(String(p["text"]).strip_edges()).size()
			check(n <= 2, "%s page has %d sentences: %s" % [key, n, p["text"]])

## Mote's scene keeps every clue that Callum's story and the ending need. Its
## first page says what Mote is, and it never says that the hero carries a
## flame, because a player who left the candle carries none.
func test_mote_keeps_the_clues() -> void:
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 32)
		var pages := World.pages("moth", game.state)
		var txt := _texts(pages)
		for clue in ["I am Mote, a memory moth", "keep old memories and turn them into light", "same cold blue as the candles",
				"carry the lantern flames out to sea", "somebody asked", "burned the memory of who asked",
				"their hand was warm", "opened the old market road", "south of the town"]:
			check(txt.contains(clue), "%s: Mote's scene keeps '%s'" % [cls, clue])
		check(String(pages[0]["text"]).begins_with("I am Mote, a memory moth"), "%s: Mote says what Mote is first" % cls)
		check(not txt.contains("candle flame"), "%s: Mote does not say the hero carries a flame" % cls)
	var callum := _texts(World.STORY["ferryman"])
	check(callum.contains("asked the moths to carry the lantern flames out"), "Callum answers who asked")
	check(callum.contains("Yours is the warm hand"), "Mote remembers the warm hand")

## The Bram route with the beacon ending: Bram speaks at the mill, the ledger,
## Callum and the ending, Odile never does, and each family whose memory the
## hero saw gets a homecoming line.
func test_bram_and_beacon_story_path() -> void:
	game.new_game("guardian", 1234)
	var bot = Bot.new(game, "bram", "beacon")
	check(bot.play(), "the Bram route reaches the ending")
	eq(game.state["ending"], "beacon", "ending")
	var all := ""
	for k in ["bridge_mend", "lantern2_before", "lantern2_after", "ferryman", "lantern3_before"]:
		all += _texts(World.pages(k, game.state))
	var ending := World.ending_pages(game.state)
	all += _texts(ending)
	check(all.contains("bram: The bridge held"), "Bram at the mill")
	check(all.contains("bram: Next I'll build a proper quay"), "Bram at the ending")
	check(not all.contains("Bridge held"), "Bram says once that the bridge held")
	check(all.contains("bram: Somebody kept this dry"), "Bram at the ledger")
	check(all.contains("bram: Callum should have asked for help"), "Bram about Callum at the breakwater")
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
	for k in ["bridge_broken", "sign_marsh", "lantern2_before", "lantern2_after", "ferryman", "lantern3_before"]:
		all += _texts(World.pages(k, game.state))
	var ending := _texts(World.ending_pages(game.state))
	check(all.contains("odile: Wet boots, as promised"), "Odile at the mill")
	check(all.contains("Step where I step"), "Odile at the marsh")
	check(all.contains("odile: The ink on the last page"), "Odile at the ledger")
	check(all.contains("odile: Callum carried that secret alone"), "Odile about Callum at the breakwater")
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
		for line in ["You worked it out", "Hester would have", "I wish they were home", "So you found the list"]:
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
	check(String(World.families_page(game.state)["text"]).contains("a fire in the grate"), "homecoming line for a ready house")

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
	eq(World.families_page(game.state)["families"].size(), 4, "one line for each family")

## A memory the hero saw, or a hearth Hester lit, replaces that family's plain
## arrival. A lit hearth wins over a memory. The other families are unchanged.
func test_what_the_hero_did_changes_each_family_line() -> void:
	game.new_game("spellcaster", 13)
	game.state["gold"] = 1000
	game.glimmer_candle("candle_steps")
	game.glimmer_candle("candle_morrow")
	game.ready_home("candle_morrow")
	var lines := []
	for r in World.families_page(game.state)["families"]:
		lines.append(String(r["text"]))
	eq(lines, [World.FAMILIES["candle_steps"]["seen"], World.FAMILIES["candle_pell"]["arrive"],
		World.FAMILIES["candle_morrow"]["ready"], World.FAMILIES["candle_quill"]["arrive"]], "the family lines in order")
	check(lines[0].contains("waves back"), "the hero answers Maisie's wave")

## The four families come home on one page of the ending. Each row keeps the
## family's own line and marks the memory and the hearth on their own, for
## every mix of memories seen and hearths lit. The page's text holds the four
## lines, and no family line has a page of its own.
func test_the_families_share_one_page_with_their_marks() -> void:
	game.new_game("guardian", 13)
	game.state["ending"] = "beacon"
	var ids: Array = World.FAMILIES.keys()
	for mix in range(1 << (ids.size() * 2)):
		var st: Dictionary = game.state.duplicate(true)
		st["homes"] = {}
		for i in ids.size():
			if mix & (1 << (i * 2)):
				st["flags"]["memory_" + ids[i]] = true
			if mix & (1 << (i * 2 + 1)):
				st["homes"][ids[i]] = true
		var page: Dictionary = World.families_page(st)
		var rows: Array = page.get("families", [])
		if rows.size() != ids.size():
			check(false, "mix %d: one row for each family (got %d)" % [mix, rows.size()])
			continue
		for i in ids.size():
			var seen := (mix & (1 << (i * 2))) != 0
			var warm := (mix & (1 << (i * 2 + 1))) != 0
			var want: String = World.FAMILIES[ids[i]]["ready" if warm else ("seen" if seen else "arrive")]
			var r: Dictionary = rows[i]
			if r["id"] != ids[i] or r["seen"] != seen or r["warm"] != warm or r["text"] != want:
				check(false, "mix %d: the %s row is %s" % [mix, ids[i], r])
		eq(page["text"], "\n".join(rows.map(func(r): return r["text"])), "mix %d: the page text holds the four lines" % mix)
		var ending := World.ending_pages(st)
		eq(ending.filter(func(p): return p.has("families")).size(), 1, "mix %d: one families page" % mix)
		for r in rows:
			eq(ending.filter(func(p): return String(p["text"]) == r["text"]).size(), 0, "mix %d: no page of its own for %s" % [mix, r["id"]])
	eq(World.ending_pages(game.state).size(), World.pages("ending_beacon", game.state).size() + 1 + World.pages("ending_common", game.state).size(),
		"the ending is its own pages, the families page and the last words")

## Before Callum's story, nothing tells the player that the families are coming
## home: not the first candle, its offer, the journal, or the lit hearth.
func test_hearths_keep_the_mystery_until_callum() -> void:
	game.new_game("guardian", 14)
	game.state["gold"] = 1500
	game.glimmer_candle("candle_steps")
	var early := _texts(World.pages("intro", game.state)) + _texts(World.pages("memory_arden", game.state)) \
		+ _texts(World.pages("moth", game.state)) + _texts(World.pages("lantern2_after", game.state))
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

## A hint counts as shown only when the save says true. A damaged value, such
## as null or "yes", loads and shows the hint again, without a script error.
func test_a_damaged_hint_value_counts_as_not_shown() -> void:
	game.new_game("guardian", 50)
	for bad in [null, "yes", 1, {}]:
		game.state["hints"] = {"town": bad}
		eq(game._check_state(game.state), "", "a save with the hint value %s loads" % [bad])
		check(not game.hint_shown("town"), "the hint value %s counts as not shown" % [bad])
	game.state["hints"] = {"town": true}
	check(game.hint_shown("town"), "true counts as shown")
	game.state["hints"] = {"town": null}
	game.mark_hint("town")
	check(game.hint_shown("town"), "marking a damaged hint records it")

## A save from before hints existed has no hint state. On the first day with
## no lantern lit, every hint is still to come. Later, every hint counts as
## shown, so the player is not taught the map again.
func test_old_saves_without_hints_skip_hints_after_the_first_day() -> void:
	for c in [[1, 0, false], [2, 0, true], [1, 1, true], [5, 2, true]]:
		game.new_game("spellcaster", 51)
		game.state.erase("hints")
		game.state["day"] = c[0]
		game.state["lanterns"] = c[1]
		for k in ["move", "town", "town_opened", "end_day", "guard"]:
			eq(game.hint_shown(k), c[2], "the %s hint on day %d with %d lanterns" % [k, c[0], c[1]])
		game.mark_hint("town")
		eq(game.state.has("hints"), not c[2], "a hint is recorded on day %d with %d lanterns" % [c[0], c[1]])

## The first journal line tells what the intro tells: the candles stand on
## the four houses that the flood left empty, and the newest is on the Arden
## steps. It does not say that a candle moves each morning.
func test_the_first_journal_line_agrees_with_the_intro() -> void:
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 52)
		var first := String(game.state["journal"][0])
		for part in ["lanterns went dark a month ago", "four houses left empty by the great flood", "Arden steps"]:
			check(first.contains(part), "%s: the first journal line gives '%s': %s" % [cls, part, first])
		for cut in ["each morning", "Each morning", "different"]:
			check(not first.contains(cut), "%s: the first journal line leaves out '%s'" % [cls, cut])

## Callum thanks the hero at the ending after every guess. Only Mote heard the
## guess, so no ending line says that Hester knows about it.
func test_callum_thanks_the_hero_after_every_guess() -> void:
	for guess in ["", "callum", "hester", "families"]:
		game.new_game("spellcaster", 53)
		game.state["guess"] = guess
		var line := ""
		for p in World.pages("ending_common", game.state):
			if p.has("guess"):
				line = String(p["text"])
		check(line.contains("Thank you"), "Callum thanks the hero after the '%s' guess: %s" % [guess, line])
		if guess == "hester":
			check(not line.contains("guessed") and not line.contains("laughs"), "Hester never hears the guess: " + line)

## While the ledger asks who leaves the candles, the goal does not name Old
## Callum. After the guess, it names him.
func test_the_goal_keeps_the_ledger_question_open() -> void:
	game.new_game("guardian", 54)
	game.set_flag("moth")
	game.state["lanterns"] = 2
	game.state["companion"] = "bram"
	game.set_flag("bridge_mended")
	game.state["guess"] = ""
	var before: String = game.objective()["text"]
	check(not before.contains("Callum") and not before.contains("ferryman"), "the goal before the guess: " + before)
	check(before.contains("harbour"), "the goal before the guess leads to the harbour: " + before)
	for guess in ["callum", "hester", "families"]:
		game.apply_effect("guess_" + guess)
		check(String(game.objective()["text"]).contains("Old Callum"), "the goal after the '%s' guess names Old Callum" % guess)
	eq(game.objective()["pos"], Vector2i(32, 15), "the goal points at Callum's boat")

## The market scene counts the lanterns once, in Mote's line, for either hero.
## Thea still sees that the wick was trimmed. Hester gives the market's gold a
## day from the town rules.
func test_the_market_scene_counts_once_and_names_the_gold() -> void:
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 55)
		var txt := _texts(World.pages("lantern1_after", game.state))
		eq(txt.count("One flame home"), 1, "%s: Mote counts the flames" % cls)
		check(not txt.contains("Two to go"), "%s: no second count" % cls)
		eq(txt.contains("the wick is trimmed"), cls == "spellcaster", "%s: the wick" % cls)
		check(txt.contains("hester: The market is open again: +%d gold a day" % int(Town.BUILDINGS["market"]["income"])),
			"%s: Hester names the market's gold a day" % cls)

## The mill scene says where the tide road rose, because the view stays on
## the lantern. The ledger and the compass come in the same scene.
func test_the_mill_scene_says_where_the_tide_road_is() -> void:
	game.new_game("guardian", 57)
	game.state["companion"] = "bram"
	var first := String(World.pages("lantern2_after", game.state)[0]["text"])
	check(first.contains("tide road") and first.contains("to the south"), "the tide road and where: " + first)
	check(first.contains("the passenger list from the flood ferry"), "the ledger on the same page: " + first)
	var mill: Vector2i = World.object_by_id("lantern_mill")["pos"]
	for y in World.HEIGHT:
		for x in World.WIDTH:
			if World.tile(Vector2i(x, y)) == "w":
				check(y > mill.y, "the tide road at %d,%d lies south of the mill" % [x, y])

## Odile's line after she joins says where her marsh path starts, and the map
## agrees: every marsh tile lies north of the broken bridge.
func test_odile_points_to_the_marsh_on_the_map() -> void:
	var line := String(World.STORY["odile"][0]["text"])
	check(line.contains("north of the bridge"), "Odile names the bridge: " + line)
	var bridge: Vector2i = World.object_by_id("bridge")["pos"]
	var marsh := 0
	for y in World.HEIGHT:
		for x in World.WIDTH:
			if World.tile(Vector2i(x, y)) == "m":
				marsh += 1
				check(y < bridge.y, "the marsh at %d,%d lies north of the bridge" % [x, y])
	check(marsh > 0, "the map has a marsh")
