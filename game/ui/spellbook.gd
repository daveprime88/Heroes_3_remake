extends Control
## An open field guide over the whole screen. The reader's troops stand on the
## left of the battlefield, so the three spells for allies stay on the left
## page.
##
## The book fills its parent, which is the screen inside the safe area, and
## stands on an opaque backdrop that covers the whole window, also the strips
## beside a phone's cutout, so nothing of the town, the map or the battle
## shows round it. The two pages share the width, so a wider screen
## gives wider cards and pictures. Close stays in the top right corner.
##
## The card of a spell that the hero learned since the book was last open
## carries a gold mark. An open book shows all six cards, so opening it
## counts every spell as seen.

const Picture := preload("res://ui/spell_picture.gd")
const NewMark := preload("res://ui/new_mark.gd")
const PAGES := [["mend", "ward", "haste"], ["ember", "starfall", "glimmer"]]
const GROUPS := [["Defensive", "Buffs"], ["Offensive", "Modifiers"]]
const HUES := [Color("164c46"), Color("832f29")]
const INK := Color("332217")
const FADED := Color("685342")
const BRASS := Color("d5ae62")
## The opaque colour round the book and under it.
const BACKDROP := Color("070d14")
## The space between the edge of the screen and the binding.
const MARGIN := 8.0
## From the top of the binding to the top of the pages, which holds the
## title, the mana, the hint and Close.
const HEAD := 75.0
## The height of a section's title over its cards.
const TITLE := 40.0
## The size of the new mark on a card.
const MARK := 34.0

var cards := {}
## The spells whose cards carry the new mark in this book.
var fresh: Array = []
var _hero: Dictionary
var _battle: Battle
var _choose: Callable
var _dismiss: Callable
var _heading: Label
var _mana: Label
var _tip: Label
var _close: Button
## The section titles, as [side][section].
var _titles := [[], []]

func setup(fight: Battle, choose: Callable, dismiss: Callable) -> void:
	_battle = fight
	_hero = fight.hero
	_choose = choose
	_dismiss = dismiss

## Browsing in town uses the hero's current Power. Only battle supplies a
## cast callback, so a tap in the guide cannot spend mana or start a turn.
## Returns the holder from `cover()`.
func guide(dismiss := Callable()) -> Control:
	_hero = Game.stats()
	_hero["mana"] = Game.state["hero"]["mana"]
	var holder := cover()
	_dismiss = dismiss if dismiss.is_valid() else holder.queue_free
	return holder

## Puts the book in a holder that fills its parent, over an opaque backdrop
## that also takes every tap. Returns the holder, which the caller adds to
## the screen and frees to close the book.
func cover() -> Control:
	var holder := Control.new()
	holder.name = "SpellbookCover"
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	var back := Backdrop.new()
	back.name = "Backdrop"
	back.color = BACKDROP
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(back)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(self)
	return holder

func _ready() -> void:
	name = "Spellbook"
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not Game.state.is_empty():
		fresh = Progression.unseen_spells(Game.state)
		if Progression.see_spells(Game.state):
			Game.save()
			Game.changed.emit()
	_heading = UI.heading("Spellbook", 32)
	_place(self, _heading, Rect2())
	_mana = UI.label("%d mana" % int(_hero["mana"]), 22, UI.BLUE)
	_mana.add_theme_font_override("font", UI.typeface(UI.STORY, 700))
	_place(self, _mana, Rect2())
	var hint := "Browse all six spells. You spend no mana here."
	if _battle:
		var used := _battle.hero_cast_round == _battle.round_no
		hint = "You can cast again next round." if used else "Choose a spell to see its targets. One cast per round."
	elif not Sound.reduced_motion:
		hint = "Tap a picture to watch the spell. It costs no mana here."
	_tip = UI.prose(hint, 21)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(self, _tip, Rect2())
	_close = UI.button("Close", _dismiss, 132)
	_close.name = "Close"
	add_child(_close)
	for side in 2:
		for section in 2:
			var title := UI.label(GROUPS[side][section], 21, HUES[side])
			title.add_theme_font_override("font", UI.typeface(UI.DISPLAY, 740, 1))
			_place(self, title, Rect2())
			_titles[side].append(title)
		for i in 3:
			var key: String = PAGES[side][i]
			var b := _card(key, side, i)
			add_child(b)
			cards[key] = b
	_layout()
	resized.connect(_layout)
	if not Sound.reduced_motion:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.15)

## The binding, the pages and the cards for the current size, as rectangles:
## "book", "pages" (left, right), "rows" (the top of each card row),
## "titles" (the top of each section title) and "card" (one card's size).
func geometry() -> Dictionary:
	var book := Rect2(Vector2(MARGIN, MARGIN), size - Vector2(2.0 * MARGIN, 2.0 * MARGIN))
	var page_w := floorf((book.size.x - 36.0) / 2.0)
	var top := book.position.y + HEAD
	var bottom := book.end.y - 21.0
	var card_h := floorf((bottom - top - 2.0 * TITLE - 36.0) / 3.0)
	var first := top + 5.0
	var row0 := first + TITLE
	var row1 := row0 + card_h + 8.0
	var second := row1 + card_h + 5.0
	return {
		"book": book,
		"pages": [Rect2(book.position.x + 16.0, top, page_w, bottom - top),
			Rect2(book.position.x + 20.0 + page_w, top, page_w, bottom - top)],
		"titles": [first, second],
		"rows": [row0, row1, second + TITLE],
		"card": Vector2(page_w - 36.0, card_h),
	}

func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var g := geometry()
	var b: Vector2 = g["book"].position
	var end: Vector2 = g["book"].end
	_set_rect(_heading, Rect2(b + Vector2(34, 9), Vector2(254, 52)))
	_set_rect(_mana, Rect2(b + Vector2(297, 13), Vector2(148, 46)))
	_close.position = Vector2(end.x - 32.0 - 132.0, b.y + 9.0)
	_close.size = Vector2(132, 56)
	var tip_x := b.x + 420.0
	_set_rect(_tip, Rect2(tip_x, b.y + 8.0, _close.position.x - 24.0 - tip_x, 56.0))
	for side in 2:
		var page: Rect2 = g["pages"][side]
		for section in 2:
			_set_rect(_titles[side][section], Rect2(page.position.x + 52.0, g["titles"][section], 210.0, 38.0))
		for i in 3:
			var card: Button = cards[PAGES[side][i]]
			card.position = Vector2(page.position.x + 18.0, g["rows"][i])
			_fit_card(card, g["card"])
	queue_redraw()

func _set_rect(c: Control, area: Rect2) -> void:
	c.position = area.position
	c.size = area.size
	# A wrapping label keeps the height that its lines needed at its old
	# width. It measures them again at the new width before the height is set.
	c.update_minimum_size()
	c.size = area.size

func _place(parent: Control, label: Label, area: Rect2) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size = Vector2.ZERO
	label.position = area.position
	label.size = area.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)

## Use the hero's current Power. A defence that halves magic is accounted for
## in the battlefield forecast once the player has selected an enemy.
func _description(key: String) -> String:
	var amount := Creatures.spell_amount(key, int(_hero["power"]))
	match key:
		"mend": return "Restore up to %d health. Fallen troops can return if one survives." % amount
		"ward": return "One allied stack takes 40% less damage from attacks. Lasts through next round."
		"haste": return "Move up to 3 extra hexes for two rounds. Gain 3 speed in the next turn order."
		"ember":
			if not _battle:
				return "Deal %d damage to one enemy stack. In battle, tap a target to see the losses first." % amount
			return "Deal %d damage to one enemy stack. Tap it to preview the losses." % amount
		"starfall": return "Deal %d damage to each enemy stack. See all losses before you cast." % amount
		"glimmer": return "Mark one enemy stack. Your next attack on it ignores its defence."
	return ""

func _reason(key: String, known: bool) -> String:
	if not known:
		match key:
			"ward", "mend": return "Learn at the Lamp Study"
			"haste": return "Find the shrine or build the Star Library"
			"starfall": return "Learn at the Star Library"
		return "Watch for it when you level up"
	if not _battle:
		return "Free at blue candles on the map" if key == "glimmer" else "Learned"
	if _battle.hero_cast_round == _battle.round_no:
		return "Available next round"
	if not _battle.can_cast(key):
		return "Not enough mana"
	if not _battle.spell_has_target(key):
		match key:
			"mend":
				for st in _battle.stacks:
					if st["side"] == "player" and st["count"] == 0:
						return "Mend cannot raise a fallen stack"
				return "Everyone is at full health"
			"glimmer": return "All enemies are marked"
		return "No available target"
	return ""

func _card(key: String, side: int, index: int) -> Button:
	var info: Dictionary = Creatures.SPELLS[key]
	var known: bool = key in _hero["spells"]
	var reason := _reason(key, known)
	var text := _description(key)
	var colour: Color = HUES[side] if known else FADED
	var picture := Picture.new(key, known or not _battle)
	var action := _choose.bind(key) if _battle else picture.preview
	var button := UI.button("", action)
	button.name = "Card_" + key
	var new := known and key in fresh
	button.accessibility_name = info["name"]
	button.accessibility_description = "%s%s mana. %s %s" % ["New spell. " if new else "", info["cost"], text, reason]
	button.disabled = _battle != null and not reason.is_empty()
	button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ACCESSIBILITY
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.keep_pressed_outside = false
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
	var fills := {"normal": "fff1cc", "hover": "fff8e1", "pressed": "f6d698", "disabled": "e3cfaa"}
	for state in fills:
		var edge := Color("b29665") if state == "disabled" else Color("97733c")
		var box := UI._box(Color(fills[state]), colour if state in ["hover", "pressed"] else edge, 5, 2 if state in ["hover", "pressed"] else 1)
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("focus", UI._box(Color.TRANSPARENT, colour, 5, 2))
	picture.name = "Illustration"
	button.add_child(picture)
	var title := UI.label(info["name"], 25, colour)
	title.name = "Name"
	title.add_theme_font_override("font", UI.typeface(UI.STORY, 750))
	_place(button, title, Rect2())
	var cost := UI.label("%d mana" % int(info["cost"]), 17, colour)
	cost.name = "Cost"
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(button, cost, Rect2())
	var words := UI.prose(text, 20, INK if known else FADED)
	words.name = "Words"
	words.add_theme_constant_override("line_spacing", -3)
	_place(button, words, Rect2())
	words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if reason != "":
		var status := UI.label(reason, 16, Color("164c46") if known and not _battle else Color("71391a"))
		status.name = "Status"
		_place(button, status, Rect2())
	if new:
		button.add_child(NewMark.new(MARK))
	button.mouse_entered.connect(picture.preview.bind(true))
	button.mouse_exited.connect(picture.finish_preview)
	button.focus_entered.connect(picture.preview.bind(true))
	button.focus_exited.connect(picture.finish_preview)
	button.button_down.connect(picture.preview.bind(true))
	button.button_up.connect(picture.finish_preview)
	if picture.learned:
		picture.preview(false, 0.14 * (2 * index + side))
	return button

## Lays out one card at `card` size: the picture on the left, as tall as the
## card allows and at most 38% of its width, the name and cost at the top,
## the description below them and the reason at the bottom. The new mark sits
## on the picture's top left corner.
func _fit_card(button: Button, card: Vector2) -> void:
	button.size = card
	var pic_h := card.y - 24.0
	var pic := Vector2(floorf(minf(card.x * 0.38, pic_h * 2.2)), pic_h)
	_set_rect(button.get_node("Illustration"), Rect2(Vector2(10, 12), pic))
	var tx := 10.0 + pic.x + 13.0
	var tw := card.x - tx - 11.0
	_set_rect(button.get_node("Name"), Rect2(tx, 4, tw - 100.0, 39))
	_set_rect(button.get_node("Cost"), Rect2(card.x - 111.0, 6, 97, 36))
	var words: Label = button.get_node("Words")
	words.add_theme_font_size_override("font_size", 21 if tw >= 400.0 else 20)
	_set_rect(words, Rect2(tx, 39, tw, card.y - 69.0))
	var status := button.get_node_or_null("Status")
	if status != null:
		_set_rect(status, Rect2(tx, card.y - 29.0, tw - 1.0, 25))
	var mark := button.get_node_or_null("NewMark")
	if mark != null:
		mark.position = Vector2(16, 18)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKDROP)
	var g := geometry()
	var rect: Rect2 = g["book"]
	var binding := UI._box(Color("102c36"), BRASS, 14, 3)
	binding.shadow_color = Color(0, 0, 0, 0.65)
	binding.shadow_size = 17
	binding.shadow_offset = Vector2(0, 6)
	draw_style_box(binding, rect)
	draw_style_box(UI._box(Color.TRANSPARENT, Color("876136"), 10, 1), rect.grow(-6))
	_gem(rect.position + Vector2(272, 36), 10.0, Color("72d0e2"))
	for side in 2:
		var paper: Rect2 = g["pages"][side]
		var edge := paper.position.x
		for n in range(3, 0, -1):
			draw_style_box(UI._box(Color("c9ac78"), Color("80613f"), 4, 1), Rect2(paper.position + Vector2(0, 2.5 * n), paper.size))
		draw_style_box(UI._box(Color("f5e3b9"), Color("ffecc6"), 4, 1), paper)
		# The shade of the spine darkens each page towards the middle.
		for i in 36:
			var x := paper.end.x - i if side == 0 else edge + i
			draw_line(Vector2(x, paper.position.y + 1.0), Vector2(x, paper.end.y), Color(0.26, 0.13, 0.05, 0.29 * pow(1.0 - i / 36.0, 2)), 1.1)
		for section in 2:
			var y: float = g["titles"][section] + 19.0
			var ink: Color = HUES[side]
			_mark(Vector2(edge + 33, y), section + 2 * side, ink)
			var x := edge + (211.0 if section == 0 or side == 1 else 147.0)
			draw_line(Vector2(x, y), Vector2(paper.end.x - 27.0, y), Color("b4935c"), 1.1)
			_gem(Vector2(paper.end.x - 27.0, y), 4.5, ink)
		for i in 3:
			_gem(Vector2(edge + paper.size.x / 2.0 + (i - 1) * 13, paper.end.y - 10.0), 4.5 if i == 1 else 2.7, Color("aa8249"))
func _gem(c: Vector2, r: float, tint: Color) -> void:
	var a := Vector2(0, r)
	var b := Vector2(r * 0.73, 0)
	draw_colored_polygon(PackedVector2Array([c - a, c + b, c + a, c - b]), tint)
	draw_colored_polygon(PackedVector2Array([c - a, c - b, c + a]), tint.lightened(0.32))

func _mark(c: Vector2, kind: int, tint: Color) -> void:
	var lines: Array
	match kind:
		0: lines = [[-9, -8, 0, -11, 9, -8, 8, 3, 0, 11, -8, 3, -9, -8], [0, -6, 0, 5], [-5, -1, 5, -1]]
		1: lines = [[-10, 1, 0, -8, 10, 1], [-10, 9, 0, 0, 10, 9]]
		2: lines = [[-8, 9, 9, -9, 8, -3, -3, 6], [-9, 2, -2, 10], [-8, -8, 0, 0], [4, 4, 9, 9], [9, 2, 2, 9]]
		_: lines = [[-10, 0, 0, -10, 10, 0, 0, 10, -10, 0]]
	for coords in lines:
		var points := PackedVector2Array()
		for i in range(0, coords.size(), 2):
			points.append(c + Vector2(coords[i], coords[i + 1]))
		draw_polyline(points, tint, 2.3, true)
	if kind == 3:
		_gem(c, 5.0, tint)

## The opaque backdrop under the book. The main screen keeps out of a phone's
## cutout, so the holder fills only the safe area. The backdrop reaches past
## it to every edge of the window, and covers at least the holder. It fits
## again when the window, the holder or the holder's place changes, and
## never on a frame at rest.
class Backdrop extends ColorRect:
	func _ready() -> void:
		set_notify_transform(true)
		get_viewport().size_changed.connect(_fit)
		(get_parent() as Control).resized.connect(_fit)
		_fit()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED and is_inside_tree():
			_fit()

	func _fit() -> void:
		var holder := get_parent() as Control
		if holder == null:
			return
		var window := holder.get_global_transform().affine_inverse() * get_viewport().get_visible_rect()
		var r := window.merge(Rect2(Vector2.ZERO, holder.size))
		# A move of the backdrop sends it a transform notification, so it moves
		# only when the place is new.
		if not position.is_equal_approx(r.position) or not size.is_equal_approx(r.size):
			position = r.position
			size = r.size
