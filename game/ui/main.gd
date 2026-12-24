extends Control
## Screen flow: title, hero choice, adventure, town, battle, story and ending.
## Screens are built in code and swapped under one root. Overlays sit on top.

const Harbour := preload("res://ui/harbour_page.gd")
const Margins := preload("res://ui/screen_margins.gd")
const Settings := preload("res://ui/settings.gd")
const Adventure := preload("res://ui/adventure.gd")
const BattleScreen := preload("res://ui/battle_screen.gd")
const TownScreen := preload("res://ui/town_screen.gd")
const HeroSheet := preload("res://ui/hero_sheet.gd")
const Dialogue := preload("res://ui/dialogue.gd")
const UpgradeCard := preload("res://ui/upgrade_card.gd")
const HeroCards := preload("res://ui/town_hero_cards.gd")
const LanternMoment := preload("res://ui/lantern_moment.gd")
const CompanionChoice := preload("res://ui/companion_choice.gd")
const EndingRecap := preload("res://ui/ending_recap.gd")
const RewardIcon := preload("res://ui/reward_icon.gd")
const GoldCandle := preload("res://ui/gold_candle.gd")
const Calm := preload("res://ui/calm.gd")

var screen: Control
var adventure: Control
var _last_back_ms := -500

func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().set_auto_accept_quit(false)
	# Every touch from now on keeps ambient motion running. See ui/calm.gd.
	Calm.touched()
	Game.save_problem.connect(_show_save_problem, CONNECT_DEFERRED)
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
		# Some Android hosts deliver the press and release as two requests.
		# Only the first may dismiss a panel or open the map menu.
		var now := Time.get_ticks_msec()
		if now - _last_back_ms >= 160:
			_last_back_ms = now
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
	# Begin was pressed, and the map is being built.
	if top.has_meta("starting"):
		return
	if top.has_method("handle_back") and top.handle_back():
		return
	if top.has_meta("town"):
		top.closed.emit()
		return
	if top is Dialogue or top.has_meta("levelup") or top.has_meta("companions"):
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
	var root := Harbour.new()
	root.set_meta("title", true)
	var col := root.build(false)
	var logo := UI.vbox(-8)
	logo.add_child(Harbour.crest())
	var upper := UI.heading("THE THREE", 35, true)
	upper.add_theme_font_override("font", UI.typeface(UI.DISPLAY, 550, 5))
	logo.add_child(upper)
	var lower := UI.heading("LANTERNS", 74, true)
	lower.add_theme_color_override("font_color", Color("ffe3a0"))
	logo.add_child(lower)
	col.add_child(logo)
	var sub := UI.prose("Saltmere’s harbour lights have gone dark, and blue candles burn on empty doorsteps.", 24)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_shadow_color", Color.BLACK)
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	col.add_child(gap)
	var saved := Game.has_save()
	if saved:
		col.add_child(UI.large_button("Continue", _continue, true))
	col.add_child(UI.large_button("New adventure", _confirm_new, not saved))
	col.add_child(UI.large_button("Settings", show_settings))
	_set_screen(root)
	Sound.music("title")

func _show_save_problem(message: String) -> void:
	var body := UI.vbox(16)
	body.custom_minimum_size.x = 600
	body.add_child(UI.heading("Your saved adventure", 27))
	body.add_child(UI.label(message, 21, UI.INK, true))
	var notice := UI.overlay(UI.panel(body))
	notice.set_meta("closable", true)
	body.add_child(UI.button("Close", notice.queue_free))
	add_child(notice)

func _continue() -> void:
	if not Game.load_game():
		show_title()
		return
	_scenes_read = {}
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
	# A victory scene that was pending plays its lantern moment again first,
	# so a stop on the result or during the moment still shows the lighting.
	if pending.begins_with("lantern") and pending.ends_with("_after"):
		var key := pending
		if key == "lantern1_after" or key == "lantern2_after":
			Sound.sfx("lantern")
		_lantern_moment(key, func(): story(key, _follow_up(key)))
		return
	# All three lanterns are lit, but no ending was chosen: ask again.
	if pending == "" and int(Game.state["lanterns"]) >= 3:
		pending = "lantern3_after"
	# A traveller's key is pending while the companion cards are open, and
	# while the chosen companion speaks. A save from before the cards had the
	# traveller's whole scene open. Both ask again until a companion is chosen.
	if pending in World.COMPANIONS:
		if Game.state["companion"] == "":
			_meet_travellers()
			return
		if Game.state["companion"] != pending:
			pending = ""
	if pending != "":
		story(pending, _follow_up(pending))

## What runs after a story that leads somewhere: a lantern's scene asks Fight
## or Not yet, as it does when the hero reaches the lantern. Other stories
## return to the map.
func _follow_up(key: String) -> Callable:
	for o in World.OBJECTS:
		if o["type"] == "lantern" and key == "lantern%d_before" % int(o["lantern"]):
			var lamp: Dictionary = o
			return func(_e):
				_scenes_read[key] = true
				_confirm_guard(lamp, true)
	return Callable()

## The lantern scenes read to the end since this game was started or
## continued. The save does not keep them, so after a restart each scene
## plays once more.
var _scenes_read := {}

## A new adventure replaces the save, so the player confirms when one exists,
## a finished adventure included. The summary reads the save without loading
## it, so a damaged latest save shows no recovery notice here.
func _confirm_new() -> void:
	var saved = Game.peek_state() if Game.has_save() else null
	if saved == null:
		if Game.has_save():
			# Reports the damage, as Continue would.
			Game.load_game()
		_choose_hero()
		return
	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(560, 0)
	col.add_child(UI.label("Start a new adventure?", 28, UI.GOLD))
	var level := Progression.level_for_xp(int(saved["hero"]["xp"]))
	var summary: String
	if saved["ending"] != "":
		summary = "This replaces your finished adventure: %s, level %d, the %s ending." % [
			saved["hero"]["name"], level, saved["ending"]]
		var unchosen := Progression.pending_levels(saved)
		if unchosen > 0:
			summary += " The %s you have not chosen %s too." % [
				"upgrade" if unchosen == 1 else "%d upgrades" % unchosen, "goes" if unchosen == 1 else "go"]
	else:
		summary = "This replaces your saved game: %s, level %d, day %d, %d of 3 lanterns lit." % [
			saved["hero"]["name"], level, int(saved["day"]), int(saved["lanterns"])]
	col.add_child(UI.label(summary, 19, UI.INK, true))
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
	# Lambdas capture a local by value when they are made, so they read the
	# buttons and the overlay through this dictionary, which is filled in later.
	var h := {}
	var col := UI.vbox(16)
	col.add_child(UI.heading("Choose your hero", 36, true))
	var row := UI.hbox(20)
	for key in ["guardian", "spellcaster"]:
		var cls: Dictionary = Progression.CLASSES[key]
		var card := UI.vbox(10)
		card.custom_minimum_size = Vector2(440, 0)
		var head := UI.hbox(14)
		head.add_child(UI.portrait(key, 130))
		var names := UI.vbox(4)
		names.add_child(UI.heading(cls["name"], 30))
		names.add_child(UI.label(cls["title"], 20, UI.DIM))
		var sp := []
		for s in cls["spells"]:
			sp.append(Creatures.SPELLS[s]["name"])
		names.add_child(UI.label("Spells: " + ", ".join(sp), 17, UI.BLUE))
		head.add_child(names)
		card.add_child(head)
		card.add_child(UI.prose(cls["blurb"], 23))
		card.add_child(UI.label("Army: " + UI.army_text(cls["army"]), 17, UI.DIM))
		var k: String = key
		var begin := UI.large_button("Begin as %s" % cls["name"], func(): _begin(k, h), true)
		h[k] = begin
		card.add_child(begin)
		row.add_child(UI.panel(card))
	col.add_child(row)
	col.add_child(UI.button("Back", show_title, 160))
	var choose := UI.overlay(col, 0.45)
	h["choose"] = choose
	if screen is Harbour:
		var page := screen as Harbour
		page.column.hide()
		# A method, not a lambda: when Begin frees the title first, the engine
		# drops this connection instead of calling a lambda with a freed page.
		choose.tree_exiting.connect(page.column.show)
	choose.set_meta("closable", true)
	add_child(choose)

## What the Begin button reads while the map is built.
const SETTING_OUT := "Setting out…"

## Begin on the hero choice. Building the map can take seconds on a slow
## phone, so the button says that the adventure is starting, and the rest of
## the choice stops taking taps, before the work begins. A frame with that
## text is drawn first.
func _begin(cls: String, h: Dictionary) -> void:
	var choose: Control = h["choose"]
	if choose.has_meta("starting") or choose.is_queued_for_deletion():
		return
	choose.set_meta("starting", true)
	choose.remove_meta("closable")
	for b in choose.find_children("*", "Button", true, false):
		if b != h[cls]:
			b.disabled = true
	var begin: Button = h[cls]
	begin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	begin.text = SETTING_OUT
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(choose) and choose.is_inside_tree():
		_start(cls)

func _start(cls: String) -> void:
	Game.new_game(cls)
	_scenes_read = {}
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
	elif r.begins_with("@find:"):
		Sound.sfx("pickup")
		adventure.toast(HeroCards.find_text(Game.state, r.substr(6)))
	elif r.begins_with("@got:"):
		# A loose find: its picture and what it gave rise from the hero, as
		# gold does. A log page's experience can bring a level.
		Sound.sfx("pickup")
		var f := World.object_by_id(r.substr(5))
		var icon := ResourceArt.texture(ResourceArt.find_key(f))
		if int(f["gives"].get("xp", 0)) > 0:
			_xp_found(int(f["gives"]["xp"]), World.clue(f, Game.state), icon)
		else:
			adventure.toast(gain_text(f["gives"]), adventure.map.hero_px, icon)
			_check_level.call_deferred()
	elif r.begins_with("@claim:"):
		Sound.sfx("pickup")
		_claimed(r.substr(7))
		_show_find()
	elif r.begins_with("@site:"):
		var site := World.object_by_id(r.substr(6))
		adventure.toast("The %s sends %s each morning." % [String(Materials.TABLE[site["resource"]]["site_name"]).to_lower(),
			Materials.amount_text(site["resource"], int(site["daily"]))], adventure.map.hero_px, ResourceArt.texture(site["resource"]))
	elif r.begins_with("@battle:"):
		var id := r.substr(8)
		var o := World.object_by_id(id)
		if o["type"] == "lantern":
			# The scene comes first. Then the player can fight or step back, as
			# before a guard. A scene resumed by Continue asks the same. A
			# player who stepped back has read the scene, so a return in the
			# same session goes straight to Fight or Not yet.
			var key := "lantern%d_before" % int(o["lantern"])
			if _scenes_read.has(key):
				_confirm_guard(o)
			else:
				story(key, _follow_up(key))
		else:
			_confirm_guard(o)
	elif r.begins_with("@candle:"):
		_candle(r.substr(8))
	elif r.begins_with("@scholar:"):
		_scholar(obj)
	elif r in World.COMPANIONS:
		if Game.state["companion"] == "":
			_meet_travellers()
	else:
		if r in ["mine", "shrine", "well"]:
			Sound.sfx("pickup")
		story(r)

## The empty space under the Fight or Not yet panel that follows a lantern
## scene. It lifts the panel, so that its buttons sit above the story box that
## the player was tapping to continue.
const SCENE_LIFT := 230

## Shows what a guard or a lantern's foes are before the fight, with a hint,
## and lets the player back off. `after_scene` lifts the panel clear of the
## story box of the scene before it.
func _confirm_guard(o: Dictionary, after_scene := false) -> void:
	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(560, 0)
	col.add_child(UI.label(String(o.get("label", "Enemies")), 28, UI.GOLD))
	var row := UI.hbox(8)
	for a in o["army"]:
		row.add_child(UI.troop_icon(a["type"], 72))
	col.add_child(row)
	var site := Materials.guarded_site(o)
	var guarded := "lantern" if o["type"] == "lantern" else "way"
	if not site.is_empty():
		guarded = String(Materials.TABLE[site["resource"]]["site_name"]).to_lower()
	col.add_child(UI.label("Guarding the %s: %s %s." % [guarded,
		UI.strength_word(o["army"]).to_lower(), _kinds_text(o["army"])], 20, UI.INK, true))
	# A camp at a site shows what winning brings, before the player decides.
	if not site.is_empty():
		col.add_child(_site_reward(site))
	# A fight that is lost with its allies says so here, where the player
	# decides, also when a return skips the scene that said it first.
	if o.has("protect"):
		var keep := UI.hbox(10)
		keep.name = "Protect"
		keep.add_child(UI.troop_icon(o["protect"], 56))
		var line := UI.label("Keep the %s alive." % Creatures.t(o["protect"])["many"], 20, UI.GREEN, true)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		keep.add_child(line)
		col.add_child(keep)
	# The first panel says what Not yet does, where the player is looking.
	if not Game.hint_shown("guard"):
		Game.mark_hint("guard")
		col.add_child(UI.label(Adventure.HINTS["guard"], 20, UI.GOLD, true))
	col.add_child(UI.label("The game saves before every battle. If you lose, nothing is lost.", 17, UI.DIM))
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	var btns := UI.hbox(12)
	btns.add_child(UI.button("Fight", func():
		# Two taps in one stalled frame start one battle.
		if h["ov"].is_queued_for_deletion():
			return
		h["ov"].queue_free()
		start_battle(o["id"]), 160))
	btns.add_child(UI.button("Not yet", func(): h["ov"].queue_free(), 160))
	col.add_child(btns)
	# The panel can open under the finger that closed a scene. Its buttons take
	# a tap only after the same delay as a story choice.
	for b in btns.get_children():
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The timer is a child of the panel, so it never fires after the panel goes.
	var gate := Timer.new()
	gate.one_shot = true
	gate.wait_time = Dialogue.CHOICE_DELAY_MS / 1000.0
	gate.autostart = true
	gate.timeout.connect(func():
		for b in btns.get_children():
			b.mouse_filter = Control.MOUSE_FILTER_STOP)
	col.add_child(gate)
	var content: Control = UI.panel(col)
	if after_scene:
		content = _lifted(content)
	h["ov"] = UI.overlay(content)
	h["ov"].set_meta("closable", true)
	add_child(h["ov"])

## The material picture, the store that comes at once and the daily gift of
## `site`, for the panel before its camp's battle.
static func _site_reward(site: Dictionary) -> HBoxContainer:
	var key: String = site["resource"]
	var row := UI.hbox(14)
	row.name = "SiteReward"
	var pic := TextureRect.new()
	pic.name = "Picture_" + key
	pic.texture = ResourceArt.texture(key)
	pic.custom_minimum_size = Vector2(64, 64)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(pic)
	var words := UI.vbox(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UI.label("+%d %s at once" % [int(site["first"]), Materials.TABLE[key]["many"]], 22, UI.GOLD))
	words.add_child(UI.label("Then +%d every morning" % int(site["daily"]), 20, UI.GREEN))
	row.add_child(words)
	return row

## `content` with SCENE_LIFT of empty space under it, so that an overlay
## shows it higher, clear of the story box.
static func _lifted(content: Control) -> Control:
	var lift := UI.vbox(0)
	lift.add_child(content)
	var pad := Control.new()
	pad.custom_minimum_size.y = SCENE_LIFT
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lift.add_child(pad)
	return lift

## Every kind of creature in `army`, such as "reed drakes, coal sprites and
## dusk moths", so the size word covers the whole army and not the first kind.
static func _kinds_text(army: Array) -> String:
	var names: Array[String] = []
	for a in army:
		var n := Creatures.group_name(a["type"], int(a["count"])).to_lower()
		if not n in names:
			names.append(n)
	if names.size() == 1:
		return names[0]
	var last: String = names.pop_back()
	return ", ".join(names) + " and " + last

## Both travellers on one panel. Choose recruits that companion, saved with
## its line as the pending story, then the companion speaks once. Not yet
## closes the panel with nothing chosen. The panel itself keeps a traveller's
## key pending, so Continue opens it again.
func _meet_travellers() -> void:
	Game.state["pending_story"] = World.COMPANIONS[0]
	Game.save()
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	h["ov"] = CompanionChoice.build(Game.state, func(comp: String):
		if h["ov"].is_queued_for_deletion() or Game.state["companion"] != "":
			return
		h["ov"].queue_free()
		Game.state["pending_story"] = comp
		Game.apply_effect("recruit_" + comp)
		Sound.sfx("pickup")
		story(comp),
	func():
		if h["ov"].is_queued_for_deletion():
			return
		h["ov"].queue_free()
		Game.state["pending_story"] = ""
		Game.save()
		_check_level.call_deferred())
	add_child(h["ov"])

func _candle(id: String) -> void:
	var o := World.object_by_id(id)
	if Game.flag("memory_" + id):
		story(o["memory"])
		return
	# The goal line names the candle until the player answers its question.
	Game.state["done"].erase(id)
	Game.changed.emit()
	_pages(World.pages("candle", Game.state), func(e):
		Game.state["done"][id] = true
		Game.save()
		Game.changed.emit()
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
		# True when an experience line waits on the map before the level-up.
		var level_soon := false
		Game.state["pending_story"] = "ending" if effect.begins_with("ending_") else ""
		if effect == "":
			# The first Not now to a hearth says once that its candle offers again.
			var later := _offers_a_hearth(pages) and not Game.hint_shown("hearth_later")
			if later:
				Game.mark_hint("hearth_later")
			Game.save()
			if later and is_instance_valid(adventure):
				adventure.toast(HEARTH_LATER)
		else:
			var before := int(Game.state["gold"])
			var xp_before := int(Game.state["hero"]["xp"])
			Game.apply_effect(effect)
			var xp_gained := int(Game.state["hero"]["xp"]) - xp_before
			if effect == "chest_xp" and xp_gained > 0 and is_instance_valid(adventure):
				level_soon = _xp_found(xp_gained, "", ResourceArt.texture("log_page"))
			if effect.begins_with("hearths:") and is_instance_valid(adventure):
				var lit := (before - int(Game.state["gold"])) / World.HOME_COST
				if lit > 0:
					Sound.sfx("pickup")
					adventure.toast("Hester lit one hearth." if lit == 1 else "Hester lit %d hearths." % lit)
			if effect.begins_with("ending_"):
				_ending_sequence()
				return
			if effect.begins_with("recruit_"):
				Sound.sfx("pickup")
			if effect.begins_with("home:"):
				_home_result(effect.substr(5))
		if World.SCENE_FINDS.has(key) and is_instance_valid(adventure):
			# The find shows once no level-up covers the map.
			_find_toast = HeroCards.find_text(Game.state, World.SCENE_FINDS[key])
		if after.is_valid():
			after.call(effect)
		if not level_soon:
			_check_level.call_deferred())

## What the map says when the player answers Not now to a hearth at its
## candle, so she knows the offer is not gone.
const HEARTH_LATER := "Tap the candle again any time to light this hearth."

## True if the last of `pages` offers to light one family's hearth.
static func _offers_a_hearth(pages: Array) -> bool:
	if pages.is_empty():
		return false
	for ch in pages[-1].get("choices", []):
		if String(ch["effect"]).begins_with("home:"):
			return true
	return false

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
	d.finished.connect(func(effect):
		_hold_map_taps()
		_hold_taps_under(d.box_rect())
		cb.call(effect))
	d.page_shown.connect(func(i: int): _on_page_shown(pages[i]))
	add_child(d)

## How long the map ignores taps after a scene or a level-up closes. A
## player who taps quickly through the pages taps on a few times after the
## last one, and those taps must not plan or start a walk.
const AFTER_SCENE_MS := 1000

func _hold_map_taps() -> void:
	if adventure != null and is_instance_valid(adventure):
		adventure.map.taps_ignored_until = maxi(adventure.map.taps_ignored_until, Time.get_ticks_msec() + AFTER_SCENE_MS)

## How long the map ignores taps where the story box was after a scene. The
## playtest went on tapping there every 2.5 s after the last page, and its
## second extra tap walked the hero away. Elsewhere on the map a tap works
## after AFTER_SCENE_MS.
const AFTER_SCENE_BOX_MS := 3000

## Covers the part of the map under `box` with an empty control that takes
## taps for AFTER_SCENE_BOX_MS. It draws nothing, and the sidebar is not
## part of the map.
func _hold_taps_under(box: Rect2) -> void:
	if adventure == null or not is_instance_valid(adventure):
		return
	var map: Control = adventure.map
	var local: Rect2 = (map.get_global_transform().affine_inverse() * box).intersection(Rect2(Vector2.ZERO, map.size))
	if not local.has_area():
		return
	var cover := Control.new()
	cover.name = "HeldTaps"
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	cover.position = local.position
	cover.size = local.size
	map.add_child(cover)
	get_tree().create_timer(AFTER_SCENE_BOX_MS / 1000.0).timeout.connect(cover.queue_free)

## A page that says the candles turn gold turns them gold on the map and in
## the sidebar.
func _on_page_shown(page: Dictionary) -> void:
	if page.get("gold_candles", false) and adventure != null and is_instance_valid(adventure):
		adventure.map.turn_candles_gold()
		adventure.follow_candles()

func _check_level() -> void:
	if Game.state.is_empty():
		return
	# The last victory can award more than one level. Leave the homecoming
	# visible and let the player claim each upgrade from the ending.
	if Progression.pending_levels(Game.state) <= 0 or int(Game.state["lanterns"]) >= 3 or Game.state["ending"] != "":
		_show_find()
		return
	# A dialogue that just finished is still a child until the end of the frame.
	for c in get_children():
		if c.is_queued_for_deletion():
			continue
		if c.has_meta("levelup") or c is Dialogue or c.has_meta("lantern_moment") or c.has_meta("companions"):
			return
	show_levelup()

## Shows what the last scene found, such as the Tide Compass, as a toast.
## It waits until the level-ups are chosen, so the player can read it.
var _find_toast := ""
## The picture for the find toast, and whether it rises from the hero.
var _find_icon: Texture2D = null
var _find_at_hero := false
## How long the find toast stays, in seconds, or 0 for the usual time.
var _find_seconds := 0.0

func _show_find() -> void:
	if _find_toast != "" and adventure != null and is_instance_valid(adventure):
		var at: Vector2 = adventure.map.hero_px if _find_at_hero else Vector2(-1, -1)
		if _find_seconds > 0.0:
			adventure.toast(_find_toast, at, _find_icon, _find_seconds)
		else:
			adventure.toast(_find_toast, at, _find_icon)
	_find_toast = ""
	_find_icon = null
	_find_at_hero = false
	_find_seconds = 0.0

## How long the experience line of a find stays at the hero before the
## level-up that it reached opens, in milliseconds.
const LEVEL_PAUSE_MS := 1300
## How long a find's line stays when it carries a clue, in seconds.
const CLUE_SECONDS := 6.5

## Shows `gained` experience from a find rising at the hero, with `icon`:
## the gain and what is left, as `xp_line()` words it. `clue` is a second
## line. A find that reaches a level says so, and the level-up opens
## LEVEL_PAUSE_MS later, so the player sees the line first. Its clue then
## shows after the level-up. Returns true when the level-up waits.
func _xp_found(gained: int, clue: String, icon: Texture2D) -> bool:
	var xp := int(Game.state["hero"]["xp"])
	var line := xp_line(xp - gained, xp)
	var reached := Progression.level_for_xp(xp) > Progression.level_for_xp(xp - gained)
	if not reached:
		if clue != "":
			adventure.toast(line + "\n" + clue, adventure.map.hero_px, icon, CLUE_SECONDS)
		else:
			adventure.toast(line, adventure.map.hero_px, icon)
		return false
	adventure.toast(line, adventure.map.hero_px, icon)
	if clue != "":
		_find_toast = clue
		_find_icon = icon
		_find_at_hero = true
		_find_seconds = CLUE_SECONDS
	# A tap in the pause must not start a walk that the level-up then cuts.
	adventure.map.taps_ignored_until = maxi(adventure.map.taps_ignored_until, Time.get_ticks_msec() + LEVEL_PAUSE_MS + 200)
	get_tree().create_timer(LEVEL_PAUSE_MS / 1000.0).timeout.connect(_level_after_pause)
	return true

## Opens the level-up after the pause of an experience find. If the player
## opened the town, the menu or the hero sheet in the pause, the level-up
## waits until it closes. It also waits for the end of a change of day. If
## the player left the map, the next map checks the level when it opens.
func _level_after_pause() -> void:
	if adventure == null or not is_instance_valid(adventure) or screen != adventure:
		return
	for i in range(get_child_count() - 1, -1, -1):
		var c := get_child(i)
		if c == adventure:
			break
		if not c is Control or c.is_queued_for_deletion():
			continue
		# A scene, a level-up or a lantern moment checks the level when it ends.
		if c is Dialogue or c.has_meta("levelup") or c.has_meta("lantern_moment") or c.has_meta("companions"):
			return
		c.tree_exited.connect(func(): _level_after_pause.call_deferred(), CONNECT_ONE_SHOT)
		return
	if adventure.day_changing():
		get_tree().create_timer(0.25).timeout.connect(_level_after_pause)
		return
	_check_level()

## The experience line of a find that took the hero from `before` to
## `after` experience: "+20 XP · 40 to level 4", or "+20 XP · Level 4 ready"
## when it reached a level, or "+20 XP · Highest level".
static func xp_line(before: int, after: int) -> String:
	var gain := "+%d XP" % (after - before)
	var level := Progression.level_for_xp(after)
	if level > Progression.level_for_xp(before):
		return "%s · Level %d ready" % [gain, level]
	var left := Progression.xp_to_next(after)
	if left <= 0:
		return gain + " · Highest level"
	return "%s · %d to level %d" % [gain, left, level + 1]

## What a find gives, such as "+1 timber" or "+20 xp".
static func gain_text(gives: Dictionary) -> String:
	var parts: Array[String] = []
	for k in gives:
		if k == "xp":
			parts.append("+%d xp" % int(gives[k]))
		elif k == "gold":
			parts.append("+%d gold" % int(gives[k]))
		else:
			parts.append("+" + Materials.amount_text(k, int(gives[k])))
	return ", ".join(parts)

## Prepares the toast for a site that Saltmere now owns: its first store
## and its daily gift, with the material's picture, at the hero. It shows
## after any level-up the battle brought.
func _claimed(site_id: String) -> void:
	var o := World.object_by_id(site_id)
	var key: String = o["resource"]
	_find_toast = "+%s. %s works for Saltmere: +%d each morning." % [Materials.amount_text(key, int(o["first"])),
		Materials.TABLE[key]["site_name"], int(o["daily"])]
	_find_icon = ResourceArt.texture(key)
	_find_at_hero = true

## How dark the backdrop of the level-up page is, so that nothing behind it
## competes with its text. The screen blends in linear light, so a dim lets
## through more than its alpha suggests. On the recap the ending's lines sit
## right behind the page's own, so there the backdrop is solid. On the map
## the lifted heading sits over the goal bar, whose line showed through 0.9.
const LEVELUP_DIM := 0.96
const LEVELUP_DIM_RECAP := 1.0

func show_levelup() -> void:
	var home: bool = Game.state["ending"] != ""
	var lvl: int = Game.state["hero"]["picks"].size() + 2
	var offers := Progression.offers(Game.state, lvl)
	var col := UI.vbox(14)
	col.add_child(UI.heading("%s reaches level %d" % [Game.state["hero"]["name"], lvl], 32, true))
	var hint := "Choose one. You can swap it later in town, for free."
	if home:
		hint = "This adventure is complete. Choose a lesson to keep, or choose later."
	col.add_child(UI.label(hint, 18, UI.DIM))
	var row := UI.hbox(16)
	# Lambdas capture a local by value when they are made, so they read the
	# overlay through this dictionary, which is filled in afterwards.
	var h := {}
	for k in offers:
		var key: String = k
		var card := UpgradeCard.build(Game.state, key, func():
			if h["ov"].is_queued_for_deletion() or not Progression.choose(Game.state, key):
				return
			# The level sting plays once, when the page opens, so the
			# choice itself is silent.
			Game.save()
			Game.changed.emit()
			h["ov"].queue_free()
			_hold_map_taps()
			if home:
				# The sheet opens again on the new numbers and any level-up
				# that is still saved.
				show_ending()
				_ending_hero()
			else:
				_check_level.call_deferred())
		_add_mana_line(card, _levelup_mana(key))
		row.add_child(card)
	col.add_child(row)
	# On the map the page often opens as a scene ends, while the player still
	# taps where the story box was. Lifted, its Choose buttons sit above that.
	h["ov"] = UI.overlay(col if home else _lifted(col), LEVELUP_DIM_RECAP if home else LEVELUP_DIM)
	h["ov"].set_meta("levelup", true)
	if home:
		h["ov"].set_meta("closable", true)
		col.add_child(UI.button("Choose later", h["ov"].queue_free))
	# The cards can open under the finger that closed a scene. Their buttons
	# take a tap only after the same delay as a story choice.
	var buttons := col.find_children("*", "Button", true, false)
	for b in buttons:
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The timer is a child of the overlay, so it never fires after it goes.
	var gate := Timer.new()
	gate.one_shot = true
	gate.wait_time = Dialogue.CHOICE_DELAY_MS / 1000.0
	gate.autostart = true
	gate.timeout.connect(func():
		for b in buttons:
			if is_instance_valid(b):
				b.mouse_filter = Control.MOUSE_FILTER_STOP)
	col.add_child(gate)
	add_child(h["ov"])
	Sound.sfx("level")

## The mana that choosing `key` gives the hero now. Every level-up restores
## some mana, up to the maximum after the choice.
func _levelup_mana(key: String) -> int:
	var after := Game.state.duplicate(true)
	if not Progression.choose(after, key):
		return 0
	return int(after["hero"]["mana"]) - int(Game.state["hero"]["mana"])

## Puts "+N mana" above the Choose button of a level-up card.
func _add_mana_line(card: Control, gain: int) -> void:
	if gain <= 0:
		return
	var line := UI.hbox(8)
	line.name = "Mana"
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(RewardIcon.new("mana", 26.0))
	line.add_child(UI.label("+%d mana now" % gain, 18, UI.BLUE))
	var col: Control = card.get_child(0)
	col.add_child(line)
	col.move_child(line, col.get_child_count() - 2)

# --- Town ----------------------------------------------------------------

func show_town(at_town: bool, at_post: bool = false) -> void:
	# The Town button stops glowing once the player has seen the town. A signal
	# post opens on the troops, so it does not count.
	if at_town or not at_post:
		Game.mark_hint("town_opened")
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
		Sound.music_for("map", Game.state)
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
	if res.has("claimed"):
		_claimed(res["claimed"])
	show_adventure()
	if res.get("outcome", "") == "win":
		Sound.music_for("map", Game.state)
		var key: String = res.get("story", "")
		if key != "":
			if key == "lantern1_after" or key == "lantern2_after":
				Sound.sfx("lantern")
			_lantern_moment(key, func(): story(key))
	elif res.has("story"):
		adventure.toast("Back where you stood before the battle.")

## Plays the lighting of the lantern whose victory scene is `key` on the map,
## then calls `then`. For any other key it calls `then` at once.
func _lantern_moment(key: String, then: Callable) -> void:
	var lamp := {}
	for o in World.OBJECTS:
		if o["type"] == "lantern" and key == "lantern%d_after" % int(o["lantern"]):
			lamp = o
	if lamp.is_empty() or adventure == null or not is_instance_valid(adventure):
		then.call()
		return
	var m := LanternMoment.new()
	m.setup(adventure.map, int(lamp["lantern"]), lamp["pos"])
	m.finished.connect(then)
	add_child(m)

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
	col.add_child(UI.heading("Menu", 30))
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

## How to play. The first row shows the route arrows as the map draws them,
## so the line beside them needs no words about colours.
const HELP := [
	"Map: tap a place to see the way and when you arrive. Tap it again to walk. Drag to look around. End day to rest and collect income.",
	"Guards attack when you step next to them. Before a fight you can still back away.",
	"Battle: tap an enemy or a hex to see what would happen. Tap the same place again to do it. Tap during the enemy's moves to skip to your next decision.",
	"Moving past or away from an enemy is safe. Only a melee attack draws a strike back, once per round. Quay Guards and Bell Wardens strike back every time. Shooters cannot shoot with an enemy next to them.",
	"Your hero casts one spell per round. Glimmer is free outside battle: use it on blue candles.",
	"In town, spend gold on buildings and troops. At Saltmere or a signal post, send recruits to your hero.",
	"Buildings also need timber, stone or bell bronze. Tap them under your gold for more.",
	"Hester can do this for you: in town, turn on Auto-build, Auto-hire or Auto-send, and choose how much gold to keep.",
	"Saving is automatic. If the app closes during a battle, Continue returns to the same battle. If you lose a battle, the army returns to how it was before the fight.",
	"Android Back closes panels and opens this menu. It never chooses or skips anything for you.",
]

func show_help() -> void:
	var col := UI.vbox(10)
	col.custom_minimum_size = Vector2(760, 0)
	col.add_child(UI.heading("How to play", 30))
	var first := UI.hbox(16)
	first.add_child(_route_picture())
	var map_line := UI.label(HELP[0], 18, UI.INK, true)
	map_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_line.custom_minimum_size.x = 0
	first.add_child(map_line)
	col.add_child(first)
	for line in HELP.slice(1):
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

## A route as the map draws it: green arrows that the hero reaches today,
## then red arrows and the goal for another day, each with one word.
func _route_picture() -> Control:
	var pic := UI.hbox(6)
	pic.name = "RoutePicture"
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for part in [[3, UI.GREEN, "Today", false], [2, UI.RED, "Another day", true]]:
		var n: int = part[0]
		var col: Color = part[1]
		var goal: bool = part[3]
		var box := UI.vbox(2)
		var strip := Control.new()
		strip.custom_minimum_size = Vector2(34 * (n + (1 if goal else 0)), 36)
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.draw.connect(func():
			for i in n + (1 if goal else 0):
				var c := Vector2(17 + 34 * i, 18)
				if goal and i == n:
					strip.draw_arc(c, 12, 0, TAU, 24, col, 4.0, true)
					strip.draw_line(c + Vector2(-6, -6), c + Vector2(6, 6), col, 3.0, true)
					strip.draw_line(c + Vector2(6, -6), c + Vector2(-6, 6), col, 3.0, true)
					continue
				var arrow := PackedVector2Array([c + Vector2(14, 0), c + Vector2(-9, 12), c + Vector2(-3, 0), c + Vector2(-9, -12)])
				strip.draw_colored_polygon(arrow, col)
				strip.draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color(0.05, 0.05, 0.03, 0.8), 2.0, true))
		box.add_child(strip)
		var word := UI.label(part[2], 15, col)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(word)
		pic.add_child(box)
	return pic

func show_settings() -> void:
	add_child(Settings.new())

# --- Ending --------------------------------------------------------------

## The homecoming. It stays pending until it ends, so Continue replays it.
func _ending_sequence() -> void:
	Sound.music(Game.state["ending"])
	_frame_homecoming()
	story("ending", func(_e): show_ending())

## The middle of the view during the homecoming, in map tiles. The view
## then holds the lighthouse, the boat north of it and the Pell house
## between the goal bar and the story box.
const HOMECOMING_VIEW := Vector2(34.0, 5.0)

## Moves the view up to the lighthouse, so the boats and the light of the
## chosen ending show above the story box. The candles stay blue until the
## page that says they turn gold.
func _frame_homecoming() -> void:
	if adventure != null and is_instance_valid(adventure):
		adventure.map.hold_view_on(HOMECOMING_VIEW * adventure.map.TILE)
		adventure.map.hold_candles_blue()
		adventure.follow_candles()
	# The gold candle is recoloured pixel by pixel on its first use. Doing it
	# here keeps that pause out of the page on which the candles turn.
	GoldCandle.texture()

func show_ending() -> void:
	var root := Harbour.new()
	root.set_meta("ending", true)
	var col := root.build(true)
	col.add_child(Harbour.crest())
	col.add_child(UI.heading("Home at last", 48, true))
	var beacon: bool = Game.state["ending"] == "beacon"
	var how := "The beacon shines through the last of the fog.\nEvery boat is home." if beacon else "The last moth settles on a mooring rope.\nEvery boat is home."
	col.add_child(_centered(how, 25, UI.INK))
	var comp: String = Game.state["companion"]
	var crew: String = Game.state["hero"]["name"]
	if comp != "":
		crew += ", %s and Mote" % String(World.PEOPLE[comp]["name"]).get_slice(",", 0)
	else:
		crew += " and Mote"
	col.add_child(_centered("%s lit the three lanterns." % crew, 22, UI.INK))
	var hearths: Array[String] = []
	for key in World.FAMILIES:
		if Game.state.get("homes", {}).get(key, false):
			hearths.append(World.FAMILIES[key]["house"])
	if not hearths.is_empty():
		var last: String = hearths.pop_back()
		var names := last if hearths.is_empty() else ", ".join(hearths) + " and " + last
		var line := "A fire waited at the %s house." % names if hearths.is_empty() else "Fires waited at the homes of the %s families." % names
		col.add_child(_centered(line, 21, UI.GOLD))
	var summary := "%s  ·  Level %d    —    Day %d" % [Game.state["hero"]["name"], Game.level(), int(Game.state["day"])]
	var stats := UI.label(summary, 19, UI.DIM)
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(stats)
	col.add_child(EndingRecap.build(Game.state))
	# A level-up that the last battle saved waits inside the hero sheet. A gold
	# dot on View hero and the words beside it say that one is there.
	var hero := UI.button("View hero", _ending_hero)
	if Progression.pending_levels(Game.state) > 0:
		var dot := Control.new()
		dot.name = "SavedDot"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		dot.offset_left = -22
		dot.offset_right = -4
		dot.offset_top = 4
		dot.offset_bottom = 22
		dot.draw.connect(func():
			var c := dot.size / 2.0
			dot.draw_circle(c + Vector2(0.5, 1.5), 7.5, Color(0, 0, 0, 0.5), true, -1.0, true)
			dot.draw_circle(c, 6.0, UI.GOLD, true, -1.0, true)
			dot.draw_circle(c + Vector2(-1.8, -1.8), 2.0, Color(1, 0.96, 0.8), true, -1.0, true))
		hero.add_child(dot)
		var row := UI.hbox(14)
		var note := UI.label("Level-up waiting", 20, UI.GOLD)
		note.name = "LevelUpWaits"
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(note)
		hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hero)
		col.add_child(row)
	else:
		col.add_child(hero)
	col.add_child(UI.large_button("Back to the title", show_title, true))
	_set_screen(root)
	Sound.music(Game.state["ending"])

## The hero sheet over the ending, with any saved level-up and its Choose now.
## The sheet hides while the level-up cards are open, so their words stand on
## a plain dim and not on the sheet's text. It shows again when the cards
## close without a pick. A pick rebuilds the ending and opens a new sheet.
func _ending_hero() -> void:
	# Lambdas capture a local by value when they are made, so they read the
	# sheet through this dictionary, which is filled in afterwards.
	var h := {}
	h["sheet"] = HeroSheet.build(-1, func():
		var sheet: Control = h["sheet"]
		show_levelup()
		sheet.hide()
		get_child(-1).tree_exited.connect(func():
			if is_instance_valid(sheet) and not sheet.is_queued_for_deletion():
				sheet.show()))
	add_child(h["sheet"])

func _centered(text: String, px: int, color: Color) -> Label:
	var l := UI.prose(text, px, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
