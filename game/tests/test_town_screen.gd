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

func _all_text(root: Node) -> String:
	var parts := []
	for n in root.find_children("*", "Label", true, false):
		if (n as Label).is_visible_in_tree():
			parts.append((n as Label).text)
	return "\n".join(parts)

## The steward forecast must say exactly what ending the day will do, or the
## player plans around a promise the game breaks. This runs Game.end_day()
## after the forecast, with a salt mine, and compares gold, buildings and troops.
func test_forecast_matches_the_real_next_day() -> void:
	_fresh(2600)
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
## daily building, daily recruiting and the reserve.
func test_steward_settings_change_with_one_tap() -> void:
	_fresh()
	var ts := _screen()
	var town: Dictionary = game.state["town"]
	_button(ts, "Defence").pressed.emit()
	eq(town["plan"], "defence", "plan")
	_button(ts, "Build: On").pressed.emit()
	eq(town["auto_build"], false, "building paused")
	_button(ts, "Recruit: On").pressed.emit()
	eq(town["auto_recruit"], false, "recruiting paused")
	check(ts.steward_line(Forecast.outlook(game.state)).contains("paused"), "Hester says she is paused")
	_button(ts, "Build: Paused").pressed.emit()
	eq(town["auto_build"], true, "building on again")
	_button(ts, "1000").pressed.emit()
	eq(int(town["reserve"]), 1000, "reserve")
	_close()

## Hester tells the player when she will spend nothing tomorrow and on which
## day the next building becomes affordable, and when tomorrow's gold covers it.
func test_steward_says_whether_tomorrow_covers_the_plan() -> void:
	_fresh(0)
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
	check(_button(ts, "Call troops").disabled, "disabled away from town")
	ts.call_troops()
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 8, "nobody left from afar")
	_close()
	ts = _screen(false, true)
	eq(ts.page, "troops", "a signal post opens on the troops")
	check(_all_text(ts).contains("Joins the army: 6 Quay Guards"), "the preview names who joins")
	_button(ts, "Call troops").pressed.emit()
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 2, "a quarter stays")
	eq(int(game.state["army"][0]["count"]), 14 + 6, "six join the guards")
	_close()

## The hero page says what a swap would change before the player taps it,
## and the swap is free and immediate.
func test_hero_swap_shows_its_effect_and_retrains_free() -> void:
	_fresh()
	game.state["hero"]["xp"] = 60
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"}]
	var ts := _screen()
	ts.show_page("hero")
	var text := _all_text(ts)
	check(text.contains("Swapping: -1 Attack, +1 Morale"), "swap preview")
	check(text.contains("Ember Bolt") and text.contains("Taught by"), "spells still to learn say where")
	var gold := int(game.state["gold"])
	_button(ts, "Swap to this").pressed.emit()
	eq(game.state["hero"]["picks"][0]["pick"], "leadership", "pick swapped")
	eq(int(game.state["gold"]), gold, "free")
	_close()

## When the Lamp Study teaches a spell that Wren took at a level, the hero
## page says where else the spell comes from and offers the other card as a
## upgrade that loses nothing. The swap keeps the spell and costs no gold.
func test_hero_page_offers_a_swap_that_loses_nothing_when_a_building_teaches_a_chosen_spell() -> void:
	_fresh()
	game.state["hero"]["xp"] = 60
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["defense", "spell:mend"], "pick": "spell:mend"}]
	Town.restore(game.state["town"], "study")
	var ts := _screen()
	ts.show_page("hero")
	var text := _all_text(ts)
	check(text.contains("A spell you chose is now taught elsewhere too"), "the page points out the upgrade")
	check(text.contains("Also from the Lamp Study."), "the chosen card names the building")
	check(text.contains("You also know Mend from the Lamp Study, so you keep it. Swapping gains +1 Defence and loses nothing."), "the other card explains the swap")
	check(text.contains("Army") and text.contains("Magic"), "each card names its kind")
	var gold := int(game.state["gold"])
	_button(ts, "Swap to this").pressed.emit()
	eq(game.state["hero"]["picks"][0]["pick"], "defense", "pick swapped")
	check("mend" in game.stats()["spells"], "Mend is still in the spellbook")
	eq(int(game.state["gold"]), gold, "free")
	check(not _all_text(ts).contains("A spell you chose is now taught elsewhere too"), "the hint goes once the swap is made")
	_close()

## A swap to a spell the hero already knows from a building gains nothing, so
## the hero page explains why and shows no swap button for it.
func test_hero_page_hides_a_swap_that_gains_nothing() -> void:
	_fresh()
	game.state["hero"]["xp"] = 60
	game.state["hero"]["picks"] = [{"level": 2, "offers": ["attack", "spell:mend"], "pick": "attack"}]
	Town.restore(game.state["town"], "study")
	var ts := _screen()
	ts.show_page("hero")
	check(_all_text(ts).contains("You already know Mend from the Lamp Study. This swap would gain nothing."), "the card says why")
	check(_button(ts, "Swap to this") == null, "no swap button")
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
