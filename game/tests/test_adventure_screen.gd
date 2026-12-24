extends "res://tests/test_case.gd"
## The adventure screen in the scene tree: journeys across rests, troop calls,
## the minimap and the sidebar layout. `run_adventure_tests.gd` runs it,
## because layout and input need real frames.

const Adventure := preload("res://ui/adventure.gd")
const DayChange := preload("res://ui/day_change.gd")
const UnitTile := preload("res://ui/unit_tile.gd")
const TownScreen := preload("res://ui/town_screen.gd")
const BookChecks := preload("res://tests/book_checks.gd")

const Journey := preload("res://ui/journey.gd")

var tree: SceneTree
var holder: Control
var adv: Control
var reached_log: Array = []
var days_log: Array = []
var walks_log: Array = []

## Builds a fresh adventure screen. `setup` changes the new game before the
## screen reads it.
func _make(cls: String, hero: Vector2i, setup: Callable = func(): pass, width: int = 1600) -> void:
	for c in holder.get_children():
		c.free()
	game.new_game(cls, 77)
	game.state["pending_story"] = ""
	setup.call()
	game.state["hero"]["pos"] = [hero.x, hero.y]
	game._reveal_around(hero)
	holder.size = Vector2(width, 720)
	adv = Adventure.new()
	adv.walk_step_time = 0.0
	adv.day_change_scale = 0.0
	holder.add_child(adv)
	reached_log = []
	days_log = []
	walks_log = []
	adv.reached.connect(func(r, _o): reached_log.append(r))
	adv.day_ended.connect(func(n): days_log.append(n))
	adv.map.walk_requested.connect(func(p, _c, _t): walks_log.append(p))
	adv.map.hero_px = adv.map._center(hero)
	adv.map.center_on(adv.map.hero_px, true)
	game.changed.emit()
	await _frames(3)

func _frames(n: int) -> void:
	for i in range(n):
		await tree.process_frame

## Taps a map tile as a player would: the view moves there first if needed.
func _tap_cell(cell: Vector2i) -> void:
	var mv: Control = adv.map
	var px: Vector2 = mv._center(cell) - mv.cam
	if not Rect2(Vector2(40, 90), mv.size - Vector2(80, 180)).has_point(px):
		mv.center_on(mv._center(cell), true)
		px = mv._center(cell) - mv.cam
	mv._tap(px)

func _click(ctrl: Control, at: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		ctrl.gui_input.emit(e)
		if ctrl.has_method("_gui_input"):
			ctrl._gui_input(e)

func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1

func _sheet() -> Control:
	for c in holder.get_children():
		if c.has_meta("hero_sheet") and not c.is_queued_for_deletion():
			return c
	return null

# --- Journeys --------------------------------------------------------------

## A walk that cannot finish today stops when the moves run out, keeps the
## destination and offers one "Camp and walk on" action. Without this the
## player must find and tap the far place again after every rest.
func test_far_walk_keeps_the_destination_when_moves_run_out() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 12)
	var goal := Vector2i(12, 7)
	_tap_cell(goal)
	check(adv._info.text.contains("tomorrow, day 2"), "the preview names the arrival day: " + adv._info.text)
	_tap_cell(goal)
	await _frames(1)
	check(game.hero_pos() != World.START, "the hero walked today's part")
	check(not _adjacent(game.hero_pos(), goal), "the hero has not arrived yet")
	eq(adv.journey.get("goal", Vector2i(-1, -1)), goal, "kept destination")
	eq(adv.map.preview_goal, goal, "the map still shows the rest of the way")
	check(adv._action.visible, "the journey action shows")
	eq(adv._action_btn.text, "Camp and walk on", "the action when out of moves")

## One tap ends exactly one day, collects the town's income once and walks on
## to the destination, where the scholar's offer opens as usual.
func test_camp_and_walk_on_rests_once_and_arrives() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 12)
	var goal := Vector2i(12, 7)
	_tap_cell(goal)
	_tap_cell(goal)
	var day := int(game.state["day"])
	var gold := int(game.state["gold"])
	await adv.walk_on()
	eq(int(game.state["day"]), day + 1, "days after one tap")
	eq(days_log.size(), 1, "day_ended signals")
	eq(int(game.state["town"]["last_day"]), day + 1, "the town processed the new day once")
	check(int(game.state["gold"]) != gold, "the day's income or building changed the gold")
	check(_adjacent(game.hero_pos(), goal), "the hero stands by the scholar")
	check(adv.journey.is_empty(), "the journey ends on arrival")
	check("@scholar:scholar_road" in reached_log, "the scholar's offer opens: %s" % [reached_log])
	check(adv._info.text.contains("\nDay %d" % (day + 1)), "the hint gives the day's news after the next step: " + adv._info.text)

## A journey that needs several more days still ends only one day per tap,
## and stops again when the moves run out.
func test_camp_and_walk_on_never_skips_two_days() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 0)
	var goal := Vector2i(13, 1)
	_tap_cell(goal)
	_tap_cell(goal)
	eq(game.hero_pos(), World.START, "no step fits with 0 moves")
	var day := int(game.state["day"])
	await adv.walk_on()
	eq(int(game.state["day"]), day + 1, "one day per tap")
	check(game.hero_pos() != World.START and game.hero_pos() != goal, "the hero walked one day's part")
	check(not adv.journey.is_empty(), "the journey remains for the next day")
	eq(adv._action_btn.text, "Camp and walk on", "the action is offered again")

## If the only road closed overnight, the tap still rests once but the hero
## does not move, and the hint says why. A lost path is never walked blind.
func test_closed_road_overnight_stops_the_journey() -> void:
	await _make("guardian", Vector2i(12, 10), func():
		game.state["companion"] = "bram"
		game.set_flag("bridge_mended")
		game.state["hero"]["mp"] = 2)
	var goal := Vector2i(18, 10)
	_tap_cell(goal)
	_tap_cell(goal)
	var stood: Vector2i = game.hero_pos()
	check(not adv.journey.is_empty(), "a journey is stored")
	game.state["flags"].erase("bridge_mended")
	var day := int(game.state["day"])
	await adv.walk_on()
	eq(int(game.state["day"]), day + 1, "one rest")
	eq(game.hero_pos(), stood, "the hero stays put")
	check(adv.journey.is_empty(), "the journey is cancelled")
	check(adv._info.text.contains("No way leads"), "the hint explains: " + adv._info.text)

## A longer way after a rest needs one more tap, so the player sees the new
## route and its arrival day before the hero commits to it. That tap does
## not end another day.
func test_longer_detour_waits_for_the_player() -> void:
	await _make("guardian", Vector2i(12, 9), func():
		game.state["companion"] = "odile"
		game.state["done"]["bridge_sentries"] = true
		game.set_flag("bridge_mended")
		game.state["hero"]["mp"] = 0)
	var goal := Vector2i(18, 12)
	_tap_cell(goal)
	_tap_cell(goal)
	game.state["flags"].erase("bridge_mended")
	var day := int(game.state["day"])
	await adv.walk_on()
	eq(game.hero_pos(), Vector2i(12, 9), "the hero waits for consent")
	eq(adv._action_btn.text, "Take the new way", "the action asks about the detour")
	check(adv._info.text.contains("You arrive on day %d, not today." % (day + 2)), "the hint names the later arrival: " + adv._info.text)
	check(adv.map.preview_goal == goal and not adv.map.preview.is_empty(), "the new route is shown")
	await adv.walk_on()
	eq(int(game.state["day"]), day + 1, "consent does not end another day")
	check(game.hero_pos() != Vector2i(12, 9), "the hero takes the new way")

## A guard on the route stops the walk and starts the usual guard question.
## The journey ends, so the next tap cannot walk past the guard.
func test_guard_on_the_route_stops_the_journey() -> void:
	await _make("guardian", World.START)
	_tap_cell(Vector2i(8, 3))
	_tap_cell(Vector2i(8, 3))
	check("@battle:glade_wisps" in reached_log, "the guard question opens: %s" % [reached_log])
	check(adv.journey.is_empty(), "the journey ends at the guard")
	check(adv._info.text.contains("Guards ahead: a pack of fog wisps"), "the hint names the guard: " + adv._info.text)

## The cancel button clears the destination and the drawn route.
func test_cancel_clears_the_journey() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 12)
	_tap_cell(Vector2i(12, 7))
	_tap_cell(Vector2i(12, 7))
	adv._cancel_btn.pressed.emit()
	check(adv.journey.is_empty(), "no journey")
	check(adv.map.preview.is_empty(), "no drawn route")
	check(not adv._action.visible, "the journey action hides")

## A plain End day keeps the destination. The next morning the action says
## Walk on, and the hint shows the news instead of yesterday's advice.
func test_end_day_keeps_the_journey_and_renews_the_hint() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 12)
	_tap_cell(Vector2i(12, 7))
	_tap_cell(Vector2i(12, 7))
	game.state["hero"]["mp"] = 0
	adv._end_day()
	check(not adv.journey.is_empty(), "the journey survives the rest")
	eq(adv._action_btn.text, "Walk on", "the morning action")
	check(adv._info.text.begins_with("Walk on to") and adv._info.text.contains("\nDay 2"), "the hint shows the next step and the new day: " + adv._info.text)
	check(not adv._info.text.contains("Out of moves"), "yesterday's advice is gone")

## While the map draws the way to another place, the journey's Walk on button
## hides. The hint after End day then describes the drawn way and never names
## the hidden button.
func test_end_day_hint_never_names_a_hidden_walk_on() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 12)
	var goal := Vector2i(12, 7)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	check(not adv.journey.is_empty(), "a journey is kept")
	adv.look_at_goal()
	await _frames(1)
	check(adv.map.preview_goal != goal and not adv.map.preview.is_empty(), "the map draws the way to another place")
	game.state["hero"]["mp"] = 0
	adv._end_day()
	await _frames(1)
	check(not adv._action.visible, "the journey button hides")
	check(not adv._info.text.contains("Walk on"), "the hint names a hidden button: " + adv._info.text)
	check(adv._info.text.contains("Tap it again"), "the hint describes the drawn way: " + adv._info.text)
	check(not adv.journey.is_empty(), "the journey survives the rest")

## A previewed place that needed a camp yesterday is described again after a
## rest, so the hint does not promise the wrong arrival day.
func test_preview_hint_is_renewed_after_a_rest() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 4)
	_tap_cell(Vector2i(12, 7))
	check(adv._info.text.contains("tomorrow"), "before the rest: " + adv._info.text)
	adv._end_day()
	check(adv._info.text.contains("arrival today"), "after the rest: " + adv._info.text)

## With a route planned, a tap on the blue candle next to the hero uses the
## candle and clears the route. The hint line then gives its idle words, not
## the words of the route that is gone. A route that Goal planned goes the
## same way.
func test_a_cleared_route_takes_its_hint_with_it() -> void:
	await _make("guardian", Vector2i(28, 11), func(): game.state["hero"]["mp"] = 20)
	var candle: Vector2i = World.object_by_id("candle_quill")["pos"]
	var goal := Vector2i(-1, -1)
	for c in [Vector2i(26, 11), Vector2i(26, 10), Vector2i(26, 12), Vector2i(28, 9), Vector2i(27, 13)]:
		if game.is_explored(c) and game.object_at(c).is_empty() and adv.map.preview_to(c)["ok"]:
			goal = c
			break
	adv.map.clear_preview()
	check(goal.x >= 0, "a free place two steps away")
	_tap_cell(goal)
	check(adv._info.text.begins_with("Walk here: "), "the route's hint: " + adv._info.text)
	_tap_cell(candle)
	eq(reached_log.size(), 1, "the tap uses the candle")
	check(adv.map.preview.is_empty(), "the route is gone")
	eq(adv._info.text, Adventure.HINT, "the hint line gives its idle words")
	adv.look_at_goal()
	if not adv.map.preview.is_empty():
		check(adv._info.text.begins_with("Goal: "), "Goal's hint: " + adv._info.text)
		_tap_cell(candle)
		eq(adv._info.text, Adventure.HINT, "after Goal's route goes, the hint line gives its idle words")
	# A hint that is not about the route stays when the route goes.
	_tap_cell(goal)
	adv._info.text = "Something else."
	adv.map.clear_preview()
	eq(adv._info.text, "Something else.", "other words stay")

## After a rest with a route planned, the hint line gives the route's words
## and the day's news below them. When a tap on the candle next to the hero
## clears the route, the route's words go and the news stays.
func test_a_cleared_route_takes_its_hint_with_it_after_a_rest() -> void:
	await _make("guardian", Vector2i(28, 11), func(): game.state["hero"]["mp"] = 20)
	var candle: Vector2i = World.object_by_id("candle_quill")["pos"]
	var goal := Vector2i(-1, -1)
	for c in [Vector2i(26, 11), Vector2i(26, 10), Vector2i(26, 12), Vector2i(28, 9), Vector2i(27, 13)]:
		if game.is_explored(c) and game.object_at(c).is_empty() and adv.map.preview_to(c)["ok"]:
			goal = c
			break
	adv.map.clear_preview()
	check(goal.x >= 0, "a free place two steps away")
	_tap_cell(goal)
	game.state["hero"]["mp"] = 0
	adv._end_day()
	await _frames(2)
	var lines: PackedStringArray = adv._info.text.split("\n")
	check(lines[0].contains("moves, arrival today") and lines.size() == 2, "the route's words and the news: " + adv._info.text)
	var news: String = lines[lines.size() - 1]
	check(news.begins_with("Day "), "the news: " + news)
	_tap_cell(candle)
	eq(reached_log.size(), 1, "the tap uses the candle")
	check(adv.map.preview.is_empty(), "the route is gone")
	check(not adv._info.text.contains(lines[0]), "the route's words go: " + adv._info.text)
	check(adv._info.text.begins_with(Adventure.HINT), "the hint line gives its idle words: " + adv._info.text)
	check(adv._info.text.ends_with(news), "the news stays: " + adv._info.text)

## While a story or a level-up covers the map, Walk on does nothing, so a
## story event is never skipped.
func test_walk_on_waits_while_a_story_is_open() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 0)
	_tap_cell(Vector2i(12, 7))
	_tap_cell(Vector2i(12, 7))
	var cover := Control.new()
	holder.add_child(cover)
	var day := int(game.state["day"])
	await adv.walk_on()
	eq(int(game.state["day"]), day, "no rest while covered")
	cover.free()

# --- Troops ----------------------------------------------------------------

## With automatic transfers on, a signal post calls the troops and names
## who joined and who stays. It does not open the town screen.
func test_signal_post_calls_troops_in_one_step() -> void:
	await _make("guardian", Vector2i(21, 8), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["town"]["auto_send"] = true
		game.state["town"]["keep"] = "quarter"
		game.state["town"]["garrison"] = {"quay_guard": 20})
	var before := int(game.state["army"][0]["count"])
	_tap_cell(Vector2i(21, 9))
	eq(int(game.state["army"][0]["count"]), before + 15, "quay guards after the call")
	check(not "@reinforce" in reached_log, "the town screen does not open")
	check(adv._info.text.contains("15 Quay Guards") and adv._info.text.contains("5 Quay Guards"), "the hint names who joined and who stays: " + adv._info.text)
	check(not adv._action.visible, "no second call is offered straight away")
	game.state["town"]["garrison"]["quay_guard"] = 13
	game.changed.emit()
	check(adv._action.visible and adv._action_btn.text == "Call them to the army", "new recruits can be called")
	adv._action_btn.pressed.emit()
	check(int(game.state["army"][0]["count"]) > before + 15, "the second call adds the new recruits")

## A new player can collect Hester's whole first group in one tap at a signal
## post. The town keeps its gold reserve even when every guard joins the hero.
func test_first_call_sends_every_recruit_by_default() -> void:
	await _make("guardian", Vector2i(21, 8), func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["town"]["auto_recruit"] = true
		game.end_day())
	var before := int(game.state["army"][0]["count"])
	var gold := int(game.state["gold"])
	check(gold >= int(game.state["town"]["reserve"]), "the reserve survived recruitment")
	eq(adv.nearby_station(), "waypoint", "the town panel recognises the post")
	_tap_cell(Vector2i(21, 9))
	eq(reached_log, ["@reinforce"], "the post opens the troop controls")
	eq(int(game.state["army"][0]["count"]), before, "automatic hiring does not send troops")
	adv._action_btn.pressed.emit()
	eq(int(game.state["army"][0]["count"]), before + 8, "all eight guards joined")
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 0, "no hidden garrison")
	eq(int(game.state["gold"]), gold, "calling paid recruits costs nothing")

## Visiting town lets the player inspect the garrison before moving anyone.
func test_town_keeps_recruits_until_asked() -> void:
	await _make("guardian", Vector2i(3, 10), func(): game.state["town"]["garrison"] = {"briar_scout": 8})
	var before: Array = game.state["army"].duplicate(true)
	adv._use_object(World.object_by_id("town"))
	eq(reached_log, ["@town"], "the town opens")
	eq(game.state["army"], before, "the army stayed unchanged")
	eq(game.state["town"]["garrison"], {"briar_scout": 8}, "the garrison stayed unchanged")

## Automatic transfers bring recruits into the army before town opens.
func test_town_calls_troops_then_opens() -> void:
	await _make("guardian", Vector2i(3, 10), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"briar_scout": 8})
	adv._use_object(World.object_by_id("town"))
	eq(reached_log, ["@town"], "the town opens")
	var scouts := 0
	for a in game.state["army"]:
		if a["type"] == "briar_scout":
			scouts = int(a["count"])
	eq(scouts, 7 + 8, "all scouts joined the main hero")

func _count(kind: String) -> int:
	for a in game.state["army"]:
		if a["type"] == kind:
			return int(a["count"])
	return 0

## Walks from the hero to `goal` as a second tap on the map would.
func _walk_to(goal: Vector2i) -> void:
	var found: Dictionary = game.find_path(game.hero_pos(), goal, true)
	await adv._walk(found["path"], found["costs"], found.get("target", {}))
	await _frames(1)

## The tiles on the joined card, by kind: [count, badge].
func _card_tiles() -> Dictionary:
	var out := {}
	var card: Control = adv.joined_card()
	if card == null:
		return out
	var stack: Array = [card]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and n.get_script() == preload("res://ui/unit_tile.gd"):
			out[n.type_key] = [n.count, n.badge]
		stack.append_array(n.get_children())
	return out

## With Auto-send on, the road past the signal post picks up the troops that
## wait in town. The card shows each kind with the army's new count and a
## green "+8", the hint line names them, and the walk goes on to its goal
## without opening the town.
func test_auto_send_collects_troops_while_passing_a_post() -> void:
	# One tile east of the start, which counts as at Saltmere.
	await _make("guardian", World.START + Vector2i(1, 0), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8})
	var guards := _count("quay_guard")
	await _walk_to(Vector2i(13, 10))
	eq(game.hero_pos(), Vector2i(13, 10), "the walk went on to its goal")
	eq(_count("quay_guard"), guards + 8, "eight guards joined on the road")
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 0, "nobody waits in town")
	eq(reached_log, [], "the town does not open")
	eq(_card_tiles(), {"quay_guard": [guards + 8, "+8"]}, "the card shows the guards and the green count")
	var card: Control = adv.joined_card()
	check(card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the card takes no taps")
	check(card.get_rect().end.y < adv.map.size.y / 2.0 - 40.0, "the card stays clear of the hero")
	check(adv._info.text.begins_with("Joined the army at the signal post: 8 Quay Guards."), "the hint names who joined: " + adv._info.text)
	eq(adv._joined, {"quay_guard": 8}, "the army strip marks the new guards")
	check(not adv._action.visible, "no call is offered for troops already sent")

## Auto-send off: the road past the post leaves the troops in town, as before.
func test_passing_a_post_without_auto_send_sends_nobody() -> void:
	await _make("guardian", World.START, func(): game.state["town"]["garrison"] = {"quay_guard": 8})
	var guards := _count("quay_guard")
	await _walk_to(Vector2i(13, 10))
	eq(_count("quay_guard"), guards, "the army is unchanged")
	eq(int(game.state["town"]["garrison"]["quay_guard"]), 8, "the guards wait in town")
	check(adv.joined_card() == null, "no card")
	eq(adv._info.text, adv.HINT, "the hint line is the usual one")

## A post with nobody to send shows no card and no message, and a full army
## takes no new kind.
func test_passing_a_post_with_nobody_to_send_shows_nothing() -> void:
	await _make("guardian", World.START, func(): game.state["town"]["auto_send"] = true)
	await _walk_to(Vector2i(13, 10))
	check(adv.joined_card() == null, "no card for an empty garrison")
	eq(adv._info.text, adv.HINT, "the hint line is the usual one")
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["army"] = []
		for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "fog_wisp", "coal_sprite"]:
			game.state["army"].append({"type": t, "count": 1})
		game.state["town"]["garrison"] = {"reed_drake": 3})
	await _walk_to(Vector2i(13, 10))
	check(adv.joined_card() == null, "no card when the army has no room")
	eq(int(game.state["town"]["garrison"]["reed_drake"]), 3, "the drakes wait in town")

## The garrison setting keeps its share in town. The hint says why some stay.
func test_passing_a_post_keeps_the_garrison_share() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["keep"] = "half"
		game.state["town"]["garrison"] = {"quay_guard": 8})
	var guards := _count("quay_guard")
	await _walk_to(Vector2i(13, 10))
	eq(_count("quay_guard"), guards + 4, "half the guards joined")
	eq(_card_tiles(), {"quay_guard": [guards + 4, "+4"]}, "the card shows the four that joined")
	check(adv._info.text.contains("Keep in town holds some back."), "the hint says why some stay: " + adv._info.text)

## A walk aimed at the post itself collects on the way in and makes no second,
## empty call on arrival.
func test_walking_to_the_post_calls_once() -> void:
	# One tile east of the start, which counts as at Saltmere.
	await _make("guardian", World.START + Vector2i(1, 0), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8})
	var guards := _count("quay_guard")
	await _walk_to(Vector2i(9, 9))
	check(_adjacent(game.hero_pos(), Vector2i(9, 9)), "the hero stands at the post")
	eq(_count("quay_guard"), guards + 8, "eight guards joined once")
	eq(reached_log, [], "the town does not open")
	check(adv._info.text.contains("Joined the army at the signal post"), "the hint keeps who joined: " + adv._info.text)
	check(not adv._info.text.contains("No spare troops"), "no empty second call: " + adv._info.text)
	# A tap on the post later still answers.
	adv._use_object(World.object_by_id("post_road"))
	check(adv._info.text.contains("No spare troops"), "a later tap on the post answers: " + adv._info.text)

## A walk that runs out of moves next to the post collects there and keeps its
## journey. After Camp and walk on, new troops join on the next step past the
## post, and the hint keeps the day's news under them.
func test_passing_a_post_when_stopping_and_after_a_camp() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8}
		game.state["hero"]["mp"] = 10)
	var guards := _count("quay_guard")
	await _walk_to(Vector2i(13, 10))
	eq(game.hero_pos(), Vector2i(9, 10), "the moves ran out beside the post")
	eq(_count("quay_guard"), guards + 8, "the guards joined before the stop")
	check(not adv.journey.is_empty(), "the journey is kept")
	eq(adv._action_btn.text, "Camp and walk on", "the journey action")
	# Hester hires more overnight, and the next step still passes the post.
	game.state["town"]["garrison"]["quay_guard"] = 5
	await adv.walk_on()
	await _frames(1)
	eq(game.hero_pos(), Vector2i(13, 10), "the walk arrived the next day")
	eq(_count("quay_guard"), guards + 13, "five more joined on the next day")
	eq(_card_tiles(), {"quay_guard": [guards + 13, "+5"]}, "the card shows the second group")
	check(adv._info.text.contains("5 Quay Guards") and adv._info.text.contains("\nDay 2"), "the hint keeps the day's news: " + adv._info.text)

## Troops that join mid-walk refresh the sidebar. The journey box keeps what
## it showed when the walk began, because its stored route counts from the
## start of the walk. Here the walk uses every move, so a count from the
## moves left after the post would wrongly say "tomorrow".
func test_journey_box_holds_still_while_troops_join() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8}
		game.state["hero"]["mp"] = 18)
	adv.walk_step_time = 0.03
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(13, 10), true)
	eq(int(found["costs"].back()), 18, "the walk uses every move")
	adv._walk(found["path"], found["costs"], {})
	await _frames(1)
	check(adv.map.walking, "the walk is under way")
	var shown: bool = adv._action.visible
	var box: String = adv._action_text.text
	var guard := 0
	while adv.map.walking and guard < 300:
		check(adv._action.visible == shown and adv._action_text.text == box,
			"the journey box changed while walking: %s %s" % [adv._action.visible, adv._action_text.text])
		await _frames(1)
		guard += 1
	eq(game.hero_pos(), Vector2i(13, 10), "the walk arrived today")
	check(adv._info.text.contains("8 Quay Guards"), "the guards joined on the way: " + adv._info.text)

## A second walk past the post collects again, and a walk past Saltmere works
## the same way.
func test_a_second_pass_and_saltmere_collect_again() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8})
	var guards := _count("quay_guard")
	await _walk_to(Vector2i(13, 10))
	game.state["hero"]["mp"] = 40
	game.state["town"]["garrison"] = {"briar_scout": 3, "quay_guard": 2}
	var scouts := _count("briar_scout")
	await _walk_to(Vector2i(4, 11))
	eq(_count("quay_guard"), guards + 10, "the second pass added two guards")
	eq(_count("briar_scout"), scouts + 3, "and three scouts")
	eq(_card_tiles().size(), 2, "the card shows both kinds")
	game.state["hero"]["mp"] = 40
	game.state["town"]["garrison"] = {"briar_scout": 4}
	await _walk_to(Vector2i(1, 8))
	eq(game.hero_pos(), Vector2i(1, 8), "the walk went past Saltmere to its goal")
	eq(_count("briar_scout"), scouts + 7, "Saltmere sent four scouts on the way")
	eq(reached_log, [], "the town does not open on a walk past it")

## With reduced motion the card appears at once in place, and only fades out.
func test_joined_card_with_reduced_motion_does_not_move() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8})
	await _walk_to(Vector2i(13, 10))
	var card: Control = adv.joined_card()
	check(card != null, "the card shows")
	var y := card.position.y
	eq(card.modulate.a, 1.0, "the card shows at once")
	await _frames(3)
	eq(card.position.y, y, "the card does not move")
	Sound.reduced_motion = was

## The hero camped beside the post, and Hester hired guards overnight. A walk
## that leaves the post at once takes them along. With Auto-send off they wait.
func test_a_walk_that_starts_beside_a_post_takes_the_troops() -> void:
	await _make("guardian", Vector2i(10, 10), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8})
	var guards := _count("quay_guard")
	await _walk_to(Vector2i(13, 10))
	eq(game.hero_pos(), Vector2i(13, 10), "the walk went on to its goal")
	eq(_count("quay_guard"), guards + 8, "the guards joined as the walk left the post")
	eq(_card_tiles(), {"quay_guard": [guards + 8, "+8"]}, "the card shows them")
	check(adv._info.text.begins_with("Joined the army at the signal post: 8 Quay Guards."), "the hint names them: " + adv._info.text)
	await _make("guardian", Vector2i(10, 10), func(): game.state["town"]["garrison"] = {"quay_guard": 8})
	await _walk_to(Vector2i(13, 10))
	eq(_count("quay_guard"), guards, "with Auto-send off the army is unchanged")
	check(adv.joined_card() == null, "and no card shows")

## The hint line shows two lines: the troop line and the day's news. Three
## kinds that join while Keep in town holds half would fill both lines at
## 1280 wide and hide the news, so the line drops the names, which the card
## and the army strip show as pictures.
func test_troops_joined_on_the_road_leave_room_for_the_news() -> void:
	# One tile east of the start, which counts as at Saltmere.
	await _make("guardian", World.START + Vector2i(1, 0), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["keep"] = "half"
		game.state["hero"]["mp"] = 10, 1280)
	await _walk_to(Vector2i(13, 10))
	game.state["town"]["garrison"] = {"quay_guard": 8, "briar_scout": 6, "hillrunner": 4}
	await adv.walk_on()
	await _frames(2)
	eq(_card_tiles().size(), 3, "the card shows the three kinds")
	check(adv._info.text.begins_with("Troops joined the army at the signal post. Keep in town holds some back.\nDay 2"),
		"a short troop line, then the news: " + adv._info.text)
	check(adv._info.get_line_count() <= adv._info.max_lines_visible, "the news stays in view: %d lines" % adv._info.get_line_count())
	# A full army names why a new kind waits.
	await _make("guardian", World.START + Vector2i(1, 0), func():
		game.state["town"]["auto_send"] = true
		game.state["army"] = []
		for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "fog_wisp", "coal_sprite"]:
			game.state["army"].append({"type": t, "count": 3})
		game.state["town"]["garrison"] = {"reed_drake": 3, "quay_guard": 5}, 1280)
	await _walk_to(Vector2i(13, 10))
	check(adv._info.text.begins_with("Joined the army at the signal post: 5 Quay Guards. New kinds wait in town: the army has 7 groups."),
		"the full army: " + adv._info.text)
	check(adv._info.get_line_count() <= 1, "one line: %d" % adv._info.get_line_count())

# --- Minimap and looking around ---------------------------------------------

## A tap on the minimap moves only the view. The hero, the moves and the
## planned route stay as they were.
func test_minimap_tap_moves_only_the_view() -> void:
	await _make("spellcaster", World.START)
	_tap_cell(Vector2i(7, 10))
	var preview_goal: Vector2i = adv.map.preview_goal
	var mp := int(game.state["hero"]["mp"])
	var mm: Control = adv.minimap
	var at: Vector2 = mm.to_local_px(Vector2(20, 12) * 72.0)
	_click(mm, at)
	var want: Vector2 = adv.map._clamp_cam(mm.to_world(at) - adv.map.size / 2.0)
	check(adv.map.cam.distance_to(want) < 1.0, "the view centres on the tapped place")
	eq(game.hero_pos(), World.START, "hero position")
	eq(int(game.state["hero"]["mp"]), mp, "moves")
	eq(walks_log.size(), 0, "walks requested")
	eq(adv.map.preview_goal, preview_goal, "the planned route")

## The Goal button shows the objective without moving the hero. With reduced
## motion the view jumps there at once.
func test_goal_button_shows_the_objective() -> void:
	await _make("spellcaster", Vector2i(10, 16), func(): game.set_flag("moth"))
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	adv.look_at_goal()
	Sound.reduced_motion = was
	var p: Vector2i = game.objective()["pos"]
	var want: Vector2 = adv.map._clamp_cam(adv.map._center(p) - adv.map.size / 2.0)
	check(adv.map.cam.distance_to(want) < 1.0, "the view centres on the objective")
	eq(game.hero_pos(), Vector2i(10, 16), "hero position")
	check(adv._info.text.begins_with("Goal:"), "the hint repeats the goal: " + adv._info.text)

## The Hero button brings the hero back into view after looking around.
func test_hero_button_recentres() -> void:
	await _make("spellcaster", World.START)
	adv.look_at_world(Vector2(30, 15) * 72.0, false)
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	adv.look_at_hero()
	Sound.reduced_motion = was
	var want: Vector2 = adv.map._clamp_cam(adv.map.hero_px - adv.map.size / 2.0)
	check(adv.map.cam.distance_to(want) < 1.0, "the view centres on the hero")

## Without reduced motion the view glides, and it still ends on the target.
func test_look_glides_to_the_target() -> void:
	await _make("spellcaster", World.START)
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = false
	var target := Vector2(20, 10) * 72.0
	adv.look_at_world(target)
	var want: Vector2 = adv.map._clamp_cam(target - adv.map.size / 2.0)
	check(adv.map.cam.distance_to(want) > 1.0, "the first frame has not jumped")
	await tree.create_timer(0.45).timeout
	check(adv.map.cam.distance_to(want) < 1.0, "the glide ends on the target")
	Sound.reduced_motion = was

## At the homecoming the big map shows the sea from the breakwater to the
## top of the map as seen. The minimap shows the same water clear of fog.
func test_the_minimap_shows_the_homecoming_sea() -> void:
	await _make("guardian", World.START)
	var water := []
	var r: Rect2i = adv.map.HOMECOMING_WATER
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var cell := Vector2i(x, y)
			if World.tile(cell) == "~" and not game.is_explored(cell):
				water.append(cell)
	check(not water.is_empty(), "some homecoming water starts in the fog")
	adv.minimap.queue_redraw()
	await _frames(2)
	for cell in water:
		check(adv.minimap._fog_img.get_pixelv(cell).a > 0.99, "%s is under fog before the ending" % cell)
	game.state["lanterns"] = 3
	game.state["ending"] = "beacon"
	game.changed.emit()
	adv.minimap.queue_redraw()
	await _frames(2)
	for cell in water:
		check(adv.map.seen(cell), "the big map shows %s" % cell)
		check(adv.minimap._fog_img.get_pixelv(cell).a < 0.01, "the minimap shows %s clear of fog" % cell)
	game.state["ending"] = ""

## When nothing changes, the minimap does not redraw. A pan redraws it.
func test_minimap_redraws_only_on_change() -> void:
	await _make("spellcaster", World.START)
	# The minimap limits redraws by elapsed time, independent of frame rate.
	await tree.create_timer(0.09).timeout
	var n: int = adv.minimap.draws
	await _frames(8)
	eq(adv.minimap.draws, n, "minimap draws while idle")
	adv.look_at_world(Vector2(20, 10) * 72.0, false)
	await tree.create_timer(0.09).timeout
	check(adv.minimap.draws > n, "the minimap redraws after a pan")

# --- Inspecting --------------------------------------------------------------

## A tap on an army stack opens the sheet on that stack. Android Back can
## close it, because it is a closable panel.
func test_army_tap_opens_the_sheet_on_that_stack() -> void:
	await _make("guardian", World.START)
	var strip: Control = adv._army_strip
	var w: float = adv._army_cell_w()
	_click(strip, Vector2(w * 1.5, adv._army_cell_h() / 2))
	var sheet := _sheet()
	check(sheet != null, "the sheet opens")
	if sheet:
		check(sheet.has_meta("closable"), "Back can close the sheet")
		var text := _texts(sheet)
		# The army card shows the unit look: each strength as an icon, a number and a word.
		check(text.contains("7 Briar Scouts") and text.contains("\n8\nShots\n"), "the sheet shows the stack's numbers")
		check(text.contains("Lantern Ward") and text.contains("Attack 2"), "the sheet shows the hero's spells and strengths")

## Tapping the hero on the map opens the same sheet. It never orders a walk.
func test_hero_tap_on_the_map_opens_the_sheet() -> void:
	await _make("guardian", World.START)
	_tap_cell(World.START)
	check(_sheet() != null, "the sheet opens")
	eq(walks_log.size(), 0, "walks requested")

func _texts(n: Node) -> String:
	var out := ""
	if n is Label:
		out += (n as Label).text + "\n"
	for c in n.get_children():
		out += _texts(c)
	return out

# --- Layout ---------------------------------------------------------------

## At each target width the sidebar fits in 720 logical pixels, its buttons
## keep a 56-pixel touch height, and the map bars stop before the sidebar.
## The heaviest state is used: a journey, seven stacks, two companions and a
## level-up waiting.
func test_sidebar_fits_each_screen_width() -> void:
	for width in [1600, 1560, 1450, 1280]:
		await _make("guardian", World.START, func():
			game.set_flag("moth")
			game.state["companion"] = "bram"
			game.state["hero"]["xp"] = 700
			game.state["hero"]["mp"] = 12
			game.state["army"] = []
			for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "quay_guard", "briar_scout"]:
				game.state["army"].append({"type": t, "count": 1240}), width)
		_tap_cell(Vector2i(12, 7))
		_tap_cell(Vector2i(12, 7))
		await _frames(3)
		check(adv._action.visible, "%d: the journey action shows" % width)
		var side: Rect2 = adv._side.get_global_rect()
		eq(side.end, Vector2(width, 720), "%d: sidebar corner" % width)
		for b in adv._side.find_children("*", "Button", true, false):
			var r: Rect2 = (b as Control).get_global_rect()
			if not (b as Control).is_visible_in_tree():
				continue
			check(r.end.y <= 720.5 and r.end.x <= width + 0.5, "%d: %s stays on screen (%s)" % [width, b.text, r])
			check(r.size.y >= UI.TOUCH - 0.5, "%d: %s is at least 56 tall" % [width, b.text])
		check(adv.minimap.size.y >= 120.0, "%d: minimap height %d" % [width, adv.minimap.size.y])
		for bar in [adv._top, adv._bottom]:
			check((bar as Control).get_global_rect().end.x <= side.position.x, "%d: map bar stops before the sidebar" % width)
		check(adv._bottom.get_global_rect().end.y <= 720.5, "%d: hint bar on screen" % width)
		# The lanterns and candles sit between the army and the journey action,
		# at their full height, and touch neither.
		var row: Rect2 = adv._tracker.get_global_rect()
		check(side.encloses(row) and row.size.y >= adv.TRACKER_H - 0.5, "%d: the lanterns row fits (%s)" % [width, row])
		for other in [adv._army_strip, adv._action, adv._town_btn, adv._end_day_btn, adv.minimap]:
			check(not row.intersects((other as Control).get_global_rect()), "%d: the lanterns row is clear of %s" % [width, other])
		check(adv.minimap.get_global_rect().end.x <= side.end.x, "%d: the minimap stays in the sidebar" % width)
		# The materials keep their full row under the day and gold, clear of
		# the moves bar and the army.
		var stock: Rect2 = adv._stock_row.get_global_rect()
		check(side.encloses(stock) and stock.size.y >= adv.STOCK_ROW_H - 0.5, "%d: the materials row fits (%s)" % [width, stock])
		for other in [adv._moves_bar, adv._army_strip, adv._gold]:
			check(not stock.intersects((other as Control).get_global_rect()), "%d: the materials row is clear of %s" % [width, other])
		var reach: Rect2 = adv.hit_rect(adv._stock_area)
		check(reach.size.y >= UI.TOUCH - 0.5, "%d: the materials area is a full touch target (%s)" % [width, reach])
		check(not reach.intersects(adv._hero_card.get_global_rect()) and not reach.intersects(adv._moves_bar.get_global_rect()),
				"%d: the materials area stops at the hero card and the moves bar" % width)

## Presses and releases the mouse at `at` on the screen, through the viewport,
## so the control that takes the tap is the one a player's finger reaches.
func _press_screen(at: Vector2) -> void:
	var pos: Vector2 = tree.root.get_final_transform() * at
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		tree.root.push_input(e)
		await _frames(1)

## The Hero and Goal buttons and the lanterns and candles take a tap in an
## area larger than they look. Each area reaches into the margins and gaps
## around it and never over the minimap, the hero card, the army cells or
## another button. Each is at least 56 pixels tall in the fullest sidebar:
## seven stacks, a companion, a level-up waiting and a journey.
func test_small_sidebar_targets_take_taps_beyond_their_edges() -> void:
	for width in [1600, 1560, 1280]:
		for full in [false, true]:
			await _make("guardian", World.START, func():
				game.set_flag("moth")
				if full:
					game.state["companion"] = "bram"
					game.state["hero"]["xp"] = 700
					game.state["hero"]["mp"] = 12
					game.state["army"] = []
					for t in ["quay_guard", "briar_scout", "hillrunner", "bell_warden", "moth_swarm", "quay_guard", "briar_scout"]:
						game.state["army"].append({"type": t, "count": 1240}), width)
			if full:
				_tap_cell(Vector2i(12, 7))
				_tap_cell(Vector2i(12, 7))
				await _frames(3)
				check(adv._action.visible, "%d: the journey action shows" % width)
			var name := "%d %s" % [width, "full" if full else "plain"]
			var side: Rect2 = adv._side.get_global_rect()
			var hero_b: Control = adv._look_buttons[0]
			var goal_b: Control = adv._look_buttons[1]
			var row: Rect2 = adv.hit_rect(adv._tracker)
			var hero_hit: Rect2 = adv.hit_rect(hero_b)
			var goal_hit: Rect2 = adv.hit_rect(goal_b)
			check(row.size.y >= UI.TOUCH - 0.5, "%s: the lanterns row takes taps across %d pixels" % [name, row.size.y])
			if not full:
				check(row.size.y >= adv.TOUCH_ROOMY - 0.5, "%s: with room to spare, across %d pixels" % [name, row.size.y])
			for h in [hero_hit, goal_hit]:
				check(h.size.y >= UI.TOUCH + 12.0 and h.size.x >= UI.TOUCH + 12.0, "%s: a look button takes taps across %s" % [name, h.size])
			for h in [row, hero_hit, goal_hit]:
				check(side.encloses(h), "%s: %s stays in the sidebar" % [name, h])
			check(not hero_hit.intersects(goal_hit), "%s: Hero and Goal do not share taps" % name)
			for other in [adv.minimap, adv._hero_card]:
				var o: Rect2 = (other as Control).get_global_rect()
				check(not hero_hit.intersects(o) and not goal_hit.intersects(o), "%s: the look buttons stay clear of %s" % [name, other])
			var strip: Rect2 = adv._army_strip.get_global_rect()
			var cells := Rect2(strip.position, Vector2(strip.size.x, adv._army_cell_h()))
			check(not row.intersects(cells), "%s: the lanterns row stays clear of the army cells" % name)
			for other in [adv._action, adv._town_btn]:
				if (other as Control).visible:
					check(not row.intersects((other as Control).get_global_rect()), "%s: the lanterns row stays clear of %s" % [name, other])
			# A tap in the gap above the candles and in the margin beside Goal.
			# Each control says it takes the tap. Where the headless window
			# shows the point, a tap through the viewport also reaches it.
			var walks := walks_log.size()
			var above := Vector2(row.end.x - 20, row.position.y + 2)
			var beside := Vector2(goal_hit.end.x - 3, goal_hit.get_center().y)
			check(adv._tracker._has_point(above - adv._tracker.global_position), "%s: the candles take a tap just above them" % name)
			check(goal_b._has_point(beside - goal_b.global_position), "%s: Goal takes a tap in the margin beside it" % name)
			if tree.root.get_visible_rect().has_point(beside):
				await _press_screen(above)
				check(adv._info.text.begins_with("Candle memories"), "%s: a tap above the candles counts them: %s" % [name, adv._info.text])
				await _press_screen(beside)
				check(adv._info.text.begins_with("Goal:"), "%s: a tap in the margin beside Goal shows the goal: %s" % [name, adv._info.text])
			eq(walks_log.size(), walks, "%s: no tap walks" % name)

# --- Cost -----------------------------------------------------------------

## Walking on along an open route reuses the planned way. A new search costs
## up to 200 ms on a desktop and more on a phone, so Camp and walk on must
## not search when nothing changed.
func test_walk_on_reuses_the_open_route() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 0)
	_tap_cell(Vector2i(13, 1))
	_tap_cell(Vector2i(13, 1))
	var planned: Array = adv.journey["route"]["path"].duplicate()
	var t0 := Time.get_ticks_usec()
	await adv.walk_on()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	check(planned.has(game.hero_pos()), "the hero stands on the planned way")
	var rest: Array = adv.journey["route"]["path"]
	eq(rest, planned.slice(planned.find(game.hero_pos()) + 1), "the rest of the planned way is kept")
	check(ms < 60.0, "Camp and walk on took %.1f ms without a search" % ms)

## A second tap on the goal shown after a camp walks on and still uses the
## object there, as the sidebar action does.
func test_second_tap_on_the_kept_goal_uses_the_object() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 12)
	var goal := Vector2i(12, 7)
	_tap_cell(goal)
	_tap_cell(goal)
	game.state["hero"]["mp"] = 0
	adv._end_day()
	eq(adv.map.preview_goal, goal, "the kept goal is still shown after the rest")
	_tap_cell(goal)
	check("@scholar:scholar_road" in reached_log, "the scholar's offer opens: %s" % [reached_log])

# --- Guards on the way ----------------------------------------------------------

func _bram_on_the_mill_road() -> void:
	game.set_flag("moth")
	game.set_flag("lantern1")
	game.set_flag("companion")
	game.set_flag("bridge_mended")
	game.state["lanterns"] = 1
	game.state["companion"] = "bram"
	game.state["hero"]["mp"] = 99

## A guard that comes into view on the way is walked round when the way round
## costs no more than the slack. The walk does not stop and starts no fight.
## Entering a guard's zone always opens its question, so an empty question
## log shows that the hero stayed outside every zone.
func test_walk_goes_round_a_guard_seen_on_the_way() -> void:
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 99)
	var goal := Vector2i(12, 1)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	eq(game.hero_pos(), goal, "the hero reaches the place")
	check(reached_log.is_empty(), "no guard question: %s" % [reached_log])

## When the only way round a guard seen on the way is much longer, the walk
## stops before the zone and shows the new way. The player chooses: walk on
## round the guard, or tap the guard to fight it.
func test_walk_stops_when_the_way_round_a_new_guard_is_longer() -> void:
	await _make("guardian", Vector2i(18, 10), _bram_on_the_mill_road)
	var goal := Vector2i(21, 2)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	check(adv._info.text.contains("A pack of reed drakes ahead."), "the hint names the new guard: " + adv._info.text)
	check(adv._action.visible and adv._action_btn.text == "Walk on", "the action offers the way round: " + adv._action_btn.text)
	check(reached_log.is_empty(), "no guard question yet: %s" % [reached_log])
	await adv.walk_on()
	await _frames(1)
	eq(reached_log, ["@battle:lantern_mill"], "the hero reaches the mill lantern without meeting the drakes")

## A guard seen on the way that blocks the only road needs no extra stop:
## the walk goes on, and entering the zone asks the usual guard question.
func test_walk_meets_a_new_guard_on_the_only_road() -> void:
	await _make("guardian", Vector2i(10, 10), _bram_on_the_mill_road)
	_tap_cell(Vector2i(20, 10))
	check(not adv._info.text.contains("reed drakes"), "the preview does not name the unseen sentries: " + adv._info.text)
	_tap_cell(Vector2i(20, 10))
	await _frames(1)
	check("@battle:bridge_sentries" in reached_log, "the sentries' question opens: %s" % [reached_log])
	eq(game.hero_pos(), Vector2i(15, 10), "the hero stops at the edge of the zone")

## After "Not yet" the hero stands in the guard's zone. A route through the
## guard's tile asks the guard question again instead of stopping on a
## blocked step, so the player is never stuck in a loop of new routes.
func test_route_through_a_guard_after_backing_away_asks_again() -> void:
	await _make("guardian", Vector2i(15, 10), _bram_on_the_mill_road)
	_tap_cell(Vector2i(20, 10))
	_tap_cell(Vector2i(20, 10))
	await _frames(1)
	check("@battle:bridge_sentries" in reached_log, "the sentries' question opens: %s" % [reached_log])
	eq(game.hero_pos(), Vector2i(15, 10), "the hero stays beside the sentries")
	check(adv._info.text.contains("Guards ahead: a pack of reed drakes"), "the hint names the guard: " + adv._info.text)
	check(adv.journey.is_empty(), "no journey is left to walk past the guard")

## After a lost battle in the glade the hero stands in the wisps' zone. A tap
## on the moth walks beside it and opens the wisps' question. The moth joins
## only after the wisps are beaten.
func test_moth_after_a_lost_glade_battle_asks_for_the_fight() -> void:
	await _make("guardian", Vector2i(8, 3), func():
		game.state["done"]["candle_steps"] = true
		game.state["army"] = [{"type": "quay_guard", "count": 1}]
		var b: Battle = game.begin_battle("glade_wisps")
		b.apply({"t": "auto"})
		game.finish_battle(b))
	eq(int(game.state["battles_lost"]), 1, "the glade battle was lost")
	_tap_cell(Vector2i(9, 1))
	_tap_cell(Vector2i(9, 1))
	await _frames(1)
	check("@battle:glade_wisps" in reached_log, "the wisps' question opens: %s" % [reached_log])
	check(not game.flag("moth"), "the moth has not joined")

# --- Previews and the goal ----------------------------------------------------------

## A tap reports its route through signals, not through hint text: the
## planned route names its goal, and clearing it tells the listeners.
func test_preview_signals_carry_the_route() -> void:
	await _make("spellcaster", World.START)
	var planned: Array = []
	var changes := [0]
	adv.map.route_planned.connect(func(found, goal, what): planned.append([found["path"].size(), goal, what]))
	adv.map.preview_changed.connect(func(): changes[0] += 1)
	_tap_cell(Vector2i(7, 10))
	eq(planned.size(), 1, "route_planned signals")
	if planned.size() == 1:
		eq(planned[0][1], Vector2i(7, 10), "the planned goal")
		eq(planned[0][2], "Walk here", "the name of the place")
		check(planned[0][0] > 0, "the route has steps")
	adv.cancel_journey()
	eq(changes[0], 2, "preview_changed for the plan and the clear")

## A tap on the fogged tile of a guard previews a walk into the fog. Neither
## the route nor the hint shows the guard.
func test_preview_into_the_fog_hides_the_guard() -> void:
	await _make("guardian", World.START)
	_tap_cell(Vector2i(9, 2))
	eq(adv.map.preview.get("path", []).back() if not adv.map.preview.get("path", []).is_empty() else null, Vector2i(9, 2), "the route ends on the tapped tile")
	check(adv._info.text.begins_with("Into the fog:"), "the hint: " + adv._info.text)
	check(not adv._info.text.contains("wisp"), "the hint does not name the wisps")

## A seen guard is named as guards, with the hero's arrival as the subject of
## the timing, so the hint reads as a sentence and warns of the fight.
func test_preview_of_a_seen_guard_names_the_guards() -> void:
	await _make("guardian", Vector2i(9, 5))
	_tap_cell(Vector2i(9, 2))
	check(adv._info.text.begins_with("Guards: a pack of fog wisps."), "the hint: " + adv._info.text)
	check(adv._info.text.contains("arrival today") and not adv._info.text.contains("arrives"), "the timing: " + adv._info.text)

## Each stage of the main quest, including the one after a lost glade
## battle, gives the Goal button a way to the objective. The second tap on
## the goal then sets off, so a beginner always has a next action.
func test_goal_button_plans_a_way_at_every_stage() -> void:
	var stages := [
		["the Arden candle", World.START, func(): pass],
		["the moth", Vector2i(6, 8), func(): game.state["done"]["candle_steps"] = true],
		["the moth after a defeat", Vector2i(8, 3), func():
			game.state["done"]["candle_steps"] = true
			game.state["battles_lost"] = 1],
		["the market lantern", Vector2i(8, 3), func():
			game.state["done"]["glade_wisps"] = true
			game.set_flag("moth")],
		["the travellers", Vector2i(10, 16), func():
			game.set_flag("moth")
			game.set_flag("lantern1")
			game.state["lanterns"] = 1],
		["the bridge with Bram", Vector2i(10, 17), func():
			game.set_flag("moth")
			game.set_flag("lantern1")
			game.state["lanterns"] = 1
			game.state["companion"] = "bram"],
		["the mill with Bram", Vector2i(13, 10), func():
			_bram_on_the_mill_road()],
		["the marsh with Odile", Vector2i(10, 17), func():
			game.set_flag("moth")
			game.set_flag("lantern1")
			game.state["lanterns"] = 1
			game.state["companion"] = "odile"],
		["the mill with Odile", Vector2i(14, 3), func():
			game.set_flag("moth")
			game.set_flag("lantern1")
			game.set_flag("marsh_crossed")
			game.state["lanterns"] = 1
			game.state["companion"] = "odile"],
		["Old Callum", Vector2i(21, 3), func():
			_bram_on_the_mill_road()
			game.state["lanterns"] = 2],
		["the breakwater", Vector2i(31, 14), func():
			_bram_on_the_mill_road()
			game.state["lanterns"] = 2
			game.set_flag("ferryman")],
	]
	for st in stages:
		await _make("guardian", st[1], st[2])
		var goal: Vector2i = game.objective()["pos"]
		adv.look_at_goal()
		check(adv._info.text.contains("Tap it again"), "%s: the hint offers the next tap: %s" % [st[0], adv._info.text])
		eq(adv.map.preview_goal, goal, "%s: the planned goal" % st[0])
		check(not adv.map.preview.get("path", []).is_empty(), "%s: the way has steps" % st[0])
	# The second tap on the planned goal sets off.
	await _make("guardian", World.START)
	adv.look_at_goal()
	_tap_cell(game.objective()["pos"])
	await _frames(1)
	check(game.hero_pos() != World.START, "the second tap on the goal walks")

## The hint after Goal says "Tap it again to go", so a second tap on the Goal
## button sets off too. Goal after the player looked at another place only
## plans the way again.
func test_second_goal_button_tap_walks() -> void:
	await _make("guardian", World.START)
	adv.look_at_goal()
	await _frames(1)
	check(adv._info.text.contains("Tap it again"), "the first tap plans the way: " + adv._info.text)
	eq(walks_log.size(), 0, "walks after the first tap")
	_tap_cell(Vector2i(7, 7))
	adv.look_at_goal()
	await _frames(1)
	eq(walks_log.size(), 0, "walks after Goal that follows a look at another place")
	eq(adv.map.preview_goal, game.objective()["pos"], "the way to the goal is drawn again")
	adv.look_at_goal()
	await _frames(1)
	eq(walks_log.size(), 1, "walks after the second Goal tap")
	check(game.hero_pos() != World.START, "the second Goal tap walks")

## Drags the map by `by` pixels, as a finger does.
func _drag_map(by: Vector2) -> void:
	var mv: Control = adv.map
	var start := mv.size / 2.0
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = start
	mv._gui_input(press)
	for i in range(1, 6):
		var m := InputEventMouseMotion.new()
		m.position = start + by * (i / 5.0)
		mv._gui_input(m)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = start + by
	mv._gui_input(release)

## A player who drags the map, taps the minimap or taps Hero after Goal has
## looked away from the goal. The next Goal tap brings the goal back into
## view and never walks.
func test_goal_after_looking_away_does_not_walk() -> void:
	var looks := {
		"a drag of the map": func(): _drag_map(Vector2(500, 200)),
		"a minimap look": func(): _click(adv.minimap, adv.minimap.to_local_px(Vector2(20, 12) * 72.0)),
		"Hero": func(): adv.look_at_hero(),
	}
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	for look in looks:
		await _make("guardian", World.START)
		adv.look_at_goal()
		await _frames(1)
		var at_goal: Vector2 = adv.map.cam
		looks[look].call()
		await _frames(1)
		check(adv.map.cam.distance_to(at_goal) > 100.0, look + " moves the view")
		adv.look_at_goal()
		await _frames(1)
		eq(walks_log.size(), 0, "walks after Goal, %s, then Goal" % look)
		eq(game.hero_pos(), World.START, "hero position after Goal, %s, then Goal" % look)
		check(adv.map.cam.distance_to(at_goal) < 1.0, "Goal after %s shows the goal again" % look)
	Sound.reduced_motion = was

## A goal next to the hero has no way to plan. The second Goal tap uses it,
## as a tap on it does. What it opens asks before a fight, so the glade's
## moth only asks Fight or Not yet, and no battle starts.
func test_second_goal_tap_uses_the_goal_next_to_the_hero() -> void:
	var cases := [
		["the Arden candle", Vector2i(6, 8), func(): pass, "@candle:candle_steps"],
		["the moth after the glade", Vector2i(8, 2), func():
			game.state["done"]["candle_steps"] = true
			game.state["done"]["glade_wisps"] = true, "moth"],
		["the moth behind the wisps", Vector2i(8, 2), func(): game.state["done"]["candle_steps"] = true, "@battle:glade_wisps"],
	]
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	for c in cases:
		await _make("guardian", c[1], c[2])
		adv.look_at_goal()
		await _frames(1)
		check(adv._info.text.ends_with("It is next to you. Tap it, or tap Goal again."), "%s: the first tap says so: %s" % [c[0], adv._info.text])
		eq(reached_log, [], "%s: the first tap uses nothing" % c[0])
		adv.look_at_goal()
		await _frames(1)
		eq(reached_log, [c[3]], "%s: the second tap uses the goal" % c[0])
		eq(walks_log.size(), 0, "%s: no walk" % c[0])
		eq(game.hero_pos(), c[1], "%s: the hero stays" % c[0])
		check(game.state.get("battle", {}).is_empty(), "%s: no battle starts" % c[0])
	Sound.reduced_motion = was

## The second Goal tap uses a goal next to the hero only while the view and
## the goal are the same. A drag of the map, a new objective or a tap on the
## lanterns in the sidebar each make the next Goal tap only show the goal.
func test_goal_next_to_the_hero_needs_the_same_view_and_goal() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	await _make("guardian", Vector2i(6, 8))
	adv.look_at_goal()
	await _frames(1)
	_drag_map(Vector2(400, 200))
	await _frames(1)
	adv.look_at_goal()
	await _frames(1)
	eq(reached_log, [], "Goal after a drag only shows the goal")
	adv.look_at_goal()
	await _frames(1)
	eq(reached_log, ["@candle:candle_steps"], "the next Goal tap uses it")

	await _make("guardian", Vector2i(6, 8))
	adv.look_at_goal()
	await _frames(1)
	game.state["done"]["candle_steps"] = true
	game.changed.emit()
	await _frames(1)
	adv.look_at_goal()
	await _frames(1)
	eq(reached_log, [], "Goal after a new objective uses nothing")
	eq(walks_log.size(), 0, "Goal after a new objective does not walk")
	check(adv._info.text.contains(game.objective()["text"]), "Goal names the new objective: " + adv._info.text)

	await _make("guardian", Vector2i(6, 8))
	for i in 3:
		_tracker_tap(true)
		await _frames(1)
	eq(reached_log, [], "taps on the lanterns use nothing")
	adv.look_at_goal()
	await _frames(1)
	eq(reached_log, [], "Goal after a tap on the lanterns only shows the goal")
	Sound.reduced_motion = was

## A tap on the lanterns never uses the goal, and the next Goal tap only shows
## it, so the hint line after the lanterns does not promise a Goal tap.
func test_lanterns_next_to_the_goal_say_tap_it() -> void:
	await _make("guardian", Vector2i(6, 8))
	_tracker_tap(true)
	await _frames(1)
	check(adv._info.text.ends_with("It is next to you. Tap it."), "the lanterns say tap it: " + adv._info.text)
	check(not adv._info.text.contains("Goal again"), "the lanterns promise no Goal tap: " + adv._info.text)

## After the goal next to the hero opened and the player stepped back, as
## with Not yet, the hint line still says to tap Goal again. That tap opens
## the goal again, as a tap on it does, while the view and the goal stay.
func test_goal_opens_the_goal_again_after_not_yet() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	await _make("guardian", Vector2i(8, 2), func(): game.state["done"]["candle_steps"] = true)
	adv.look_at_goal()
	await _frames(1)
	adv.look_at_goal()
	await _frames(1)
	eq(reached_log, ["@battle:glade_wisps"], "the second Goal tap asks about the wisps")
	check(adv._info.text.ends_with("tap Goal again."), "the hint line still says tap Goal again: " + adv._info.text)
	adv.look_at_goal()
	await _frames(1)
	eq(reached_log, ["@battle:glade_wisps", "@battle:glade_wisps"], "the next Goal tap asks again")
	eq(walks_log.size(), 0, "no walk")
	check(game.state.get("battle", {}).is_empty(), "no battle starts")
	Sound.reduced_motion = was

## A tap on the goal itself skips the walk that would renew the hint line.
## The advice about the old objective still goes once the objective changes.
func test_a_new_objective_clears_the_old_goal_advice() -> void:
	await _make("guardian", Vector2i(6, 8))
	var old: String = game.objective()["text"]
	adv.look_at_goal()
	await _frames(1)
	check(adv._info.text.contains(old), "the hint line names the goal: " + adv._info.text)
	_tap_cell(Vector2i(6, 7))
	await _frames(1)
	eq(reached_log, ["@candle:candle_steps"], "the tap uses the candle")
	check(game.objective()["text"] != old, "the objective moved on")
	eq(adv._info.text, adv.HINT, "the old advice is gone")
	check(adv._objective.text.contains(game.objective()["text"]), "the bar names the new objective")

## A tap on an object next to the hero clears the way that the map showed.
## When that tap moves the objective on, the hint line drops the old way's
## "Tap it again" too.
func test_a_new_objective_clears_an_old_way() -> void:
	await _make("guardian", Vector2i(6, 8))
	_tap_cell(Vector2i(9, 9))
	await _frames(1)
	check(adv._info.text.contains("Tap it again"), "the hint line offers the way: " + adv._info.text)
	_tap_cell(Vector2i(6, 7))
	await _frames(1)
	eq(reached_log, ["@candle:candle_steps"], "the tap uses the candle")
	check(adv.map.preview.is_empty(), "the map shows no way")
	eq(adv._info.text, adv.HINT, "the old way's advice is gone")

## The objective bar and the hint line hide while a lantern scene, the
## lighting of a lantern or the ending plays. The save already names the next
## objective then, such as the market, before the player has seen the
## lantern lit.
func test_goal_bars_hide_during_lantern_scenes_and_the_ending() -> void:
	await _make("guardian", Vector2i(10, 16), func():
		game.set_flag("moth")
		game.state["lanterns"] = 1)
	check(adv._top.visible and adv._bottom.visible, "the bars show on the map")
	for key in ["lantern1_before", "lantern1_after", "lantern3_after", "ending"]:
		game.state["pending_story"] = key
		await _frames(1)
		check(not adv._top.visible and not adv._bottom.visible, "%s: the bars hide" % key)
	game.state["pending_story"] = "moth"
	await _frames(1)
	check(adv._top.visible and adv._bottom.visible, "another scene keeps the bars")
	game.state["pending_story"] = ""
	var moment := Control.new()
	moment.set_meta("lantern_moment", true)
	holder.add_child(moment)
	await _frames(1)
	check(not adv._top.visible, "the bars hide while a lantern is lit")
	moment.free()
	await _frames(1)
	check(adv._top.visible and adv._bottom.visible, "the bars come back afterwards")

## A scene that brings a new goal hides the goal bar until it ends: Mote's
## first words, and Old Callum's. The save names the new goal before the
## scene starts. A scene that keeps the goal, such as a memory, keeps the bar.
func test_the_goal_bar_waits_for_a_scene_that_brings_a_new_goal() -> void:
	await _make("guardian", Vector2i(9, 3), func():
		game.state["done"]["candle_steps"] = true)
	check(adv._top.visible, "the bar shows the glade goal")
	var glade: String = game.objective()["text"]
	game.set_flag("moth")
	game.state["pending_story"] = "moth"
	await _frames(1)
	check(game.objective()["text"] != glade, "the save names the market goal")
	check(not adv._top.visible and not adv._bottom.visible, "the bars hide while Mote speaks")
	game.state["pending_story"] = ""
	game.changed.emit()
	await _frames(1)
	check(adv._top.visible and adv._objective.text.contains(game.objective()["text"]), "the new goal shows after the scene: " + adv._objective.text)
	game.state["pending_story"] = "memory_pell"
	await _frames(1)
	check(adv._top.visible, "a memory that keeps the goal keeps the bar")
	game.state["pending_story"] = ""
	await _make("guardian", Vector2i(31, 15), func():
		for f in ["moth", "lantern1", "companion", "lantern2"]:
			game.set_flag(f)
		game.state["lanterns"] = 2
		game.state["companion"] = "bram"
		game.state["guess"] = "callum")
	check(adv._top.visible and adv._objective.text.contains("Find Old Callum"), "the bar names Callum: " + adv._objective.text)
	game.set_flag("ferryman")
	game.state["pending_story"] = "ferryman"
	await _frames(1)
	check(not adv._top.visible, "the bar hides while Callum speaks")
	game.state["pending_story"] = ""
	game.changed.emit()
	await _frames(1)
	check(adv._top.visible and adv._objective.text.contains("Defend the Lantern Moths"), "the defence goal shows after Callum: " + adv._objective.text)

## Once the market lantern scene ends, the goal is to choose a companion. Both
## travellers' portraits light up for a moment, and the hint line says how to
## compare them. Goal at the market does the same.
func test_the_travellers_light_up_at_the_companion_choice() -> void:
	await _make("guardian", Vector2i(10, 18), func():
		game.set_flag("moth")
		game.set_flag("lantern1")
		game.state["lanterns"] = 1
		game.state["pending_story"] = "lantern1_after")
	check(not adv._top.visible, "the bars wait for the lantern scene")
	check(not adv.map.travellers_lit(), "the travellers wait for the scene")
	game.state["pending_story"] = ""
	await _frames(2)
	check(adv._objective.text.contains("Meet the two travellers"), "the goal names the travellers: " + adv._objective.text)
	check(adv.map.travellers_lit(), "both travellers light up")
	eq(adv._info.text, adv.TRAVELLERS_HINT, "the hint line")
	await tree.create_timer(adv.map.TRAVELLERS_LIT + 0.3).timeout
	check(not adv.map.travellers_lit(), "the light lasts a moment")
	adv.look_at_goal()
	await _frames(1)
	check(adv.map.travellers_lit(), "Goal at the market lights them again")
	check(adv._info.text.ends_with(adv.TRAVELLERS_HINT) and not adv._info.text.contains("You are there"), "Goal says how to compare them: " + adv._info.text)

## When the ledger scene opens after the mill lantern, the minimap rings the
## new tide road for a few seconds, also with reduced motion. It waits until
## the lantern is lit, rings once, and then the minimap stops redrawing.
func test_ledger_scene_rings_the_tide_road_on_the_minimap() -> void:
	eq(Adventure.tide_road(), [Vector2i(23, 10), Vector2i(24, 10), Vector2i(25, 10)], "the tide road")
	var was: bool = Sound.reduced_motion
	for reduced in [false, true]:
		Sound.reduced_motion = reduced
		await _make("guardian", Vector2i(21, 3), func():
			game.set_flag("moth")
			game.state["companion"] = "bram"
			game.set_flag("bridge_mended")
			game.state["lanterns"] = 2
			game.set_flag("lantern2"))
		var other := Control.new()
		holder.add_child(other)
		game.state["pending_story"] = "lantern1_after"
		await _frames(2)
		check(not adv.minimap.pulsing(), "reduced %s: no ring in another scene" % reduced)
		other.free()
		game.state["pending_story"] = "lantern2_after"
		var moment := Control.new()
		moment.set_meta("lantern_moment", true)
		holder.add_child(moment)
		await _frames(2)
		check(not adv.minimap.pulsing(), "reduced %s: no ring while the lantern is lit" % reduced)
		moment.free()
		var scene := Control.new()
		holder.add_child(scene)
		await _frames(2)
		check(adv.minimap.pulsing(), "reduced %s: the ledger scene rings the tide road" % reduced)
		eq(adv.minimap._pulse_cell, Vector2i(24, 10), "reduced %s: the ringed tile" % reduced)
		eq(adv.minimap._pulse_tiles.size(), 3, "reduced %s: the stones show under the ring" % reduced)
		await tree.create_timer(adv.minimap.PULSE_TIME + 0.2).timeout
		check(not adv.minimap.pulsing(), "reduced %s: the ring goes" % reduced)
		var n: int = adv.minimap.draws
		await _frames(8)
		check(not adv.minimap.pulsing(), "reduced %s: it rings once" % reduced)
		eq(adv.minimap.draws, n, "reduced %s: minimap draws after the ring" % reduced)
		scene.free()
	Sound.reduced_motion = was

## Closing a book from the road brings the player back to the army sheet,
## so looking up a spell neither moves the hero nor loses the selected stack.
func test_hero_sheet_opens_a_free_spellbook_above_the_army() -> void:
	await _make("spellcaster", World.START)
	var sheet: Control = adv.open_sheet(0)
	var before: String = game.snapshot()
	for button in sheet.find_children("*", "Button", true, false):
		if button.text == "Spellbook":
			button.pressed.emit()
	var overlay := holder.get_child(-1)
	check(overlay != sheet and overlay.has_meta("closable"), "the book receives Back before the sheet")
	var book: Control = overlay.find_child("Spellbook", true, false)
	if book:
		book.cards["mend"].pressed.emit()
		book._dismiss.call()
		await _frames(2)
		eq(holder.get_child(-1), sheet, "the original sheet is still open")
		eq(game.snapshot(), before, "the hero state stays the same")
	else:
		check(false, "the hero sheet needs a spellbook")

func _push(event: InputEvent) -> void:
	tree.root.push_input(event)
	await _frames(1)

## A click on a button leaves no hidden keyboard focus behind. On a desktop,
## Space and Enter after a click on End day end no day.
func test_a_clicked_button_takes_no_keyboard_press() -> void:
	await _make("guardian", World.START, func(): pass, 1280)
	var pos: Vector2 = tree.root.get_final_transform() * adv._end_day_btn.get_global_rect().get_center()
	for i in 2:
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = pos
			e.global_position = pos
			await _push(e)
	var day := int(game.state["day"])
	eq(day, 2, "two clicks on End day rest once")
	eq(tree.root.gui_get_focus_owner(), null, "keyboard focus after the clicks")
	for code in [KEY_SPACE, KEY_SPACE, KEY_ENTER, KEY_ENTER]:
		for pressed in [true, false]:
			var k := InputEventKey.new()
			k.keycode = code
			k.physical_keycode = code
			k.pressed = pressed
			await _push(k)
	eq(int(game.state["day"]), day, "the day after Space and Enter")

func _hint_after_rest(auto: bool, width: int) -> void:
	await _make("guardian", World.START, func():
		game.state["hero"]["mp"] = 0
		game.state["day"] = 7
		game.state["town"]["last_day"] = 7
		if auto:
			game.state["mines"] = 1
			game.state["gold"] = 9000
			game.state["town"]["auto_build"] = true
			game.state["town"]["auto_recruit"] = true, width)
	_tap_cell(Vector2i(13, 1))
	_tap_cell(Vector2i(13, 1))
	await adv.walk_on()
	await _frames(3)
	var l: Label = adv._info
	var first: String = l.text.split("\n")[0]
	check(first.contains("Tap Camp and walk on"), "auto=%s width=%d: the instruction comes first: %s" % [auto, width, l.text])
	l.text = first
	await _frames(1)
	check(l.get_line_count() <= l.max_lines_visible, "auto=%s width=%d: the instruction alone needs %d lines" % [auto, width, l.get_line_count()])
	check(adv._info.size.y > 0, "the hint is laid out")

## On a new-week morning with the steward's automation on, the day's news
## needs two lines. The instruction after Camp and walk on stays in view.
func test_hint_keeps_the_instruction_after_long_news() -> void:
	for auto in [false, true]:
		for width in [1600, 1280]:
			await _hint_after_rest(auto, width)

## After the player takes a detour, a later tap with too few moves rests
## once and walks on, as Camp and walk on does on any other journey.
func test_confirmed_detour_still_camps_and_walks_on() -> void:
	await _make("guardian", Vector2i(12, 9), func():
		game.state["companion"] = "odile"
		game.state["done"]["bridge_sentries"] = true
		game.set_flag("bridge_mended")
		game.state["hero"]["mp"] = 0)
	var goal := Vector2i(18, 12)
	_tap_cell(goal)
	_tap_cell(goal)
	game.state["flags"].erase("bridge_mended")
	await adv.walk_on()
	eq(adv._action_btn.text, "Take the new way", "the detour question")
	await adv.walk_on()
	await _frames(1)
	check(not adv.journey.is_empty() and not adv._can_walk_today(), "the detour takes more than one day")
	eq(adv._detour, false, "the detour flag after consent")
	eq(adv._action_btn.text, "Camp and walk on", "the button after consent")
	var day := int(game.state["day"])
	var stood: Vector2i = game.hero_pos()
	await adv.walk_on()
	await _frames(1)
	eq(int(game.state["day"]), day + 1, "the next tap rests once")
	check(game.hero_pos() != stood, "the next tap walks on")

## A guard comes into view on the mill road. The way round is longer, so the
## walk stops for consent. The hint names the button that is shown.
func test_detour_hint_names_the_shown_button() -> void:
	await _make("guardian", Vector2i(19, 9), func(): game.state["hero"]["mp"] = 8)
	var goal := Vector2i(19, 1)
	check(not game.is_explored(World.object_by_id("mill_drakes")["pos"]), "the drakes start in the fog")
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	check(adv._info.text.contains("The way round ") or adv._info.text.contains("You arrive on day "), "the walk stops for a detour: " + adv._info.text)
	var btn: String = adv._action_btn.text
	check(adv._info.text.contains("Tap %s" % btn), "the hint names the button '%s': %s" % [btn, adv._info.text])

## The way round the reed drakes is longer. The hint says by how many moves,
## counted on the ways that the player can see: the rest of the first way and
## the way round.
func test_detour_hint_counts_the_extra_moves() -> void:
	await _make("guardian", Vector2i(19, 9), func(): game.state["hero"]["mp"] = 8)
	var goal := Vector2i(19, 1)
	var first: Dictionary = game.find_path(game.hero_pos(), goal, true)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	var walked: int = first["path"].find(game.hero_pos()) + 1
	var rest := Journey.rest_of(first, walked)
	var extra: int = Journey.total(adv._route()) - Journey.total(rest)
	check(extra > Journey.DETOUR_SLACK, "the way round is longer by %d" % extra)
	var mp := int(game.state["hero"]["mp"])
	eq(Journey.schedule(adv._route()["costs"], mp, int(game.stats()["max_mp"]))["days"],
		Journey.schedule(rest["costs"], mp, int(game.stats()["max_mp"]))["days"], "both ways arrive on the same day")
	check(adv._info.text.contains("A pack of reed drakes ahead. The way round is %d moves longer. Tap " % extra), "the hint counts the moves: " + adv._info.text)

## With 1 move left the hero cannot take even a road step. The sidebar says
## 1 move, so the hint line counts the moves instead of saying "Out of moves",
## and so does the journey box.
func test_one_move_left_gets_the_exact_cost_line() -> void:
	await _make("guardian", Vector2i(6, 9), func(): game.state["hero"]["mp"] = 1)
	var goal := Vector2i(8, 6)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	eq(game.hero_pos(), Vector2i(6, 9), "no step fits in 1 move")
	check(game.out_of_moves(), "no step anywhere fits")
	check(adv._info.text.begins_with("The next step costs 3 moves, and you have 1. Tap Camp and walk on to continue."), "the hint counts the moves: " + adv._info.text)
	check(not adv._info.text.contains("Out of moves") and not adv._action_text.text.contains("Out of moves"), "no 'Out of moves' with 1 move left: " + adv._action_text.text)

## A journey that set off into the fog names the place once it is in view.
func test_journey_names_the_place_after_the_fog_lifts() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 0)
	var goal := Vector2i(13, 1)
	check(not game.is_explored(goal), "the goal starts in the fog")
	_tap_cell(goal)
	_tap_cell(goal)
	await adv.walk_on()
	await _frames(1)
	var guard := 0
	while not game.is_explored(goal) and not adv.journey.is_empty() and guard < 4:
		await adv.walk_on()
		await _frames(1)
		guard += 1
	check(game.is_explored(goal) and not adv.journey.is_empty(), "the goal comes into view before the journey ends")
	check(not adv._info.text.contains("the fog") and not adv._action_text.text.contains("the fog"),
		"the goal is in view, but the journey still says 'the fog': %s / %s" % [adv._info.text, adv._action_text.text])

## A journey to a crossing names the crossing, not "the place you chose".
func test_a_journey_to_a_crossing_names_it() -> void:
	await _make("guardian", Vector2i(11, 4), func():
		game.state["companion"] = "odile"
		game.set_flag("moth")
		game.state["hero"]["mp"] = 3)
	var goal := Vector2i(15, 3)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	eq(adv.journey.get("label", ""), "the marsh path", "the journey's name")
	check(adv._action_text.text.contains("To the marsh path"), "the journey box names the marsh: " + adv._action_text.text)
	game.set_flag("bridge_mended")
	game.state["lanterns"] = 2
	for cell in [Vector2i(14, 10), Vector2i(24, 10), Vector2i(6, 9)]:
		game._reveal_around(cell)
	eq(adv._what_at(Vector2i(14, 10)), "the river bridge", "the mended bridge")
	eq(adv._what_at(Vector2i(24, 10)), "the tide road", "the tide road")
	eq(adv._what_at(Vector2i(6, 9)), "the place you chose", "plain grass")

## With 2 moves left, the next grass step costs 3 but a road step next to the
## hero costs 2. The hint line counts the moves and asks the player to camp,
## and nothing says "Out of moves". The hint line names neither the place nor
## the day, because the journey box shows them. With no step left anywhere,
## both say "Out of moves".
func test_camp_to_continue_when_another_step_still_fits() -> void:
	await _make("guardian", Vector2i(6, 9), func(): game.state["hero"]["mp"] = 2)
	var goal := Vector2i(8, 6)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	eq(game.hero_pos(), Vector2i(6, 9), "no grass step fits in 2 moves")
	check(not game.out_of_moves(), "a road step still fits")
	eq(adv._action_text.text, "To the place you chose: arrival tomorrow, day 2.", "the journey box")
	eq(adv._action_btn.text, "Camp and walk on", "the journey button")
	check(adv._info.text.begins_with("The next step costs 3 moves, and you have 2. Tap Camp and walk on to continue."), "the hint counts the moves: " + adv._info.text)
	check(not adv._info.text.contains("Out of moves") and not adv._action_text.text.contains("Out of moves"), "no 'Out of moves' with a step left")
	check(not adv._info.text.contains("tomorrow") and not adv._info.text.contains("place you chose"), "the hint does not repeat the journey box: " + adv._info.text)
	game.state["hero"]["mp"] = 0
	game.changed.emit()
	check(adv._action_text.text.begins_with("Out of moves. To the place you chose"), "with no moves at all: " + adv._action_text.text)
	# A walk that uses up every move says so.
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 10)
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(13, 10), true)
	await adv._walk(found["path"], found["costs"], {})
	check(game.out_of_moves(), "no step fits")
	check(adv._info.text.begins_with("Out of moves for today. Tap Camp and walk on"), "the hint: " + adv._info.text)

## When the walk starts, yesterday's advice and arrival day leave the hint
## line, and the day's news stays. The journey box shows the destination and
## the arrival day for the walk under way.
func test_walking_clears_yesterdays_travel_hint() -> void:
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 10)
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(13, 10), true)
	await adv._walk(found["path"], found["costs"], {})
	check(adv._info.text.contains("Tap Camp and walk on"), "yesterday's advice: " + adv._info.text)
	adv.walk_step_time = 0.03
	adv.walk_on()
	await _frames(1)
	check(adv.map.walking, "the walk is under way")
	check(adv._info.text.begins_with("On the way.\nDay 2"), "the hint while walking: " + adv._info.text)
	check(adv._action.visible, "the journey box shows")
	eq(adv._action_text.text, "To the place you chose. Arrival today.", "the journey box while walking")
	var guard := 0
	while adv.map.walking and guard < 300:
		await _frames(1)
		guard += 1
	eq(game.hero_pos(), Vector2i(13, 10), "the walk arrived")

## While a journey is kept, the journey button shows only while the map shows
## the journey's way. Goal draws the way to another place and hides it. A tap
## on the journey's place shows its way and the button again.
func test_journey_button_follows_the_drawn_way() -> void:
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 12)
	var goal := Vector2i(12, 7)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(1)
	check(not adv.journey.is_empty() and adv._action.visible, "a journey is kept with its button")
	adv.look_at_goal()
	await _frames(1)
	check(adv.map.preview_goal != goal, "Goal draws the way to another place")
	check(not adv._action.visible, "the journey button hides while another way is drawn")
	_tap_cell(goal)
	await _frames(1)
	eq(adv.map.preview_goal, goal, "a tap on the journey's place draws its way")
	check(adv._action.visible and adv._action_btn.get_meta("kind", "") == "journey", "the journey button is back")
	eq(adv.journey.get("goal", Vector2i(-1, -1)), goal, "the journey is kept")

## "Walk closer to see it" is offered only for a fogged place that a walk can
## bring into sight. The east bank and the harbour lie behind the river on day
## one, so the hint says that no known way leads there. The fogged marsh edge
## comes into sight from the near bank.
func test_fog_hint_says_walk_closer_only_when_a_walk_helps() -> void:
	await _make("guardian", World.START)
	for cell in [Vector2i(20, 10), Vector2i(30, 10)]:
		_tap_cell(cell)
		check(not game.is_explored(cell), "%s starts in the fog" % cell)
		check(not adv._info.text.contains("Walk closer") and adv._info.text.contains("no known way leads there"),
			"%s cannot be seen from any reachable tile: %s" % [cell, adv._info.text])
	_tap_cell(Vector2i(13, 3))
	check(adv._info.text.contains("Walk closer"), "a walk brings (13, 3) into sight: " + adv._info.text)

## The hero card names the spells when they fit, and gives their number when
## they would be cut. The hero sheet lists them all.
func test_sidebar_spells_are_never_cut() -> void:
	for width in [1600, 1560, 1280]:
		for learned in [[], ["mend", "ember"]]:
			await _make("guardian", World.START, func():
				game.set_flag("moth")
				game.state["companion"] = "bram"
				game.state["hero"]["learned"] = learned, width)
			await _frames(2)
			var l: Label = adv._spells
			var px := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			check(px <= l.size.x, "%d, %d spells: '%s' needs %d of %d" % [width, 2 + learned.size(), l.text, px, l.size.x])
			var names := l.text.split(" · ")
			check(l.text == "%d spells" % (2 + learned.size()) or names.size() == 2 + learned.size(), "%d: every spell is counted: %s" % [width, l.text])

## The army camps and walks on toward Old Callum on day 6, and the storm
## spirits come into view. The detour instruction comes before the day's news
## and fits in the lines that the hint shows.
func test_storm_detour_hint_after_a_camp_fits() -> void:
	for width in [1600, 1280]:
		await _make("guardian", Vector2i(22, 8), func():
			_bram_on_the_mill_road()
			game.state["lanterns"] = 2
			game.state["day"] = 5
			game.state["hero"]["mp"] = 0, width)
		var goal: Vector2i = World.object_by_id("ferryman")["pos"]
		_tap_cell(goal)
		_tap_cell(goal)
		await adv.walk_on()
		await _frames(2)
		var l: Label = adv._info
		check(l.text.begins_with("A pack of storm spirits ahead. "), "width=%d: the detour hint comes first: %s" % [width, l.text])
		check(l.text.contains("\nDay 6"), "width=%d: the day's news follows: %s" % [width, l.text])
		await _frames(1)
		check(l.get_line_count() <= l.max_lines_visible, "width=%d: the instruction and the news need %d lines: %s" % [width, l.get_line_count(), l.text])
		l.text = l.text.split("\n")[0]
		await _frames(1)
		eq(l.get_line_count(), 1, "width=%d: the instruction is one line: %s" % [width, l.text])

## The same camp on a busy night: the three sites send their materials, and
## Hester builds and hires. The news line below the detour hint names the
## building and ends with a whole item or with "and more", at each width.
func test_a_busy_night_after_a_camp_fits_beside_the_detour() -> void:
	for width in [1280, 1560, 1600]:
		await _make("guardian", Vector2i(22, 8), func():
			_bram_on_the_mill_road()
			game.state["lanterns"] = 2
			game.state["day"] = 5
			game.state["gold"] = 2500
			game.state["town"]["last_day"] = 5
			for site in ["sawmill", "quarry", "foundry"]:
				game.state["done"][site] = true
			game.state["town"]["auto_build"] = true
			game.state["town"]["auto_recruit"] = true
			game.state["town"]["reserve"] = 0
			game.state["hero"]["mp"] = 0, width)
		var goal: Vector2i = World.object_by_id("ferryman")["pos"]
		_tap_cell(goal)
		_tap_cell(goal)
		await adv.walk_on()
		await _frames(2)
		var l: Label = adv._info
		var full: String = adv._night_news
		for part in ["Hester built the Town Hall.", "Hester hired ", "+2 timber", "+2 stone", "+1 bell bronze"]:
			check(full.contains(part), "width=%d: the night's news has '%s': %s" % [width, part, full])
		check(l.text.begins_with("A pack of storm spirits ahead. "), "width=%d: the detour hint comes first: %s" % [width, l.text])
		await _frames(1)
		check(l.get_line_count() <= l.max_lines_visible, "width=%d: the hint and the news need %d lines: %s" % [width, l.get_line_count(), l.text])
		var lines := l.text.split("\n")
		eq(lines.size(), 2, "width=%d: the news has its own line" % width)
		if lines.size() < 2:
			continue
		var news := lines[1]
		check(news.contains("Hester built the Town Hall."), "width=%d: the news names the building: %s" % [width, news])
		var items := news.split("  ·  ")
		var whole: Array = Array(full.split("  ·  "))
		for i in items.size():
			var last := i == items.size() - 1
			check(items[i] in whole or (last and items[i] == "and more" and items.size() < whole.size() + 1),
				"width=%d: '%s' is a whole item of the news or the closing 'and more': %s" % [width, items[i], news])
		l.text = lines[1]
		await _frames(1)
		eq(l.get_line_count(), 1, "width=%d: the news is one line: %s" % [width, l.text])

## Every detour line that the code can build fits one line of the hint at
## 1280, 1560 and 1600 wide, so the day's news after a camp shows on the
## line below it: each guard that can come into view at each strength, or
## none, each way that the way round is longer, and each button.
func test_every_detour_line_fits_one_line_beside_the_news() -> void:
	await _make("guardian", World.START)
	var kinds := {}
	for o in World.OBJECTS:
		if o["type"] == "guard":
			kinds[o["army"][0]["type"]] = true
	var seen := [""]
	for k in kinds:
		for n in [1, 10, 20, 30]:
			seen.append(adv.map.describe({"type": "guard", "army": [{"type": k, "count": n}]}))
	var longer := ["The way round is longer."]
	for n in [1, 9, 48, 88, 99]:
		longer.append("The way round is %d moves longer." % n)
	for day in [1, 9, 28, 98]:
		for d0 in [0, 1, 2]:
			longer.append(Adventure.later_arrival_text(d0 + 1, d0, day))
	var lines := []
	for s in seen:
		for w in longer:
			for take in Adventure.DETOUR_TAKES:
				lines.append(Adventure.detour_line(s, w, take))
	eq(lines.size(), seen.size() * longer.size() * 3, "every line")
	for width in [1280, 1560, 1600]:
		await _make("guardian", World.START, func(): pass, width)
		var l: Label = adv._info
		var font := l.get_theme_font("font")
		var px := l.get_theme_font_size("font_size")
		var widest := ""
		for line in lines:
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > font.get_string_size(widest, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x:
				widest = line
			check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= l.size.x, "width=%d: '%s' fits one line" % [width, line])
		# The widest line, with the day's news after a camp below it, as the
		# label wraps it.
		l.text = widest + "\nDay 6: +500 gold. A new week. Fresh recruits wait at the dwellings."
		await _frames(1)
		eq(l.get_line_count(), 2, "width=%d: the widest line and the news show: %s" % [width, l.text])

## A swipe that starts on an army card in the hero sheet scrolls the army
## list: a press on a card reaches the list's scroll container.
func test_a_press_on_an_army_card_reaches_the_scroll() -> void:
	await _make("guardian", World.START, func():
		game.state["army"] = [{"type": "quay_guard", "count": 9}, {"type": "briar_scout", "count": 6}, {"type": "hillrunner", "count": 3}], 1280)
	var sheet: Control = adv.open_sheet(-1)
	await _frames(3)
	var scrolls := sheet.find_children("*", "ScrollContainer", true, false)
	var army: ScrollContainer = scrolls[1]
	var got := []
	army.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			got.append(e))
	var cards := army.get_child(0).get_children().filter(func(c): return c is PanelContainer)
	eq(cards.size(), 3, "army cards")
	for card in cards:
		got.clear()
		# The cards show the unit look, so the last one starts below the fold.
		army.ensure_control_visible(card)
		await _frames(2)
		var pos: Vector2 = tree.root.get_final_transform() * (card as Control).get_global_rect().get_center()
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = pos
			e.global_position = pos
			tree.root.push_input(e)
		eq(got.size(), 1, "presses on an army card that reach the scroll")
	sheet.free()

## An army card in the hero sheet says each special ability once. The trait
## lines explain it, so a creature with a trait shows no blurb that repeats it.
func test_army_card_says_each_ability_once() -> void:
	for t in ["quay_guard", "hillrunner", "bell_warden", "briar_scout"]:
		var card: Control = load("res://ui/hero_sheet.gd")._stack_card(t, 5)
		var texts := []
		for l in card.find_children("*", "Label", true, false):
			texts.append((l as Label).text)
		var all := "\n".join(texts)
		if Creatures.t(t)["traits"].is_empty():
			check(all.contains(Creatures.t(t)["blurb"]), "%s: the blurb describes it: %s" % [t, all])
		else:
			check(not all.contains(Creatures.t(t)["blurb"]), "%s: the blurb repeats a trait line: %s" % [t, all])
		eq(all.count("Strikes back after every melee attack"), 1 if Creatures.has_trait(t, "steadfast") else 0, "%s: lines about striking back" % t)
		card.free()

## The hero column of the sheet holds more than the screen when the hero has
## a skill and a companion. Its scroll bar shows, so the player sees that the
## Skills below the fold can be scrolled into view.
func test_hero_sheet_shows_that_skills_scroll() -> void:
	await _make("guardian", World.START, func():
		game.set_flag("moth")
		game.state["companion"] = "bram"
		game.state["hero"]["skills_taught"] = {"logistics": 1}, 1600)
	var sheet: Control = adv.open_sheet(-1)
	await _frames(3)
	var hero_col: ScrollContainer = sheet.find_children("*", "ScrollContainer", true, false)[0]
	var bar := hero_col.get_v_scroll_bar()
	check(bar.max_value > bar.page + 1, "the hero column needs more than one screen: %d of %d" % [bar.page, bar.max_value])
	check(bar.visible and bar.size.x >= 8, "the hero column's scroll bar is %.1f wide" % bar.size.x)
	sheet.free()

# --- The change of day ----------------------------------------------------------

## The screen position of the middle of a map tile, for input through the
## viewport. The view moves there first if needed.
func _screen_of(cell: Vector2i) -> Vector2:
	var mv: Control = adv.map
	var px: Vector2 = mv._center(cell) - mv.cam
	if not Rect2(Vector2(40, 90), mv.size - Vector2(80, 180)).has_point(px):
		mv.center_on(mv._center(cell), true)
		px = mv._center(cell) - mv.cam
	return tree.root.get_final_transform() * (mv.get_global_transform() * px)

func _press_at(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	tree.root.push_input(e)

## On day one with no route chosen, the map shows no outline of the day's
## reach. The Moves bar and a tapped route show the hero's limits instead.
func test_no_reach_outline_on_the_map() -> void:
	await _make("guardian", World.START)
	await _frames(2)
	check(not adv.map.has_method("set_reach_wanted"), "the map has no reach outline to switch")
	check(adv.map.preview.is_empty(), "no route shows before a tap")
	eq(int(adv._moves_bar.get_meta("value")), int(game.state["hero"]["mp"]), "the Moves bar shows today's moves")

## The arrival day of a route that needs more than today stays in sight. With
## the goal in the top row of the view, the label moves beside the goal, so the
## objective bar never covers it. There it covers no camp moon on a tile next
## to the goal. At the right edge it stays inside the map.
func test_the_arrival_day_stays_clear_of_the_bars() -> void:
	for width in [1600, 1280]:
		await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 3, width)
		var goal := Vector2i(9, 9)
		_tap_cell(goal)
		await _frames(1)
		check(not adv.map.preview.is_empty(), "%d: the route shows" % width)
		var font: Font = adv.get_theme_default_font()
		var top: Rect2 = adv._top.get_rect()
		var bottom: Rect2 = adv._bottom.get_rect()
		var area := Rect2(Vector2.ZERO, adv._route_marks.size)
		var centre: Vector2 = adv.map._center(goal)
		# The goal half under the objective bar, just below it, in the middle of
		# the view and at the right edge just below the bar.
		var spots := [Vector2(area.size.x / 2.0, top.end.y - 10), Vector2(area.size.x / 2.0, top.end.y + 25),
			Vector2(area.size.x / 2.0, area.size.y / 2.0), Vector2(area.size.x - 20, top.end.y + 25)]
		for i in range(spots.size()):
			var at: Vector2 = spots[i]
			adv.map.cam = centre - at
			var r: Rect2 = adv._day_label_rect(goal, "Day 2", font)
			check(r.has_area(), "%d, goal at %s: the label has a size" % [width, at])
			check(not r.intersects(top) and not r.intersects(bottom), "%d, goal at %s: the label %s is clear of the bars" % [width, at, r])
			check(area.encloses(r), "%d, goal at %s: the label %s is inside the map" % [width, at, r])
			if i == 1 or i == 3:
				# A camp moon is a circle of radius 15 at (30, -30) from its tile's
				# middle, with the night number at its lower right.
				for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
					var moon: Vector2 = adv.map._center(goal + d) - adv.map.cam + Vector2(30, -30)
					var mark := Rect2(moon - Vector2(16, 16), Vector2(40, 34))
					check(not r.intersects(mark), "%d, goal at %s: the label %s covers no moon on the tile at %s" % [width, at, r, d])

## The change of day covers the screen, names the new day and ends by itself
## after about 1.5 seconds. The Moves bar is then full and the hint bar still
## holds the night's news.
func test_day_change_names_the_day_and_ends_by_itself() -> void:
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 4)
	adv.day_change_scale = 1.0
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = false
	adv._end_day()
	check(adv.day_changing(), "the change of day shows")
	var dc: Control = adv._day_change
	if dc == null:
		Sound.reduced_motion = was
		return
	await _frames(2)
	eq(dc._title.text, "Day 2", "the title")
	check(absf(dc.total - 1.5) < 0.001, "it lasts 1.5 seconds, not %.2f" % dc.total)
	check(dc.get_global_rect().encloses(adv.get_global_rect()), "it covers the whole screen")
	eq(int(adv._moves_bar.get_meta("value")), 4, "the Moves bar keeps last night's moves until morning")
	await tree.create_timer(1.7).timeout
	check(not adv.day_changing() and not is_instance_valid(dc), "the change ends by itself")
	var full := int(game.stats()["max_mp"])
	eq(int(adv._moves_bar.get_meta("value")), full, "the Moves bar is full in the morning")
	check(adv._info.text.contains("Day 2"), "the hint bar keeps the news: " + adv._info.text)
	await tree.create_timer(adv.TAP_GRACE_MS / 1000.0).timeout
	check(not adv.handle_back(), "Android Back works again")
	Sound.reduced_motion = was

## While the day changes, the map, the sidebar and End day take no input.
## The press that reaches the screen goes to the change of day, never to
## the map.
func test_day_change_blocks_map_input() -> void:
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 0)
	adv.day_change_scale = 10.0
	adv._end_day()
	await _frames(1)
	var got: Array = []
	adv.map.gui_input.connect(func(e): got.append(e))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen_of(Vector2i(7, 10))
	motion.global_position = motion.position
	tree.root.push_input(motion)
	await _frames(1)
	eq(got.size(), 0, "events that reach the map")
	# With no moves, End day ends the day at the first tap, and Walk on on a
	# journey that needs a camp rests first. Only the change of day stops them.
	game.state["hero"]["mp"] = 0
	adv._end_day()
	eq(int(game.state["day"]), 2, "End day during the change ends no second day")
	adv.journey = {"goal": Vector2i(12, 7), "target_id": "", "label": "the place you chose", "expected": 1 << 30}
	check(not adv._can_walk_today(), "the journey needs a camp first")
	await adv.walk_on()
	eq(int(game.state["day"]), 2, "Walk on during the change ends no day")
	adv.journey = {}
	game.state["hero"]["mp"] = int(game.stats()["max_mp"])
	check(adv.day_changing(), "the change still shows")
	await tree.create_timer(DayChange.TAP_DELAY_MS / 1000.0 + 0.05).timeout
	_press_at(_screen_of(Vector2i(7, 10)), true)
	_press_at(_screen_of(Vector2i(7, 10)), false)
	await _frames(2)
	eq(got.size(), 0, "events that reach the map after a tap")
	check(not adv.day_changing(), "the tap ends the change")
	# Once the day has changed and the short pause is over, the same movement
	# reaches the map.
	await tree.create_timer(adv.TAP_GRACE_MS / 1000.0 + 0.05).timeout
	tree.root.push_input(motion)
	await _frames(1)
	check(got.size() > 0, "the map takes input again")

## A tap ends the change at once. It gives no order, even on the tile whose
## way the map shows, where a second tap would walk.
func test_a_tap_ends_the_day_change_without_an_order() -> void:
	# The sidebar must be inside the 1280-wide test window to take a press.
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 0, 1280)
	var goal := Vector2i(7, 10)
	_tap_cell(goal)
	eq(adv.map.preview_goal, goal, "the way is shown")
	adv.day_change_scale = 10.0
	adv._end_day()
	await _frames(1)
	var at := _screen_of(goal)
	await tree.create_timer(DayChange.TAP_DELAY_MS / 1000.0 + 0.05).timeout
	_press_at(at, true)
	await _frames(1)
	check(not adv.day_changing(), "the press ends the change")
	_press_at(at, false)
	await _frames(2)
	eq(walks_log.size(), 0, "walks after the tap")
	eq(game.hero_pos(), World.START, "hero position")
	eq(int(game.state["day"]), 2, "days")
	eq(adv.map.preview_goal, goal, "the way is still shown")
	eq(int(adv._moves_bar.get_meta("value")), int(game.stats()["max_mp"]), "the Moves bar is full")
	# The second tap of a double tap comes at once. It gives no order either.
	_press_at(at, true)
	_press_at(at, false)
	await _frames(2)
	eq(walks_log.size(), 0, "walks after a double tap")
	eq(adv.map.preview_goal, goal, "the way is still shown after the double tap")
	# A quick tap on a sidebar button opens nothing either.
	var opened: Array = []
	adv.open_town.connect(func(): opened.append("town"))
	adv.open_menu.connect(func(): opened.append("menu"))
	for b in [adv._town_btn, _button("Menu")]:
		_tap_canvas(b.get_global_rect().get_center())
	await _frames(2)
	eq(opened, [], "sidebar buttons pressed in the pause")
	check(adv.handle_back(), "Android Back in the pause opens no menu")
	await tree.create_timer(adv.TAP_GRACE_MS / 1000.0 + 0.05).timeout
	_tap_canvas(adv._town_btn.get_global_rect().get_center())
	await _frames(2)
	eq(opened, ["town"], "the Town button works after the pause, so the test pressed the right place")
	# A tap after a short pause walks, so the test tapped the right place.
	await tree.create_timer(adv.TAP_GRACE_MS / 1000.0 + 0.05).timeout
	_press_at(at, true)
	_press_at(at, false)
	await _frames(2)
	eq(walks_log.size(), 1, "walks after the next tap")

## With reduced motion the night, the title and the report show at once and
## leave with one short fade. Without it, dusk falls first.
func test_day_change_with_reduced_motion_uses_one_fade() -> void:
	var was: bool = Sound.reduced_motion
	for reduced in [true, false]:
		await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 0)
		adv.day_change_scale = 10.0
		Sound.reduced_motion = reduced
		adv._end_day()
		var dc: Control = adv._day_change
		if dc == null:
			check(false, "the change of day shows")
			continue
		dc.set_process(false)
		dc.advance(0.05)
		if reduced:
			check(dc.still, "the change knows about reduced motion")
			eq(dc.veil(), 1.0, "the night at the start")
			eq(dc.text_alpha(), 1.0, "the title and report at the start")
			dc.advance(dc.total * 0.5)
			eq([dc.veil(), dc.text_alpha()], [1.0, 1.0], "nothing moves in the middle")
			dc.advance(dc.total * 0.5 - 0.06 - dc.STILL_FADE * 0.5)
			check(dc.veil() < 1.0 and dc.veil() > 0.0, "the one fade runs at the end: %.2f" % dc.veil())
		else:
			check(not dc.still, "normal motion")
			check(dc.veil() < 0.5 and dc.text_alpha() < 0.1, "dusk falls first: veil %.2f, text %.2f" % [dc.veil(), dc.text_alpha()])
		dc.finish()
	Sound.reduced_motion = was

## A night on a journey has the short change of day, and a walk of several
## days still arrives.
func test_a_journey_of_several_days_arrives_through_short_nights() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = false
	await _make("spellcaster", World.START, func(): game.state["hero"]["mp"] = 0)
	adv.day_change_scale = 1.0
	var nights: Array = []
	adv.child_entered_tree.connect(func(c):
		if c.has_method("morning_at"):
			nights.append([c.day, c.total]))
	var goal := Vector2i(13, 1)
	_tap_cell(goal)
	_tap_cell(goal)
	var tries := 0
	while not adv.journey.is_empty() and tries < 6:
		tries += 1
		await adv.walk_on()
	check(adv.journey.is_empty(), "the journey ended")
	check(_adjacent(game.hero_pos(), goal), "the hero arrived by %s, at %s" % [goal, game.hero_pos()])
	check(nights.size() >= 2, "the journey took several nights: %s" % [nights])
	for n in nights:
		check(absf(n[1] - 0.9) < 0.001, "night before day %d lasted %.2f s" % [n[0], n[1]])
	eq(nights.map(func(n): return n[0]), range(2, 2 + nights.size()), "the day numbers")
	Sound.reduced_motion = was
	# The last walk resumed inside the last night's signal. Let it return first.
	await _frames(1)

## The title and a long morning report fit on every phone and on the
## desktop, without clipping.
func test_day_change_report_fits_every_screen() -> void:
	for width in [1600, 1560, 1280]:
		await _make("guardian", World.START, func():
			game.state["hero"]["mp"] = 0
			game.state["day"] = 7
			game.state["town"]["last_day"] = 7
			game.state["mines"] = 1
			game.state["town"]["auto_build"] = true
			game.state["town"]["auto_recruit"] = true, width)
		adv.day_change_scale = 10.0
		adv._end_day()
		var dc: Control = adv._day_change
		if dc == null:
			check(false, "the change of day shows")
			continue
		dc.set_process(false)
		await _frames(3)
		eq(dc._title.text, "Day 8", "width=%d: title" % width)
		check(dc._week.visible and dc._week.text == "Week 2 begins", "width=%d: the new week is named" % width)
		# The report is pictures: a coin with the gold, troop tiles with their
		# counts, and the building Hester built with its name.
		var texts := _texts(dc._report)
		check(texts.contains("+700"), "width=%d: the gold figure: %s" % [width, texts])
		check(dc.coin_point().x >= 0.0, "width=%d: the gold line has a coin" % width)
		var tiles: Array = dc._report.find_children("*", "Control", true, false).filter(func(c): return "type_key" in c)
		# Hester hires the new Quay Guards on the same night, so they show
		# as a tile under "Hired in town" and not under "Ready to hire".
		check(tiles.any(func(c): return c.type_key == "quay_guard" and c.label_text().begins_with("+")), "width=%d: the Quay Guards as a tile" % width)
		var pics: Array = dc._report.find_children("*", "Control", true, false).filter(func(c): return "state" in c and "key" in c)
		var built: Array = days_log.back().filter(func(n): return String(n).begins_with("Hester built"))
		eq(built.size(), 1, "width=%d: Hester built one building" % width)
		eq(pics.size(), built.size(), "width=%d: one picture for each building" % width)
		for p in pics:
			check(texts.contains(Town.BUILDINGS[p.key]["name"]), "width=%d: the picture of %s has its name: %s" % [width, p.key, texts])
		check(not texts.contains("You earned") and not texts.contains("Hester built the"), "width=%d: no sentences: %s" % [width, texts])
		var screen: Rect2 = adv.get_global_rect()
		var shown: Array = [dc._title, dc._week]
		shown.append_array(dc._report.find_children("*", "Control", true, false).filter(func(c): return (c as Control).is_visible_in_tree()))
		for c in shown:
			check(screen.encloses((c as Control).get_global_rect()), "width=%d: %s fits the screen (%s)" % [width, c, (c as Control).get_global_rect()])
		for i in range(tiles.size()):
			for j in range(i + 1, tiles.size()):
				check(not (tiles[i] as Control).get_global_rect().intersects((tiles[j] as Control).get_global_rect()), "width=%d: tiles do not overlap" % width)
		dc.finish()

## A night that brings more than gold holds the report still for at least
## two seconds, so a beginner can read it. A night with only gold stays quick.
## Each line counts the time that the report is at least 90% visible.
func test_a_busy_night_holds_the_report() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = false
	for busy in [true, false]:
		await _make("guardian", World.START, func():
			game.state["hero"]["mp"] = 0
			if busy:
				game.state["day"] = 7
				game.state["town"]["last_day"] = 7)
		adv.day_change_scale = 1.0
		adv._end_day()
		var dc: Control = adv._day_change
		if dc == null:
			check(false, "the change of day shows")
			continue
		dc.set_process(false)
		var readable := 0.0
		var step := 0.02
		while not dc.is_over():
			dc.advance(step)
			if not dc.is_over() and dc.report_alpha() >= 0.9:
				readable += step
		if busy:
			check(readable >= 2.0, "a new week's report holds for %.2f s, at least 2" % readable)
			check(dc.total > 3.0, "the busy night lasts %.2f s" % dc.total)
		else:
			check(absf(dc.total - 1.5) < 0.001, "a night with only gold lasts %.2f s" % dc.total)
	Sound.reduced_motion = was

## Hester's hires on a busy night go into one picture group and one hint
## line, so no news is cut.
func test_a_busy_night_keeps_every_hire() -> void:
	await _make("guardian", World.START, func():
		game.state["hero"]["mp"] = 0
		game.state["day"] = 7
		game.state["town"]["last_day"] = 7
		game.state["gold"] = 40000
		game.state["town"]["auto_build"] = true
		game.state["town"]["auto_recruit"] = true
		for b in ["barracks", "briar", "stables"]:
			game.state["town"]["built"][b] = true)
	adv.day_change_scale = 10.0
	adv._end_day()
	var news: Array = days_log.back() if not days_log.is_empty() else []
	var hires: Array = news.filter(func(n): return String(n).begins_with("Hester hired"))
	check(hires.size() >= 3, "the night hired 3 kinds of troop: %s" % [news])
	var dc: Control = adv._day_change
	if dc == null:
		check(false, "the change of day shows")
		return
	dc.set_process(false)
	await _frames(2)
	var hired: Array = dc.entries.filter(func(e): return e["kind"] == "hired")
	eq(hired.size(), 1, "one group of hires")
	if hired.size() == 1:
		eq(hired[0]["troops"].size(), hires.size(), "each kind hired has a tile")
	eq(dc.entries.filter(func(e): return e["kind"] == "text").size(), 0, "no news is left as text")
	var line: String = adv._info.text
	eq(line.count("Hester hired"), 1, "the hint line names the hires once: " + line)
	check(adv._info.get_line_count() <= 2, "the hint line fits 2 lines: " + line)
	dc.finish()

# --- Hints after a walk ------------------------------------------------------------

## A walk that ends at a signal post with automatic transfers calls the
## troops. Their message keeps the hint line, so no one-time hint is marked
## as shown behind it. A walk's hint waits two frames with a clear map, so
## each check waits four.
func test_no_hint_hides_behind_a_troop_call() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 6}
		game.mark_hint("move"))
	check(game.town_can_spend(), "the town can spend gold")
	_tap_cell(Vector2i(9, 9))
	_tap_cell(Vector2i(9, 9))
	await _frames(4)
	check(_adjacent(game.hero_pos(), Vector2i(9, 9)), "the hero reached the post")
	check(adv._info.text.contains("Quay Guards"), "the hint line names the troops: " + adv._info.text)
	check(not game.hint_shown("town"), "the town hint is still to come")
	# The next walk that opens nothing shows it.
	_tap_cell(Vector2i(7, 11))
	_tap_cell(Vector2i(7, 11))
	await _frames(4)
	check(adv._info.text.begins_with(adv.HINTS["town"]), "the town hint after a plain walk: " + adv._info.text)
	check(game.hint_shown("town"), "the town hint is recorded once it shows")

## Without automatic transfers, a signal post opens the town at once. The
## town hint would be out of date, so it waits.
func test_no_town_hint_when_the_walk_opens_the_post() -> void:
	await _make("guardian", World.START, func(): game.mark_hint("move"))
	_tap_cell(Vector2i(9, 9))
	_tap_cell(Vector2i(9, 9))
	await _frames(4)
	eq(reached_log, ["@reinforce"], "the post opens the troop controls")
	check(not game.hint_shown("town"), "the town hint is still to come")

## A walk that leaves 1 move, too few for any step, gives the End day hint
## with the cost of the cheapest step. The sidebar says 1 move, so the hint
## does not say "out of moves". The End day button still glows.
func test_end_day_hint_with_a_move_left_gives_the_cost() -> void:
	await _make("guardian", World.START, func(): game.mark_hint("move"))
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(6, 12), true)
	game.state["hero"]["mp"] = int(found["costs"].back()) + 1
	await adv._walk(found["path"], found["costs"], found["target"])
	await _frames(4)
	eq(int(game.state["hero"]["mp"]), 1, "the walk leaves 1 move")
	check(game.out_of_moves(), "no step fits in 1 move")
	var cheapest := 1 << 30
	for d in game.DIRS8:
		var p: Vector2i = game.hero_pos() + d
		if game._on_map(p) and game.passable(p):
			cheapest = mini(cheapest, game.step_cost(game.hero_pos(), p))
	eq(adv._info.text, "A step costs at least %d moves, and you have 1. Tap End day to rest until morning." % cheapest, "the hint gives the cost")
	check(game.hint_shown("end_day"), "the save records the hint")
	await _frames(2)
	check(adv._end_day_glow, "the End day button glows while its hint shows")

## A walk that uses up the moves and ends at Saltmere with automatic
## transfers keeps the End day hint for a later walk.
func test_end_day_hint_waits_behind_a_troop_call_in_town() -> void:
	await _make("guardian", Vector2i(6, 10), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"briar_scout": 4}
		game.mark_hint("move"))
	var found: Dictionary = game.find_path(game.hero_pos(), World.TOWN, true)
	game.state["hero"]["mp"] = int(found["costs"].back())
	await adv._walk(found["path"], found["costs"], found["target"])
	await _frames(4)
	check(game.out_of_moves(), "the hero is out of moves")
	check(adv._info.text.contains("Briar Scouts"), "the hint line names the troops: " + adv._info.text)
	check(not game.hint_shown("end_day"), "the End day hint is still to come")

# --- Candle memories -----------------------------------------------------------------

## The hero at the harbour with two lanterns lit. Pell's memory is seen, so
## only the Morrow and Quill candles have memories left.
func _harbour(hero: Vector2i) -> void:
	await _make("spellcaster", hero, func():
		game.set_flag("moth")
		game.state["lanterns"] = 2
		game.state["companion"] = "odile"
		game.set_flag("memory_candle_pell")
		game.mark_hint("move")
		game.mark_hint("town")
		game.mark_hint("end_day"))

## A walk that passes within two tiles of a candle with an unseen memory
## names the candle once on the hint line. The walk does not stop for it.
## The name waits two frames with a clear map, as a hint does.
func test_a_walk_past_a_candle_names_it_once() -> void:
	await _harbour(Vector2i(31, 5))
	_tap_cell(Vector2i(31, 8))
	_tap_cell(Vector2i(31, 8))
	await _frames(4)
	eq(game.hero_pos(), Vector2i(31, 8), "the walk went on to its end")
	check(adv._info.text.contains("Morrow steps"), "the hint line names the candle: " + adv._info.text)
	check(game.hint_shown("near_candle_morrow"), "the save records it")
	_tap_cell(Vector2i(31, 6))
	_tap_cell(Vector2i(31, 6))
	await _frames(4)
	_tap_cell(Vector2i(31, 8))
	_tap_cell(Vector2i(31, 8))
	await _frames(4)
	eq(adv._info.text, adv.HINT, "the candle is named once")
	eq(adv.candle_near(Vector2i(31, 8)), "", "a named candle is not named again")
	eq(adv.candle_near(Vector2i(30, 11)), "candle_quill", "a candle not yet named still can be")

## A long walk that passes a candle early and ends far from it says that the
## hero passed the candle, not that it is close by.
func test_a_candle_passed_early_is_not_called_close() -> void:
	await _harbour(Vector2i(31, 5))
	var goal := Vector2i(31, 13)
	_tap_cell(goal)
	_tap_cell(goal)
	await _frames(4)
	var end: Vector2i = game.hero_pos()
	check(absi(end.x - 29) > adv.CANDLE_NOTICE or absi(end.y - 9) > adv.CANDLE_NOTICE, "the walk ends far from the Morrow candle, at %s" % end)
	check(adv._info.text.contains("You passed a blue candle on the Morrow steps"), "the hint line: " + adv._info.text)
	check(not adv._info.text.contains("close by"), "not close by: " + adv._info.text)

## A walk that ends at guards never names a candle. The fight comes first,
## and the candle is still to be named.
func test_a_candle_is_never_named_at_a_fight() -> void:
	await _harbour(Vector2i(31, 9))
	game.set_flag("memory_candle_morrow")
	_tap_cell(Vector2i(29, 11))
	_tap_cell(Vector2i(29, 11))
	await _frames(4)
	eq(reached_log, ["@battle:harbour_storm"], "the squall stops the walk")
	check(adv._info.text.begins_with("Guards ahead"), "the hint line names the guards: " + adv._info.text)
	check(not game.hint_shown("near_candle_quill"), "the candle is still to be named")

## The candle that the goal points at is never named, because the goal
## already shows it. A memory that the player saw is never named.
func test_the_goal_candle_and_seen_memories_are_not_named() -> void:
	await _make("guardian", Vector2i(6, 9))
	eq(game.objective()["pos"], Vector2i(6, 7), "the goal is the Arden candle")
	eq(adv.candle_near(Vector2i(6, 9)), "", "the goal candle")
	await _harbour(Vector2i(31, 5))
	eq(adv.candle_near(Vector2i(30, 5)), "", "a candle whose memory was seen")
	eq(adv.candle_near(Vector2i(30, 8)), "candle_morrow", "a candle with an unseen memory")

# --- Lanterns, candles and the Town dot in the sidebar -----------------------------------

func _tracker_tap(at_lanterns: bool) -> void:
	var t: Control = adv._tracker
	_click(t, Vector2(t.size.x * (0.2 if at_lanterns else 0.8), t.size.y / 2.0))

## The lanterns count the lanterns lit, and a tap on them shows the goal
## without a walk, however often it comes. The candles count the memories
## seen.
func test_lanterns_and_candles_in_the_sidebar() -> void:
	for lit in [0, 1, 3]:
		await _make("spellcaster", Vector2i(10, 16), func():
			game.set_flag("moth")
			game.state["lanterns"] = lit
			game.set_flag("memory_candle_steps"))
		var side: Rect2 = adv._side.get_global_rect()
		var r: Rect2 = adv._tracker.get_global_rect()
		check(side.encloses(r) and r.size.y >= adv.TRACKER_H - 0.5, "%d lit: the row sits in the sidebar (%s)" % [lit, r])
		for i in 3:
			_tracker_tap(true)
			await _frames(1)
		check(adv._info.text.begins_with("%d of 3 lanterns lit." % lit), "%d lit: the tap names the count: %s" % [lit, adv._info.text])
		check(adv._info.text.contains("Goal:"), "%d lit: the tap shows the goal: %s" % [lit, adv._info.text])
		eq(walks_log.size(), 0, "%d lit: taps on the lanterns never walk" % lit)
		eq(game.hero_pos(), Vector2i(10, 16), "%d lit: the hero stays" % lit)
		var want: Vector2 = adv.map._clamp_cam(adv.map._center(game.objective()["pos"]) - adv.map.size / 2.0)
		await tree.create_timer(0.4).timeout
		check(adv.map.cam.distance_to(want) < 1.0, "%d lit: the view shows the goal" % lit)
		_tracker_tap(false)
		check(adv._info.text.begins_with("Candle memories seen: 1 of 4."), "the candles count the memories: " + adv._info.text)

## A tap on the candles shows the nearest candle on explored land whose
## memory is unseen and rings it for a moment, also with reduced motion. It
## only moves the view: the hero, the planned way, the journey and the fog
## stay as they were.
func test_candle_tap_shows_the_nearest_unseen_candle() -> void:
	var was: bool = Sound.reduced_motion
	for reduced in [false, true]:
		Sound.reduced_motion = reduced
		await _harbour(Vector2i(31, 5))
		game._reveal_around(Vector2i(29, 9))
		game._reveal_around(Vector2i(29, 12))
		_tap_cell(Vector2i(31, 7))
		var planned: Vector2i = adv.map.preview_goal
		adv.journey = {"goal": Vector2i(31, 13), "target_id": "", "label": "the quay", "expected": 0}
		var explored: String = game.state["explored"]
		eq(adv.nearest_unseen_candle(), "candle_morrow", "the Morrow candle is the nearest with a memory left")
		_tracker_tap(false)
		await _frames(1)
		check(adv._info.text.begins_with("Candle memories seen: 1 of 4. A blue candle burns on the Morrow steps."), "the hint line names it: " + adv._info.text)
		check(adv.candle_marked(), "reduced %s: the candle is marked" % reduced)
		await tree.create_timer(0.4).timeout
		var want: Vector2 = adv.map._clamp_cam(adv.map._center(Vector2i(29, 9)) - adv.map.size / 2.0)
		check(adv.map.cam.distance_to(want) < 1.0, "reduced %s: the view shows the candle" % reduced)
		eq(adv.map.preview_goal, planned, "the planned way stays")
		eq(adv.journey.get("goal"), Vector2i(31, 13), "the journey stays")
		eq(game.state["explored"], explored, "no fog lifts")
		eq(game.hero_pos(), Vector2i(31, 5), "the hero stays")
		eq(walks_log.size(), 0, "no walk")
		await tree.create_timer(adv.CANDLE_MARK_TIME).timeout
		check(not adv.candle_marked(), "reduced %s: the mark goes" % reduced)
	Sound.reduced_motion = was

## With no candle in sight, the candles say where to look: across the tide
## road once the ledger has named the families. Once every memory is seen,
## they count the hearths lit too.
func test_candle_tap_gives_a_clue_and_counts_hearths() -> void:
	for lit in [1, 2]:
		await _make("spellcaster", Vector2i(10, 16), func():
			game.set_flag("moth")
			game.state["lanterns"] = lit
			if lit >= 2:
				game.set_flag("lantern2")
			game.set_flag("memory_candle_steps"))
		eq(adv.nearest_unseen_candle(), "", "%d lit: no candle with a memory left is in sight" % lit)
		_tracker_tap(false)
		# Before the mill lantern raises the tide road, the other candles stand
		# where the player cannot go yet, so the clue only says where they are.
		var clue := "Look beside the houses across the tide road." if lit >= 2 else "The other candles are far to the east, past the cliffs."
		eq(adv._info.text, "Candle memories seen: 1 of 4. " + clue, "%d lit: the clue" % lit)
		if lit < 2:
			for id in ["candle_pell", "candle_morrow", "candle_quill"]:
				var path: Array = game.find_path(game.hero_pos(), World.object_by_id(id)["pos"])["path"]
				check(path.is_empty(), "%d lit: no way leads to %s yet" % [lit, id])
		check(not adv.candle_marked(), "%d lit: nothing is marked" % lit)
	await _make("spellcaster", Vector2i(10, 16), func():
		game.set_flag("moth")
		for id in World.FAMILIES:
			game.set_flag("memory_" + id)
		game.state["homes"] = {"candle_pell": true, "candle_quill": true})
	_tracker_tap(false)
	eq(adv._info.text, "Candle memories seen: 4 of 4. Hearths lit: 2 of 4.", "every memory seen")

## A gold dot on the Town button shows while the player can pay for a
## building or for a waiting recruit. It goes when neither is true.
func test_town_dot_shows_when_the_town_can_spend() -> void:
	await _make("guardian", World.START)
	check(game.town_can_spend(), "a new game can build")
	check(adv._town_dot.visible, "the dot shows")
	game.state["gold"] = 0
	game.changed.emit()
	check(not adv._town_dot.visible, "with no gold the dot goes")
	game.state["gold"] = 600
	game.state["town"]["pool"] = {}
	game.changed.emit()
	eq(adv._town_dot.visible, game.town_can_spend(), "the dot follows what the town can buy")
	var r: Rect2 = adv._town_dot.get_global_rect()
	check(adv._town_btn.get_global_rect().encloses(r), "the dot sits on the Town button")

## The Town button's mark has three states. A full gold dot shows while a
## building or a waiting troop costs no more than the gold above the reserve.
## A gold ring shows while every such purchase would spend part of the
## reserve. Nothing shows while the treasury pays for none.
func test_town_dot_is_a_ring_when_every_purchase_uses_the_reserve() -> void:
	# One tile east of the start, which counts as at Saltmere, where the
	# town hint has no use.
	await _make("guardian", World.START + Vector2i(1, 0))
	var town: Dictionary = game.state["town"]
	var cheapest := 1 << 30
	for k in Town.BUILDINGS:
		if Town.can_build(town, k):
			cheapest = mini(cheapest, int(Town.BUILDINGS[k]["cost"]))
	for t in town["pool"]:
		if int(town["pool"][t]) > 0:
			cheapest = mini(cheapest, int(Creatures.t(t)["cost"]))
	var reserve := int(town["reserve"])
	check(reserve > 0, "a new game keeps a reserve")
	for st in [[reserve + cheapest, "spare"], [reserve + cheapest - 1, "reserve"], [cheapest, "reserve"], [cheapest - 1, ""]]:
		game.state["gold"] = st[0]
		game.changed.emit()
		eq(game.town_spend(), st[1], "%d gold" % st[0])
		eq(adv._town_dot.visible, st[1] != "", "%d gold: the mark shows" % st[0])
		eq(adv._town_dot.get_meta("kind", ""), st[1], "%d gold: the mark's kind" % st[0])
		eq(game.town_can_spend(), st[1] != "", "%d gold: the town hint's test" % st[0])
		if st[1] != "":
			eq(adv.town_hint(), adv.TOWN_RESERVE_HINT if st[1] == "reserve" else adv.HINTS["town"], "%d gold: the town hint matches the mark" % st[0])
	# The one-time hint after a walk says the truth for a ring.
	game.mark_hint("move")
	game.state["gold"] = reserve + cheapest - 1
	game.changed.emit()
	adv._offer_hint("")
	check(adv._info.text.contains(adv.TOWN_RESERVE_HINT), "the hint names the reserve: " + adv._info.text)
	check(game.hint_shown("town"), "it is the one town hint, and it shows once")

# --- Gold to the counter ---------------------------------------------------------------

func _gold_shown() -> int:
	return int(adv._gold.text.replace(" gold", "").replace(",", ""))

## Picked-up gold flies to the counter as coins, and the figure counts up to
## the new treasury. With reduced motion the figure changes at once.
func test_picked_up_gold_flies_to_the_counter() -> void:
	var was: bool = Sound.reduced_motion
	for reduced in [false, true]:
		Sound.reduced_motion = reduced
		await _make("guardian", Vector2i(3, 5))
		var before := int(game.state["gold"])
		adv._use_object(World.object_by_id("gold_west"))
		var after := int(game.state["gold"])
		eq(after, before + 300, "the gold is in the treasury")
		if reduced:
			check(not adv.coins_flying(), "no coins fly with reduced motion")
			eq(_gold_shown(), after, "the figure changes at once")
			check(adv._gold_flash > 0.0, "the figure lights up")
		else:
			check(adv.coins_flying(), "coins fly to the counter")
			eq(_gold_shown(), before, "the figure waits for the first coin")
			await tree.create_timer(0.3).timeout
			check(adv.coins_flying(), "the coins are still on their way")
			await tree.create_timer(1.0).timeout
			check(not adv.coins_flying(), "the coins have landed")
			eq(_gold_shown(), after, "the figure counted up to the treasury")
	Sound.reduced_motion = was

## The night's gold waits for morning, then flies from the report's coin.
## A tap that ends the night shows the new figure at once.
func test_the_days_gold_arrives_in_the_morning() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = false
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 0)
	adv.day_change_scale = 1.0
	var before := int(game.state["gold"])
	adv._end_day()
	var after := int(game.state["gold"])
	check(after > before, "the night brought gold")
	await _frames(2)
	eq(_gold_shown(), before, "the figure waits during the night")
	var dc: Control = adv._day_change
	var flew := false
	while adv.day_changing():
		await _frames(1)
		flew = flew or adv.coins_flying()
	check(flew, "coins flew in the morning")
	await tree.create_timer(1.2).timeout
	eq(_gold_shown(), after, "the figure shows the new treasury")
	adv.day_change_scale = 10.0
	game.state["hero"]["mp"] = 0
	before = int(game.state["gold"])
	adv._end_day()
	after = int(game.state["gold"])
	await _frames(2)
	adv._day_change.finish()
	await _frames(1)
	eq(_gold_shown(), after, "after a tap the figure is up to date")
	check(not adv.coins_flying(), "no coins fly after the tap")
	Sound.reduced_motion = was

## A dwelling that Hester built brings its first recruits that morning. The
## report shows the building with those recruits beside it, and no line of
## text. Gold that Hester spent shows beside the income.
func test_morning_report_shows_a_new_dwelling_and_its_recruits() -> void:
	var s := {"gold": 1000, "town": Town.new_town(), "army": [{"type": "quay_guard", "count": 5}]}
	s["town"]["plan"] = "defence"
	s["town"]["auto_build"] = true
	var before := int(s["gold"])
	var news := Town.process_days(s, 2)
	check(s["town"]["built"].has("briar"), "Hester built the Briar Range")
	var report := DayChange.items(news, {})
	eq(report, [
		{"kind": "gold", "amount": Town.BASE_INCOME},
		{"kind": "built", "key": "briar", "name": "Briar Range", "troops": {"briar_scout": 6}}], "items")
	DayChange.add_spending(report, before, int(s["gold"]))
	eq(report[1], {"kind": "spent", "amount": 800}, "the cost of the Briar Range follows the income")
	var quiet := DayChange.items(["Day 3: +500 gold."], {})
	DayChange.add_spending(quiet, 100, 600)
	eq(quiet, [{"kind": "gold", "amount": 500}], "a night with no spending adds nothing")
	var dc: Control = DayChange.new()
	dc.setup(2, report, false, false, false)
	holder.add_child(dc)
	await tree.process_frame
	eq(dc.find_children("*", "Label", true, false).filter(func(l): return l.text.begins_with("Hester built the")), [],
		"no line of text repeats the news")
	var spent: Label = dc.find_child("Spent", true, false)
	check(spent != null and spent.text == "−800", "the spent gold shows as −800")
	dc.free()

## The report says where the troops are: the week's recruits are ready to
## hire, and Hester's hires wait in town. Under each new building is what it
## gives, with the same icon and number as its card in the town.
func test_morning_report_says_where_troops_wait_and_what_a_building_gives() -> void:
	var report := [
		{"kind": "gold", "amount": 750},
		{"kind": "recruits", "troops": {"quay_guard": 12, "briar_scout": 9}},
		{"kind": "built", "key": "hall", "name": Town.BUILDINGS["hall"]["name"]},
		{"kind": "built", "key": "briar", "name": Town.BUILDINGS["briar"]["name"], "troops": {"briar_scout": 6}},
		{"kind": "hired", "troops": {"briar_scout": 7, "quay_guard": 1}}]
	for width in [1600, 1560, 1280]:
		holder.size = Vector2(width, 720)
		var dc: Control = DayChange.new()
		dc.setup(8, report, true, false, true)
		holder.add_child(dc)
		dc.set_process(false)
		await _frames(2)
		var labels: Array = dc._report.find_children("*", "Label", true, false).map(func(l): return l.text)
		check(labels.has("Ready to hire"), "width=%d: the recruits are ready to hire: %s" % [width, labels])
		check(labels.has("Hired in town"), "width=%d: the hires wait in town: %s" % [width, labels])
		check(not labels.has("New recruits") and not labels.has("Hester hired"), "width=%d: the old captions are gone" % width)
		var rows: Array = dc._report.find_children("Benefit", "HBoxContainer", true, false)
		eq(rows.size(), 2, "width=%d: a benefit row under each new building" % width)
		var values: Array = dc._report.find_children("Value", "Label", true, false).map(func(l): return l.text)
		check(values.has("+%d a day" % int(Town.BUILDINGS["hall"]["income"])), "width=%d: the Town Hall gives its gold: %s" % [width, values])
		check(values.has("+%d a week" % int(Town.BUILDINGS["briar"]["growth"])), "width=%d: the Briar Range gives its archers: %s" % [width, values])
		check(dc._report.find_children("Coins", "TextureRect", true, false).size() == 1, "width=%d: the Town Hall shows its coins" % width)
		# The new dwelling shows its unit once: the tile of its first recruits
		# beside it, with both numbers.
		var texts := func(n: Node) -> Array: return n.find_children("*", "Label", true, false).map(func(l): return l.text)
		var briar: Control = null
		for g in dc._report.find_children("*", "VBoxContainer", true, false):
			var cap: Label = g.get_child(0) as Label
			if cap != null and cap.text == "Hester built" and texts.call(g).has("Briar Range"):
				briar = g
		check(briar != null, "width=%d: the Briar Range has its group" % width)
		if briar != null:
			var tiles: Array = briar.find_children("*", "", true, false).filter(func(n): return n is UnitTile)
			eq(tiles.size(), 1, "width=%d: one Briar Scout tile beside the Briar Range" % width)
			if tiles.size() == 1:
				eq(tiles[0].band_text, "+6", "width=%d: the tile counts the first recruits" % width)
			check(texts.call(briar).has("+%d a week" % int(Town.BUILDINGS["briar"]["growth"])), "width=%d: the row keeps the weekly growth" % width)
		var screen: Rect2 = holder.get_global_rect()
		for c in dc._report.find_children("*", "Control", true, false):
			if (c as Control).is_visible_in_tree():
				check(screen.encloses((c as Control).get_global_rect()), "width=%d: %s fits the screen" % [width, c])
		dc.free()

## With Auto-hire on, Hester hires the week's recruits on the same night.
## Those troops show only under "Hired in town", so "Ready to hire" never
## counts a troop that the town no longer has for hire.
func test_morning_report_counts_only_recruits_still_for_hire() -> void:
	for gold in [2600, 900]:
		var s := {"gold": gold, "day": 8, "town": Town.new_town(), "army": [{"type": "quay_guard", "count": 5}]}
		s["town"]["last_day"] = 7
		s["town"]["pool"] = {}
		s["town"]["auto_recruit"] = true
		s["town"]["built"]["briar"] = true
		var growth: Dictionary = Town.weekly_growth(s["town"])
		var report := DayChange.items(Town.process_days(s, 8), growth)
		var dc: Control = DayChange.new()
		dc.setup(8, report, true, false, true)
		holder.add_child(dc)
		await _frames(1)
		var shown := {}
		var ready: Control = null
		for g in dc._report.find_children("*", "VBoxContainer", true, false):
			var cap: Label = g.get_child(0) if g.get_child_count() > 0 and g.get_child(0) is Label else null
			if cap != null and cap.text == DayChange.READY_CAPTION:
				ready = g
		if ready != null:
			for t in ready.find_children("*", "Control", true, false):
				if t.get_script() == preload("res://ui/unit_tile.gd"):
					shown[t.type_key] = int(String(t.band_text).trim_prefix("+"))
		for k in growth:
			var waiting := int(s["town"]["pool"].get(k, 0))
			check(int(shown.get(k, 0)) <= waiting, "gold=%d: %s ready to hire shows %d, the town has %d" % [gold, k, int(shown.get(k, 0)), waiting])
		if s["town"]["pool"].values().all(func(v): return int(v) == 0):
			check(ready == null, "gold=%d: no Ready to hire group once Hester hired every recruit" % gold)
		dc.free()
	eq(DayChange.still_for_hire({"quay_guard": 8, "briar_scout": 6}, {"briar_scout": 6, "quay_guard": 6}), {"quay_guard": 2},
		"the recruits that Hester did not hire")
	eq(DayChange.still_for_hire({"quay_guard": 8}, {}), {"quay_guard": 8}, "with no hires every recruit is for hire")


## Presses and releases at a point on the canvas, through the window's own
## transform, as a finger on the screen would.
func _tap_canvas(pos: Vector2) -> void:
	var at: Vector2 = tree.root.get_final_transform() * pos
	_press_at(at, true)
	_press_at(at, false)

func _button(text: String) -> Button:
	for b in adv.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null

## The second tap of a double tap on End day comes too soon to end the change
## of day, so the player still sees the morning report. A tap after the short
## delay ends it.
func test_a_quick_second_tap_keeps_the_morning_report() -> void:
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 0, 1280)
	adv.day_change_scale = 10.0
	_tap_canvas(adv._end_day_btn.get_global_rect().get_center())
	await _frames(1)
	check(adv.day_changing(), "End day starts the change")
	await tree.create_timer(0.15).timeout
	_tap_canvas(adv._end_day_btn.get_global_rect().get_center())
	await _frames(1)
	check(adv.day_changing(), "a second tap 0.15 s later leaves the report on screen")
	eq(int(game.state["day"]), 2, "one day ended")
	await tree.create_timer(DayChange.TAP_DELAY_MS / 1000.0 + 0.05).timeout
	var at: Vector2 = tree.root.get_final_transform() * adv._end_day_btn.get_global_rect().get_center()
	_press_at(at, true)
	await _frames(1)
	check(not adv.day_changing(), "a tap after the delay ends the change")
	_press_at(at, false)
	await _frames(1)
	eq(int(game.state["day"]), 2, "the tap that ended the change ended no day")

## Android Back during the change of day ends it, as a tap does, and opens
## no menu. A second Back in the short pause after it opens no menu either.
func test_back_ends_the_day_change_without_the_menu() -> void:
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 0)
	adv.day_change_scale = 10.0
	var menus: Array = []
	adv.open_menu.connect(func(): menus.append(1))
	adv._end_day()
	await _frames(1)
	check(adv.day_changing(), "the change of day shows")
	check(adv.handle_back(), "Back is used by the change of day")
	check(not adv.day_changing(), "Back ends the change")
	eq(int(adv._moves_bar.get_meta("value")), int(game.stats()["max_mp"]), "the Moves bar is full")
	check(adv.handle_back(), "a second Back in the pause is used too")
	await tree.create_timer(adv.TAP_GRACE_MS / 1000.0 + 0.05).timeout
	check(not adv.handle_back(), "after the pause Back reaches the menu again")
	eq(menus, [], "no menu from the adventure itself")

## A troop call with many kinds fits the action box in two lines. Kinds that
## do not fit are counted, so the line never hides troops without a word.
func test_a_long_troop_call_counts_what_does_not_fit() -> void:
	await _make("guardian", Vector2i(3, 10), func():
		game.state["town"]["garrison"] = {"quay_guard": 1200, "briar_scout": 340, "hillrunner": 120, "bell_warden": 80}, 1280)
	await _frames(3)
	check(adv._action.visible and adv._action_btn.get_meta("kind", "") == "call", "the call shows in town")
	var text: String = adv._action_text.text
	check(adv._action_text.get_line_count() <= 2, "the call fits two lines: " + text)
	var named := 0
	for t in ["Quay Guards", "Briar Scouts", "Hillrunners", "Bell Wardens"]:
		if text.contains(t):
			named += 1
	check(named == 4 or text.contains("%d more kind" % (4 - named)), "every kind is named or counted: " + text)
	check(named < 4, "at 1280 wide, four large groups do not all fit, so the test checks the count: " + text)
	eq(adv.call_text("Saltmere", {"quay_guard": 8}), "New troops at Saltmere: 8 Quay Guards.", "a short call is whole")

# --- The morning report after the app was away (playtest F08) ----------------

## Sets up a night that brings a new week, a building, hires and the salt
## mine, so the morning report has every kind of entry.
func _busy_night() -> void:
	game.state["hero"]["mp"] = 0
	game.state["day"] = 7
	game.state["town"]["last_day"] = 7
	game.state["mines"] = 1
	game.state["town"]["auto_build"] = true
	game.state["town"]["auto_recruit"] = true

## Home during the morning report: the change of day stands still while the
## app is away, even when the first frame back reports the whole time away.
## Back in the app, the report shows in full and holds for HOLD and
## RETURN_HOLD seconds, and a tap at once does not end it.
func test_the_morning_report_waits_while_the_app_is_away() -> void:
	var was: bool = Sound.reduced_motion
	for reduced in [false, true]:
		Sound.reduced_motion = reduced
		await _make("guardian", World.START, _busy_night)
		adv.day_change_scale = 1.0
		adv._end_day()
		var dc: Control = adv._day_change
		if dc == null:
			check(false, "the change of day shows")
			continue
		dc.set_process(false)
		# Leave late, when the report has begun to fade.
		while not dc.is_over() and dc.progress() < 0.85:
			dc.advance(0.02)
		check(not dc.is_over(), "reduced=%s: the change still shows when the app leaves" % reduced)
		dc.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		dc._process(30.0)
		check(not dc.is_over(), "reduced=%s: the change stands still while the app is away" % reduced)
		dc.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		dc._process(30.0)
		check(not dc.is_over(), "reduced=%s: the first frame back does not end the change" % reduced)
		check(dc.report_alpha() >= 0.99, "reduced=%s: the report shows in full again: %.2f" % [reduced, dc.report_alpha()])
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		dc._gui_input(press)
		check(not dc.is_over(), "reduced=%s: a tap at once does not end the report" % reduced)
		var readable := 0.0
		while not dc.is_over():
			dc.advance(0.02)
			if not dc.is_over() and dc.report_alpha() >= 0.9:
				readable += 0.02
		check(readable >= DayChange.HOLD + DayChange.RETURN_HOLD - 0.1,
			"reduced=%s: the report holds for %.2f s after the return" % [reduced, readable])
	Sound.reduced_motion = was

## A stop of the app during the morning report: the save holds the day of
## the report, and the next adventure screen shows the same report again from
## the town's news. Once it ends, the save forgets it, and the screen after
## that shows no report.
func test_continue_shows_the_morning_report_again_after_a_stop() -> void:
	await _make("guardian", World.START, _busy_night)
	adv.day_change_scale = 1.0
	adv._end_day()
	var dc: Control = adv._day_change
	if dc == null:
		check(false, "the change of day shows")
		return
	dc.set_process(false)
	eq(game.state.get(adv.REPORT_KEY, 0), 8, "the save holds the day of the report")
	var shown: Array = dc.entries.duplicate(true)
	check(shown.any(func(e): return e["kind"] == "built") and shown.any(func(e): return e["kind"] == "hired")
		and shown.any(func(e): return e["kind"] == "spent"), "the night built, hired and spent: %s" % [shown])
	# The app stops: the screen goes, and the saved game comes back.
	var saved: String = game.snapshot()
	for c in holder.get_children():
		c.free()
	game.restore_snapshot(saved)
	adv = Adventure.new()
	adv.walk_step_time = 0.0
	adv.day_change_scale = 1.0
	holder.add_child(adv)
	await _frames(3)
	check(adv.day_changing(), "the report shows again")
	if adv.day_changing():
		eq(adv._day_change.day, 8, "the report of day 8")
		eq(adv._day_change.entries, shown, "the same report")
		check(adv._day_change.week_begins, "the new week is named again")
		adv._day_change.finish()
	await _frames(1)
	check(not game.state.has(adv.REPORT_KEY), "the save forgets the report once it ends")
	for c in holder.get_children():
		c.free()
	adv = Adventure.new()
	adv.day_change_scale = 1.0
	holder.add_child(adv)
	await _frames(3)
	check(not adv.day_changing(), "the next screen shows no report")

## A save without the report key, as from an older version, shows no report.
## Neither does a save whose story or level-up comes first after Continue.
func test_no_old_morning_report_without_the_key_or_under_a_story() -> void:
	for c in [["no key", func(): pass], ["a story", func():
			game.state[Adventure.REPORT_KEY] = int(game.state["day"])
			game.state["pending_story"] = "bram"]]:
		await _make("guardian", World.START, func():
			game.state["day"] = 8
			game.state["town"]["news"] = ["Day 8: +500 gold.", "Hester hired 4 Quay Guards for the garrison."]
			c[1].call())
		for ch in holder.get_children():
			ch.free()
		adv = Adventure.new()
		adv.day_change_scale = 1.0
		holder.add_child(adv)
		await _frames(3)
		check(not adv.day_changing(), "%s: no report" % c[0])
		check(not game.state.has(Adventure.REPORT_KEY), "%s: the save holds no report day" % c[0])

# --- The army's joined badges (playtest F07) -----------------------------------

## The "+8" badge on the army strip marks the troops that joined today. The
## change of day clears it, with or without the change shown, and a short
## night on a journey clears it too.
func test_the_joined_badge_goes_when_the_day_changes() -> void:
	for scale in [0.0, 1.0]:
		await _make("guardian", World.START, func():
			game.state["town"]["auto_send"] = true
			game.state["town"]["garrison"] = {"quay_guard": 8})
		await _walk_to(Vector2i(13, 10))
		eq(adv._joined, {"quay_guard": 8}, "scale=%s: the badge marks the guards" % scale)
		adv.day_change_scale = scale
		game.state["hero"]["mp"] = 0
		adv._end_day()
		eq(adv._joined, {}, "scale=%s: the badge goes at night" % scale)
		if adv.day_changing():
			adv._day_change.finish()
		await _frames(1)
		eq(adv._joined, {}, "scale=%s: no badge in the morning" % scale)
	await _make("guardian", World.START, func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8}
		game.state["hero"]["mp"] = 10)
	await _walk_to(Vector2i(13, 10))
	eq(adv._joined, {"quay_guard": 8}, "the badge after the stop beside the post")
	adv.walk_step_time = 0.0
	adv._rest(true)
	eq(adv._joined, {}, "a night on a journey clears the badge")

# --- Auto-send at dawn (playtest F14) -------------------------------------------

## The hero camps beside the signal post with Auto-send on, and troops wait
## in town. In the morning they join as on a walk past the post: the card
## shows them, the hint line names them over the night's news, and no call
## is offered. While the morning report shows, the army is unchanged, so the
## card never shows under the report.
func test_auto_send_takes_the_troops_at_dawn_beside_a_post() -> void:
	for scale in [0.0, 1.0]:
		await _make("guardian", Vector2i(10, 10), func():
			game.state["town"]["auto_send"] = true
			game.state["town"]["garrison"] = {"hillrunner": 1}
			game.state["hero"]["mp"] = 0)
		eq(game.station_near(), "waypoint", "scale=%s: the hero camps beside the post" % scale)
		var runners := _count("hillrunner")
		adv.day_change_scale = scale
		adv._end_day()
		if scale > 0.0:
			check(adv.day_changing(), "scale=%s: the morning report shows" % scale)
			eq(_count("hillrunner"), runners, "scale=%s: nobody joins under the report" % scale)
			check(adv.joined_card() == null, "scale=%s: no card under the report" % scale)
			adv._day_change.finish()
		await _frames(1)
		eq(_count("hillrunner"), runners + 1, "scale=%s: the Hillrunner joined at dawn" % scale)
		eq(int(game.state["town"]["garrison"].get("hillrunner", 0)), 0, "scale=%s: nobody waits in town" % scale)
		eq(_card_tiles(), {"hillrunner": [runners + 1, "+1"]}, "scale=%s: the card shows the Hillrunner" % scale)
		eq(adv._joined, {"hillrunner": 1}, "scale=%s: the army strip marks it" % scale)
		check(adv._info.text.begins_with("Joined the army at the signal post: 1 Hillrunner.\nDay 2"),
			"scale=%s: the hint names who joined over the news: %s" % [scale, adv._info.text])
		check(not adv._action.visible, "scale=%s: no call is offered" % scale)

## At dawn, Keep in town holds its share back, as on the road. With Auto-send
## off, the troops wait and the sidebar offers the call, as before.
func test_dawn_keeps_the_garrison_share_and_needs_auto_send() -> void:
	await _make("guardian", Vector2i(10, 10), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["keep"] = "half"
		game.state["town"]["garrison"] = {"quay_guard": 8}
		game.state["hero"]["mp"] = 0)
	var guards := _count("quay_guard")
	adv._end_day()
	await _frames(1)
	eq(_count("quay_guard"), guards + 4, "half the guards joined")
	check(adv._info.text.contains("Keep in town holds some back."), "the hint says why some stay: " + adv._info.text)
	await _make("guardian", Vector2i(10, 10), func():
		game.state["town"]["garrison"] = {"quay_guard": 8}
		game.state["hero"]["mp"] = 0)
	adv._end_day()
	await _frames(1)
	eq(_count("quay_guard"), guards, "with Auto-send off the army is unchanged")
	check(adv.joined_card() == null, "and no card shows")
	check(adv._action.visible and adv._action_btn.get_meta("kind", "") == "call", "the sidebar offers the call")
	# Away from any station, nobody joins at dawn.
	await _make("guardian", Vector2i(13, 10), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 8}
		game.state["hero"]["mp"] = 0)
	adv._end_day()
	await _frames(1)
	eq(_count("quay_guard"), guards, "away from a station the army is unchanged")
	check(adv.joined_card() == null, "no card away from a station")

## After a stop during the morning report, the report shows again on
## Continue, and the troops join after it.
func test_dawn_troops_join_after_the_replayed_report() -> void:
	await _make("guardian", Vector2i(10, 10), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"hillrunner": 2}
		game.state["hero"]["mp"] = 0)
	var runners := _count("hillrunner")
	adv.day_change_scale = 1.0
	adv._end_day()
	var saved: String = game.snapshot()
	for c in holder.get_children():
		c.free()
	game.restore_snapshot(saved)
	adv = Adventure.new()
	adv.day_change_scale = 1.0
	holder.add_child(adv)
	await _frames(3)
	check(adv.day_changing(), "the report shows again")
	eq(_count("hillrunner"), runners, "nobody joins under the report")
	if adv.day_changing():
		adv._day_change.finish()
	await _frames(1)
	eq(_count("hillrunner"), runners + 2, "the Hillrunners joined after the report")
	check(adv.joined_card() != null, "the card shows them")

## Camp and walk on to the signal post, when the hero already stands beside
## it: the journey arrives without a walk, so the troops join at dawn, and
## the post makes no second, empty call.
func test_dawn_troops_join_when_a_journey_arrives_without_a_walk() -> void:
	await _make("guardian", Vector2i(10, 10), func():
		game.state["town"]["auto_send"] = true
		game.state["town"]["garrison"] = {"quay_guard": 5}
		game.state["hero"]["mp"] = 0)
	var post: Dictionary = World.object_by_id("post_road")
	check(_adjacent(game.hero_pos(), post["pos"]), "the hero stands beside the post")
	var guards := _count("quay_guard")
	adv.journey = {"goal": post["pos"], "target_id": "post_road", "label": "the signal post", "expected": 1 << 30}
	await adv.walk_on()
	await _frames(1)
	eq(int(game.state["day"]), 2, "the hero camped")
	eq(_count("quay_guard"), guards + 5, "the guards joined at dawn")
	eq(_card_tiles(), {"quay_guard": [guards + 5, "+5"]}, "the card shows them")
	check(not adv._info.text.contains("No spare troops"), "no empty second call: " + adv._info.text)

# --- Rest anyway (playtest F15) ----------------------------------------------

## Arms End day with moves left, as a first tap does.
func _arm_end_day() -> void:
	game.state["hero"]["mp"] = 36
	adv._end_day()
	check(adv._end_day_armed and adv._end_day_btn.text == "Rest anyway", "End day is armed")

## A first tap on End day with moves left arms Rest anyway. Any other action
## disarms it: the troop call, the other sidebar buttons and pictures, and a
## press anywhere on the screen. The warning leaves the hint line, and the
## next End day tap only arms it again.
func test_rest_anyway_disarms_on_any_other_action() -> void:
	var actions := {
		"Call them to the army": func(): adv._on_action(),
		"Town": func(): _button("Town").pressed.emit(),
		"Journal": func(): _button("Journal").pressed.emit(),
		"Menu": func(): _button("Menu").pressed.emit(),
		"Hero": func(): adv.look_at_hero(),
		"Goal": func(): adv.look_at_goal(),
		"the hero card": func(): adv.open_sheet(-1),
		"the lanterns": func(): _tracker_tap(true),
		"a press on the map": func(): _press_at(_screen_of(Vector2i(4, 12)), true),
	}
	for name in actions:
		await _make("guardian", Vector2i(10, 10), func(): game.state["town"]["garrison"] = {"hillrunner": 1}, 1280)
		_arm_end_day()
		actions[name].call()
		await _frames(1)
		check(not adv._end_day_armed, "%s disarms Rest anyway" % name)
		eq(adv._end_day_btn.text, "End day", "%s: the button reads End day" % name)
		check(not adv._info.text.contains("Tap Rest anyway"), "%s: the warning goes: %s" % [name, adv._info.text])
		for c in holder.get_children():
			if c.has_meta("hero_sheet"):
				c.free()
		adv._end_day()
		eq(int(game.state["day"]), 1, "%s: the next End day tap ends no day" % name)
	# A press on End day itself keeps it armed, so the second tap rests.
	await _make("guardian", Vector2i(10, 10), func(): pass, 1280)
	_arm_end_day()
	_press_at(tree.root.get_final_transform() * adv._end_day_btn.get_global_rect().get_center(), true)
	await _frames(1)
	check(adv._end_day_armed, "a press on Rest anyway keeps it armed")
	adv._end_day()
	eq(int(game.state["day"]), 2, "the second tap rests")

# --- Floating labels on the map (playtest F16) ---------------------------------

## The screen rect of the toast's plate.
func _toast_rect() -> Rect2:
	return adv._toast_plate.get_global_rect()

## "Call them to the army" floats "+1 Hillrunner" just above the hero, on a
## parchment plate like the map's place names, inside the map on every screen.
## A toast with no place, such as a find, sits under the objective bar.
func test_the_joined_label_floats_over_the_hero_on_a_plate() -> void:
	for width in [1600, 1560, 1280]:
		await _make("guardian", Vector2i(10, 10), func(): game.state["town"]["garrison"] = {"hillrunner": 1}, width)
		check(adv._action.visible and adv._action_btn.get_meta("kind", "") == "call", "width=%d: the call shows" % width)
		adv._on_action()
		await _frames(2)
		eq(adv._toast.text, "+1 Hillrunner", "width=%d: the label" % width)
		check(adv._toast_plate.visible and adv._toast_plate.modulate.a > 0.9, "width=%d: the plate shows" % width)
		var r := _toast_rect()
		var hero: Vector2 = adv.map.get_global_transform() * (adv.map.hero_px - adv.map.cam)
		check(absf(r.get_center().x - hero.x) < 2.0, "width=%d: the label is centred over the hero: %s, hero %s" % [width, r, hero])
		check(r.end.y < hero.y and hero.y - r.end.y < 80.0, "width=%d: the label sits just above the hero: %s, hero %s" % [width, r, hero])
		check(r.size.y < 40.0, "width=%d: the label is small: %s" % [width, r.size])
		var box: StyleBoxFlat = adv._toast_plate.get_theme_stylebox("panel")
		check(box.bg_color.v > 0.8 and box.bg_color.a == 1.0, "width=%d: the plate is opaque parchment" % width)
		check(adv._toast.get_theme_color("font_color").v < 0.4, "width=%d: the words are dark on the plate" % width)
		var map_r: Rect2 = adv.map.get_global_rect()
		check(map_r.encloses(r), "width=%d: the label stays on the map: %s in %s" % [width, r, map_r])
		# The label follows the hero when the view moves.
		adv.map.cam += Vector2(-60, 30)
		await _frames(1)
		var moved := _toast_rect()
		check(moved.position.distance_to(r.position + Vector2(60, -30)) < 2.0, "width=%d: the label follows the view: %s to %s" % [width, r, moved])
		# A toast with no place sits under the objective bar, in the middle of the map.
		adv.toast("Back where you stood before the battle.")
		await _frames(1)
		r = _toast_rect()
		check(r.position.y >= adv._top.get_global_rect().end.y, "width=%d: under the objective bar: %s" % [width, r])
		check(absf(r.get_center().x - map_r.get_center().x) < 2.0, "width=%d: in the middle of the map: %s" % [width, r])
	eq(Adventure.joined_text({"quay_guard": 8, "briar_scout": 2}), "+8 Quay Guards, +2 Briar Scouts", "each kind has its plus")
	# The toast goes by itself.
	adv.toast("Learned Mend")
	await tree.create_timer(3.4).timeout
	check(not adv._toast_plate.visible, "the label goes after a few seconds")

# --- Goal into the fog (playtest F17) -----------------------------------------

## The harbour lies in unexplored fog after the mill. Goal keeps the hero in
## view, with the start of the way, and the way runs off into the fog. The
## view no longer centres on the empty starfield. A second Goal tap still
## sets off. A goal in sight is still the middle of the view.
func test_goal_in_the_fog_frames_the_hero_and_the_way() -> void:
	var was: bool = Sound.reduced_motion
	Sound.reduced_motion = true
	for width in [1600, 1560, 1280]:
		await _make("guardian", Vector2i(21, 3), func():
			_bram_on_the_mill_road()
			game.state["lanterns"] = 2, width)
		var goal: Vector2i = game.objective()["pos"]
		check(not game.is_explored(goal), "width=%d: the goal is in the fog" % width)
		adv.look_at_goal()
		await _frames(1)
		var mv: Control = adv.map
		var path: Array = mv.preview.get("path", [])
		check(mv.preview_goal == goal and not path.is_empty(), "width=%d: the way is planned" % width)
		var view := Rect2(mv.cam, mv.size)
		var hero: Vector2 = mv._center(game.hero_pos())
		check(view.grow_individual(-100, -140, -100, -140).has_point(hero), "width=%d: the hero is in view, clear of the bars: %s, view %s" % [width, hero, view])
		check(not view.has_point(mv._center(goal)), "width=%d: the view is not on the goal in the fog" % width)
		var seen := 0
		var fogged := 0
		for cell in path:
			if view.has_point(mv._center(cell)):
				if game.is_explored(cell):
					seen += 1
				else:
					fogged += 1
		check(seen >= 2, "width=%d: the start of the way is in view: %d tiles" % [width, seen])
		check(fogged >= 1, "width=%d: the way runs into the fog in view: %d tiles" % [width, fogged])
		check(adv._info.text.contains("Tap it again"), "width=%d: the hint offers the next tap: %s" % [width, adv._info.text])
		adv.look_at_goal()
		await _frames(1)
		eq(walks_log.size(), 1, "width=%d: the second Goal tap sets off" % width)
	# A goal in sight is the middle of the view, as before.
	await _make("guardian", Vector2i(10, 16), func(): game.set_flag("moth"))
	var p: Vector2i = game.objective()["pos"]
	check(game.is_explored(p), "the market lantern is in sight")
	adv.look_at_goal()
	var want: Vector2 = adv.map._clamp_cam(adv.map._center(p) - adv.map.size / 2.0)
	check(adv.map.cam.distance_to(want) < 1.0, "the view centres on the goal in sight")
	Sound.reduced_motion = was

# --- Rest anyway and Back (review of playtest F15) ----------------------------

## Android Back on the map opens the menu, and Escape does the same on a
## computer. Both disarm Rest anyway, as a tap on Menu does, so that Back,
## Back and a later tap on End day never end the day by surprise.
func test_back_disarms_rest_anyway() -> void:
	for how in ["Android Back", "Escape"]:
		await _make("guardian", Vector2i(10, 10))
		_arm_end_day()
		if how == "Android Back":
			adv.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		else:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = true
			tree.root.push_input(key)
		await _frames(1)
		check(not adv._end_day_armed, "%s disarms Rest anyway" % how)
		eq(adv._end_day_btn.text, "End day", "%s: the button reads End day" % how)
		adv._end_day()
		eq(int(game.state["day"]), 1, "%s: the next End day tap ends no day" % how)

# --- Goal after a night (retest N01) -------------------------------------------

## A way that Goal drew yesterday stays on the map through the night. The
## first Goal tap of the new day shows the goal again and does not walk, so
## that a walk always follows two taps made on the same day.
func test_goal_after_a_night_shows_the_way_before_it_walks() -> void:
	await _make("guardian", World.START, func(): game.state["hero"]["mp"] = 0)
	adv.look_at_goal()
	await _frames(1)
	check(adv._goal_armed, "the first Goal tap arms Goal")
	adv._end_day()
	while adv.day_changing():
		adv._day_change.finish()
		await _frames(1)
	eq(int(game.state["day"]), 2, "a new day")
	adv.look_at_goal()
	await _frames(1)
	eq(walks_log.size(), 0, "the first Goal tap of the day does not walk")
	check(adv._info.text.contains("Tap it again"), "it shows the way: " + adv._info.text)
	adv.look_at_goal()
	await _frames(1)
	eq(walks_log.size(), 1, "the second Goal tap walks")

# --- The first troop send (playtest F10) ----------------------------------------

## The hero starts two tiles from Saltmere. That counts as at the town, so
## troops hired on day 1 with Auto-send off can join at once: the sidebar
## offers the call, and the call moves them. Three tiles away it does not.
func test_troops_hired_on_day_one_can_join_at_the_start() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["garrison"] = {"quay_guard": 8})
	eq(game.station_near(), "town", "the start counts as at Saltmere")
	eq(adv.nearby_station(), "town", "the town panel opens as at Saltmere")
	check(adv._action.visible and adv._action_btn.get_meta("kind", "") == "call", "the sidebar offers the call")
	check(adv._action_text.text.begins_with("New troops at Saltmere"), "the call names Saltmere: " + adv._action_text.text)
	var before := _count("quay_guard")
	adv._on_action()
	await _frames(1)
	eq(_count("quay_guard") - before, 8, "the eight guards joined")
	game.state["hero"]["pos"] = [5, 10]
	eq(game.station_near(), "", "three tiles from Saltmere is not at the town")
	game.state["hero"]["pos"] = [4, 12]
	eq(game.station_near(), "town", "two tiles off the road still counts")

# --- Small points after the 0.5.0 playtest --------------------------------------

## At the ending every candle in the sidebar burns gold, as on the map, also
## a candle whose memory the player never saw. Before the ending an unseen
## candle stands unlit.
func test_every_sidebar_candle_burns_at_the_ending() -> void:
	await _make("guardian", World.START)
	var ids := []
	for o in World.OBJECTS:
		if o["type"] == "candle":
			ids.append(o["id"])
	check(ids.size() > 1, "the map has candles")
	game.set_flag("memory_" + ids[0])
	check(adv.candle_burns(ids[0]), "a seen candle burns")
	check(not adv.candle_burns(ids[1]), "an unseen candle stands unlit before the ending")
	game.state["ending"] = "beacon"
	for id in ids:
		check(adv.candle_burns(id), id + " burns at the ending")
	game.state["ending"] = ""

# --- Power and smooth scrolling --------------------------------------------------

## Counts the redraws of the map's world layer, where the objects are drawn.
var _world_draws := 0

func _count_world_draws() -> void:
	_world_draws += 1

## A drag moves the map's layers on every frame, so the objects stay on the
## ground under them, and it redraws the objects only when the view has moved
## far. Ambient motion waits while the finger is down.
func test_a_drag_moves_the_map_layers_without_redrawing_them() -> void:
	var sound: Node = tree.root.get_node("Sound")
	var before: bool = sound.reduced_motion
	sound.reduced_motion = false
	await _make("guardian", Vector2i(12, 10))
	var mv: Control = adv.map
	mv._world.draw.connect(_count_world_draws)
	var start: Vector2 = mv.size / 2.0
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = start
	mv._gui_input(press)
	var at := start
	var anim: float = mv._anim
	_world_draws = 0
	for i in 8:
		at += Vector2(-16, 0)
		var move := InputEventMouseMotion.new()
		move.position = at
		mv._gui_input(move)
		await _frames(1)
		check(mv.objects_cam().distance_to(mv.cam) < 0.01, "frame %d: the objects sit on the ground under them" % i)
	check(mv.finger_drags(), "the finger drags the map")
	check(_world_draws <= 1, "8 moves of 16 pixels redraw the objects at most once, when the drag begins: %d" % _world_draws)
	eq(mv._anim, anim, "ambient motion waits during the drag")
	for i in 12:
		at += Vector2(-16, 0)
		var move := InputEventMouseMotion.new()
		move.position = at
		mv._gui_input(move)
		await _frames(1)
	check(_world_draws >= 2, "a long drag redraws the objects before their edge shows")
	press.pressed = false
	press.position = at
	mv._gui_input(press)
	check(not mv.finger_drags(), "the finger is up")
	await _frames(3)
	check(mv._anim > anim, "ambient motion runs again after the drag")
	mv._world.draw.disconnect(_count_world_draws)
	sound.reduced_motion = before

## With reduced motion the map draws its objects only after a change, and a
## minute after the last touch the ambient motion settles, so a phone left on
## the map draws nothing. A touch starts the motion again.
func test_the_map_draws_nothing_at_rest_once_settled() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	var sound: Node = tree.root.get_node("Sound")
	var before: bool = sound.reduced_motion
	await _make("guardian", Vector2i(12, 10))
	var mv: Control = adv.map
	mv._world.draw.connect(_count_world_draws)
	sound.reduced_motion = true
	await _frames(3)
	_world_draws = 0
	await _frames(10)
	eq(_world_draws, 0, "reduced motion: no redraws at rest")
	sound.reduced_motion = false
	await _frames(2)
	_world_draws = 0
	await tree.create_timer(0.3).timeout
	check(_world_draws >= 3, "ambient motion redraws the objects: %d in 0.3 s" % _world_draws)
	Calm.pretend_idle(Calm.SETTLE_AFTER_MS + 1000)
	await _frames(3)
	_world_draws = 0
	var anim: float = mv._anim
	await tree.create_timer(0.3).timeout
	eq(_world_draws, 0, "settled: no redraws")
	eq(mv._anim, anim, "settled: nothing moves")
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.pressed = true
	tree.root.push_input(key)
	await tree.create_timer(0.2).timeout
	check(mv._anim > anim and _world_draws > 0, "a touch starts the motion again")
	mv._world.draw.disconnect(_count_world_draws)
	sound.reduced_motion = before

## The town screen covers the whole map, so the map hides under it and costs
## nothing there. It shows again when the town closes.
func test_the_map_hides_under_the_town_screen() -> void:
	await _make("guardian", World.START)
	var town := Control.new()
	town.set_meta("town", true)
	holder.add_child(town)
	await _frames(2)
	check(not adv.map.visible, "the map hides under the town")
	check(adv.visible and adv.minimap.is_visible_in_tree(), "the sidebar stays")
	town.queue_free()
	await _frames(2)
	check(adv.map.visible, "the map shows again after the town")

## A map screen that replaces another uses the ground that the first one
## baked, so the map after a battle shows without baking again. Between map
## screens the bake waits under the scene root.
func test_a_new_map_uses_the_ground_baked_before() -> void:
	await _make("guardian", World.START)
	var ground: SubViewport = adv.map._bake_vp
	var mask: SubViewport = adv.map._mask_vp
	await _make("spellcaster", World.START)
	check(adv.map._bake_vp == ground and adv.map._mask_vp == mask, "the next map uses the same bake")
	await _frames(2)
	check(is_instance_valid(ground) and ground.get_parent() == tree.root, "the bake waits under the scene root")

## The End day button stops its pulse once ambient motion has settled, so a
## phone left on the map with no moves draws no frames. A touch starts the
## pulse again.
func test_the_end_day_glow_holds_still_once_settled() -> void:
	var Calm: Script = load("res://ui/calm.gd")
	var sound: Node = tree.root.get_node("Sound")
	var before: bool = sound.reduced_motion
	sound.reduced_motion = false
	await _make("guardian", Vector2i(12, 10))
	game.state["hero"]["mp"] = 0
	adv._info.text = Adventure.HINTS["end_day"]
	Calm.touched()
	var seen := {}
	for i in 6:
		adv._glow_town(true)
		seen[adv._end_day_btn.self_modulate] = true
		await tree.create_timer(0.08).timeout
	check(adv._end_day_glow, "the End day button glows while the hero has no moves")
	check(seen.size() > 1, "the End day glow pulses after a touch")
	Calm.pretend_idle(Calm.SETTLE_AFTER_MS + 1000)
	adv._glow_town(true)
	seen = {}
	for i in 6:
		adv._glow_town(true)
		seen[adv._end_day_btn.self_modulate] = true
		await tree.create_timer(0.08).timeout
	eq(seen.size(), 1, "settled: the End day glow holds still")
	check(adv._end_day_glow, "settled: the gold frame stays")
	Calm.touched()
	sound.reduced_motion = before

## A glide of the view, as the Hero and Goal buttons make, moves the camera in
## a tween, after the map's _process. The map redraws its top layer for each
## step of the glide, so the objective arrow stays at the edge of the view and
## the world layer covers the view.
func test_a_camera_glide_redraws_the_top_layer_on_each_step() -> void:
	var sound: Node = tree.root.get_node("Sound")
	var before: bool = sound.reduced_motion
	sound.reduced_motion = false
	await _make("guardian", World.START)
	await _frames(3)
	var mv: Control = adv.map
	adv.look_at_world(mv.cell_center(Vector2i(14, 22)))
	var last: Vector2 = mv.cam
	var steps := 0
	for i in 30:
		# The frame has ended: the tween moved the camera and the map drew.
		await tree.process_frame
		if mv.cam.distance_to(last) < 0.5:
			continue
		steps += 1
		check(mv._top_cam == mv.cam, "step %d: the top layer drew at the camera that shows it" % steps)
		check(not mv._drifted(mv._world_cam, mv._world_margin), "step %d: the world layer covers the view" % steps)
		last = mv.cam
	check(steps >= 5, "the view glides in several steps: %d" % steps)
	sound.reduced_motion = before

# --- Materials ------------------------------------------------------------------

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return String(l.text))

## The sidebar shows the three materials under the day and gold. A tap on
## them opens the panel with each stock, what arrives each morning and from
## where. Before the market opens it sells nothing. The tap that closes the
## panel walks nowhere.
func test_a_tap_on_the_materials_opens_their_panel() -> void:
	await _make("guardian", World.START, func():
		game.state["stock"] = {"timber": 4, "stone": 2, "bronze": 1}
		game.state["done"]["sawmill_camp"] = true
		game.state["done"]["sawmill"] = true)
	await _press_screen(adv._stock_row.get_global_rect().get_center())
	await _frames(2)
	var panel: Node = adv.get_node_or_null("StockPanel")
	check(panel != null, "the tap opened the panel")
	if panel == null:
		return
	var texts := _labels(panel)
	for t in ["Timber  4", "Stone  2", "Bell bronze  1", "+2 each morning from the Sawmill",
			"Win the Quarry for +2 each morning", "Win the Bell Foundry for +1 each morning"]:
		check(t in texts, "the panel says %s: %s" % [t, texts])
	check(panel.find_child("Buy_timber", true, false) == null, "no purchase before the market opens")
	check(String((panel.find_child("GoldLine", true, false) as Label).text).contains("+%d a day" % adv.gold_income()),
		"the gold line has the day's income")
	await tree.create_timer(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.1).timeout
	var close: Button = panel.find_child("Close", true, false)
	await _press_screen(close.get_global_rect().get_center())
	await _frames(2)
	check(not is_instance_valid(panel) or panel.is_queued_for_deletion(), "Close closed the panel")
	eq(walks_log, [], "the closing tap walks nowhere")

## Once the market is open the panel sells one of a material for gold. The
## buttons wait under the finger that opened the panel, the first tap arms
## a purchase and the second buys. The counters follow at once.
func test_the_market_in_the_panel_sells_after_two_taps() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["built"]["market"] = true
		game.state["gold"] = 1000
		game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0})
	adv.open_stock()
	await _frames(1)
	var panel: Node = adv.get_node("StockPanel")
	var buy: Button = panel.find_child("Buy_bronze", true, false)
	eq(buy.text, "Buy 1 · 350 gold", "the price of bell bronze")
	eq(buy.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the button waits")
	buy.pressed.emit()
	eq(int(game.state["gold"]), 1000, "a tap during the wait does nothing")
	await tree.create_timer(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.1).timeout
	buy = panel.find_child("Buy_bronze", true, false)
	eq(buy.mouse_filter, Control.MOUSE_FILTER_STOP, "the button takes taps after the wait")
	buy.pressed.emit()
	await _frames(1)
	eq(Materials.have(game.state, "bronze"), 0, "the first tap buys nothing")
	buy = panel.find_child("Buy_bronze", true, false)
	eq(buy.text, "Tap again · 350 gold", "the first tap arms the purchase")
	(panel.find_child("Buy_timber", true, false) as Button).pressed.emit()
	await _frames(1)
	eq(int(game.state["gold"]), 1000, "a tap on another material moves the arming")
	buy = panel.find_child("Buy_timber", true, false)
	buy.pressed.emit()
	await _frames(1)
	eq(Materials.have(game.state, "timber"), 1, "the second tap buys")
	eq(int(game.state["gold"]), 800, "for 200 gold")
	check("Timber  1" in _labels(panel), "the panel shows the new stock")
	eq((panel.find_child("Buy_timber", true, false) as Button).text, "Buy 1 · 200 gold", "the purchase is done")
	eq(StockPanel.ARM_MS, TownScreen.ARM_MS, "an armed purchase waits as long as in the town")
	game.state["gold"] = 100
	adv.get_node("StockPanel").free()
	adv.open_stock()
	await _frames(1)
	check((adv.get_node("StockPanel").find_child("Buy_stone", true, false) as Button).disabled, "no purchase without the gold")

## On the map too, a market purchase that would dip into the reserve asks
## the reserve question first, with the exact amounts, as every purchase by
## the player does.
func test_the_market_in_the_panel_asks_before_it_uses_the_reserve() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["built"]["market"] = true
		game.state["gold"] = 700
		game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0})
	adv.open_stock()
	await tree.create_timer(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.1).timeout
	var panel: Node = adv.get_node("StockPanel")
	(panel.find_child("Buy_timber", true, false) as Button).pressed.emit()
	await _frames(1)
	var nothing := panel.find_child("ReserveQuestion", true, false)
	check(nothing == null, "200 gold leaves the reserve of 500 whole, so no question")
	(panel.find_child("Buy_timber", true, false) as Button).pressed.emit()
	await _frames(1)
	eq(int(game.state["gold"]), 500, "the second tap buys above the reserve")
	(panel.find_child("Buy_bronze", true, false) as Button).pressed.emit()
	await _frames(1)
	var q: Node = panel.find_child("ReserveQuestion", true, false)
	check(q != null, "the first tap on a purchase into the reserve asks")
	eq(Materials.have(game.state, "bronze"), 0, "nothing bought before the answer")
	if q == null:
		return
	var words := " ".join(_labels(q))
	check(words.contains("Use your reserve?") and words.contains("Buying 1 bell bronze costs 350 gold")
		and words.contains("uses 350 gold of the reserve") and words.contains("leaves 150 gold"), "the exact amounts: " + words)
	await tree.create_timer(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.1).timeout
	(q.find_child("Keep", true, false) as Button).pressed.emit()
	await _frames(1)
	eq(int(game.state["gold"]), 500, "Keep my reserve keeps the gold")
	(panel.find_child("Buy_bronze", true, false) as Button).pressed.emit()
	await _frames(1)
	q = panel.find_child("ReserveQuestion", true, false)
	await tree.create_timer(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.1).timeout
	(q.find_child("BuyAnyway", true, false) as Button).pressed.emit()
	await _frames(1)
	eq(Materials.have(game.state, "bronze"), 1, "Buy anyway buys")
	eq(int(game.state["gold"]), 150, "for 350 gold")
	check("Bell bronze  1" in _labels(panel), "the panel shows the new stock")
	adv.get_node("StockPanel").free()

## Android Back on the map closes the market's reserve question as Keep my
## reserve does, and buys nothing. The next Back closes the panel. Neither
## opens the game menu over the panel.
func test_back_closes_the_market_question_then_the_panel_on_the_map() -> void:
	await _make("guardian", World.START, func():
		game.state["town"]["built"]["market"] = true
		game.state["gold"] = 700
		game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 0})
	adv.open_stock()
	await tree.create_timer(StockPanel.CHOICE_DELAY_MS / 1000.0 + 0.1).timeout
	var panel: Node = adv.get_node("StockPanel")
	(panel.find_child("Buy_bronze", true, false) as Button).pressed.emit()
	await _frames(1)
	check(panel.find_child("ReserveQuestion", true, false) != null, "the purchase into the reserve asks")
	check(adv.handle_back(), "Back answers the question")
	await _frames(1)
	check(panel.find_child("ReserveQuestion", true, false) == null, "Back closes the question")
	check(is_instance_valid(panel) and not panel.is_queued_for_deletion(), "the panel stays open")
	eq(int(game.state["gold"]), 700, "Back keeps the gold")
	eq(Materials.have(game.state, "bronze"), 0, "and buys nothing")
	check(adv.handle_back(), "Back closes the panel")
	await _frames(1)
	check(adv.get_node_or_null("StockPanel") == null, "the panel is closed")
	check(not adv.handle_back(), "with nothing open, Back is left to the menu")

## A gain of a material rises with its picture. Words alone have none.
func test_a_material_toast_shows_its_picture() -> void:
	await _make("guardian", World.START)
	var pic := ResourceArt.texture("timber")
	adv.toast("+1 timber", adv.map.hero_px, pic)
	check(adv._toast_icon.visible and adv._toast_icon.texture == pic, "the toast shows the timber")
	adv.toast("Plain words")
	check(not adv._toast_icon.visible, "a toast of words shows no picture")

## The morning report shows what the sites sent as pictures with numbers.
func test_the_morning_report_shows_the_materials_that_arrived() -> void:
	game.new_game("guardian", 5)
	var s: Dictionary = game.state.duplicate(true)
	s["done"]["sawmill"] = true
	s["done"]["quarry"] = true
	var news := Town.process_days(s, int(s["town"]["last_day"]) + 1)
	var report := DayChange.items(news, {})
	var got := report.filter(func(e): return e["kind"] == "materials")
	eq(got, [{"kind": "materials", "stock": {"timber": 2, "stone": 2}}], "the report counts what the sites sent")
	eq(DayChange.items(["Day 3: +500 gold."], {}).filter(func(e): return e["kind"] == "materials"), [], "no row without a site")
	var dc: Control = DayChange.new()
	dc.setup(2, report, false, false, false)
	holder.add_child(dc)
	await tree.process_frame
	var row: Node = dc.find_child("MaterialsRow", true, false)
	check(row != null, "the report has a row of materials")
	if row != null:
		check(row.find_child("Got_timber", true, false) != null and row.find_child("Got_stone", true, false) != null, "timber and stone show")
		check(row.find_child("Got_bronze", true, false) == null, "bell bronze did not arrive")
		check("+2" in _labels(row), "the numbers show: %s" % [_labels(row)])
	dc.free()

## On a morning when Hester has the gold for her next building but waits for
## a material, the morning report says so in one line that names the place
## the material comes from.
func test_the_morning_report_says_what_hester_waits_for() -> void:
	game.new_game("guardian", 5)
	var s: Dictionary = game.state.duplicate(true)
	s["stock"] = {"timber": 0, "stone": 0, "bronze": 0}
	s["gold"] = 5000
	s["town"]["auto_build"] = true
	var news := Town.process_days(s, int(s["town"]["last_day"]) + 1)
	var report := DayChange.items(news, {}, s)
	var line := "Hester waits for 1 timber and 2 stone. The sawmill and the quarry have them."
	eq(report.filter(func(e): return e["kind"] == "waits").map(func(e): return e["text"]), [line], "the report's line")
	var dc: Control = DayChange.new()
	dc.setup(2, report, false, false, false)
	holder.add_child(dc)
	await tree.process_frame
	check(line in _labels(dc), "the line shows: %s" % [_labels(dc)])
	dc.free()

## Every line that a waiting morning can bring fits one line of the morning
## report at 1280 by 720: one material or two, each site owned or not, and
## the market open or closed. On the Defence plan the line can also say what
## Hester keeps: the Tower's stone and bronze, or a Bell Warden's bronze.
func test_each_waiting_line_fits_one_line_at_1280() -> void:
	holder.size = Vector2(1280, 720)
	# Each case: what is missing, what of it she keeps and what for.
	var lacks := [[{"timber": 2}, {}, ""], [{"stone": 3}, {}, ""], [{"bronze": 2}, {}, ""],
		[{"timber": 1, "stone": 2}, {}, ""], [{"stone": 3, "bronze": 1}, {}, ""],
		[{"bronze": 1}, {"bronze": 2}, "a Bell Warden"], [{"stone": 1}, {"stone": 3}, "the Bell Tower"],
		[{"stone": 2, "bronze": 1}, {"bronze": 2}, "a Bell Warden"],
		[{"stone": 2, "bronze": 3}, {"stone": 3, "bronze": 1}, "the Bell Tower"],
		[{"timber": 1, "stone": 2}, {"stone": 3}, "the Bell Tower"]]
	var lines := 0
	for lack in lacks:
		var missing: Dictionary = lack[0]
		var keys: Array = missing.keys()
		for owned in range(1 << keys.size()):
			for market in [false, true]:
				var s := {"town": {"built": {"market": true} if market else {}}, "done": {}}
				for i in keys.size():
					if owned & (1 << i):
						s["done"][Materials.TABLE[keys[i]]["site"]] = true
				var text := DayChange.waits_line(missing, s, lack[1], lack[2])
				if not lack[1].is_empty():
					check(text.begins_with("Hester keeps "), "the line says what Hester keeps: " + text)
				var dc: Control = DayChange.new()
				dc.setup(2, [{"kind": "waits", "key": "briar", "missing": missing, "text": text}], false, false, true)
				holder.add_child(dc)
				dc.set_process(false)
				await _frames(2)
				var found := false
				for l in dc._report.find_children("*", "Label", true, false):
					if (l as Label).text == text:
						found = true
						eq((l as Label).get_line_count(), 1, "one line: " + text)
				check(found, "the line shows: " + text)
				dc.free()
				lines += 1
	eq(lines, 60, "every case")

## The first time the plan's next building has its gold but lacks a
## material, the hint line says what it lacks and where it comes from. It
## shows once.
func test_the_materials_hint_names_the_lack_once() -> void:
	await _make("guardian", World.START, func():
		for k in ["move", "end_day", "town"]:
			game.mark_hint(k)
		game.state["town"]["plan"] = "defence"
		game.state["town"]["built"]["briar"] = true
		game.state["gold"] = 5000
		game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1})
	eq(adv.materials_hint(), "Hill Stables: 1 more timber needed. Win the sawmill north of Saltmere.", "the hint")
	game.state["town"]["built"]["market"] = true
	eq(adv.materials_hint(), "Hill Stables: 1 more timber needed. Win the sawmill north of Saltmere or buy it at the market.", "the hint with the market")
	adv._offer_hint("")
	check(adv._info.text.contains("1 more timber needed"), "the hint shows: " + adv._info.text)
	check(game.hint_shown("materials"), "the hint is marked")
	adv._info.text = ""
	adv._offer_hint("")
	check(not adv._info.text.contains("needed"), "the hint shows once")
	game.state["gold"] = 100
	eq(adv.materials_hint(), "", "no materials hint while gold is short")

## The materials hint never tells the player to win a site that Saltmere
## already owns, because that site's material arrives each morning.
func test_the_materials_hint_skips_a_site_already_won() -> void:
	await _make("guardian", World.START, func():
		for k in ["move", "end_day", "town"]:
			game.mark_hint(k)
		game.state["town"]["plan"] = "defence"
		game.state["town"]["built"]["briar"] = true
		game.state["gold"] = 5000
		game.state["done"]["sawmill_camp"] = true
		game.state["done"]["sawmill"] = true
		game.state["stock"] = {"timber": 0, "stone": 3, "bronze": 1})
	eq(adv.materials_hint(), "", "no hint to win the sawmill that Saltmere owns")
	adv._offer_hint("")
	check(not game.hint_shown("materials"), "the hint waits for a moment when it helps")
	game.state["town"]["built"]["stables"] = true
	game.state["stock"] = {"timber": 0, "stone": 0, "bronze": 1}
	eq(adv.materials_hint(), "Bell Tower: 3 more stone needed. Win the quarry south of the fog.", "a lack whose site is still to win")

## A site's name says whose it is. A find's name says what it gives. The
## minimap marks a claimed site apart from one still to claim.
func test_sites_and_finds_are_named_and_marked() -> void:
	await _make("guardian", World.START, func():
		game.state["done"]["sawmill_camp"] = true
		game.state["done"]["sawmill"] = true
		for id in ["sawmill", "quarry"]:
			game._reveal_around(World.object_by_id(id)["pos"]))
	var m: Control = adv.map
	eq(m.describe(World.object_by_id("sawmill")), "Saltmere's sawmill", "a claimed site")
	eq(m.describe(World.object_by_id("quarry")), "The quarry", "a site still to claim")
	eq(m.describe(World.object_by_id("timber_road")), "1 timber", "a timber find")
	eq(m.describe(World.object_by_id("page_glade")), "A lamplighter's log page, 20 xp", "a log page")
	adv.minimap.queue_redraw()
	await _frames(2)
	eq(adv.minimap.site_marks.get("sawmill", ""), "claimed", "the minimap marks the sawmill as Saltmere's")
	eq(adv.minimap.site_marks.get("quarry", ""), "open", "the minimap marks the quarry as still to claim")
	check(not adv.minimap.site_marks.has("foundry"), "the minimap hides a site in the fog")

## On a phone with a cutout the map keeps to the safe area. The spellbook
## from the hero sheet covers the whole window on its backdrop, also the
## strip beside the cutout, while its pages stay inside the safe area.
func test_the_hero_sheet_spellbook_backdrop_covers_the_strip_beside_a_cutout() -> void:
	await _make("spellcaster", World.START, func(): pass, 1232)
	var window: Rect2 = holder.get_viewport().get_visible_rect()
	holder.position = Vector2(window.size.x - 1232.0, 0)
	await _frames(1)
	var sheet: Control = adv.open_sheet(-1)
	for button in sheet.find_children("*", "Button", true, false):
		if button.text == "Spellbook":
			button.pressed.emit()
	await _frames(2)
	var cover: Control = holder.get_child(-1)
	eq(BookChecks.problems(cover, holder.get_global_rect()), [], "the book in the safe area, the backdrop over the window")
	var back: Control = cover.get_node("Backdrop")
	check(back.get_global_rect().position.x <= 0.0, "the backdrop covers the strip beside the cutout: %s" % back.get_global_rect())
	cover.queue_free()
	sheet.queue_free()
	holder.position = Vector2.ZERO
	await _frames(1)

## From the hero sheet the spellbook covers the whole screen on an opaque
## backdrop, so no map shows. Its pages use the width at 1600, 1560 and
## 1280. It takes Back before the sheet, and Close returns to the sheet.
func test_the_spellbook_from_the_hero_sheet_covers_the_map() -> void:
	for width in [1600, 1560, 1280]:
		await _make("spellcaster", World.START, func(): pass, width)
		var sheet: Control = adv.open_sheet(-1)
		for button in sheet.find_children("*", "Button", true, false):
			if button.text == "Spellbook":
				button.pressed.emit()
		await _frames(2)
		var cover: Control = holder.get_child(-1)
		check(cover != sheet and cover.has_meta("closable"), "width %d: Back closes the book first" % width)
		eq(BookChecks.problems(cover, holder.get_global_rect()), [], "width %d" % width)
		var close: Button = cover.find_child("Close", true, false)
		close.pressed.emit()
		await _frames(2)
		eq(holder.get_child(-1), sheet, "width %d: Close returns to the sheet" % width)
		sheet.queue_free()
		await _frames(1)

## The sidebar puts a gold mark before the spells while the hero knows a
## spell that the spellbook has not shown. Opening the book removes it.
func test_the_sidebar_marks_a_new_spell_until_the_book_opens() -> void:
	await _make("spellcaster", World.START, func(): Town.restore(game.state["town"], "study"), 1280)
	var mark: Control = adv._spell_mark
	check(mark.is_visible_in_tree(), "the mark shows")
	var line: Control = adv._spells
	check(line.get_parent().get_global_rect().encloses(mark.get_global_rect()), "the mark sits in the spell row")
	check(mark.get_global_rect().end.x <= line.get_global_rect().position.x, "the mark comes before the spells")
	var sheet: Control = adv.open_sheet(-1)
	for button in sheet.find_children("*", "Button", true, false):
		if button.text == "Spellbook":
			button.pressed.emit()
	await _frames(2)
	check(not mark.visible, "the open book removes the mark")
	eq(Progression.unseen_spells(game.state), [], "every spell is seen")
	for c in holder.get_children():
		if c != adv:
			c.queue_free()
	await _frames(1)
	await _make("spellcaster", World.START, func(): pass, 1280)
	check(not adv._spell_mark.visible, "a new game has no mark")

## On a morning that starts no week, the report says how many days remain
## until the next recruits, in one line that fits every screen. A new week
## names the week instead.
func test_the_morning_report_counts_the_days_to_the_recruits() -> void:
	eq(DayChange.recruits_line(2), "Recruits in 6 days", "day 2")
	eq(DayChange.recruits_line(7), "Recruits tomorrow", "day 7")
	eq(DayChange.recruits_line(10), "Recruits in 5 days", "day 10")
	for width in [1600, 1560, 1280]:
		await _make("guardian", World.START, func():
			game.state["hero"]["mp"] = 0
			game.state["day"] = 2, width)
		adv.day_change_scale = 10.0
		adv._end_day()
		var dc: Control = adv._day_change
		dc.set_process(false)
		await _frames(3)
		check(not dc._week.visible, "width %d: no new week" % width)
		check(dc._recruits.visible and dc._recruits.text == "Recruits in 5 days", "width %d: %s" % [width, dc._recruits.text])
		check(adv.get_global_rect().encloses(dc._recruits.get_global_rect()), "width %d: the line fits" % width)
		check(dc._recruits.get_global_rect().position.y >= dc._title.get_global_rect().end.y, "width %d: the line is under the day" % width)
		dc.finish()
	await _make("guardian", World.START, func():
		game.state["hero"]["mp"] = 0
		game.state["day"] = 7)
	adv.day_change_scale = 10.0
	adv._end_day()
	var week: Control = adv._day_change
	week.set_process(false)
	await _frames(2)
	check(week._week.visible and not week._recruits.visible, "day 8 names the week only")
	week.finish()
