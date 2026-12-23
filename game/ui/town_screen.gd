extends Control
## Saltmere, the town the player restores.
##
## The painting fills the screen and brightens as buildings, family homes and
## lanterns return (see town_vista.gd). One compact panel in the lower left
## holds the steward's plan. Buildings, Troops and Hero open in the same panel,
## which then grows to full height but still leaves more than half of the
## painting in view. Sending troops to the hero works only when the hero
## stands at the town or a signal post.
##
## Each job requires its own switch on the steward page. The troops page
## shares the same Auto-send switch. Choosing a plan assigns no jobs.
##
## Every number on this screen comes from the rules in `Town` and
## `Progression`. Forecasts run those rules on a copy of the save
## (town_forecast.gd), so the screen cannot drift from the game.

signal closed

const UIArt := preload("res://assets/art/art.gd")
const Vista := preload("res://ui/town_vista.gd")
const Spellbook := preload("res://ui/spellbook.gd")
const Forecast := preload("res://ui/town_forecast.gd")
const Info := preload("res://ui/town_buildings.gd")
const TownIcon := preload("res://ui/town_icon.gd")
const UnitTile := preload("res://ui/unit_tile.gd")
const HeroSheet := preload("res://ui/hero_sheet.gd")
const UnitLook := preload("res://ui/unit_look.gd")
const Tap := preload("res://ui/tap.gd")

const PAGE_NAMES := {"steward": "Steward", "buildings": "Buildings", "troops": "Troops", "hero": "Hero"}
const KEEP_NAMES := {"none": "None", "quarter": "A quarter", "half": "Half"}
const TOP_BAR := 76.0
const MARGIN := 16.0
# After a build the list opens at its top, so the next Build button can sit
# where the last one was. A second tap this soon is part of the first.
const BUILD_REPEAT_MS := 600

var at_town := false
var at_post := false
## The open page: steward, buildings, troops or hero.
var page := "steward"
var vista: Control

var _panel: PanelContainer
var _nav: HBoxContainer
var _content: Control
var _scroll: ScrollContainer
var _gold: Label
var _day: Label
var _lit: Label
var _pips: Pips
var _pin: Button
var _dialog: Control
var _focus := ""
var _cards := {}
# The card width the building list was built for.
var _cards_width := 0.0
## Troops from the last manual hire, shown on the troops page until they
## are sent or the page changes.
var _last_hire := {}
# What Android Back does on the open question, besides closing it.
var _dialog_back := Callable()
var _built_at := -BUILD_REPEAT_MS
# The tap detectors of the open page. A scroll that begins cancels their presses.
var _taps: Array = []
## The troop kind and count in the open quantity picker.
var picker_type := ""
var picker_count := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	vista = Vista.new()
	vista.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vista.place_tapped.connect(_on_place_tapped)
	add_child(vista)
	vista.configure(Game.state)

	_pin = Button.new()
	_pin.add_theme_font_size_override("font_size", 17)
	_pin.custom_minimum_size = Vector2(0, 48)
	_pin.focus_mode = Control.FOCUS_ACCESSIBILITY
	_pin.pressed.connect(func():
		Sound.sfx("tap")
		var nb := Town.next_building(Game.state["town"])
		if not nb.is_empty():
			show_page("buildings")
			focus_building(nb["key"]))
	add_child(_pin)

	_build_top_bar()
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UI.panel_box(Color(0.06, 0.08, 0.14, 0.9)))
	add_child(_panel)
	var frame := UI.vbox(10)
	_panel.add_child(frame)
	_nav = UI.hbox(6)
	frame.add_child(_nav)
	_content = UI.vbox(0)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(_content)

	resized.connect(_layout)
	_panel.minimum_size_changed.connect(_queue_layout)
	# A signal post exists to send troops on, so it opens on the troops.
	show_page("troops" if at_post and not at_town else "steward")
	Sound.music_for("town", Game.state)
	if not Sound.reduced_motion:
		vista.modulate = Color(0.35, 0.35, 0.45)
		_panel.modulate.a = 0.0
		var tw := create_tween().set_parallel()
		tw.tween_property(vista, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_panel, "modulate:a", 1.0, 0.35).set_delay(0.15)

## Android Back. Closes a question or a page before it leaves the town.
## Returns false when the caller should leave the town.
func handle_back() -> bool:
	if _dialog != null:
		_dismiss()
		return true
	if page != "steward":
		show_page("steward")
		return true
	return false

# --- Frame ---------------------------------------------------------------

func _build_top_bar() -> void:
	var bar := UI.hbox(12)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = MARGIN
	bar.offset_right = -MARGIN
	bar.offset_top = 10
	bar.offset_bottom = 10 + UI.TOUCH
	add_child(bar)
	var title := UI.label("Saltmere", 30, UI.GOLD)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 2)
	bar.add_child(title)
	_pips = Pips.new()
	bar.add_child(_pips)
	_lit = UI.label("", 18, UI.INK)
	_lit.autowrap_mode = TextServer.AUTOWRAP_OFF
	bar.add_child(_lit)
	_day = UI.label("", 18, UI.DIM)
	_day.autowrap_mode = TextServer.AUTOWRAP_OFF
	bar.add_child(_day)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_gold = UI.label("", 20, UI.INK)
	_gold.autowrap_mode = TextServer.AUTOWRAP_OFF
	var chip := UI.panel(_gold, Color(0.06, 0.08, 0.14, 0.82))
	chip.add_theme_stylebox_override("panel", _chip_box())
	bar.add_child(chip)
	bar.add_child(UI.button("Back to the map", func(): closed.emit(), 220))

func _chip_box() -> StyleBoxFlat:
	var s := UI.panel_box(Color(0.06, 0.08, 0.14, 0.82))
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.shadow_size = 4
	return s

var _layout_queued := false
var _in_layout := false

## Wrapped labels settle their height a frame after they get their width,
## so the panel is placed again whenever its minimum size changes.
func _queue_layout() -> void:
	if _layout_queued or _in_layout:
		return
	_layout_queued = true
	_layout.call_deferred()

## Places the panel. The steward panel hugs the lower left. The other pages
## take the left column at full height and stay under half the width.
func _layout() -> void:
	_layout_queued = false
	if _panel == null:
		return
	_in_layout = true
	var w := size.x
	var h := size.y
	var max_h := h - TOP_BAR - MARGIN
	if page == "steward":
		var pw := clampf(w * 0.5, 720.0, 780.0)
		pw = minf(pw, w - 2 * MARGIN)
		_panel.size = Vector2(pw, 0)
		for i in range(3):
			_sort_now(_panel)
			_panel.size = Vector2(pw, 0)
		var ph := minf(_panel.get_combined_minimum_size().y, max_h)
		_panel.position = Vector2(MARGIN, h - MARGIN - ph)
		_panel.size = Vector2(pw, ph)
	else:
		var pw := clampf(w * 0.45, 480.0, 700.0)
		_panel.position = Vector2(MARGIN, TOP_BAR)
		_panel.size = Vector2(pw, max_h)
		# The building cards take their width from the screen, so a new
		# screen width builds them again.
		if page == "buildings" and absf(_card_width() - _cards_width) > 0.5:
			_rebuild_cards.call_deferred()
	_place_pin()
	_in_layout = false

## Sorts containers now, top down, so wrapped labels know their width and
## report their real height in the same frame.
static func _sort_now(n: Node) -> void:
	if n is Container:
		n.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_sort_now(c)

## The "Next" tag floats above the building Hester builds next. It hides when
## the panel or the top bar would cover it.
func _place_pin() -> void:
	var nb := Town.next_building(Game.state["town"])
	if nb.is_empty() or not Vista.PLACES.has(nb["key"]):
		_pin.visible = false
		return
	var auto: bool = Game.state["town"]["auto_build"]
	_pin.text = ("Next: " if auto else "Plan suggests: ") + Town.BUILDINGS[nb["key"]]["name"]
	_pin.size = _pin.get_combined_minimum_size()
	var r: Rect2 = vista.screen_rect(Vista.PLACES[nb["key"]]["rect"])
	var pos := Vector2(r.get_center().x - _pin.size.x * 0.5, r.position.y - _pin.size.y - 4)
	pos.x = clampf(pos.x, MARGIN, size.x - MARGIN - _pin.size.x)
	pos.y = maxf(pos.y, TOP_BAR)
	_pin.position = pos
	var box := Rect2(pos, _pin.size)
	_pin.visible = not box.intersects(_panel.get_rect()) and box.end.y < size.y

# --- Pages ---------------------------------------------------------------

func show_page(key: String) -> void:
	page = key
	_last_hire = {}
	_refresh()
	if key != "buildings":
		_set_focus("")
	if not Sound.reduced_motion and is_inside_tree():
		_content.modulate.a = 0.0
		create_tween().tween_property(_content, "modulate:a", 1.0, 0.15)

## Rebuilds the top bar, the open page and the painting from the save.
func _refresh() -> void:
	var st: Dictionary = Game.state
	var town: Dictionary = st["town"]
	var lit := int(st["lanterns"])
	_pips.lit = lit
	_pips.queue_redraw()
	_lit.text = "%d of 3 lanterns lit" % lit
	_day.text = "Day %d" % int(st["day"])
	_gold.text = "%d gold  ·  +%d a day" % [int(st["gold"]), Forecast.daily_income(st)]
	vista.configure(st)
	_fill_nav(town)
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_cards = {}
	_scroll = null
	_taps = []
	if page == "steward":
		_fill_steward(_content, town)
	else:
		_scroll = ScrollContainer.new()
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		# A finger that shakes a little during a tap does not scroll the list.
		_scroll.scroll_deadzone = 12
		_scroll.scroll_started.connect(func():
			for t in _taps:
				t.cancel())
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var m := MarginContainer.new()
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m.add_theme_constant_override("margin_right", 14)
		var v := UI.vbox(10)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m.add_child(v)
		_scroll.add_child(m)
		_content.add_child(_scroll)
		match page:
			"buildings": _fill_buildings(v, town)
			"troops": _fill_troops(v, town)
			"hero": _fill_hero(v)
		# A swipe that starts on a card scrolls the page. Only buttons keep
		# a press for themselves.
		for p in v.find_children("*", "PanelContainer", true, false):
			p.mouse_filter = Control.MOUSE_FILTER_PASS
	_queue_layout()

func _fill_nav(town: Dictionary) -> void:
	for c in _nav.get_children():
		_nav.remove_child(c)
		c.queue_free()
	for key in PAGE_NAMES:
		var text: String = PAGE_NAMES[key]
		if key == "troops" and (at_town or at_post):
			var spare := 0
			for t in Town.reinforcements(town).values():
				spare += int(t)
			if spare > 0:
				text = "Troops · %d ready" % spare
		var k: String = key
		var b := UI.button(text, func(): show_page(k))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		_select(b, key == page)
		_nav.add_child(b)

func _select(b: Button, on: bool) -> void:
	if not on:
		return
	var sel := UI.theme().get_stylebox("pressed", "Button")
	b.add_theme_stylebox_override("normal", sel)
	b.add_theme_stylebox_override("hover", sel)
	b.add_theme_color_override("font_color", UI.GOLD)
	b.add_theme_color_override("font_hover_color", UI.GOLD)

## A wrapping label that can shrink below the shared 260-pixel minimum.
func _text(text: String, px: int, color: Color = UI.INK, min_w: int = 120) -> Label:
	var l := UI.label(text, px, color, true)
	l.custom_minimum_size.x = min_w
	return l

func _caption(text: String) -> Label:
	var l := UI.label(text, 16, UI.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.uppercase = true
	return l

## A row of choices. The current one is highlighted. A tap saves at once.
func _choices(options: Array, current, apply: Callable) -> HBoxContainer:
	var row := UI.hbox(6)
	for opt in options:
		var val = opt[0]
		var b := UI.button(opt[1], func():
			apply.call(val)
			Game.save()
			Game.changed.emit()
			_refresh())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		_select(b, val == current)
		row.add_child(b)
	return row

# --- Steward -------------------------------------------------------------

func _job_switch(key: String, title: String) -> Button:
	var town: Dictionary = Game.state["town"]
	var on: bool = town.get(key, false)
	var b := UI.button("%s: %s" % [title, "On" if on else "Off"], func():
		town[key] = not on
		Game.save()
		Game.changed.emit()
		_refresh())
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	_select(b, on)
	return b

func _fill_steward(v: Control, town: Dictionary) -> void:
	var out := Forecast.outlook(Game.state)
	var cols := UI.hbox(18)
	v.add_child(cols)
	var left := UI.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	# The settings keep a steady width. The forecast takes the rest. The
	# panel grows up from the screen's bottom edge, and the settings sit at
	# its bottom, so a longer forecast never moves a switch.
	var right := UI.vbox(6)
	right.custom_minimum_size.x = 300
	right.size_flags_vertical = Control.SIZE_SHRINK_END
	cols.add_child(right)

	var head := UI.hbox(12)
	head.add_child(UI.portrait("hester", 64))
	var who := UI.vbox(2)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head_text := steward_head(out)
	who.add_child(_text(head_text[0], 19, UI.GOLD))
	who.add_child(_text(head_text[1], 16, UI.DIM))
	head.add_child(who)
	left.add_child(head)
	left.add_child(_text(steward_line(out), 18))
	left.add_child(_upcoming(out))
	var transfers := _job_switch("auto_send", "Auto-send")
	transfers.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	transfers.custom_minimum_size.x = 174
	left.add_child(transfers)
	var delivery := "Hester sends spare troops at town, at a signal post or after defeat." if town.get("auto_send", false) else "Troops stay in town until you send them."
	left.add_child(_text(delivery, 16, UI.DIM))
	var homes = Game.state.get("homes", null)
	if Game.flag("ferryman") and typeof(homes) == TYPE_DICTIONARY:
		var done := 0
		for k in Vista.HOMES:
			if Forecast.home_ready(Game.state, k):
				done += 1
		left.add_child(_text("Family homes ready: %d of %d" % [done, Vista.HOMES.size()], 16, UI.DIM))

	right.add_child(_caption("Plan"))
	var plans := []
	for k in Town.PLANS:
		plans.append([k, Town.PLANS[k]["name"]])
	right.add_child(_choices(plans, town["plan"], func(val): town["plan"] = val))
	right.add_child(_text(Town.PLANS[town["plan"]]["why"], 16, UI.DIM))
	right.add_child(_caption("Each morning"))
	var daily := UI.hbox(6)
	daily.add_child(_job_switch("auto_build", "Auto-build"))
	daily.add_child(_job_switch("auto_recruit", "Auto-hire"))
	right.add_child(daily)
	right.add_child(_caption("Gold reserve · Hester never spends it"))
	var res := []
	for r in Town.RESERVES:
		res.append([r, str(r)])
	right.add_child(_choices(res, int(town["reserve"]), func(val): town["reserve"] = val))

## The two lines beside Hester's portrait. In manual mode they say that
## nothing is bought for the player. Otherwise they name the next purchase
## in the forecast and when it happens.
func steward_head(out: Dictionary) -> Array:
	var town: Dictionary = Game.state["town"]
	if out["paused"]:
		return ["Manual spending", "You choose what to build and who to hire."]
	var today := int(Game.state["day"])
	for e in out["forecast"]:
		var when := "Tomorrow" if int(e["day"]) == today + 1 else "Day %d" % int(e["day"])
		if not e["built"].is_empty():
			var b: Dictionary = Town.BUILDINGS[e["built"][0]]
			return ["Next: %s · %d gold" % [b["name"], int(b["cost"])], "%s. %s" % [when, b["text"]]]
		if not e["hired"].is_empty():
			return ["Next: hire %s · %d gold" % [_hire_summary(e["hired"]), int(e["hire_cost"])], "%s, into the garrison." % when]
	var nb: Dictionary = out["next"]
	if town["auto_build"] and not nb.is_empty():
		var b: Dictionary = Town.BUILDINGS[nb["key"]]
		return ["Next: %s · %d gold" % [b["name"], int(nb["cost"])], "Not affordable in the next %d days." % out["forecast"].size()]
	if town["auto_build"]:
		return ["The plan is complete", "Every building in it stands."]
	return ["Nothing to hire yet", "Auto-hire buys new recruits with the gold above the reserve."]

## Hester's one-line summary of tomorrow, in her voice.
func steward_line(out: Dictionary) -> String:
	var town: Dictionary = Game.state["town"]
	if out["paused"]:
		return "Hester: \"I’ll collect our gold. Turn on Auto-build or Auto-hire if you’d like a hand.\""
	var t: Dictionary = out["tomorrow"]
	var nb: Dictionary = out["next"]
	var reserve := int(town["reserve"])
	var say := ""
	if not t["built"].is_empty():
		say = "Tomorrow's gold covers the %s, and I keep the %d reserve." % [Town.BUILDINGS[t["built"][0]]["name"], reserve]
	elif not out["spends_tomorrow"]:
		say = "Tomorrow I spend nothing."
	else:
		say = "Tomorrow I hire %s." % _hire_summary(t["hired"])
	if t["built"].is_empty():
		if nb.is_empty():
			if town["auto_recruit"]:
				say += " I hire with the gold above the reserve."
		elif not town["auto_build"]:
			say += " Auto-build is off, so the %s waits for you." % Town.BUILDINGS[nb["key"]]["name"]
		else:
			var need := int(nb["cost"]) - Town.spendable(Game.state)
			var name: String = Town.BUILDINGS[nb["key"]]["name"]
			if out["build_day"] > 0:
				say += " The %s needs %d more gold above the reserve, so I expect it on day %d." % [name, maxi(need, 0), out["build_day"]]
			else:
				say += " The %s needs %d more gold above the reserve." % [name, maxi(need, 0)]
	return "Hester: \"%s\"" % say

## Up to three planned purchases from the forecast, with day and gold.
func _upcoming(out: Dictionary) -> Control:
	var box := UI.vbox(2)
	if out["paused"]:
		var tomorrow: Dictionary = out["tomorrow"]
		box.add_child(_caption("Tomorrow morning"))
		box.add_child(_text("+%d income · %d gold in town" % [tomorrow["income"], tomorrow["gold"]], 17))
		var nb := Town.next_building(Game.state["town"])
		if not nb.is_empty():
			var k: String = nb["key"]
			box.add_child(_spend_row("Plan", Town.BUILDINGS[k]["name"], int(nb["cost"]), _building_thumb(k), func(): open_building(k)))
		return box
	box.add_child(_caption("Upcoming spending"))
	var today := int(Game.state["day"])
	var rows := 0
	for e in out["forecast"]:
		var when := "Tomorrow" if int(e["day"]) == today + 1 else "Day %d" % int(e["day"])
		for k in e["built"]:
			var key: String = k
			if rows < 3:
				box.add_child(_spend_row(when, Town.BUILDINGS[key]["name"], int(Town.BUILDINGS[key]["cost"]), _building_thumb(key), func(): open_building(key)))
			rows += 1
			when = ""
		if not e["hired"].is_empty():
			var first: String = e["hired"].keys()[0]
			if rows < 3:
				box.add_child(_spend_row(when, _hire_summary(e["hired"]), int(e["hire_cost"]), _hire_thumbs(e["hired"]), func(): open_unit(first)))
			rows += 1
	if rows == 0:
		var last: Dictionary = out["forecast"][-1]
		box.add_child(_text("No purchases in the next %d days. Gold grows to %d." % [out["forecast"].size(), int(last["gold"])], 17, UI.INK))
	return box

## One planned purchase: the day, a picture, what it is and its gold. A row
## with a creature's picture is a hire, so its text names only the troops.
## The whole row is one tap target for `on_tap`.
func _spend_row(when: String, what: String, gold: int, pic: Control = null, on_tap := Callable()) -> HBoxContainer:
	var row := UI.hbox(6)
	row.custom_minimum_size.y = 36
	if on_tap.is_valid():
		_tappable(row, on_tap)
	var d := UI.label(when, 17, UI.DIM)
	d.custom_minimum_size.x = 74
	d.autowrap_mode = TextServer.AUTOWRAP_OFF
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(d)
	if pic != null:
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pic)
	var w := _text(what, 17, UI.INK, 100)
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(w)
	var g := UI.label("%d" % gold, 17, UI.GOLD)
	g.autowrap_mode = TextServer.AUTOWRAP_OFF
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	g.custom_minimum_size.x = 44
	row.add_child(g)
	return row

## A small picture of a building in a steward row. A tap opens its closer look.
func _building_thumb(key: String) -> Control:
	var pic := Info.picture(key, "plain", 54, 36)
	pic.tapped.connect(func(_k): open_building(key))
	return pic

## Small pictures of the kinds of troops in a planned hire, at most three.
func _hire_thumbs(counts: Dictionary) -> Control:
	var row := UI.hbox(2)
	for t in counts.keys().slice(0, 3):
		var tile := UnitTile.new(t, 0, 36)
		tile.tapped.connect(func(k): open_unit(k))
		row.add_child(tile)
	return row

func _troop_list(counts: Dictionary) -> String:
	var parts := []
	for t in counts:
		parts.append(_troops(t, int(counts[t])))
	return ", ".join(parts) if not parts.is_empty() else "nobody"

## "1 Quay Guard", "8 Quay Guards". Names that already end in s stay as they are.
## One kind by name, several kinds as a head count, so a line stays short.
func _hire_summary(counts: Dictionary) -> String:
	if counts.size() == 1:
		return _troop_list(counts)
	var n := 0
	for t in counts:
		n += int(counts[t])
	return "%d troops" % n

static func _troops(t: String, n: int) -> String:
	var name: String = Creatures.t(t)["name"]
	return "%d %s%s" % [n, name, "" if n == 1 or name.ends_with("s") else "s"]

## "Quay Guards", "Bell Wardens".
static func _plural(t: String) -> String:
	var name: String = Creatures.t(t)["name"]
	return name if name.ends_with("s") else name + "s"

# --- Buildings -----------------------------------------------------------

## The width of one building card. Two cards share each row of the list.
func _card_width() -> float:
	var pw := clampf(size.x * 0.45, 480.0, 700.0) if size.x > 0.0 else 576.0
	return floorf((pw - 36.0 - 14.0 - 14.0 - 10.0) * 0.5)

## The building the plan suggests comes first, as a wide card that glows.
## The other buildings follow in groups. Two cards share a row, and a group
## with an odd number of cards ends with a wide card, so no row has a gap.
## Built buildings are small cards, three to a row.
func _fill_buildings(v: VBoxContainer, town: Dictionary) -> void:
	_cards_width = _card_width()
	var plan: Dictionary = Town.PLANS[town["plan"]]
	var nb := Town.next_building(town)
	var groups := {"ready": [], "waiting": [], "story": [], "built": []}
	for k in Town.BUILDINGS:
		var b: Dictionary = Town.BUILDINGS[k]
		if not nb.is_empty() and nb["key"] == k:
			continue
		if town["built"].has(k):
			groups["built"].append(k)
		elif b.get("story", false):
			groups["story"].append(k)
		elif Town.can_build(town, k):
			groups["ready"].append(k)
		else:
			groups["waiting"].append(k)
	if not nb.is_empty():
		_add_card(v, nb["key"], _wide_card(nb["key"], town, true))
	v.add_child(_text("Tap a picture to look closer.", 16, UI.DIM))
	var titles := {"ready": "Also ready to build", "waiting": "Needs another building first", "story": "Restored by the story", "built": "Built"}
	if nb.is_empty():
		titles["ready"] = "Ready to build"
	var order: Array = plan["order"]
	for g in groups:
		var keys: Array = groups[g]
		if keys.is_empty():
			continue
		keys.sort_custom(func(a, b): return order.find(a) < order.find(b))
		v.add_child(_caption(titles[g]))
		if g == "built":
			_fill_built(v, keys)
			continue
		var pairs := keys.size() - keys.size() % 2
		if pairs > 0:
			var grid := _grid(2)
			for k in keys.slice(0, pairs):
				_add_card(grid, k, _building_card(k, town))
			v.add_child(grid)
		if pairs < keys.size():
			_add_card(v, keys[-1], _wide_card(keys[-1], town, false))

func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return grid

func _add_card(parent: Control, key: String, card: PanelContainer) -> void:
	_cards[key] = card
	parent.add_child(card)

func _rebuild_cards() -> void:
	_refresh()
	_set_focus(_focus)

## The words on the picture of the building the plan wants next. The pin over
## the painting starts with the same words.
func _next_tag(town: Dictionary) -> String:
	return "Next" if town["auto_build"] else "Plan suggests"

## A card: the building's own picture, its name, what it gives as a picture
## and a number, one short line, and its state. A tap on the picture or the
## name opens the closer look. A tap elsewhere rings the building in Saltmere.
func _building_card(key: String, town: Dictionary) -> PanelContainer:
	var w := _card_width()
	var look := Info.state(town, key, int(Game.state["gold"]))
	var col := UI.vbox(6)
	col.add_child(_card_picture(key, look, w - 20.0, false))
	_card_text(col, key, town, look, false)
	return _card_panel(key, col, w, false)

## A card as wide as the list: the picture on the left, the words and the
## Build button on the right. `is_next` marks the plan's next building.
func _wide_card(key: String, town: Dictionary, is_next: bool) -> PanelContainer:
	var w := _card_width()
	var look := Info.state(town, key, int(Game.state["gold"]))
	var row := UI.hbox(12)
	var pic := _card_picture(key, look, w - 10.0, is_next)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var col := UI.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_text(col, key, town, look, is_next)
	row.add_child(col)
	return _card_panel(key, row, 2.0 * w + 10.0, is_next)

## Built buildings as small cards, three to a row. One left over is a row
## card as wide as the list, and two left over share a row.
func _fill_built(v: VBoxContainer, keys: Array) -> void:
	var full := 2.0 * _card_width() + 10.0
	var threes := keys.size() - keys.size() % 3
	if threes > 0:
		var grid := _grid(3)
		for k in keys.slice(0, threes):
			_add_card(grid, k, _built_card(k, floorf((full - 20.0) / 3.0)))
		v.add_child(grid)
	var rest := keys.slice(threes)
	if rest.size() == 2:
		var grid := _grid(2)
		for k in rest:
			_add_card(grid, k, _built_card(k, floorf((full - 10.0) / 2.0)))
		v.add_child(grid)
	elif rest.size() == 1:
		_add_card(v, rest[0], _built_row(rest[0], full))

## A built building: its picture with the Built ribbon and its name. A tap
## opens the closer look with what it gives.
func _built_card(key: String, w: float) -> PanelContainer:
	var col := UI.vbox(4)
	var pw := minf(w - 20.0, 220.0)
	var pic := _card_picture(key, "built", pw, false)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(pic)
	col.add_child(_built_name(key))
	return _card_panel(key, col, w, false)

## A built building as a low row: the picture, then the name, what it gives
## and the short line.
func _built_row(key: String, w: float) -> PanelContainer:
	var row := UI.hbox(12)
	var pic := _card_picture(key, "built", floorf((w - 20.0) / 3.0), false)
	pic.size_flags_horizontal = Control.SIZE_FILL
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var col := UI.vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_built_name(key))
	col.add_child(_benefit(key))
	col.add_child(_text(Info.line(key, Game.state["town"]), 16, UI.DIM, 100))
	row.add_child(col)
	return _card_panel(key, row, w, false)

func _built_name(key: String) -> Label:
	var n := UI.label(Town.BUILDINGS[key]["name"], 18, UI.GOLD)
	UI.make_wrapping(n, 60)
	n.name = "Name"
	_tappable(n, func(): open_building(key))
	return n

func _card_picture(key: String, look: String, w: float, is_next: bool) -> Control:
	var pic := Info.picture(key, look, w, roundf(w / 1.75))
	pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not is_next else Control.SIZE_FILL
	if is_next:
		pic.tag = _next_tag(Game.state["town"])
	pic.tapped.connect(func(_k): open_building(key))
	return pic

## The name, the benefit row, the short line and the state: a Build button,
## the buildings it needs, or the story.
func _card_text(col: VBoxContainer, key: String, town: Dictionary, look: String, is_next: bool) -> void:
	var b: Dictionary = Town.BUILDINGS[key]
	var gold := int(Game.state["gold"])
	var n := UI.label(b["name"], 20, UI.GOLD if look == "built" or is_next else UI.INK)
	UI.make_wrapping(n, 100)
	n.name = "Name"
	_tappable(n, func(): open_building(key))
	col.add_child(n)
	col.add_child(_benefit(key))
	col.add_child(_text(Info.line(key, town), 16, UI.DIM, 100))
	match look:
		"locked":
			for r in Info.missing(town, key):
				col.add_child(_needs_chip(r))
		"story":
			col.add_child(_text("No gold needed.", 16, UI.BLUE, 100))
		"ready", "short":
			var cost := int(b["cost"])
			var btn := _build_button(cost, func(): request_build(key))
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.disabled = look == "short"
			col.add_child(btn)
			if look == "short":
				col.add_child(_missing_gold(cost - gold))
			elif Forecast.reserve_used(Game.state, cost) > 0:
				col.add_child(_text("Uses reserve", 16, UI.GOLD, 100))

## "Build · 1500" with a coin after the price.
func _build_button(cost: int, cb: Callable, min_w := 0) -> Button:
	var btn := UI.button("Build · %d" % cost, cb, min_w)
	btn.icon = TownIcon.coin_texture(24)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return btn

## The card's frame. A tap on the card outside its pictures, names and
## buttons rings the building in Saltmere and leaves the list where it is.
func _card_panel(key: String, child: Control, w: float, is_next: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.set_meta("building", key)
	card.set_meta("next", is_next)
	card.add_theme_stylebox_override("panel", _card_box(key, false, is_next))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.x = w
	card.add_child(child)
	_tappable(card, func(): _set_focus(key))
	return card

func _card_box(key: String, focused: bool, is_next := false) -> StyleBoxFlat:
	var built: bool = Game.state["town"]["built"].has(key)
	var box := UI.panel_box(Color(0.14, 0.13, 0.1, 0.92) if built else Color(0.1, 0.12, 0.2, 0.92))
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	box.shadow_size = 4
	if is_next:
		box.border_color = UI.GOLD
		box.set_border_width_all(2)
		box.shadow_color = Color(1.0, 0.74, 0.3, 0.5)
		box.shadow_size = 10
	if focused:
		box.border_color = UI.GOLD
		box.set_border_width_all(3)
	return box

## The benefit row. A creature in it shows its strengths when tapped. `back`
## runs when the player leaves the creature's look.
func _benefit(key: String, big := false, back := Callable()) -> Control:
	var row := Info.benefit_row(key, big)
	var unit := row.get_node_or_null("Unit")
	if unit != null:
		unit.tapped.connect(func(t): open_unit(t, -1, back))
	return row

## "Needs" with the picture and the name of the building it waits for. The
## whole row is a tap target that opens the needed building's look.
func _needs_chip(req: String, back := Callable()) -> Control:
	var row := UI.hbox(8)
	var pic := Info.picture(req, "plain", 66, 44)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.tapped.connect(func(_k): open_building(req, back))
	row.add_child(pic)
	var l := _text("Needs the %s" % Town.BUILDINGS[req]["name"], 16, UI.INK, 90)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_tappable(row, func(): open_building(req, back))
	return row

## A coin and the gold still missing.
func _missing_gold(n: int) -> Control:
	var row := UI.hbox(6)
	row.add_child(TownIcon.new("coin", 22))
	row.add_child(_text("%d more gold needed" % n, 16, UI.DIM, 90))
	return row

## Calls `cb` on a tap: a press and a release close together, both on the
## control and on the screen. A swipe that starts here scrolls the page and
## calls nothing. A tap that a picture inside already answered with a look
## calls nothing either: that look replaced the dialog that holds `c`, or
## opened over the page.
func _tappable(c: Control, cb: Callable) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var tap := Tap.new()
	_taps.append(tap)
	c.gui_input.connect(func(e: InputEvent):
		if tap.feed(e) and (_dialog == null or _dialog.is_ancestor_of(c)):
			cb.call())

## Highlights a building in the painting and on its card, and scrolls its
## card into view.
func focus_building(key: String) -> void:
	_set_focus(key)
	if _cards.has(key) and _scroll != null:
		_reveal(_cards[key])

## Scrolls a card into view once the list has its final layout. Wrapped text
## settles a frame after the list is built.
func _reveal(card: Control) -> void:
	if not is_inside_tree():
		return
	for i in range(2):
		await get_tree().process_frame
	if is_instance_valid(card) and card.is_inside_tree() and _scroll != null and _scroll.is_ancestor_of(card):
		_scroll.ensure_control_visible(card)

func _set_focus(key: String) -> void:
	_focus = key
	vista.focus_key = key
	vista.queue_redraw()
	for c in vista.get_children():
		c.queue_redraw()
	for k in _cards:
		_cards[k].add_theme_stylebox_override("panel", _card_box(k, k == key, _cards[k].get_meta("next", false)))

func _on_place_tapped(key: String) -> void:
	if not Town.BUILDINGS.has(key):
		return
	Sound.sfx("tap")
	if page != "buildings":
		show_page("buildings")
	focus_building(key)

## The closer look: the big picture, the full explanation, what it needs and
## the Build button. The building is ringed in Saltmere behind it. Build is
## greyed for a moment after the look opens, so the second tap of a double
## tap cannot build. `back` runs when Back or Close leaves the look.
func open_building(key: String, back := Callable()) -> void:
	_close_dialog()
	_set_focus(key)
	var town: Dictionary = Game.state["town"]
	var b: Dictionary = Town.BUILDINGS[key]
	var gold := int(Game.state["gold"])
	var look := Info.state(town, key, gold)
	var opened := Time.get_ticks_msec()
	var again := func(): open_building(key, back)
	var wide := minf(1000.0, size.x - 64.0)
	var pw := clampf(wide * 0.46, 360.0, 460.0)
	var row := UI.hbox(20)
	row.custom_minimum_size.x = wide - 36.0
	var pic := Info.picture(key, look, pw, roundf(pw / 1.5))
	var nb := Town.next_building(town)
	if not nb.is_empty() and nb["key"] == key:
		pic.tag = _next_tag(town)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var col := UI.vbox(10)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UI.label(b["name"], 28, UI.GOLD))
	col.add_child(_benefit(key, true, again))
	var first := Info.first_recruits(town, key)
	if first > 0:
		col.add_child(_first_recruits(b["unit"], first, again))
	col.add_child(_text(Info.explain(key, town), 18, UI.INK, 300))
	var missing := Info.missing(town, key)
	for r in missing:
		col.add_child(_needs_chip(r, again))
	var order: Array = Town.PLANS[town["plan"]]["order"]
	var status := ""
	match look:
		"built": status = "Built. It works for you every day."
		"story": status = "The story restores it. No gold needed."
		"locked": status = "Build the %s it needs first. Then it costs %d gold." % ["buildings" if missing.size() > 1 else "building", int(b["cost"])]
		"short": status = "It costs %d gold. You have %d, so you need %d more." % [int(b["cost"]), gold, int(b["cost"]) - gold]
		"ready": status = "It costs %d gold. You have %d." % [int(b["cost"]), gold]
	if order.has(key) and look != "built":
		var step := 0
		for k in order:
			if not town["built"].has(k):
				step += 1
			if k == key:
				break
		status += " Step %d of the %s plan." % [step, Town.PLANS[town["plan"]]["name"]]
	col.add_child(_text(status, 17, UI.GREEN if look == "built" else UI.DIM, 300))
	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Close", _dismiss, 140))
	if look in ["ready", "short"]:
		var build := _build_button(int(b["cost"]), func():
			if Time.get_ticks_msec() - opened < BUILD_REPEAT_MS:
				return
			_close_dialog()
			request_build(key, again), 200)
		build.disabled = true
		buttons.add_child(build)
		if look == "ready":
			# The connection ends by itself if the look closes first.
			get_tree().create_timer(BUILD_REPEAT_MS / 1000.0).timeout.connect(build.set.bind("disabled", false))
	col.add_child(buttons)
	row.add_child(col)
	_dialog = UI.overlay(UI.panel(row), 0.55)
	_dialog.name = "CloserLook"
	_dialog.set_meta("look", "CloserLook")
	_dialog_back = back
	add_child(_dialog)

## The troops a troop building has ready to hire the moment it is built: the
## creature's picture with the number, and the number in words.
func _first_recruits(t: String, n: int, back: Callable) -> Control:
	var row := UI.hbox(10)
	row.name = "FirstRecruits"
	var tile := UnitTile.new(t, n, 56)
	tile.tapped.connect(func(k): open_unit(k, -1, back))
	row.add_child(tile)
	var l := _text("%d ready as soon as it is built" % n, 18, UI.GREEN, 200)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row

## Builds now. If the cost would dip into the reserve, asks once and gives
## the exact amounts. `back` runs if the player keeps the reserve.
func request_build(key: String, back := Callable()) -> void:
	if Time.get_ticks_msec() - _built_at < BUILD_REPEAT_MS:
		return
	var cost := int(Town.BUILDINGS[key]["cost"])
	var gold := int(Game.state["gold"])
	var used := Forecast.reserve_used(Game.state, cost)
	if used <= 0:
		_build(key)
		return
	_confirm("Use your reserve?",
		"The %s costs %d gold. You have %d gold and keep %d in reserve. Building it now uses %d gold of the reserve and leaves %d gold." % [
			Town.BUILDINGS[key]["name"], cost, gold, int(Game.state["town"]["reserve"]), used, gold - cost],
		"Build anyway", func(): _build(key), back)

## Builds and rings the new building in the painting. The list opens at its
## top, where the buildings still to build come first, so their Build buttons
## are in view.
func _build(key: String) -> void:
	if Town.build(Game.state, key, false):
		_built_at = Time.get_ticks_msec()
		Sound.sfx("build")
		Game.save()
		Game.changed.emit()
	_refresh()
	# Only the buildings page has a card that explains the ring.
	_set_focus(key if page == "buildings" else "")

# --- Troops --------------------------------------------------------------

func _fill_troops(v: VBoxContainer, town: Dictionary) -> void:
	var st: Dictionary = Game.state
	var can_send := at_town or at_post
	if not _last_hire.is_empty():
		v.add_child(_hire_notice(town, can_send))
	var today := int(st["day"])
	for e in Forecast.days(st, 7):
		if e["week"]:
			var n := int(e["day"]) - today
			v.add_child(_text("New recruits arrive %s." % ("tomorrow" if n == 1 else "in %d days, on day %d" % [n, int(e["day"])]), 17, UI.DIM))
			break
	var growth := Town.weekly_growth(town)
	var kinds := []
	for d in [town["pool"], town["garrison"], growth]:
		for t in d:
			if not t in kinds:
				kinds.append(t)
	kinds.sort_custom(func(a, b): return Creatures.t(a)["tier"] < Creatures.t(b)["tier"])
	for t in kinds:
		v.add_child(_troop_card(t, town, growth))

	v.add_child(_caption("Hire every kind at once"))
	var safe := Forecast.hire_preview(st, true)
	var all := Forecast.hire_preview(st, false)
	var box := UI.vbox(8)
	if safe["bought"].is_empty():
		box.add_child(_text("Nothing more to hire above the reserve.", 17, UI.DIM))
	else:
		box.add_child(_unit_row(safe["bought"], 56))
		box.add_child(_action_row("%s for %d gold. Keeps your reserve." % [_troop_list(safe["bought"]), int(safe["cost"])],
			"Hire", func(): request_hire(true)))
	if int(all["cost"]) > int(safe["cost"]):
		var used := Forecast.reserve_used(st, int(all["cost"]))
		box.add_child(_action_row("Everything you can afford: %s for %d gold. Uses %d of the reserve." % [
			_troop_list(all["bought"]), int(all["cost"]), used], "Hire all", func(): request_hire(false)))
	v.add_child(UI.panel(box, Color(0.1, 0.12, 0.2, 0.92)))

	v.add_child(_caption("Send troops to the hero"))
	var send := UI.vbox(8)
	var auto: bool = town.get("auto_send", false)
	var auto_btn := _job_switch("auto_send", "Auto-send")
	auto_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	auto_btn.custom_minimum_size.x = 200
	send.add_child(auto_btn)
	send.add_child(_text(auto_send_text(auto), 16, UI.INK if auto else UI.DIM))
	var keep_row := UI.hbox(8)
	var kl := UI.label("Keep in town", 17, UI.DIM)
	kl.autowrap_mode = TextServer.AUTOWRAP_OFF
	keep_row.add_child(kl)
	var keeps := []
	for k in KEEP_NAMES:
		keeps.append([k, KEEP_NAMES[k]])
	var chips := _choices(keeps, town["keep"], func(val): town["keep"] = val)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keep_row.add_child(chips)
	send.add_child(keep_row)
	var r := Town.reinforcements(town)
	var preview := _send_preview()
	var moved: Dictionary = preview["moved"]
	send.add_child(_troops_or_nobody("Joins the army", "Joins", moved))
	send.add_child(_troops_or_nobody("Stays in Saltmere", "Stays", preview["stays"]))
	if moved.size() < r.size():
		send.add_child(_text("The army already has 7 groups, so new kinds of troops stay in town.", 16, UI.DIM))
	send.add_child(_send_button(moved))
	if not can_send:
		send.add_child(_text("Troops join the army at Saltmere or at a signal post.", 16, UI.DIM))
	v.add_child(UI.panel(send, Color(0.1, 0.12, 0.2, 0.92)))

	v.add_child(_caption("The army"))
	v.add_child(_army_tiles())

## A caption and the troops as pictures with counts, or "Nobody" when there
## are none. `node_name` names the row of pictures.
func _troops_or_nobody(title: String, node_name: String, counts: Dictionary) -> Control:
	var box := UI.vbox(4)
	box.add_child(_caption(title))
	if counts.is_empty():
		box.add_child(_text("Nobody", 17, UI.DIM))
	else:
		var row := _unit_row(counts, 64)
		row.name = node_name
		box.add_child(row)
	return box

## What Auto-send does, for the setting it has now.
static func auto_send_text(on: bool) -> String:
	if on:
		return "On: when the hero reaches Saltmere or a signal post, the troops above Keep in town join the army without a tap. After a lost battle they join before the retry."
	return "Off: troops wait in Saltmere until you tap Send troops to the hero at Saltmere or a signal post. A lost battle sends nobody."

## Who joins the army if the player sends troops now, and who stays.
## Returns {moved: {type: count}, stays: {type: count}}.
func _send_preview() -> Dictionary:
	var town: Dictionary = Game.state["town"]
	var sim: Dictionary = Game.state.duplicate(true)
	var moved := Town.call_reinforcements(sim)
	var stays := {}
	for t in town["garrison"]:
		var n := int(town["garrison"][t]) - int(moved.get(t, 0))
		if n > 0:
			stays[t] = n
	return {"moved": moved, "stays": stays}

func _send_button(moved: Dictionary) -> Button:
	var b := UI.button("Send troops to the hero", func(): call_troops())
	b.disabled = moved.is_empty() or not (at_town or at_post)
	return b

## A note at the top of the troops page after a manual hire. Hired troops
## stay in the garrison, so the note says so and puts the send button in reach.
## When Keep in town holds the hired troops, the note names it as the reason.
func _hire_notice(town: Dictionary, can_send: bool) -> PanelContainer:
	var col := UI.vbox(8)
	var moved: Dictionary = _send_preview()["moved"]
	var hired := 0
	var leaving := 0
	for t in _last_hire:
		hired += int(_last_hire[t])
		leaving += mini(int(_last_hire[t]), int(moved.get(t, 0)))
	var lines: String
	if leaving == 0 and hired > 0:
		lines = "You hired %s. Keep in town holds them in Saltmere to defend it. Set Keep in town to %s to send them to the hero." % [
			_troop_list(_last_hire), KEEP_NAMES["none"]]
	else:
		lines = "You hired %s. They wait in Saltmere until you send them to the hero." % _troop_list(_last_hire)
		if leaving < hired:
			lines += " Keep in town holds some of them in Saltmere."
		if not can_send:
			lines += " Send them when the hero stands at Saltmere or a signal post."
		if town.get("auto_send", false):
			lines += " Auto-send also sends them the next time the hero reaches Saltmere or a signal post."
	col.add_child(_unit_row(_last_hire, 56))
	col.add_child(_text(lines, 17, UI.INK))
	if can_send:
		col.add_child(_send_button(moved))
	var card := UI.panel(col, Color(0.16, 0.14, 0.1, 0.94))
	var sb := UI.panel_box(Color(0.16, 0.14, 0.1, 0.94))
	sb.border_color = UI.GOLD
	card.add_theme_stylebox_override("panel", sb)
	return card

## A hire row: the creature's picture with how many are ready to hire, the
## price with a coin, the troops already in town and the weekly growth. A tap
## on the picture shows the creature's strengths.
func _troop_card(t: String, town: Dictionary, growth: Dictionary) -> PanelContainer:
	var info := Creatures.t(t)
	var row := UI.hbox(14)
	var pool := int(town["pool"].get(t, 0))
	var tile := UnitTile.new(t, pool, 104)
	tile.band_text = "%d ready" % pool
	tile.name = "Hire_" + t
	tile.tapped.connect(func(k): open_unit(k))
	row.add_child(tile)
	var col := UI.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name := UI.label(info["name"], 20, UI.GOLD)
	UI.make_wrapping(name, 100)
	_tappable(name, func(): open_unit(t))
	col.add_child(name)
	var facts := HFlowContainer.new()
	facts.add_theme_constant_override("h_separation", 16)
	facts.add_theme_constant_override("v_separation", 4)
	facts.add_child(_icon_fact("coin", "%d each" % int(info["cost"]), UI.GOLD))
	var kept := int(town["garrison"].get(t, 0))
	if kept > 0:
		facts.add_child(_icon_fact("house", "%d in town" % kept, UI.INK))
	facts.add_child(_icon_fact("growth", "+%d a week" % int(growth.get(t, 0)), UI.GREEN if int(growth.get(t, 0)) > 0 else UI.DIM))
	col.add_child(facts)
	col.add_child(_text(info["blurb"], 16, UI.DIM, 100))
	if pool > 0:
		var hire := UI.hbox(10)
		var b := UI.button("Hire %s" % _plural(t), func(): open_hire_picker(t), 200)
		b.add_theme_font_size_override("font_size", 18)
		b.disabled = Forecast.hire_max(Game.state, t) == 0
		hire.add_child(b)
		if b.disabled:
			var short := UI.label("%d gold short of one" % (int(info["cost"]) - int(Game.state["gold"])), 16, UI.DIM)
			short.autowrap_mode = TextServer.AUTOWRAP_OFF
			short.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hire.add_child(short)
		col.add_child(hire)
	row.add_child(col)
	return UI.panel(row, Color(0.1, 0.12, 0.2, 0.92))

## A short fact, with an icon in front when `kind` names one.
func _icon_fact(kind: String, text: String, color: Color) -> Control:
	var row := UI.hbox(5)
	if kind != "":
		row.add_child(TownIcon.new(kind, 22))
	var l := UI.label(text, 17, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	return row

## Troops as pictures with counts, in the order given. A tap on one shows
## its strengths.
func _unit_row(counts: Dictionary, px := 72) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for t in counts:
		var tile := UnitTile.new(t, int(counts[t]), px)
		tile.tapped.connect(func(k): open_unit(k, int(counts[k])))
		flow.add_child(tile)
	return flow

## The hero's army as on the map: a picture and a count for each group, with
## the name below. A tap shows that group's strengths.
func _army_tiles() -> Control:
	var army: Array = Game.state["army"]
	var flow := HFlowContainer.new()
	flow.name = "Army"
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 8)
	for a in army:
		var t: String = a["type"]
		var n := int(a["count"])
		var cell := UI.vbox(2)
		var tile := UnitTile.new(t, n, 92)
		tile.tapped.connect(func(_k): open_unit(t, n))
		cell.add_child(tile)
		var l := UI.label(Creatures.group_name(t, n), 16, UI.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(l)
		flow.add_child(cell)
	if army.is_empty():
		flow.add_child(_text("No troops travel with the hero.", 17, UI.DIM))
	return flow

## A creature's strengths as icons with numbers, in a grid of three columns.
static func stat_grid(t: String) -> GridContainer:
	return UnitLook.stat_grid(t)

## A creature's picture and strengths. `count` is the size of the group the
## player tapped, or -1 for the kind alone. Close and Android Back close it
## and then run `back`, if given.
func open_unit(t: String, count := -1, back := Callable()) -> void:
	_close_dialog()
	var info := Creatures.t(t)
	var col := UI.vbox(14)
	col.custom_minimum_size = Vector2(minf(720.0, size.x - 64.0), 0)
	var head := UI.hbox(18)
	var tile := UnitTile.new(t, maxi(count, 0), 150)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(tile)
	var who := UI.vbox(8)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(UI.label(Creatures.group_text(t, count) if count > 0 else String(info["name"]), 28, UI.GOLD))
	who.add_child(_text(info["blurb"], 18, UI.INK, 300))
	if int(info["cost"]) > 0:
		who.add_child(_icon_fact("coin", "%d gold each" % int(info["cost"]), UI.GOLD))
	head.add_child(who)
	col.add_child(head)
	col.add_child(stat_grid(t))
	for tr in info["traits"]:
		if HeroSheet.TRAITS.has(tr):
			col.add_child(_text(HeroSheet.TRAITS[tr], 17, UI.BLUE, 300))
	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Close", _dismiss, 160))
	col.add_child(buttons)
	_dialog = UI.overlay(UI.panel(col), 0.55)
	_dialog.name = "UnitLook"
	_dialog.set_meta("look", "UnitLook")
	_dialog_back = back
	add_child(_dialog)

func _action_row(text: String, label: String, cb: Callable) -> HBoxContainer:
	var row := UI.hbox(10)
	row.add_child(_text(text, 17))
	var b := UI.button(label, cb, 130)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	return row

## Hires from the pool into the garrison. Hiring past the reserve asks once.
func request_hire(respect_reserve: bool) -> void:
	var p := Forecast.hire_preview(Game.state, respect_reserve)
	var used := Forecast.reserve_used(Game.state, int(p["cost"]))
	if respect_reserve or used <= 0:
		_hire(respect_reserve)
		return
	var gold := int(Game.state["gold"])
	_confirm("Use your reserve?",
		"Hiring %s costs %d gold. You have %d gold and keep %d in reserve. This uses %d gold of the reserve and leaves %d gold." % [
			_troop_list(p["bought"]), int(p["cost"]), gold, int(Game.state["town"]["reserve"]), used, gold - int(p["cost"])],
		"Hire anyway", func(): _hire(false))

func _hire(respect_reserve: bool) -> void:
	var got := Town.recruit_all(Game.state, respect_reserve)
	_after_hire(got)

## Saves after a manual hire and keeps the hired troops in the garrison.
func _after_hire(got: Dictionary) -> void:
	if not got.is_empty():
		Sound.sfx("build")
		_last_hire = got
	Game.save()
	Game.changed.emit()
	_refresh()

func call_troops() -> void:
	if not (at_town or at_post):
		return
	var moved := Town.call_reinforcements(Game.state)
	if not moved.is_empty():
		Sound.sfx("pickup")
	_last_hire = {}
	Game.save()
	Game.changed.emit()
	_refresh()

# --- Quantity picker -----------------------------------------------------

## Opens the picker for one kind of troop. It starts at one, or zero when
## the player cannot afford one.
func open_hire_picker(t: String) -> void:
	picker_type = t
	picker_count = mini(1, Forecast.hire_max(Game.state, t))
	_show_picker()

## Sets the picker count, kept between one and the most the player can afford.
func set_picker_count(n: int) -> void:
	var most := Forecast.hire_max(Game.state, picker_type)
	picker_count = clampi(n, mini(1, most), most)
	_show_picker()

func _show_picker() -> void:
	_close_dialog()
	var st: Dictionary = Game.state
	var t := picker_type
	var info := Creatures.t(t)
	var each := int(info["cost"])
	var pool := int(st["town"]["pool"].get(t, 0))
	var most := Forecast.hire_max(st, t)
	var n := picker_count
	var cost := n * each
	var gold := int(st["gold"])
	var used := Forecast.reserve_used(st, cost)

	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(minf(620.0, size.x - 64.0), 0)
	var head := UI.hbox(14)
	var tile := UnitTile.new(t, pool, 84)
	tile.band_text = "%d ready" % pool
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(tile)
	var who := UI.vbox(2)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(UI.label("Hire %s" % _plural(t), 26, UI.GOLD))
	who.add_child(_text("%d waiting  ·  %d gold each  ·  You have %d gold" % [pool, each, gold], 17, UI.DIM))
	head.add_child(who)
	col.add_child(head)

	var row := UI.hbox(8)
	var minus := _picker_button("−", func(): set_picker_count(picker_count - 1), 64)
	minus.disabled = n <= 1
	row.add_child(minus)
	var count := UI.label(str(n), 34, UI.INK)
	count.custom_minimum_size = Vector2(84, 0)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.size_flags_vertical = Control.SIZE_FILL
	row.add_child(count)
	var plus := _picker_button("+", func(): set_picker_count(picker_count + 1), 64)
	plus.disabled = n >= most
	row.add_child(plus)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var half := _picker_button("Half", func(): set_picker_count((pool + 1) / 2), 100)
	half.disabled = most == 0
	row.add_child(half)
	var mx := _picker_button("Max", func(): set_picker_count(most), 100)
	mx.disabled = most == 0
	row.add_child(mx)
	col.add_child(row)

	col.add_child(_text("Price: %d gold  ·  Gold left: %d" % [cost, gold - cost], 19, UI.INK, 300))
	var reserve := int(st["town"]["reserve"])
	if used > 0:
		col.add_child(_text("This uses %d gold of your %d reserve. You confirm before you pay." % [used, reserve], 17, UI.GOLD, 300))
	elif most < pool:
		col.add_child(_text("Your gold pays for %d of the %d. Your %d reserve stays whole at this number." % [most, pool, reserve], 17, UI.DIM, 300))
	else:
		col.add_child(_text("Your %d reserve stays whole." % reserve, 17, UI.DIM, 300))

	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Cancel", func(): _close_dialog(), 160))
	var ok := UI.button("Hire %d for %d gold" % [n, cost], func(): request_hire_some(t, picker_count), 240)
	ok.disabled = n <= 0
	buttons.add_child(ok)
	col.add_child(buttons)
	_dialog = UI.overlay(UI.panel(col), 0.55)
	add_child(_dialog)

func _picker_button(text: String, cb: Callable, w: int) -> Button:
	var b := UI.button(text, cb, w)
	b.add_theme_font_size_override("font_size", 24 if text.length() == 1 else 19)
	return b

## Hires `count` of one kind. If the price dips into the reserve, asks once
## with the exact amounts.
func request_hire_some(t: String, count: int) -> void:
	var cost := count * int(Creatures.t(t)["cost"])
	var used := Forecast.reserve_used(Game.state, cost)
	if used <= 0:
		_close_dialog()
		_hire_some(t, count, true)
		return
	var gold := int(Game.state["gold"])
	_confirm("Use your reserve?",
		"Hiring %s costs %d gold. You have %d gold and keep %d in reserve. This uses %d gold of the reserve and leaves %d gold." % [
			_troops(t, count), cost, gold, int(Game.state["town"]["reserve"]), used, gold - cost],
		"Hire anyway", func(): _hire_some(t, count, false), func():
			picker_type = t
			picker_count = count
			_show_picker())

func _hire_some(t: String, count: int, respect_reserve: bool) -> void:
	_after_hire({t: count} if Town.hire(Game.state, t, count, respect_reserve) else {})

# --- Hero ----------------------------------------------------------------

const HeroCards := preload("res://ui/town_hero_cards.gd")
const HeroPicture := preload("res://ui/town_hero_picture.gd")
const HeroLevelCard := preload("res://ui/upgrade_card.gd")
const HeroXpBar := preload("res://ui/xp_bar.gd")

## The hero first, as a wide card. Then her spells as pictures, a card for
## each level-up choice, two to a row, the army and what she found on the
## road. The longer facts are one tap away, in a closer look.
func _fill_hero(v: VBoxContainer) -> void:
	var st: Dictionary = Game.state
	var h: Dictionary = st["hero"]
	var w := _card_width()
	var full := 2.0 * w + 10.0
	v.add_child(_hero_card(full))
	var free := not Progression.lossless_swaps(st).is_empty()
	var hint := _text(HeroCards.FREE_HINT if free else HeroCards.HINT, 16, UI.GOLD if free else UI.DIM)
	hint.name = "Hint"
	v.add_child(hint)
	var head := UI.hbox(10)
	var cap := _caption("Spells")
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(cap)
	head.add_child(UI.button("Spellbook", _open_spellbook, 150))
	v.add_child(head)
	v.add_child(_spell_row())
	v.add_child(_caption("Level-up choices · swaps are free"))
	var picks: Array = h["picks"]
	if picks.is_empty():
		v.add_child(HeroCards.first_pick_card(st, full))
	var pairs := picks.size() - picks.size() % 2
	if pairs > 0:
		var grid := _grid(2)
		grid.name = "Picks"
		for i in range(pairs):
			grid.add_child(_pick_card(i, w, false))
		v.add_child(grid)
	if pairs < picks.size():
		v.add_child(_pick_card(picks.size() - 1, w, true))
	v.add_child(_caption("The army"))
	v.add_child(_army_tiles())
	var found: Array = h["artifacts"]
	if not found.is_empty():
		v.add_child(_caption("Found on the road"))
		# As with the choices, an odd last card is as wide as the list.
		var paired := found.size() - found.size() % 2
		if paired > 0:
			var grid := _grid(2)
			grid.name = "Equipment"
			for i in range(paired):
				grid.add_child(HeroCards.equipment_card(st, found[i], w))
			v.add_child(grid)
		if paired < found.size():
			v.add_child(HeroCards.equipment_card(st, found[-1], full))

## The hero: her portrait, name and class, the level with the experience
## bar, her four main strengths, and who travels with her. A tap on the
## portrait, anywhere beside it or on a companion opens the closer look.
func _hero_card(w: float) -> PanelContainer:
	var st: Dictionary = Game.state
	var h: Dictionary = st["hero"]
	var xp := int(h["xp"])
	var col := UI.vbox(10)
	var top := UI.hbox(14)
	var face := UI.portrait(h["class"], 104)
	face.name = "Portrait"
	_tappable(face, open_hero)
	top.add_child(face)
	var who := UI.vbox(4)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var names := UI.hbox(10)
	var n := UI.label(h["name"], 26, UI.GOLD)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.name = "Name"
	names.add_child(n)
	var cls := UI.label(Progression.CLASSES[h["class"]]["title"], 18, UI.DIM)
	cls.autowrap_mode = TextServer.AUTOWRAP_OFF
	cls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_child(cls)
	who.add_child(names)
	var bar := HeroXpBar.new(xp, xp, 160.0)
	bar.name = "XpBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(bar)
	var to_next := Progression.xp_to_next(xp)
	var left := "%d XP to level %d" % [to_next, Progression.level_for_xp(xp) + 1] if to_next > 0 else "Highest level"
	var l := _text(left, 16, UI.DIM)
	l.name = "ToNext"
	who.add_child(l)
	top.add_child(who)
	# The name and the bar beside the face are small targets alone, so the
	# whole row answers a tap.
	top.name = "Who"
	_tappable(top, open_hero)
	col.add_child(top)
	col.add_child(HeroCards.stat_grid(st, HeroCards.CARD_STATS, 4))
	var comps := HeroCards.companions(st)
	if not comps.is_empty():
		col.add_child(_companion_row(comps))
	var card := HeroCards.card_panel(col, w)
	card.name = "HeroCard"
	return card

## Who travels with the hero: each face and name, and what each adds as
## icons with numbers.
func _companion_row(comps: Array) -> Control:
	var flow := HFlowContainer.new()
	flow.name = "Companions"
	flow.add_theme_constant_override("h_separation", 22)
	flow.add_theme_constant_override("v_separation", 6)
	for c in comps:
		var row := UI.hbox(8)
		row.set_meta("companion", c)
		row.custom_minimum_size.y = UI.TOUCH
		var face := UI.portrait(c, 48)
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(face)
		var l := UI.label(HeroCards.companion_name(c), 18, UI.INK)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		for g in HeroCards.companion_gifts(Game.state, c):
			var gift := UI.hbox(3)
			gift.set_meta("stat", g[0])
			gift.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			gift.add_child(HeroCards.icon(HeroCards.STATS[g[0]]["icon"], 24))
			var gl := UI.label(g[1], 17, UI.GREEN)
			gl.autowrap_mode = TextServer.AUTOWRAP_OFF
			gift.add_child(gl)
			row.add_child(gift)
		_tappable(row, open_hero)
		flow.add_child(row)
	return flow

## The hero's spells as pictures with their names and mana costs. A tap on
## one opens the spellbook at that spell. The Spellbook button above the row
## opens it as it is, with the spells she can still learn.
func _spell_row() -> Control:
	var flow := HFlowContainer.new()
	flow.name = "Spells"
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 8)
	for sp in Game.stats()["spells"]:
		var key: String = sp
		var cell := UI.vbox(2)
		cell.name = "Spell_" + key
		var pic := HeroPicture.new("spell:" + key, 118, 70)
		pic.corner = "%d mana" % int(Creatures.SPELLS[key]["cost"])
		pic.tapped.connect(func(_k): _open_spellbook(key))
		cell.add_child(pic)
		var n := UI.label(Creatures.SPELLS[key]["name"], 16, UI.BLUE)
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(n)
		flow.add_child(cell)
	return flow

## A level-up choice: its picture with the level, its name, what it gives as
## a large figure, one short line, and Swap. A tap on the card opens both
## choices of that level, as the level-up showed them. A choice that a swap
## cannot improve says so instead of Swap. A swap that gains something and
## loses nothing has a gold edge. `wide` makes the card as wide as the list,
## with the picture on the left.
func _pick_card(index: int, cw: float, wide: bool) -> PanelContainer:
	var st: Dictionary = Game.state
	var p: Dictionary = st["hero"]["picks"][index]
	var key: String = p["pick"]
	var swap := Progression.swap_preview(st, index)
	var free: bool = swap["no_loss"]
	var pic := HeroPicture.new(key, cw - (10.0 if wide else 20.0), roundf((cw - 20.0) / 2.1))
	pic.name = "PickPicture"
	pic.ribbon = "Level %d" % int(p["level"])
	if free:
		pic.tag = "Free gain"
	pic.size_flags_horizontal = Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pic.tapped.connect(func(_k): open_pick(index))
	var col := UI.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var n := UI.label(Progression.UPGRADES[key]["name"], 20, UI.GOLD)
	UI.make_wrapping(n, 100)
	n.name = "Name"
	col.add_child(n)
	col.add_child(HeroCards.figure_box(HeroCards.figure(st, index, key)))
	var also: Array = swap["pick_also_from"]
	var line := _text("Also from %s." % " and ".join(also), 16, UI.BLUE, 100) if not also.is_empty() \
		else _text(HeroCards.PICK_LINES.get(key, ""), 16, UI.DIM, 100)
	line.name = "Line"
	col.add_child(line)
	# The Swap buttons of two cards in a row line up when one line wraps.
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	if swap["worth_it"]:
		var b := UI.button("Swap", func(): open_pick(index))
		b.name = "Swap"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(b)
	else:
		var none := UI.hbox(6)
		none.name = "NoGain"
		none.add_child(TownIcon.new("lock", 22))
		none.add_child(_text("A swap gains nothing", 16, UI.DIM, 100))
		col.add_child(none)
	var body: BoxContainer
	if wide:
		body = UI.hbox(12)
	else:
		body = UI.vbox(6)
	body.add_child(pic)
	body.add_child(col)
	var card := HeroCards.card_panel(body, 2.0 * cw + 10.0 if wide else cw, free)
	card.name = "Pick_%d" % index
	card.set_meta("pick", index)
	_tappable(card, func(): open_pick(index))
	return card

## The spellbook as a guide. `at` names a spell to show first: its card is
## lit, and its picture plays unless motion is reduced.
func _open_spellbook(at := "") -> void:
	_close_dialog()
	var book := Spellbook.new()
	_dialog = book.guide(_close_dialog)
	add_child(_dialog)
	if book.cards.has(at):
		var card: Button = book.cards[at]
		card.add_theme_stylebox_override("normal", card.get_theme_stylebox("hover"))
		card.set_meta("shown", true)
		card.get_node("Illustration").preview(true)

## Both choices of one level, as the level-up showed them, each with what it
## gives in place of the other. Keep closes the look. Swap to this shows only
## when the swap gains something, and it is greyed for a moment after the
## look opens, so the second tap of a double tap cannot swap. The swap is
## free. Android Back changes nothing.
func open_pick(index: int) -> void:
	_close_dialog()
	var st: Dictionary = Game.state
	var p: Dictionary = st["hero"]["picks"][index]
	var key: String = p["pick"]
	var other: String = p["offers"][0] if key == p["offers"][1] else p["offers"][1]
	var swap := Progression.swap_preview(st, index)
	var base := HeroCards.without(st, index)
	var opened := Time.get_ticks_msec()
	var col := UI.vbox(12)
	col.add_child(UI.heading("Level %d choice" % int(p["level"]), 28))
	var row := UI.hbox(16)
	var mine := HeroLevelCard.build(base, key, _dismiss, "Keep")
	var gold := UI.panel_box()
	gold.border_color = UI.GOLD
	gold.set_border_width_all(3)
	mine.add_theme_stylebox_override("panel", gold)
	row.add_child(_pick_side("Your choice", mine, UI.GOLD, "Chosen"))
	var theirs := HeroLevelCard.build(base, other, func():
		if Time.get_ticks_msec() - opened < BUILD_REPEAT_MS:
			return
		_close_dialog()
		retrain(index), "Swap to this" if swap["worth_it"] else "")
	row.add_child(_pick_side("The other choice", theirs, UI.DIM, "Other"))
	col.add_child(row)
	var say := _text(swap["text"], 18, UI.GOLD if swap["no_loss"] else (UI.BLUE if swap["worth_it"] else UI.DIM), 400)
	say.name = "SwapText"
	col.add_child(say)
	var to := _exact_button(theirs, "Swap to this")
	if to != null:
		to.disabled = true
		# The connection ends by itself if the look closes first.
		get_tree().create_timer(BUILD_REPEAT_MS / 1000.0).timeout.connect(to.set.bind("disabled", false))
	_dialog = UI.overlay(UI.panel(col), 0.55)
	_dialog.name = "PickLook"
	_dialog.set_meta("look", "PickLook")
	add_child(_dialog)

## A choice card under a small caption that says whose it is.
func _pick_side(caption: String, card: Control, color: Color, node_name: String) -> Control:
	var side := UI.vbox(6)
	side.name = node_name
	var c := UI.label(caption, 16, color)
	c.uppercase = true
	c.autowrap_mode = TextServer.AUTOWRAP_OFF
	side.add_child(c)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(card)
	return side

static func _exact_button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text:
			return b
	return null

## The closer look at the hero: the portrait, the level and experience, every
## strength with what it does, her skills and who travels with her.
func open_hero() -> void:
	_close_dialog()
	var st: Dictionary = Game.state
	var h: Dictionary = st["hero"]
	var s := Game.stats()
	var cls: Dictionary = Progression.CLASSES[h["class"]]
	var xp := int(h["xp"])
	var lvl := Progression.level_for_xp(xp)
	var wide := minf(1000.0, size.x - 64.0)
	var row := UI.hbox(20)
	row.custom_minimum_size.x = wide - 36.0
	var left := UI.vbox(6)
	left.custom_minimum_size.x = 170
	var face := UI.portrait(h["class"], 150)
	left.add_child(face)
	left.add_child(UI.heading(h["name"], 28))
	left.add_child(UI.label("Level %d %s" % [lvl, cls["title"]], 19))
	var to_next := Progression.xp_to_next(xp)
	left.add_child(_text("%d XP" % xp, 17, UI.BLUE, 100))
	left.add_child(_text(("%d more to level %d" % [to_next, lvl + 1]) if to_next > 0 else "Highest level", 16, UI.DIM, 100))
	row.add_child(left)
	var col := UI.vbox(10)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_text(cls["blurb"], 17, UI.INK, 300))
	var grid := GridContainer.new()
	grid.name = "Strengths"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10)
	for stat in HeroCards.LOOK_STATS:
		var cell := UI.hbox(10)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fig := HeroCards.stat_cell(stat, HeroCards.value(st, s, stat), 30.0, 22)
		fig.custom_minimum_size.x = 128
		fig.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		cell.add_child(fig)
		var t := _text(HeroCards.STATS[stat]["text"], 16, UI.DIM, 150)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(t)
		grid.add_child(cell)
	col.add_child(grid)
	var known := HeroCards.SKILLS.filter(func(k): return int(s.get(k, 0)) > 0)
	if not known.is_empty():
		var skills := HFlowContainer.new()
		skills.name = "Skills"
		skills.add_theme_constant_override("h_separation", 18)
		for k in known:
			var chip := UI.hbox(6)
			chip.add_child(HeroLevelCard.picture(k, 28))
			var sl := UI.label("%s %d" % [Progression.UPGRADES[k]["name"], int(s[k])], 17, UI.INK)
			sl.autowrap_mode = TextServer.AUTOWRAP_OFF
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chip.add_child(sl)
			skills.add_child(chip)
		col.add_child(skills)
	for c in HeroCards.companions(st):
		var crow := UI.hbox(10)
		crow.add_child(UI.portrait(c, 48))
		var ct := _text(HeroSheet.COMPANIONS.get(c, HeroCards.companion_name(c)), 16, UI.INK, 200)
		ct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		crow.add_child(ct)
		col.add_child(crow)
	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Close", _dismiss, 140))
	col.add_child(buttons)
	row.add_child(col)
	_dialog = UI.overlay(UI.panel(row), 0.55)
	_dialog.name = "HeroLook"
	_dialog.set_meta("look", "HeroLook")
	add_child(_dialog)

func retrain(index: int) -> void:
	if Progression.retrain(Game.state, index):
		Game.save()
		Game.changed.emit()
	_refresh()
	# The page is rebuilt from the top. Show the card that changed.
	if page == "hero" and _scroll != null:
		var card := _scroll.find_child("Pick_%d" % index, true, false) as Control
		if card != null:
			_reveal(card)

# --- Question ------------------------------------------------------------

## A question with two answers. Keep my reserve and Android Back close it and
## then call `on_no`, if given.
func _confirm(title: String, body: String, yes: String, on_yes: Callable, on_no := Callable()) -> void:
	_close_dialog()
	var col := UI.vbox(14)
	col.custom_minimum_size = Vector2(minf(640.0, size.x - 64.0), 0)
	col.add_child(UI.label(title, 26, UI.GOLD))
	col.add_child(_text(body, 19, UI.INK, 400))
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(UI.button("Keep my reserve", func():
		_close_dialog()
		if on_no.is_valid():
			on_no.call(), 220))
	row.add_child(UI.button(yes, func():
		_close_dialog()
		on_yes.call(), 200))
	col.add_child(row)
	_dialog = UI.overlay(UI.panel(col), 0.55)
	_dialog_back = on_no
	add_child(_dialog)

func _close_dialog() -> void:
	_dialog_back = Callable()
	if _dialog != null:
		_dialog.queue_free()
		_dialog = null
	# A look opened from another page rings its building only while it is open.
	if page != "buildings" and _focus != "":
		_set_focus("")

## Closes the open question or look the way Android Back does: it then runs
## what the question asked to run on the way back, such as the look it came from.
func _dismiss() -> void:
	var back := _dialog_back
	_close_dialog()
	if back.is_valid():
		back.call()

## Three lantern marks in the top bar: lit marks glow gold.
class Pips extends Control:
	var lit := 0

	func _init() -> void:
		custom_minimum_size = Vector2(96, 40)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in range(3):
			var c := Vector2(16 + i * 32, size.y * 0.5)
			if i < lit:
				draw_circle(c, 14, Color(1.0, 0.72, 0.3, 0.22))
				draw_circle(c, 8, UI.GOLD)
				draw_circle(c, 3.5, Color(1.0, 0.97, 0.86))
			else:
				draw_circle(c, 8, Color(0.08, 0.1, 0.16, 0.7))
				draw_arc(c, 8, 0, TAU, 24, Color(0.62, 0.64, 0.74, 0.9), 2.0, true)
