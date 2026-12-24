extends Control
## Saltmere, the town the player restores.
##
## The painting fills the screen and brightens as buildings, family homes and
## lanterns return (see town_vista.gd). One compact panel in the lower left
## holds the steward's plan, with the painting in view beside it. Buildings,
## Troops and Hero open in the same panel, which then covers the painting
## from edge to edge under the top bar, so their cards have room for larger
## pictures and more columns. Sending troops to the hero works only when the
## hero stands at the town or a signal post.
##
## The garrison strip (town_garrison.gd) shows the troops that wait in
## Saltmere on every page: under a full page, and beside the steward panel
## along the bottom of the painting. On the Troops page it also holds Keep in
## town, the Send button and the Auto-send switch, so the list above it
## starts with the recruits.
##
## While a full page covers the painting, the painting holds still and draws
## nothing (`Vista.covered`).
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
const Garrison := preload("res://ui/town_garrison.gd")

const PAGE_NAMES := {"steward": "Steward", "buildings": "Buildings", "troops": "Troops", "hero": "Hero"}
const KEEP_NAMES := {"none": "None", "quarter": "A quarter", "half": "Half"}
const TOP_BAR := 76.0
const MARGIN := 16.0
## The inner margin of the panel on a full page.
const PAGE_PAD := 12.0
## The space between two cards in a row.
const CARD_GAP := 10.0
## The narrowest card on a full page. A wider list gets more columns.
const CARD_MIN := 340.0
## The narrowest small card: a built building or a spell.
const SMALL_MIN := 220.0
## The narrowest troop card. The four kinds share one row at every phone size.
const TROOP_MIN := 280.0
## The shape of a troop card's picture: width / height.
const TROOP_SHAPE := 2.3
## A card's picture on a full page is this many times as wide as it is tall,
## so that a whole card fits the list's height.
const PICTURE_SHAPE := 2.0
## The space between a full page and the garrison strip under it.
const STRIP_GAP := 8.0
## The width of one small icon with a number, such as a cost in another
## material. A Build button on a card keeps room for three beside its text
## at 1280 units. A Hire button on a troop card keeps about 80 to 100
## pixels there, room for two short ones.
const COST_PAIR := 52.0
# A tap this soon after a build or a look opens is part of the tap before it.
const BUILD_REPEAT_MS := 600
## A purchase takes two taps. The first arms its button, and the button then
## disarms by itself after ARM_MS.
const ARM_MS := 8000
## A second tap this soon after the arming tap is the same tap bouncing, so
## the button stays armed and buys nothing.
const ARM_BOUNCE_MS := 400

var at_town := false
var at_post := false
## The open page: steward, buildings, troops or hero.
var page := "steward"
var vista: Control

var _panel: PanelContainer
## The garrison strip.
var _strip: Garrison
var _nav: HBoxContainer
var _content: Control
var _scroll: ScrollContainer
var _gold: Label
## The day's income beside the gold, such as "+750 a day".
var _income: Label
## The counters in the top bar's chip: the gold now, then timber, stone and
## bell bronze (`add_counter`).
var _purse: HBoxContainer
var _bar: HBoxContainer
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
## The last send to the hero, until the page changes or the troops change:
## {moved: {type: count}, before: the army before the send}.
var _last_sent := {}
# What Android Back does on the open question, besides closing it.
var _dialog_back := Callable()
var _built_at := -BUILD_REPEAT_MS
# The tap detectors of the open page. A scroll that begins cancels their presses.
var _taps: Array = []
## The troop kind and count in the open quantity picker.
var picker_type := ""
var picker_count := 0
## The purchase button that waits for its second tap, or null.
var _armed: Button = null
## The verb the armed button had before "Tap again", such as "Build".
var _armed_verb := ""
var _armed_at := 0
# The groups of building cards while the Buildings page stays open, as
# `_building_groups_now` returns them. A build keeps every card in its group
# and its place, so the built card shows that it is built where the player
# tapped it. A card that the build unlocked moves up to the ready group.
var _building_groups: Dictionary = {}
# The building marked next, from `Forecast.marked_next` at the last refresh.
# The pin and the Buildings page read it, so a layout runs no forecast.
var _marked := ""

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
		var next := _marked
		if next != "":
			show_page("buildings")
			focus_building(next))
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
	_strip = Garrison.new()
	_strip.unit_tapped.connect(_on_strip_unit)
	_strip.label_tapped.connect(_on_strip_label)
	add_child(_strip)
	# A change to the save while the town is open, such as a hire, a send or
	# a new day, shows in the strip at once.
	Game.changed.connect(_show_garrison)

	resized.connect(_layout)
	_panel.minimum_size_changed.connect(_queue_layout)
	# A signal post exists to send troops on, so it opens on the troops.
	show_page("troops" if at_post and not at_town else "steward")
	Sound.music_for("town", Game.state)
	if not Sound.reduced_motion:
		vista.modulate = Color(0.35, 0.35, 0.45)
		_panel.modulate.a = 0.0
		_strip.modulate.a = 0.0
		var tw := create_tween().set_parallel()
		tw.tween_property(vista, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_panel, "modulate:a", 1.0, 0.35).set_delay(0.15)
		tw.tween_property(_strip, "modulate:a", 1.0, 0.35).set_delay(0.15)

## Android Back. Closes a question or a page before it leaves the town. The
## panel of gold and materials covers the page, so its reserve question, and
## then the panel, close first.
## Returns false when the caller should leave the town.
func handle_back() -> bool:
	if StockPanel.back(self):
		return true
	if _dialog != null:
		_dismiss()
		return true
	if _armed != null:
		_disarm()
		return true
	if page != "steward":
		show_page("steward")
		return true
	return false

# --- Frame ---------------------------------------------------------------

## The top bar: the town's name, the lanterns, the day, the purse with the
## gold, and Back to the map. When the bar is too full, the words about the
## lanterns give way first, as their marks say the same (`_fit_top_bar`).
func _build_top_bar() -> void:
	var bar := UI.hbox(12)
	_bar = bar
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
	_purse = UI.hbox(14)
	_purse.name = "Purse"
	_purse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gold := add_counter(TownIcon.new("coin", 24), "", "gold")
	_gold = gold.get_node("Value")
	_income = _counter_income(gold)
	# Each material as its picture and its stock, with what the claimed site
	# sends each morning in green, as the gold shows its income.
	for k in Materials.keys():
		_counter_income(add_counter(_material_pic(k, 24), "", k))
	# Gold and the materials share one chip. A tap on it opens the panel with
	# each material's source and the market.
	var chip := UI.panel(_purse, Color(0.06, 0.08, 0.14, 0.82))
	chip.name = "MoneyChip"
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.custom_minimum_size.y = UI.TOUCH
	chip.add_theme_stylebox_override("panel", _chip_box())
	var tap := Tap.new()
	chip.gui_input.connect(func(e: InputEvent):
		if tap.feed(e):
			Sound.sfx("tap")
			open_stock())
	bar.add_child(chip)
	bar.add_child(UI.button("Back to the map", func(): closed.emit(), 220))

## The panel's frame. A full page is a little more opaque, because it covers
## the painting, and keeps thinner margins, so its cards get the width.
func _page_box(full: bool) -> StyleBoxFlat:
	var s := UI.panel_box(Color(0.06, 0.08, 0.14, 0.96 if full else 0.9))
	if full:
		s.content_margin_left = PAGE_PAD
		s.content_margin_right = PAGE_PAD
		s.content_margin_top = PAGE_PAD
		s.content_margin_bottom = PAGE_PAD
	return s

## Adds a counter to the purse in the top bar: a small icon and a number,
## named `key`. This is the one place that makes a counter. The gold is the
## first, and timber, stone and bell bronze follow it. The bar keeps room
## for four counters after the gold at 1280 units. The number is the child
## "Value", so a refresh can set its text.
func add_counter(icon: Control, value: String, key: String) -> HBoxContainer:
	var row := UI.hbox(6)
	row.name = "Counter_" + key
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var l := UI.label(value, 20, UI.INK)
	l.name = "Value"
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_purse.add_child(row)
	_fit_top_bar.call_deferred()
	return row

## Hides the words about the lanterns when the top bar has no room for them,
## and shows them again when it has.
func _fit_top_bar() -> void:
	if _bar == null:
		return
	_lit.visible = true
	var room := (size.x if size.x > 0.0 else 1600.0) - 2.0 * MARGIN
	if _bar.get_combined_minimum_size().x > room:
		_lit.visible = false

## A small green label after a counter's number, for what arrives each
## morning, such as "+500 a day" or "+2". `_show_counters` sets its text.
func _counter_income(counter: HBoxContainer) -> Label:
	var l := UI.label("", 16, UI.GREEN if counter.name != "Counter_gold" else UI.DIM)
	l.name = "Income"
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	counter.add_child(l)
	return l

## Writes the gold, the income and each material's stock and daily income
## into the counters of the top bar. A material whose site is not claimed
## shows no income.
func _show_counters(st: Dictionary) -> void:
	_gold.text = str(int(st["gold"]))
	_income.text = "+%d a day" % Forecast.daily_income(st)
	var daily := Materials.daily(st)
	for k in Materials.keys():
		var c := _purse.get_node_or_null("Counter_" + k)
		if c == null:
			continue
		(c.get_node("Value") as Label).text = str(Materials.have(st, k))
		var inc := c.get_node("Income") as Label
		inc.text = "+%d" % int(daily[k]) if int(daily.get(k, 0)) > 0 else ""
		inc.visible = inc.text != ""
	_fit_top_bar()

## Opens the panel of gold and materials over the town. A purchase that
## waits for its second tap is disarmed first.
func open_stock() -> void:
	if get_node_or_null("StockPanel") != null:
		return
	_disarm()
	StockPanel.open(self, func(): return "%s gold · +%s a day" % [Materials.grouped(int(Game.state["gold"])),
		Materials.grouped(Forecast.daily_income(Game.state))], _refresh)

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

## Places the panel and the garrison strip. The steward panel hugs the lower
## left, and the strip sits beside it along the bottom of the painting. The
## other pages cover the painting from the left margin to the right margin,
## under the top bar, and the strip runs across the bottom under them.
func _layout() -> void:
	_layout_queued = false
	if _panel == null:
		return
	_in_layout = true
	_fit_top_bar()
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
		var sx := MARGIN + pw + MARGIN
		_strip.position = Vector2(sx, h - MARGIN - Garrison.HEIGHT)
		_strip.size = Vector2(w - MARGIN - sx, Garrison.HEIGHT)
	else:
		_panel.position = Vector2(MARGIN, TOP_BAR)
		_panel.size = Vector2(w - 2 * MARGIN, max_h - Garrison.HEIGHT - STRIP_GAP)
		_strip.position = Vector2(MARGIN, h - MARGIN - Garrison.HEIGHT)
		_strip.size = Vector2(w - 2 * MARGIN, Garrison.HEIGHT)
		# The building and hero cards take their width from the screen, so a
		# new screen width builds them again.
		if page in ["buildings", "hero"] and absf(_card_width() - _cards_width) > 0.5:
			_rebuild_cards.call_deferred()
		if page == "troops":
			# Fit the recruits before the first frame draws, so the cards
			# never show cut off for a frame. Wrapped labels can settle a
			# frame later, so the fit runs again then.
			for i in range(3):
				_sort_now(_panel)
			_fit_recruits()
			_fit_recruits_soon()
	_place_pin()
	_in_layout = false

## Sorts containers now, top down, so wrapped labels know their width and
## report their real height in the same frame.
static func _sort_now(n: Node) -> void:
	if n is Container:
		n.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_sort_now(c)

## The "Next" tag floats above the building Hester builds next
## (`Forecast.marked_next`), never above one that she skips for its
## materials. It hides when she builds nothing, and when the panel or the top
## bar would cover it.
func _place_pin() -> void:
	var next := _marked
	if next == "" or not Vista.PLACES.has(next):
		_pin.visible = false
		return
	var auto: bool = Game.state["town"]["auto_build"]
	_pin.text = ("Next: " if auto else "Plan suggests: ") + Town.BUILDINGS[next]["name"]
	_pin.size = _pin.get_combined_minimum_size()
	var r: Rect2 = vista.screen_rect(Vista.PLACES[next]["rect"])
	var pos := Vector2(r.get_center().x - _pin.size.x * 0.5, r.position.y - _pin.size.y - 4)
	pos.x = clampf(pos.x, MARGIN, size.x - MARGIN - _pin.size.x)
	pos.y = maxf(pos.y, TOP_BAR)
	_pin.position = pos
	var box := Rect2(pos, _pin.size)
	_pin.visible = not box.intersects(_panel.get_rect()) and not box.intersects(_strip.get_rect()) and box.end.y < size.y

# --- Pages ---------------------------------------------------------------

func show_page(key: String) -> void:
	page = key
	_last_hire = {}
	_last_sent = {}
	_building_groups = {}
	_refresh()
	_set_focus(_focus if key == "buildings" else "")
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
	_show_counters(st)
	_marked = Forecast.marked_next(st)
	# A full page covers the painting, so the painting holds still under it.
	vista.covered = page != "steward"
	vista.configure(st)
	_show_garrison()
	_panel.add_theme_stylebox_override("panel", _page_box(page != "steward"))
	_fill_nav(town)
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_cards = {}
	_scroll = null
	_taps = []
	_armed = null
	if page == "steward":
		_fill_steward(_content, town)
	else:
		_scroll = ScrollContainer.new()
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		# A finger that shakes a little during a tap does not scroll the list.
		_scroll.scroll_deadzone = 12
		_scroll.scroll_started.connect(func():
			_disarm()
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

## Shows the troops that wait in Saltmere in the strip. The kinds just hired
## on the Troops page carry a green "+N". On the Troops page the strip also
## holds the controls that send them (`_send_controls`).
func _show_garrison() -> void:
	if _strip == null or Game.state.is_empty():
		return
	_strip.show_troops(_troops_present(Game.state["town"]["garrison"]), _last_hire)
	_strip.set_controls(_send_controls(Game.state["town"]) if page == "troops" else null)

## A tap on a picture in the strip opens that group's closer look, with its
## count. It spends nothing and moves nobody.
func _on_strip_unit(t: String, count: int) -> void:
	if _dialog != null:
		return
	open_unit(t, count)

## A tap on "Garrison" opens the Troops page, where the troops are sent. On
## the Troops page it scrolls the list back to the recruits at its top.
func _on_strip_label() -> void:
	if _dialog != null:
		return
	if page != "troops":
		show_page("troops")
	elif _scroll != null:
		_scroll.scroll_vertical = 0

func _fill_nav(_town: Dictionary) -> void:
	for c in _nav.get_children():
		_nav.remove_child(c)
		c.queue_free()
	for key in PAGE_NAMES:
		var text: String = PAGE_NAMES[key]
		if key == "troops" and (at_town or at_post):
			# The troops a send really moves: a new kind stays when the army
			# has seven groups.
			var spare := _troops_total(_send_preview()["moved"])
			if spare > 0:
				text = "Troops · %d to send" % spare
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

## A caption with "Tap a picture to look closer." after it, on one line.
func _caption_with_hint(text: String) -> HBoxContainer:
	var row := UI.hbox(8)
	var cap := _caption(text)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cap)
	var hint := UI.label("·  Tap a picture to look closer.", 16, UI.DIM)
	hint.name = "Hint"
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hint)
	return row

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

const Steward := preload("res://ui/town_steward.gd")
## The most characters that one label on the steward page shows. Every label
## there is one line. The longer words live in the help panel behind "?".
const STEWARD_TEXT_MAX := 28
# The width of the steward page's left column when the page was built.
var _steward_width := 0.0

## The steward page reads like the Buildings page. On the left: Hester, the
## gold in town tomorrow and what she buys next, as picture cards. On the
## right: the plan, her three jobs and the reserve, as cards and switches.
## The "?" opens the help panel with the longer words.
func _fill_steward(v: Control, town: Dictionary) -> void:
	var out := Forecast.outlook(Game.state)
	_steward_width = _steward_left_width()
	if not resized.is_connected(_steward_resized):
		resized.connect(_steward_resized)
	var cols := UI.hbox(int(Steward.GAP))
	v.add_child(cols)
	var left := UI.vbox(6)
	left.name = "StewardNext"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	# The settings keep a steady width. The forecast takes the rest. The
	# panel grows up from the screen's bottom edge, and the settings sit at
	# its bottom, so a longer forecast never moves a switch.
	var right := UI.vbox(6)
	right.name = "StewardSettings"
	right.custom_minimum_size.x = Steward.SETTINGS_WIDTH
	right.size_flags_vertical = Control.SIZE_SHRINK_END
	cols.add_child(right)

	left.add_child(_steward_top(out))
	_steward_next(left, out)
	var homes = Game.state.get("homes", null)
	if Game.flag("ferryman") and typeof(homes) == TYPE_DICTIONARY:
		var done := 0
		for k in Vista.HOMES:
			if Forecast.home_ready(Game.state, k):
				done += 1
		var row := _steward_fact("house", "%d of %d homes ready" % [done, Vista.HOMES.size()], UI.INK)
		row.name = "Homes"
		left.add_child(row)

	right.add_child(_caption("Plan"))
	var plans := UI.hbox(8)
	for k in Town.PLANS:
		plans.add_child(_plan_card(k, town))
	right.add_child(plans)
	# Each job card says what it does, so the jobs need no caption, and the
	# panel stays as low as before over the painting.
	var jobs := UI.hbox(8)
	for job in Steward.JOBS:
		jobs.add_child(_job_card(job, town))
	right.add_child(jobs)
	right.add_child(_caption("Reserve · Hester keeps it"))
	right.add_child(_reserve_row(town))
	_steward_fit(left, right)

## Gives the next building's picture the height that the rest of the left
## column leaves beside the settings, so both columns end level and the
## panel keeps one height when a job turns on.
func _steward_fit(left: Control, right: Control) -> void:
	var pics := left.find_children("Picture_*", "Control", true, false)
	if pics.is_empty():
		return
	var pic: Control = pics[0]
	var gap := right.get_combined_minimum_size().y - left.get_combined_minimum_size().y
	var h := pic.custom_minimum_size.y + gap
	pic.custom_minimum_size.y = roundf(clampf(h, Steward.PICTURE_MIN, pic.custom_minimum_size.x / Steward.PICTURE_SHAPE))

## Hester's portrait, her name, the gold in town tomorrow and a "?" mark, as
## one row that is one button: a tap anywhere on it opens the help panel.
func _steward_top(out: Dictionary) -> Button:
	var head := UI.hbox(10)
	var face := UI.portrait("hester", UI.TOUCH)
	face.name = "Hester"
	head.add_child(face)
	var who := UI.vbox(0)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var n := UI.label("Hester · steward", 19, UI.GOLD)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	who.add_child(n)
	var gold := _steward_fact("coin", "%d gold tomorrow" % int(out["tomorrow"]["gold"]), UI.INK)
	gold.name = "Tomorrow"
	who.add_child(gold)
	head.add_child(who)
	var mark := Steward.HelpMark.new()
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(mark)
	var help := Steward.row_button(head)
	help.name = "HelpButton"
	help.accessibility_name = "Steward help"
	help.pressed.connect(func():
		Sound.sfx("tap")
		open_steward_help())
	return help

## What Hester buys next. With Auto-build off, the plan's next building,
## which waits for the player. With Auto-build on, the next building she
## buys, tagged with its day. With Auto-hire on, the next recruits she hires,
## as pictures with counts.
func _steward_next(col: VBoxContainer, out: Dictionary) -> void:
	var town: Dictionary = Game.state["town"]
	var nb: Dictionary = out["next"]
	var build := {}
	var hire := {}
	for e in out["forecast"]:
		if build.is_empty() and not e["built"].is_empty():
			build = {"key": e["built"][0], "day": int(e["day"])}
		if hire.is_empty() and not e["hired"].is_empty():
			hire = {"counts": e["hired"], "cost": int(e["hire_cost"]), "day": int(e["day"])}
	var plan_next := Town.next_building(town)
	var shown := ""
	if plan_next.is_empty():
		col.add_child(_plan_done_card(town))
	elif not town["auto_build"]:
		col.add_child(_next_building_card(plan_next["key"], _next_tag(town), true))
	elif not build.is_empty():
		shown = build["key"]
		col.add_child(_next_building_card(build["key"], _steward_when(build["day"])))
	elif not nb.is_empty():
		shown = nb["key"]
		col.add_child(_next_building_card(nb["key"], "Not in %d days" % out["forecast"].size()))
	else:
		# Every building left in the plan lacks a material. The card names
		# the building and the material that the morning report names
		# (`Town.steward_waits`): the first one whose gold she has. When she
		# has the gold for none, it names the plan's next building and what
		# it lacks.
		var wait := Town.steward_waits(Game.state)
		if wait.is_empty():
			var key: String = plan_next["key"]
			wait = {"key": key, "missing": Materials.materials_of(Materials.shortfall(Game.state, Town.price(key), false, Town.kept_for(Game.state, key)))}
		col.add_child(_next_building_card(wait["key"], "Needs materials", false, wait["missing"]))
	var mats := _steward_materials(out, shown)
	if mats != null:
		col.add_child(mats)
	if town["auto_recruit"]:
		if hire.is_empty():
			var none := _steward_fact("", "Nothing to hire yet", UI.DIM)
			none.name = "NothingToHire"
			col.add_child(none)
		else:
			col.add_child(_next_hire_card(hire["counts"], hire["cost"], _steward_when(hire["day"])))

## One line on materials, as short facts with pictures: the plan building
## that Hester skips for a lacking material, and the stone and bell bronze
## that the Defence plan keeps. null when neither applies. `shown` is the building
## that the card above names as hers to build. A site can send its material
## before that day, so the line never says that she skips it.
func _steward_materials(out: Dictionary, shown: String) -> Control:
	var row := UI.hbox(16)
	row.name = "StewardMaterials"
	var skipped: Array = out.get("skipped", []).filter(func(e): return e["key"] != shown)
	# With no building to build, the next card already says it needs materials.
	if Game.state["town"]["auto_build"] and not skipped.is_empty() and shown != "" and not out.get("next", {}).is_empty():
		var first: Dictionary = skipped[0]
		var m: String = first["missing"].keys()[0]
		var fact := _material_fact(m, "Skips the %s" % Town.BUILDINGS[first["key"]]["name"], UI.DIM)
		fact.name = "Skips"
		row.add_child(fact)
	var keep := Materials.materials_of(Town.kept_for(Game.state, ""))
	if not keep.is_empty():
		# "Keeps 3 stone and 3 bell bronze for the Bell Tower", without what
		# it is for where that does not fit. Beside a skipped building, or
		# where the words do not fit, each material shows as its picture and
		# count after "Keeps", and the fact goes when even that does not fit.
		# The help panel says what it is for.
		var aim := "the Bell Tower" if not Game.state["town"]["built"].has(Town.DEFENCE_TOWER) else "a Bell Warden"
		var font := ThemeDB.fallback_font
		# The labels have no theme yet, so the row's width comes from the font.
		var room := _steward_width
		if row.get_child_count() > 0:
			room -= 16.0 + 28.0 + font.get_string_size(_label_of(row.get_child(0)).text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var fact: HBoxContainer = null
		if row.get_child_count() == 0:
			var what := "Keeps " + Materials.price_text(keep)
			for words in [what + " for " + aim, what]:
				if 28.0 * keep.size() + font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= room:
					fact = _material_fact(keep.keys()[0], words, UI.INK)
					for m in keep.keys().slice(1):
						var pic := _material_pic(m, 22)
						fact.add_child(pic)
						fact.move_child(pic, fact.get_child_count() - 2)
					break
		if fact == null:
			# The icon draws its counts, so the page keeps its count of labels.
			var icon := PriceIcon.new(keep, {}, 22, false)
			if 6.0 + icon.get_width() + font.get_string_size("Keeps", HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= room:
				fact = UI.hbox(6)
				var l := UI.label("Keeps", 17, UI.INK)
				l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				fact.add_child(l)
				var pic := TextureRect.new()
				pic.name = "KeepIcon"
				pic.texture = icon
				pic.custom_minimum_size = Vector2(icon.get_width(), icon.get_height())
				pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
				pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				fact.add_child(pic)
		if fact != null:
			fact.name = "Keeps"
			row.add_child(fact)
	if row.get_child_count() == 0:
		row.free()
		return null
	return row

## The materials of `price` on a dark chip, for the lower left corner of a
## picture: each picture with its count, red where the stock falls short.
## null for a price in gold alone. It draws its numbers, so the steward page
## keeps its count of labels.
func _materials_chip(price: Dictionary) -> PanelContainer:
	if Materials.materials_of(price).is_empty():
		return null
	var icon := PriceIcon.new(price, Materials.shortfall(Game.state, price, false), 22, false)
	var pic := TextureRect.new()
	pic.texture = icon
	pic.custom_minimum_size = Vector2(icon.get_width(), icon.get_height())
	pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip := PanelContainer.new()
	chip.name = "Materials"
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.08, 0.14, 0.95)
	box.border_color = UI.GOLD
	box.set_border_width_all(2)
	box.content_margin_left = 7
	box.content_margin_right = 7
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	chip.add_theme_stylebox_override("panel", box)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(pic)
	chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	chip.offset_left = 4
	chip.offset_bottom = -4
	chip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return chip

## The label in a row from `_material_fact`.
static func _label_of(fact: Node) -> Label:
	for c in fact.get_children():
		if c is Label:
			return c
	return null

## A material's picture and a short line, as `_steward_fact` gives for icons.
func _material_fact(m: String, text: String, color: Color) -> HBoxContainer:
	var row := UI.hbox(6)
	row.add_child(_material_pic(m, 22))
	var l := UI.label(text, 17, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row

## "Tomorrow" or "Day 11".
func _steward_when(day: int) -> String:
	return "Tomorrow" if day == int(Game.state["day"]) + 1 else "Day %d" % day

## The size of the next building's picture before `_steward_fit` sets its
## height: as wide as the left column, at the smallest height.
func _steward_picture_size() -> Vector2:
	return Vector2(maxf(_steward_width - 20.0, 160.0), Steward.PICTURE_MIN)

## The next building as a card: its picture with the badges of the Buildings
## page and a tag that says when, then its name and its cost, and what it
## gives as a picture and a number, as on the Buildings page. When the player
## builds it by hand (`manual`), a second line says how much gold is missing
## or that it uses the reserve, as on the Buildings page. When Hester waits
## for materials, `lack` holds what must arrive by material, and the second
## line names the first of them. A tap anywhere on the card opens the
## building's closer look.
func _next_building_card(key: String, tag: String, manual := false, lack := {}) -> PanelContainer:
	var cost := int(Town.BUILDINGS[key]["cost"])
	var look := Info.state(Game.state, key)
	var note: Control = null
	if not lack.is_empty():
		var m: String = lack.keys()[0]
		note = _material_fact(m, _more_needed(m, int(lack[m])), UI.DIM)
	elif manual and look == "short":
		var short := Materials.shortfall(Game.state, Town.price(key), false)
		if short.has("gold"):
			note = _steward_fact("coin", "%d more gold needed" % int(short["gold"]), UI.DIM)
		else:
			var m: String = Materials.materials_of(short).keys()[0]
			note = _material_fact(m, _more_needed(m, int(short[m])), UI.DIM)
	elif manual and Forecast.reserve_used(Game.state, cost) > 0:
		note = _steward_fact("", "Uses reserve", UI.GOLD)
	var col := UI.vbox(6)
	var ps := _steward_picture_size()
	var pic := Info.picture(key, look, ps.x, ps.y)
	pic.tag = tag
	pic.tapped.connect(func(_k): open_building(key))
	# The materials it costs sit on the picture's lower left corner, so the
	# card keeps its size.
	var mats := _materials_chip(Town.price(key))
	if mats != null:
		pic.add_child(mats)
	col.add_child(pic)
	var row := UI.hbox(8)
	var n := UI.label(Town.BUILDINGS[key]["name"], 19, UI.GOLD)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(n)
	row.add_child(_steward_fact("coin", str(cost), UI.GOLD))
	col.add_child(row)
	# What it gives, and the note beside it when both fit on one line.
	var gives := UI.hbox(14)
	gives.name = "Gives"
	# Its small pictures are too small to tap on their own, so a tap on them
	# opens the closer look, where they are large.
	var benefit := Info.benefit_row(key, false, Steward.BENEFIT_PX)
	Steward.ignore_mouse(benefit)
	gives.add_child(benefit)
	col.add_child(gives)
	if note != null:
		note.name = "Note"
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var room := _steward_picture_size().x
		if gives.get_combined_minimum_size().x + 14.0 + note.get_combined_minimum_size().x <= room:
			gives.add_child(note)
		else:
			col.add_child(note)
	var card := PanelContainer.new()
	card.name = "NextBuilding"
	card.set_meta("building", key)
	card.add_theme_stylebox_override("panel", _card_box(key, false, true))
	card.add_child(col)
	_tappable(card, func(): open_building(key))
	return card

## Every building in the plan stands: the plan's last building with the Built
## ribbon, and how many of the plan's buildings stand. A tap opens its look.
func _plan_done_card(town: Dictionary) -> PanelContainer:
	var order: Array = Town.PLANS[town["plan"]]["order"]
	var key: String = order[-1]
	var col := UI.vbox(6)
	var ps := _steward_picture_size()
	var pic := Info.picture(key, "built", ps.x, ps.y)
	pic.tag = "Plan complete"
	pic.tapped.connect(func(_k): open_building(key))
	col.add_child(pic)
	var row := UI.hbox(8)
	var n := UI.label("All built", 19, UI.GREEN)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(n)
	row.add_child(_steward_fact("done", "%d of %d" % [order.size(), order.size()], UI.INK))
	col.add_child(row)
	var card := PanelContainer.new()
	card.name = "PlanComplete"
	card.add_theme_stylebox_override("panel", _card_box(key, false, false))
	card.add_child(col)
	_tappable(card, func(): open_building(key))
	return card

## The next recruits Hester hires: each kind as a picture with its count, at
## most three, then when and the gold. A tap on a picture shows that kind's
## strengths. A tap elsewhere on the card shows the first kind's.
func _next_hire_card(counts: Dictionary, cost: int, when: String) -> PanelContainer:
	var row := UI.hbox(8)
	var kinds: Array = counts.keys()
	for t in kinds.slice(0, 3):
		var tile := UnitTile.new(t, int(counts[t]), UI.TOUCH)
		tile.tapped.connect(func(k): open_unit(k))
		row.add_child(tile)
	if kinds.size() > 3:
		var more := UI.label("+%d" % (kinds.size() - 3), 17, UI.DIM)
		more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(more)
	var col := UI.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var w := UI.label(when, 18, UI.GOLD)
	w.autowrap_mode = TextServer.AUTOWRAP_OFF
	col.add_child(w)
	col.add_child(_steward_fact("coin", str(cost), UI.GOLD))
	row.add_child(col)
	var card := PanelContainer.new()
	card.name = "NextHire"
	# The tiles are touch targets already, so the frame stays thin above and
	# below them and leaves the height to the building's picture.
	var box := Steward.card_box(false)
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	card.add_theme_stylebox_override("panel", box)
	card.add_child(row)
	var first: String = kinds[0]
	_tappable(card, func(): open_unit(first))
	return card

## A small icon and a short fact on one line. No icon when `kind` is empty.
func _steward_fact(kind: String, text: String, color: Color) -> HBoxContainer:
	var row := UI.hbox(6)
	if kind != "":
		row.add_child(TownIcon.new(kind, 22))
	var l := UI.label(text, 17, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row

## A plan as a card: a picture of what it puts first, its name and two words.
## The chosen plan has the gold frame. A tap chooses it and saves at once.
## Choosing a plan never turns on a job.
func _plan_card(key: String, town: Dictionary) -> Button:
	var chosen: bool = town["plan"] == key
	var col := UI.vbox(2)
	col.add_child(Steward.PlanPicture.new(key, 96.0, 44.0))
	var n := UI.label(Town.PLANS[key]["name"], 18, UI.GOLD if chosen else UI.INK)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(n)
	var words := UI.label(Steward.PLAN_WORDS[key], 16, UI.INK if chosen else UI.DIM)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(words)
	var b := Steward.card_button(col, chosen, Vector2(0, 112))
	b.name = "Plan_" + key
	b.accessibility_name = Town.PLANS[key]["name"]
	b.pressed.connect(func():
		Sound.sfx("tap")
		town["plan"] = key
		Game.save()
		Game.changed.emit()
		_refresh())
	return b

## A job as a switch card: its picture, a switch that reads On or Off, its
## name and what it does in two words. A job that is on has the gold frame.
## A tap turns it on or off and saves at once.
func _job_card(job: Dictionary, town: Dictionary) -> Button:
	var key: String = job["key"]
	var on: bool = town.get(key, false)
	var col := UI.vbox(4)
	var top := UI.hbox(6)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(Steward.job_icon(job["icon"], 30))
	top.add_child(Steward.Pill.new(on))
	col.add_child(top)
	var n := UI.label(job["name"], 17, UI.GOLD if on else UI.INK)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(n)
	var words := UI.label(job["words"], 16, UI.INK if on else UI.DIM)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(words)
	var b := Steward.card_button(col, on, Vector2(0, 100))
	b.name = "Job_" + key
	b.accessibility_name = "%s: %s" % [job["name"], "On" if on else "Off"]
	b.pressed.connect(func():
		Sound.sfx("tap")
		town[key] = not on
		Game.save()
		Game.changed.emit()
		_refresh())
	return b

## The reserve: a coin and the amount between a minus and a plus, which step
## through Town.RESERVES. A reserve between two steps moves to the nearer
## step in the direction tapped.
func _reserve_row(town: Dictionary) -> HBoxContainer:
	var row := UI.hbox(8)
	var now := int(town["reserve"])
	var lower := -1
	var higher := -1
	for r in Town.RESERVES:
		if r < now:
			lower = r
		elif r > now and higher < 0:
			higher = r
	row.add_child(_reserve_step("−", "Less reserve", lower, town))
	var amount := UI.hbox(8)
	amount.alignment = BoxContainer.ALIGNMENT_CENTER
	amount.add_child(TownIcon.new("coin", 28))
	var n := UI.label(str(now), 24, UI.GOLD)
	n.name = "ReserveAmount"
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount.add_child(n)
	var chip := PanelContainer.new()
	chip.name = "Reserve"
	chip.custom_minimum_size.y = UI.TOUCH
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := Steward.card_box(false)
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", box)
	chip.add_child(amount)
	row.add_child(chip)
	row.add_child(_reserve_step("+", "More reserve", higher, town))
	return row

## A minus or plus button for the reserve. Greyed when there is no step
## that way.
func _reserve_step(text: String, spoken: String, to: int, town: Dictionary) -> Button:
	var b := UI.button(text, func():
		town["reserve"] = to
		Game.save()
		Game.changed.emit()
		_refresh(), 72)
	b.name = "ReserveMore" if text == "+" else "ReserveLess"
	b.accessibility_name = spoken
	b.add_theme_font_size_override("font_size", 28)
	b.disabled = to < 0
	return b

## The steward page's left column takes its width from the screen, so a new
## screen width builds the page again.
func _steward_resized() -> void:
	if page == "steward" and absf(_steward_left_width() - _steward_width) > 0.5:
		_refresh.call_deferred()

## The width of the steward page's left column, from the panel width that
## `_layout` gives the steward page and the panel's side margins.
func _steward_left_width() -> float:
	var w := size.x if size.x > 0.0 else 1600.0
	var pw := minf(clampf(w * 0.5, 720.0, 780.0), w - 2 * MARGIN)
	return pw - 36.0 - Steward.GAP - Steward.SETTINGS_WIDTH

## The help panel behind "?": what Hester does next and why, the planned
## purchases with their days, and what the plan, each job and the reserve
## mean. A picture in it opens its closer look, and Back returns here.
func open_steward_help() -> void:
	_close_dialog()
	var out := Forecast.outlook(Game.state)
	var town: Dictionary = Game.state["town"]
	var again := func(): open_steward_help()
	var wide := minf(1040.0, size.x - 64.0)
	var row := UI.hbox(24)
	row.custom_minimum_size.x = wide - 36.0
	var left := UI.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := UI.hbox(14)
	head.add_child(UI.portrait("hester", 80))
	var who := UI.vbox(4)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head_text := steward_head(out)
	who.add_child(_text(head_text[0], 22, UI.GOLD, 200))
	who.add_child(_text(head_text[1], 17, UI.DIM, 200))
	head.add_child(who)
	left.add_child(head)
	left.add_child(_text(steward_line(out), 18, UI.INK, 260))
	var keeps := ""
	if town["plan"] == "defence":
		# The rule starts when the Hill Stables stand. Before that she may
		# spend the stone and the bell bronze, so the line says when it starts.
		keeps = " Once the Hill Stables stand, she keeps %s for the Bell Tower and a Bell Warden." % Materials.price_text(Town.DEFENCE_KEEPS)
	var mats := _help_fact(_material_pic("timber", 40),
		"Hester skips what lacks timber, stone or bell bronze. She never buys them.%s" % keeps)
	mats.name = "MaterialsHelp"
	left.add_child(mats)
	left.add_child(_upcoming(out, again))
	row.add_child(left)
	var right := UI.vbox(12)
	right.custom_minimum_size.x = clampf(wide * 0.44, 300.0, 440.0)
	var plan: Dictionary = Town.PLANS[town["plan"]]
	right.add_child(_help_fact(Steward.PlanPicture.new(town["plan"], 72.0, 36.0), plan["why"]))
	for job in Steward.JOBS:
		var on: bool = town.get(job["key"], false)
		right.add_child(_help_fact(Steward.job_icon(job["icon"], 36),
			"%s is %s. %s" % [job["name"], "on" if on else "off", Steward.job_text(job["key"], on)]))
	right.add_child(_help_fact(TownIcon.new("coin", 36),
		"Hester never spends the %d gold reserve. You can, after a question." % int(town["reserve"])))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(gap)
	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Close", _dismiss, 160))
	right.add_child(buttons)
	row.add_child(right)
	_dialog = UI.overlay(UI.panel(row), 0.55)
	_dialog.name = "StewardHelp"
	_dialog.set_meta("look", "StewardHelp")
	add_child(_dialog)

## A row of the help panel: a picture in a fixed column, then a sentence.
func _help_fact(pic: Control, text: String) -> HBoxContainer:
	var row := UI.hbox(12)
	var cell := CenterContainer.new()
	cell.custom_minimum_size = Vector2(72, 40)
	cell.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cell.add_child(pic)
	row.add_child(cell)
	var l := _text(text, 17, UI.INK, 200)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	return row

## The two lines beside Hester's portrait in the help panel. In manual mode
## they say that nothing is bought for the player. Otherwise they name the
## next purchase in the forecast and when it happens.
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
	if town["auto_build"] and not Town.next_building(town).is_empty():
		var b: Dictionary = Town.BUILDINGS[Town.next_building(town)["key"]]
		return ["Next: %s · %d gold" % [b["name"], int(b["cost"])], "It waits for timber, stone or bell bronze."]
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
			if town["auto_build"] and not Town.next_building(town).is_empty():
				say += " The plan's next buildings lack materials, so I wait for them."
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

## Up to three planned purchases from the forecast, with day and gold, for
## the help panel. A look opened from a row runs `back` when it closes.
func _upcoming(out: Dictionary, back := Callable()) -> Control:
	var box := UI.vbox(2)
	if out["paused"]:
		var tomorrow: Dictionary = out["tomorrow"]
		box.add_child(_caption("Tomorrow morning"))
		box.add_child(_text("+%d income · %d gold in town" % [tomorrow["income"], tomorrow["gold"]], 17))
		var nb := Town.next_building(Game.state["town"])
		if not nb.is_empty():
			var k: String = nb["key"]
			box.add_child(_spend_row("Plan", Town.BUILDINGS[k]["name"], int(nb["cost"]), _building_thumb(k, back), func(): open_building(k, back)))
		return box
	box.add_child(_caption("Upcoming spending"))
	var today := int(Game.state["day"])
	var rows := 0
	for e in out["forecast"]:
		var when := "Tomorrow" if int(e["day"]) == today + 1 else "Day %d" % int(e["day"])
		for k in e["built"]:
			var key: String = k
			if rows < 3:
				box.add_child(_spend_row(when, Town.BUILDINGS[key]["name"], int(Town.BUILDINGS[key]["cost"]), _building_thumb(key, back), func(): open_building(key, back)))
			rows += 1
			when = ""
		if not e["hired"].is_empty():
			var first: String = e["hired"].keys()[0]
			if rows < 3:
				box.add_child(_spend_row(when, _hire_summary(e["hired"]), int(e["hire_cost"]), _hire_thumbs(e["hired"], back), func(): open_unit(first, -1, back)))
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
	row.custom_minimum_size.y = UI.TOUCH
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
func _building_thumb(key: String, back := Callable()) -> Control:
	var pic := Info.picture(key, "plain", 66, 44)
	pic.tapped.connect(func(_k): open_building(key, back))
	return pic

## Small pictures of the kinds of troops in a planned hire, at most three.
func _hire_thumbs(counts: Dictionary, back := Callable()) -> Control:
	var row := UI.hbox(2)
	for t in counts.keys().slice(0, 3):
		var tile := UnitTile.new(t, 0, 44)
		tile.tapped.connect(func(k): open_unit(k, -1, back))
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

## The width of the list on a full page: the screen less its margins, the
## panel's margins, the list's right margin and the scroll bar.
func _list_width() -> float:
	var w := size.x if size.x > 0.0 else 1600.0
	return w - 2.0 * MARGIN - 2.0 * PAGE_PAD - 14.0 - 14.0

## How many cards of at least `least` pixels share a row of the list.
func _columns(least := CARD_MIN) -> int:
	return clampi(floori((_list_width() + CARD_GAP) / (least + CARD_GAP)), 2, 8)

## The width of one card in a row of `cols` cards.
func _column_width(cols: int) -> float:
	return floorf((_list_width() - (cols - 1) * CARD_GAP) / cols)

## The width of one building card: three to a row at 1280 units, four at
## the phones' widths.
func _card_width() -> float:
	return _column_width(_columns())

## The width of a small card: a built building or a spell.
func _small_width() -> float:
	return _column_width(_columns(SMALL_MIN))

## The height of a picture `w` wide on a full page, no taller than the
## picture of a card one column wide, so the cards of a row end level.
func _pic_h(w: float, shape := PICTURE_SHAPE) -> float:
	return minf(roundf(w / shape), roundf((_card_width() - 20.0) / shape))

## Lays out `items` as cards in rows of `cols`, each made by
## `make.call(item, width, wide)`. A last row with fewer cards shares the
## list's width among them, so no row ends in a gap. A card at least twice a
## column wide is `wide`: its picture sits on the left, a column wide, with
## the words beside it. The first grid is named `grid_name`.
func _card_rows(v: Control, items: Array, cols: int, make: Callable, grid_name := "") -> void:
	var full := _list_width()
	var cw := _column_width(cols)
	var whole := items.size() - items.size() % cols
	if whole > 0:
		var grid := _grid(cols)
		if grid_name != "":
			grid.name = grid_name
		for it in items.slice(0, whole):
			grid.add_child(make.call(it, cw, false))
		v.add_child(grid)
	var rest := items.slice(whole)
	if rest.size() == 1:
		v.add_child(make.call(rest[0], full, true))
	elif rest.size() > 1:
		var grid := _grid(rest.size())
		if whole == 0 and grid_name != "":
			grid.name = grid_name
		var rw := floorf((full - (rest.size() - 1) * CARD_GAP) / rest.size())
		for it in rest:
			grid.add_child(make.call(it, rw, rw >= 2.0 * cw))
		v.add_child(grid)

## The building marked next (`Forecast.marked_next`) comes first, as a wide
## card that glows. The other buildings follow in groups, in rows of three or
## four cards, and a short last row shares the width, so no row has a gap.
## Built buildings are small cards, five or six to a row. While the page stays
## open, the cards keep the order they had when it opened, so a build leaves
## every card where it was.
func _fill_buildings(v: VBoxContainer, town: Dictionary) -> void:
	_cards_width = _card_width()
	var next := _marked
	if _building_groups.is_empty():
		_building_groups = _building_groups_now(town, next)
	else:
		_unlock_waiting(town)
	var hint := false
	for row in _building_order(_building_groups):
		match row[0]:
			"next": _add_card(v, row[1], _wide_card(row[1], town, next == row[1]))
			"hint": hint = true
			"caption":
				# The hint shares the first caption's line, to leave the room
				# to the cards.
				v.add_child(_caption_with_hint(row[1]) if hint else _caption(row[1]))
				hint = false
			"built": _fill_built(v, row[1])
			"cards":
				_card_rows(v, row[1], _columns(), func(k: String, w: float, wide: bool) -> Control:
					var card: PanelContainer
					if wide:
						card = _wide_card(k, town, next == k, w)
					else:
						card = _building_card(k, town, w, next == k)
					_cards[k] = card
					return card)

## The buildings in the groups of the Buildings page, each group in the
## plan's order: {next: `next`, the key that `Forecast.marked_next` gives or
## "", ready: [...], waiting: [...], story: [...], built: [...]}.
func _building_groups_now(town: Dictionary, next: String) -> Dictionary:
	var plan: Dictionary = Town.PLANS[town["plan"]]
	var groups := {"next": next, "ready": [], "waiting": [], "story": [], "built": []}
	for k in Town.BUILDINGS:
		var b: Dictionary = Town.BUILDINGS[k]
		if k == groups["next"]:
			continue
		if town["built"].has(k):
			groups["built"].append(k)
		elif b.get("story", false):
			groups["story"].append(k)
		elif Town.can_build(town, k):
			groups["ready"].append(k)
		else:
			groups["waiting"].append(k)
	var order: Array = plan["order"]
	for g in ["ready", "waiting", "story", "built"]:
		groups[g].sort_custom(func(a, b): return order.find(a) < order.find(b))
	return groups

## Moves each waiting building that can be built now to the end of the ready
## group. The other cards keep their places.
func _unlock_waiting(town: Dictionary) -> void:
	var still := []
	for k in _building_groups["waiting"]:
		if Town.can_build(town, k):
			_building_groups["ready"].append(k)
		else:
			still.append(k)
	_building_groups["waiting"] = still

## The rows of the Buildings page, in order: ["next", key], ["hint"],
## ["caption", text], ["cards", keys] and ["built", keys].
func _building_order(groups: Dictionary) -> Array:
	var rows := []
	var next: String = groups["next"]
	if next != "":
		rows.append(["next", next])
	rows.append(["hint"])
	var titles := {"ready": "Also ready to build", "waiting": "Needs another building first", "story": "Restored by the story", "built": "Built"}
	if next == "":
		titles["ready"] = "Ready to build"
	for g in ["ready", "waiting", "story", "built"]:
		var keys: Array = groups[g]
		if keys.is_empty():
			continue
		rows.append(["caption", titles[g]])
		if g == "built":
			rows.append(["built", keys])
			continue
		rows.append(["cards", keys])
	return rows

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
## name opens the closer look. A tap elsewhere frames the card in gold.
## After a build the cards keep their places, so the new next building can be
## a card in a group. It glows there: `is_next`.
func _building_card(key: String, town: Dictionary, w: float, is_next: bool) -> PanelContainer:
	var look := Info.state(Game.state, key)
	var col := UI.vbox(6)
	col.add_child(_card_picture(key, look, w - 20.0, is_next))
	_card_text(col, key, town, look, is_next)
	return _card_panel(key, col, w, is_next)

## A wide card, `full` wide: the picture on the left, a column wide, and the
## words and the Build button on the right. `is_next` marks the plan's next
## building.
func _wide_card(key: String, town: Dictionary, is_next: bool, full := -1.0) -> PanelContainer:
	var w := _card_width()
	var look := Info.state(Game.state, key)
	var row := UI.hbox(12)
	var pic := _card_picture(key, look, w - 10.0, is_next)
	pic.size_flags_horizontal = Control.SIZE_FILL
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var col := UI.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_text(col, key, town, look, is_next)
	_narrow_buttons(col, w)
	row.add_child(col)
	return _card_panel(key, row, _list_width() if full < 0.0 else full, is_next)

## Keeps the buttons of a wide card a column wide at most, at its left, so
## a Build button does not stretch across the screen.
static func _narrow_buttons(col: Control, w: float) -> void:
	for b in col.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn.size_flags_horizontal & Control.SIZE_EXPAND:
			btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			btn.custom_minimum_size.x = maxf(btn.custom_minimum_size.x, w - 20.0)

## Built buildings as small cards, five or six to a row. One left over is a
## row card as wide as the list, and a short last row shares the width.
func _fill_built(v: VBoxContainer, keys: Array) -> void:
	_card_rows(v, keys, _columns(SMALL_MIN), func(k: String, w: float, wide: bool) -> Control:
		var card := _built_row(k, w) if wide else _built_card(k, w)
		_cards[k] = card
		return card)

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
	var pic := _card_picture(key, "built", _small_width() - 20.0, false)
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
	var pic := Info.picture(key, look, w, _pic_h(w))
	pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not is_next else Control.SIZE_FILL
	if is_next:
		pic.tag = _next_tag(Game.state["town"])
	pic.tapped.connect(func(_k): open_building(key))
	return pic

## The name, the benefit row, the short line and the state: a Build button,
## the buildings it needs, or the story.
func _card_text(col: VBoxContainer, key: String, town: Dictionary, look: String, is_next: bool) -> void:
	var b: Dictionary = Town.BUILDINGS[key]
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
		"built":
			# A building built while the page is open keeps its card, which
			# now says so where its Build button was.
			var done := _icon_fact("done", "Built", UI.GREEN)
			done.name = "JustBuilt"
			done.custom_minimum_size.y = UI.TOUCH
			col.add_child(done)
		"ready", "short":
			var cost := int(b["cost"])
			var btn := _spend_button("Build", Town.price(key), func(): request_build(key),
				func(): return Forecast.reserve_used(Game.state, cost) > 0)
			var short := Materials.shortfall(Game.state, Town.price(key), false)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.disabled = look == "short"
			col.add_child(btn)
			if look == "short":
				if short.has("gold"):
					col.add_child(_missing_gold(int(short["gold"])))
				for m in Materials.materials_of(short):
					col.add_child(_missing_material(m, int(short[m]), key))
			elif Forecast.reserve_used(Game.state, cost) > 0:
				col.add_child(_text("Uses reserve", 16, UI.GOLD, 100))

## "Build · 1500" with a coin after the price and the materials of `price`
## after the coin.
func _build_button(price: Dictionary, cb: Callable, min_w := 0) -> Button:
	var btn := UI.button("", cb, min_w)
	_show_price(btn, "Build", price)
	return btn

## Writes a price onto a purchase button. This is the one place that does:
## every Build, Hire and Buy button, the armed "Tap again", the price that
## comes back when the button disarms, the closer look's Build and the
## picker's Hire go through it. The short form is the verb, a dot and the
## gold, then a coin and each material of `materials` as its picture and
## count, such as "Build · 1400" with a coin, 2 timber and 1 stone. A
## material in `short`, which the stock cannot cover, has a red count. A
## Build button on a card has room for three materials at 1280 units, in the
## plain and the armed state (COST_PAIR). The long form, for the picker,
## says "Hire 4 for 640 gold", with the materials after the words.
static func show_cost(b: Button, verb: String, gold: int, long := false, materials := {}, short := {}) -> void:
	b.set_meta("verb", verb)
	b.set_meta("cost", gold)
	b.set_meta("materials", materials)
	b.set_meta("short", short)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if long:
		b.text = "%s for %d gold" % [verb, gold]
		b.icon = null if materials.is_empty() else PriceIcon.new(materials, short, 24, false)
		return
	b.text = "%s · %d" % [verb, gold]
	b.icon = TownIcon.coin_texture(24) if materials.is_empty() else PriceIcon.new(materials, short)

## `show_cost` for a whole price, such as `Town.price("stables")`: its gold
## and its materials, with a red count for each material that the stock
## cannot cover now.
static func _show_price(b: Button, verb: String, price: Dictionary, long := false) -> void:
	var short := Materials.materials_of(Materials.shortfall(Game.state, price, false))
	show_cost(b, verb, int(price.get("gold", 0)), long, Materials.materials_of(price), short)

## A button that spends gold, and materials when `price` has them, such as
## "Build · 1500" with a coin after the price (`show_cost`). It takes two
## taps, as Quick combat and End day do: the first arms it, and it turns
## gold and reads "Tap again" with the price. The second tap buys. A tap
## elsewhere, a scroll, Android Back, a new page or ARM_MS disarm it. When
## `asks` returns true, the purchase uses the reserve: the first tap then
## opens the reserve question, and the question is the second step. A tap
## while `soon` returns true does nothing.
func _spend_button(verb: String, price: Dictionary, buy: Callable, asks: Callable, soon := Callable()) -> Button:
	var b := UI.button("", func(): pass)
	_show_price(b, verb, price)
	b.pressed.connect(func():
		if soon.is_valid() and soon.call():
			return
		_spend_tap(b, buy, asks))
	return b

func _spend_tap(b: Button, buy: Callable, asks: Callable) -> void:
	if armed() == b:
		if Time.get_ticks_msec() - _armed_at < ARM_BOUNCE_MS:
			return
		_disarm()
		buy.call()
	elif asks.call():
		_disarm()
		buy.call()
	else:
		_arm(b)

## The purchase button that waits for its second tap, or null.
func armed() -> Button:
	return _armed if is_instance_valid(_armed) else null

const _ARM_BOXES := ["normal", "hover", "pressed", "hover_pressed", "focus"]
const _ARM_COLORS := ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]
var _armed_min_w := 0.0

func _arm(b: Button) -> void:
	_disarm()
	_armed = b
	_armed_verb = String(b.get_meta("verb", ""))
	_armed_at = Time.get_ticks_msec()
	# The button keeps its width, so the second tap lands where the first did.
	_armed_min_w = b.custom_minimum_size.x
	b.custom_minimum_size.x = maxf(_armed_min_w, b.size.x)
	show_cost(b, "Tap again", int(b.get_meta("cost", 0)), false, b.get_meta("materials", {}), b.get_meta("short", {}))
	var box := UI.theme().get_stylebox("pressed", "Button").duplicate() as StyleBoxFlat
	box.border_color = UI.GOLD
	box.set_border_width_all(3)
	for s in _ARM_BOXES:
		b.add_theme_stylebox_override(s, box)
	for c in _ARM_COLORS:
		b.add_theme_color_override(c, UI.GOLD)
	if is_inside_tree():
		get_tree().create_timer(ARM_MS / 1000.0).timeout.connect(_disarm_if.bind(_armed_at))

func _disarm_if(at: int) -> void:
	if armed() != null and _armed_at == at:
		_disarm()

## Puts the armed button back as it was.
func _disarm() -> void:
	var b := armed()
	_armed = null
	if b == null:
		return
	show_cost(b, _armed_verb, int(b.get_meta("cost", 0)), false, b.get_meta("materials", {}), b.get_meta("short", {}))
	b.custom_minimum_size.x = _armed_min_w
	for s in _ARM_BOXES:
		b.remove_theme_stylebox_override(s)
	for c in _ARM_COLORS:
		b.remove_theme_color_override(c)

## A press anywhere but on the armed button disarms it.
func _input(event: InputEvent) -> void:
	var b := armed()
	if b == null or not b.is_inside_tree():
		return
	var press: bool = (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed
	if not press:
		return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		_disarm()
		return
	var local: InputEvent = b.make_input_local(event)
	if not Rect2(Vector2.ZERO, b.size).has_point(local.position):
		_disarm()

## The card's frame. A tap on the card outside its pictures, names and
## buttons frames the card in gold and leaves the list where it is.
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

## The benefit row. A creature in it shows its strengths when tapped, and a
## spell opens the spellbook at that spell. `back` runs when the player
## leaves the creature's look or the spellbook.
func _benefit(key: String, big := false, back := Callable()) -> Control:
	var row := Info.benefit_row(key, big)
	var unit := row.get_node_or_null("Unit")
	if unit != null:
		unit.tapped.connect(func(t): open_unit(t, -1, back))
	for cell in row.get_children():
		if cell.has_meta("spell"):
			var sp: String = cell.get_meta("spell")
			_tappable(cell, func(): _open_spellbook(sp, back))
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

## A material that a building lacks: its picture and how many more, then
## the picture and name of the site that sends it and, once the market is
## open, a purchase of what is missing. The purchase takes two taps. After a
## purchase `after` runs, if it is valid. `compact` puts it all on one row
## of 56 px, for the closer look, which must fit the screen with two
## materials missing.
func _missing_material(m: String, n: int, building: String, after := Callable(), compact := false) -> Control:
	var box: BoxContainer = UI.hbox(10) if compact else UI.vbox(4)
	box.name = "Missing_" + m
	var row := UI.hbox(6)
	row.add_child(_material_pic(m, 22))
	row.add_child(_text(_more_needed(m, n), 16, UI.DIM, 90))
	var from := UI.hbox(8)
	from.name = "Source"
	var site := _material_pic(Materials.TABLE[m]["site"], 44)
	site.name = "Site"
	from.add_child(site)
	var l := _text("From the %s" % String(Materials.TABLE[m]["site_name"]).to_lower(), 16, UI.DIM, 80)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if compact:
		var words := UI.vbox(0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		words.add_child(row)
		l.size_flags_vertical = Control.SIZE_FILL
		words.add_child(l)
		from.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		from.add_child(words)
		box.add_child(from)
	else:
		from.add_child(l)
		box.add_child(row)
		box.add_child(from)
	# On a card the purchase takes the card's whole width, so "Tap again"
	# fits in it. On one row it keeps the width that "Tap again" needs.
	if Materials.market_open(Game.state):
		var cost := n * int(Materials.MARKET[m])
		var buy := _spend_button("Buy %d" % n, {"gold": cost}, func(): request_trade(m, n, building, after),
			func(): return Forecast.reserve_used(Game.state, cost) > 0)
		buy.name = "Trade_" + m
		buy.disabled = int(Game.state["gold"]) < cost
		if compact:
			buy.custom_minimum_size.x = 220
			buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(buy)
	return box

## "1 more timber needed".
static func _more_needed(m: String, n: int) -> String:
	return Materials.more_needed_text(m, n)

## A picture from ResourceArt at `px` square.
static func _material_pic(key: String, px: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = ResourceArt.texture(key)
	pic.custom_minimum_size = Vector2(px, px)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pic

## Buys `n` of material `m` at the market for the card of `building`. If the
## price would dip into the reserve, asks once with the exact amounts, as a
## build or a hire does. If the player keeps the reserve, `after` runs, such
## as the closer look that the question replaced.
func request_trade(m: String, n: int, building: String, after := Callable()) -> void:
	var cost := n * int(Materials.MARKET[m])
	if Forecast.reserve_used(Game.state, cost) <= 0:
		_trade(m, n, building, after)
		return
	_confirm("Use your reserve?", Forecast.trade_question(Game.state, m, n), "Buy anyway",
		func(): _trade(m, n, building, after), after)

## Buys `n` of material `m` at the market for the card of `building`, which
## keeps its place in the list. `after` runs last, if it is valid, such as
## the closer look that opens again with the new stock.
func _trade(m: String, n: int, building: String, after := Callable()) -> void:
	var bought := 0
	for i in n:
		if Town.trade(Game.state, m):
			bought += 1
	if bought > 0:
		Game.save()
		Game.changed.emit()
	_refresh_in_place(func(): return _cards.get(building))
	if after.is_valid():
		after.call()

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

## Frames a building's card in gold on the Buildings page and scrolls the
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

## Frames the card of building `key` in gold, or no card for "". On the
## steward page, where the painting is in view, a ring also pulses round the
## building in the painting, such as behind its closer look. A full page
## covers the painting, so there the painting gets no ring.
func _set_focus(key: String) -> void:
	_focus = key
	vista.set_focus(key if page == "steward" else "")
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
## the Build button. Over the steward page, the building is ringed in the
## painting behind it (`_set_focus`). Build is
## greyed for a moment after the look opens, so the second tap of a double
## tap cannot build. `back` runs when Back or Close leaves the look.
func open_building(key: String, back := Callable()) -> void:
	_close_dialog()
	_set_focus(key)
	var town: Dictionary = Game.state["town"]
	var b: Dictionary = Town.BUILDINGS[key]
	var gold := int(Game.state["gold"])
	var look := Info.state(Game.state, key)
	var opened := Time.get_ticks_msec()
	var again := func(): open_building(key, back)
	var wide := minf(1000.0, size.x - 64.0)
	var pw := clampf(wide * 0.46, 360.0, 460.0)
	var row := UI.hbox(20)
	row.custom_minimum_size.x = wide - 36.0
	var pic := Info.picture(key, look, pw, roundf(pw / 1.5))
	if Forecast.marked_next(Game.state) == key:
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
		"locked": status = "Build the %s it needs first. Then it costs %s." % ["buildings" if missing.size() > 1 else "building", Materials.price_text(Town.price(key))]
		"short":
			var short := Materials.shortfall(Game.state, Town.price(key), false)
			var lack: Array[String] = []
			for k in short:
				lack.append(Materials.amount_text(k, int(short[k])) if k != "gold" else "%d gold" % int(short[k]))
			status = "It costs %s. You need %s more." % [Materials.price_text(Town.price(key)), " and ".join(lack)]
		"ready": status = "It costs %s. You have %d gold." % [Materials.price_text(Town.price(key)), gold]
	if order.has(key) and look != "built":
		var step := 0
		for k in order:
			if not town["built"].has(k):
				step += 1
			if k == key:
				break
		status += " Step %d of the %s plan." % [step, Town.PLANS[town["plan"]]["name"]]
	col.add_child(_text(status, 17, UI.GREEN if look == "built" else UI.DIM, 300))
	if look == "short":
		var short := Materials.shortfall(Game.state, Town.price(key), false)
		# A purchase here opens the look again, so it shows the new stock.
		for m in Materials.materials_of(short):
			col.add_child(_missing_material(m, int(short[m]), key, again, true))
	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Close", _dismiss, 140))
	if look in ["ready", "short"]:
		var build := _build_button(Town.price(key), func():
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

## Builds and frames the new building's card. The list stays where it was,
## and the building's card says Built in its place.
func _build(key: String) -> void:
	if Town.build(Game.state, key, false):
		_built_at = Time.get_ticks_msec()
		Sound.sfx("build")
		Game.save()
		Game.changed.emit()
	_refresh_in_place(func(): return _cards.get(key))
	# Only the Buildings page has the card to frame.
	_set_focus(key if page == "buildings" else "")

## Builds the open page again and keeps the list where it was. When `find`
## returns a control, before and after, that control keeps its place on the
## screen, so the card the player just used stays under the finger.
func _refresh_in_place(find := Callable()) -> void:
	var at := _scroll.scroll_vertical if _scroll != null else 0
	var y0 := NAN
	if find.is_valid():
		var c = find.call()
		if is_instance_valid(c) and c is Control and c.is_inside_tree():
			y0 = c.global_position.y
	_refresh()
	if _scroll == null or not is_inside_tree():
		return
	var sc := _scroll
	for i in range(3):
		_sort_now(_panel)
	_place_scroll(sc, at, y0, find)
	# Wrapped labels settle their height a frame later.
	for i in range(2):
		await get_tree().process_frame
	if is_instance_valid(sc) and sc == _scroll:
		_place_scroll(sc, at, y0, find)

func _place_scroll(sc: ScrollContainer, at: int, y0: float, find: Callable) -> void:
	if not is_nan(y0):
		var c = find.call()
		if is_instance_valid(c) and c is Control and sc.is_ancestor_of(c):
			sc.scroll_vertical += roundi(c.global_position.y - y0)
			return
	sc.scroll_vertical = at

# --- Troops --------------------------------------------------------------

const TroopsInfo := preload("res://ui/town_troops_info.gd")

## When the last hire or send ran. The list is built again after each, so
## another troops button can appear under the finger. A tap on a troops
## button this soon is part of the first tap and does nothing.
var _troops_at := -BUILD_REPEAT_MS
## The card width the troops list was built for.
var _troops_width := 0.0
## The size of a troop picture on the army card: a touch target.
const ARMY_TILE := 56.0
## The width of the send controls at the right end of the garrison strip.
const SEND_CONTROLS := 500.0
## The narrowest picture of a dwelling on a locked troop card.
const NEEDS_PICTURE_MIN := 42.0
## The lowest picture on a troop card. `_fit_recruits` keeps the pictures at
## least this high when it makes the first row of cards fit the list.
const TROOP_PICTURE_MIN := 60.0

## The Troops tab. The recruits come first: one card for each kind the town
## can raise, in the order of the dwellings, all in one row. When the tab
## opens, each card of that row shows whole with its Hire button
## (`_fit_recruits`). The card that hires every kind follows, and then the
## hero's army. The troops in Saltmere and the controls that send them sit in
## the garrison strip under the page (`_send_controls`).
func _fill_troops(v: VBoxContainer, town: Dictionary) -> void:
	if not resized.is_connected(_troops_resized):
		resized.connect(_troops_resized)
	_troops_width = _troop_card_width()
	var st: Dictionary = Game.state
	var safe := Forecast.hire_preview(st, true)
	var all := Forecast.hire_preview(st, false)
	v.add_child(_troops_recruits_head())
	var kinds := TroopsInfo.kinds()
	_card_rows(v, kinds, _troop_columns(), func(t: String, w: float, _wide: bool) -> Control:
		return _troop_card(t, town, w), "Recruits")
	if not all["bought"].is_empty():
		v.add_child(_troops_hire_card(safe, all, false))
	v.add_child(_troops_army_card(town))

## Frames left before `_fit_recruits` runs, and the tree whose frames count.
var _fit_frames := 0
var _fit_tree: SceneTree

## Fits the first row of troop cards to the list (`_fit_recruits`) two frames
## from now, once wrapped labels know their height. A signal, not an await,
## waits for the frames, so a screen freed in the meantime leaves nothing
## behind.
func _fit_recruits_soon() -> void:
	if not is_inside_tree():
		return
	_fit_frames = 2
	_fit_tree = get_tree()
	if not _fit_tree.process_frame.is_connected(_fit_tick):
		_fit_tree.process_frame.connect(_fit_tick)

func _fit_tick() -> void:
	_fit_frames -= 1
	if _fit_frames > 0 and is_inside_tree():
		return
	_fit_tree.process_frame.disconnect(_fit_tick)
	if is_inside_tree():
		_fit_recruits()

## Gives the pictures of the troop cards the height that lets the first row
## of cards fit the list from its top to the bottom of the view, at most the
## height the card was built with (`natural_h`). Each card then shows whole
## with its Hire button before any scroll. The same room gives the same
## height, so it can run after every layout.
func _fit_recruits() -> void:
	if page != "troops" or _scroll == null or _scroll.size.y <= 0.0:
		return
	var grid := _scroll.find_child("Recruits", true, false) as GridContainer
	if grid == null or grid.get_child_count() == 0:
		return
	var top := grid.global_position.y - _scroll.global_position.y + _scroll.scroll_vertical
	var room := floorf(_scroll.size.y - top)
	# The row's height without its pictures: the words, the button, the gaps.
	var rest := 0.0
	var pics: Array[Control] = []
	for i in range(grid.get_child_count()):
		var card := grid.get_child(i) as Control
		var pic := card.find_child("Troop_*", true, false) as Control
		if pic == null:
			continue
		pics.append(pic)
		if i < grid.columns:
			rest = maxf(rest, card.size.y - pic.size.y)
	for pic in pics:
		var natural: float = pic.get_meta("natural_h", pic.custom_minimum_size.y)
		pic.set_meta("natural_h", natural)
		var h := clampf(room - rest, TROOP_PICTURE_MIN, natural)
		if absf(pic.custom_minimum_size.y - h) > 0.5:
			pic.custom_minimum_size.y = h

## The kinds with at least one troop. A garrison keeps a kind at zero after
## every troop of it left.
static func _troops_present(counts: Dictionary) -> Dictionary:
	var out := {}
	for t in counts:
		if int(counts[t]) > 0:
			out[t] = int(counts[t])
	return out

## A screen of another width builds the troops list again, so the cards fit.
func _troops_resized() -> void:
	if page == "troops" and _scroll != null and absf(_troop_card_width() - _troops_width) > 0.5:
		_refresh.call_deferred()

## The troop cards share one row: one card for each kind, while each card
## stays at least TROOP_MIN wide.
func _troop_columns() -> int:
	return mini(TroopsInfo.kinds().size(), _columns(TROOP_MIN))

func _troop_card_width() -> float:
	return _column_width(_troop_columns())

## The day new recruits arrive, or -1 if not within a week.
func _troops_week_day() -> int:
	for e in Forecast.days(Game.state, 7):
		if e["week"]:
			return int(e["day"])
	return -1

## "Recruits", the hint that a picture opens a closer look and, on the
## right, when the next recruits arrive, on one line.
func _troops_recruits_head() -> Control:
	var row := _caption_with_hint("Recruits")
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	var day := _troops_week_day()
	if day > 0:
		var n := day - int(Game.state["day"])
		var when := "tomorrow" if n == 1 else "on day %d" % day
		var fact := _icon_fact("growth", "New recruits %s" % when, UI.GREEN)
		fact.name = "NextWeek"
		row.add_child(fact)
	return row

## A card for one kind of troop: the creature in front of its dwelling, its
## name, the price and the weekly growth as icons with numbers, one short
## line, and its state. A kind that is waiting has a Hire button with the
## total. A kind the gold cannot buy shows the gold still missing, and a kind
## the stock cannot buy shows each material still missing. An empty
## dwelling shows when new recruits come. A kind whose dwelling is not built
## shows that dwelling's picture and name, and a tap there opens its look.
## A tap on the picture or the name opens the creature's strengths.
func _troop_card(t: String, town: Dictionary, w: float) -> PanelContainer:
	var st: Dictionary = Game.state
	var info := Creatures.t(t)
	var look := TroopsInfo.state(st, t)
	var dw := TroopsInfo.dwelling(t)
	var waiting := int(town["pool"].get(t, 0))
	var col := UI.vbox(6)
	# A little flatter than a building's picture, so the card's name shows
	# under the send card and the hire card.
	var pic := TroopsInfo.picture(t, look, w - 20.0, minf(roundf((w - 20.0) / TROOP_SHAPE), roundf((_troops_width - 20.0) / TROOP_SHAPE)))
	pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if look != "locked":
		pic.ribbon = "%d ready" % waiting
	var look_closer := _troops_tap(func(): open_unit(t))
	pic.tapped.connect(func(_k): look_closer.call())
	col.add_child(pic)
	var n := UI.label(info["name"], 20, UI.GOLD if look in ["ready", "reserve"] else UI.INK)
	UI.make_wrapping(n, 100)
	n.name = "Name"
	_tappable(n, look_closer)
	col.add_child(n)
	col.add_child(_troop_facts(t, town))
	col.add_child(_text(TroopsInfo.line(t), 16, UI.DIM, 100))
	match look:
		"locked":
			col.add_child(_troops_needs_chip(dw, w - 20.0))
		"none":
			var day := _troops_week_day()
			var fact := _icon_fact("growth", "Next on day %d" % day if day > 0 else "Next week", UI.DIM)
			fact.name = "NextOn"
			fact.custom_minimum_size.y = UI.TOUCH
			col.add_child(fact)
		_:
			var count := TroopsInfo.hire_count(st, t)
			var b := _troops_button("Hire %d" % count, Materials.times(Creatures.price(t), count), func(): open_hire_picker(t, count))
			b.name = "Hire_" + t
			var short := Materials.shortfall(st, Creatures.price(t), false)
			b.disabled = look == "short"
			col.add_child(b)
			if look == "short":
				if short.has("gold"):
					col.add_child(_missing_gold(int(short["gold"])))
				for m in Materials.materials_of(short):
					col.add_child(_troops_missing_material(m, int(short[m])))
	if _last_hire.has(t):
		var hired := _icon_fact("house", "%d hired, in Saltmere" % int(_last_hire[t]), UI.GREEN)
		hired.name = "Hired"
		col.add_child(hired)
	var card := _troops_card_panel(col, w, false)
	card.set_meta("troop", t)
	if dw != "":
		card.set_meta("building", dw)
	return card

## A material that a troop card lacks, as one row as tall as a button: its
## picture and how many more are needed. A tap anywhere on it opens the panel
## of gold and materials, which names the site that sends it and holds the
## market. The row stays one line, so the card keeps its Hire button in view.
## The type size of that row: as large as the other lines a phone player
## must read on the card.
const TROOP_LACK_PX := 18

func _troops_missing_material(m: String, n: int) -> Control:
	var row := UI.hbox(8)
	row.name = "Missing_" + m
	row.custom_minimum_size.y = UI.TOUCH
	row.add_child(_material_pic(m, 30))
	var l := _text(_more_needed(m, n), TROOP_LACK_PX, UI.DIM, 90)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_tappable(row, _troops_tap(open_stock))
	return row

## "Needs the" with the dwelling's small picture and name, as tall as a
## button and in the words of the Buildings tab. A tap anywhere on it opens
## the dwelling's closer look, where it can be built. The words stay on one
## line in `room`, the card's inner width: on a narrow card the picture gives
## up width first, and then the type gets smaller.
func _troops_needs_chip(dw: String, room: float) -> Control:
	var row := UI.hbox(8)
	row.name = "Needs"
	row.custom_minimum_size.y = UI.TOUCH
	var words := "Needs the %s" % Town.BUILDINGS[dw]["name"]
	var l := _text(words, 16, UI.INK, 90)
	var font := l.get_theme_font("font")
	var px := 16
	# Two pixels spare, so rounding never wraps the last word.
	var text_w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 2.0
	var pic_w := clampf(room - 8.0 - text_w, NEEDS_PICTURE_MIN, 54.0)
	while px > 14 and pic_w + 8.0 + text_w > room:
		px -= 1
		text_w = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 2.0
	l.add_theme_font_size_override("font_size", px)
	var pic := Info.picture(dw, "plain", roundf(pic_w), roundf(pic_w * 2.0 / 3.0))
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var open := _troops_tap(func(): open_building(dw))
	pic.tapped.connect(func(_k): open.call())
	row.add_child(pic)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_tappable(row, open)
	return row

## The price of one and the recruits each week, as icons with numbers. The
## weekly growth is green, as at a working dwelling, only once the dwelling
## stands. Before that it is grey, with a grey sheaf.
func _troop_facts(t: String, town: Dictionary) -> Control:
	var facts := HFlowContainer.new()
	facts.name = "Facts"
	facts.add_theme_constant_override("h_separation", 16)
	facts.add_theme_constant_override("v_separation", 4)
	facts.add_child(_icon_fact("coin", "%d each" % int(Creatures.t(t)["cost"]), UI.GOLD))
	var needs := Materials.materials_of(Creatures.price(t))
	for m in needs:
		var fact := _material_fact(m, "%d each" % int(needs[m]), UI.INK)
		fact.name = "Needs_" + m
		facts.add_child(fact)
	var g := TroopsInfo.growth(town, t)
	var built: bool = town["built"].has(TroopsInfo.dwelling(t))
	var grow := _icon_fact("growth", "+%d a week" % g, UI.GREEN if g > 0 and built else UI.DIM)
	grow.name = "Growth"
	if not built:
		grow.get_child(0).modulate = Color(0.55, 0.55, 0.55)
	facts.add_child(grow)
	return facts

## True just after a hire or a send. The list was built again under the
## finger, so a tap now is the second tap of a double tap and does nothing.
func _troops_soon() -> bool:
	return Time.get_ticks_msec() - _troops_at < BUILD_REPEAT_MS

## Runs `cb` for a tap on the troops list, unless the tap comes just after a
## hire or a send.
func _troops_tap(cb: Callable) -> Callable:
	return func():
		if not _troops_soon():
			cb.call()

## A button with a coin after its price, such as "Hire 8 · 480", and the
## materials of `price` after the coin. It ignores a tap that comes just
## after a hire or a send.
func _troops_button(verb: String, price: Dictionary, cb: Callable) -> Button:
	var b := UI.button("", _troops_tap(cb))
	_show_price(b, verb, price)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

## The frame of a troops card, with the colours of a building card. `glow`
## marks the action the player most likely wants next.
func _troops_card_panel(child: Control, w: float, glow: bool) -> PanelContainer:
	var card := PanelContainer.new()
	var box := UI.panel_box(Color(0.1, 0.12, 0.2, 0.92))
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	box.shadow_size = 4
	if glow:
		box.border_color = UI.GOLD
		box.set_border_width_all(2)
		box.shadow_color = Color(1.0, 0.74, 0.3, 0.5)
		box.shadow_size = 10
	card.add_theme_stylebox_override("panel", box)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.x = w
	card.set_meta("glow", glow)
	card.add_child(child)
	return card

func _troops_title(text: String) -> Label:
	var l := UI.label(text, 20, UI.GOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

## The wide card that hires every kind at once. Its first row spends only the
## gold above the reserve, as Hester would. When all the gold buys more, a
## second row buys that and carries the reserve badge. Each row shows the
## troops it hires as pictures with counts, and its button says how many it
## hires and for how much gold, such as "Hire 3 · 180".
func _troops_hire_card(safe: Dictionary, all: Dictionary, glow: bool) -> PanelContainer:
	var col := UI.vbox(10)
	col.add_child(_troops_title("Hire every kind"))
	var same := int(all["cost"]) == int(safe["cost"])
	if not safe["bought"].is_empty():
		var what := "%s %d" % ["Hire all" if same else "Hire", _troops_total(safe["bought"])]
		var row := _troops_hire_row(safe["bought"], what, int(safe["cost"]), false, func(): request_hire(true))
		row.name = "KeepReserve"
		col.add_child(row)
	if not same:
		var row := _troops_hire_row(all["bought"], "Hire all %d" % _troops_total(all["bought"]), int(all["cost"]), true, func(): request_hire(false))
		row.name = "UseReserve"
		col.add_child(row)
	var card := _troops_card_panel(col, _list_width(), glow)
	card.name = "HireAll"
	return card

## The whole price of the troops in `counts`: gold and materials.
static func _hire_price(counts: Dictionary) -> Dictionary:
	var out := {}
	for t in counts:
		var p := Materials.times(Creatures.price(t), int(counts[t]))
		for k in p:
			out[k] = int(out.get(k, 0)) + int(p[k])
	return out

## How many troops `counts` holds in all.
static func _troops_total(counts: Dictionary) -> int:
	var n := 0
	for t in counts:
		n += int(counts[t])
	return n

func _troops_hire_row(counts: Dictionary, what: String, cost: int, reserve: bool, cb: Callable) -> HBoxContainer:
	var row := UI.hbox(10)
	var tiles := _troops_tiles(counts, 56)
	tiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tiles)
	if reserve:
		var badge := _troops_reserve_badge()
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(badge)
	var b := _spend_button(what, _hire_price(counts), cb,
		func(): return Forecast.reserve_used(Game.state, cost) > 0, _troops_soon)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size.x = 170
	row.add_child(b)
	return row

## A coin and "Uses reserve" in a gold-edged chip, like the tag on a picture.
func _troops_reserve_badge() -> Control:
	var row := UI.hbox(6)
	row.add_child(TownIcon.new("coin", 20))
	var l := UI.label("Uses reserve", 16, UI.GOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	var chip := PanelContainer.new()
	chip.name = "ReserveBadge"
	var box := UI.panel_box(Color(0.06, 0.08, 0.14, 0.95))
	box.border_color = UI.GOLD
	box.set_border_width_all(2)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", box)
	chip.add_child(row)
	return chip

## Troops as pictures with counts. `badges` puts a green note such as "+3" on
## a kind. A kind in `badges` but not in `counts` shows as a new picture. A
## tap on a picture opens its strengths.
func _troops_tiles(counts: Dictionary, px: float, badges := {}) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	var kinds: Array = counts.keys()
	for t in badges:
		if not t in kinds:
			kinds.append(t)
	kinds.sort_custom(func(a, b): return Creatures.t(a)["tier"] < Creatures.t(b)["tier"])
	for t in kinds:
		var n := int(counts.get(t, 0))
		var tile := UnitTile.new(t, n, px)
		if n == 0:
			tile.band_text = "new"
		if badges.has(t):
			tile.badge = "+%d" % int(badges[t])
		var look_closer := _troops_tap(func(): open_unit(t, n if n > 0 else -1))
		tile.tapped.connect(func(_k): look_closer.call())
		flow.add_child(tile)
	return flow

## The send controls at the right end of the garrison strip on the Troops
## tab: Keep in town and its three shares after a house on one row, then the
## Send button and the Auto-send switch after an arrow. The Send button names what it sends, such as "Send 26
## to Wren", and is the only place that shows a send before it happens. When
## nobody can leave, it is off and says why in a few words. Just after a send,
## a green chip in its place says how many joined, and the strip shows who
## stayed.
func _send_controls(town: Dictionary) -> Control:
	var box := UI.vbox(4)
	box.name = "SendControls"
	box.custom_minimum_size.x = SEND_CONTROLS
	box.add_child(_troops_keep_row(town))
	var act := UI.hbox(8)
	var arrow := TownIcon.new("send", 26)
	arrow.name = "Arrow"
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act.add_child(arrow)
	var send: Control
	if _last_sent.is_empty():
		send = _troops_send_button(_send_preview()["moved"])
	else:
		send = _joined_chip(_last_sent["moved"])
	send.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.add_child(send)
	act.add_child(_troops_auto_switch())
	box.add_child(act)
	return box

## The words on the Send button: what a send moves now, such as "Send 26 to
## Wren", or in a few words why nobody can leave.
func send_text(moved: Dictionary) -> String:
	var town: Dictionary = Game.state["town"]
	var hero: String = Game.state["hero"]["name"]
	if _troops_present(town["garrison"]).is_empty():
		return "No troops to send"
	if not (at_town or at_post):
		return "%s is away" % hero
	if moved.is_empty():
		return "Keep in town holds them" if Town.reinforcements(town).is_empty() else "The army is full"
	return "Send %d to %s" % [_troops_total(moved), hero]

## A green chip in the place of the Send button just after a send: a tick
## and how many joined, such as "26 joined Wren".
func _joined_chip(moved: Dictionary) -> Control:
	var row := UI.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var tick := TownIcon.new("done", 24)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tick)
	var l := UI.label("%d joined %s" % [_troops_total(moved), Game.state["hero"]["name"]], 18, UI.GREEN)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	var chip := PanelContainer.new()
	chip.name = "Joined"
	chip.custom_minimum_size.y = UI.TOUCH
	var box := UI.panel_box(Color(0.08, 0.16, 0.1, 0.95))
	box.border_color = UI.GREEN
	box.set_border_width_all(2)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", box)
	chip.add_child(row)
	return chip

## The hero's army on the Troops tab: her groups as pictures with their counts
## now. Just after a send, each group that gained carries a green "+N". One
## short line under the pictures names who joined, why nobody can leave, who
## was just hired, or else what Auto-send does.
func _troops_army_card(town: Dictionary) -> PanelContainer:
	var col := UI.vbox(8)
	var now: Array = Game.state["army"]
	col.add_child(_troops_army_row(now if _last_sent.is_empty() else _last_sent["before"], now))
	var note := troops_note(town, _send_preview()["moved"], at_town or at_post)
	var tone := UI.DIM if note == auto_send_text(town.get("auto_send", false)) else UI.INK
	if not _last_sent.is_empty():
		tone = UI.GREEN
	var line := _text(note, 16, tone, 100)
	line.name = "Note"
	col.add_child(line)
	var card := _troops_card_panel(col, _list_width(), false)
	card.name = "ArmyCard"
	return card

## The hero's army as pictures with counts, in the order of its groups, under
## "With" and her name. Each group that gained troops from `before` to `after`
## carries a green note with the number. Just after a send, `before` is the
## army before it and `after` the army now, as the map's "Joined the army"
## card shows it. Otherwise both are the army now, so no group has a note.
func _troops_army_row(before: Array, after: Array) -> Control:
	var box := UI.vbox(4)
	box.add_child(_caption("With %s" % Game.state["hero"]["name"]))
	var flow := HFlowContainer.new()
	flow.name = "Army"
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for i in range(after.size()):
		var t: String = after[i]["type"]
		var n := int(after[i]["count"])
		var was := int(before[i]["count"]) if i < before.size() else 0
		var tile := UnitTile.new(t, n, ARMY_TILE)
		if n - was > 0:
			tile.badge = "+%d" % (n - was)
		var look_closer := _troops_tap(func(): open_unit(t, n))
		tile.tapped.connect(func(_k): look_closer.call())
		flow.add_child(tile)
	if flow.get_child_count() == 0:
		box.add_child(_text("Nobody", 17, UI.DIM))
		flow.free()
	else:
		box.add_child(flow)
	return box

## "Keep in town" and its three shares, after a house.
func _troops_keep_row(town: Dictionary) -> Control:
	var row := UI.hbox(8)
	var house := TownIcon.new("house", 26)
	house.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(house)
	var kl := UI.label("Keep in town", 18, UI.DIM)
	kl.autowrap_mode = TextServer.AUTOWRAP_OFF
	kl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(kl)
	var chips := UI.hbox(6)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in KEEP_NAMES:
		var key: String = k
		var b := UI.button(KEEP_NAMES[k], _troops_tap(func(): _troops_change("keep", key)))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		_select(b, town["keep"] == key)
		chips.add_child(b)
	row.add_child(chips)
	return row

## The Auto-send switch. It shares its setting with the steward page.
func _troops_auto_switch() -> Button:
	var on: bool = Game.state["town"].get("auto_send", false)
	var b := UI.button("Auto-send: %s" % ("On" if on else "Off"), _troops_tap(func(): _troops_change("auto_send", not on)), 174)
	b.add_theme_font_size_override("font_size", 18)
	_select(b, on)
	return b

## Saves a town setting and builds the page again at the same scroll, so the
## next tap on the same spot lands on the same switch.
func _troops_change(key: String, value) -> void:
	var at := _scroll.scroll_vertical if _scroll != null else 0
	_last_sent = {}
	Game.state["town"][key] = value
	Game.save()
	Game.changed.emit()
	_refresh()
	if at > 0 and _scroll != null and is_inside_tree():
		var sc := _scroll
		for i in range(2):
			await get_tree().process_frame
		if is_instance_valid(sc) and sc == _scroll:
			sc.scroll_vertical = at

## The one line on the army card. It names who joined just after a send, why
## troops cannot leave, or who was just hired, or else what Auto-send does.
func troops_note(town: Dictionary, moved: Dictionary, can_send: bool) -> String:
	if not _last_sent.is_empty():
		return joined_text(_last_sent["moved"])
	var waiting := _troops_present(town["garrison"])
	var spare := Town.reinforcements(town)
	if not waiting.is_empty() and not can_send:
		return away_text(town.get("auto_send", false))
	if moved.size() < spare.size():
		return "The army has 7 groups. New kinds stay here."
	if not waiting.is_empty() and moved.is_empty():
		return "Keep in town holds them here."
	if not _last_hire.is_empty():
		if town.get("auto_send", false):
			return "Auto-send takes them as you pass Saltmere or a signal post."
		return "%s wait here for you." % _cap_first(_troop_list(_last_hire))
	return auto_send_text(town.get("auto_send", false))

## The green line on the army card after a send. It names up to two kinds, in
## the order of the army's pictures above it. More kinds get a head count, so
## the line stays on one line, and the pictures carry each kind's "+N".
func joined_text(moved: Dictionary) -> String:
	if moved.size() > 2:
		return "Joined the army: %d troops." % _troops_total(moved)
	var ordered := {}
	for g in Game.state["army"]:
		if moved.has(g["type"]):
			ordered[g["type"]] = moved[g["type"]]
	for t in moved:
		if not ordered.has(t):
			ordered[t] = moved[t]
	return "Joined the army: %s." % _troop_list(ordered)

## The two lines on the army card when the hero is away: where she must stand
## to send the troops, and that they wait. With Auto-send off, the
## second line says that Auto-send can take them on the way.
static func away_text(auto_send: bool) -> String:
	var who: String = Game.state["hero"]["name"]
	return "%s must stand at Saltmere's gate or a signal post.\n%s" % [who,
		"They wait here. Auto-send takes them on the way." if auto_send else "They wait here. Auto-send can take them on the way."]

static func _cap_first(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)

## What Auto-send does, for the setting it has now.
static func auto_send_text(on: bool) -> String:
	if on:
		return "On: they join near Saltmere or a signal post, and after a defeat."
	return "Off: troops wait here until you send them."

## Who joins the army if the player sends troops now, who stays, and the
## army afterwards, from the rules on a copy of the save.
## Returns {moved: {type: count}, stays: {type: count}, army: [group, ...]}.
func _send_preview() -> Dictionary:
	var town: Dictionary = Game.state["town"]
	var sim: Dictionary = Game.state.duplicate(true)
	var moved := Town.call_reinforcements(sim)
	var stays := {}
	for t in town["garrison"]:
		var n := int(town["garrison"][t]) - int(moved.get(t, 0))
		if n > 0:
			stays[t] = n
	return {"moved": moved, "stays": stays, "army": sim["army"]}

## Sends troops to the hero. Its words come from `send_text`. It waits a
## moment when it appears just after a hire, so the second tap of a double
## tap cannot send.
func _troops_send_button(moved: Dictionary) -> Button:
	var b := UI.button(send_text(moved), _troops_tap(call_troops))
	b.name = "Send"
	b.add_theme_font_size_override("font_size", 18)
	b.disabled = moved.is_empty() or not (at_town or at_post)
	var left := BUILD_REPEAT_MS - (Time.get_ticks_msec() - _troops_at)
	if not b.disabled and left > 0 and is_inside_tree():
		b.disabled = true
		# The connection ends by itself if the page is built again first.
		get_tree().create_timer(left / 1000.0).timeout.connect(b.set.bind("disabled", false))
	return b

## A short fact, with an icon in front when `kind` names one.
func _icon_fact(kind: String, text: String, color: Color) -> Control:
	var row := UI.hbox(5)
	if kind != "":
		row.add_child(TownIcon.new(kind, 22))
	var l := UI.label(text, 17, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	return row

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

## A creature's picture and strengths. The picture is the large one of the
## troops cards, with the group's count when the player tapped a group. The
## strengths sit beside it as icons with numbers.
## `count` is the size of that group, or -1 for the kind alone. Close and
## Android Back close it and then run `back`, if given.
func open_unit(t: String, count := -1, back := Callable()) -> void:
	_close_dialog()
	var info := Creatures.t(t)
	var wide := minf(760.0, size.x - 64.0)
	var col := UI.vbox(14)
	col.custom_minimum_size = Vector2(wide, 0)
	var head := UI.hbox(20)
	var pw := clampf(wide * 0.42, 240.0, 320.0)
	var pic := TroopsInfo.picture(t, "plain", pw, roundf(pw * 0.78))
	if count > 0:
		pic.ribbon = str(count)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(pic)
	var who := UI.vbox(8)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(UI.label(Creatures.group_text(t, count) if count > 0 else String(info["name"]), 28, UI.GOLD))
	if int(info["cost"]) > 0:
		who.add_child(_icon_fact("coin", "%d gold each" % int(info["cost"]), UI.GOLD))
	# A blurb names a creature's traits in short, so it shows only when no
	# trait line says the same, as on the hero sheet.
	if info["traits"].is_empty():
		who.add_child(_text(info["blurb"], 18, UI.INK, 200))
	for tr in info["traits"]:
		if HeroSheet.TRAITS.has(tr):
			who.add_child(_text(HeroSheet.TRAITS[tr], 17, UI.BLUE, 200))
	who.add_child(stat_grid(t))
	head.add_child(who)
	col.add_child(head)
	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Close", _dismiss, 160))
	col.add_child(buttons)
	_dialog = UI.overlay(UI.panel(col), 0.55)
	_dialog.name = "UnitLook"
	_dialog.set_meta("look", "UnitLook")
	_dialog_back = back
	add_child(_dialog)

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

## Saves after a manual hire and keeps the hired troops in the garrison. The
## garrison strip marks the hired troops with a green "+N", and each hired
## kind's card says how many were hired. The list stays where it was. After a
## hire of one kind, that kind's card stays under the finger.
func _after_hire(got: Dictionary, kind := "") -> void:
	if not got.is_empty():
		Sound.sfx("build")
		_last_hire = got
		_last_sent = {}
		_troops_at = Time.get_ticks_msec()
	Game.save()
	Game.changed.emit()
	_refresh_in_place(func(): return _troop_card_node(kind) if kind != "" else null)

## The card of troop kind `t` on the Troops page, or null.
func _troop_card_node(t: String) -> Control:
	if _scroll == null:
		return null
	for c in _scroll.find_children("*", "PanelContainer", true, false):
		if c.get_meta("troop", "") == t:
			return c
	return null

## Sends the troops to the hero. A green chip in the strip says how many
## joined, and the strip shows who stayed. The army card shows the army with
## the troops that joined, and one green line names them.
func call_troops() -> void:
	if not (at_town or at_post):
		return
	var before: Array = Game.state["army"].duplicate(true)
	var moved := Town.call_reinforcements(Game.state)
	if not moved.is_empty():
		Sound.sfx("pickup")
		_troops_at = Time.get_ticks_msec()
		_last_sent = {"moved": moved, "before": before}
	_last_hire = {}
	Game.save()
	Game.changed.emit()
	_refresh_in_place()

# --- Quantity picker -----------------------------------------------------

## Opens the picker for one kind of troop. It starts at `count`, kept between
## one and what the gold buys. Without a count it starts at one, or zero when
## the player cannot afford one.
func open_hire_picker(t: String, count := -1) -> void:
	picker_type = t
	var most := Forecast.hire_max(Game.state, t)
	picker_count = mini(1, most) if count < 0 else clampi(count, mini(1, most), most)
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
	var pic := TroopsInfo.picture(t, "plain", 150, 104)
	pic.ribbon = "%d ready" % pool
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(pic)
	var who := UI.vbox(6)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(UI.label("Hire %s" % _plural(t), 26, UI.GOLD))
	var facts := HFlowContainer.new()
	facts.add_theme_constant_override("h_separation", 16)
	facts.add_child(_icon_fact("coin", "%d each" % each, UI.GOLD))
	var needs := Materials.materials_of(Creatures.price(t))
	for m in needs:
		facts.add_child(_material_fact(m, "%d each · you have %d" % [int(needs[m]), Materials.have(st, m)], UI.INK))
	facts.add_child(_icon_fact("", "You have %d gold" % gold, UI.DIM))
	who.add_child(facts)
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

	col.add_child(_text("Price: %s  ·  Gold left: %d" % [Materials.price_text(Materials.times(Creatures.price(t), n)), gold - cost], 19, UI.INK, 300))
	var reserve := int(st["town"]["reserve"])
	# A material can stop the count before the gold does.
	var by_gold := mini(pool, gold / maxi(1, each))
	if most < pool and most < by_gold and not needs.is_empty():
		var m: String = needs.keys()[0]
		col.add_child(_text("Your %s pays for %d of the %d." % [Materials.TABLE[m]["many"], most, pool], 17, UI.DIM, 300))
	elif used > 0:
		col.add_child(_text("This uses %d gold of your %d reserve. You confirm before you pay." % [used, reserve], 17, UI.GOLD, 300))
	elif most < pool:
		col.add_child(_text("Your gold pays for %d of the %d. Your %d reserve stays whole at this number." % [most, pool, reserve], 17, UI.DIM, 300))
	else:
		col.add_child(_text("Your %d reserve stays whole." % reserve, 17, UI.DIM, 300))

	var buttons := UI.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(UI.button("Cancel", func(): _close_dialog(), 160))
	var ok := UI.button("", func(): request_hire_some(t, picker_count), 240)
	_show_price(ok, "Hire %d" % n, Materials.times(Creatures.price(t), n), true)
	ok.disabled = n <= 0
	buttons.add_child(ok)
	col.add_child(buttons)
	_dialog = UI.overlay(UI.panel(col), 0.55)
	_dialog.name = "Picker"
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
	_after_hire({t: count} if Town.hire(Game.state, t, count, respect_reserve) else {}, t)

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
	_cards_width = _card_width()
	var full := _list_width()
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
	var waiting := Progression.pending_levels(st)
	if waiting > 0:
		v.add_child(HeroCards.waiting_card(st, waiting, full, open_waiting))
	elif picks.is_empty():
		v.add_child(HeroCards.first_pick_card(st, full))
	_card_rows(v, range(picks.size()), _columns(), func(i: int, cw: float, wide: bool) -> Control:
		return _pick_card(i, cw, wide), "Picks")
	v.add_child(_caption("The army"))
	v.add_child(_army_tiles())
	var found: Array = h["artifacts"]
	if not found.is_empty():
		v.add_child(_caption("Found on the road"))
		# As with the choices, a short last row shares the list's width.
		_card_rows(v, found, _columns(), func(a: String, cw: float, _wide: bool) -> Control:
			return HeroCards.equipment_card(st, a, cw), "Equipment")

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
	# The four strengths sit beside the name, so the card stays low.
	var strengths := HeroCards.stat_grid(st, HeroCards.CARD_STATS, 4)
	strengths.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(strengths)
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

## The hero's spells as cards, laid out as the built buildings are: five or
## six to a row, a single one left over as a low card as wide as the list,
## and a short last row sharing the width. Each card has the spell's painting, its name, and
## its mana cost under the painting. A tap on one opens the spellbook at that
## spell. The Spellbook button above the cards opens it as it is, with the
## spells she can still learn.
func _spell_row() -> Control:
	var box := UI.vbox(10)
	box.name = "Spells"
	var keys: Array = Game.stats()["spells"]
	_card_rows(box, keys, _columns(SMALL_MIN), func(k: String, w: float, wide: bool) -> Control:
		return _spell_card(k, w, wide))
	return box

## One spell as a card. `wide` puts the painting on the left, as wide as
## a small card's, with the name, the mana cost and one short line beside it.
func _spell_card(key: String, w: float, wide := false) -> PanelContainer:
	var open := func(): _open_spellbook(key)
	var third := _small_width() - 20.0
	var pw := third if wide else w - 20.0
	# Every painting has at least the height of one on a small card. A wider
	# one grows taller, so that the box is never wider than the painting's own
	# shape and the painting is trimmed, never stretched.
	var pic := HeroPicture.new("spell:" + key, pw, maxf(roundf(third / 1.9), ceilf(pw / 2.2)))
	pic.name = "SpellPicture"
	pic.size_flags_horizontal = Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pic.tapped.connect(func(_k): open.call())
	# A spell whose card the player has not yet seen in the spellbook has a
	# gold mark on its painting until the book opens.
	if key in Progression.unseen_spells(Game.state):
		var mark: Control = preload("res://ui/new_mark.gd").new(34.0)
		mark.position = Vector2(8, 8)
		pic.add_child(mark)
	var words := UI.vbox(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := UI.label(Creatures.SPELLS[key]["name"], 18, UI.GOLD)
	UI.make_wrapping(n, 60)
	n.name = "Name"
	words.add_child(n)
	var mana := UI.hbox(5)
	mana.name = "Mana"
	mana.add_child(HeroCards.icon("mana", 22))
	var cost := UI.label("%d mana" % int(Creatures.SPELLS[key]["cost"]), 17, UI.BLUE)
	cost.autowrap_mode = TextServer.AUTOWRAP_OFF
	mana.add_child(cost)
	words.add_child(mana)
	var body: BoxContainer
	if wide:
		var line: String = HeroCards.PICK_LINES.get("spell:" + key, String(Creatures.SPELLS[key]["text"]).get_slice(". ", 0).trim_suffix(".") + ".")
		words.add_child(_text(line, 16, UI.DIM, 100))
		body = UI.hbox(12)
	else:
		body = UI.vbox(6)
	body.add_child(pic)
	body.add_child(words)
	var card := HeroCards.card_panel(body, w)
	card.name = "Spell_" + key
	_tappable(card, open)
	return card

## A level-up choice: its picture with the level, its name, what it gives as
## a large figure, one short line, and Swap. A tap on the card opens both
## choices of that level, as the level-up showed them. A choice that a swap
## cannot improve says so instead of Swap. A swap that gains something and
## loses nothing has a gold edge. The card is `cw` wide. `wide` puts the
## picture on the left, a column wide.
func _pick_card(index: int, cw: float, wide: bool) -> PanelContainer:
	var st: Dictionary = Game.state
	var p: Dictionary = st["hero"]["picks"][index]
	var key: String = p["pick"]
	var swap := Progression.swap_preview(st, index)
	var free: bool = swap["no_loss"]
	var col_w := _card_width()
	# A little flatter than on a building card, so a whole choice card with
	# its Swap button fits the list's height.
	var pic := HeroPicture.new(key, col_w - 10.0 if wide else cw - 20.0, roundf((col_w - 20.0) / 2.5))
	pic.name = "PickPicture"
	pic.ribbon = "Level %d" % int(p["level"])
	if free:
		pic.tag = HeroCards.FREE_TAG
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
	if wide:
		_narrow_buttons(col, col_w)
	var card := HeroCards.card_panel(body, cw, free)
	card.name = "Pick_%d" % index
	card.set_meta("pick", index)
	_tappable(card, func(): open_pick(index))
	return card

## The spellbook as a guide over the whole screen. `at` names a spell to
## show first: its card is lit, and its picture plays unless motion is
## reduced. Close and Android Back close it and then run `back`, if given.
## The open book counts every spell as seen, so the new marks on the Hero
## page's spell cards go.
func _open_spellbook(at := "", back := Callable()) -> void:
	_close_dialog()
	var book := Spellbook.new()
	_dialog = book.guide(_dismiss)
	_dialog_back = back
	add_child(_dialog)
	# The Steward page has no list, and a closer look can open the book there.
	var row := _scroll.find_child("Spells", true, false) if _scroll != null else null
	if row != null:
		for mark in row.find_children("NewMark", "", true, false):
			mark.queue_free()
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

## The level-up that waits, as the level-up on the map shows it: both
## choices as cards with Choose. The look opens under the finger that tapped
## Choose, so its buttons take a tap only after BUILD_REPEAT_MS.
func open_waiting() -> void:
	_close_dialog()
	var st: Dictionary = Game.state
	if Progression.pending_levels(st) <= 0:
		return
	var lvl: int = st["hero"]["picks"].size() + 2
	var opened := Time.get_ticks_msec()
	var col := UI.vbox(12)
	col.add_child(UI.heading("Level %d choice" % lvl, 28))
	col.add_child(_text("Choose one. You can swap it later, for free.", 18, UI.DIM, 400))
	var row := UI.hbox(16)
	for k in Progression.offers(st, lvl):
		var key: String = k
		row.add_child(HeroLevelCard.build(st, key, func():
			if Time.get_ticks_msec() - opened < BUILD_REPEAT_MS:
				return
			_close_dialog()
			choose_waiting(key)))
	col.add_child(row)
	var later := UI.button("Later", _dismiss, 140)
	later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(later)
	for b in col.find_children("*", "Button", true, false):
		b.disabled = true
		# The connection ends by itself if the look closes first.
		get_tree().create_timer(BUILD_REPEAT_MS / 1000.0).timeout.connect(b.set.bind("disabled", false))
	_dialog = UI.overlay(UI.panel(col), 0.55)
	_dialog.name = "WaitLook"
	_dialog.set_meta("look", "WaitLook")
	add_child(_dialog)

## Takes `key` for the level-up that waits, saves, and shows its new card.
func choose_waiting(key: String) -> void:
	var index: int = Game.state["hero"]["picks"].size()
	if Progression.choose(Game.state, key):
		Game.save()
		Game.changed.emit()
	_refresh()
	if page == "hero" and _scroll != null:
		var card := _scroll.find_child("Pick_%d" % index, true, false) as Control
		if card != null:
			_reveal(card)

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
	# A look opened from another page marks its building only while it is open.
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
