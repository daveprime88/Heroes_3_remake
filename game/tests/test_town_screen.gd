extends "res://tests/test_case.gd"
## The town screen and its forecasts, driven without a window. Buttons are
## pressed through their `pressed` signal, as a tap would. Saves are off.

var TownScreen: Script = load("res://ui/town_screen.gd")
var Forecast: Script = load("res://ui/town_forecast.gd")

var _holder: Control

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

## With gold to spare above the reserve, Build acts at once with no question.
func test_build_above_the_reserve_needs_no_question() -> void:
	_fresh(3000)
	var ts := _screen()
	ts.show_page("buildings")
	_button(ts, "Build · 1000").pressed.emit()
	check(ts._dialog == null, "no question")
	check(game.state["town"]["built"].has("inn") or game.state["town"]["built"].has("study"), "a 1000-gold building was built")
	eq(int(game.state["gold"]), 2000, "gold after building")
	_close()

## Every steward setting stays one tap away on the first panel: the plan,
## Auto-build, Auto-hire and the reserve. Each tap saves and redraws the
## panel. The plan and the reserve never turn on Auto-build or Auto-hire.
func test_steward_settings_change_with_one_tap() -> void:
	_fresh()
	var ts := _screen()
	var town: Dictionary = game.state["town"]
	var changes := [0]
	game.changed.connect(func(): changes[0] += 1)
	_button(ts, "Defence").pressed.emit()
	eq(town["plan"], "defence", "plan")
	_exact(ts, "1000").pressed.emit()
	eq(int(town["reserve"]), 1000, "reserve")
	eq([town["auto_build"], town["auto_recruit"]], [false, false], "plan and reserve leave automation off")
	_exact(ts, "Auto-build: Off").pressed.emit()
	eq(town["auto_build"], true, "Auto-build on")
	check(_exact(ts, "Auto-build: On") != null, "the panel shows Auto-build: On")
	_exact(ts, "Auto-hire: Off").pressed.emit()
	eq(town["auto_recruit"], true, "Auto-hire on")
	_exact(ts, "Auto-build: On").pressed.emit()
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
## "keep in town" share stays behind to defend the town.
func test_calling_troops_needs_the_town_or_a_post_and_keeps_the_share() -> void:
	_fresh()
	game.state["town"]["garrison"] = {"quay_guard": 8}
	game.state["town"]["keep"] = "quarter"
	var ts := _screen()
	ts.show_page("troops")
	check(_button(ts, "Send troops to the hero").disabled, "disabled away from town")
	ts.call_troops()
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 8, "nobody left from afar")
	_close()
	ts = _screen(false, true)
	eq(ts.page, "troops", "a signal post opens on the troops")
	var joins := []
	for tile in _tiles(ts._scroll.find_child("Joins", true, false)):
		joins.append([tile.type_key, tile.count])
	eq(joins, [["quay_guard", 6]], "the preview shows who joins")
	_button(ts, "Send troops to the hero").pressed.emit()
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 2, "a quarter stays")
	eq(int(game.state["army"][0]["count"]), 14 + 6, "six join the guards")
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
		for pg in ["buildings", "troops", "hero"]:
			ts.show_page(pg)
			await game.get_tree().process_frame
			check(ts._panel.size.x + 16 <= w * 0.5, "%d %s: panel width %d" % [w, pg, int(ts._panel.size.x)])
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
	check(_all_text(ts).contains("Family homes ready: 2 of 4"), "the steward counts the homes")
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

## Tapping a building in the painting opens its card, and the card's building
## is ringed in the painting.
func test_tapping_a_building_in_the_painting_opens_its_card() -> void:
	_fresh()
	var ts := _screen()
	var r: Rect2 = ts.vista.screen_rect(ts.vista.PLACES["inn"]["rect"])
	eq(ts.vista.place_at(r.get_center()), "inn", "the inn is under its centre")
	ts.vista.place_tapped.emit("inn")
	eq(ts.page, "buildings", "the buildings page opens")
	eq(ts.vista.focus_key, "inn", "the inn is ringed")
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

## A new town spends nothing overnight. All three switches start off and
## the preview shows the next morning's income without a purchase.
func test_a_new_town_is_manual_and_says_so() -> void:
	_fresh()
	var ts := _screen()
	check(_exact(ts, "Auto-build: Off") != null, "Auto-build: Off is shown")
	check(_exact(ts, "Auto-hire: Off") != null, "Auto-hire: Off is shown")
	var text := _all_text(ts)
	check(_exact(ts, "Auto-send: Off") != null, "Auto-send is visible without scrolling")
	check(text.contains("Manual spending"), text)
	check(text.contains("+500 income · 2000 gold in town"), text)
	check(ts.steward_line(Forecast.outlook(game.state)).contains("Turn on Auto-build or Auto-hire"), "Hester explains how to opt in")
	check(ts._pin.text.begins_with("Plan suggests: "), "pin: " + ts._pin.text)
	_close()
	var garrison: Dictionary = game.state["town"]["garrison"].duplicate()
	game.end_day()
	eq(game.state["town"]["garrison"], garrison, "nobody hired overnight")
	eq(game.state["town"]["built"].keys(), ["barracks"], "nothing built overnight")

## With Auto-hire on, the steward panel names the next purchase and its day,
## so the player sees what Hester spends before it happens.
func test_auto_hire_shows_the_next_expected_purchase() -> void:
	_fresh()
	var ts := _screen()
	_exact(ts, "Auto-hire: Off").pressed.emit()
	var text := _all_text(ts)
	check(text.contains("Next: hire 8 Quay Guards · 480 gold"), text)
	check(text.contains("Tomorrow, into the garrison."), text)
	_exact(ts, "Auto-build: Off").pressed.emit()
	text = _all_text(ts)
	check(text.contains("Next: Town Hall · 1500 gold"), text)
	# The tag over the painting moves with the deferred layout.
	await game.get_tree().process_frame
	check(ts._pin.text == "Next: Town Hall", "pin: " + ts._pin.text)
	_close()

## The recorded flow: hire four of eight Quay Guards with Half, then send
## them to the hero. The picker shows the price and the gold left. The hire
## saves at once but moves nobody. The send button waits at the top.
func test_hire_half_of_one_kind_then_send_them_to_the_hero() -> void:
	_fresh(1500)
	var ts := _screen(true)
	ts.show_page("troops")
	var army := int(game.state["army"][0]["count"])
	var changes := [0]
	game.changed.connect(func(): changes[0] += 1)
	_exact(ts, "Hire Quay Guards").pressed.emit()
	check(ts._dialog != null, "the picker opens")
	check(_all_text(ts._dialog).contains("Price: 60 gold  ·  Gold left: 1440"), _all_text(ts._dialog))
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
	var text := _all_text(ts)
	check(text.contains("You hired 4 Quay Guards. They wait in Saltmere until you send them to the hero."), text)
	_button(ts, "Send troops to the hero").pressed.emit()
	eq(int(game.state["army"][0]["count"]), army + 4, "four join the hero")
	check(not _all_text(ts).contains("You hired"), "the note goes once they are sent")
	_close()

## Plus and minus stay between one and what the gold buys. Max uses all the
## gold and warns that it reaches into the reserve. Cancel spends nothing.
func test_picker_limits_and_cancel() -> void:
	_fresh(300)
	var ts := _screen()
	ts.show_page("troops")
	_exact(ts, "Hire Quay Guards").pressed.emit()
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
	_exact(ts, "Hire Quay Guards").pressed.emit()
	_exact(ts._dialog, "Max").pressed.emit()
	_exact(ts._dialog, "Hire 8 for 480 gold").pressed.emit()
	var body := _all_text(ts._dialog)
	check(body.contains("Hiring 8 Quay Guards costs 480 gold") and body.contains("uses 280 gold of the reserve") and body.contains("leaves 220 gold"), body)
	_exact(ts._dialog, "Keep my reserve").pressed.emit()
	eq(int(game.state["gold"]), 700, "nothing spent after no")
	_exact(ts, "Hire Quay Guards").pressed.emit()
	_exact(ts._dialog, "Max").pressed.emit()
	_exact(ts._dialog, "Hire 8 for 480 gold").pressed.emit()
	_exact(ts._dialog, "Hire anyway").pressed.emit()
	eq(int(game.state["gold"]), 220, "gold after yes")
	eq(int(game.state["town"]["garrison"].get("quay_guard", 0)), 8, "eight hired")
	_close()

## Auto-send is a separate switch on the troops page. A save without the key
## reads as Off. The text says what happens at Saltmere, at a signal post and
## after a lost battle. Keep in town never turns it on. A manual hire with
## Auto-send on still moves nobody until the player sends them.
func test_auto_send_is_a_separate_switch_with_its_effect_explained() -> void:
	_fresh(1500)
	game.state["town"].erase("auto_send")
	var ts := _screen(true)
	ts.show_page("troops")
	check(_exact(ts, "Auto-send: Off") != null, "a missing key reads as Off")
	check(_all_text(ts).contains("A lost battle sends nobody."), "Off explains the loss case")
	_exact(ts, "Half").pressed.emit()
	eq(game.state["town"].get("auto_send", false), false, "Keep in town leaves Auto-send off")
	_exact(ts, "Auto-send: Off").pressed.emit()
	eq(game.state["town"]["auto_send"], true, "Auto-send on")
	var text := _all_text(ts)
	check(text.contains("when the hero reaches Saltmere or a signal post") and text.contains("After a lost battle they join before the retry."), text)
	var army := int(game.state["army"][0]["count"])
	_exact(ts, "None").pressed.emit()
	_exact(ts, "Hire Quay Guards").pressed.emit()
	_exact(ts._dialog, "Hire 1 for 60 gold").pressed.emit()
	eq(int(game.state["army"][0]["count"]), army, "a manual hire sends nobody")
	check(_all_text(ts).contains("Auto-send also sends them"), "the note mentions Auto-send")
	_close()

## When Keep in town holds every hired troop, the note after the hire names it
## as the reason the send button is off, and it promises no Auto-send.
func test_hire_notice_explains_a_kept_hire() -> void:
	for auto in [false, true]:
		_fresh(1500)
		game.state["town"]["keep"] = "quarter"
		game.state["town"]["auto_send"] = auto
		var ts := _screen(true)
		ts.show_page("troops")
		_exact(ts, "Hire Quay Guards").pressed.emit()
		_exact(ts._dialog, "Hire 1 for 60 gold").pressed.emit()
		var notice: Control = ts._scroll.get_child(0).get_child(0).get_child(0)
		var text := _all_text(notice)
		var send := _exact(notice, "Send troops to the hero")
		check(send != null and send.disabled, "auto_send=%s: the send button is off because the guard is kept" % auto)
		check(text.contains("Keep in town holds them in Saltmere") and text.contains("Set Keep in town to None"),
			"auto_send=%s: the note names Keep in town as the reason: %s" % [auto, text])
		check(not text.contains("Auto-send also sends them"), "auto_send=%s: no Auto-send promise for a kept guard: %s" % [auto, text])
		_close()

## At both landscape phone sizes, no button or one-line label is cut off or
## pushed off screen on the steward page, the troops page after a hire, or
## the picker.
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
			var root: Node = ts._dialog if step == "picker" else ts._panel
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
	_exact(ts, "Auto-send: Off").pressed.emit()
	var town: Dictionary = game.state["town"]
	check(town["auto_send"] and not town["auto_build"] and not town["auto_recruit"], "only Auto-send enabled")
	ts.show_page("troops")
	_exact(ts, "Auto-send: On").pressed.emit()
	ts.show_page("steward")
	check(_exact(ts, "Auto-send: Off") != null, "steward reflects the change")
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

## Each level-up choice is a card with its picture, its level, its name and
## what it gives as on the level-up card: the number before and after. Two
## cards share a row. An odd last card is as wide as the list.
func test_hero_choice_cards_show_what_each_choice_gives() -> void:
	_thea_high()
	var ts := _screen()
	ts.show_page("hero")
	var picks: Array = game.state["hero"]["picks"]
	var grid: Control = ts._scroll.find_child("Picks", true, false)
	eq(grid.get_child_count(), 6, "three rows of two")
	for i in range(picks.size()):
		var card: Control = ts._scroll.find_child("Pick_%d" % i, true, false)
		check(card != null, "card %d" % i)
		if card == null:
			continue
		var pic: Control = card.find_child("PickPicture", true, false)
		eq(pic.key, picks[i]["pick"], "card %d: the picture of the choice" % i)
		eq(pic.ribbon, "Level %d" % int(picks[i]["level"]), "card %d: the level ribbon" % i)
		check(_all_text(card).contains(Progression.UPGRADES[picks[i]["pick"]]["name"]), "card %d: the name" % i)
	var last: Control = ts._scroll.find_child("Pick_6", true, false)
	check(last.get_parent() != grid and last.custom_minimum_size.x > 2.0 * ts._card_width(), "the seventh card is wide")
	# Knowledge at level 4: the mana without it and with it.
	var sim: Dictionary = game.state.duplicate(true)
	sim["hero"]["picks"][2]["pick"] = ""
	var fig: Control = ts._scroll.find_child("Pick_2", true, false).find_child("Figure", true, false)
	eq(fig.find_child("Value", true, false).text, "%d → %d" % [int(Progression.stats(sim)["max_mana"]), int(game.stats()["max_mana"])], "the Knowledge figure")
	check(_all_text(fig).contains("Mana"), "the figure counts mana")
	# Starfall at level 5: its damage at Thea's Power, as the level-up card shows.
	var star: Control = ts._scroll.find_child("Pick_3", true, false).find_child("Figure", true, false)
	eq(star.find_child("Value", true, false).text, str(Creatures.spell_amount("starfall", int(game.stats()["power"]))), "the Starfall figure")
	_close()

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
## the hero page.
func test_spell_tiles_open_the_book_at_that_spell() -> void:
	_wren_high()
	var ts := _screen()
	ts.show_page("hero")
	var row: Control = ts._scroll.find_child("Spells", true, false)
	var shown := []
	for c in row.get_children():
		if c.name.begins_with("Spell_"):
			shown.append(String(c.name).substr(6))
	eq(shown, game.stats()["spells"], "one tile for each known spell")
	var saved: String = game.snapshot()
	var sound := game.get_node("/root/Sound")
	var reduced: bool = sound.reduced_motion
	for still in [false, true]:
		sound.reduced_motion = still
		var pic: Control = row.find_child("Spell_starfall", true, false).get_child(0)
		eq(pic.corner, "%d mana" % int(Creatures.SPELLS["starfall"]["cost"]), "the mana cost on the picture")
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
	eq(game.snapshot(), saved, "browsing changes nothing")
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
					check(ts._panel.size.x + 16 <= w * 0.5, "%s: panel width %d" % [at, int(ts._panel.size.x)])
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
		for pair in [[0, 1], [2, 3]]:
			var a := _exact(ts._scroll.find_child("Pick_%d" % pair[0], true, false), "Swap")
			var b := _exact(ts._scroll.find_child("Pick_%d" % pair[1], true, false), "Swap")
			eq(int(a.get_global_rect().position.y), int(b.get_global_rect().position.y), "%d: Swap buttons of cards %d and %d" % [w, pair[0], pair[1]])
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

## An odd last piece of equipment is as wide as the list, as an odd last
## choice card is.
func test_an_odd_last_equipment_card_is_wide() -> void:
	_wren_high()
	game.state["hero"]["artifacts"] = ["compass", "cloak", "lamp"]
	var ts := _screen()
	ts.show_page("hero")
	var grid: Control = ts._scroll.find_child("Equipment", true, false)
	var last: Control = ts._scroll.find_child("Equipment_lamp", true, false)
	eq(grid.get_child_count(), 2, "two cards share a row")
	check(last != null and last.get_parent() != grid and last.custom_minimum_size.x > 2.0 * ts._card_width(), "the third card is wide")
	_close()

## Back or Keep my reserve on the reserve question returns to the picker with
## the chosen count, and spends nothing.
func test_reserve_question_returns_to_the_picker() -> void:
	for way in ["back", "keep"]:
		_fresh(700)
		var ts := _screen()
		ts.show_page("troops")
		_exact(ts, "Hire Quay Guards").pressed.emit()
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

## The first enabled Build button inside the visible part of the list.
func _build_button_in_view(ts: Control) -> Button:
	var view: Rect2 = ts._scroll.get_global_rect()
	for n in ts._panel.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with("Build ·") and not b.disabled and view.encloses(b.get_global_rect()):
			return b
	return null

## After a manual build, the Build buttons of the other affordable buildings
## stay in view. A second tap at once, as in a double tap, builds nothing.
func test_build_leaves_other_build_buttons_in_view() -> void:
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
		b.pressed.emit()
		var built: int = game.state["town"]["built"].size()
		var gold := int(game.state["gold"])
		for i in range(6):
			await game.get_tree().process_frame
		var next := _build_button_in_view(ts)
		check(next != null, "%d: a Build button is in view after the build" % w)
		if next != null:
			next.pressed.emit()
			eq(game.state["town"]["built"].size(), built, "%d: buildings after a second tap at once" % w)
			eq(int(game.state["gold"]), gold, "%d: gold after a second tap at once" % w)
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
			var before := _exact(ts, title + ": Off").get_global_rect()
			var reserve := _exact(ts, "1000").get_global_rect()
			_exact(ts, title + ": Off").pressed.emit()
			for i in range(4):
				await game.get_tree().process_frame
			var after := _exact(ts, title + ": On").get_global_rect()
			check(after.position.distance_to(before.position) < 1.0, "%d: %s moved from %s to %s" % [w, title, before.position, after.position])
			check(_exact(ts, "1000").get_global_rect().position.distance_to(reserve.position) < 1.0, "%d: the reserve moved after %s" % [w, title])
			_exact(ts, title + ": On").pressed.emit()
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
	eq(ts.vista.focus_key, "hall", "the hall is ringed in Saltmere")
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

## Every unit in town is a picture with a count: each hire row, the army on
## the Troops and Hero pages, and the troops that would join. A tap on one
## shows its strengths as icons with the numbers from the creature table.
func test_every_unit_row_has_a_picture() -> void:
	_fresh(1500)
	game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 4}
	game.state["town"]["garrison"] = {"quay_guard": 3}
	game.state["army"] = [{"type": "quay_guard", "count": 14}, {"type": "hillrunner", "count": 2}]
	var ts := _screen(true)
	ts.show_page("troops")
	for t in ["quay_guard", "briar_scout"]:
		var tile: Control = ts._scroll.find_child("Hire_" + t, true, false)
		check(tile != null, "%s: the hire row has a picture" % t)
		if tile != null:
			eq(tile.count, int(game.state["town"]["pool"][t]), "%s: the picture counts who is ready" % t)
			check(tile.label_text().contains("ready"), "%s: the band says ready" % t)
	var army: Control = ts._scroll.find_child("Army", true, false)
	var seen := []
	for tile in _tiles(army):
		seen.append([tile.type_key, tile.count])
	eq(seen, [["quay_guard", 14], ["hillrunner", 2]], "the army on the troops page")
	var joins := []
	for tile in _tiles(ts._scroll):
		if tile.count == 3:
			joins.append(tile.type_key)
	check("quay_guard" in joins, "the guards that would join show as a picture")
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
				check(ts._panel.size.x + 16 <= w * 0.5, "%d %s: panel width %d" % [w, step, int(ts._panel.size.x)])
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
## benefit row or a hire tile scrolls the list and opens nothing. The list
## stays where the finger left it.
func test_a_swipe_opens_nothing_and_keeps_the_scroll() -> void:
	for w in [1280, 1600]:
		_fresh(1500)
		game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 4}
		var ts := _screen(true, false, w, 720)
		var spots := [["buildings", func(): return ts._cards["hall"].find_child("Picture_hall", true, false)],
			["buildings", func(): return ts._cards["hall"].find_child("Name", true, false)],
			["buildings", func(): return ts._cards["inn"].find_child("Benefit", true, false)],
			["troops", func(): return ts._scroll.find_child("Hire_quay_guard", true, false)],
			["troops", func(): return ts._scroll.find_child("Hire_quay_guard", true, false).get_parent().get_child(1).get_child(0)]]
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
			# A tap on the same control still works after the swipe.
			ts._scroll.scroll_vertical = 0
			for i in range(3):
				await game.get_tree().process_frame
			if c.name != "Benefit":
				await _tap_on(c)
				check(_look(ts) != "none", "%d: a tap on the %s after a swipe opens its look" % [w, c.name])
				ts.handle_back()
		_close()

## A tap on the small picture of a needed building opens that building's
## look and rings that building in Saltmere, not the card's own building.
func test_a_needs_picture_rings_the_needed_building() -> void:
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
	eq(ts.vista.focus_key, "briar", "the Briar Range is ringed in Saltmere")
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
		eq(ts.vista.focus_key, "briar", "a tap on the %s rings the Briar Range" % part)
		eq(ts.get_children().filter(func(n): return n is Control and String(n.get_meta("look", "")) == "CloserLook" and not n.is_queued_for_deletion()).size(),
			1, "a tap on the %s leaves one closer look" % part)
		ts.handle_back()
		ts._close_dialog()
	_close()

## A tap on a card outside its pictures and buttons rings the building in
## Saltmere and leaves the list where it is.
func test_a_tap_on_a_card_rings_its_building_without_moving_the_list() -> void:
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
		eq(ts.vista.focus_key, card.get_meta("building"), "the tapped card's building is ringed")
		eq(ts._scroll.scroll_vertical, top, "the list did not jump")
	_close()

## The look of a building that waits for two buildings says it needs both.
func test_a_locked_look_counts_the_buildings_it_needs() -> void:
	_fresh(1500)
	var ts := _screen(true)
	ts.open_building("belltower")
	var text := _all_text(ts._dialog)
	check(text.contains("Build the buildings it needs first."), text)
	game.state["town"]["built"]["hall"] = true
	ts.open_building("belltower")
	text = _all_text(ts._dialog)
	check(text.contains("Build the building it needs first."), text)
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

## A look opened from the steward page rings the building only while the
## look is open, and a build from it leaves no ring behind.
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
	eq(ts.vista.focus_key, "inn", "a build on the buildings page rings the new building")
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

## A planned purchase on the steward page is a tap target the size of its
## whole row, so a finger that hits the words opens the look too.
func test_steward_rows_are_whole_tap_targets() -> void:
	for w in [1280, 1600]:
		_fresh(1500)
		var ts := _screen(true, false, w, 720)
		for i in range(4):
			await game.get_tree().process_frame
		var thumb: Control = ts._panel.find_child("Picture_hall", true, false)
		var row: Control = thumb.get_parent()
		check(row.size.y >= 36 and row.size.x >= 200, "%d: the row is %s" % [w, str(row.size)])
		check(thumb.size.y >= 36, "%d: the picture is %s" % [w, str(thumb.size)])
		var words: Control = row.get_child(row.get_child_count() - 2)
		await _tap_on(words)
		eq(_look(ts), "CloserLook", "%d: a tap on the words opens the look" % w)
		ts.handle_back()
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
## building the player can build now has a hammer on its picture, the hire
## rows show the weekly growth and the troops in town as icons, and the
## troops that join or stay show as pictures without a sentence that repeats them.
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
	var row: Control = ts._scroll.find_child("Hire_quay_guard", true, false).get_parent()
	var kinds := []
	for n in row.find_children("*", "Control", true, false):
		if n.get_script() == load("res://ui/town_icon.gd"):
			kinds.append(n.kind)
	check("growth" in kinds and "house" in kinds, "the hire row icons: %s" % str(kinds))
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
