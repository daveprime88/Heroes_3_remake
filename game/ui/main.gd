extends Control
## Screen flow: title, hero choice, adventure, town, battle, story and ending.
## Screens are built in code and swapped under one root. Overlays sit on top.

const Margins := preload("res://ui/screen_margins.gd")
const UIArt := preload("res://assets/art/art.gd")
const Adventure := preload("res://ui/adventure.gd")
const BattleScreen := preload("res://ui/battle_screen.gd")
const TownScreen := preload("res://ui/town_screen.gd")
const Dialogue := preload("res://ui/dialogue.gd")

var screen: Control
var adventure: Control

func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().set_auto_accept_quit(false)
	if OS.get_name() == "Android":
		_fit_phone()
		get_viewport().size_changed.connect(_fit_phone)
		# A half turn swaps the camera side without changing the viewport size.
		var timer := Timer.new()
		timer.wait_time = 0.4
		timer.timeout.connect(_fit_phone)
		add_child(timer)
		timer.start()
	show_title()
	# The desktop packager checks the exported app in a private home. Exiting
	# through the close handler gives the audio driver time to release streams.
	if DisplayServer.get_name() == "headless" and "--check-startup" in OS.get_cmdline_user_args():
		_check_startup()
		return
	# The scripted playtest exists only in debug runs. Exports leave out tests/.
	for arg in OS.get_cmdline_user_args() if OS.is_debug_build() else []:
		if arg.begins_with("--playtest=") and ResourceLoader.exists("res://tests/playtest.gd"):
			var pt: Node = load("res://tests/playtest.gd").new()
			get_tree().root.add_child.call_deferred(pt)
			pt.start.call_deferred(self, arg.substr(11))

func _fit_phone() -> void:
	var canvas := get_viewport().get_visible_rect().size
	var area := Margins.usable(canvas, DisplayServer.window_get_size(), DisplayServer.get_display_safe_area(), DisplayServer.get_display_cutouts())
	if area.size.x <= 0 or area.size.y <= 0:
		return
	var factor := minf(1.0, minf(area.size.x / 1280.0, area.size.y / 720.0))
	var logical := area.size / factor
	if position.is_equal_approx(area.position) and size.is_equal_approx(logical) and is_equal_approx(scale.x, factor):
		return
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = area.position
	size = logical
	scale = Vector2.ONE * factor

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and OS.get_name() != "Android":
		get_viewport().set_input_as_handled()
		_on_back()

func _check_startup() -> void:
	await get_tree().create_timer(0.5).timeout
	if screen == null or not screen.has_meta("title") or screen.size.x <= 0:
		push_error("The title screen did not open.")
		Sound.release_and_quit(1)
		return
	print("The Three Lanterns title screen is ready.")
	_notification(NOTIFICATION_WM_CLOSE_REQUEST)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Game.save()
		Sound.release_and_quit()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		Game.save()

## Android Back. It never makes or skips a decision: story pages, level-up
## choices and battle orders ignore it. It closes plain panels, leaves town,
## opens the menu on the map, and closes the app from the title.
func _on_back() -> void:
	var top := get_child(get_child_count() - 1) as Control
	if top == null:
		return
	if top == screen and top.has_meta("ending"):
		show_title()
		return
	if top.has_meta("closable"):
		top.queue_free()
		return
	if top.has_method("handle_back") and top.handle_back():
		return
	if top.has_meta("town"):
		top.closed.emit()
		return
	if top is Dialogue or top.has_meta("levelup"):
		return
	if screen == adventure and adventure != null:
		show_menu()
	elif screen != null and screen.has_meta("title"):
		Game.save()
		Sound.release_and_quit()
	elif screen != null and screen.has_method("_toggle_log"):
		screen._info.text = "The battle saves after every order. Use Quick combat to finish it faster."

func _set_screen(c: Control) -> void:
	for ch in get_children():
		if ch is Control:
			ch.queue_free()
	screen = c
	add_child(c)
	if c != adventure:
		adventure = null

# --- Title ---------------------------------------------------------------

func show_title() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = UIArt.HARBOUR
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	root.add_child(bg)
	# The menu sits on the dark water at the left 42% of the painting.
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.1, 0.35)
	shade.anchor_right = 0.42
	shade.anchor_bottom = 1.0
	root.add_child(shade)
	var col := UI.vbox(14)
	col.anchor_left = 0.04
	col.anchor_right = 0.4
	col.anchor_top = 0.12
	col.anchor_bottom = 0.95
	root.add_child(col)
	var title := UI.label("The Three Lanterns", 54, UI.GOLD)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	col.add_child(title)
	var sub := UI.label("Saltmere's harbour lights have gone dark. Someone leaves a blue candle on an empty doorstep every morning.", 21)
	sub.add_theme_constant_override("outline_size", 6)
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 16)
	col.add_child(gap)
	if Game.has_save():
		col.add_child(UI.button("Continue", _continue, 320))
	col.add_child(UI.button("New adventure", _confirm_new, 320))
	col.add_child(UI.button("Settings", show_settings, 320))
	root.set_meta("title", true)
	_set_screen(root)
	Sound.music("title")

func _continue() -> void:
	if not Game.load_game():
		_choose_hero()
		return
	if not Game.state.get("battle", {}).is_empty():
		var b := Game.resume_battle()
		show_battle(b, Game.state["battle"]["setup"]["object_id"])
		return
	# A story that was open when the app stopped is shown again from its start,
	# with what follows it: a battle after a lantern scene, or the ending screen.
	var pending: String = Game.state.get("pending_story", "")
	if Game.state["ending"] != "":
		if pending == "ending":
			show_adventure()
			_ending_sequence()
		else:
			show_ending()
		return
	show_adventure()
	# All three lanterns are lit, but no ending was chosen: ask again.
	if pending == "" and int(Game.state["lanterns"]) >= 3:
		pending = "lantern3_after"
	if pending != "":
		story(pending, _follow_up(pending))

## What runs after a story that leads somewhere: the lantern battle after its
## scene. Other stories return to the map.
func _follow_up(key: String) -> Callable:
	for o in World.OBJECTS:
		if o["type"] == "lantern" and key == "lantern%d_before" % int(o["lantern"]):
			var id: String = o["id"]
			return func(_e): start_battle(id)
	return Callable()

## A new adventure replaces the save, so the player confirms when one exists.
func _confirm_new() -> void:
	if not Game.has_save() or not Game.load_game() or Game.state.get("ending", "") != "":
		_choose_hero()
		return
	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(560, 0)
	col.add_child(UI.label("Start a new adventure?", 28, UI.GOLD))
	col.add_child(UI.label("This replaces your saved game: %s, level %d, day %d, %d of 3 lanterns lit." % [
		Game.state["hero"]["name"], Game.level(), int(Game.state["day"]), int(Game.state["lanterns"])], 19, UI.INK, true))
	var ov := UI.overlay(UI.panel(col))
	ov.set_meta("closable", true)
	var row := UI.hbox(12)
	row.add_child(UI.button("Keep my game", func(): ov.queue_free(), 200))
	row.add_child(UI.button("Start again", func():
		ov.queue_free()
		_choose_hero(), 200))
	col.add_child(row)
	add_child(ov)

func _choose_hero() -> void:
	var col := UI.vbox(16)
	col.add_child(UI.label("Choose your hero", 34, UI.GOLD))
	var row := UI.hbox(20)
	for key in ["guardian", "spellcaster"]:
		var cls: Dictionary = Progression.CLASSES[key]
		var card := UI.vbox(10)
		card.custom_minimum_size = Vector2(440, 0)
		var head := UI.hbox(14)
		head.add_child(UI.portrait(key, 130))
		var names := UI.vbox(4)
		names.add_child(UI.label(cls["name"], 30, UI.GOLD))
		names.add_child(UI.label(cls["title"], 20, UI.DIM))
		var sp := []
		for s in cls["spells"]:
			sp.append(Creatures.SPELLS[s]["name"])
		names.add_child(UI.label("Spells: " + ", ".join(sp), 17, UI.BLUE))
		head.add_child(names)
		card.add_child(head)
		card.add_child(UI.label(cls["blurb"], 19))
		card.add_child(UI.label("Army: " + UI.army_text(cls["army"]), 17, UI.DIM))
		var k: String = key
		card.add_child(UI.button("Begin as %s" % cls["name"], func(): _start(k)))
		row.add_child(UI.panel(card))
	col.add_child(row)
	col.add_child(UI.button("Back", show_title, 160))
	var choose := UI.overlay(col, 0.75)
	choose.set_meta("closable", true)
	add_child(choose)

func _start(cls: String) -> void:
	Game.new_game(cls)
	show_adventure()
	story("intro")

# --- Adventure -----------------------------------------------------------

func show_adventure() -> void:
	adventure = Adventure.new()
	var a := adventure
	_set_screen(a)
	adventure = a
	a.reached.connect(_on_reached)
	a.open_town.connect(func():
		var station: String = a.nearby_station()
		show_town(station == "town", station == "waypoint"))
	a.open_journal.connect(show_journal)
	a.open_menu.connect(show_menu)
	# Deferred, so a story opened right after this call comes first and the
	# level-up waits until the story ends.
	_check_level.call_deferred()

func _on_reached(r: String, obj: Dictionary) -> void:
	if r == "":
		return
	if r == "@town":
		show_town(true)
	elif r == "@reinforce":
		show_town(false, true)
	elif r.begins_with("@toast:"):
		Sound.sfx("pickup")
		adventure.toast(r.substr(7))
	elif r.begins_with("@battle:"):
		var id := r.substr(8)
		var o := World.object_by_id(id)
		if o["type"] == "lantern":
			var key := "lantern%d_before" % int(o["lantern"])
			story(key, _follow_up(key))
		else:
			_confirm_guard(o)
	elif r.begins_with("@candle:"):
		_candle(r.substr(8))
	elif r.begins_with("@scholar:"):
		_scholar(obj)
	else:
		if r in ["mine", "shrine", "well"]:
			Sound.sfx("pickup")
		story(r)

## Shows what a guard is before the fight, with a hint, and lets the player back off.
func _confirm_guard(o: Dictionary) -> void:
	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(560, 0)
	col.add_child(UI.label(String(o.get("label", "Enemies")), 28, UI.GOLD))
	var row := UI.hbox(8)
	for a in o["army"]:
		row.add_child(UI.troop_icon(a["type"], 72))
	col.add_child(row)
	col.add_child(UI.label("Guarding the way: %s %ss." % [UI.strength_word(o["army"]).to_lower(), Creatures.t(o["army"][0]["type"])["name"].to_lower()], 20))
	col.add_child(UI.label("The game saves before every battle. If you lose, nothing is lost.", 17, UI.DIM))
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	var btns := UI.hbox(12)
	btns.add_child(UI.button("Fight", func():
		h["ov"].queue_free()
		start_battle(o["id"]), 160))
	btns.add_child(UI.button("Not yet", func(): h["ov"].queue_free(), 160))
	col.add_child(btns)
	h["ov"] = UI.overlay(UI.panel(col))
	h["ov"].set_meta("closable", true)
	add_child(h["ov"])

func _candle(id: String) -> void:
	var o := World.object_by_id(id)
	if Game.flag("memory_" + id):
		story(o["memory"])
		return
	var page := {"who": "narrator", "text": "A blue candle burns on the empty steps. Its flame flickers, as if it remembers something.",
		"choices": [{"text": "Cast Glimmer on the flame (free outside battle)", "effect": "glimmer"}, {"text": "Leave it", "effect": ""}]}
	_pages([page], func(e):
		if e == "glimmer":
			Sound.sfx("spell")
			var key := Game.glimmer_candle(id)
			story(key))

func _scholar(o: Dictionary) -> void:
	var choices := []
	for sk in o["skills"]:
		choices.append({"text": "%s: %s" % [Progression.UPGRADES[sk]["name"], Progression.UPGRADES[sk]["text"]], "effect": "skill:" + sk})
	choices.append({"text": "Not now", "effect": ""})
	_pages([{"who": "narrator", "text": "A travelling scholar offers to teach one skill, free of charge.", "choices": choices}], func(e):
		if e.begins_with("skill:"):
			Game.learn_skill(o["id"], e.substr(6))
			Sound.sfx("level")
			adventure.toast("Learned " + Progression.UPGRADES[e.substr(6)]["name"]))

## Shows a story by key, then applies the effect of any choice. The story stays
## pending in the save until it ends. Its effect and the cleared pending story
## are written in one save, so a reward is never lost or paid twice.
func story(key: String, after: Callable = Callable()) -> void:
	var pages := World.pages(key, Game.state)
	if pages.is_empty():
		if after.is_valid():
			after.call("")
		return
	Game.state["pending_story"] = key
	Game.save()
	_pages(pages, func(effect):
		Game.state["pending_story"] = "ending" if effect.begins_with("ending_") else ""
		if effect == "":
			Game.save()
		else:
			Game.apply_effect(effect)
			if effect.begins_with("ending_"):
				_ending_sequence()
				return
			if effect.begins_with("recruit_"):
				Sound.sfx("pickup")
			if effect.begins_with("home:"):
				_home_result(effect.substr(5))
		if after.is_valid():
			after.call(effect)
		_check_level.call_deferred())

func _home_result(candle_id: String) -> void:
	if adventure == null or not is_instance_valid(adventure):
		return
	var house: String = World.FAMILIES[candle_id]["house"]
	if Game.state.get("homes", {}).get(candle_id, false):
		Sound.sfx("pickup")
		adventure.toast("Hester will light a fire at the %s house." % house)
	else:
		adventure.toast("You need %d gold for Hester to ready the %s house." % [World.HOME_COST, house])

func _pages(pages: Array, cb: Callable) -> void:
	var d := Dialogue.new()
	d.setup(pages)
	d.finished.connect(cb)
	add_child(d)

func _check_level() -> void:
	if Game.state.is_empty() or Progression.pending_levels(Game.state) <= 0:
		return
	# A dialogue that just finished is still a child until the end of the frame.
	for c in get_children():
		if c.is_queued_for_deletion():
			continue
		if c.has_meta("levelup") or c is Dialogue:
			return
	show_levelup()

func show_levelup() -> void:
	var lvl: int = Game.state["hero"]["picks"].size() + 2
	var offers := Progression.offers(Game.state, lvl)
	var col := UI.vbox(14)
	col.add_child(UI.label("%s reaches level %d" % [Game.state["hero"]["name"], lvl], 32, UI.GOLD))
	col.add_child(UI.label("Choose one. You can swap it later in town, for free.", 18, UI.DIM))
	var row := UI.hbox(16)
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	for k in offers:
		var key: String = k
		var up: Dictionary = Progression.UPGRADES[key]
		var card := UI.vbox(10)
		card.custom_minimum_size = Vector2(380, 200)
		card.add_child(UI.label(up["name"], 26, UI.GOLD))
		var t := UI.label(up["text"], 19)
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(t)
		card.add_child(UI.button("Choose", func():
			Progression.choose(Game.state, key)
			Sound.sfx("level")
			Game.save()
			Game.changed.emit()
			h["ov"].queue_free()
			_check_level.call_deferred()))
		row.add_child(UI.panel(card))
	col.add_child(row)
	h["ov"] = UI.overlay(col, 0.7)
	h["ov"].set_meta("levelup", true)
	add_child(h["ov"])
	Sound.sfx("level")

# --- Town ----------------------------------------------------------------

func show_town(at_town: bool, at_post: bool = false) -> void:
	if at_town:
		# Resting in town restores mana.
		Game.state["hero"]["mana"] = Game.stats()["max_mana"]
		Game.save()
	var t := TownScreen.new()
	t.set_meta("town", true)
	t.at_town = at_town
	t.at_post = at_post
	t.closed.connect(func():
		t.queue_free()
		Sound.music("map")
		Game.changed.emit())
	add_child(t)

# --- Battle --------------------------------------------------------------

func start_battle(id: String) -> void:
	var b := Game.begin_battle(id)
	show_battle(b, id)

func show_battle(b: Battle, id: String) -> void:
	var bs := BattleScreen.new()
	bs.setup(b, id)
	_set_screen(bs)
	bs.done.connect(_after_battle)

func _after_battle(res: Dictionary) -> void:
	if res.has("retry"):
		start_battle(res["retry"])
		return
	show_adventure()
	if res.get("outcome", "") == "win":
		Sound.music("map")
		var key: String = res.get("story", "")
		if key != "":
			if key == "lantern1_after" or key == "lantern2_after":
				Sound.sfx("lantern")
			story(key)
	elif res.has("story"):
		adventure.toast("Back where you stood before the battle.")

# --- Journal, menu, settings ---------------------------------------------

func show_journal() -> void:
	var col := UI.vbox(10)
	col.custom_minimum_size = Vector2(760, 0)
	col.add_child(UI.label("Journal", 30, UI.GOLD))
	col.add_child(UI.label("Now: " + Game.objective()["text"], 20, UI.GOLD))
	for line in Game.state["journal"]:
		col.add_child(UI.label("· " + line, 19))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(780, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(col)
	var outer := UI.vbox(10)
	outer.add_child(scroll)
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	outer.add_child(UI.button("Close", func(): h["ov"].queue_free(), 160))
	h["ov"] = UI.overlay(UI.panel(outer))
	h["ov"].set_meta("closable", true)
	add_child(h["ov"])

func show_menu() -> void:
	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(420, 0)
	col.add_child(UI.label("Menu", 30, UI.GOLD))
	col.add_child(UI.label("The game saves after every decision.", 17, UI.DIM))
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	col.add_child(UI.button("Settings", func():
		h["ov"].queue_free()
		show_settings()))
	col.add_child(UI.button("How to play", func():
		h["ov"].queue_free()
		show_help()))
	col.add_child(UI.button("Return to the title", func():
		Game.save()
		show_title()))
	col.add_child(UI.button("Close", func(): h["ov"].queue_free()))
	h["ov"] = UI.overlay(UI.panel(col))
	h["ov"].set_meta("closable", true)
	add_child(h["ov"])

func show_help() -> void:
	var col := UI.vbox(10)
	col.custom_minimum_size = Vector2(760, 0)
	col.add_child(UI.label("How to play", 30, UI.GOLD))
	for line in [
		"Map: tap a place to see the path and when you arrive. Tap the same place again to walk. Drag to look around.",
		"Green dots are reachable today. Red dots need another day. End day to rest, collect income and let Hester build.",
		"Guards attack when you step next to them. Before a fight you can still back away.",
		"Battle: tap an enemy or a hex to see what would happen. Tap the same place again to do it. Tap during the enemy's moves to skip to your next decision.",
		"Each melee attack draws one strike back per round. Quay Guards and Bell Wardens strike back every time. Shooters cannot shoot with an enemy next to them.",
		"Your hero casts one spell per round. Glimmer is free outside battle: use it on blue candles.",
		"Town: Hester builds and recruits each day, never below the reserve. Change her plan any time. Troops join the army at Saltmere or at a signal post.",
		"Saving is automatic. If the app closes during a battle, Continue returns to the same battle. If you lose a battle, the army returns to how it was before the fight.",
		"Android Back closes panels and opens this menu. It never chooses or skips anything for you.",
	]:
		col.add_child(UI.label("· " + line, 18, UI.INK, true))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(780, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(col)
	var outer := UI.vbox(10)
	outer.add_child(scroll)
	var h := {}
	outer.add_child(UI.button("Close", func(): h["ov"].queue_free(), 160))
	h["ov"] = UI.overlay(UI.panel(outer))
	h["ov"].set_meta("closable", true)
	add_child(h["ov"])

func show_settings() -> void:
	var col := UI.vbox(14)
	col.custom_minimum_size = Vector2(520, 0)
	col.add_child(UI.label("Settings", 30, UI.GOLD))
	for pair in [["Music", Sound.music_volume, Sound.set_music_volume], ["Effects", Sound.sfx_volume, Sound.set_sfx_volume]]:
		var row := UI.hbox(12)
		var l := UI.label(pair[0], 20)
		l.custom_minimum_size = Vector2(120, 0)
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = 0
		s.max_value = 1
		s.step = 0.05
		s.value = pair[1]
		s.custom_minimum_size = Vector2(320, UI.TOUCH)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.value_changed.connect(pair[2])
		row.add_child(s)
		col.add_child(row)
	var rm := CheckButton.new()
	rm.text = "Reduced motion"
	rm.button_pressed = Sound.reduced_motion
	rm.custom_minimum_size = Vector2(0, UI.TOUCH)
	rm.toggled.connect(func(v):
		Sound.reduced_motion = v
		Sound.save_settings())
	col.add_child(rm)
	var fb := CheckButton.new()
	fb.text = "Fast battle animations"
	fb.button_pressed = Sound.fast_battles
	fb.custom_minimum_size = Vector2(0, UI.TOUCH)
	fb.toggled.connect(func(v):
		Sound.fast_battles = v
		Sound.save_settings())
	col.add_child(fb)
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	col.add_child(UI.button("Close", func(): h["ov"].queue_free()))
	h["ov"] = UI.overlay(UI.panel(col))
	h["ov"].set_meta("closable", true)
	add_child(h["ov"])

# --- Ending --------------------------------------------------------------

## The homecoming. It stays pending until it ends, so Continue replays it.
func _ending_sequence() -> void:
	Sound.sfx("lantern")
	story("ending", func(_e): show_ending())

func show_ending() -> void:
	var root := Control.new()
	root.set_meta("ending", true)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = UIArt.HARBOUR
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	root.add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.1, 0.45)
	shade.anchor_right = 0.46
	shade.anchor_bottom = 1.0
	root.add_child(shade)
	var col := UI.vbox(12)
	col.anchor_left = 0.04
	col.anchor_right = 0.42
	col.anchor_top = 0.1
	col.anchor_bottom = 0.95
	root.add_child(col)
	col.add_child(UI.label("The lanterns burn again", 42, UI.GOLD))
	var how := "A permanent beacon guides every boat home." if Game.state["ending"] == "beacon" else "A flotilla of moth lights leads every boat home."
	col.add_child(UI.label(how, 22))
	var comp: String = Game.state["companion"]
	if comp != "":
		col.add_child(UI.label("%s travelled with %s." % [String(World.PEOPLE[comp]["name"]).get_slice(",", 0), Game.state["hero"]["name"]], 19, UI.DIM))
	col.add_child(UI.label("Days: %d   ·   Battles won: %d   ·   Level %d" % [int(Game.state["day"]), int(Game.state["battles_won"]), Game.level()], 19, UI.DIM))
	col.add_child(UI.label("Memories found: %d of 4   ·   Homes readied: %d of 4" % [_memories(), Game.state.get("homes", {}).size()], 19, UI.DIM))
	col.add_child(UI.button("Back to the title", show_title, 300))
	_set_screen(root)
	Sound.music("title")

func _memories() -> int:
	var n := 0
	for id in ["candle_steps", "candle_pell", "candle_morrow", "candle_quill"]:
		if Game.flag("memory_" + id):
			n += 1
	return n
