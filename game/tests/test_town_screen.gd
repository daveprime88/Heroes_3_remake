extends "res://tests/test_case.gd"
## The town screen and its forecasts, driven without a window. Buttons are
## pressed through their `pressed` signal, as a tap would. Saves are off.

var TownScreen: Script = load("res://ui/town_screen.gd")
var Forecast: Script = load("res://ui/town_forecast.gd")

var _holder: Control
var BookChecks: Script = load("res://tests/book_checks.gd")

func _fresh(gold: int = 1500) -> void:
	game.new_game("guardian", 5)
	game.state["pending_story"] = ""
	game.state["gold"] = gold

## A town screen inside a holder of the given size, laid out.
func _screen(at_town := false, at_post := false, w := 1600, h := 720) -> Control:
	_holder = Control.new()
	_holder.theme = UI.theme()
	_holder.size = Vector2(w, h)
	game.get_tree().root.add_child(_holder)
	var ts: Control = TownScreen.new()
	ts.at_town = at_town
	ts.at_post = at_post
	_holder.add_child(ts)
	ts._layout()
	return ts

func _close() -> void:
	game.get_tree().root.remove_child(_holder)
	_holder.free()

func _button(root: Node, text_start: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with(text_start):
			return b
	return null

## The visible button whose text is exactly `text`.
func _exact(root: Node, text: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text == text:
			return b
	return null

## Turns on Hester's daily building and hiring, as the player would.
func _opt_in() -> void:
	game.state["town"]["auto_build"] = true
	game.state["town"]["auto_recruit"] = true

func _all_text(root: Node) -> String:
	var parts := []
	for n in root.find_children("*", "Label", true, false):
		if (n as Label).is_visible_in_tree():
			parts.append((n as Label).text)
	return "\n".join(parts)

## The steward forecast must say exactly what ending the day will do, or the
## player plans around a promise the game breaks. This runs Game.end_day()
## after the forecast, with a salt mine, and compares gold, buildings and troops.
## The player has turned on Auto-build and Auto-hire.
func test_forecast_matches_the_real_next_day() -> void:
	_fresh(2600)
	_opt_in()
	game.state["mines"] = 1
	var fc: Dictionary = Forecast.days(game.state, 1)[0]
	var garrison_before: Dictionary = game.state["town"]["garrison"].duplicate()
	game.end_day()
	eq(int(game.state["gold"]), int(fc["gold"]), "gold after the day")
	for k in fc["built"]:
		check(game.state["town"]["built"].has(k), "the forecast building %s was built" % k)
	for t in fc["hired"]:
		eq(int(game.state["town"]["garrison"].get(t, 0)) - int(garrison_before.get(t, 0)), int(fc["hired"][t]), "hired " + t)
	check(not fc["built"].is_empty(), "with 2600 gold Hester builds tomorrow")

## Opening the town must never change the save: the forecast works on a copy.
func test_forecast_leaves_the_save_untouched() -> void:
	_fresh(5000)
	var before: String = game.snapshot()
	Forecast.outlook(game.state)
	Forecast.hire_preview(game.state, false)
	Forecast.retrain_changes(game.state, 0)
	eq(game.snapshot(), before, "save after the previews")

## The reserve warning quotes exact gold. Test one below, at and one above
## reserve plus cost, as HANDOFF.md asks, and gold already under the reserve.
func test_reserve_used_reports_exact_amounts() -> void:
	_fresh()
	game.state["town"]["reserve"] = 500
	for case in [[1499, 1], [1500, 0], [1501, 0], [400, 300], [1000, 500]]:
		game.state["gold"] = case[0]
		var cost := 300 if case[0] == 400 else 1000
		eq(Forecast.reserve_used(game.state, cost), case[1], "reserve used with %d gold" % case[0])

## A manual purchase that dips into the reserve asks once, with the exact
## amounts, and a yes builds exactly once. The player keeps control of the
## safety margin without a second prompt.
func test_build_into_the_reserve_asks_once_then_builds_once() -> void:
	_fresh(1200)
	var ts := _screen()
	ts.show_page("buildings")
	ts.request_build("inn")
	check(ts._dialog != null, "a question appears")
	eq(int(game.state["gold"]), 1200, "nothing spent before the answer")
	var body := _all_text(ts._dialog)
	check(body.contains("uses 300 gold of the reserve") and body.contains("leaves 200 gold"), "exact amounts: " + body)
	_button(ts._dialog, "Build anyway").pressed.emit()
	check(game.state["town"]["built"].has("inn"), "the inn is built")
	eq(int(game.state["gold"]), 200, "gold after building")
	check(ts._dialog == null, "the question closed")
	ts.request_build("inn")
	eq(int(game.state["gold"]), 200, "a second request spends nothing")
	_close()

## Saying no keeps every coin. A tap on the wrong button must not cost gold.
func test_declining_the_reserve_question_spends_nothing() -> void:
	_fresh(1200)
	var ts := _screen()
	ts.request_build("inn")
	_button(ts._dialog, "Keep my reserve").pressed.emit()
	check(not game.state["town"]["built"].has("inn"), "nothing built")
	eq(int(game.state["gold"]), 1200, "gold kept")
	_close()

## With gold to spare above the reserve, Build asks no question. Its first
## tap arms it, and the second tap builds.
func test_build_above_the_reserve_needs_no_question() -> void:
	_fresh(3000)
	var ts := _screen()
	ts.show_page("buildings")
	await _two_taps(_button(ts, "Build · 1000"))
	check(ts._dialog == null, "no question")
	check(game.state["town"]["built"].has("inn") or game.state["town"]["built"].has("study"), "a 1000-gold building was built")
	eq(int(game.state["gold"]), 2000, "gold after building")
	_close()

## Every steward setting stays one tap away on the first panel: the plan,
## Auto-build, Auto-hire and the reserve. Each tap saves and redraws the
## panel. The plan and the reserve never turn on Auto-build or Auto-hire.
## The cards and switches carry their names for a screen reader.
func test_steward_settings_change_with_one_tap() -> void:
	_fresh()
	var ts := _screen()
	var town: Dictionary = game.state["town"]
	var changes := [0]
	game.changed.connect(func(): changes[0] += 1)
	_named(ts, "Defence").pressed.emit()
	eq(town["plan"], "defence", "plan")
	_named(ts, "More reserve").pressed.emit()
	eq(int(town["reserve"]), 1000, "reserve")
	eq([town["auto_build"], town["auto_recruit"]], [false, false], "plan and reserve leave automation off")
	_named(ts, "Auto-build: Off").pressed.emit()
	eq(town["auto_build"], true, "Auto-build on")
	check(_named(ts, "Auto-build: On") != null, "the panel shows Auto-build: On")
	_named(ts, "Auto-hire: Off").pressed.emit()
	eq(town["auto_recruit"], true, "Auto-hire on")
	_named(ts, "Auto-build: On").pressed.emit()
	eq(town["auto_build"], false, "Auto-build off again")
	eq(changes[0], 5, "every tap announces a change")
	_close()

## Hester tells the player when she will spend nothing tomorrow and on which
## day the next building becomes affordable, and when tomorrow's gold covers it.
func test_steward_says_whether_tomorrow_covers_the_plan() -> void:
	_fresh(0)
	_opt_in()
	game.state["town"]["pool"] = {}
	var ts := _screen()
	var line: String = ts.steward_line(Forecast.outlook(game.state))
	check(line.contains("Tomorrow I spend nothing"), line)
	check(line.contains("Town Hall needs 1500 more gold") and line.contains("on day 5"), line)
	game.state["gold"] = 1600
	line = ts.steward_line(Forecast.outlook(game.state))
	check(line.contains("Tomorrow's gold covers the Town Hall"), line)
	_close()

## "Hire" spends only gold above the reserve, exactly as Hester would.
func test_hire_within_the_reserve_matches_hester() -> void:
	_fresh(800)
	var sim: Dictionary = game.state.duplicate(true)
	var expect := Town.recruit_all(sim, true)
	var ts := _screen()
	ts.request_hire(true)
	eq(game.state["town"]["garrison"], expect, "garrison")
	eq(int(game.state["gold"]), int(sim["gold"]), "gold")
	check(ts._dialog == null, "no question")
	_close()

## Hiring past the reserve asks first and states how much of the reserve goes.
func test_hire_all_past_the_reserve_asks_with_amounts() -> void:
	_fresh(700)
	var ts := _screen()
	ts.request_hire(false)
	check(ts._dialog != null, "a question appears")
	var body := _all_text(ts._dialog)
	check(body.contains("costs 480 gold") and body.contains("uses 280 gold of the reserve"), body)
	eq(int(game.state["gold"]), 700, "nothing spent yet")
	_button(ts._dialog, "Hire anyway").pressed.emit()
	eq(int(game.state["gold"]), 220, "gold after hiring")
	_close()

## Troops leave the garrison only at Saltmere or a signal post, and the
## "keep in town" share stays behind to defend the town. The Send button says
## why it is off away from them, and names what it sends at a post. The army
## shows its counts now and carries a green "+6" only after the send.
func test_calling_troops_needs_the_town_or_a_post_and_keeps_the_share() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 8}
	game.state["town"]["keep"] = "quarter"
	var hero: String = game.state["hero"]["name"]
	var ts := _screen()
	ts.show_page("troops")
	check(_send(ts).disabled, "disabled away from town")
	eq(_send(ts).text, "%s is away" % hero, "away: the button says why")
	ts.call_troops()
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 8, "nobody left from afar")
	_close()
	ts = _screen(false, true)
	eq(ts.page, "troops", "a signal post opens on the troops")
	eq(_send(ts).text, "Send 6 to %s" % hero, "the button names what it sends")
	eq(_army_marks(ts)[0], ["quay_guard", 14, ""], "before the send, the guards show their count now and no +N")
	_send(ts).pressed.emit()
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 2, "a quarter stays")
	eq(int(game.state["army"][0]["count"]), 14 + 6, "six join the guards")
	eq(_army_marks(ts)[0], ["quay_guard", 20, "+6"], "after the send, the guards carry +6")
	eq(_strip_counts(ts), ["quay_guard:2"], "the strip shows who stayed")
	_close()

## The Troops tab counts the troops that can leave as "to send". "Ready"
## means ready to hire, as on the ribbons of the recruit pictures, so the tab
## never says it. Away from the town and a post, the tab shows no count.
func test_the_troops_tab_counts_troops_to_send() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 8}
	game.state["town"]["keep"] = "quarter"
	game.state["town"]["pool"] = {"quay_guard": 5}
	var tab := func(ts: Control) -> String:
		return String(ts._nav.get_child(2).text)
	var ts := _screen(true)
	eq(tab.call(ts), "Troops · 6 to send", "at the town")
	ts.show_page("troops")
	eq(_troop_card_of(ts, "quay_guard").find_child("Troop_quay_guard", true, false).ribbon, "5 ready", "the ribbon counts recruits ready to hire")
	_close()
	eq(tab.call(_screen(false, true)), "Troops · 6 to send", "at a signal post")
	_close()
	eq(tab.call(_screen()), "Troops", "away from the town")
	_close()

## The tab counts only the troops that a send really moves. With seven groups
## in the army, a new kind stays in Saltmere, so the tab leaves it out.
func test_the_troops_tab_leaves_out_a_kind_the_full_army_cannot_take() -> void:
	_fresh()
	game.state["army"] = [{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5},
		{"type": "hillrunner", "count": 3}, {"type": "moth_swarm", "count": 6}, {"type": "quay_guard", "count": 4},
		{"type": "briar_scout", "count": 2}, {"type": "hillrunner", "count": 1}]
	game.state["town"]["garrison"] = {"quay_guard": 6, "bell_warden": 2}
	var ts := _screen(true)
	eq(String(ts._nav.get_child(2).text), "Troops · 6 to send", "the two Bell Wardens cannot join")
	_close()
	game.state["town"]["garrison"] = {"bell_warden": 2}
	ts = _screen(true)
	eq(String(ts._nav.get_child(2).text), "Troops", "nobody can join")
	_close()

## With Keep in town at a quarter or a half, the strip still shows the troops
## in Saltmere at their counts now, with no house and no "+N" on a picture.
## The Send button names how many a send moves, from the rules, so the player
## never subtracts.
func test_the_send_button_names_who_leaves() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 8, "briar_scout": 3}
	game.state["town"]["keep"] = "half"
	var hero: String = game.state["hero"]["name"]
	var ts := _screen(true)
	ts.show_page("troops")
	var sim: Dictionary = game.state.duplicate(true)
	var moved := Town.call_reinforcements(sim)
	eq(_send(ts).text, "Send %d to %s" % [int(moved["quay_guard"]) + int(moved["briar_scout"]), hero], "half: the rules")
	eq(_send(ts).text, "Send 5 to %s" % hero, "half: four guards and one scout leave")
	eq(_strip_counts(ts), ["quay_guard:8", "briar_scout:3"], "half: the strip shows the counts now")
	for tile in ts._strip.tiles():
		eq([tile.badge, tile.keep], ["", 0], "half: %s carries no preview" % tile.type_key)
	_exact(ts._strip, "None").pressed.emit()
	eq(_send(ts).text, "Send 11 to %s" % hero, "none: everyone leaves")
	_close()

## Just after a hire, a picture in Saltmere can carry both the green "+3" of
## the hire and the house of Keep in town. On the send card's small pictures
## the house sits in the count band, so it never covers the green note or the
## troop, and the count still fits beside it.
func test_the_house_and_the_hire_note_never_overlap() -> void:
	var Tile: Script = load("res://ui/unit_tile.gd")
	for c in [[1, 1, "+1"], [8, 2, "+3"], [12, 6, "+12"], [24, 12, "+24"], [40, 20, "+8"]]:
		var tile: Control = Tile.new("quay_guard", c[0], 56)
		tile.badge = c[2]
		tile.keep = c[1]
		tile.size = Vector2(56, 56)
		var font := tile.get_theme_default_font()
		var house: Rect2 = tile.keep_rect()
		var note: Rect2 = tile.badge_rect()
		check(not house.intersects(note), "%s: the house %s and the note %s do not overlap" % [str(c), str(house), str(note)])
		check(house.position.y >= 56 - 1 - Tile.BAND - 0.5, "%s: the house sits in the count band: %s" % [str(c), str(house)])
		var count: Rect2 = tile.count_rect()
		check(not house.intersects(count), "%s: the count %s is beside the house %s" % [str(c), str(count), str(house)])
		var w := font.get_string_size(str(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, tile.band_fit()[1]).x
		check(w <= count.size.x, "%s: the count fits beside the house" % str(c))
		tile.free()

## The Troops tab opens on the recruits. At both phones and the desktop, with
## the list at its top, every card of the first row shows whole, and each
## kind that can be hired shows its whole Hire button. This holds with four
## kinds in Saltmere, an army of seven groups, just after a hire, when the
## gold buys nobody, and with the hero away. The garrison strip holds the
## send controls, so no card stands above the recruits.
func test_the_recruits_show_whole_with_their_hire_buttons() -> void:
	var four := {"quay_guard": 12, "briar_scout": 8, "hillrunner": 4, "bell_warden": 2}
	var seven := [{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5}, {"type": "hillrunner", "count": 3},
		{"type": "moth_swarm", "count": 6}, {"type": "quay_guard", "count": 4}, {"type": "briar_scout", "count": 2},
		{"type": "hillrunner", "count": 1}]
	# The case: its name, the gold, the garrison, the army, at the town.
	var cases := [["four kinds", 4200, four, [], true], ["full army", 4200, four, seven, true],
		["just hired", 4200, {}, [], true], ["short of gold", 40, four, [], true], ["away", 4200, four, [], false],
		["short of bronze", 4200, four, [], true]]
	for w in [1280, 1560, 1600]:
		for c in cases:
			_fresh(c[1])
			if c[0] == "short of bronze":
				game.state["stock"] = {"timber": 4, "stone": 4, "bronze": 0}
			for k in Town.BUILDINGS:
				Town.restore(game.state["town"], k)
			game.state["town"]["pool"] = {"quay_guard": 6, "briar_scout": 4, "hillrunner": 2, "bell_warden": 1}
			game.state["town"]["garrison"] = c[2].duplicate()
			if not c[3].is_empty():
				game.state["army"] = c[3].duplicate(true)
			var ts := _screen(c[4], false, w, 720)
			ts.show_page("troops")
			if c[0] == "just hired":
				ts._hire_some("briar_scout", 2, true)
			for i in range(6):
				await game.get_tree().process_frame
			var at := "%d %s" % [w, c[0]]
			eq(ts._scroll.scroll_vertical, 0, "%s: the list is at its top" % at)
			check(_all_text(_first_in_list(ts)).begins_with("Recruits"), "%s: the recruits come first" % at)
			var view: Rect2 = ts._scroll.get_global_rect()
			var grid: GridContainer = ts._scroll.find_child("Recruits", true, false)
			eq(grid.columns, 4, "%s: the four kinds share one row" % at)
			var hires := 0
			for card in grid.get_children():
				var t: String = card.get_meta("troop")
				check(view.encloses(card.get_global_rect()), "%s: the %s card shows whole: %s in %s" % [at, t, str(card.get_global_rect()), str(view)])
				var b := _hire_button(ts, t)
				if b != null:
					hires += 1
					check(view.encloses(b.get_global_rect()), "%s: the %s Hire button shows whole" % [at, t])
					check(b.size.y >= UI.TOUCH, "%s: the %s Hire button is %d tall" % [at, t, int(b.size.y)])
				var pic: Control = card.find_child("Troop_" + t, true, false)
				check(pic.size.y >= 60.0, "%s: the %s picture is %d tall" % [at, t, int(pic.size.y)])
			eq(hires, 4, "%s: each kind has its Hire button" % at)
			if c[0] == "short of bronze":
				for t in ["hillrunner", "bell_warden"]:
					var lack: Control = _troop_card_of(ts, t).find_child("Missing_bronze", true, false)
					check(lack != null, "%s: the %s card names the bronze it lacks" % [at, t])
					if lack != null:
						var l: Label = lack.find_children("*", "Label", true, false)[0]
						check(l.get_theme_font_size("font_size") >= 18, "%s: the %s lack is in %d-unit type" % [at, t, l.get_theme_font_size("font_size")])
						eq(l.get_line_count(), 1, "%s: the %s lack is one line: %s" % [at, t, l.text])
			if c[0] == "just hired":
				check(_troop_card_of(ts, "briar_scout").find_child("Hired", true, false) != null, "%s: the hired line is on the card" % at)
			_close()

## An army can hold two groups of one kind. Before a send, no group carries a
## green note and no new group shows. Just after the send, each group shows
## its count now and the green "+N" it gained, so the army card and the rules
## agree on the screen.
func test_the_army_card_marks_the_groups_that_gained() -> void:
	_fresh()
	game.state["army"] = [{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5},
		{"type": "quay_guard", "count": 4}]
	game.state["town"]["garrison"] = {"quay_guard": 6, "hillrunner": 2}
	var sim: Dictionary = game.state.duplicate(true)
	Town.call_reinforcements(sim)
	var want := []
	for i in range(sim["army"].size()):
		var before := int(game.state["army"][i]["count"]) if i < game.state["army"].size() else 0
		var gain := int(sim["army"][i]["count"]) - before
		want.append([sim["army"][i]["type"], int(sim["army"][i]["count"]), "+%d" % gain if gain > 0 else ""])
	var ts := _screen(true)
	ts.show_page("troops")
	eq(_army_marks(ts), [["quay_guard", 10, ""], ["briar_scout", 5, ""], ["quay_guard", 4, ""]], "before the send: the army as it is")
	_send(ts).pressed.emit()
	eq(_army_marks(ts), want, "after the send: each group with what it gained")
	check(["hillrunner", 2, "+2"] in _army_marks(ts), "a new group is a new picture with its number")
	_close()

## The hero page says what a swap would change before the player commits:
## Swap on a choice card opens both choices of that level, and the look says
## what the swap changes. The swap is free and immediate.
func test_hero_swap_shows_its_effect_and_retrains_free() -> void:
	_fresh()
	game.state["hero"]["xp"] = 60
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"}]
	var ts := _screen()
	ts.show_page("hero")
	_exact(ts, "Spellbook").pressed.emit()
	var guide := _all_text(ts._dialog)
	check(guide.contains("Ember Bolt") and guide.contains("Learn at the Lamp Study"), "the book explains where to learn spells")
	ts.handle_back()
	var gold := int(game.state["gold"])
	_exact(ts, "Swap").pressed.emit()
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "PickLook", "Swap opens both choices")
	check(_all_text(ts._dialog).contains("Swapping: -1 Attack, +1 Morale"), "swap preview: " + _all_text(ts._dialog))
	await _wait_ms(700)
	_exact(ts._dialog, "Swap to this").pressed.emit()
	eq(game.state["hero"]["picks"][0]["pick"], "leadership", "pick swapped")
	eq(int(game.state["gold"]), gold, "free")
	check(ts._dialog == null, "the look closes after the swap")
	_close()

## When the Lamp Study teaches a spell that Wren took at a level, the hero
## page points out the free gain. The chosen card names the building, and the
## look explains the swap. The swap keeps the spell and costs no gold.
func test_hero_page_offers_a_swap_that_loses_nothing_when_a_building_teaches_a_chosen_spell() -> void:
	_fresh()
	game.state["hero"]["xp"] = 60
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["defense", "spell:mend"], "pick": "spell:mend"}]
	Town.restore(game.state["town"], "study")
	var HeroCards: Script = load("res://ui/town_hero_cards.gd")
	var ts := _screen()
	ts.show_page("hero")
	var text := _all_text(ts)
	check(text.contains(HeroCards.FREE_HINT), "the page points out the upgrade")
	var hint: String = HeroCards.FREE_HINT
	check(hint.ends_with(".") and hint.count(".") == 1 and not hint.contains(":"), "the hint is one plain sentence: " + hint)
	check(hint.split(" ").size() <= 11, "the hint is short: " + hint)
	check(hint.contains("the Free gain card"), "the hint names the card by its tag: " + hint)
	eq(hint, "Swap the Free gain card to get more and lose nothing.", "the hint does not say gain twice")
	check(text.contains("Also from the Lamp Study."), "the chosen card names the building")
	var card: Control = ts._scroll.find_child("Pick_0", true, false)
	eq(card.find_child("PickPicture", true, false).tag, "Free gain", "the picture carries the Free gain tag")
	_exact(card, "Swap").pressed.emit()
	var look := _all_text(ts._dialog)
	check(look.contains("You also know Mend from the Lamp Study, so you keep it. Swapping gains +1 Defence and loses nothing."), "the look explains the swap: " + look)
	check(look.contains("Army") and look.contains("Magic"), "each card names its kind")
	var gold := int(game.state["gold"])
	await _wait_ms(700)
	_exact(ts._dialog, "Swap to this").pressed.emit()
	eq(game.state["hero"]["picks"][0]["pick"], "defense", "pick swapped")
	check("mend" in game.stats()["spells"], "Mend is still in the spellbook")
	eq(int(game.state["gold"]), gold, "free")
	check(not _all_text(ts).contains(HeroCards.FREE_HINT), "the hint goes once the swap is made")
	_close()

## A swap to a spell the hero already knows from a building gains nothing, so
## the card shows no Swap button, and its look explains why and offers no swap.
func test_hero_page_hides_a_swap_that_gains_nothing() -> void:
	_fresh()
	game.state["hero"]["xp"] = 60
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["attack", "spell:mend"], "pick": "attack"}]
	Town.restore(game.state["town"], "study")
	var ts := _screen()
	ts.show_page("hero")
	check(_exact(ts, "Swap") == null, "no swap button on the card")
	check(ts._scroll.find_child("NoGain", true, false) != null, "the card says a swap gains nothing")
	ts.open_pick(0)
	check(_all_text(ts._dialog).contains("You already know Mend from the Lamp Study. This swap would gain nothing."), "the look says why")
	check(_button(ts._dialog, "Swap to this") == null, "no swap button in the look")
	_close()

## The painting stays the main view on both phones and the desktop: the steward
## panel covers about a third of the screen at most and leaves the sky clear,
## and the larger pages stay under half the width.
func test_the_painting_stays_in_view_at_phone_and_desktop_sizes() -> void:
	_fresh()
	for w in [1600, 1560, 1280]:
		var ts := _screen(false, false, w, 720)
		# Wrapped labels settle their height over the next frames.
		for i in range(4):
			await game.get_tree().process_frame
		var p: Rect2 = ts._panel.get_rect()
		check(p.get_area() < 0.36 * w * 720, "%d: steward panel area %d" % [w, int(p.get_area())])
		check(p.position.y >= 0.35 * 720, "%d: the sky stays clear above the panel, panel top %d" % [w, int(p.position.y)])
		var art: Rect2 = ts.vista.paint_rect()
		check(art.encloses(Rect2(0, 0, w, 720).grow(-1)), "%d: the painting covers the screen" % w)
		check(absf(art.size.x / art.size.y - 2.0) < 0.01, "%d: the painting keeps its shape" % w)
		# Buildings, Troops and Hero cover the painting from margin to margin.
		for pg in ["buildings", "troops", "hero"]:
			ts.show_page(pg)
			await game.get_tree().process_frame
			check(absf(ts._panel.size.x - (w - 32)) < 1.0, "%d %s: the page spans the screen: %d" % [w, pg, int(ts._panel.size.x)])
		_close()

## Restoration shows in the painting: each building, family home and lantern
## adds light. A save without the story's homes key still opens.
func test_restored_places_light_up() -> void:
	_fresh()
	var ts := _screen()
	var start: int = ts.vista.light_count()
	eq(start, 4, "only the barracks windows on day one")
	check(not _all_text(ts).contains("Family homes ready"), "the town keeps Callum's secret")
	game.set_flag("ferryman")
	game.state["lanterns"] = 3
	for k in Town.BUILDINGS:
		game.state["town"]["built"][k] = true
	game.state["homes"] = {"candle_steps": true, "candle_pell": {"day": 3}, "candle_morrow": false}
	ts._refresh()
	eq(ts.vista.homes.size(), 2, "two homes ready")
	check(ts.vista.light_count() > start + 30, "a restored town glows: %d lights" % ts.vista.light_count())
	check(_all_text(ts).contains("2 of 4 homes ready"), "the steward counts the homes")
	_close()

## With reduced motion on, the painting stops animating, which also saves battery.
func test_reduced_motion_stops_the_animation() -> void:
	_fresh()
	var sound: Node = game.get_node("/root/Sound")
	sound.reduced_motion = true
	var ts := _screen()
	ts.vista._process(0.1)
	check(not ts.vista.is_processing(), "still with reduced motion")
	_close()
	sound.reduced_motion = false
	ts = _screen()
	check(ts.vista.is_processing(), "gentle motion otherwise")
	_close()

## Tapping a building in the painting opens the Buildings page with its card
## framed. The page covers the painting, so the painting draws no ring.
func test_tapping_a_building_in_the_painting_opens_its_card() -> void:
	_fresh()
	var ts := _screen()
	var r: Rect2 = ts.vista.screen_rect(ts.vista.PLACES["inn"]["rect"])
	eq(ts.vista.place_at(r.get_center()), "inn", "the inn is under its centre")
	ts.vista.place_tapped.emit("inn")
	eq(ts.page, "buildings", "the buildings page opens")
	eq(ts._focus, "inn", "the inn's card is framed")
	eq(ts.vista.focus_key, "", "no ring in the covered painting")
	_close()

## Android Back closes a question, then a page, and only then leaves town.
## The Back to the map button always leaves.
func test_back_closes_the_question_then_the_page_then_leaves() -> void:
	_fresh(1200)
	var ts := _screen()
	ts.show_page("buildings")
	ts.request_build("inn")
	check(ts.handle_back(), "back closes the question")
	check(ts._dialog == null, "question closed")
	check(ts.handle_back(), "back closes the page")
	eq(ts.page, "steward", "steward page")
	check(not ts.handle_back(), "back now leaves the town")
	var left := [false]
	ts.closed.connect(func(): left[0] = true)
	_button(ts, "Back to the map").pressed.emit()
	check(left[0], "closed was emitted")
	_close()

## Every control is easy to hit and every label easy to read on a phone.
func test_buttons_are_touch_sized_and_text_is_readable() -> void:
	_fresh(5000)
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"}]
	var ts := _screen(true)
	for pg in ["steward", "buildings", "troops", "hero"]:
		ts.show_page(pg)
		for n in ts.find_children("*", "Button", true, false):
			var b := n as Button
			if b.is_visible_in_tree():
				check(b.get_combined_minimum_size().y >= 48, "%s: button %s is %d tall" % [pg, b.text, int(b.get_combined_minimum_size().y)])
		for n in ts.find_children("*", "Label", true, false):
			var l := n as Label
			if l.is_visible_in_tree():
				check(l.get_theme_font_size("font_size") >= 16, "%s: label '%s' size %d" % [pg, l.text, l.get_theme_font_size("font_size")])
	_close()

## A new town spends nothing overnight. All three switches start off. The
## page shows the gold in town tomorrow, and the help panel says that the
## player buys everything and gives the next morning's income.
func test_a_new_town_is_manual_and_says_so() -> void:
	_fresh()
	var ts := _screen()
	check(_named(ts, "Auto-build: Off") != null, "Auto-build: Off is shown")
	check(_named(ts, "Auto-hire: Off") != null, "Auto-hire: Off is shown")
	var text := _all_text(ts)
	check(_named(ts, "Auto-send: Off") != null, "Auto-send is visible without scrolling")
	for b in ts._panel.find_children("Job_*", "Button", true, false):
		check(not b.find_child("Pill", true, false).on, "%s starts off" % b.name)
	check(text.contains("2000 gold tomorrow"), text)
	ts.open_steward_help()
	var help := _all_text(ts._dialog)
	check(help.contains("Manual spending"), help)
	check(help.contains("+500 income · 2000 gold in town"), help)
	check(help.contains("Turn on Auto-build or Auto-hire"), "Hester explains how to opt in")
	ts.handle_back()
	check(ts._pin.text.begins_with("Plan suggests: "), "pin: " + ts._pin.text)
	_close()
	var garrison: Dictionary = game.state["town"]["garrison"].duplicate()
	game.end_day()
	eq(game.state["town"]["garrison"], garrison, "nobody hired overnight")
	eq(game.state["town"]["built"].keys(), ["barracks"], "nothing built overnight")

## With Auto-hire on, the steward panel shows the next purchase and its day,
## so the player sees what Hester spends before it happens: the recruits as
## pictures with counts, and the next building as a card tagged with its day.
func test_auto_hire_shows_the_next_expected_purchase() -> void:
	_fresh()
	var ts := _screen()
	_named(ts, "Auto-hire: Off").pressed.emit()
	var hire: Control = ts._panel.find_child("NextHire", true, false)
	check(hire != null, "a card for the next hire")
	var tiles := _tiles(hire)
	check(tiles.size() == 1 and tiles[0].type_key == "quay_guard" and tiles[0].count == 8, "8 Quay Guards as a picture")
	var text := _all_text(hire)
	check(text.contains("Tomorrow") and text.contains("480"), text)
	check(ts.steward_head(Forecast.outlook(game.state))[0] == "Next: hire 8 Quay Guards · 480 gold", "the help panel names the hire")
	_named(ts, "Auto-build: Off").pressed.emit()
	var card: Control = ts._panel.find_child("NextBuilding", true, false)
	eq(card.get_meta("building"), "hall", "the next building")
	eq(card.find_child("Picture_hall", true, false).tag, "Tomorrow", "its day")
	check(_all_text(card).contains("1500"), "its cost")
	check(ts.steward_head(Forecast.outlook(game.state))[0] == "Next: Town Hall · 1500 gold", "the help panel names the building")
	# The tag over the painting moves with the deferred layout.
	await game.get_tree().process_frame
	check(ts._pin.text == "Next: Town Hall", "pin: " + ts._pin.text)
	_close()

## The recorded flow: hire four of eight Quay Guards with Half, then send
## them to the hero. The card's button opens the picker at the number and
## price it names. The picker shows the price and the gold left. The hire
## saves at once but moves nobody. The strip then shows the guards with a
## green "+4", and the Send button names them. It ignores the second tap of a
## double tap, then sends.
func test_hire_half_of_one_kind_then_send_them_to_the_hero() -> void:
	_fresh(1500)
	var hero: String = game.state["hero"]["name"]
	var ts := _screen(true)
	ts.show_page("troops")
	var army := int(game.state["army"][0]["count"])
	var changes := [0]
	game.changed.connect(func(): changes[0] += 1)
	var hire := _hire_button(ts, "quay_guard")
	eq(hire.text, "Hire 8 · 480", "the card's button")
	hire.pressed.emit()
	check(ts._dialog != null, "the picker opens")
	check(_all_text(ts._dialog).contains("Price: 480 gold  ·  Gold left: 1020"), _all_text(ts._dialog))
	_exact(ts._dialog, "Half").pressed.emit()
	eq(ts.picker_count, 4, "half of eight")
	var body := _all_text(ts._dialog)
	check(body.contains("Price: 240 gold  ·  Gold left: 1260") and body.contains("Your 500 reserve stays whole."), body)
	_exact(ts._dialog, "Hire 4 for 240 gold").pressed.emit()
	check(ts._dialog == null, "no reserve question above the reserve")
	eq(int(game.state["town"]["garrison"].get("quay_guard", 0)), 4, "four in the garrison")
	eq(int(game.state["town"]["pool"]["quay_guard"]), 4, "four still to hire")
	eq(int(game.state["gold"]), 1260, "gold after hiring")
	eq(int(game.state["army"][0]["count"]), army, "a manual hire sends nobody")
	eq(changes[0], 1, "the hire announces a change")
	check(_all_text(_first_in_list(ts)).begins_with("Recruits"), "the recruits still come first")
	eq(_note(ts).text, "4 Quay Guards wait here for you.", "the army card says who waits")
	var hired := []
	for tile in ts._strip.tiles():
		hired.append([tile.type_key, tile.count, tile.badge])
	eq(hired, [["quay_guard", 4, "+4"]], "the hired guards are marked in the strip")
	eq(_send(ts).text, "Send 4 to %s" % hero, "the Send button names them")
	_send(ts).pressed.emit()
	eq(int(game.state["army"][0]["count"]), army, "the second tap of a double tap sends nobody")
	await game.get_tree().create_timer(0.7).timeout
	_send(ts).pressed.emit()
	eq(int(game.state["army"][0]["count"]), army + 4, "four join the hero")
	check(not _all_text(ts).contains("wait here for you"), "the note goes once they are sent")
	check(_all_text(ts._strip).contains("4 joined %s" % hero), "the strip says who joined: " + _all_text(ts._strip))
	_close()

## Plus and minus stay between one and what the gold buys. Max uses all the
## gold and warns that it reaches into the reserve. Cancel spends nothing.
## With no gold above the reserve, the card's button offers all the gold buys.
func test_picker_limits_and_cancel() -> void:
	_fresh(300)
	var ts := _screen()
	ts.show_page("troops")
	eq(_hire_button(ts, "quay_guard").text, "Hire 5 · 300", "the card offers what the gold buys")
	ts.open_hire_picker("quay_guard")
	check(_exact(ts._dialog, "−").disabled, "minus stops at one")
	_exact(ts._dialog, "Max").pressed.emit()
	eq(ts.picker_count, 5, "300 gold buys five")
	check(_exact(ts._dialog, "+").disabled, "plus stops at what the gold buys")
	var body := _all_text(ts._dialog)
	check(body.contains("Gold left: 0") and body.contains("This uses 300 gold of your 500 reserve"), body)
	_exact(ts._dialog, "−").pressed.emit()
	eq(ts.picker_count, 4, "minus takes one away")
	_exact(ts._dialog, "+").pressed.emit()
	eq(ts.picker_count, 5, "plus adds one")
	_exact(ts._dialog, "Cancel").pressed.emit()
	check(ts._dialog == null, "cancel closes the picker")
	eq(int(game.state["gold"]), 300, "cancel spends nothing")
	eq(int(game.state["town"]["pool"]["quay_guard"]), 8, "cancel hires nobody")
	_close()

## A picked number that reaches into the reserve asks once with exact
## amounts. Keep my reserve spends nothing. Hire anyway hires that number.
func test_picker_asks_before_it_spends_the_reserve() -> void:
	_fresh(700)
	var ts := _screen()
	ts.show_page("troops")
	_hire_button(ts, "quay_guard").pressed.emit()
	_exact(ts._dialog, "Max").pressed.emit()
	_exact(ts._dialog, "Hire 8 for 480 gold").pressed.emit()
	var body := _all_text(ts._dialog)
	check(body.contains("Hiring 8 Quay Guards costs 480 gold") and body.contains("uses 280 gold of the reserve") and body.contains("leaves 220 gold"), body)
	_exact(ts._dialog, "Keep my reserve").pressed.emit()
	eq(int(game.state["gold"]), 700, "nothing spent after no")
	_hire_button(ts, "quay_guard").pressed.emit()
	_exact(ts._dialog, "Max").pressed.emit()
	_exact(ts._dialog, "Hire 8 for 480 gold").pressed.emit()
	_exact(ts._dialog, "Hire anyway").pressed.emit()
	eq(int(game.state["gold"]), 220, "gold after yes")
	eq(int(game.state["town"]["garrison"].get("quay_guard", 0)), 8, "eight hired")
	_close()

## Auto-send is a separate switch on the troops page. A save without the key
## reads as Off. One short line says what each setting does, including after a
## lost battle. Keep in town never turns it on. A manual hire with Auto-send on
## still moves nobody until the player sends them.
func test_auto_send_is_a_separate_switch_with_its_effect_explained() -> void:
	_fresh(1500)
	game.state["town"].erase("auto_send")
	game.state["town"]["pool"] = {}
	var ts := _screen(true)
	ts.show_page("troops")
	check(_exact(ts, "Auto-send: Off") != null, "a missing key reads as Off")
	check(_all_text(ts).contains("Off: troops wait here until you send them."), "Off says the troops wait")
	_exact(ts, "Half").pressed.emit()
	eq(game.state["town"].get("auto_send", false), false, "Keep in town leaves Auto-send off")
	_exact(ts, "Auto-send: Off").pressed.emit()
	eq(game.state["town"]["auto_send"], true, "Auto-send on")
	var text := _all_text(ts)
	check(text.contains("On: they join near Saltmere or a signal post, and after a defeat."), text)
	game.state["town"]["pool"] = {"quay_guard": 8}
	var army := int(game.state["army"][0]["count"])
	_exact(ts, "None").pressed.emit()
	_hire_button(ts, "quay_guard").pressed.emit()
	ts.set_picker_count(1)
	_exact(ts._dialog, "Hire 1 for 60 gold").pressed.emit()
	eq(int(game.state["army"][0]["count"]), army, "a manual hire sends nobody")
	check(_all_text(ts).contains("Auto-send takes them as you pass Saltmere or a signal post."), "the note mentions Auto-send")
	_close()

## Auto-send collects troops as the hero passes Saltmere or a signal post, so
## no line about it asks the player to visit. The steward help says the same.
## Each line names the stations as the map and the hint line do: "a signal
## post", never a bare "post". Each line under the send card fits on one line
## at every landscape size.
func test_auto_send_lines_say_the_troops_join_on_the_way() -> void:
	var Steward: Script = load("res://ui/town_steward.gd")
	var after_hire := "Auto-send takes them as you pass Saltmere or a signal post."
	eq(Steward.job_text("auto_send", true), "Hester sends spare troops as you pass Saltmere or a signal post, and after a defeat.", "the steward help")
	for line in [TownScreen.auto_send_text(true), after_hire, Steward.job_text("auto_send", true)]:
		check(not line.contains("visit"), "no visit is needed: " + line)
		check(line.contains("Saltmere or a signal post"), "the line names both stations: " + line)
	for w in [1600, 1560, 1280]:
		_fresh(1500)
		game.state["town"]["auto_send"] = true
		game.state["town"]["keep"] = "none"
		game.state["town"]["garrison"] = {"quay_guard": 4}
		var ts := _screen(true, false, w)
		ts.show_page("troops")
		for i in range(2):
			await game.get_tree().process_frame
		var note: Label = ts._scroll.find_child("Note", true, false)
		eq(note.text if note != null else "", TownScreen.auto_send_text(true), "%d: the note says what Auto-send does" % w)
		if note != null:
			eq(note.get_line_count(), 1, "%d: '%s' fits one line" % [w, note.text])
		_hire_button(ts, "quay_guard").pressed.emit()
		ts.set_picker_count(1)
		_exact(ts._dialog, "Hire 1 for 60 gold").pressed.emit()
		for i in range(2):
			await game.get_tree().process_frame
		note = ts._scroll.find_child("Note", true, false)
		eq(note.text if note != null else "", after_hire, "%d: the note after a hire" % w)
		if note != null:
			eq(note.get_line_count(), 1, "%d: '%s' fits one line" % [w, note.text])
		_close()

## When Keep in town holds every hired troop, the Send button is off and says
## so in its words, None is one tap away beside it, and the army card's line
## names Keep in town as the reason and promises no Auto-send.
func test_hire_notice_explains_a_kept_hire() -> void:
	for auto in [false, true]:
		_fresh(1500)
		game.state["town"]["keep"] = "quarter"
		game.state["town"]["auto_send"] = auto
		var ts := _screen(true)
		ts.show_page("troops")
		_hire_button(ts, "quay_guard").pressed.emit()
		ts.set_picker_count(1)
		_exact(ts._dialog, "Hire 1 for 60 gold").pressed.emit()
		var send := _send(ts)
		check(send != null and send.disabled, "auto_send=%s: the send button is off because the guard is kept" % auto)
		eq(send.text, "Keep in town holds them", "auto_send=%s: the button says why" % auto)
		var text := _note(ts).text
		check(text.contains("Keep in town holds them here."), "auto_send=%s: the note names Keep in town as the reason: %s" % [auto, text])
		check(_exact(ts._strip, "None") != null, "auto_send=%s: None is one tap away" % auto)
		check(not text.contains("Auto-send takes them"), "auto_send=%s: no Auto-send promise for a kept guard: %s" % [auto, text])
		_close()

## At both landscape phone sizes, no button or one-line label is cut off or
## pushed off screen on the steward page, the troops page and its garrison
## strip after a hire, or the picker.
func test_new_controls_fit_at_phone_sizes() -> void:
	for w in [1280, 1600]:
		_fresh(700)
		var ts := _screen(true, false, w, 720)
		var screen := Rect2(0, 0, w, 720)
		for step in ["steward", "troops", "picker"]:
			if step == "troops":
				ts.show_page("troops")
				ts._hire_some("quay_guard", 4, true)
			elif step == "picker":
				ts.open_hire_picker("quay_guard")
				ts.set_picker_count(8)
			for i in range(4):
				await game.get_tree().process_frame
			var roots: Array = [ts._dialog] if step == "picker" else [ts._panel, ts._strip]
			for root in roots:
				for n in root.find_children("*", "Button", true, false):
					var b := n as Button
					if not b.is_visible_in_tree():
						continue
					var r := b.get_global_rect()
					check(b.get_combined_minimum_size().x <= b.size.x + 1, "%d %s: button '%s' clipped" % [w, step, b.text])
					check(r.position.x >= 0 and r.end.x <= w, "%d %s: button '%s' off screen at %s" % [w, step, b.text, str(r)])
				for n in root.find_children("*", "Label", true, false):
					var l := n as Label
					if l.is_visible_in_tree() and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
						check(l.get_minimum_size().x <= l.size.x + 1, "%d %s: label '%s' clipped" % [w, step, l.text])
			if step == "picker":
				var box: Control = ts._dialog.get_child(1).get_child(0)
				check(screen.encloses(box.get_global_rect()), "%d: picker inside the screen %s" % [w, str(box.get_global_rect())])
		_close()

## The two Auto-send buttons share one setting. Choosing a transfer never
## authorises Hester to spend gold on buildings or new troops.
func test_auto_send_agrees_on_both_town_pages() -> void:
	_fresh()
	var ts := _screen(true, false, 1280)
	_named(ts, "Auto-send: Off").pressed.emit()
	var town: Dictionary = game.state["town"]
	check(town["auto_send"] and not town["auto_build"] and not town["auto_recruit"], "only Auto-send enabled")
	ts.show_page("troops")
	_exact(ts, "Auto-send: On").pressed.emit()
	ts.show_page("steward")
	check(_named(ts, "Auto-send: Off") != null, "steward reflects the change")
	_close()

## The town guide lets the player preview unlearned spells. Closing it
## returns to the same hero without spending mana or changing a choice.
func test_hero_book_previews_every_spell_without_an_order() -> void:
	_fresh()
	var ts := _screen(true, false, 1280)
	ts.show_page("hero")
	var saved: String = game.snapshot()
	var sound := game.get_node("/root/Sound")
	var reduced: bool = sound.reduced_motion
	for still in [false, true]:
		sound.reduced_motion = still
		_exact(ts, "Spellbook").pressed.emit()
		await game.get_tree().process_frame
		var book: Control = ts._dialog.find_child("Spellbook", true, false)
		check(book != null, "the hero can browse in town")
		if book == null:
			break
		var area := _holder.get_global_rect()
		check(area.encloses(book.get_global_rect()), "both pages fit 1280 × 720")
		for key in Creatures.SPELLS:
			var card: Button = book.cards[key]
			check(not card.disabled, key + " is available in the guide")
			check(not book._description(key).contains("Tap it"), key + " describes a battle tap in the guide: " + book._description(key))
			card.pressed.emit()
			var picture := card.get_node("Illustration")
			eq(picture.is_processing(), not still, key + " respects reduced motion")
			check(card.get_global_rect().encloses(picture.get_global_rect()), key + " has a framed picture")
			for n in card.find_children("*", "Label", false, false):
				check(card.get_global_rect().encloses(n.get_global_rect()), key + " text fits on the page " + n.text)
				check(n.get_line_count() <= n.get_visible_line_count(), key + " shows every line of " + n.text)
		check(ts.handle_back(), "Back closes the guide")
		eq(ts.page, "hero", "Back keeps the hero page open")
		eq(game.snapshot(), saved, "browsing never changes the save")
		await game.get_tree().process_frame
	sound.reduced_motion = reduced
	_close()

## Taps a purchase button twice, as the player does: the first tap arms it,
## and the second tap, after a pause, buys.
func _two_taps(b: Button) -> void:
	b.pressed.emit()
	await _wait_ms(TownScreen.get_script_constant_map()["ARM_BOUNCE_MS"] + 50)
	b.pressed.emit()

## Waits `ms` of wall-clock time. A scene tree timer can run ahead of the
## clock in the first frames after loading.
func _wait_ms(ms: int) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < ms:
		await game.get_tree().process_frame

## Wren late in the adventure, as in the screenshots: four choices, Bram and
## the moth with her, and her level 5 Starfall also taught in town.
func _wren_high() -> void:
	_fresh()
	for k in ["study", "library"]:
		Town.restore(game.state["town"], k)
	game.state["hero"]["xp"] = 560
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"},
		{"level": 3, "offers": ["archery", "spell:haste"], "pick": "archery"},
		{"level": 4, "offers": ["defense", "power"], "pick": "defense"},
		{"level": 5, "offers": ["fortune", "spell:starfall"], "pick": "spell:starfall"}]
	game.state["hero"]["artifacts"] = ["compass"]
	game.state["companion"] = "bram"
	game.set_flag("moth")

## Thea at the highest level with seven choices, so the last card is wide.
func _thea_high() -> void:
	game.new_game("spellcaster", 5)
	game.state["pending_story"] = ""
	game.state["hero"]["xp"] = 1450
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["power", "attack"], "pick": "power"},
		{"level": 3, "offers": ["spell:mend", "fortune"], "pick": "fortune"},
		{"level": 4, "offers": ["knowledge", "logistics"], "pick": "knowledge"},
		{"level": 5, "offers": ["spell:starfall", "archery"], "pick": "spell:starfall"},
		{"level": 6, "offers": ["spell:haste", "defense"], "pick": "defense"},
		{"level": 7, "offers": ["power", "leadership"], "pick": "power"},
		{"level": 8, "offers": ["knowledge", "logistics"], "pick": "logistics"}]
	game.state["companion"] = "odile"
	Town.restore(game.state["town"], "study")

## The hero's card shows her face, name and class, the level on the
## experience bar and her four main strengths as icons with the numbers from
## the rules. A tap on the face opens the closer look with every strength.
func test_hero_card_shows_the_hero_as_pictures_and_numbers() -> void:
	var HeroCards: Script = load("res://ui/town_hero_cards.gd")
	for cls in ["guardian", "spellcaster"]:
		game.new_game(cls, 5)
		game.state["pending_story"] = ""
		var ts := _screen()
		ts.show_page("hero")
		for i in range(4):
			await game.get_tree().process_frame
		var card: Control = ts._scroll.find_child("HeroCard", true, false)
		check(card != null, "%s: the hero card comes first" % cls)
		if card == null:
			_close()
			continue
		var s: Dictionary = game.stats()
		var text := _all_text(card)
		check(text.contains(game.state["hero"]["name"]) and text.contains(Progression.CLASSES[cls]["title"]), "%s: name and class: %s" % [cls, text])
		check(text.contains("60 XP to level 2"), "%s: experience to the next level" % cls)
		var bar: Control = card.find_child("XpBar", true, false)
		check(bar != null and bar.xp_to == int(game.state["hero"]["xp"]), "%s: the experience bar" % cls)
		var seen := {}
		for cell in card.find_child("Strengths", true, false).get_children():
			seen[cell.get_meta("stat")] = cell.find_child("Value", true, false).text
		eq(seen, {"attack": str(s["attack"]), "defense": str(s["defense"]), "power": str(s["power"]),
			"mana": "%d / %d" % [int(game.state["hero"]["mana"]), int(s["max_mana"])]}, "%s: four strengths" % cls)
		var first: Control = ts._scroll.find_child("FirstPick", true, false)
		check(first != null and _all_text(first).contains("First choice at level 2"), "%s: one quiet card before the first level-up" % cls)
		check(first != null and not _all_text(first).contains("XP"), "%s: the quiet card leaves the experience to the hero card: %s" % [cls, _all_text(first)])
		eq(_all_text(ts._scroll).count("XP"), 1, "%s: the page says the experience once" % cls)
		check(ts._scroll.find_child("Picks", true, false) == null, "%s: no choice cards at level 1" % cls)
		await _tap_on(card.find_child("Portrait", true, false))
		check(ts._dialog != null and ts._dialog.get_meta("look", "") == "HeroLook", "%s: a tap on the face opens the closer look" % cls)
		if ts._dialog != null:
			var look: Node = ts._dialog.find_child("Strengths", true, false)
			var stats := []
			for cell in look.find_children("*", "HBoxContainer", true, false):
				if cell.has_meta("stat"):
					stats.append(cell.get_meta("stat"))
			eq(stats, HeroCards.LOOK_STATS, "%s: every strength in the look" % cls)
			check(_all_text(ts._dialog).contains(Progression.CLASSES[cls]["blurb"]), "%s: the class in words" % cls)
			check(ts.handle_back(), "%s: Back closes the look" % cls)
			eq(ts.page, "hero", "%s: and keeps the hero page" % cls)
		_close()

## A companion shows on the hero's card with a face, a name and what the
## companion adds, from the rules. The closer look says it in words.
func test_hero_card_shows_who_travels_with_her() -> void:
	_wren_high()
	var ts := _screen()
	ts.show_page("hero")
	var row: Control = ts._scroll.find_child("Companions", true, false)
	check(row != null, "the companions row")
	var who := []
	var gifts := {}
	for c in row.get_children():
		who.append(c.get_meta("companion"))
		for g in c.get_children():
			if g.has_meta("stat"):
				gifts[g.get_meta("stat")] = _all_text(g)
	eq(who, ["mote", "bram"], "the moth and Bram")
	eq(gifts, {"defense": "+1", "morale": "+1"}, "what Bram adds")
	var sim: Dictionary = game.state.duplicate(true)
	sim["companion"] = ""
	eq(int(game.stats()["defense"]) - int(Progression.stats(sim)["defense"]), 1, "the rules agree on Bram's defence")
	ts.open_hero()
	check(_all_text(ts._dialog).contains(load("res://ui/hero_sheet.gd").COMPANIONS["bram"]), "the look says what Bram does")
	_close()

## When she took the same choice at several levels, each card shows what it
## added at its own level, and so does the swap look. Together they count up
## to her Attack now.
func test_the_same_choice_twice_shows_each_level() -> void:
	_fresh()
	game.state["hero"]["xp"] = 300
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "power"], "pick": "attack"},
		{"level": 3, "offers": ["defense", "spell:mend"], "pick": "defense"},
		{"level": 4, "offers": ["attack", "fortune"], "pick": "attack"}]
	Town.restore(game.state["town"], "forge")
	var now := int(game.stats()["attack"])
	var ts := _screen()
	ts.show_page("hero")
	var a: Control = ts._scroll.find_child("Pick_0", true, false).find_child("Value", true, false)
	var d: Control = ts._scroll.find_child("Pick_1", true, false).find_child("Value", true, false)
	var b: Control = ts._scroll.find_child("Pick_2", true, false).find_child("Value", true, false)
	eq(a.text, "%d → %d" % [now - 2, now - 1], "level 2 Attack")
	eq(b.text, "%d → %d" % [now - 1, now], "level 4 Attack")
	var def := int(game.stats()["defense"])
	eq(d.text, "%d → %d" % [def - 1, def], "Defence between them is as before")
	ts.open_pick(0)
	var mine: Control = ts._dialog.find_child("Chosen", true, false)
	check(_all_text(mine).contains("%d → %d" % [now - 2, now - 1]), "the swap look shows level 2: " + _all_text(mine))
	_close()

## A level-up that she earned and did not choose waits on the page as a gold
## card with both choices, in place of the quiet card. Choose opens both as
## level-up cards. Their buttons wait before they take a tap, and a choice
## shows as a choice card.
func test_a_level_up_that_waits_can_be_chosen_in_town() -> void:
	_fresh()
	game.state["hero"]["xp"] = 300
	eq(Progression.pending_levels(game.state), 3, "three level-ups wait")
	var ts := _screen()
	ts.show_page("hero")
	check(ts._scroll.find_child("FirstPick", true, false) == null, "no quiet card")
	var card: Control = ts._scroll.find_child("WaitingPick", true, false)
	check(card != null, "the waiting card")
	var offers := Progression.offers(game.state, 2)
	var text := _all_text(card)
	check(text.contains("Level 2: "), "the level: " + text)
	for k in offers:
		check(text.contains(Progression.UPGRADES[k]["name"]), "names %s: %s" % [k, text])
	check(text.contains("3 level-ups wait"), "how many wait: " + text)
	check(not _all_text(ts._scroll).contains("First choice"), "nothing says the first choice is still to come")
	var choose := _exact(card, "Choose")
	check(choose.size.y >= 56.0 or choose.custom_minimum_size.y >= 56.0, "Choose is a full touch target")
	choose.pressed.emit()
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "WaitLook", "Choose opens the look")
	var buttons := []
	for b in ts._dialog.find_children("*", "Button", true, false):
		if (b as Button).text == "Choose":
			buttons.append(b)
	eq(buttons.size(), 2, "both choices as cards")
	check(buttons.all(func(b): return b.disabled), "the buttons wait at first")
	buttons[1].pressed.emit()
	eq(game.state["hero"]["picks"].size(), 0, "a tap that comes too soon chooses nothing")
	await _wait_ms(700)
	check(not buttons[1].disabled, "then they take a tap")
	buttons[1].pressed.emit()
	eq(game.state["hero"]["picks"].size(), 1, "chosen")
	eq(game.state["hero"]["picks"][0]["pick"], offers[1], "the second choice")
	check(ts._dialog == null, "the look closes")
	check(ts._scroll.find_child("Pick_0", true, false) != null, "the choice shows as a card")
	var next := _all_text(ts._scroll.find_child("WaitingPick", true, false))
	check(next.contains("Level 3: ") and next.contains("2 level-ups wait"), "the next level waits: " + next)
	_close()

## Each level-up choice is a card with its picture, its level, its name and
## what it gives as on the level-up card: the number before and after. Two
## cards share a row. An odd last card is as wide as the list.
func test_hero_choice_cards_show_what_each_choice_gives() -> void:
	_thea_high()
	var ts := _screen()
	ts.show_page("hero")
	var picks: Array = game.state["hero"]["picks"]
	var grid: GridContainer = ts._scroll.find_child("Picks", true, false)
	eq(grid.columns, ts._columns(), "a row of %d" % ts._columns())
	eq(grid.get_child_count() % grid.columns, 0, "whole rows")
	for i in range(picks.size()):
		var card: Control = ts._scroll.find_child("Pick_%d" % i, true, false)
		check(card != null, "card %d" % i)
		if card == null:
			continue
		var pic: Control = card.find_child("PickPicture", true, false)
		eq(pic.key, picks[i]["pick"], "card %d: the picture of the choice" % i)
		eq(pic.ribbon, "Level %d" % int(picks[i]["level"]), "card %d: the level ribbon" % i)
		check(_all_text(card).contains(Progression.UPGRADES[picks[i]["pick"]]["name"]), "card %d: the name" % i)
	# Seven cards in rows of four: the last row of three shares the width.
	var last: Control = ts._scroll.find_child("Pick_6", true, false)
	check(last.get_parent() != grid and last.custom_minimum_size.x > ts._card_width(), "the seventh card shares the last row")
	# Knowledge at level 4: the mana without it and with it.
	var sim: Dictionary = game.state.duplicate(true)
	sim["hero"]["picks"][2]["pick"] = ""
	var fig: Control = ts._scroll.find_child("Pick_2", true, false).find_child("Figure", true, false)
	eq(fig.find_child("Value", true, false).text, "%d → %d" % [int(Progression.stats(sim)["max_mana"]), int(game.stats()["max_mana"])], "the Knowledge figure")
	eq(_all_text(fig).replace(fig.find_child("Value", true, false).text, "").strip_edges(), "Maximum mana", "the figure says Maximum mana, as the level-up card does")
	# Starfall at level 5: its damage at Thea's Power, as the level-up card shows.
	var star: Control = ts._scroll.find_child("Pick_3", true, false).find_child("Figure", true, false)
	eq(star.find_child("Value", true, false).text, str(Creatures.spell_amount("starfall", int(game.stats()["power"]))), "the Starfall figure")
	_close()

## The large figures on the Hero page and on the level-up card use one
## typeface with lining figures, in which a one has a flag and never reads as
## a capital I. The display typeface draws a one like an I, so no figure uses
## it.
func test_large_figures_use_a_typeface_with_a_clear_one() -> void:
	var Card: Script = load("res://ui/upgrade_card.gd")
	var font: FontVariation = Card.figure_font()
	var ts := TextServerManager.get_primary_interface()
	eq(font.base_font, UI.STORY, "the story typeface")
	eq(int(font.opentype_features.get(ts.name_to_tag("lnum"), 0)), 1, "lining figures")
	_thea_high()
	var screen := _screen()
	screen.show_page("hero")
	var shown := 0
	for fig in screen._scroll.find_children("Figure", "Control", true, false):
		var value: Label = fig.find_child("Value", true, false)
		eq(value.get_theme_font("font"), font, "the Hero page figure '%s'" % value.text)
		shown += 1
	check(shown >= 7, "%d figures on the Hero page" % shown)
	_close()
	_fresh()
	var card: Control = Card.build(game.state, "archery", func(): pass)
	var big: Label = card.find_child("Figure", true, false)
	eq(big.text, "0 → 1", "the Archery figure")
	eq(big.get_theme_font("font"), font, "the level-up card figure")
	card.free()
	# "+1 Attack": the number in the figure typeface, the word in the display one.
	card = Card.build(game.state, "attack", func(): pass)
	var title: Control = card.find_child("Title", true, false)
	check(title != null, "the heading has its number apart")
	if title != null:
		eq([title.get_child(0).text, title.get_child(1).text], ["+1", "Attack"], "the heading's parts")
		eq(title.get_child(0).get_theme_font("font"), font, "the heading's number")
	card.free()

## Swap asks first: it opens both choices and changes nothing. The swap
## button waits a moment after the look opens, so the second tap of a double
## tap does nothing. Keep and Back close the look and change nothing.
func test_hero_swap_asks_first_and_ignores_a_quick_second_tap() -> void:
	_wren_high()
	var ts := _screen()
	ts.show_page("hero")
	var saved: String = game.snapshot()
	_exact(ts._scroll.find_child("Pick_0", true, false), "Swap").pressed.emit()
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "PickLook", "Swap opens the look")
	var to := _exact(ts._dialog, "Swap to this")
	check(to.disabled, "the swap waits under the finger")
	to.pressed.emit()
	eq(game.snapshot(), saved, "a quick second tap changes nothing")
	_exact(ts._dialog, "Keep").pressed.emit()
	check(ts._dialog == null, "Keep closes the look")
	eq(game.snapshot(), saved, "Keep changes nothing")
	ts.open_pick(0)
	check(ts.handle_back(), "Back closes the look")
	eq(game.snapshot(), saved, "Back changes nothing")
	eq(ts.page, "hero", "the hero page stays open")
	ts.open_pick(0)
	await _wait_ms(700)
	check(not _exact(ts._dialog, "Swap to this").disabled, "the swap takes a tap after a moment")
	_exact(ts._dialog, "Swap to this").pressed.emit()
	eq(game.state["hero"]["picks"][0]["pick"], "leadership", "swapped")
	_close()

## A swipe that starts on a choice picture or card scrolls the list and opens
## nothing. A tap opens both choices.
func test_a_swipe_on_a_choice_card_opens_nothing() -> void:
	_wren_high()
	var ts := _screen()
	ts.show_page("hero")
	for i in range(4):
		await game.get_tree().process_frame
	var card: Control = ts._scroll.find_child("Pick_1", true, false)
	var pic: Control = card.find_child("PickPicture", true, false)
	for c in [pic, card.find_child("Figure", true, false)]:
		ts._scroll.ensure_control_visible(card)
		for i in range(2):
			await game.get_tree().process_frame
		var before: int = ts._scroll.scroll_vertical
		await _swipe_from(ts, c, -60)
		check(ts._dialog == null, "%s: a swipe opens nothing" % c.name)
		check(ts._scroll.scroll_vertical != before, "%s: the swipe scrolls the list" % c.name)
	ts._scroll.ensure_control_visible(card)
	for i in range(2):
		await game.get_tree().process_frame
	await _tap_on(pic)
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "PickLook", "a tap on the picture opens the choices")
	ts.handle_back()
	await game.get_tree().process_frame
	await _tap_on(card.find_child("Figure", true, false))
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "PickLook", "a tap on the card opens the choices")
	_close()

## Each spell the hero knows is a picture with its name and mana cost. A tap
## opens the spellbook at that spell. It spends nothing, and Back returns to
## the hero page. The open book records only that the player saw the spells.
func test_spell_tiles_open_the_book_at_that_spell() -> void:
	_wren_high()
	var ts := _screen()
	ts.show_page("hero")
	var row: Control = ts._scroll.find_child("Spells", true, false)
	var shown := []
	for c in row.find_children("Spell_*", "PanelContainer", true, false):
		shown.append(String(c.name).substr(6))
	eq(shown, game.stats()["spells"], "one card for each known spell")
	var seen: Dictionary = game.state.duplicate(true)
	Progression.see_spells(seen)
	var saved := JSON.stringify(game._to_json(seen))
	var sound := game.get_node("/root/Sound")
	var reduced: bool = sound.reduced_motion
	for still in [false, true]:
		sound.reduced_motion = still
		var pic: Control = row.find_child("Spell_starfall", true, false).find_child("SpellPicture", true, false)
		pic.tapped.emit(pic.key)
		var book: Control = ts._dialog.find_child("Spellbook", true, false) if ts._dialog != null else null
		check(book != null, "a tap opens the spellbook")
		if book == null:
			break
		check(book.cards["starfall"].get_meta("shown", false), "the book shows Starfall")
		eq(book.cards["starfall"].get_node("Illustration").is_processing(), not still, "Starfall plays unless motion is reduced")
		check(not book.cards["mend"].get_meta("shown", false), "only Starfall is lit")
		check(ts.handle_back(), "Back closes the book")
		eq(ts.page, "hero", "the hero page stays open")
		await game.get_tree().process_frame
	sound.reduced_motion = reduced
	eq(game.snapshot(), saved, "browsing changes nothing but the seen spells")
	_close()

## The spell cards are as wide as the building cards, three to a row and the
## rest sharing a row, with no gap in any row at every size. The mana cost
## sits under the painting with a drop, never on it.
func test_spell_cards_are_large_and_keep_the_painting_clear() -> void:
	for w in [1280, 1560, 1600]:
		for setup in ["wren_high", "thea_high", "wren_1"]:
			match setup:
				"wren_1": _fresh()
				"wren_high": _wren_high()
				"thea_high": _thea_high()
			var ts := _screen(true, false, w, 720)
			ts.show_page("hero")
			for i in range(4):
				await game.get_tree().process_frame
			var at := "%d %s" % [w, setup]
			var row: Control = ts._scroll.find_child("Spells", true, false)
			var list: Rect2 = row.get_global_rect()
			var cards := row.find_children("Spell_*", "PanelContainer", true, false)
			eq(cards.size(), game.stats()["spells"].size(), "%s: a card for each spell" % at)
			var lines := {}
			for c in cards:
				var r: Rect2 = c.get_global_rect()
				# Each card after the first in a row adds the gap before it.
				lines[int(r.position.y)] = lines.get(int(r.position.y), -ts.CARD_GAP) + r.size.x + ts.CARD_GAP
				var pic: Control = c.find_child("SpellPicture", true, false)
				# The tiles they replace were 118 by 70.
				check(pic.size.x >= 140.0 and pic.size.y >= 74.0, "%s: %s's painting is %s" % [at, c.name, str(pic.size)])
				eq(pic.corner, "", "%s: %s: nothing on the painting" % [at, c.name])
				# The painting is 764 by 336. A box any wider would stretch its edges.
				check(pic.size.x / pic.size.y <= 764.0 / 336.0, "%s: %s's box keeps the painting's shape: %s" % [at, c.name, str(pic.size)])
				var mana: Control = c.find_child("Mana", true, false)
				var key := String(c.name).substr(6)
				check(_all_text(mana).contains("%d mana" % int(Creatures.SPELLS[key]["cost"])), "%s: %s's mana cost" % [at, key])
				check(not mana.get_global_rect().intersects(pic.get_global_rect()), "%s: %s's cost is off the painting" % [at, key])
			for y in lines:
				check(lines[y] >= list.size.x - 30.0, "%s: the row at %d is full: %d of %d" % [at, y, int(lines[y]), int(list.size.x)])
			_close()

## Equipment shows what it adds as icons with numbers from the rules.
func test_equipment_shows_what_it_adds() -> void:
	_wren_high()
	var ts := _screen()
	ts.show_page("hero")
	var card: Control = ts._scroll.find_child("Equipment_compass", true, false)
	check(card != null and _all_text(card).contains("Tide Compass"), "the compass card")
	var gifts := {}
	for cell in card.find_children("*", "HBoxContainer", true, false):
		if cell.has_meta("stat"):
			gifts[cell.get_meta("stat")] = cell.find_child("Value", true, false).text
	eq(gifts, {"luck": "+1", "max_mp": "+8"}, "luck and movement")
	_close()

## At both phones and the desktop, for both heroes at level 1 and at a high
## level, nothing on the Hero page or in its looks is clipped or off screen,
## and the cards do not overlap.
func test_hero_page_fits_at_every_size() -> void:
	for w in [1280, 1560, 1600]:
		for setup in ["wren_1", "thea_1", "wren_high", "thea_high"]:
			match setup:
				"wren_1": _fresh()
				"thea_1":
					game.new_game("spellcaster", 5)
					game.state["pending_story"] = ""
				"wren_high": _wren_high()
				"thea_high": _thea_high()
			var ts := _screen(true, false, w, 720)
			var screen := Rect2(0, 0, w, 720)
			ts.show_page("hero")
			var steps := ["page"]
			if not game.state["hero"]["picks"].is_empty():
				steps += ["pick", "hero"]
			for step in steps:
				match step:
					"pick": ts.open_pick(game.state["hero"]["picks"].size() - 1)
					"hero": ts.open_hero()
				for i in range(4):
					await game.get_tree().process_frame
				var root: Node = ts._panel if step == "page" else ts._dialog
				var at := "%d %s %s" % [w, setup, step]
				if step == "page":
					check(absf(ts._panel.size.x - (w - 32)) < 1.0, "%s: the page spans the screen: %d" % [at, int(ts._panel.size.x)])
					check(ts._panel.get_combined_minimum_size().x <= ts._panel.size.x + 1, "%s: the page is wider than its panel" % at)
					var rects := []
					for c in ts._scroll.find_children("Pick_*", "PanelContainer", true, false):
						rects.append(c.get_global_rect())
					for i in range(rects.size()):
						for j in range(i + 1, rects.size()):
							check(not rects[i].grow(-1).intersects(rects[j].grow(-1)), "%s: cards %d and %d overlap" % [at, i, j])
				else:
					var box: Control = ts._dialog.get_child(1).get_child(0)
					check(screen.encloses(box.get_global_rect()), "%s: inside the screen %s" % [at, str(box.get_global_rect())])
				for n in root.find_children("*", "Button", true, false):
					var b := n as Button
					if not b.is_visible_in_tree():
						continue
					var r := b.get_global_rect()
					check(b.get_combined_minimum_size().x <= b.size.x + 1, "%s: button '%s' clipped" % [at, b.text])
					check(r.position.x >= 0 and r.end.x <= w, "%s: button '%s' off screen" % [at, b.text])
					check(b.size.y >= UI.TOUCH, "%s: button '%s' is %d tall" % [at, b.text, int(b.size.y)])
				for n in root.find_children("*", "Label", true, false):
					var l := n as Label
					if l.is_visible_in_tree():
						check(l.get_theme_font_size("font_size") >= 16, "%s: label '%s' size %d" % [at, l.text, l.get_theme_font_size("font_size")])
						if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
							check(l.get_minimum_size().x <= l.size.x + 1, "%s: label '%s' clipped" % [at, l.text])
				if step != "page":
					ts.handle_back()
			_close()

## Wren at level 6 with five choices and no companion.
func _wren_level6() -> void:
	_fresh()
	game.state["hero"]["xp"] = 720
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "leadership"], "pick": "leadership"},
		{"level": 3, "offers": ["archery", "spell:haste"], "pick": "spell:haste"},
		{"level": 4, "offers": ["defense", "power"], "pick": "defense"},
		{"level": 5, "offers": ["fortune", "spell:starfall"], "pick": "fortune"},
		{"level": 6, "offers": ["knowledge", "logistics"], "pick": "logistics"}]

## After a swap the page shows the card that changed. It does not jump back
## to the top of the list, where the player cannot see the new choice.
func test_a_swap_keeps_the_swapped_card_in_view() -> void:
	_wren_level6()
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("hero")
	for i in range(4):
		await game.get_tree().process_frame
	ts._scroll.ensure_control_visible(ts._scroll.find_child("Pick_4", true, false))
	await game.get_tree().process_frame
	check(ts._scroll.scroll_vertical > 0, "the list is scrolled to the last choice")
	ts.open_pick(4)
	await _wait_ms(700)
	_exact(ts._dialog, "Swap to this").pressed.emit()
	for i in range(4):
		await game.get_tree().process_frame
	eq(game.state["hero"]["picks"][4]["pick"], "knowledge", "swapped")
	var card: Control = ts._scroll.find_child("Pick_4", true, false)
	var view: Rect2 = ts._scroll.get_global_rect()
	check(card != null and view.encloses(card.get_global_rect()), "the swapped card is in view: %s in %s" % [str(card.get_global_rect()), str(view)])
	_close()

## The Swap buttons of two cards in a row line up, even when one card's line
## wraps, as the Build buttons do on the building cards.
func test_swap_buttons_line_up_in_each_row() -> void:
	_wren_level6()
	for w in [1280, 1560, 1600]:
		var ts := _screen(true, false, w, 720)
		ts.show_page("hero")
		for i in range(4):
			await game.get_tree().process_frame
		# The cards of one row start at the same height.
		var rows := {}
		for i in range(game.state["hero"]["picks"].size()):
			var card: Control = ts._scroll.find_child("Pick_%d" % i, true, false)
			var y := int(card.get_global_rect().position.y)
			if not rows.has(y):
				rows[y] = []
			rows[y].append(i)
		check(rows.size() < game.state["hero"]["picks"].size(), "%d: cards share rows" % w)
		for y in rows:
			var first := _exact(ts._scroll.find_child("Pick_%d" % rows[y][0], true, false), "Swap")
			for i in rows[y]:
				var b := _exact(ts._scroll.find_child("Pick_%d" % i, true, false), "Swap")
				if first != null and b != null:
					eq(int(b.get_global_rect().position.y), int(first.get_global_rect().position.y), "%d: Swap buttons of cards %d and %d" % [w, rows[y][0], i])
		_close()

## Every part of the hero's card that opens the closer look is a full touch
## target: the face, the name and the bar beside it, and each companion.
func test_hero_card_taps_are_full_touch_targets() -> void:
	_wren_high()
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("hero")
	for i in range(4):
		await game.get_tree().process_frame
	var card: Control = ts._scroll.find_child("HeroCard", true, false)
	for c in card.find_child("Companions", true, false).get_children():
		check(c.size.y >= UI.TOUCH, "%s is %d tall" % [c.get_meta("companion"), int(c.size.y)])
	for part in ["Name", "XpBar", "ToNext"]:
		await _tap_on(card.find_child(part, true, false))
		check(ts._dialog != null and ts._dialog.get_meta("look", "") == "HeroLook", "a tap on %s opens the closer look" % part)
		if ts._dialog != null:
			ts.handle_back()
		await game.get_tree().process_frame
	_close()

## A short last row of equipment shares the list's width, as a short last
## row of choice cards does, so no row ends in a gap.
func test_a_short_last_row_of_equipment_shares_the_width() -> void:
	_wren_high()
	game.state["hero"]["artifacts"] = ["compass", "cloak", "lamp"]
	var ts := _screen()
	ts.show_page("hero")
	# Three cards in a list of four columns share one row and its width.
	var grid: Control = ts._scroll.find_child("Equipment", true, false)
	var last: Control = ts._scroll.find_child("Equipment_lamp", true, false)
	eq(grid.get_child_count(), 3, "three cards share a row")
	check(last != null and last.get_parent() == grid and last.custom_minimum_size.x > ts._card_width(), "the cards share the width")
	_close()

## The equipment card on the Hero page, the map's hero sheet and the toast of
## the find say the same thing about each piece, from the rules: the
## Lamplighter's Hook adds 1 Power and its Knowledge adds 10 Mana.
func test_equipment_says_the_same_on_the_town_and_the_map() -> void:
	var HeroCards: Script = load("res://ui/town_hero_cards.gd")
	_wren_high()
	game.state["hero"]["artifacts"] = ["compass", "cloak", "lamp"]
	var ts := _screen()
	ts.show_page("hero")
	var sheet: Control = load("res://ui/hero_sheet.gd").build()
	game.get_tree().root.add_child(sheet)
	for a in ["compass", "cloak", "lamp"]:
		var card: Control = ts._scroll.find_child("Equipment_" + a, true, false)
		var said := []
		for cell in card.find_children("*", "HBoxContainer", true, false):
			if cell.has_meta("stat"):
				said.append(_all_text(cell).replace("\n", " "))
		var line: Label = sheet.find_child("Equipment_" + a, true, false)
		eq(line.text, "%s: %s." % [Progression.ARTIFACTS[a]["name"], ", ".join(said)], "%s: the sheet says what the card shows" % a)
		# The toast when the hero finds it says the same, before and after the
		# save holds the find.
		var found := "Found the " + line.text
		eq(HeroCards.find_text(game.state, a), found, "%s: the find toast says what the card shows" % a)
		var before: Dictionary = game.state.duplicate(true)
		before["hero"]["artifacts"].erase(a)
		eq(HeroCards.find_text(before, a), found, "%s: the toast counts a find the save does not hold yet" % a)
	var max_mana := func(st: Dictionary) -> int: return int(Progression.stats(st)["max_mana"])
	var sim: Dictionary = game.state.duplicate(true)
	sim["hero"]["artifacts"].erase("lamp")
	var mana: int = max_mana.call(game.state) - max_mana.call(sim)
	check(sheet.find_child("Equipment_lamp", true, false).text.contains("+%d Mana" % mana) and mana == 10, "the hook adds 10 mana")
	check(sheet.find_child("Equipment_lamp", true, false).text.contains("+1 Power"), "the hook adds 1 power")
	sheet.free()
	_close()

## Back or Keep my reserve on the reserve question returns to the picker with
## the chosen count, and spends nothing.
func test_reserve_question_returns_to_the_picker() -> void:
	for way in ["back", "keep"]:
		_fresh(700)
		var ts := _screen()
		ts.show_page("troops")
		_hire_button(ts, "quay_guard").pressed.emit()
		_exact(ts._dialog, "Max").pressed.emit()
		_exact(ts._dialog, "Hire 8 for 480 gold").pressed.emit()
		check(_all_text(ts._dialog).contains("Use your reserve?"), "%s: the reserve question is open" % way)
		if way == "back":
			check(ts.handle_back(), "Back stays in the town")
		else:
			_exact(ts._dialog, "Keep my reserve").pressed.emit()
		check(ts._dialog != null and _exact(ts._dialog, "Hire 8 for 480 gold") != null, "%s: the picker is back with 8 chosen" % way)
		eq(int(game.state["gold"]), 700, "%s: nothing spent" % way)
		ts.handle_back()
		eq(ts._dialog, null, "%s: Back on the picker closes it" % way)
		_close()

## The Hire button on the card of one kind of troop.
func _hire_button(ts: Control, t: String) -> Button:
	return ts._scroll.find_child("Hire_" + t, true, false) as Button

## The card of one kind of troop on the troops page.
func _troop_card_of(ts: Control, t: String) -> Control:
	for card in ts._scroll.find_child("Recruits", true, false).get_children():
		if card.get_meta("troop", "") == t:
			return card
	return null

## The first card or line of the troops list.
func _first_in_list(ts: Control) -> Control:
	return ts._scroll.get_child(0).get_child(0).get_child(0)

## The Send button in the garrison strip on the Troops page, or null.
func _send(ts: Control) -> Button:
	return ts._strip.find_child("Send", true, false) as Button

## The card of the hero's army on the Troops page, or null.
func _army_card(ts: Control) -> Control:
	return ts._scroll.find_child("ArmyCard", true, false) if ts._scroll != null else null

## The one line on the army card, or null.
func _note(ts: Control) -> Label:
	var card := _army_card(ts)
	return card.find_child("Note", true, false) as Label if card != null else null

## The army's pictures on the Troops page as [kind, count, green note].
func _army_marks(ts: Control) -> Array:
	var out := []
	for tile in _tiles(_army_card(ts).find_child("Army", true, false)):
		out.append([tile.type_key, tile.count, tile.badge])
	return out

## The troop cards come two to a row in the order of the dwellings. Each
## card's picture and words show its state: ready to hire, nobody waiting
## until the next week, a dwelling still to build, gold only from the
## reserve, and too little gold for one. No card shows more than one line of
## running text. A tap on a card outside its picture opens nothing and rings
## nothing in the painting, which the page covers.
func test_troop_cards_show_each_state() -> void:
	_fresh(1500)
	Town.restore(game.state["town"], "briar")
	game.state["town"]["pool"] = {"quay_guard": 8}
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("troops")
	for i in range(4):
		await game.get_tree().process_frame
	var grid: GridContainer = ts._scroll.find_child("Recruits", true, false)
	eq(grid.columns, 4, "the four kinds share a row")
	var order := []
	var looks := {}
	for card in grid.get_children():
		var t: String = card.get_meta("troop")
		order.append(t)
		looks[t] = card.find_child("Troop_" + t, true, false).state
	eq(order, ["quay_guard", "briar_scout", "hillrunner", "bell_warden"], "the order of the dwellings")
	eq(looks, {"quay_guard": "ready", "briar_scout": "none", "hillrunner": "locked", "bell_warden": "locked"}, "the states")
	var b := _hire_button(ts, "quay_guard")
	check(b != null and not b.disabled and b.text == "Hire 8 · 480" and b.icon != null, "ready: the Hire button names the number and the total")
	eq(_troop_card_of(ts, "quay_guard").find_child("Troop_quay_guard", true, false).ribbon, "8 ready", "ready: the ribbon counts who waits")
	check(_hire_button(ts, "briar_scout") == null, "none: no Hire button")
	check(_all_text(_troop_card_of(ts, "briar_scout")).contains("Next on day 8"), "none: the card says when recruits come")
	var locked := _troop_card_of(ts, "hillrunner")
	check(_hire_button(ts, "hillrunner") == null, "locked: no Hire button")
	check(locked.find_child("Picture_stables", true, false) != null, "locked: the picture of the Hill Stables")
	# The same words as a waiting building on the Buildings tab.
	check(_all_text(locked).contains("Needs the Hill Stables"), _all_text(locked))
	check(_all_text(locked).contains("+4 a week"), "locked: what the dwelling would give: " + _all_text(locked))
	# Green growth means a working dwelling, so a locked card shows it grey.
	var growth_colour := func(t: String) -> Color:
		var row: Control = _troop_card_of(ts, t).find_child("Growth", true, false)
		return row.get_child(1).get_theme_color("font_color")
	eq(growth_colour.call("hillrunner"), UI.DIM, "locked: the weekly growth is grey")
	eq(growth_colour.call("quay_guard"), UI.GREEN, "built: the weekly growth is green")
	eq(growth_colour.call("briar_scout"), UI.GREEN, "built and empty: the weekly growth is green")
	for card in grid.get_children():
		for n in card.find_children("*", "Label", true, false):
			var l := n as Label
			if l.is_visible_in_tree() and l.autowrap_mode != TextServer.AUTOWRAP_OFF:
				check(l.get_line_count() <= 1, "%s: '%s' takes %d lines" % [card.get_meta("troop"), l.text, l.get_line_count()])
	var facts: Control = _troop_card_of(ts, "quay_guard").find_child("Facts", true, false)
	ts._scroll.ensure_control_visible(facts)
	for i in range(3):
		await game.get_tree().process_frame
	await _tap_on(facts)
	eq(ts.vista.focus_key, "", "a tap on the card rings nothing")
	eq(_look(ts), "none", "and opens nothing")
	var chip: Control = locked.find_child("Needs", true, false)
	ts._scroll.ensure_control_visible(chip)
	for i in range(3):
		await game.get_tree().process_frame
	await _tap_on(chip)
	eq(_look(ts), "CloserLook", "locked: a tap on the needed dwelling opens its look")
	check(ts._dialog != null and _all_text(ts._dialog).contains("Hill Stables"), "the look of the Hill Stables")
	ts.handle_back()
	game.state["gold"] = 100
	ts._refresh()
	var pic: Control = ts._scroll.find_child("Troop_quay_guard", true, false)
	eq(pic.state, "reserve", "100 gold: only the reserve pays")
	eq(pic.tag, "Uses reserve", "reserve: the badge on the picture")
	b = _hire_button(ts, "quay_guard")
	check(not b.disabled and b.text == "Hire 1 · 60", "reserve: the button offers what the gold buys: " + b.text)
	game.state["gold"] = 40
	ts._refresh()
	eq(ts._scroll.find_child("Troop_quay_guard", true, false).state, "short", "40 gold: too little for one")
	b = _hire_button(ts, "quay_guard")
	check(b.disabled and b.text == "Hire 1 · 60", "short: the button is greyed: " + b.text)
	check(_all_text(_troop_card_of(ts, "quay_guard")).contains("20 more gold needed"), "short: the gold still missing")
	_close()

## The recruits come first on the Troops tab, before and after a hire and a
## send. The card that hires every kind follows them. After Hire all, the
## strip shows the hired guards with a green "+8" and the Send button names
## them. The Send button shows its short wait and ignores the second tap of a
## double tap. After the send, a green chip in its place says who joined, the
## strip says that nobody waits, and the army card shows the guards' "+8".
func test_the_recruits_come_first_and_the_strip_sends() -> void:
	_fresh(1500)
	var hero: String = game.state["hero"]["name"]
	var ts := _screen(true)
	ts.show_page("troops")
	var army := int(game.state["army"][0]["count"])
	check(_all_text(_first_in_list(ts)).begins_with("Recruits"), "the recruits come first")
	var hire_all: Control = ts._scroll.find_child("HireAll", true, false)
	var list: Control = _first_in_list(ts).get_parent()
	check(hire_all.get_index() > list.find_child("Recruits", true, false).get_index(), "the hire card follows the recruits")
	check(hire_all.find_child("UseReserve", true, false) == null, "one row when the reserve buys nothing more")
	var tiles := []
	for tile in _tiles(hire_all):
		tiles.append([tile.type_key, tile.count])
	eq(tiles, [["quay_guard", 8]], "the hire card shows who it hires")
	eq(_send(ts).text, "No troops to send", "nobody waits: the Send button says so")
	check(_send(ts).disabled, "and is off")
	await _two_taps(_exact(hire_all, "Hire all 8 · 480"))
	eq(game.state["town"]["garrison"], {"quay_guard": 8}, "the guards wait in the garrison")
	eq(int(game.state["gold"]), 1020, "gold after the hire")
	check(_all_text(_first_in_list(ts)).begins_with("Recruits"), "after the hire, the recruits still come first")
	eq(ts._strip.tiles()[0].badge, "+8", "the strip marks the hired guards")
	var send := _send(ts)
	eq(send.text, "Send 8 to %s" % hero, "the Send button names the guards")
	check(send.disabled, "the Send button waits under the finger")
	send.pressed.emit()
	eq(int(game.state["army"][0]["count"]), army, "the second tap of a double tap sends nobody")
	await game.get_tree().create_timer(0.7).timeout
	check(not send.disabled, "the Send button is ready after the wait")
	send.pressed.emit()
	eq(int(game.state["army"][0]["count"]), army + 8, "eight join the hero")
	check(_all_text(_first_in_list(ts)).begins_with("Recruits"), "after the send, the recruits still come first")
	var chip: Control = ts._strip.find_child("Joined", true, false)
	check(chip != null and _all_text(chip) == "8 joined %s" % hero, "a chip says who joined")
	check(_send(ts) == null, "the chip takes the Send button's place")
	check(_all_text(ts._strip).contains("No troops wait here"), "the strip shows that nobody stayed")
	eq(_army_marks(ts)[0], ["quay_guard", army + 8, "+8"], "the army card shows the guards that joined")
	check(ts._scroll.find_child("HireAll", true, false) == null, "no hire card with nobody to hire")
	ts.show_page("troops")
	check(ts._strip.find_child("Joined", true, false) == null, "a new visit drops the chip")
	eq(_send(ts).text, "No troops to send", "and the Send button is back")
	_close()

## The hire-all card keeps the reserve on its first row, as Hester does. When
## all the gold buys more, a second row with the reserve badge buys that and
## asks before it spends the reserve. Each row's button says how many troops
## it hires.
func test_hire_all_rows_keep_or_use_the_reserve() -> void:
	_fresh(700)
	var ts := _screen(true)
	ts.show_page("troops")
	var card: Control = ts._scroll.find_child("HireAll", true, false)
	var keep: Control = card.find_child("KeepReserve", true, false)
	var use: Control = card.find_child("UseReserve", true, false)
	check(keep != null and use != null, "two rows")
	eq([_tiles(keep)[0].count, _tiles(use)[0].count], [3, 8], "each row shows who it hires")
	check(keep.find_child("ReserveBadge", true, false) == null, "the first row keeps the reserve")
	check(use.find_child("ReserveBadge", true, false) != null, "the second row carries the reserve badge")
	check(_exact(keep, "Hire 3 · 180") != null, "the first row says how many it hires")
	check(_exact(use, "Hire all 8 · 480") != null, "the second row says how many it hires")
	_exact(use, "Hire all 8 · 480").pressed.emit()
	check(ts._dialog != null and _all_text(ts._dialog).contains("uses 280 gold of the reserve"), "the reserve question")
	_exact(ts._dialog, "Keep my reserve").pressed.emit()
	eq(int(game.state["gold"]), 700, "nothing spent after no")
	await _two_taps(_exact(keep, "Hire 3 · 180"))
	check(ts._dialog == null, "no question above the reserve")
	eq(int(game.state["gold"]), 520, "gold after the hire")
	eq(game.state["town"]["garrison"], {"quay_guard": 3}, "three hired")
	_close()

## The Send button says in a few words why nobody can leave: the hero is
## away, the army has seven groups, or nobody waits. The army card's line
## says it in full. A kind that the army lacks joins as a new group, and it
## shows in the army only after the send.
func test_the_send_button_says_why_nobody_leaves() -> void:
	_fresh(1500)
	var hero: String = game.state["hero"]["name"]
	game.state["town"]["garrison"] = {"bell_warden": 2}
	var ts := _screen(false)
	ts.show_page("troops")
	eq(_send(ts).text, "%s is away" % hero, "away: the button says why")
	check(_send(ts).disabled, "away: the Send button is off")
	check(_note(ts).text.contains("must stand at Saltmere's gate or a signal post."), _note(ts).text)
	_close()
	ts = _screen(true)
	ts.show_page("troops")
	eq(_send(ts).text, "Send 2 to %s" % hero, "at the town: the button names the wardens")
	var kinds := []
	for m in _army_marks(ts):
		kinds.append(m[0])
	check(not "bell_warden" in kinds, "no new picture before the send")
	_send(ts).pressed.emit()
	check(["bell_warden", 2, "+2"] in _army_marks(ts), "after the send, a new group with its number")
	_close()
	game.state["army"] = [{"type": "quay_guard", "count": 10}, {"type": "hillrunner", "count": 3},
		{"type": "moth_swarm", "count": 6}, {"type": "quay_guard", "count": 4}, {"type": "hillrunner", "count": 1},
		{"type": "moth_swarm", "count": 2}, {"type": "briar_scout", "count": 1}]
	game.state["town"]["garrison"] = {"bell_warden": 2}
	ts = _screen(true)
	ts.show_page("troops")
	eq(_send(ts).text, "The army is full", "full: the button says why")
	check(_send(ts).disabled, "full: the Send button is off")
	eq(_note(ts).text, "The army has 7 groups. New kinds stay here.", "full: the line says it in full")
	_close()
	game.state["town"]["garrison"] = {}
	ts = _screen(false)
	ts.show_page("troops")
	eq(_send(ts).text, "No troops to send", "empty and away: nobody waits comes first")
	_close()

## A tap on Keep in town keeps the list where it is, so a second tap on the
## same spot changes the same setting. A screen of another width builds the
## troop cards again so they fit their panel.
func test_troops_settings_keep_the_scroll_and_cards_follow_the_width() -> void:
	_fresh(1500)
	var ts := _screen(true, false, 1600, 720)
	ts.show_page("troops")
	for i in range(4):
		await game.get_tree().process_frame
	ts._scroll.scroll_vertical = 100000
	for i in range(3):
		await game.get_tree().process_frame
	check(ts._scroll.scroll_vertical > 0, "the list scrolls")
	var before := _exact(ts, "Half").get_global_rect()
	_exact(ts, "Half").pressed.emit()
	for i in range(4):
		await game.get_tree().process_frame
	eq(game.state["town"]["keep"], "half", "Keep in town is Half")
	check(_exact(ts, "Half").get_global_rect().position.distance_to(before.position) < 1.0, "Half stayed where it was")
	_holder.size = Vector2(1280, 720)
	for i in range(4):
		await game.get_tree().process_frame
	check(ts._panel.get_combined_minimum_size().x <= ts._panel.size.x + 1, "the list fits its panel: %d > %d" % [int(ts._panel.get_combined_minimum_size().x), int(ts._panel.size.x)])
	eq(ts._troops_width, ts._troop_card_width(), "cards built for the new width")
	_close()

## The unit look shows the creature large, in front of its dwelling, with
## the group's count on it and its strengths beside it.
func test_the_unit_look_shows_a_large_picture() -> void:
	for w in [1280, 1600]:
		_fresh()
		var ts := _screen(true, false, w, 720)
		ts.open_unit("quay_guard", 14)
		for i in range(3):
			await game.get_tree().process_frame
		var pic: Control = ts._dialog.find_child("Troop_quay_guard", true, false)
		check(pic != null and pic.size.x >= 240 and pic.size.y >= 180, "%d: the picture is %s" % [w, str(pic.size) if pic != null else "missing"])
		if pic != null:
			eq(pic.ribbon, "14", "%d: the group's count on the picture" % w)
			check(pic.get_parent().get_child(1).find_child("Stats", true, false) != null, "%d: the strengths beside the picture" % w)
		_close()

## After Hire all, the list is built again, so the second tap of a double tap
## can land on a picture of the hero's army. A tap on that picture so soon
## opens nothing, and Keep in town in the strip ignores a tap that soon too.
## After the short wait the same picture opens its look.
func test_a_double_tap_on_hire_all_opens_nothing_after_it() -> void:
	for w in [1280, 1600]:
		_fresh(1500)
		var ts := _screen(true, false, w, 720)
		ts.show_page("troops")
		for i in range(4):
			await game.get_tree().process_frame
		ts._scroll.scroll_vertical = 100000
		for i in range(3):
			await game.get_tree().process_frame
		await _two_taps(_exact(ts, "Hire all 8 · 480"))
		eq(game.state["town"]["garrison"], {"quay_guard": 8}, "%d: hired" % w)
		ts._scroll.scroll_vertical = 100000
		for i in range(3):
			await game.get_tree().process_frame
		var army := _tiles(_army_card(ts).find_child("Army", true, false))
		check(not army.is_empty(), "%d: the army's pictures are on the card" % w)
		var at: Vector2 = army[-1].get_global_rect().get_center()
		check(ts._scroll.get_global_rect().has_point(at), "%d: the picture is in view" % w)
		_push(at, true)
		_push(at, false)
		for i in range(2):
			await game.get_tree().process_frame
		eq(_look(ts), "none", "%d: the second tap opens nothing" % w)
		_exact(ts._strip, "Half").pressed.emit()
		eq(game.state["town"]["keep"], "none", "%d: Keep in town ignores a tap that soon" % w)
		await game.get_tree().create_timer(0.7).timeout
		_push(at, true)
		_push(at, false)
		for i in range(2):
			await game.get_tree().process_frame
		eq(_look(ts), "UnitLook", "%d: after the wait the picture opens its look" % w)
		_close()

## The first enabled Build button inside the visible part of the list.
func _build_button_in_view(ts: Control) -> Button:
	var view: Rect2 = ts._scroll.get_global_rect()
	for n in ts._panel.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with("Build ·") and not b.disabled and view.encloses(b.get_global_rect()):
			return b
	return null

## After a manual build, the list stays where it was and the built card
## says Built where its Build button was. A third tap at once on the same
## spot, as at the end of a quick double tap, builds nothing and arms nothing.
func test_a_tap_at_once_after_a_build_does_nothing() -> void:
	for w in [1600, 1280]:
		_fresh(6000)
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		for i in range(4):
			await game.get_tree().process_frame
		var b := _build_button_in_view(ts)
		check(b != null, "%d: a Build button is in view before the build" % w)
		if b == null:
			_close()
			continue
		var spot := b.get_global_rect().get_center()
		await _two_taps(b)
		var built: int = game.state["town"]["built"].size()
		var gold := int(game.state["gold"])
		for i in range(6):
			await game.get_tree().process_frame
		_push(spot, true)
		_push(spot, false)
		for i in range(2):
			await game.get_tree().process_frame
		eq(game.state["town"]["built"].size(), built, "%d: buildings after a tap at once on the same spot" % w)
		eq(int(game.state["gold"]), gold, "%d: gold after a tap at once on the same spot" % w)
		check(ts.armed() == null, "%d: the tap armed nothing" % w)
		_close()

## The morning switches and the reserve keep their place when a switch
## changes the forecast beside them, so a second tap on the same spot turns
## the same switch back.
func test_steward_switches_stay_in_place() -> void:
	for w in [1280, 1600]:
		_fresh(5120)
		var ts := _screen(true, false, w, 720)
		for title in ["Auto-hire", "Auto-build"]:
			for i in range(4):
				await game.get_tree().process_frame
			var before := _named(ts, title + ": Off").get_global_rect()
			var reserve := _named(ts, "More reserve").get_global_rect()
			_named(ts, title + ": Off").pressed.emit()
			for i in range(4):
				await game.get_tree().process_frame
			var after := _named(ts, title + ": On").get_global_rect()
			check(after.position.distance_to(before.position) < 1.0, "%d: %s moved from %s to %s" % [w, title, before.position, after.position])
			check(_named(ts, "More reserve").get_global_rect().position.distance_to(reserve.position) < 1.0, "%d: the reserve moved after %s" % [w, title])
			_named(ts, title + ": On").pressed.emit()
		_close()

## A swipe that starts on a troop card or a building card scrolls the page:
## a press anywhere on a card but its button reaches the page's scroll
## container. A tap on a picture or a name may open a closer look, but no
## tap on a card spends gold, builds or hires.
func test_a_press_on_a_card_reaches_the_scroll() -> void:
	_fresh(5120)
	var ts := _screen(true, false, 1280, 720)
	var before: String = game.snapshot()
	for page in ["troops", "buildings"]:
		ts.show_page(page)
		for i in range(4):
			await game.get_tree().process_frame
		var got := []
		ts._scroll.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed:
				got.append(e))
		var view: Rect2 = ts._scroll.get_global_rect()
		var cards := 0
		for n in ts._scroll.find_children("*", "PanelContainer", true, false):
			var card := n as PanelContainer
			var top := card.get_parent() is VBoxContainer or card.has_meta("building")
			if not top or not view.encloses(card.get_global_rect()):
				continue
			var buttons := card.find_children("*", "BaseButton", true, false)
			for spot in card.find_children("*", "Control", true, false) + [card]:
				var c := spot as Control
				var at := c.get_global_rect().get_center()
				if not c.is_visible_in_tree() or buttons.any(func(b): return b.get_global_rect().has_point(at)):
					continue
				got.clear()
				var pos: Vector2 = game.get_tree().root.get_final_transform() * at
				for pressed in [true, false]:
					var e := InputEventMouseButton.new()
					e.button_index = MOUSE_BUTTON_LEFT
					e.pressed = pressed
					e.position = pos
					e.global_position = pos
					game.get_tree().root.push_input(e)
				check(got.size() == 1, "%s: a press on the %s in a card stops before the scroll" % [page, c.get_class()])
				if ts._dialog != null:
					check(ts._dialog.get_meta("look", "") in ["CloserLook", "UnitLook"], "%s: a tap opened only a closer look, not %s" % [page, ts._dialog.name])
					ts.handle_back()
					await game.get_tree().process_frame
			cards += 1
		check(cards > 0, "%s: cards in view" % page)
	eq(game.snapshot(), before, "no tap on a card changed the save")
	_close()

# --- Pictures --------------------------------------------------------------

## Every UnitTile under `root` that is visible, as {type: count}.
func _tiles(root: Node) -> Array:
	var out := []
	for n in root.find_children("*", "Control", true, false):
		if n.get_script() == load("res://ui/unit_tile.gd") and (n as Control).is_visible_in_tree():
			out.append(n)
	return out

## Each of the 12 buildings has its own crop of a painting, inside that
## painting, and its card shows it at least 2.5 times the area of the old
## 104 x 78 thumbnail at every screen width.
func test_each_building_has_its_own_picture() -> void:
	var Art: Script = load("res://assets/art/art.gd")
	var seen := {}
	for k in Town.BUILDINGS:
		check(Art.BUILDINGS.has(k), "%s has a picture" % k)
		if not Art.BUILDINGS.has(k):
			continue
		var b: Dictionary = Art.BUILDINGS[k]
		var tex: Texture2D = load("res://assets/art/%s.png" % b["sheet"])
		var r: Rect2 = b["rect"]
		check(Rect2(Vector2.ZERO, tex.get_size()).encloses(r), "%s: crop %s inside %s" % [k, str(r), b["sheet"]])
		check(absf(r.size.x / r.size.y - 1.5) < 0.02, "%s: crop is 3:2" % k)
		var id := "%s %s" % [b["sheet"], str(r)]
		check(not seen.has(id), "%s shares a crop with %s" % [k, seen.get(id, "")])
		seen[id] = k
		check(Art.building(k) != null, "%s: texture" % k)
		if b.has("front"):
			check(Art.troop(b["front"]) != null, "%s: the creature in front exists" % k)
	eq(seen.size(), Town.BUILDINGS.size(), "distinct pictures")
	for w in [1280, 1560, 1600]:
		_fresh(5000)
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		for i in range(3):
			await game.get_tree().process_frame
		for k in Town.BUILDINGS:
			var pic: Control = ts._cards[k].find_child("Picture_" + k, true, false)
			check(pic != null and pic.key == k, "%d: the %s card shows its own picture" % [w, k])
			# A built building has a smaller card, still larger than the
			# old thumbnail.
			var least: float = 104 * 78 if game.state["town"]["built"].has(k) else 2.5 * 104 * 78
			if pic != null:
				check(pic.size.x * pic.size.y >= least, "%d: %s picture is %s" % [w, k, str(pic.size)])
		_close()

## Each benefit row repeats what the rules give: the dwelling's creature and
## weekly growth, the daily income, the spells taught, or the number in the
## building's rule text for the inn, forge, lookout and granary.
func test_each_benefit_row_matches_the_rules() -> void:
	var Info: Script = load("res://ui/town_buildings.gd")
	_fresh(5000)
	var ts := _screen(true)
	ts.show_page("buildings")
	for k in Town.BUILDINGS:
		var b: Dictionary = Town.BUILDINGS[k]
		var info: Dictionary = Info.benefit(k)
		# A built building's small card shows its picture and name. Its
		# closer look shows the benefit row.
		var holder: Control = ts._cards[k]
		if game.state["town"]["built"].has(k):
			ts.open_building(k)
			holder = ts._dialog
		var row: Control = holder.find_child("Benefit", true, false)
		check(row != null, "%s: a benefit row" % k)
		if row == null:
			continue
		var text := _all_text(row)
		if b.has("unit"):
			eq(info["kind"], "unit", k)
			var tile: Control = row.get_node("Unit")
			eq(tile.type_key, b["unit"], "%s: the dwelling shows its creature" % k)
			check(text == "+%d a week" % int(b["growth"]), "%s: %s" % [k, text])
		elif b.has("income"):
			eq(info["kind"], "income", k)
			check(row.get_node_or_null("Coins") != null, "%s: coins" % k)
			check(text == "+%d a day" % int(b["income"]), "%s: %s" % [k, text])
		elif b.has("spells"):
			eq(info["kind"], "spells", k)
			for sp in b["spells"]:
				check(row.find_child("Spell_" + sp, true, false) != null, "%s: the picture of %s" % [k, sp])
				check(text.contains(Creatures.SPELLS[sp]["name"]), "%s: the name of %s" % [k, sp])
		else:
			eq(info["kind"], "icon", k)
			check(row.get_node_or_null("Icon") != null, "%s: an icon" % k)
			check(String(b["text"]).contains(info["number"]), "%s: the rules say %s" % [k, info["number"]])
			check(text.contains(String(info["number"]).trim_prefix("+").get_slice(" ", 0)), "%s: the row shows %s: %s" % [k, info["number"], text])
		if holder == ts._cards[k]:
			check(_all_text(holder).contains(info["line"]), "%s: one short line under the row" % k)
		else:
			ts.handle_back()
	_close()

## The state of each building shows on its picture and card: built, ready,
## too costly with the gold missing, waiting for another building with that
## building's picture and name, or restored by the story.
func test_building_states_show_as_pictures() -> void:
	_fresh(1500)
	var ts := _screen(true)
	ts.show_page("buildings")
	var looks := {"barracks": "built", "hall": "ready", "forge": "short", "stables": "locked", "market": "story"}
	for k in looks:
		var pic: Control = ts._cards[k].find_child("Picture_" + k, true, false)
		eq(pic.state, looks[k], "%s picture" % k)
	check(_all_text(ts._cards["forge"]).contains("100 more gold needed"), _all_text(ts._cards["forge"]))
	check(_button(ts._cards["forge"], "Build · 1600").disabled, "the forge cannot be built yet")
	check(not _button(ts._cards["hall"], "Build · 1500").disabled, "the hall can be built")
	var needs: Control = ts._cards["stables"].find_child("Picture_briar", true, false)
	check(needs != null, "the stables show the picture of the Briar Range")
	check(_all_text(ts._cards["stables"]).contains("Needs the Briar Range"), _all_text(ts._cards["stables"]))
	check(_button(ts._cards["stables"], "Build") == null, "no Build button on a building that waits")
	check(_all_text(ts._cards["barracks"]).contains("Quay Barracks"), "built card names it")
	check(ts._cards["hall"].find_child("Picture_hall", true, false).tag == "Plan suggests", "the plan's next building is tagged")
	_close()

## A tap on a building's picture or name opens the closer look with the
## full explanation and the Build button. The Build button ignores the
## second tap of a double tap, then builds once. A swipe on the picture
## opens nothing. Back and Close close the look.
func test_closer_look_opens_on_tap_and_builds_once() -> void:
	_fresh(3000)
	var ts := _screen(true)
	ts.show_page("buildings")
	var pic: Control = ts._cards["hall"].find_child("Picture_hall", true, false)
	var swipe := [Vector2(20, 20), Vector2(20, 90)]
	for i in range(2):
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = i == 0
		e.position = swipe[i]
		pic._gui_input(e)
	check(ts._dialog == null, "a swipe on the picture opens nothing")
	pic.tapped.emit("hall")
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "CloserLook", "a tap opens the closer look")
	eq(ts._focus, "hall", "the hall's card is framed")
	eq(ts.vista.focus_key, "", "the page covers the painting, so it has no ring")
	var text := _all_text(ts._dialog)
	check(text.contains("Town Hall") and text.contains("250 more gold every morning"), text)
	_exact(ts._dialog, "Build · 1500").pressed.emit()
	check(not game.state["town"]["built"].has("hall"), "the second tap of a double tap builds nothing")
	await game.get_tree().create_timer(0.7).timeout
	_exact(ts._dialog, "Build · 1500").pressed.emit()
	check(game.state["town"]["built"].has("hall"), "the hall is built")
	eq(int(game.state["gold"]), 1500, "gold after one build")
	check(ts._dialog == null, "the look closes after the build")
	var name: Label = ts._cards["inn"].find_child("Name", true, false)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = Vector2(10, 10)
		name.gui_input.emit(e)
	check(ts._dialog != null and _all_text(ts._dialog).contains("Seaside Inn"), "a tap on the name opens its look")
	check(ts.handle_back(), "Back closes the look")
	check(ts._dialog == null, "closed")
	eq(ts.page, "buildings", "Back leaves the page open")
	_close()

## From the closer look, a build that dips into the reserve asks first. Back
## on the question returns to the closer look and spends nothing.
func test_closer_look_reserve_question_returns_to_the_look() -> void:
	_fresh(1200)
	var ts := _screen(true)
	ts.show_page("buildings")
	ts.open_building("inn")
	await game.get_tree().create_timer(0.7).timeout
	_exact(ts._dialog, "Build · 1000").pressed.emit()
	check(_all_text(ts._dialog).contains("Use your reserve?"), "the reserve question")
	check(ts.handle_back(), "Back closes the question")
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "CloserLook", "the closer look is back")
	eq(int(game.state["gold"]), 1200, "nothing spent")
	_close()

## Every unit in town is a picture with a count: each hire card, the army on
## the Troops and Hero pages, and the troops in Saltmere in the strip. A tap on one shows
## its strengths as icons with the numbers from the creature table.
func test_every_unit_row_has_a_picture() -> void:
	_fresh(1500)
	game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 4}
	game.state["town"]["garrison"] = {"quay_guard": 3}
	game.state["army"] = [{"type": "quay_guard", "count": 14}, {"type": "hillrunner", "count": 2}]
	var ts := _screen(true)
	ts.show_page("troops")
	for t in ["quay_guard", "briar_scout"]:
		var pic: Control = ts._scroll.find_child("Troop_" + t, true, false)
		check(pic != null, "%s: the hire card has a picture" % t)
		if pic != null:
			eq(pic.type_key, t, "%s: the card shows its own creature" % t)
			eq(pic.ribbon, "%d ready" % int(game.state["town"]["pool"][t]), "%s: the picture counts who is ready" % t)
	var army: Control = ts._scroll.find_child("Army", true, false)
	var seen := []
	for tile in _tiles(army):
		seen.append([tile.type_key, tile.count])
	eq(seen, [["quay_guard", 14], ["hillrunner", 2]], "the army on the troops page")
	eq(_strip_counts(ts), ["quay_guard:3"], "the guards in Saltmere show as a picture in the strip")
	ts.show_page("hero")
	army = ts._scroll.find_child("Army", true, false)
	seen = []
	for tile in _tiles(army):
		seen.append([tile.type_key, tile.count])
	eq(seen, [["quay_guard", 14], ["hillrunner", 2]], "the army on the hero page")
	_tiles(army)[1].tapped.emit("hillrunner")
	check(ts._dialog != null and ts._dialog.get_meta("look", "") == "UnitLook", "a tap shows the strengths")
	var info := Creatures.t("hillrunner")
	var grid: Control = ts._dialog.find_child("Stats", true, false)
	var stats := {}
	for cell in grid.get_children():
		stats[cell.get_meta("stat")] = _all_text(cell)
	check(stats["health"].begins_with(str(info["hp"])), "health %s" % stats["health"])
	check(stats["attack"].begins_with(str(info["atk"])), "attack %s" % stats["attack"])
	check(stats["defence"].begins_with(str(info["def"])), "defence %s" % stats["defence"])
	check(stats["speed"].begins_with(str(info["speed"])), "speed %s" % stats["speed"])
	check(stats["damage"].begins_with("%d–%d" % [int(info["dmin"]), int(info["dmax"])]), "damage %s" % stats["damage"])
	check(stats.has("melee"), "a rider fights close")
	check(_all_text(ts._dialog).contains("2 Hillrunners"), "the look names the group")
	check(ts.handle_back(), "Back closes it")
	eq(ts.page, "hero", "and keeps the hero page")
	_close()

## The steward shows the next building as its picture, in manual mode as the
## plan's suggestion and with Auto-build on as the next purchase. A planned
## hire shows the creature's picture.
func test_steward_rows_show_pictures() -> void:
	_fresh(1500)
	var ts := _screen(true)
	check(ts._panel.find_child("Picture_hall", true, false) != null, "the plan's next building as a picture")
	_close()
	_fresh(2600)
	_opt_in()
	ts = _screen(true)
	var pics := []
	for n in ts._panel.find_children("Picture_*", "Control", true, false):
		pics.append(n.key)
	check(not pics.is_empty() and pics[0] == Forecast.outlook(game.state)["forecast"][0]["built"][0], "the first planned building: %s" % str(pics))
	var units := []
	for tile in _tiles(ts._panel):
		units.append(tile.type_key)
	check("quay_guard" in units, "the planned hire shows its creature: %s" % str(units))
	_close()

## At both phones and the desktop, nothing on the picture pages or in the
## closer looks is clipped or pushed off screen, and the cards do not overlap.
func test_picture_pages_fit_at_every_size() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(1500)
		game.state["army"] = [{"type": "quay_guard", "count": 14}, {"type": "briar_scout", "count": 7},
			{"type": "hillrunner", "count": 2}, {"type": "bell_warden", "count": 1}, {"type": "moth_swarm", "count": 9}]
		var ts := _screen(true, false, w, 720)
		var screen := Rect2(0, 0, w, 720)
		for step in ["buildings", "look_ready", "look_locked", "unit", "troops", "hero"]:
			match step:
				"buildings", "troops", "hero": ts.show_page(step)
				"look_ready": ts.open_building("hall")
				"look_locked": ts.open_building("belltower")
				"unit": ts.open_unit("briar_scout", 7)
			for i in range(4):
				await game.get_tree().process_frame
			var root: Node = ts._dialog if step.begins_with("look") or step == "unit" else ts._panel
			if root == ts._dialog:
				var box: Control = ts._dialog.get_child(1).get_child(0)
				check(screen.encloses(box.get_global_rect()), "%d %s: inside the screen %s" % [w, step, str(box.get_global_rect())])
			else:
				check(absf(ts._panel.size.x - (w - 32)) < 1.0, "%d %s: the page spans the screen: %d" % [w, step, int(ts._panel.size.x)])
				check(ts._panel.get_combined_minimum_size().x <= ts._panel.size.x + 1, "%d %s: the page is wider than its panel" % [w, step])
			for n in root.find_children("*", "Button", true, false):
				var b := n as Button
				if not b.is_visible_in_tree():
					continue
				var r := b.get_global_rect()
				check(b.get_combined_minimum_size().x <= b.size.x + 1, "%d %s: button '%s' clipped" % [w, step, b.text])
				check(r.position.x >= 0 and r.end.x <= w, "%d %s: button '%s' off screen" % [w, step, b.text])
			for n in root.find_children("*", "Label", true, false):
				var l := n as Label
				if l.is_visible_in_tree() and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
					check(l.get_minimum_size().x <= l.size.x + 1, "%d %s: label '%s' clipped" % [w, step, l.text])
			if step == "buildings":
				var rects := []
				for k in ts._cards:
					rects.append(ts._cards[k].get_global_rect())
				for i in range(rects.size()):
					for j in range(i + 1, rects.size()):
						check(not rects[i].grow(-1).intersects(rects[j].grow(-1)), "%d: cards %d and %d overlap" % [w, i, j])
			if root == ts._dialog:
				ts.handle_back()
		_close()

## The building cards take their width from the screen. When the screen
## narrows, the list is built again, so it never grows wider than its panel,
## and the ringed building keeps its gold frame.
func test_building_cards_follow_a_new_screen_width() -> void:
	_fresh(1500)
	var ts := _screen(true, false, 1600, 720)
	ts.show_page("buildings")
	ts.focus_building("hall")
	_holder.size = Vector2(1280, 720)
	for i in range(4):
		await game.get_tree().process_frame
	check(ts._panel.get_combined_minimum_size().x <= ts._panel.size.x + 1, "the list fits its panel: %d > %d" % [int(ts._panel.get_combined_minimum_size().x), int(ts._panel.size.x)])
	eq(ts._cards_width, ts._card_width(), "cards built for the new width")
	var box: StyleBoxFlat = ts._cards["hall"].get_theme_stylebox("panel")
	eq(box.border_color, UI.GOLD, "the ringed building keeps its frame")
	_close()

# --- Touch, taps and swipes ------------------------------------------------

## A press or release at a screen position, through the viewport, as a
## finger or the mouse would send it.
func _push(at: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	var pos: Vector2 = game.get_tree().root.get_final_transform() * at
	e.position = pos
	e.global_position = pos
	game.get_tree().root.push_input(e)

func _tap_on(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	_push(at, true)
	_push(at, false)
	for i in range(2):
		await game.get_tree().process_frame

## A swipe as a touch screen makes it. The finger goes down on `c`, then the
## list moves with the finger and tells its children that a scroll began,
## then the finger lifts where it now is. The control under the finger moved
## with the list, so the release is close to the press in its own coordinates.
func _swipe_from(ts: Control, c: Control, dy: float) -> void:
	var at := c.get_global_rect().get_center()
	_push(at, true)
	await game.get_tree().process_frame
	ts._scroll.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
	ts._scroll.scroll_started.emit()
	ts._scroll.scroll_vertical += int(-dy)
	for i in range(2):
		await game.get_tree().process_frame
	_push(at + Vector2(0, dy), false)

## The look the open dialog shows: CloserLook, UnitLook or none.
func _look(ts: Control) -> String:
	return "none" if ts._dialog == null else String(ts._dialog.get_meta("look", ts._dialog.name))

## A swipe that starts on a building picture, a building's name, a card's
## benefit row, a troop picture or a troop's name scrolls the list and opens
## nothing. The list
## stays where the finger left it.
func test_a_swipe_opens_nothing_and_keeps_the_scroll() -> void:
	for w in [1280, 1600]:
		_fresh(1500)
		game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 4}
		var ts := _screen(true, false, w, 720)
		var spots := [["buildings", func(): return ts._cards["hall"].find_child("Picture_hall", true, false)],
			["buildings", func(): return ts._cards["hall"].find_child("Name", true, false)],
			["buildings", func(): return ts._cards["inn"].find_child("Benefit", true, false)],
			["troops", func(): return ts._scroll.find_child("Troop_quay_guard", true, false)],
			["troops", func(): return ts._scroll.find_child("Troop_quay_guard", true, false).get_parent().get_node("Name")]]
		for spot in spots:
			ts.show_page(spot[0])
			for i in range(4):
				await game.get_tree().process_frame
			var c: Control = spot[1].call()
			await _swipe_from(ts, c, -120)
			var moved: int = ts._scroll.scroll_vertical
			for i in range(6):
				await game.get_tree().process_frame
			eq(_look(ts), "none", "%d: a swipe from the %s on %s opens nothing" % [w, c.name, spot[0]])
			check(moved > 0, "%d: the list scrolled from the %s: %d" % [w, c.name, moved])
			eq(ts._scroll.scroll_vertical, moved, "%d: the list stays where the swipe from the %s left it" % [w, c.name])
			if ts._dialog != null:
				ts.handle_back()
			# A tap on the same control still works after the swipe. The list
			# is shorter than the page under the garrison strip, so it scrolls
			# the control into view first.
			ts._scroll.scroll_vertical = 0
			for i in range(3):
				await game.get_tree().process_frame
			ts._scroll.ensure_control_visible(c)
			for i in range(3):
				await game.get_tree().process_frame
			if c.name != "Benefit":
				await _tap_on(c)
				check(_look(ts) != "none", "%d: a tap on the %s after a swipe opens its look" % [w, c.name])
				ts.handle_back()
		_close()

## A tap on the small picture of a needed building opens that building's
## look and frames that building's card, not the card's own building.
func test_a_needs_picture_marks_the_needed_building() -> void:
	_fresh(1500)
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("buildings")
	for i in range(3):
		await game.get_tree().process_frame
	ts._scroll.ensure_control_visible(ts._cards["stables"])
	for i in range(3):
		await game.get_tree().process_frame
	var chip: Control = ts._cards["stables"].find_child("Picture_briar", true, false)
	await _tap_on(chip)
	check(_all_text(ts._dialog).contains("Briar Range") if ts._dialog != null else false, "the Briar Range look opens")
	eq(ts._focus, "briar", "the Briar Range is marked")
	eq(ts.vista.focus_key, "", "the covered painting has no ring")
	_close()

## On a locked troop card, "Needs the" and the dwelling's name stay on one
## line at each landscape size, in the words of the Buildings tab. The row
## stays inside its card and keeps a picture of the dwelling.
func test_each_needs_line_fits_one_line_at_every_width() -> void:
	var want := {"briar_scout": "Needs the Briar Range", "hillrunner": "Needs the Hill Stables", "bell_warden": "Needs the Bell Tower"}
	for w in [1600, 1560, 1280]:
		_fresh(1500)
		for b in ["briar", "stables", "belltower"]:
			game.state["town"]["built"].erase(b)
		var ts := _screen(true, false, w)
		ts.show_page("troops")
		for i in range(3):
			await game.get_tree().process_frame
		for t in want:
			var card: Control = _troop_card_of(ts, t)
			var row: Control = card.find_child("Needs", true, false) if card != null else null
			check(row != null, "%d: %s has a Needs row" % [w, t])
			if row == null:
				continue
			var words: Array = row.find_children("*", "Label", true, false).filter(func(l): return l.text == want[t])
			check(words.size() == 1, "%d: %s says '%s'" % [w, t, want[t]])
			if words.size() == 1:
				eq(words[0].get_line_count(), 1, "%d: '%s' takes one line" % [w, want[t]])
			check(card.get_global_rect().encloses(row.get_global_rect()), "%d: the %s row stays in its card" % [w, t])
			var pic: Control = row.get_child(0)
			check(pic.size.x >= TownScreen.get_script_constant_map()["NEEDS_PICTURE_MIN"] - 0.5, "%d: %s keeps its dwelling picture" % [w, t])
		_close()

## In a closer look, a tap on the words of a "Needs the" row opens the needed
## building's look, as a tap on its picture does. Each tap opens one look.
func test_a_tap_on_the_needs_words_in_a_closer_look_opens_the_needed_building() -> void:
	_fresh(1500)
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("buildings")
	for i in range(3):
		await game.get_tree().process_frame
	for part in ["words", "picture"]:
		ts.open_building("stables")
		for i in range(3):
			await game.get_tree().process_frame
		var first: Control = ts._dialog
		var target: Control = first.find_child("Picture_briar", true, false)
		if part == "words":
			for n in first.find_children("*", "Label", true, false):
				if (n as Label).text.begins_with("Needs the Briar Range"):
					target = n
		check(target != null, "the closer look has the %s of the needs row" % part)
		await _tap_on(target)
		check(ts._dialog != null and ts._dialog != first, "a tap on the %s opens a new look" % part)
		check(_all_text(ts._dialog).contains("Briar Range") and not _all_text(ts._dialog).contains("Needs the Briar Range"),
			"a tap on the %s opens the Briar Range look" % part)
		eq(ts._focus, "briar", "a tap on the %s marks the Briar Range" % part)
		eq(ts.get_children().filter(func(n): return n is Control and String(n.get_meta("look", "")) == "CloserLook" and not n.is_queued_for_deletion()).size(),
			1, "a tap on the %s leaves one closer look" % part)
		ts.handle_back()
		ts._close_dialog()
	_close()

## A tap on a card outside its pictures and buttons frames the card in gold
## and leaves the list where it is. The page covers the painting, so the
## painting gets no ring.
func test_a_tap_on_a_card_frames_it_without_moving_the_list() -> void:
	_fresh(1500)
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("buildings")
	for i in range(4):
		await game.get_tree().process_frame
	# The inn's card starts just above the view, so a scroll to show it
	# whole would move the list.
	var card: Control = ts._cards["inn"]
	var list: Control = ts._scroll.get_child(0)
	var top := int(card.get_global_rect().position.y - list.get_global_rect().position.y) + 30
	ts._scroll.scroll_vertical = top
	for i in range(3):
		await game.get_tree().process_frame
	check(card.get_global_rect().position.y < ts._scroll.get_global_rect().position.y, "the inn's card starts above the view")
	if true:
		var row: Control = card.find_child("Benefit", true, false)
		await _tap_on(row)
		for i in range(4):
			await game.get_tree().process_frame
		eq(ts._focus, card.get_meta("building"), "the tapped card is framed")
		eq(ts.vista.focus_key, "", "the covered painting has no ring")
		eq(ts._scroll.scroll_vertical, top, "the list did not jump")
	_close()

## The look of a building that waits for one building says it needs it, in
## the singular. The Bell Tower waits only for the Hill Stables.
func test_a_locked_look_counts_the_buildings_it_needs() -> void:
	_fresh(1500)
	var ts := _screen(true)
	ts.open_building("belltower")
	var text := _all_text(ts._dialog)
	check(text.contains("Build the building it needs first."), text)
	check(not text.contains("Build the buildings it needs first."), "the Bell Tower needs only the Hill Stables: " + text)
	game.state["town"]["built"]["stables"] = true
	ts.open_building("belltower")
	text = _all_text(ts._dialog)
	check(not text.contains("it needs first."), "with the Hill Stables the Bell Tower is not locked: " + text)
	_close()

## The count band on a unit picture always fits: a long count in the small
## picker tile drops the word, and big counts stay exact.
func test_unit_counts_fit_their_band_and_stay_exact() -> void:
	var Tile: Script = load("res://ui/unit_tile.gd")
	_fresh()
	var ts := _screen(true)
	for c in [[84, 1234, "1234 ready", "1234"], [104, 8, "8 ready", "8 ready"], [92, 1049, "", "1049"], [92, 15100, "", "15100"], [56, 2500, "", "2500"]]:
		var tile: Control = Tile.new("quay_guard", c[1], c[0])
		tile.band_text = c[2]
		ts.add_child(tile)
		await game.get_tree().process_frame
		var fit: Array = tile.band_fit()
		var width: float = tile.get_theme_default_font().get_string_size(fit[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fit[1]).x
		check(width <= tile.size.x - 6.0, "%d px tile: '%s' at %d px is %d wide" % [c[0], fit[0], fit[1], int(width)])
		eq(fit[0], c[3], "%d px tile with %d" % [c[0], c[1]])
		check(fit[1] >= 14, "the band text stays readable: %d px" % fit[1])
		tile.free()
	_close()

## The Build button in a closer look shows that it waits: it is greyed for
## the moment after the look opens, then it builds.
func test_the_look_build_button_shows_its_short_wait() -> void:
	_fresh(5000)
	var ts := _screen(true)
	ts.show_page("buildings")
	ts.open_building("lookout")
	var b := _button(ts._dialog, "Build")
	check(b != null and b.disabled, "greyed at first")
	await game.get_tree().create_timer(0.7).timeout
	check(is_instance_valid(b) and not b.disabled, "ready after the wait")
	b.pressed.emit()
	check(game.state["town"]["built"].has("lookout"), "it builds")
	# A building the player cannot afford keeps a grey button.
	game.state["gold"] = 0
	ts.open_building("inn")
	await game.get_tree().create_timer(0.7).timeout
	var c := _button(ts._dialog, "Build")
	check(c != null and c.disabled, "a building with too little gold stays greyed")
	_close()

## A look opened from the steward page rings the building in the painting
## only while the look is open, and a build from it leaves no ring behind. On
## the Buildings page a build frames the new building's card, and the
## painting under the page gets no ring.
func test_a_steward_look_leaves_no_ring() -> void:
	_fresh(5000)
	var ts := _screen(true)
	var thumb: Control = ts._panel.find_child("Picture_hall", true, false)
	thumb.tapped.emit("hall")
	eq(ts.vista.focus_key, "hall", "ringed while the look is open")
	ts.handle_back()
	eq(ts.vista.focus_key, "", "no ring after Back")
	thumb = ts._panel.find_child("Picture_hall", true, false)
	thumb.tapped.emit("hall")
	_exact(ts._dialog, "Close").pressed.emit()
	eq(ts.vista.focus_key, "", "no ring after Close")
	thumb = ts._panel.find_child("Picture_hall", true, false)
	thumb.tapped.emit("hall")
	await game.get_tree().create_timer(0.7).timeout
	_button(ts._dialog, "Build").pressed.emit()
	check(game.state["town"]["built"].has("hall"), "built from the steward page")
	eq(ts.vista.focus_key, "", "no ring after a build from the steward page")
	ts.show_page("buildings")
	ts.open_building("inn")
	await game.get_tree().create_timer(0.7).timeout
	_button(ts._dialog, "Build").pressed.emit()
	eq(ts._focus, "inn", "a build on the buildings page frames the new building")
	eq(ts.vista.focus_key, "", "the covered painting has no ring")
	_close()

## The creature in a building's look opens its strengths, and Back or Close
## there returns to the building's look.
func test_the_unit_look_returns_to_the_building_look() -> void:
	for way in ["back", "close"]:
		_fresh(1500)
		var ts := _screen(true)
		ts.show_page("buildings")
		ts.open_building("briar")
		var tile: Control = ts._dialog.find_child("Benefit", true, false).get_node("Unit")
		tile.tapped.emit("briar_scout")
		eq(_look(ts), "UnitLook", "%s: the archer's strengths" % way)
		if way == "back":
			check(ts.handle_back(), "Back stays in the town")
		else:
			_exact(ts._dialog, "Close").pressed.emit()
		eq(_look(ts), "CloserLook", "%s: the Briar Range look is back" % way)
		check(_all_text(ts._dialog).contains("Briar Range"), "%s: it is the same building" % way)
		ts.handle_back()
		eq(_look(ts), "none", "%s: Back on the look closes it" % way)
		_close()

## The next building on the steward page is one card and one tap target, so
## a finger that hits its name opens the look too. Its picture is large.
func test_steward_rows_are_whole_tap_targets() -> void:
	for w in [1280, 1600]:
		_fresh(1500)
		var ts := _screen(true, false, w, 720)
		for i in range(4):
			await game.get_tree().process_frame
		var thumb: Control = ts._panel.find_child("Picture_hall", true, false)
		var card: Control = ts._panel.find_child("NextBuilding", true, false)
		check(card.is_ancestor_of(thumb), "%d: the picture is on the card" % w)
		check(card.size.y >= 56 and card.size.x >= 200, "%d: the card is %s" % [w, str(card.size)])
		check(thumb.size.x >= 240 and thumb.size.y >= 120, "%d: the picture is %s" % [w, str(thumb.size)])
		var words: Control = null
		for n in card.find_children("*", "Label", true, false):
			if n.text == "Town Hall":
				words = n
		await _tap_on(words)
		eq(_look(ts), "CloserLook", "%d: a tap on the name opens the look" % w)
		ts.handle_back()
		_close()

## The visible button under `root` that a screen reader names `spoken`. The
## steward's cards are buttons without text, so tests find them by this name.
func _named(root: Node, spoken: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.accessibility_name == spoken:
			return b
	return null

## The steward states a player meets, for the checks that run in each.
const STEWARD_STATES := ["day one", "little gold", "all jobs", "all built", "hire and homes", "materials"]

## Sets up the save for one of STEWARD_STATES.
func _steward_state(s: String) -> void:
	match s:
		"day one":
			_fresh(1500)
		"little gold":
			_fresh(300)
		"all jobs":
			# Hester's next building is the Harbour Granary. With the Briar
			# Range next, the page is 3 px wider than its panel at 1280 px.
			_fresh(1200)
			game.state["day"] = 9
			game.state["town"]["last_day"] = 9
			for k in ["hall", "market", "inn", "briar", "stables"]:
				Town.restore(game.state["town"], k)
			game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 6, "hillrunner": 4, "bell_warden": 2}
			for job in ["auto_build", "auto_recruit", "auto_send"]:
				game.state["town"][job] = true
		"all built":
			_fresh(4200)
			for k in Town.BUILDINGS:
				Town.restore(game.state["town"], k)
			game.set_flag("ferryman")
			game.state["homes"] = {"candle_steps": true}
			_opt_in()
		"hire and homes":
			# Building by hand with too little gold, Auto-hire on and the
			# homes counted: the fullest left column a player meets.
			_fresh(1200)
			game.state["day"] = 9
			game.state["town"]["last_day"] = 9
			for k in ["hall", "market", "inn"]:
				Town.restore(game.state["town"], k)
			game.set_flag("ferryman")
			game.state["homes"] = {"candle_steps": true}
			game.state["town"]["auto_recruit"] = true
		"materials":
			# Hester on the Defence plan, short of stone, keeping bell bronze.
			_fresh(3000)
			game.state["town"]["plan"] = "defence"
			game.state["town"]["built"]["briar"] = true
			game.state["town"]["built"]["stables"] = true
			game.state["stock"] = {"timber": 5, "stone": 0, "bronze": 3}
			_opt_in()

## The steward page shows no paragraph: every label is one line of at most
## STEWARD_TEXT_MAX characters, and so is every tag on a picture. The longer
## words are one tap away in the help panel. This holds in every state at
## both phones and the desktop.
func test_steward_text_is_short_and_one_line() -> void:
	var cap: int = TownScreen.get_script_constant_map()["STEWARD_TEXT_MAX"]
	for w in [1280, 1560, 1600]:
		for s in STEWARD_STATES:
			_steward_state(s)
			var ts := _screen(true, false, w, 720)
			for i in range(3):
				await game.get_tree().process_frame
			check(ts._panel.find_children("*", "RichTextLabel", true, false).is_empty(), "%d %s: no rich text" % [w, s])
			var labels := 0
			for n in ts._panel.find_children("*", "Label", true, false):
				var l := n as Label
				if not l.is_visible_in_tree() or ts._nav.is_ancestor_of(l):
					continue
				labels += 1
				check(l.text.length() <= cap, "%d %s: '%s' is longer than %d" % [w, s, l.text, cap])
				check(l.autowrap_mode == TextServer.AUTOWRAP_OFF and l.get_line_count() == 1, "%d %s: '%s' is one line" % [w, s, l.text])
				check(l.get_minimum_size().x <= l.size.x + 1, "%d %s: '%s' is clipped" % [w, s, l.text])
			check(labels <= 24, "%d %s: %d labels" % [w, s, labels])
			for p in ts._panel.find_children("Picture_*", "Control", true, false):
				check(p.tag.length() <= cap, "%d %s: tag '%s'" % [w, s, p.tag])
			_close()

## Each plan is a card with a picture and two words. A tap chooses it, saves,
## and moves the gold frame to it. A plan never turns on a job.
func test_steward_plan_cards_choose_the_plan() -> void:
	_fresh()
	var ts := _screen()
	var town: Dictionary = game.state["town"]
	for key in ["magic", "defence", "growth"]:
		var name: String = Town.PLANS[key]["name"]
		_named(ts, name).pressed.emit()
		eq(town["plan"], key, "the plan after a tap on " + name)
		for k in Town.PLANS:
			var card := _named(ts, Town.PLANS[k]["name"])
			check(card.find_child("PlanPicture_" + k, true, false) != null, k + " has its picture")
			check(_all_text(card).contains(Town.PLANS[k]["name"]), k + " has its name")
			var frame: StyleBoxFlat = card.get_theme_stylebox("normal")
			eq(frame.border_color == UI.GOLD, k == key, "%s: gold frame on %s" % [name, k])
	eq([town["auto_build"], town["auto_recruit"], town["auto_send"]], [false, false, false], "no job turned on")
	_close()

## Each job is a switch card. A tap turns its own job on and no other, and a
## second tap turns it off. The switch reads On or Off, and an adventure
## starts with all three off.
func test_steward_job_cards_switch_one_job_each() -> void:
	_fresh()
	var ts := _screen()
	var town: Dictionary = game.state["town"]
	var names := {"auto_build": "Auto-build", "auto_recruit": "Auto-hire", "auto_send": "Auto-send"}
	for key in names:
		eq(town.get(key, false), false, key + " starts off")
		_named(ts, names[key] + ": Off").pressed.emit()
		for other in names:
			eq(town.get(other, false), other == key, "%s on: %s" % [key, other])
		var card := _named(ts, names[key] + ": On")
		check(card != null and card.find_child("Pill", true, false).on, key + ": the switch reads On")
		check(card.get_combined_minimum_size().y >= UI.TOUCH, key + ": the card is a touch target")
		card.pressed.emit()
		eq(town[key], false, key + " off again")
		check(_named(ts, names[key] + ": Off") != null, key + ": the switch reads Off")
	_close()

## The reserve is a coin and a number between minus and plus. They step
## through the reserves the rules allow and stop at each end. A reserve
## between two steps, from an older save, steps to its neighbours.
func test_steward_reserve_steps_up_and_down() -> void:
	_fresh()
	var ts := _screen()
	var town: Dictionary = game.state["town"]
	eq(_all_text(ts._panel.find_child("Reserve", true, false)), "500", "the reserve shows 500")
	_named(ts, "Less reserve").pressed.emit()
	eq(int(town["reserve"]), 0, "down to 0")
	check(_named(ts, "Less reserve").disabled, "no step below 0")
	for want in [500, 1000, 2000]:
		_named(ts, "More reserve").pressed.emit()
		eq(int(town["reserve"]), want, "up to %d" % want)
	check(_named(ts, "More reserve").disabled, "no step above 2000")
	eq(_all_text(ts._panel.find_child("Reserve", true, false)), "2000", "the reserve shows 2000")
	town["reserve"] = 750
	ts._refresh()
	_named(ts, "More reserve").pressed.emit()
	eq(int(town["reserve"]), 1000, "750 steps up to 1000")
	town["reserve"] = 750
	ts._refresh()
	_named(ts, "Less reserve").pressed.emit()
	eq(int(town["reserve"]), 500, "750 steps down to 500")
	_close()

## The "?" and Hester's portrait open the help panel. It holds the longer
## words the page left out: Hester's forecast, the plan's reason, what each
## job does and the reserve. A picture in it opens its closer look, and Back
## there returns to the help. Back on the help closes it and keeps the page.
func test_steward_help_holds_the_long_words() -> void:
	_fresh(2600)
	_opt_in()
	var ts := _screen(true)
	var out: Dictionary = Forecast.outlook(game.state)
	_named(ts, "Steward help").pressed.emit()
	eq(_look(ts), "StewardHelp", "the help panel opens")
	var text := _all_text(ts._dialog)
	for want in [ts.steward_head(out)[0], ts.steward_line(out), Town.PLANS["growth"]["why"],
			"Auto-build is on.", "Auto-hire is on.", "Auto-send is off. Troops stay in town until you send them.",
			"Hester never spends the 500 gold reserve.", "Upcoming spending"]:
		check(text.contains(want), "the help says: " + want)
	var area := _holder.get_global_rect()
	check(area.encloses(ts._dialog.get_child(1).get_child(0).get_global_rect()), "the help fits the screen")
	ts._dialog.find_child("Picture_hall", true, false).tapped.emit("hall")
	eq(_look(ts), "CloserLook", "a picture in the help opens its look")
	check(ts.handle_back(), "Back stays in the town")
	eq(_look(ts), "StewardHelp", "Back returns to the help")
	check(ts.handle_back(), "Back closes the help")
	eq(_look(ts), "none", "the help is closed")
	eq(ts.page, "steward", "the page stays")
	# The closed panel leaves the screen at the end of the frame.
	await game.get_tree().process_frame
	await _tap_on(ts._panel.find_child("Hester", true, false))
	eq(_look(ts), "StewardHelp", "a tap on Hester opens the help")
	_exact(ts._dialog, "Close").pressed.emit()
	eq(_look(ts), "none", "Close closes the help")
	_close()

## The next purchase follows the jobs. By hand: the plan's next building with
## the words of the pin, and the gold it still needs or that it uses the
## reserve. With Auto-build: the building Hester buys, tagged with its day,
## or "Not in 14 days" when the forecast never affords it. With Auto-hire:
## the recruits as pictures with counts, or "Nothing to hire yet". A finished
## plan shows the Built ribbon.
func test_steward_next_purchase_follows_the_jobs() -> void:
	# The case, the gold, Auto-build, the reserve, the tag and the note.
	var cases := [
		["little gold", 300, false, 500, "Plan suggests", "1200 more gold needed"],
		["uses reserve", 1500, false, 500, "Plan suggests", "Uses reserve"],
		["auto-build", 2600, true, 500, "Tomorrow", ""],
		["auto-build later", 2600, true, 100000, "Not in 14 days", ""],
	]
	for c in cases:
		_fresh(c[1])
		game.state["town"]["auto_build"] = c[2]
		game.state["town"]["reserve"] = c[3]
		var ts := _screen()
		var card: Control = ts._panel.find_child("NextBuilding", true, false)
		eq(card.get_meta("building"), "hall", c[0] + ": the next building")
		eq(card.find_child("Picture_hall", true, false).tag, c[4], c[0] + ": the tag")
		var note: Node = card.find_child("Note", true, false)
		eq(_all_text(note) if note != null else "", c[5], c[0] + ": the note")
		check(ts._panel.find_child("NextHire", true, false) == null, c[0] + ": no hire card without Auto-hire")
		_close()
	_fresh(0)
	game.state["town"]["auto_recruit"] = true
	game.state["town"]["pool"] = {}
	game.state["town"]["reserve"] = 100000
	var ts := _screen()
	check(ts._panel.find_child("NothingToHire", true, false) != null, "nothing to hire")
	_close()
	_fresh(5000)
	game.state["town"]["auto_recruit"] = true
	game.state["town"]["pool"] = {"quay_guard": 2, "briar_scout": 2, "hillrunner": 2, "bell_warden": 2}
	# Hillrunners and Bell Wardens cost bell bronze too.
	game.state["stock"] = {"timber": 9, "stone": 9, "bronze": 9}
	ts = _screen()
	var hire: Control = ts._panel.find_child("NextHire", true, false)
	eq(_tiles(hire).size(), 3, "at most three kinds as pictures")
	check(_all_text(hire).contains("+1"), "the fourth kind is counted")
	_tiles(hire)[0].tapped.emit(_tiles(hire)[0].type_key)
	eq(_look(ts), "UnitLook", "a recruit's picture shows its strengths")
	ts.handle_back()
	_close()
	_fresh(5000)
	for k in Town.BUILDINGS:
		Town.restore(game.state["town"], k)
	ts = _screen()
	var done: Control = ts._panel.find_child("PlanComplete", true, false)
	check(done != null and ts._panel.find_child("NextBuilding", true, false) == null, "the finished plan")
	var pic: Control = done.find_children("Picture_*", "Control", true, false)[0]
	eq(pic.state, "built", "the Built ribbon")
	# The count of the plan's buildings carries a tick, not the hammer that
	# means "you can build this" on a building's picture.
	var marks := []
	for n in done.find_children("*", "Control", true, false):
		if n.get_script() == load("res://ui/town_icon.gd"):
			marks.append(n.kind)
	eq(marks, ["done"], "the finished plan is marked done")
	_close()

## The next building's card shows what the building gives as a picture and a
## number, the same row as its card on the Buildings page: coins and the
## daily gold, a recruit and the weekly growth, or the spells it teaches.
func test_steward_next_building_shows_its_benefit() -> void:
	var Info: Script = load("res://ui/town_buildings.gd")
	# The plan, what stands already, and the building the card shows.
	for c in [["growth", [], "hall"], ["defence", ["hall"], "briar"], ["magic", ["hall"], "study"]]:
		_fresh(1500)
		game.state["town"]["plan"] = c[0]
		for k in c[1]:
			Town.restore(game.state["town"], k)
		var ts := _screen(true, false, 1280, 720)
		var card: Control = ts._panel.find_child("NextBuilding", true, false)
		eq(card.get_meta("building"), c[2], "%s: the next building" % c[0])
		var row: Control = card.find_child("Benefit", true, false)
		check(row != null, "%s: the card has a benefit row" % c[0])
		if row == null:
			_close()
			continue
		var info: Dictionary = Info.benefit(c[2])
		eq(row.get_meta("kind"), info["kind"], "%s: the same kind of picture as the Buildings page" % c[0])
		match info["kind"]:
			"spells":
				for sp in info["spells"]:
					check(row.find_child("Spell_" + sp, true, false) != null, "%s: the picture of %s" % [c[0], sp])
			_:
				eq(row.get_node("Value").text, info["value"], "%s: the number" % c[0])
		# The small pictures in the row are not touch targets of their own: a
		# tap on one opens the building's closer look, as a tap anywhere on
		# the card does.
		for i in range(3):
			await game.get_tree().process_frame
		var pic: Control = row.get_child(0)
		await _tap_on(pic)
		eq(_look(ts), "CloserLook", "%s: a tap on the small picture opens the building" % c[0])
		_close()

## At both phones and the desktop, in every state, the steward page stays in
## the screen, every control is a touch target, and no two controls or cards
## overlap.
func test_steward_controls_fit_and_never_overlap() -> void:
	for w in [1280, 1560, 1600]:
		for s in STEWARD_STATES:
			_steward_state(s)
			var ts := _screen(true, false, w, 720)
			for i in range(3):
				await game.get_tree().process_frame
			var screen := Rect2(0, 0, w, 720)
			check(screen.encloses(ts._panel.get_global_rect()), "%d %s: the panel is in the screen" % [w, s])
			check(ts._panel.get_combined_minimum_size().x <= ts._panel.size.x + 1, "%d %s: the page fits its panel" % [w, s])
			check(ts._panel.size.x <= clampf(w * 0.5, 720.0, 780.0) + 1, "%d %s: the page does not widen its panel: %d" % [w, s, int(ts._panel.size.x)])
			var rects := []
			for n in ts._panel.find_children("*", "Button", true, false):
				var b := n as Button
				if not b.is_visible_in_tree() or ts._nav.is_ancestor_of(b):
					continue
				check(b.size.y >= UI.TOUCH, "%d %s: '%s' is %d tall" % [w, s, b.accessibility_name, int(b.size.y)])
				rects.append(b.get_global_rect())
			for name in ["NextBuilding", "NextHire", "PlanComplete", "Reserve", "Homes", "StewardMaterials"]:
				var c: Control = ts._panel.find_child(name, true, false)
				if c != null:
					check(ts._panel.get_global_rect().encloses(c.get_global_rect()), "%d %s: %s inside the panel" % [w, s, name])
					rects.append(c.get_global_rect())
			for i in range(rects.size()):
				for j in range(i + 1, rects.size()):
					check(not rects[i].grow(-1).intersects(rects[j].grow(-1)), "%d %s: controls %d and %d overlap" % [w, s, i, j])
			_close()

## The next building's picture takes its width from the screen. When the
## screen narrows, the page is built again and still fits its panel.
func test_steward_page_follows_a_new_screen_width() -> void:
	_fresh(1500)
	var ts := _screen(true, false, 1600, 720)
	var wide: float = ts._panel.find_child("Picture_hall", true, false).custom_minimum_size.x
	_holder.size = Vector2(1280, 720)
	for i in range(4):
		await game.get_tree().process_frame
	var narrow: float = ts._panel.find_child("Picture_hall", true, false).custom_minimum_size.x
	check(narrow < wide, "the picture narrowed from %d to %d" % [int(wide), int(narrow)])
	check(ts._panel.get_combined_minimum_size().x <= ts._panel.size.x + 1, "the page fits its panel")
	_close()

## The two columns of the steward page end level in every state: the next
## building's picture takes the height that the cards under it leave, so
## Hester's row lines up with the plan, and the panel keeps one height when a
## job turns on. The picture stays large enough to show its building.
func test_steward_columns_end_level() -> void:
	for w in [1280, 1560, 1600]:
		for s in STEWARD_STATES:
			_steward_state(s)
			var ts := _screen(true, false, w, 720)
			for i in range(3):
				await game.get_tree().process_frame
			var left: Control = ts._panel.find_child("StewardNext", true, false)
			var right: Control = ts._panel.find_child("StewardSettings", true, false)
			var lh := left.get_combined_minimum_size().y
			var rh := right.get_combined_minimum_size().y
			check(absf(lh - rh) <= 2.0, "%d %s: the left column is %d tall, the settings %d" % [w, s, int(lh), int(rh)])
			check(absf(left.global_position.y - right.global_position.y) <= 2.0, "%d %s: the columns start level" % [w, s])
			var pic: Control = ts._panel.find_children("Picture_*", "Control", true, false)[0]
			check(pic.size.y >= 60.0, "%d %s: the picture is %d tall" % [w, s, int(pic.size.y)])
			_close()

## Each job card says in two words what the job does, as each plan card
## does, so a beginner reads it without the help panel. The words and
## pictures of every plan card and job card fit inside the card.
func test_steward_job_cards_say_what_they_do() -> void:
	_fresh()
	var ts := _screen()
	var want := {"Auto-build": "Builds daily", "Auto-hire": "Hires daily", "Auto-send": "To the hero"}
	for name in want:
		var card := _named(ts, name + ": Off")
		check(card != null and _all_text(card).contains(want[name]), "%s says '%s'" % [name, want[name]])
	for n in ts._panel.find_children("*", "Button", true, false):
		var b := n as Button
		if not (b.name.begins_with("Plan_") or b.name.begins_with("Job_")):
			continue
		var content: Control = b.get_child(0).get_child(0)
		var need := content.get_combined_minimum_size() + Vector2(16, 16)
		check(need.y <= b.size.y + 1.0, "%s: the content needs %d of %d high" % [b.name, int(need.y), int(b.size.y)])
		check(need.x <= b.size.x + 1.0, "%s: the content needs %d of %d wide" % [b.name, int(need.x), int(b.size.x)])
	_close()

## Auto-send has its own picture, a house with an arrow out of its door. The
## chevrons mean Speed in a creature's strengths, so neither the job card nor
## the send controls in the strip on the Troops tab use them.
func test_auto_send_has_its_own_icon() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 3}
	var ts := _screen(true)
	var kinds := func(root: Node) -> Array:
		var out := []
		for n in root.find_children("*", "Control", true, false):
			if n.get_script() == load("res://ui/town_icon.gd"):
				out.append(n.kind)
		return out
	var job: Array = kinds.call(_named(ts, "Auto-send: Off"))
	eq(job, ["send"], "the Auto-send card")
	ts.show_page("troops")
	var send: Array = kinds.call(ts._strip.find_child("SendControls", true, false))
	check("send" in send and not "speed" in send, "the send controls: %s" % str(send))
	ts.show_page("steward")
	ts.open_steward_help()
	check("send" in kinds.call(ts._dialog) and not "speed" in kinds.call(ts._dialog), "the help panel")
	_close()

## Knowledge has its own icon, an open book, on the hero's closer look and on
## the level-up card. Mana keeps the water drop.
func test_knowledge_has_its_own_icon() -> void:
	var TownIconScript: Script = load("res://ui/town_icon.gd")
	var UpgradeCardScript: Script = load("res://ui/upgrade_card.gd")
	check("book" in TownIconScript.KINDS, "the book is a town icon")
	var art: Control = UpgradeCardScript.picture("knowledge", 40)
	check(art.get_script() == TownIconScript and art.kind == "book", "the level-up card draws a book")
	art.free()
	_thea_high()
	var ts := _screen()
	ts.show_page("hero")
	var pick: Control = ts._scroll.find_child("Pick_2", true, false).find_child("PickPicture", true, false)
	eq(pick.key, "knowledge", "the third choice is Knowledge")
	var pick_art: Control = pick.find_child("Art", true, false)
	check(pick_art.get_script() == TownIconScript and pick_art.kind == "book", "the choice card draws a book")
	ts.open_hero()
	var icons := {}
	for cell in ts._dialog.find_children("*", "HBoxContainer", true, false):
		if cell.has_meta("stat"):
			for n in cell.find_children("*", "Control", true, false):
				if n.get("kind") != null:
					icons[cell.get_meta("stat")] = n.kind
					break
	eq(icons.get("knowledge", ""), "book", "Knowledge in the look")
	eq(icons.get("mana", ""), "mana", "Mana in the look")
	_close()

## The building list has no half-empty rows and stays about as short as the
## list in version 0.3.1. The building that the plan suggests is the first
## card, in view with its Build button when the page opens, and it is marked
## with the words that the pin over the painting uses.
func test_the_suggested_building_comes_first_and_the_list_is_compact() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(1500)
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		for i in range(4):
			await game.get_tree().process_frame
		var list: Control = ts._scroll.get_child(0)
		check(list.size.y < 2700, "%d: the list is %d px long" % [w, int(list.size.y)])
		for g in list.find_children("*", "GridContainer", true, false):
			var grid := g as GridContainer
			check(grid.get_child_count() % grid.columns == 0, "%d: a grid of %d cards in %d columns leaves a gap" % [w, grid.get_child_count(), grid.columns])
		var top := ""
		var best := INF
		for k in ts._cards:
			var y: float = ts._cards[k].get_global_rect().position.y
			if y < best:
				best = y
				top = k
		eq(top, Town.next_building(game.state["town"])["key"], "%d: the first card" % w)
		var card: Control = ts._cards[top]
		var view: Rect2 = ts._scroll.get_global_rect()
		check(view.encloses(card.get_global_rect()), "%d: the suggested card is fully in view: %s in %s" % [w, str(card.get_global_rect()), str(view)])
		var b := _button(card, "Build")
		check(b != null and view.encloses(b.get_global_rect()), "%d: its Build button is in view" % w)
		var pic: Control = card.find_child("Picture_" + top, true, false)
		eq(pic.tag, "Plan suggests", "%d: the picture's ribbon" % w)
		check(ts._pin.text.begins_with(pic.tag), "%d: the pin uses the same words: %s" % [w, ts._pin.text])
		var box: StyleBoxFlat = card.get_theme_stylebox("panel")
		check(box.shadow_color.r > 0.5 and box.shadow_size >= 8, "%d: the suggested card glows" % w)
		_close()

## Pictures and numbers carry the page: the Build buttons show a coin, a
## building the player can build now has a hammer on its picture, the troop
## cards show the price and the weekly growth as icons, the Keep in town share
## has a house, and the troops that join or stay show as pictures without a
## sentence that repeats them.
func test_pictures_replace_repeated_words() -> void:
	_fresh(1500)
	game.state["town"]["garrison"] = {"quay_guard": 3}
	var ts := _screen(true)
	ts.show_page("buildings")
	var b := _button(ts._cards["hall"], "Build")
	check(b != null and b.icon != null, "the Build button shows a coin")
	check(ts._cards["hall"].find_child("Picture_hall", true, false).get_node_or_null("Badge") != null, "a hammer on a building that can be built now")
	check(ts._cards["forge"].find_child("Picture_forge", true, false).get_node_or_null("Badge") == null, "no hammer on one that costs too much")
	ts.show_page("troops")
	var kinds := []
	for card in [ts._scroll.find_child("Troop_quay_guard", true, false).get_parent(), ts._strip.find_child("SendControls", true, false)]:
		for n in card.find_children("*", "Control", true, false):
			if n.get_script() == load("res://ui/town_icon.gd"):
				kinds.append(n.kind)
	check("coin" in kinds and "growth" in kinds and "house" in kinds, "the troops icons: %s" % str(kinds))
	check(_hire_button(ts, "quay_guard").icon != null, "the Hire button shows a coin")
	var text := _all_text(ts)
	check(not text.contains("Joins the army:") and not text.contains("Waiting in Saltmere:"), text)
	_close()

## After the first lantern, the Moonlit Market card says what it gives, not
## that it opens with the lantern.
func test_the_open_market_says_what_it_gives() -> void:
	_fresh(1500)
	# With one built building, its card has room for the short line.
	game.state["town"]["built"] = {}
	Town.restore(game.state["town"], "market")
	var ts := _screen(true)
	ts.show_page("buildings")
	var text := _all_text(ts._cards["market"])
	check(not text.contains("Opens with the first lantern."), text)
	check(text.contains("More gold every morning."), text)
	_close()

## The closer look of a troop building that is not built yet says how many
## troops are ready to hire as soon as it stands, with the creature's picture.
## The number comes from the rules, so the Granary changes it.
func test_a_dwelling_look_promises_its_first_recruits() -> void:
	_fresh(1500)
	var ts := _screen(true)
	ts.open_building("briar")
	var n: int = Town.weekly_growth({"built": {"briar": true}})["briar_scout"]
	check(_all_text(ts._dialog).contains("%d ready as soon as it is built" % n), _all_text(ts._dialog))
	var tiles := []
	for t in _tiles(ts._dialog):
		tiles.append([t.type_key, t.count])
	check(["briar_scout", n] in tiles, "the picture shows the archers: %s" % str(tiles))
	Town.restore(game.state["town"], "granary")
	ts.open_building("briar")
	check(_all_text(ts._dialog).contains("%d ready as soon as it is built" % int(n * 1.5)), _all_text(ts._dialog))
	ts.open_building("barracks")
	check(not _all_text(ts._dialog).contains("as soon as it is built"), "a built dwelling promises nothing")
	ts.open_building("inn")
	check(not _all_text(ts._dialog).contains("as soon as it is built"), "the inn has no troops")
	_close()

## An army card on the map's hero sheet shows the same unit look as the
## town: the picture with the count, and the strengths as icons with numbers.
func test_the_hero_sheet_shows_the_unit_look() -> void:
	var Sheet: Script = load("res://ui/hero_sheet.gd")
	for t in ["quay_guard", "briar_scout", "hillrunner"]:
		var card: Control = Sheet._stack_card(t, 12)
		var tiles := _tiles_any(card)
		check(tiles.size() == 1 and tiles[0].type_key == t and tiles[0].count == 12, "%s: one picture with the count" % t)
		var grid: Control = card.find_child("Stats", true, false)
		check(grid != null, "%s: the strengths grid" % t)
		if grid != null:
			var info := Creatures.t(t)
			var stats := {}
			for cell in grid.get_children():
				var parts := []
				for l in cell.find_children("*", "Label", true, false):
					parts.append(l.text)
				stats[cell.get_meta("stat")] = "\n".join(parts)
			eq(stats.keys().size(), 6, "%s: six strengths" % t)
			check(stats["health"].begins_with(str(info["hp"])), "%s: health %s" % [t, stats["health"]])
			check(stats["attack"].begins_with(str(info["atk"])), "%s: attack %s" % [t, stats["attack"]])
			check(stats["defence"].begins_with(str(info["def"])), "%s: defence %s" % [t, stats["defence"]])
			check(stats["damage"].begins_with("%d–%d" % [int(info["dmin"]), int(info["dmax"])]), "%s: damage %s" % [t, stats["damage"]])
			check(stats["speed"].begins_with(str(info["speed"])), "%s: speed %s" % [t, stats["speed"]])
			check(stats.has("shots") == (int(info["shots"]) > 0), "%s: shots or melee" % t)
		card.free()

## Every UnitTile under `root`, visible or not.
func _tiles_any(root: Node) -> Array:
	var out := []
	for n in root.find_children("*", "Control", true, false):
		if n.get_script() == load("res://ui/unit_tile.gd"):
			out.append(n)
	return out

# --- Building pictures ------------------------------------------------------

## No two building pictures from the same painting share more than a tenth
## of either picture, and no crop is so small that a phone blurs it.
func test_building_pictures_do_not_overlap_and_are_sharp_enough() -> void:
	var Art: Script = load("res://assets/art/art.gd")
	var keys: Array = Art.BUILDINGS.keys()
	for i in range(keys.size()):
		var a: Dictionary = Art.BUILDINGS[keys[i]]
		check(a["rect"].size.x >= 270.0, "%s: the crop is %d px wide" % [keys[i], int(a["rect"].size.x)])
		for j in range(i + 1, keys.size()):
			var b: Dictionary = Art.BUILDINGS[keys[j]]
			if a["sheet"] != b["sheet"]:
				continue
			var both: Rect2 = a["rect"].intersection(b["rect"])
			var share := both.get_area() / minf(a["rect"].get_area(), b["rect"].get_area())
			check(share <= 0.1, "%s and %s share %d%%" % [keys[i], keys[j], roundi(share * 100)])

## Every icon kind has a function that draws it.
func test_every_icon_kind_is_drawn() -> void:
	var Icon: Script = load("res://ui/town_icon.gd")
	for k in Icon.KINDS:
		var icon: Control = Icon.new(k, 22)
		check(Icon.DRAW.has(k) and icon.has_method(Icon.DRAW[k]), "%s has a drawing" % k)
		icon.free()

## The sword and the arrow are drawn wide enough to read at 22 px.
func test_the_attack_and_shots_icons_are_bold() -> void:
	var Icon: Script = load("res://ui/town_icon.gd")
	var blade: Array = Icon.SWORD_BLADE
	var area := 0.0
	for i in range(blade.size()):
		var p: Vector2 = blade[i]
		var q: Vector2 = blade[(i + 1) % blade.size()]
		area += p.x * q.y - q.x * p.y
	check(absf(area) * 0.5 >= 0.06, "the blade covers %.3f of the square" % (absf(area) * 0.5))
	check(Icon.SHAFT_WIDTH >= 0.11, "the arrow shaft is %.2f of the square" % Icon.SHAFT_WIDTH)

# --- Purchases take two taps (playtest F11) --------------------------------

## Build and Hire all take two taps, as Quick combat and End day do. The
## first tap arms the button: it reads "Tap again" with the price and spends
## nothing. A tap elsewhere, a scroll, Android Back, a new page and a few
## seconds each disarm it. A second tap that comes as fast as a bounce buys
## nothing. A purchase that uses the reserve asks its question on the first
## tap instead, so it too takes two taps.
func test_a_purchase_takes_two_taps_and_disarms() -> void:
	var bounce: int = TownScreen.get_script_constant_map()["ARM_BOUNCE_MS"]
	_fresh(3000)
	var ts := _screen(true)
	ts.show_page("buildings")
	for i in range(3):
		await game.get_tree().process_frame
	var b := _button(ts, "Build · 1000")
	var built: int = game.state["town"]["built"].size()
	b.pressed.emit()
	eq(b.text, "Tap again · 1000", "the first tap arms the button")
	eq(ts.armed(), b, "the button waits for a second tap")
	eq(int(game.state["gold"]), 3000, "the first tap spends nothing")
	b.pressed.emit()
	eq(int(game.state["gold"]), 3000, "a bounce at once spends nothing")
	# A press on the painting, away from the button.
	_push(Vector2(ts.size.x - 40, ts.size.y - 40), true)
	_push(Vector2(ts.size.x - 40, ts.size.y - 40), false)
	await game.get_tree().process_frame
	eq(b.text, "Build · 1000", "a tap elsewhere disarms it")
	check(ts.armed() == null, "nothing waits after a tap elsewhere")
	b.pressed.emit()
	ts._scroll.scroll_started.emit()
	eq(b.text, "Build · 1000", "a scroll disarms it")
	b.pressed.emit()
	check(ts.handle_back(), "Back disarms it first")
	eq(ts.page, "buildings", "Back leaves the page open")
	eq(b.text, "Build · 1000", "Back disarmed it")
	b.pressed.emit()
	await _wait_ms(TownScreen.get_script_constant_map()["ARM_MS"] + 150)
	eq(b.text, "Build · 1000", "it disarms by itself after a few seconds")
	b.pressed.emit()
	await _wait_ms(bounce + 50)
	b.pressed.emit()
	eq(game.state["town"]["built"].size(), built + 1, "the second tap builds")
	eq(int(game.state["gold"]), 2000, "it builds once")
	_close()
	# Hire all arms the same way, and a new page disarms it.
	_fresh(1500)
	ts = _screen(true)
	ts.show_page("troops")
	var hire := _exact(ts, "Hire all 8 · 480")
	hire.pressed.emit()
	eq(hire.text, "Tap again · 480", "Hire all arms")
	eq(int(game.state["gold"]), 1500, "nothing hired after one tap")
	ts.show_page("buildings")
	check(ts.armed() == null, "a new page disarms it")
	ts.show_page("troops")
	await _two_taps(_exact(ts, "Hire all 8 · 480"))
	eq(game.state["town"]["garrison"], {"quay_guard": 8}, "two taps hire")
	_close()
	# With the reserve in play, the first tap asks the question.
	_fresh(1200)
	ts = _screen(true)
	ts.show_page("buildings")
	_button(ts, "Build · 1000").pressed.emit()
	check(ts._dialog != null and _all_text(ts._dialog).contains("uses 300 gold of the reserve"), "the reserve question is the second step")
	_exact(ts._dialog, "Build anyway").pressed.emit()
	eq(int(game.state["gold"]), 200, "the answer builds")
	_close()

## After a build the list stays where it was. The built card keeps its place
## and says Built where its Build button was, and the painting rings it.
func test_a_build_keeps_the_list_and_marks_the_card_built() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(6000)
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		for i in range(4):
			await game.get_tree().process_frame
		ts._scroll.scroll_vertical = 260
		for i in range(3):
			await game.get_tree().process_frame
		var b := _build_button_in_view(ts)
		check(b != null, "%d: a Build button in view" % w)
		if b == null:
			_close()
			continue
		var key := ""
		for k in ts._cards:
			if ts._cards[k].is_ancestor_of(b):
				key = k
		var at: float = ts._cards[key].global_position.y
		var scroll: int = ts._scroll.scroll_vertical
		check(scroll > 0, "%d: the list is scrolled" % w)
		await _two_taps(b)
		check(game.state["town"]["built"].has(key), "%d: %s is built" % [w, key])
		for i in range(4):
			await game.get_tree().process_frame
		var card: Control = ts._cards.get(key)
		check(card != null, "%d: the card is still on the page" % w)
		if card != null:
			check(absf(card.global_position.y - at) <= 2.0, "%d: the card kept its place: %d to %d" % [w, int(at), int(card.global_position.y)])
			check(card.find_child("JustBuilt", true, false) != null, "%d: the card says Built" % w)
			check(_all_text(card).contains("Built"), "%d: the word Built: %s" % [w, _all_text(card)])
			eq(card.find_child("Picture_" + key, true, false).state, "built", "%d: the picture carries the Built ribbon" % w)
			var view: Rect2 = ts._scroll.get_global_rect()
			check(view.intersects(card.get_global_rect()), "%d: the card is in view" % w)
		eq(ts._focus, key, "%d: the painting rings the new building" % w)
		check(ts._panel.get_combined_minimum_size().x <= ts._panel.size.x + 1, "%d: the list fits its panel" % w)
		ts.show_page("steward")
		ts.show_page("buildings")
		check(ts._scroll.find_child("JustBuilt", true, false) == null, "%d: a new visit sorts the built building into Built" % w)
		_close()

## After a hire of one kind, that kind's card stays where it was and says how
## many were hired. After Hire all, each hired kind's card says it too.
func test_a_hire_keeps_the_card_and_says_how_many() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(1500)
		Town.restore(game.state["town"], "briar")
		game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 6}
		var ts := _screen(true, false, w, 720)
		ts.show_page("troops")
		for i in range(4):
			await game.get_tree().process_frame
		var card := _troop_card_of(ts, "briar_scout")
		ts._scroll.ensure_control_visible(card)
		for i in range(3):
			await game.get_tree().process_frame
		var at: float = card.global_position.y
		_hire_button(ts, "briar_scout").pressed.emit()
		_exact(ts._dialog, "Hire 6 for 540 gold").pressed.emit()
		for i in range(4):
			await game.get_tree().process_frame
		card = _troop_card_of(ts, "briar_scout")
		check(absf(card.global_position.y - at) <= 2.0, "%d: the card kept its place: %d to %d" % [w, int(at), int(card.global_position.y)])
		var hired: Control = card.find_child("Hired", true, false)
		check(hired != null and _all_text(hired) == "6 hired, in Saltmere", "%d: the card says how many: %s" % [w, _all_text(card)])
		if hired != null:
			check(card.get_global_rect().encloses(hired.get_global_rect()), "%d: the line fits the card" % w)
		check(_troop_card_of(ts, "quay_guard").find_child("Hired", true, false) == null, "%d: the other card says nothing" % w)
		_close()

# --- A send says who joined (playtest F12) ---------------------------------

## After a send, a green chip in the place of the Send button says how many
## joined, and the strip shows who stayed. The army card shows the army's new
## counts, each group that gained carries a green "+N", and one green line
## names who joined. The list stays where it was. A new page or a change to
## Keep in town ends the message.
func test_a_send_says_who_joined_and_keeps_the_list() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(1500)
		var hero: String = game.state["hero"]["name"]
		game.state["town"]["pool"] = {}
		game.state["town"]["garrison"] = {"quay_guard": 6, "bell_warden": 2}
		var ts := _screen(false, true, w, 720)
		for i in range(4):
			await game.get_tree().process_frame
		var guards := int(game.state["army"][0]["count"])
		var groups: int = game.state["army"].size()
		eq(_send(ts).text, "Send 8 to %s" % hero, "%d: the button names the eight" % w)
		_send(ts).pressed.emit()
		for i in range(4):
			await game.get_tree().process_frame
		eq(ts._scroll.scroll_vertical, 0, "%d: the list stays where it was" % w)
		var chip: Control = ts._strip.find_child("Joined", true, false)
		check(chip != null and _all_text(chip) == "8 joined %s" % hero, "%d: the chip says who joined" % w)
		if chip != null:
			check(ts._strip.get_global_rect().encloses(chip.get_global_rect()), "%d: the chip fits the strip" % w)
			check(chip.size.y >= UI.TOUCH, "%d: the chip is as tall as the button it replaces" % w)
		eq(_strip_counts(ts), [], "%d: nobody stayed" % w)
		var note := _note(ts)
		eq(note.text, "Joined the army: 6 Quay Guards, 2 Bell Wardens.", "%d: the line names who joined" % w)
		eq(note.get_theme_color("font_color"), UI.GREEN, "%d: the line is green" % w)
		eq(note.get_line_count(), 1, "%d: the line fits one line" % w)
		var marks := []
		for m in _army_marks(ts):
			if m[2] != "":
				marks.append(m)
		eq(marks, [["quay_guard", guards + 6, "+6"], ["bell_warden", 2, "+2"]], "%d: the army's new counts with what joined" % w)
		eq(game.state["army"].size(), groups + 1, "%d: the wardens are a new group" % w)
		ts.show_page("steward")
		ts.show_page("troops")
		check(not _all_text(ts).contains("Joined the army") and not _all_text(ts._strip).contains("joined"), "%d: a new visit drops the message" % w)
		eq(_send(ts).text, "No troops to send", "%d: the Send button is back" % w)
		_close()
	_fresh(1500)
	game.state["town"]["garrison"] = {"quay_guard": 8}
	game.state["town"]["keep"] = "quarter"
	var ts := _screen(true)
	ts.show_page("troops")
	ts.call_troops()
	check(_note(ts).text.contains("Joined the army: 6 Quay Guards."), "Keep in town: the line names who left: " + _note(ts).text)
	eq(_strip_counts(ts), ["quay_guard:2"], "Keep in town: the strip shows the two who stayed")
	ts._troops_at = -100000
	_exact(ts._strip, "Half").pressed.emit()
	check(not _note(ts).text.contains("Joined the army"), "a change to Keep in town ends the message")
	check(ts._strip.find_child("Joined", true, false) == null, "and the chip")
	_close()

# --- Away from Saltmere, the send card says where to stand (playtest F10) ---

## Away from Saltmere and the signal posts, the Send button says that the
## hero is away, and the army card says in two lines where the hero must
## stand, that the troops wait, and what Auto-send does. Each line stays on
## one line at every phone and desktop width.
func test_away_the_army_card_says_where_to_stand() -> void:
	for w in [1280, 1560, 1600]:
		for auto in [false, true]:
			_fresh(1500)
			game.state["town"]["garrison"] = {"quay_guard": 8}
			game.state["town"]["auto_send"] = auto
			var ts := _screen(false, false, w, 720)
			ts.show_page("troops")
			for i in range(3):
				await game.get_tree().process_frame
			var hero: String = game.state["hero"]["name"]
			check(_send(ts).disabled, "%d: away, Send is off" % w)
			eq(_send(ts).text, "%s is away" % hero, "%d: away, the button says why" % w)
			var note := _note(ts)
			var lines := note.text.split("\n")
			eq(lines[0], "%s must stand at Saltmere's gate or a signal post." % hero, "%d: where to stand" % w)
			eq(lines[1], "They wait here. Auto-send %s them on the way." % ("takes" if auto else "can take"), "%d: they wait, and Auto-send %s" % [w, auto])
			eq(note.get_line_count(), 2, "%d, Auto-send %s: two lines, each on one line: %s" % [w, auto, note.text])
			check(_army_card(ts).get_global_rect().encloses(note.get_global_rect()), "%d: the lines fit the card" % w)
			_close()

# --- Pictures that look tappable answer a tap (playtest F18) ---------------

## A spell's picture in a building's closer look opens the spellbook at that
## spell: its card is lit. Close and Android Back return to the closer look.
## The spell pictures on a building card in the list open the book too, and
## the tap does not ring the building as well.
func test_a_spell_picture_in_a_building_opens_the_book() -> void:
	for w in [1280, 1600]:
		_fresh(1500)
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		ts.open_building("library")
		for i in range(2):
			await game.get_tree().process_frame
		var cell: Control = ts._dialog.find_child("SpellCell_haste", true, false)
		check(cell != null and cell.get_global_rect().size.y >= UI.TOUCH, "%d: the Tailwind picture is a touch target" % w)
		await _tap_on(cell)
		var book: Control = ts._dialog.find_child("Spellbook", true, false) if ts._dialog != null else null
		check(book != null, "%d: the tap opens the spellbook" % w)
		if book != null:
			check(book.cards["haste"].get_meta("shown", false), "%d: the book shows Tailwind first" % w)
		check(ts.handle_back(), "%d: Back closes the book" % w)
		eq(_look(ts), "CloserLook", "%d: Back returns to the closer look" % w)
		check(_all_text(ts._dialog).contains("Star Library"), "%d: the same closer look" % w)
		ts._dismiss()
		ts._set_focus("")
		var card: Control = ts._cards["study"]
		ts._scroll.ensure_control_visible(card)
		for i in range(3):
			await game.get_tree().process_frame
		await _tap_on(card.find_child("SpellCell_mend", true, false))
		book = ts._dialog.find_child("Spellbook", true, false) if ts._dialog != null else null
		check(book != null and book.cards["mend"].get_meta("shown", false), "%d: a card's spell picture opens the book at Mend" % w)
		eq(ts._focus, "", "%d: the tap rings nothing" % w)
		_exact(ts._dialog, "Close").pressed.emit()
		check(ts._dialog == null, "%d: Close closes the book" % w)
		_close()

## The Steward page has no scrolling list. A building's closer look opened
## from it still opens the book at the spell that the player tapped.
func test_a_spell_picture_in_a_look_from_the_steward_page_opens_the_book() -> void:
	_fresh(1500)
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("steward")
	check(ts._scroll == null, "the Steward page has no list")
	ts.open_building("library")
	for i in range(2):
		await game.get_tree().process_frame
	await _tap_on(ts._dialog.find_child("SpellCell_haste", true, false))
	var book: Control = ts._dialog.find_child("Spellbook", true, false) if ts._dialog != null else null
	check(book != null and book.cards["haste"].get_meta("shown", false), "the book shows Tailwind first")
	check(ts.handle_back(), "Back closes the book")
	eq(_look(ts), "CloserLook", "Back returns to the closer look")
	ts._dismiss()
	_close()

## In town, the spellbook's hint says what a tap does: the picture plays.
## Before the first level-up, the level-up line has no frame, so it does not
## look like a card to tap, and a tap on it opens nothing.
func test_the_book_hint_and_the_first_level_up_line_promise_no_more_than_they_do() -> void:
	_fresh()
	var ts := _screen(true)
	ts.show_page("hero")
	_exact(ts, "Spellbook").pressed.emit()
	await game.get_tree().process_frame
	check(_all_text(ts._dialog).contains("Tap a picture to watch the spell."), "the hint says the picture plays: " + _all_text(ts._dialog))
	check(not _all_text(ts._dialog).contains("to see the spell"), "no promise of more")
	ts._dismiss()
	var first: Control = ts._scroll.find_child("FirstPick", true, false)
	check(first != null and first.get_theme_stylebox("panel") is StyleBoxEmpty, "the first level-up line has no frame")
	ts._scroll.ensure_control_visible(first)
	for i in range(3):
		await game.get_tree().process_frame
	await _tap_on(first)
	eq(_look(ts), "none", "a tap on it opens nothing")
	_close()

# --- The unit look says each ability once (playtest F05) -------------------

## The closer look at a troop says each special ability once, as the hero
## sheet does. A creature with a trait shows the trait's line and not the
## blurb that repeats it. A creature with no trait shows its blurb.
func test_the_unit_look_says_each_ability_once() -> void:
	for t in Creatures.TYPES:
		_fresh()
		var ts := _screen(true)
		ts.open_unit(t)
		var all := _all_text(ts._dialog)
		var info: Dictionary = Creatures.t(t)
		if info["traits"].is_empty():
			check(all.contains(info["blurb"]), "%s: the blurb describes it: %s" % [t, all])
		else:
			check(not all.contains(info["blurb"]), "%s: the blurb repeats a trait line: %s" % [t, all])
		eq(all.count("Strikes back after every melee attack"), 1 if Creatures.has_trait(t, "steadfast") else 0, "%s: lines about striking back" % t)
		_close()

# --- Review of the playtest fixes -------------------------------------------

## The green line after a send stays on one line at every width. It names up
## to two kinds, in the order of the army's pictures above it, and gives a
## head count for more kinds, because the pictures carry each "+N".
func test_the_joined_line_stays_on_one_line() -> void:
	for w in [1280, 1560, 1600]:
		for garrison in [{"bell_warden": 2, "hillrunner": 4, "briar_scout": 8, "quay_guard": 12}, {"briar_scout": 6, "quay_guard": 4}]:
			_fresh(1500)
			game.state["town"]["pool"] = {}
			game.state["town"]["garrison"] = garrison.duplicate()
			var ts := _screen(false, true, w, 720)
			for i in range(4):
				await game.get_tree().process_frame
			_send(ts).pressed.emit()
			for i in range(4):
				await game.get_tree().process_frame
			var note := _note(ts)
			var want := "Joined the army: 26 troops." if garrison.size() > 2 else "Joined the army: 4 Quay Guards, 6 Briar Scouts."
			eq(note.text, want, "%d: the line after a send of %d kinds" % [w, garrison.size()])
			eq(note.get_line_count(), 1, "%d: one line: %s" % [w, note.text])
			_close()

## After the plan's next building is built, the list keeps its order, so the
## plan's new next building stays where it was. Its card then glows and its
## picture carries the plan's tag, so the player can find it without the list
## moving.
func test_the_new_next_building_glows_in_place() -> void:
	for w in [1280, 1600]:
		_fresh(9000)
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		for i in range(4):
			await game.get_tree().process_frame
		var first: String = Town.next_building(game.state["town"])["key"]
		ts._build(first)
		for i in range(4):
			await game.get_tree().process_frame
		var nb: Dictionary = Town.next_building(game.state["town"])
		check(not nb.is_empty(), "%d: the plan has a next building" % w)
		if nb.is_empty():
			_close()
			continue
		var card: Control = ts._cards[nb["key"]]
		check(card.get_meta("next", false), "%d: %s glows as the plan's next building" % [w, nb["key"]])
		eq(card.find_child("Picture_" + nb["key"], true, false).tag, ts._next_tag(game.state["town"]), "%d: its picture carries the tag" % w)
		var glowing := []
		for k in ts._cards:
			if ts._cards[k].get_meta("next", false):
				glowing.append(k)
		eq(glowing, [nb["key"]], "%d: one card glows" % w)
		check(not ts._cards[first].get_meta("next", false), "%d: the built card no longer glows" % w)
		_close()

# --- Version 0.6.0: the town fills the screen --------------------------------

## The army card shows the army as it is before a send, at the town, at a
## signal post and away: no green "+N" and no new picture. Only the Send
## button names what a send would move, and only where a send can happen.
func test_the_army_card_shows_no_gain_before_a_send() -> void:
	for at in [[false, false], [true, false], [false, true]]:
		_fresh(1500)
		var hero: String = game.state["hero"]["name"]
		game.state["town"]["garrison"] = {"quay_guard": 8, "bell_warden": 2}
		var ts := _screen(at[0], at[1], 1280, 720)
		ts.show_page("troops")
		for i in range(3):
			await game.get_tree().process_frame
		var can_send: bool = at[0] or at[1]
		var where := "town" if at[0] else ("post" if at[1] else "away")
		eq(_send(ts).disabled, not can_send, "%s: Send is %s" % [where, "on" if can_send else "off"])
		eq(_send(ts).text, "Send 10 to %s" % hero if can_send else "%s is away" % hero, "%s: the button's words" % where)
		var want := []
		for g in game.state["army"]:
			want.append([g["type"], int(g["count"]), ""])
		eq(_army_marks(ts), want, "%s: the army as it is, with no +N" % where)
		for tile in _tiles(_army_card(ts)):
			check(tile.band_text != "new", "%s: no new picture before the send" % where)
		_close()

## A build that unlocks another building moves that building's card up to
## the ready group at once, at the end of the group, with its Build button.
## The card the player built stays under the finger, so the list does not
## jump. Library waits for the study, and stables wait for the briar range.
func test_a_build_moves_the_buildings_it_unlocks_to_the_ready_group() -> void:
	for w in [1280, 1600]:
		for c in [["study", "library"], ["briar", "stables"]]:
			_fresh(9000)
			var ts := _screen(true, false, w, 720)
			ts.show_page("buildings")
			for i in range(4):
				await game.get_tree().process_frame
			var built: String = c[0]
			var unlocked: String = c[1]
			check(ts._building_groups["waiting"].has(unlocked), "%d: %s waits at first" % [w, unlocked])
			var card: Control = ts._cards[built]
			ts._scroll.ensure_control_visible(card)
			for i in range(3):
				await game.get_tree().process_frame
			var y0: float = card.get_global_rect().position.y
			ts._build(built)
			for i in range(4):
				await game.get_tree().process_frame
			check(ts._building_groups["ready"].has(unlocked), "%d: %s is ready at once" % [w, unlocked])
			check(not ts._building_groups["waiting"].has(unlocked), "%d: %s left the waiting group" % [w, unlocked])
			var after: Control = ts._cards[built]
			check(absf(after.get_global_rect().position.y - y0) <= 1.0, "%d: the %s card stays under the finger: %d then %d" % [w, built, int(y0), int(after.get_global_rect().position.y)])
			check(after.find_child("JustBuilt", true, false) != null, "%d: the %s card says Built in place" % [w, built])
			var b := _button(ts._cards[unlocked], "Build ·")
			check(b != null and not b.disabled, "%d: %s has its Build button" % [w, unlocked])
			# Its card sits above the caption of the waiting group, if that
			# group still has a card.
			var waiting_y := INF
			for l in ts._scroll.find_children("*", "Label", true, false):
				if (l as Label).text == "Needs another building first":
					waiting_y = (l as Label).get_global_rect().position.y
			check(ts._cards[unlocked].get_global_rect().position.y < waiting_y, "%d: %s is above the waiting group" % [w, unlocked])
			_close()

## Buildings, Troops and Hero cover the painting from the left margin to the
## right margin under the top bar, at both phones, the desktop and a phone
## with a cutout on one side (1540). The Steward page leaves the painting in
## view. Each full page shows its cards in rows of three or more, with
## pictures larger than the old half-width list gave (about 250 wide), and
## nothing on it is clipped or off the page.
func test_full_pages_cover_the_painting_and_show_more_cards() -> void:
	for w in [1280, 1540, 1560, 1600]:
		_fresh(3200)
		for k in ["hall", "briar", "stables", "study"]:
			Town.restore(game.state["town"], k)
		game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 6, "hillrunner": 4}
		game.state["hero"]["xp"] = 300
		game.state["hero"]["picks"] = [{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"},
			{"level": 3, "offers": ["spell:haste", "fortune"], "pick": "fortune"}]
		var ts := _screen(true, false, w, 720)
		for i in range(3):
			await game.get_tree().process_frame
		check(ts._panel.size.x < w * 0.6, "%d: the steward panel leaves the painting in view" % w)
		for pg in ["buildings", "troops", "hero"]:
			ts.show_page(pg)
			for i in range(4):
				await game.get_tree().process_frame
			var at := "%d %s" % [w, pg]
			var r: Rect2 = ts._panel.get_global_rect()
			eq(r.position, Vector2(ts.MARGIN, ts.TOP_BAR), "%s: the page starts under the top bar" % at)
			eq(r.end.x, w - ts.MARGIN, "%s: the page reaches the right margin" % at)
			check(r.end.y <= 720 - ts.MARGIN + 0.5, "%s: the page ends above the bottom margin" % at)
			check(ts._panel.get_combined_minimum_size().x <= r.size.x + 1, "%s: the page fits its panel" % at)
			check(not ts._pin.visible, "%s: no pin over the page" % at)
			var grid: GridContainer = null
			for g in ts._scroll.find_children("*", "GridContainer", true, false):
				if (g as GridContainer).columns >= 3:
					grid = g
					break
			check(grid != null, "%s: a row of three or more cards" % at)
			for n in ts._panel.find_children("*", "Button", true, false):
				var b := n as Button
				if b.is_visible_in_tree():
					check(b.get_combined_minimum_size().x <= b.size.x + 1, "%s: button '%s' clipped" % [at, b.text])
					check(b.get_global_rect().end.x <= r.end.x, "%s: button '%s' off the page" % [at, b.text])
		ts.show_page("buildings")
		for i in range(3):
			await game.get_tree().process_frame
		eq(ts._columns(), 3 if w < 1500 else 4, "%d: building cards to a row" % w)
		var pic: Control = ts._cards["inn"].find_child("Picture_inn", true, false)
		check(pic.size.x >= 330.0, "%d: a building picture is %d wide" % [w, int(pic.size.x)])
		_close()

## The kinds in the strip and their counts, as "type:count" in tier order.
func _strip_counts(ts: Control) -> Array:
	var out := []
	for tile in ts._strip.tiles():
		out.append("%s:%d" % [tile.type_key, tile.count])
	return out

## The garrison strip shows on every page, about a fifth of the screen high,
## with the word "Garrison" and one picture with its count for each kind that
## waits in Saltmere. Under a full page it is as wide as the page. Beside the
## steward panel it sits along the bottom of the painting. It never covers the
## page, the top bar or the pin. With nobody in the garrison it says so and
## keeps its height. Widths: both phones, the desktop, and a phone with a
## cutout on one side (1540).
func test_the_garrison_strip_shows_on_every_page() -> void:
	var Garrison: Script = load("res://ui/town_garrison.gd")
	var cases := {"empty": {}, "two": {"briar_scout": 8, "quay_guard": 12},
		"four": {"quay_guard": 12, "briar_scout": 8, "hillrunner": 4, "bell_warden": 2}}
	check(Garrison.HEIGHT >= 0.17 * 720 and Garrison.HEIGHT <= 0.21 * 720, "the strip is about a fifth of the screen: %d" % int(Garrison.HEIGHT))
	for w in [1280, 1540, 1560, 1600]:
		for c in cases:
			_fresh(1500)
			game.state["town"]["garrison"] = cases[c].duplicate()
			var ts := _screen(true, false, w, 720)
			for pg in ["steward", "buildings", "troops", "hero"]:
				ts.show_page(pg)
				for i in range(4):
					await game.get_tree().process_frame
				var at := "%d %s %s" % [w, c, pg]
				var strip: Control = ts._strip
				var r: Rect2 = strip.get_global_rect()
				var p: Rect2 = ts._panel.get_global_rect()
				check(strip.is_visible_in_tree(), "%s: the strip shows" % at)
				eq(r.size.y, Garrison.HEIGHT, "%s: the strip keeps its height" % at)
				check(Rect2(0, ts.TOP_BAR, w, 720 - ts.TOP_BAR).encloses(r), "%s: the strip is on the screen under the top bar: %s" % [at, str(r)])
				check(not r.intersects(p), "%s: the strip and the page do not overlap: %s %s" % [at, str(r), str(p)])
				check(not ts._pin.visible or not r.intersects(ts._pin.get_global_rect()), "%s: the pin is clear of the strip" % at)
				eq(r.end.y, 720 - ts.MARGIN, "%s: the strip sits at the bottom" % at)
				if pg == "steward":
					check(r.position.x >= p.end.x + 8, "%s: the strip is beside the steward panel" % at)
					eq(r.end.x, w - ts.MARGIN, "%s: the strip reaches the right margin" % at)
					check(r.size.x >= 400, "%s: the strip is %d wide" % [at, int(r.size.x)])
				else:
					eq(r.position.x, ts.MARGIN, "%s: the strip starts at the left margin" % at)
					eq(r.size.x, p.size.x, "%s: the strip is as wide as the page" % at)
					check(p.end.y < r.position.y, "%s: the page ends above the strip" % at)
				var text := _all_text(strip)
				check(text.contains("Garrison"), "%s: the strip says Garrison" % at)
				var want := []
				for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden"]:
					if cases[c].has(t):
						want.append("%s:%d" % [t, cases[c][t]])
				eq(_strip_counts(ts), want, "%s: a picture for each kind, in tier order" % at)
				eq(text.contains("No troops wait here"), c == "empty", "%s: an empty garrison says so" % at)
				for tile in ts._strip.tiles():
					check(tile.size.y >= UI.TOUCH and tile.size.x >= UI.TOUCH, "%s: a picture is %s" % [at, str(tile.size)])
					check(r.encloses(tile.get_global_rect()), "%s: a picture fits the strip" % at)
					eq(tile.label_text(), str(tile.count), "%s: the count in the band" % at)
				for n in strip.find_children("*", "Label", true, false):
					var l := n as Label
					if l.is_visible_in_tree():
						check(l.get_minimum_size().x <= l.size.x + 1, "%s: label '%s' clipped" % [at, l.text])
				var controls: Control = strip.find_child("SendControls", true, false)
				eq(controls != null, pg == "troops", "%s: the send controls only on the Troops page" % at)
				if controls != null:
					check(r.encloses(controls.get_global_rect()), "%s: the controls fit the strip: %s" % [at, str(controls.get_global_rect())])
					for tile in ts._strip.tiles():
						check(not tile.get_global_rect().intersects(controls.get_global_rect()), "%s: a picture is clear of the controls" % at)
			_close()

## The strip follows each change to the garrison at once: a hire marks the
## kind with a green "+N", a send empties it, troops that Auto-send takes on
## the way leave it, and Hester's hire on a new day fills it.
func test_the_garrison_strip_follows_each_change() -> void:
	_fresh(1500)
	game.state["town"]["pool"] = {"quay_guard": 8}
	var ts := _screen(true, false, 1600, 720)
	ts.show_page("troops")
	await game.get_tree().process_frame
	eq(_strip_counts(ts), [], "nobody waits at first")
	ts._hire_some("quay_guard", 4, true)
	await game.get_tree().process_frame
	eq(_strip_counts(ts), ["quay_guard:4"], "a hire shows at once")
	eq(ts._strip.tiles()[0].badge, "+4", "the hired troops carry +4")
	ts.call_troops()
	await game.get_tree().process_frame
	eq(_strip_counts(ts), [], "a send empties the strip")
	check(_all_text(ts._strip).contains("No troops wait here"), "and it says so")
	# Auto-send takes troops on the way. The map saves and tells the game.
	game.state["town"]["garrison"] = {"briar_scout": 6}
	game.changed.emit()
	await game.get_tree().process_frame
	eq(_strip_counts(ts), ["briar_scout:6"], "the strip follows the save")
	game.state["town"]["auto_send"] = true
	Town.call_reinforcements(game.state)
	game.changed.emit()
	await game.get_tree().process_frame
	eq(_strip_counts(ts), [], "troops that Auto-send took are gone")
	# Hester hires on the new day, into the garrison.
	game.state["town"]["auto_recruit"] = true
	game.state["town"]["pool"] = {"quay_guard": 5}
	game.state["gold"] = 3000
	game.end_day()
	await game.get_tree().process_frame
	var hired: int = int(game.state["town"]["garrison"].get("quay_guard", 0))
	check(hired > 0, "Hester hired on the new day")
	eq(_strip_counts(ts), ["quay_guard:%d" % hired], "the new day's hire shows at once")
	_close()

## A tap on a picture in the garrison strip opens that group's closer look
## with its count, and Back closes it. A tap on "Garrison" opens the Troops
## page, and on the Troops page it scrolls the list back to the recruits. On
## the other pages the strip has no button, so no tap on it spends gold or
## moves troops, and a tap on it disarms an armed Build button without
## building.
func test_a_tap_on_the_garrison_strip_looks_and_never_buys() -> void:
	for w in [1280, 1600]:
		_fresh(5000)
		game.state["town"]["garrison"] = {"quay_guard": 12, "briar_scout": 8}
		var ts := _screen(true, false, w, 720)
		for i in range(3):
			await game.get_tree().process_frame
		var gold := int(game.state["gold"])
		var army: Array = game.state["army"].duplicate(true)
		eq(ts._strip.find_children("*", "Button", true, false).size(), 0, "%d: the strip has no button on the steward page" % w)
		var tile: Control = ts._strip.tiles()[1]
		await _tap_on(tile)
		eq(_look(ts), "UnitLook", "%d: a tap on a picture opens its look" % w)
		check(_all_text(ts._dialog).contains("8 Briar Scouts"), "%d: the look names the group: %s" % [w, _all_text(ts._dialog)])
		check(ts.handle_back(), "%d: Back closes the look" % w)
		eq(ts.page, "steward", "%d: and stays on the page" % w)
		await game.get_tree().process_frame
		await _tap_on(ts._strip.find_child("Word", true, false))
		eq(ts.page, "troops", "%d: a tap on Garrison opens the Troops page" % w)
		if ts._scroll == null:
			_close()
			continue
		ts._scroll.scroll_vertical = 100000
		for i in range(3):
			await game.get_tree().process_frame
		check(ts._scroll.scroll_vertical > 0, "%d: the list scrolled down" % w)
		await _tap_on(ts._strip.find_child("Word", true, false))
		for i in range(3):
			await game.get_tree().process_frame
		eq(ts._scroll.scroll_vertical, 0, "%d: on the Troops page it scrolls back to the recruits" % w)
		ts.show_page("buildings")
		for i in range(3):
			await game.get_tree().process_frame
		eq(ts._strip.find_children("*", "Button", true, false).size(), 0, "%d: the strip has no button on the Buildings page" % w)
		var b := _build_button_in_view(ts)
		b.pressed.emit()
		check(ts.armed() == b, "%d: Build is armed" % w)
		var built: int = game.state["town"]["built"].size()
		await _tap_on(ts._strip.tiles()[0])
		check(ts.armed() == null, "%d: a tap on the strip disarms Build" % w)
		eq(game.state["town"]["built"].size(), built, "%d: and builds nothing" % w)
		ts.handle_back()
		eq(int(game.state["gold"]), gold, "%d: the strip spent no gold" % w)
		eq(game.state["town"]["garrison"], {"quay_guard": 12, "briar_scout": 8}, "%d: the garrison stays" % w)
		eq(game.state["army"], army, "%d: the army stays" % w)
		_close()

## The top bar keeps room for four more counters beside the gold, each a
## small icon with a number, at the desktop's 1280 units and with a cutout
## on one side. With them the bar still fits: nothing is clipped, Back to the
## map stays on the screen, and the words about the lanterns give way first.
func test_the_top_bar_has_room_for_four_more_counters() -> void:
	var TownIcon: Script = load("res://ui/town_icon.gd")
	for w in [1280, 1540, 1600]:
		_fresh(12345)
		var ts := _screen(true, false, w, 720)
		await game.get_tree().process_frame
		var gold: Control = ts._purse.get_node("Counter_gold")
		eq(_all_text(gold), "12345\n+500 a day", "%d: the gold as a number and the income" % w)
		check(gold.get_child(0) is Control and gold.get_child(0).get_script() == TownIcon, "%d: a coin before the gold" % w)
		for k in ["timber", "stone", "salt", "glass"]:
			ts.add_counter(TownIcon.new("hammer", 22), "999", k)
		ts._layout()
		for i in range(3):
			await game.get_tree().process_frame
		var bar: Control = ts._bar
		check(bar.get_combined_minimum_size().x <= w - 2 * ts.MARGIN + 0.5, "%d: the bar fits: %d" % [w, int(bar.get_combined_minimum_size().x)])
		var back := _exact(ts, "Back to the map")
		check(Rect2(0, 0, w, 720).encloses(back.get_global_rect()), "%d: Back to the map is on the screen" % w)
		check(back.get_global_rect().size.y >= UI.TOUCH, "%d: Back is a touch target" % w)
		for n in bar.find_children("*", "Label", true, false):
			var l := n as Label
			if l.is_visible_in_tree():
				check(l.get_minimum_size().x <= l.size.x + 1, "%d: label '%s' clipped" % [w, l.text])
		var chip: Rect2 = ts._purse.get_global_rect()
		check(chip.position.x > ts._pips.get_global_rect().end.x, "%d: the purse is clear of the lanterns" % w)
		check(not chip.intersects(back.get_global_rect()), "%d: the purse is clear of Back" % w)
		check(not chip.intersects(ts._panel.get_global_rect()), "%d: the purse is clear of the page" % w)
		_close()

## Every Build and Hire button gets its price from one place: the verb, a
## dot, the gold and a coin. On the cards at 1280 units a Build button keeps
## room for three more small icons with numbers, and a Hire button on a
## troop card keeps 80 pixels, room for two short ones.
func test_each_price_comes_from_one_place_with_room_to_spare() -> void:
	_fresh(9000)
	for k in ["hall", "briar", "stables"]:
		Town.restore(game.state["town"], k)
	game.state["town"]["pool"] = {"quay_guard": 12, "briar_scout": 9, "hillrunner": 6}
	var ts := _screen(true, false, 1280, 720)
	for pg in ["buildings", "troops"]:
		ts.show_page(pg)
		for i in range(4):
			await game.get_tree().process_frame
		var seen := 0
		for n in ts._scroll.find_children("*", "Button", true, false):
			var b := n as Button
			if not b.has_meta("cost"):
				check(not b.text.contains(" · "), "%s: '%s' has a price but no cost" % [pg, b.text])
				continue
			seen += 1
			eq(b.text, "%s · %d" % [b.get_meta("verb"), int(b.get_meta("cost"))], "%s: the price on '%s'" % [pg, b.text])
			check(b.icon != null, "%s: '%s' has a coin" % [pg, b.text])
			# The room beside the text, the coin and the materials it shows
			# already, whatever width the card gives the button. A material
			# that the button shows takes one pair of that room.
			var spare: float = b.size.x - b.get_minimum_size().x
			var shown: int = b.icon.shows.size() if b.icon is PriceIcon else 0
			if b.text.begins_with("Build"):
				check(spare >= (3 - shown) * ts.COST_PAIR, "%s: '%s' keeps %d px, room for three materials in all" % [pg, b.text, int(spare)])
			elif b.name.begins_with("Hire_"):
				check(spare >= 80.0 - shown * ts.COST_PAIR, "%s: '%s' keeps %d px, room for two short costs in all" % [pg, b.text, int(spare)])
		check(seen >= 3, "%s: %d priced buttons" % [pg, seen])
	ts.show_page("buildings")
	await game.get_tree().process_frame
	var b := _build_button_in_view(ts)
	b.pressed.emit()
	eq(b.text, "Tap again · %d" % int(b.get_meta("cost")), "the armed price")
	ts._disarm()
	eq(b.text, "Build · %d" % int(b.get_meta("cost")), "the price comes back")
	ts.open_hire_picker("quay_guard", 4)
	check(_exact(ts._dialog, "Hire 4 for 240 gold") != null, "the picker's long form")
	_close()

## At 1280 units a purchase button with materials fits its card, in the plain
## and the armed state: a Build button with gold and three materials, a troop
## card's Hire button with gold and bell bronze, and the Hire all button with
## bell bronze. The words and the price are not cut, the button stays inside
## its card, and the card and the page keep their width.
func test_prices_with_materials_fit_their_cards_at_1280() -> void:
	_fresh(9000)
	for k in ["hall", "briar", "stables", "belltower"]:
		Town.restore(game.state["town"], k)
	game.state["town"]["pool"] = {"quay_guard": 12, "hillrunner": 6, "bell_warden": 2}
	game.state["stock"] = {"timber": 4, "stone": 1, "bronze": 3}
	var ts := _screen(true, false, 1280, 720)
	ts.show_page("buildings")
	for i in range(4):
		await game.get_tree().process_frame
	var seen := 0
	for k in ts._cards:
		var b := _priced(ts._cards[k], "Build")
		if b == null:
			continue
		seen += 1
		var widths := [ts._cards[k].size.x, ts._panel.size.x]
		# No building uses three materials yet. This is the widest price that
		# one could have: four digits of gold and all three, one of them short.
		TownScreen.show_cost(b, "Build", 2400, false, {"timber": 2, "stone": 3, "bronze": 1}, {"stone": 2})
		await _fits_plain_and_armed(ts, ts._cards[k], b, widths, "%s Build" % k)
	check(seen >= 3, "%d Build buttons on cards" % seen)
	ts.show_page("troops")
	for i in range(4):
		await game.get_tree().process_frame
	for t in ["hillrunner", "bell_warden"]:
		var card: Control = ts._troop_card_node(t)
		var b: Button = null if card == null else card.find_child("Hire_" + t, true, false)
		check(b != null and b.icon is PriceIcon and b.icon.shows.has("bronze"), "%s: Hire shows its bell bronze" % t)
		if b == null:
			continue
		var widths := [card.size.x, ts._panel.size.x]
		await _fits_plain_and_armed(ts, card, b, widths, "%s %s" % [t, b.text])
		# The count follows the bronze in stock, so two digits of bronze is
		# already a rich town. Such a price still fits. This button opens the
		# picker and never arms, so only its plain state counts here.
		var n := 12 if t == "hillrunner" else 6
		var p := Materials.times(Creatures.price(t), n)
		TownScreen.show_cost(b, "Hire %d" % n, int(p["gold"]), false, Materials.materials_of(p), {"bronze": 9})
		await _fits_plain_and_armed(ts, card, b, widths, "%s Hire %d" % [t, n], false)
	var all := _priced(ts._scroll, "Hire all")
	check(all != null and all.icon is PriceIcon and all.icon.shows.has("bronze"), "Hire all shows its bell bronze")
	if all != null:
		var card: Control = ts._scroll.find_child("HireAll", true, false)
		await _fits_plain_and_armed(ts, card, all, [card.size.x, ts._panel.size.x], all.text)
	_close()

## The visible button on `root` with a price whose verb starts with `verb`.
func _priced(root: Node, verb: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.has_meta("cost") and String(b.get_meta("verb", "")).begins_with(verb):
			return b
	return null

## Checks that `b` shows its whole price inside `card`, then, if `arms`,
## arms it and checks again. `widths` holds the card's and the page's width
## from before the price was written, which both must keep.
func _fits_plain_and_armed(ts: Control, card: Control, b: Button, widths: Array, what: String, arms := true) -> void:
	for state in (["plain", "armed"] if arms else ["plain"]):
		if state == "armed":
			ts._arm(b)
			eq(b.text, "Tap again · %d" % int(b.get_meta("cost")), "%s: the armed price" % what)
		for i in range(3):
			await game.get_tree().process_frame
		check(b.get_minimum_size().x <= b.size.x + 0.5, "%s, %s: the words and the price fit: %d of %d px" % [what, state, int(b.get_minimum_size().x), int(b.size.x)])
		check(card.get_global_rect().grow(0.5).encloses(b.get_global_rect()), "%s, %s: the button is inside its card" % [what, state])
		check(absf(card.size.x - float(widths[0])) < 0.5, "%s, %s: the card keeps its width: %d, was %d" % [what, state, int(card.size.x), int(widths[0])])
		check(absf(ts._panel.size.x - float(widths[1])) < 0.5, "%s, %s: the page keeps its width" % [what, state])
		check(b.size.y >= UI.TOUCH, "%s, %s: a touch target" % [what, state])
	ts._disarm()
	for i in range(2):
		await game.get_tree().process_frame

## A purchase button that goes back from "Tap again" gets its price again
## through `show_cost`, so its verb, its cost and its text agree, as they did
## before the first tap. Back, the timeout and a disarm all put it back.
func test_a_disarmed_price_comes_back_through_one_place() -> void:
	_fresh(9000)
	game.state["town"]["pool"] = {"quay_guard": 8}
	var ts := _screen(true, false, 1280, 720)
	for pg in ["buildings", "troops"]:
		for way in ["back", "timeout", "disarm"]:
			ts.show_page(pg)
			for i in range(3):
				await game.get_tree().process_frame
			var b: Button = _build_button_in_view(ts) if pg == "buildings" else _button(ts._scroll, "Hire all")
			check(b != null, "%s: a priced button" % pg)
			if b == null:
				continue
			var verb: String = b.get_meta("verb")
			var cost := int(b.get_meta("cost"))
			b.pressed.emit()
			check(ts.armed() == b, "%s %s: armed" % [pg, way])
			match way:
				"back": ts.handle_back()
				"timeout": ts._disarm_if(ts._armed_at)
				"disarm": ts._disarm()
			var at := "%s %s" % [pg, way]
			check(ts.armed() == null, "%s: disarmed" % at)
			eq(b.get_meta("verb"), verb, "%s: the verb comes back" % at)
			eq(int(b.get_meta("cost")), cost, "%s: the cost stays" % at)
			eq(b.text, "%s · %d" % [verb, cost], "%s: the text matches the verb and the cost" % at)
			check(b.icon != null, "%s: the coin stays" % at)

## The town painting's mist, lights and gulls hold still once ambient motion
## has settled, a minute after the last touch, and move again after a touch.
func test_the_town_painting_settles_without_a_touch() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	var sound: Node = game.get_node("/root/Sound")
	var before: bool = sound.reduced_motion
	sound.reduced_motion = false
	_fresh()
	var ts := _screen(true)
	var vista: Control = ts.vista
	vista._process(0.1)
	var t: float = vista._t
	check(t > 0.0, "the painting moves after the town opens")
	Calm.pretend_idle(Calm.SETTLE_AFTER_MS + 1000)
	vista._process(0.1)
	vista._process(0.1)
	eq(vista._t, t, "settled, the painting holds still")
	Calm.touched()
	vista._process(0.1)
	check(vista._t > t, "a touch starts the motion again")
	sound.reduced_motion = before
	_close()

## The town painting moves 20 times a second on a 60 Hz screen, on every
## third frame, also when the frame times jitter a little round 1/60 s.
func test_the_town_painting_keeps_its_pace_when_frame_times_jitter() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	var sound: Node = game.get_node("/root/Sound")
	var before: bool = sound.reduced_motion
	sound.reduced_motion = false
	_fresh()
	var ts := _screen(true)
	var vista: Control = ts.vista
	Calm.touched()
	vista._process(0.1)
	var steps := 0
	for i in 60:
		vista._process(0.0166 if i % 2 == 0 else 0.0167)
		if vista._acc == 0.0:
			steps += 1
	check(steps >= 19 and steps <= 21, "60 frames of about 1/60 s: %d steps of the painting" % steps)
	sound.reduced_motion = before
	_close()

# --- Materials ------------------------------------------------------------------

## A building that lacks a material shows how many more it needs, with the
## material's picture and the picture of the site that sends it. Its Build
## button shows the materials with the lacking count in red. Before the
## market opens the card names the site. Once it opens, the card sells what
## is missing in two taps, and the card can then be built at once.
func test_a_building_that_lacks_a_material_shows_where_it_comes_from() -> void:
	_fresh(3000)
	var Info: Script = load("res://ui/town_buildings.gd")
	game.state["town"]["built"]["briar"] = true
	game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1}
	eq(Info.state(game.state, "stables"), "short", "the Hill Stables lack timber")
	eq(Info.state(game.state, "study"), "ready", "the Lamp Study has its stone")
	var ts := _screen(true)
	ts.show_page("buildings")
	var card: Control = ts._cards["stables"]
	var build := _button(card, "Build · 1400")
	check(build != null and build.disabled, "the Build button is off")
	check(build.icon is PriceIcon and build.icon.shows == {"timber": 1, "stone": 1}, "the button shows the materials")
	eq(build.icon.lacks, ["timber"] as Array[String], "the timber count is red")
	var miss: Control = card.find_child("Missing_timber", true, false)
	check(miss != null, "the card says timber is missing")
	if miss == null:
		_close()
		return
	check(_all_text(miss).contains("1 more timber needed"), _all_text(miss))
	check(_all_text(miss).contains("From the sawmill"), "it names the sawmill: " + _all_text(miss))
	eq((miss.find_child("Site", true, false) as TextureRect).texture, ResourceArt.texture("sawmill"), "it shows the sawmill")
	check(card.find_child("Trade_timber", true, false) == null, "no purchase before the market opens")
	check(card.find_child("Missing_stone", true, false) == null, "the stone is there")
	_close()
	game.state["town"]["built"]["market"] = true
	ts = _screen(true)
	ts.show_page("buildings")
	card = ts._cards["stables"]
	var trade: Button = card.find_child("Trade_timber", true, false)
	check(trade != null and trade.text == "Buy 1 · 200", "the card sells the missing timber")
	trade.pressed.emit()
	eq(Materials.have(game.state, "timber"), 0, "the first tap buys nothing")
	eq(ts.armed(), trade, "the first tap arms the purchase")
	trade.pressed.emit()
	eq(Materials.have(game.state, "timber"), 0, "a bounce right after the first tap buys nothing")
	await _wait_ms(TownScreen.get_script_constant_map()["ARM_BOUNCE_MS"] + 50)
	trade.pressed.emit()
	eq(Materials.have(game.state, "timber"), 1, "the second tap buys")
	eq(int(game.state["gold"]), 2800, "for 200 gold")
	await game.get_tree().process_frame
	card = ts._cards["stables"]
	build = _button(card, "Build · 1400")
	check(build != null and not build.disabled, "the card updates at once: the Stables can be built")
	check(card.find_child("Missing_timber", true, false) == null, "nothing is missing now")
	await _two_taps(build)
	check(game.state["town"]["built"].has("stables"), "the Stables are built")
	eq(game.state["stock"], {"timber": 0, "stone": 2, "bronze": 1}, "the Stables used 1 timber and 1 stone")
	eq(int(game.state["gold"]), 1400, "and 1400 gold")
	_close()

## A troop that costs bell bronze says so on its card. The card, Hire all
## and the picker stop at what the stock pays for, and show the whole price
## before the second tap.
func test_troops_that_cost_bell_bronze_stop_at_the_stock() -> void:
	_fresh(5000)
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["stables"] = true
	game.state["town"]["pool"] = {"quay_guard": 8, "hillrunner": 4}
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 2}
	var ts := _screen(true)
	ts.show_page("troops")
	var card := _troop_card_of(ts, "hillrunner")
	var needs: Control = card.find_child("Needs_bronze", true, false)
	check(needs != null and _all_text(needs).contains("1 each"), "the card says each costs 1 bell bronze")
	check(_troop_card_of(ts, "quay_guard").find_child("Needs_bronze", true, false) == null, "a Quay Guard costs gold only")
	var hire := _hire_button(ts, "hillrunner")
	eq(hire.text, "Hire 2 · 320", "the card hires what the bell bronze pays for")
	eq(hire.icon.shows, {"bronze": 2}, "the button shows the bell bronze")
	var all: Control = ts._scroll.find_child("HireAll", true, false)
	var row_btn: Button = null
	for b in all.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Hire") and b.is_visible_in_tree():
			row_btn = b
	check(row_btn != null and row_btn.icon is PriceIcon and row_btn.icon.shows == {"bronze": 2}, "Hire all shows the bell bronze it uses")
	ts.open_hire_picker("hillrunner")
	_exact(ts._dialog, "Max").pressed.emit()
	eq(ts.picker_count, 2, "the picker stops at the bell bronze")
	check(_exact(ts._dialog, "+").disabled, "plus stops at the stock")
	var body := _all_text(ts._dialog)
	check(body.contains("Your bell bronze pays for 2 of the 4."), body)
	check(body.contains("1 each · you have 2"), body)
	check(body.contains("2 bell bronze"), "the price names the bell bronze: " + body)
	var ok := _exact(ts._dialog, "Hire 2 for 320 gold")
	check(ok != null and ok.icon is PriceIcon and ok.icon.shows == {"bronze": 2}, "the picker's Hire shows the bell bronze")
	_exact(ts._dialog, "Cancel").pressed.emit()
	ts.open_hire_picker("quay_guard")
	_exact(ts._dialog, "Max").pressed.emit()
	var plain := _exact(ts._dialog, "Hire 8 for 480 gold")
	check(plain != null and plain.icon == null, "a troop for gold only has no picture on Hire")
	_exact(ts._dialog, "Cancel").pressed.emit()
	_hire_button(ts, "hillrunner").pressed.emit()
	_exact(ts._dialog, "Max").pressed.emit()
	_exact(ts._dialog, "Hire 2 for 320 gold").pressed.emit()
	eq(int(game.state["town"]["garrison"].get("hillrunner", 0)), 2, "two Hillrunners hired")
	eq(Materials.have(game.state, "bronze"), 0, "they used the bell bronze")
	eq(int(game.state["town"]["pool"]["hillrunner"]), 2, "two wait for more bell bronze")
	_close()

## The top bar shows gold and the three materials as counters made by
## `add_counter`, each with what arrives in the morning. A tap on the chip
## opens the panel with the market.
func test_the_town_top_bar_shows_the_materials() -> void:
	_fresh(2000)
	game.state["stock"] = {"timber": 7, "stone": 2, "bronze": 1}
	game.state["done"]["sawmill"] = true
	game.state["town"]["built"]["market"] = true
	for w in [1600, 1560, 1280]:
		var ts := _screen(true, false, w)
		for i in range(2):
			await game.get_tree().process_frame
		var chip: Control = ts.find_child("MoneyChip", true, false)
		var seen := []
		for k in ["timber", "stone", "bronze"]:
			var c: Control = ts._purse.get_node("Counter_" + k)
			var inc: Label = c.get_node("Income")
			seen.append([k, (c.get_node("Value") as Label).text, inc.text if inc.visible else ""])
			eq((c.get_child(0) as TextureRect).texture, ResourceArt.texture(k), "%d: %s has its picture" % [w, k])
			check(chip.get_global_rect().encloses(c.get_global_rect()), "%d: %s fits the chip" % [w, k])
		eq(seen, [["timber", "7", "+2"], ["stone", "2", ""], ["bronze", "1", ""]], "%d: stock and income" % w)
		eq(ts._purse.get_children().map(func(c): return String(c.name)), ["Counter_gold", "Counter_timber", "Counter_stone", "Counter_bronze"],
			"%d: the gold first, then the three materials" % w)
		var back := _button(ts, "Back to the map")
		check(not chip.get_global_rect().intersects(back.get_global_rect()), "%d: the chip clears Back" % w)
		check(chip.get_global_rect().end.x <= w, "%d: the chip is on screen" % w)
		check(chip.size.y >= UI.TOUCH - 0.5, "%d: the chip is a full touch target" % w)
		await _tap_on(chip)
		var panel: Node = ts.get_node_or_null("StockPanel")
		check(panel != null and panel.find_child("Buy_stone", true, false) != null, "%d: a tap on the chip opens the panel, which sells stone" % w)
		_close()

## The Steward page says in one line which building Hester skips for a
## lacking material and how much bell bronze the Defence plan keeps.
## When every building left lacks a material, the plan waits for them.
func test_the_steward_says_what_it_skips_and_keeps() -> void:
	_fresh(3000)
	game.state["town"]["plan"] = "defence"
	game.state["town"]["auto_build"] = true
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["stables"] = true
	game.state["stock"] = {"timber": 5, "stone": 0, "bronze": 3}
	var ts := _screen(true)
	ts.show_page("steward")
	await game.get_tree().process_frame
	var mats: Control = ts.find_child("StewardMaterials", true, false)
	check(mats != null, "the steward page has a line on materials")
	if mats != null:
		check(_all_text(mats.find_child("Skips", true, false)).contains("Skips the Bell Tower"), _all_text(mats))
		check(_all_text(mats.find_child("Keeps", true, false)) == "Keeps", "beside a skip the keep is a picture of each material and its count: " + _all_text(mats))
		var icon: TextureRect = mats.find_child("KeepIcon", true, false)
		check(icon != null, "the keep shows its materials beside a skip")
		if icon != null:
			eq((icon.texture as PriceIcon).shows, {"stone": 3, "bronze": 3}, "the keep shows 3 stone and 3 bell bronze")
	var next: Control = ts.find_child("NextBuilding", true, false)
	var chip: Control = next.find_child("Materials", true, false) if next != null else null
	check(chip != null, "the next building shows its materials on its picture")
	if chip != null:
		var icon: PriceIcon = (chip.get_child(0) as TextureRect).texture
		eq(icon.shows, Materials.materials_of(Town.price(next.get_meta("building"))), "the chip shows the building's materials")
	_named(ts, "Steward help").pressed.emit()
	var help: Control = ts._dialog.find_child("MaterialsHelp", true, false)
	check(help != null and _all_text(help).contains("She never buys them.")
		and _all_text(help).contains("Once the Hill Stables stand, she keeps 3 stone and 3 bell bronze for the Bell Tower and a Bell Warden."),
		"the help says Hester never buys materials and keeps stone and bell bronze once the Stables stand")
	_close()
	game.state["stock"] = {"timber": 5, "stone": 3, "bronze": 3}
	ts = _screen(true)
	ts.show_page("steward")
	await game.get_tree().process_frame
	mats = ts.find_child("StewardMaterials", true, false)
	check(mats != null and mats.find_child("Skips", true, false) == null, "nothing is skipped")
	if mats != null:
		eq(_all_text(mats), "Keeps 3 stone and 3 bell bronze", "alone, the keep names the stone and the bell bronze")
	_close()
	# Hester chooses after the morning's materials arrive, so timber that the
	# sawmill sends tonight is no reason to skip.
	game.state["town"]["built"].erase("stables")
	game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 3}
	game.state["done"]["sawmill"] = true
	var out: Dictionary = Forecast.outlook(game.state)
	eq(out["next"].get("key", ""), "stables", "the morning's timber pays for the Stables")
	eq(out["skipped"], [], "nothing is skipped")
	eq(out["tomorrow"]["built"], ["stables"], "the forecast builds them tomorrow")
	ts = _screen(true)
	ts.show_page("steward")
	await game.get_tree().process_frame
	check(ts.find_child("Skips", true, false) == null, "the page skips nothing")
	_close()
	game.state["done"].erase("sawmill")
	game.state["town"]["built"]["stables"] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	eq(Town.steward_next(game.state), {}, "every building left lacks a material")
	ts = _screen(true)
	ts.show_page("steward")
	await game.get_tree().process_frame
	eq(ts.find_child("Picture_belltower", true, false).tag, "Needs materials", "the plan's next building waits for materials")
	check(_all_text(ts).contains("3 more stone needed"), "it says what it lacks")
	check(ts.find_child("Skips", true, false) == null, "no building is skipped when none is built")
	_close()

## Thea plays with Auto-build on and the reserve at 0 and only ends days.
## On the first morning that the report says Hester waits for a material,
## the Steward card names the same building and the same material.
func test_the_steward_card_names_what_the_report_waits_for() -> void:
	game.new_game("spellcaster", 5)
	game.state["pending_story"] = ""
	game.state["town"]["auto_build"] = true
	game.state["town"]["reserve"] = 0
	var wait := {}
	for i in range(20):
		for line in game.end_day():
			if wait.is_empty():
				wait = Town.parse_waits_news(String(line))
		if not wait.is_empty():
			break
	check(not wait.is_empty(), "Hester waits for a material within 20 days")
	if wait.is_empty():
		return
	var ts := _screen(true)
	ts.show_page("steward")
	await game.get_tree().process_frame
	var card: Control = ts.find_child("NextBuilding", true, false)
	check(card != null, "the Steward page shows a building card")
	if card != null:
		eq(card.get_meta("building"), wait["key"], "day %d: the card names the building of the report" % int(game.state["day"]))
		var pic: Control = card.find_child("Picture_" + String(wait["key"]), true, false)
		eq(pic.tag if pic != null else "", "Needs materials", "the card says that it needs materials")
		var m: String = wait["missing"].keys()[0]
		var text := _all_text(card)
		check(text.contains(Materials.more_needed_text(m, int(wait["missing"][m]))), "the card names the material of the report: " + text)
		check(not text.contains("gold needed"), "the card gives no other reason: " + text)
	_close()

## Before the Hill Stables stand, the Defence plan keeps no bell bronze, and
## Hester may build the Anchor Forge with it. The help says when the keep
## starts, so it never promises bronze that she then spends.
func test_the_defence_keep_says_when_it_starts() -> void:
	_fresh(3000)
	game.state["town"]["plan"] = "defence"
	game.state["town"]["auto_build"] = true
	game.state["town"]["built"]["briar"] = true
	game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1}
	eq(Town.kept_for(game.state, "forge"), {}, "no keep before the Stables")
	eq(Town.steward_next(game.state).get("key", ""), "forge", "Hester builds the Forge with the only bronze")
	var ts := _screen(true)
	ts.show_page("steward")
	await game.get_tree().process_frame
	check(ts.find_child("Keeps", true, false) == null, "the page shows no keep before the Stables")
	_named(ts, "Steward help").pressed.emit()
	var help := _all_text(ts._dialog.find_child("MaterialsHelp", true, false))
	check(help.contains("Once the Hill Stables stand"), "the help says when the keep starts: " + help)
	_close()

## With Auto-build on, the pin over the painting and the "Next" tag on the
## Buildings page name the building that Hester builds next, as the Steward
## page does. When she skips the plan's next building for its materials, they
## follow her, not the plan. With Auto-build off they show the plan's choice.
func test_the_next_pin_follows_the_building_hester_builds() -> void:
	_fresh(3000)
	game.state["town"]["plan"] = "defence"
	game.state["town"]["auto_build"] = true
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["stables"] = true
	game.state["stock"] = {"timber": 5, "stone": 0, "bronze": 3}
	eq(Town.next_building(game.state["town"])["key"], "belltower", "the plan wants the Bell Tower")
	eq(Forecast.outlook(game.state)["tomorrow"]["built"], ["inn"], "Hester builds the Seaside Inn tomorrow")
	eq(Forecast.marked_next(game.state), "inn", "the town marks the Seaside Inn")
	var ts := _screen(true)
	ts.show_page("steward")
	await game.get_tree().process_frame
	eq(ts.find_child("NextBuilding", true, false).get_meta("building"), "inn", "the Steward page names the Seaside Inn")
	eq(ts._pin.text, "Next: Seaside Inn", "the pin names the same building")
	ts.show_page("buildings")
	await game.get_tree().process_frame
	var top := ""
	var best := INF
	for k in ts._cards:
		var y: float = ts._cards[k].get_global_rect().position.y
		if y < best:
			best = y
			top = k
	eq(top, "inn", "the first card is the building Hester builds next")
	eq(ts._cards["inn"].find_child("Picture_inn", true, false).tag, "Next", "it carries the Next tag")
	eq(ts._cards["belltower"].find_child("Picture_belltower", true, false).tag, "", "the skipped Bell Tower has no tag")
	ts.open_building("inn")
	eq(ts._dialog.find_child("Picture_inn", true, false).tag, "Next", "the closer look says Next too")
	_close()
	game.state["town"]["auto_build"] = false
	eq(Forecast.marked_next(game.state), "belltower", "without Auto-build the plan's choice is marked")
	ts = _screen(true)
	await game.get_tree().process_frame
	eq(ts._pin.text, "Plan suggests: Bell Tower", "pin: " + ts._pin.text)
	_close()
	game.state["town"]["auto_build"] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	eq(Town.steward_next(game.state), {}, "Hester has nothing to build")
	eq(Forecast.marked_next(game.state), "", "when every building lacks a material, no building is marked")
	ts = _screen(true)
	await game.get_tree().process_frame
	check(not ts._pin.visible, "the pin hides rather than name a building that she skips")
	_close()

## The materials line on the Steward page never says that Hester skips the
## building that the card above names as hers to build, because a site can
## send the material before that day. It still names another skipped
## building, and it is empty when the card names no building of hers.
func test_the_skip_line_never_names_the_building_she_builds() -> void:
	_fresh(3000)
	game.state["town"]["auto_build"] = true
	var ts := _screen(true)
	var out := {"next": {"key": "inn"}, "skipped": [{"key": "belltower", "missing": {"bronze": 2}}]}
	check(ts._steward_materials(out, "belltower") == null, "no skip line when the skipped building is the one shown")
	var row: Control = ts._steward_materials(out, "inn")
	var skips: Node = null if row == null else row.find_child("Skips", true, false)
	check(skips != null, "the line names a skipped building that is not the one shown")
	if skips != null:
		eq(TownScreen._label_of(skips).text, "Skips the Bell Tower", "the line names the Bell Tower")
	if row != null:
		row.free()
	check(ts._steward_materials(out, "") == null, "no skip line when the card names no building of hers")
	_close()

## A market purchase that would dip into the reserve asks the reserve
## question, as a build or a hire does: on a building card, in a building's
## closer look and in the panel of gold and materials. The first tap opens
## the question. Keep my reserve buys nothing, and Buy anyway buys once.
func test_a_market_purchase_into_the_reserve_asks_first() -> void:
	# 600 gold and a reserve of 500: 1 timber for 200 gold uses 100 of it.
	_fresh(600)
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["market"] = true
	game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1}
	var ts := _screen(true)
	ts.show_page("buildings")
	var trade: Button = ts._cards["stables"].find_child("Trade_timber", true, false)
	trade.pressed.emit()
	check(ts._dialog != null and _all_text(ts._dialog).contains("Use your reserve?"), "card: the first tap asks")
	eq(Materials.have(game.state, "timber"), 0, "card: nothing bought before the answer")
	var body := _all_text(ts._dialog)
	check(body.contains("Buying 1 timber costs 200 gold") and body.contains("uses 100 gold of the reserve") and body.contains("leaves 400 gold"),
		"card: the exact amounts: " + body)
	_exact(ts._dialog, "Keep my reserve").pressed.emit()
	eq(int(game.state["gold"]), 600, "card: Keep my reserve keeps the gold")
	eq(Materials.have(game.state, "timber"), 0, "card: and buys nothing")
	await game.get_tree().process_frame
	_cards_trade(ts, "stables", "timber").pressed.emit()
	_exact(ts._dialog, "Buy anyway").pressed.emit()
	eq(Materials.have(game.state, "timber"), 1, "card: Buy anyway buys")
	eq(int(game.state["gold"]), 400, "card: for 200 gold")
	_close()
	# The closer look of the Bell Tower: 3 stone for 600 gold with 900 gold.
	_fresh(900)
	for k in ["briar", "stables", "market"]:
		game.state["town"]["built"][k] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 1}
	ts = _screen(true)
	ts.show_page("buildings")
	ts.open_building("belltower")
	await game.get_tree().process_frame
	(ts._dialog.find_child("Trade_stone", true, false) as Button).pressed.emit()
	check(ts._dialog != null and _all_text(ts._dialog).contains("Use your reserve?"), "look: the first tap asks")
	check(_all_text(ts._dialog).contains("Buying 3 stone costs 600 gold"), "look: the exact amounts: " + _all_text(ts._dialog))
	_exact(ts._dialog, "Keep my reserve").pressed.emit()
	eq(Materials.have(game.state, "stone"), 0, "look: Keep my reserve buys nothing")
	eq(_look(ts), "CloserLook", "look: the closer look opens again")
	(ts._dialog.find_child("Trade_stone", true, false) as Button).pressed.emit()
	_exact(ts._dialog, "Buy anyway").pressed.emit()
	eq(Materials.have(game.state, "stone"), 3, "look: Buy anyway buys 3 stone")
	eq(int(game.state["gold"]), 300, "look: for 600 gold")
	await game.get_tree().process_frame
	eq(_look(ts), "CloserLook", "look: the closer look opens again after the purchase")
	_close()
	# The panel of gold and materials in the town.
	_fresh(600)
	game.state["town"]["built"]["market"] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	ts = _screen(true)
	ts.open_stock()
	var panel: Node = ts.get_node("StockPanel")
	await _wait_ms(StockPanel.CHOICE_DELAY_MS + 100)
	(panel.find_child("Buy_timber", true, false) as Button).pressed.emit()
	var q: Node = panel.find_child("ReserveQuestion", true, false)
	check(q != null and _all_text(q).contains("Use your reserve?"), "panel: the first tap asks")
	if q != null:
		check(_all_text(q).contains("uses 100 gold of the reserve"), "panel: the exact amounts: " + _all_text(q))
		_exact(q, "Buy anyway").pressed.emit()
		eq(Materials.have(game.state, "timber"), 0, "panel: the tap that opened the question cannot answer it")
		await _wait_ms(StockPanel.CHOICE_DELAY_MS + 100)
		_exact(q, "Keep my reserve").pressed.emit()
		await game.get_tree().process_frame
		eq(int(game.state["gold"]), 600, "panel: Keep my reserve keeps the gold")
		check(not is_instance_valid(q), "panel: the question closed")
	(panel.find_child("Buy_timber", true, false) as Button).pressed.emit()
	q = panel.find_child("ReserveQuestion", true, false)
	await _wait_ms(StockPanel.CHOICE_DELAY_MS + 100)
	if q != null:
		_exact(q, "Buy anyway").pressed.emit()
	eq(Materials.have(game.state, "timber"), 1, "panel: Buy anyway buys")
	eq(int(game.state["gold"]), 400, "panel: for 200 gold")
	_close()

## Android Back in the town closes the market's reserve question in the panel
## of gold and materials as Keep my reserve does, then the panel, and the
## player stays in the town on the same page.
func test_back_closes_the_market_question_then_the_panel_in_the_town() -> void:
	_fresh(600)
	game.state["town"]["built"]["market"] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	var ts := _screen(true)
	ts.show_page("buildings")
	ts.open_stock()
	var panel: Node = ts.get_node("StockPanel")
	await _wait_ms(StockPanel.CHOICE_DELAY_MS + 100)
	(panel.find_child("Buy_timber", true, false) as Button).pressed.emit()
	check(panel.find_child("ReserveQuestion", true, false) != null, "the purchase into the reserve asks")
	check(ts.handle_back(), "Back answers the question")
	await game.get_tree().process_frame
	check(panel.find_child("ReserveQuestion", true, false) == null, "Back closes the question")
	check(is_instance_valid(panel) and not panel.is_queued_for_deletion(), "the panel stays open")
	eq(int(game.state["gold"]), 600, "Back keeps the gold")
	eq(Materials.have(game.state, "timber"), 0, "and buys nothing")
	check(ts.handle_back(), "Back closes the panel")
	await game.get_tree().process_frame
	check(ts.get_node_or_null("StockPanel") == null, "the panel is closed")
	eq(ts.page, "buildings", "the page stays")
	check(ts.handle_back(), "the next Back goes to the Steward page")
	check(not ts.handle_back(), "and the one after leaves the town")
	_close()

func _cards_trade(ts: Control, building: String, m: String) -> Button:
	return ts._cards[building].find_child("Trade_" + m, true, false)

## The closer look of a building that lacks two materials fits a 720 px
## screen. A purchase at the market in the look opens it again with the new
## stock, so the look never offers to buy a material that is already there.
func test_the_closer_look_fits_and_updates_after_a_purchase() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(5000)
		game.state["town"]["built"]["briar"] = true
		game.state["town"]["built"]["stables"] = true
		game.state["town"]["built"]["market"] = true
		game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		ts.open_building("belltower")
		for i in range(3):
			await game.get_tree().process_frame
		var screen := Rect2(Vector2.ZERO, Vector2(w, 720))
		check(ts._dialog.find_child("Missing_stone", true, false) != null and ts._dialog.find_child("Missing_bronze", true, false) != null,
			"%d: the look names both materials" % w)
		for n in ts._dialog.find_children("*", "Button", true, false):
			var b := n as Button
			if b.is_visible_in_tree():
				check(screen.encloses(b.get_global_rect()), "%d: %s fits the screen: %s" % [w, b.text, str(b.get_global_rect())])
				check(b.get_global_rect().size.y >= UI.TOUCH, "%d: %s is %d px high" % [w, b.text, int(b.get_global_rect().size.y)])
		var trade: Button = ts._dialog.find_child("Trade_stone", true, false)
		eq(trade.text, "Buy 3 · 600", "%d: the look sells the missing stone" % w)
		await _two_taps(trade)
		eq(Materials.have(game.state, "stone"), 3, "%d: the look bought 3 stone" % w)
		for i in range(2):
			await game.get_tree().process_frame
		eq(_look(ts), "CloserLook", "%d: the look stays open" % w)
		check(ts._dialog.find_child("Missing_stone", true, false) == null, "%d: the look no longer asks for stone" % w)
		check(not is_instance_valid(trade), "%d: the old purchase button is gone" % w)
		var bronze: Button = ts._dialog.find_child("Trade_bronze", true, false)
		check(bronze != null, "%d: the look still sells the missing bell bronze" % w)
		if bronze != null:
			await _two_taps(bronze)
			for i in range(2):
				await game.get_tree().process_frame
		eq(game.state["stock"], {"timber": 0, "stone": 3, "bronze": 1}, "%d: each material bought once" % w)
		eq(int(game.state["gold"]), 4050, "%d: for 600 and 350 gold" % w)
		check(ts._dialog.find_child("Missing_bronze", true, false) == null, "%d: nothing is missing now" % w)
		var build := _button(ts._dialog, "Build")
		check(build != null and build.disabled, "%d: the look's Build button waits before it takes a tap" % w)
		await _wait_ms(TownScreen.get_script_constant_map()["BUILD_REPEAT_MS"] + 100)
		check(build != null and not build.disabled, "%d: then the Bell Tower can be built from the look" % w)
		_close()

## Arming a purchase of a material, or a Build button with materials, keeps
## the page as wide as it was, so the second tap lands where the first did.
func test_arming_a_purchase_with_materials_keeps_the_page_width() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(3000)
		game.state["town"]["built"]["briar"] = true
		game.state["town"]["built"]["market"] = true
		game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1}
		var ts := _screen(true, false, w, 720)
		ts.show_page("buildings")
		for i in range(3):
			await game.get_tree().process_frame
		var wide: float = ts._panel.size.x
		var trade: Button = ts._cards["stables"].find_child("Trade_timber", true, false)
		trade.pressed.emit()
		for i in range(3):
			await game.get_tree().process_frame
		eq(ts._panel.size.x, wide, "%d: arming the purchase keeps the width" % w)
		check(ts.armed() == trade, "%d: the purchase is still armed" % w)
		await _wait_ms(TownScreen.get_script_constant_map()["ARM_BOUNCE_MS"] + 50)
		trade.pressed.emit()
		eq(Materials.have(game.state, "timber"), 1, "%d: the second tap buys" % w)
		for i in range(3):
			await game.get_tree().process_frame
		var build := _button(ts._cards["stables"], "Build · 1400")
		check(build != null and not build.disabled and build.icon is PriceIcon and build.icon.shows == {"timber": 1, "stone": 1}
			and build.icon_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
			"%d: the Build button shows its materials after the coin" % w)
		wide = ts._panel.size.x
		build.pressed.emit()
		for i in range(3):
			await game.get_tree().process_frame
		eq(ts._panel.size.x, wide, "%d: arming Build keeps the width" % w)
		check(build.get_combined_minimum_size().x <= build.size.x + 1, "%d: the armed words fit the button" % w)
		ts.open_stock()
		check(ts.armed() == null, "%d: opening the materials panel disarms Build" % w)
		_close()

# --- Round 2: the full-screen town -------------------------------------------

## The first row of recruit cards is whole in every frame that draws: when
## the Troops tab opens, and after a hire, a change to Keep in town and a
## send. The page builds its cards again after each of these, and the cards
## must not show at their full height, cut off at the bottom of the list,
## for a frame or two before they fit.
func test_the_recruits_never_show_cut_off_for_a_frame() -> void:
	for w in [1280, 1560, 1600]:
		_fresh(4200)
		for k in Town.BUILDINGS:
			Town.restore(game.state["town"], k)
		game.state["town"]["pool"] = {"quay_guard": 6, "briar_scout": 4, "hillrunner": 2, "bell_warden": 1}
		game.state["town"]["garrison"] = {"quay_guard": 4}
		var ts := _screen(true, false, w, 720)
		for step in ["open", "hire", "keep", "send"]:
			match step:
				"open":
					ts.show_page("troops")
				"hire":
					ts._hire_some("quay_guard", 2, true)
				"keep":
					ts._troops_change("keep", "half")
				"send":
					ts._troops_at = -100000
					ts.call_troops()
			for f in range(4):
				await game.get_tree().process_frame
				var view: Rect2 = ts._scroll.get_global_rect()
				var grid: GridContainer = ts._scroll.find_child("Recruits", true, false)
				for card in grid.get_children():
					check(view.encloses(card.get_global_rect()), "%d %s, frame %d: the %s card shows whole: %s in %s" % [
						w, step, f, card.get_meta("troop"), str(card.get_global_rect()), str(view)])
		eq(int(game.state["town"]["garrison"]["quay_guard"]), 3, "%d: the send happened" % w)
		_close()

## A beginner at 1560x720 hires guards, keeps a quarter in town and sends the
## rest, all from the Troops tab and without a scroll. Every tap is a real
## press and release on the screen: the Hire button on the guards' card, the
## picker's Hire button, A quarter in the garrison strip and the Send button
## beside it. Each target is whole on the screen and at least a touch target
## high when the player taps it.
func test_a_beginner_hires_keeps_and_sends_without_a_scroll() -> void:
	# The headless window is small, and a press outside it reaches nothing,
	# so the window takes the phone's size while the test taps.
	var root := game.get_tree().root
	var window := root.size
	root.size = Vector2i(1560, 720)
	_fresh(1500)
	var hero: String = game.state["hero"]["name"]
	var army := int(game.state["army"][0]["count"])
	var ts := _screen(true, false, 1560, 720)
	ts.show_page("troops")
	for i in range(6):
		await game.get_tree().process_frame
	var screen := Rect2(0, 0, 1560, 720)
	var view: Rect2 = ts._scroll.get_global_rect()
	var strip: Rect2 = ts._strip.get_global_rect()
	var hire := _hire_button(ts, "quay_guard")
	check(view.encloses(hire.get_global_rect()) and hire.size.y >= UI.TOUCH, "the Hire button is whole in the list: %s" % str(hire.get_global_rect()))
	await _tap_on(hire)
	check(ts._dialog != null and ts._dialog.name == "Picker", "the tap opens the picker")
	var ok := _exact(ts._dialog, "Hire 8 for 480 gold")
	check(screen.encloses(ok.get_global_rect()), "the picker's Hire button is on the screen")
	await _tap_on(ok)
	for i in range(4):
		await game.get_tree().process_frame
	eq(game.state["town"]["garrison"], {"quay_guard": 8}, "eight guards wait in Saltmere")
	eq(ts._scroll.scroll_vertical, 0, "after the hire the list has not moved")
	eq(_strip_counts(ts), ["quay_guard:8"], "the strip shows the guards")
	# A tap this soon after the hire is the second tap of a double tap.
	await _wait_ms(TownScreen.get_script_constant_map()["BUILD_REPEAT_MS"] + 100)
	var quarter := _exact(ts._strip, "A quarter")
	check(strip.encloses(quarter.get_global_rect()) and quarter.size.y >= UI.TOUCH, "A quarter is whole in the strip")
	await _tap_on(quarter)
	eq(game.state["town"]["keep"], "quarter", "the tap keeps a quarter in town")
	var send := _send(ts)
	eq(send.text, "Send 6 to %s" % hero, "the Send button names the six who leave")
	check(strip.encloses(send.get_global_rect()) and send.size.y >= UI.TOUCH and not send.disabled, "the Send button is whole and on")
	await _tap_on(send)
	eq(int(game.state["army"][0]["count"]), army + 6, "six join the hero")
	eq(game.state["town"]["garrison"], {"quay_guard": 2}, "two stay in Saltmere")
	eq(_strip_counts(ts), ["quay_guard:2"], "the strip shows the two who stayed")
	check(_all_text(ts._strip).contains("6 joined %s" % hero), "the strip says who joined")
	eq(ts._scroll.scroll_vertical, 0, "the player never scrolled")
	_close()
	root.size = window

## The send controls fit the garrison strip at both phones and the desktop:
## with nobody in Saltmere, with four kinds and an army of seven groups, just
## after a send, and with the hero away. Every button is a whole touch
## target, no text is cut off or under 18 units, and the pictures keep clear
## of the controls.
func test_the_send_controls_fit_the_strip() -> void:
	var four := {"quay_guard": 12, "briar_scout": 8, "hillrunner": 4, "bell_warden": 2}
	var seven := [{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5}, {"type": "hillrunner", "count": 3},
		{"type": "moth_swarm", "count": 6}, {"type": "quay_guard", "count": 4}, {"type": "briar_scout", "count": 2},
		{"type": "hillrunner", "count": 1}]
	for w in [1280, 1560, 1600]:
		for c in ["empty", "seven groups", "sent", "away"]:
			_fresh(1500)
			game.state["town"]["garrison"] = {} if c == "empty" else four.duplicate()
			if c == "seven groups":
				game.state["army"] = seven.duplicate(true)
			var ts := _screen(c != "away", false, w, 720)
			ts.show_page("troops")
			if c == "sent":
				ts.call_troops()
			for i in range(4):
				await game.get_tree().process_frame
			var at := "%d %s" % [w, c]
			var r: Rect2 = ts._strip.get_global_rect()
			var controls: Control = ts._strip.find_child("SendControls", true, false)
			check(r.encloses(controls.get_global_rect()), "%s: the controls fit the strip" % at)
			var buttons := 0
			for n in controls.find_children("*", "Button", true, false):
				var b := n as Button
				buttons += 1
				check(r.encloses(b.get_global_rect()), "%s: '%s' is inside the strip" % [at, b.text])
				check(b.size.y >= UI.TOUCH, "%s: '%s' is %d tall" % [at, b.text, int(b.size.y)])
				check(b.get_combined_minimum_size().x <= b.size.x + 1, "%s: '%s' clipped" % [at, b.text])
				check(b.get_theme_font_size("font_size") >= 18, "%s: '%s' text is %d" % [at, b.text, b.get_theme_font_size("font_size")])
			eq(buttons, 4 if c == "sent" else 5, "%s: the three shares, Send and Auto-send" % at)
			for n in controls.find_children("*", "Label", true, false):
				var l := n as Label
				check(l.get_minimum_size().x <= l.size.x + 1, "%s: label '%s' clipped" % [at, l.text])
				check(l.get_theme_font_size("font_size") >= 18, "%s: label '%s' is %d" % [at, l.text, l.get_theme_font_size("font_size")])
			for tile in ts._strip.tiles():
				check(tile.size.x >= UI.TOUCH and tile.size.y >= UI.TOUCH, "%s: a picture is %s" % [at, str(tile.size)])
				check(not tile.get_global_rect().intersects(controls.get_global_rect()), "%s: a picture is clear of the controls" % at)
				check(r.encloses(tile.get_global_rect()), "%s: a picture fits the strip" % at)
			_close()

## While a full page covers the painting, the painting draws nothing at rest:
## no frame of its own and none of its light layers, and it stops its clock.
## The steward page shows the painting again, and its motion starts again.
func test_a_full_page_holds_the_painting_still() -> void:
	var sound: Node = game.get_node("/root/Sound")
	var reduced: bool = sound.reduced_motion
	sound.reduced_motion = false
	_fresh(1500)
	game.state["town"]["garrison"] = {"quay_guard": 4}
	var ts := _screen(true)
	var draws := [0]
	var count := func(): draws[0] += 1
	ts.vista.draw.connect(count)
	for c in ts.vista.get_children():
		(c as CanvasItem).draw.connect(count)
	await _wait_ms(300)
	check(draws[0] > 0, "the steward page: the painting moves (%d draws)" % draws[0])
	for pg in ["buildings", "troops", "hero"]:
		ts.show_page(pg)
		for i in range(3):
			await game.get_tree().process_frame
		draws[0] = 0
		await _wait_ms(400)
		eq(draws[0], 0, "%s: the covered painting draws nothing at rest" % pg)
		check(not ts.vista.is_processing(), "%s: the painting's clock stops" % pg)
	# A purchase on a full page changes the town, and the painting waits.
	ts.show_page("buildings")
	draws[0] = 0
	ts._build("inn")
	await _wait_ms(200)
	eq(draws[0], 0, "a build under a full page draws nothing in the painting")
	ts.show_page("steward")
	draws[0] = 0
	await _wait_ms(300)
	check(draws[0] > 0, "the steward page: the painting moves again")
	check(ts.vista.is_processing(), "and its clock runs")
	check(ts.vista.built.has("inn"), "the painting shows the inn built under the page")
	sound.reduced_motion = reduced
	_close()

## The Anchor Forge card shows the forge painting (assets/art/forge.png):
## the anvil and the furnace, with no drawn glow on top. No building picture
## draws a glow of its own.
func test_the_forge_card_shows_the_forge_painting() -> void:
	var Art: Script = load("res://assets/art/art.gd")
	eq(Art.BUILDINGS["forge"]["sheet"], "forge", "the forge has its own painting")
	for k in Art.BUILDINGS:
		check(not Art.BUILDINGS[k].has("glow"), "%s: no drawn glow" % k)
	var tex: AtlasTexture = Art.building("forge")
	eq(tex.atlas.resource_path, "res://assets/art/forge.png", "the forge picture comes from forge.png")
	eq(tex.region, Rect2(Vector2.ZERO, tex.atlas.get_size()), "the whole painting")
	_fresh(1500)
	var ts := _screen(true)
	ts.show_page("buildings")
	var pic: Control = ts._cards["forge"].find_child("Picture_forge", true, false)
	check(pic != null and pic.key == "forge", "the forge card has the forge picture")

## In town the spellbook covers the whole screen inside the safe area on an
## opaque backdrop, so no building shows. Its pages use the width at 1600,
## 1560 and 1280. Close and Android Back close it.
func test_the_spellbook_covers_the_town_at_every_width() -> void:
	for w in [1600, 1560, 1280]:
		_wren_high()
		var ts := _screen(true, false, w)
		ts.show_page("hero")
		_exact(ts, "Spellbook").pressed.emit()
		await game.get_tree().process_frame
		eq(BookChecks.problems(ts._dialog, _holder.get_global_rect()), [], "width %d" % w)
		check(ts.handle_back(), "width %d: Back closes the book" % w)
		check(ts._dialog == null, "width %d: the book is closed" % w)
		eq(ts.page, "hero", "width %d: the hero page stays" % w)
		_exact(ts, "Spellbook").pressed.emit()
		await game.get_tree().process_frame
		var close: Button = ts._dialog.find_child("Close", true, false)
		close.pressed.emit()
		check(ts._dialog == null, "width %d: Close closes the book" % w)
		_close()

## On a phone with a cutout the town screen keeps to the safe area, but the
## spellbook's backdrop covers the whole window, so no building shows in the
## strip beside the cutout. The pages stay inside the safe area.
func test_the_town_spellbook_backdrop_covers_the_strip_beside_a_cutout() -> void:
	_wren_high()
	var ts := _screen(true, false, 1232)
	var window: Rect2 = _holder.get_viewport().get_visible_rect()
	_holder.position = Vector2(window.size.x - 1232.0, 0)
	ts.show_page("hero")
	_exact(ts, "Spellbook").pressed.emit()
	await game.get_tree().process_frame
	eq(BookChecks.problems(ts._dialog, _holder.get_global_rect()), [], "the book in the safe area, the backdrop over the window")
	var back: Control = ts._dialog.get_node("Backdrop")
	check(back.get_global_rect().position.x <= 0.0, "the backdrop covers the strip beside the cutout: %s" % back.get_global_rect())
	_close()

## A spell that a building taught has a gold mark on its card on the Hero
## page until the spellbook opens. The mark does not come back.
func test_a_new_spell_card_is_marked_until_the_book_opens() -> void:
	_fresh(3000)
	game.state["stock"] = {"timber": 9, "stone": 9, "bronze": 9}
	check(Town.build(game.state, "study", false), "the Lamp Study is built")
	var ts := _screen(true, false, 1280)
	ts.show_page("hero")
	var row: Control = ts._scroll.find_child("Spells", true, false)
	var marked := []
	for c in row.find_children("Spell_*", "PanelContainer", true, false):
		var mark: Control = c.find_child("NewMark", true, false)
		if mark != null:
			marked.append(String(c.name).substr(6))
			check(c.get_global_rect().encloses(mark.get_global_rect()), "the mark sits on the card")
	eq(marked, ["mend"], "only the new spell is marked")
	var pic: Control = row.find_child("Spell_mend", true, false).find_child("SpellPicture", true, false)
	pic.tapped.emit(pic.key)
	var book: Control = ts._dialog.find_child("Spellbook", true, false)
	eq(book.fresh, ["mend"], "the book marks Mend")
	check(book.cards["mend"].find_child("NewMark", false, false) != null, "Mend's card in the book has the mark")
	check(book.cards["ward"].find_child("NewMark", false, false) == null, "a known spell has no mark")
	eq(Progression.unseen_spells(game.state), [], "the open book counts Mend as seen")
	ts.handle_back()
	await game.get_tree().process_frame
	eq(row.find_children("NewMark", "", true, false), [], "the mark on the Hero page is gone")
	ts.show_page("hero")
	row = ts._scroll.find_child("Spells", true, false)
	eq(row.find_children("NewMark", "", true, false), [], "the mark stays gone")
	_close()
