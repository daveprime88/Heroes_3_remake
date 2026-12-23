extends Control
## An open field guide. The reader's troops stand on the left of the
## battlefield, so the three spells for allies stay on the left page.

const Picture := preload("res://ui/spell_picture.gd")
const BOOK := Vector2(1200, 650)
const PAGES := [["mend", "ward", "haste"], ["ember", "starfall", "glimmer"]]
const GROUPS := [["Defensive", "Buffs"], ["Offensive", "Modifiers"]]
const HUES := [Color("164c46"), Color("832f29")]
const INK := Color("332217")
const FADED := Color("685342")
const BRASS := Color("d5ae62")
const ROWS := [120, 274, 465]
const CARD := Vector2(546, 146)

var cards := {}
var _hero: Dictionary
var _battle: Battle
var _choose: Callable
var _dismiss: Callable

func setup(fight: Battle, choose: Callable, dismiss: Callable) -> void:
	_battle = fight
	_hero = fight.hero
	_choose = choose
	_dismiss = dismiss
	custom_minimum_size = BOOK

## Browsing in town uses the hero's current Power. Only battle supplies a
## cast callback, so a tap in the guide cannot spend mana or start a turn.
func guide(dismiss := Callable()) -> Control:
	_hero = Game.stats()
	_hero["mana"] = Game.state["hero"]["mana"]
	custom_minimum_size = BOOK
	var overlay := UI.overlay(self, 0.54)
	_dismiss = dismiss if dismiss.is_valid() else overlay.queue_free
	return overlay

func _ready() -> void:
	name = "Spellbook"
	_place(self, UI.heading("Spellbook", 32), Rect2(34, 9, 254, 52))
	var mana := UI.label("%d mana" % int(_hero["mana"]), 22, UI.BLUE)
	mana.add_theme_font_override("font", UI.typeface(UI.STORY, 700))
	_place(self, mana, Rect2(297, 13, 148, 46))
	var hint := "Browse all six spells. You spend no mana here."
	if _battle:
		var used := _battle.hero_cast_round == _battle.round_no
		hint = "You can cast again next round." if used else "Choose a spell to see its targets. One cast per round."
	elif not Sound.reduced_motion:
		hint = "Tap a picture to watch the spell. It costs no mana here."
	var tip := UI.prose(hint, 21)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(self, tip, Rect2(420, 8, 582, 56))
	var close := UI.button("Close", _dismiss, 132)
	close.position = Vector2(1036, 9)
	close.size = Vector2(132, 56)
	add_child(close)
	for side in 2:
		var x := 34 + side * 586
		for section in 2:
			var y := 80 if section == 0 else 425
			var title := UI.label(GROUPS[side][section], 21, HUES[side])
			title.add_theme_font_override("font", UI.typeface(UI.DISPLAY, 740, 1))
			_place(self, title, Rect2(x + 34, y, 210, 38))
		for i in 3:
			var key: String = PAGES[side][i]
			var b := _card(key, side, i)
			b.position = Vector2(x, ROWS[i])
			add_child(b)
			cards[key] = b
	if not Sound.reduced_motion:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.15)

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
	button.accessibility_name = info["name"]
	button.accessibility_description = "%s mana. %s %s" % [info["cost"], text, reason]
	button.disabled = _battle != null and not reason.is_empty()
	button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ACCESSIBILITY
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.keep_pressed_outside = false
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
	button.size = CARD
	var fills := {"normal": "fff1cc", "hover": "fff8e1", "pressed": "f6d698", "disabled": "e3cfaa"}
	for state in fills:
		var edge := Color("b29665") if state == "disabled" else Color("97733c")
		var box := UI._box(Color(fills[state]), colour if state in ["hover", "pressed"] else edge, 5, 2 if state in ["hover", "pressed"] else 1)
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("focus", UI._box(Color.TRANSPARENT, colour, 5, 2))
	picture.name = "Illustration"
	picture.position = Vector2(10, 12)
	picture.size = Vector2(193, 122)
	button.add_child(picture)
	var title := UI.label(info["name"], 25, colour)
	title.add_theme_font_override("font", UI.typeface(UI.STORY, 750))
	_place(button, title, Rect2(216, 4, 218, 39))
	var cost := UI.label("%d mana" % int(info["cost"]), 17, colour)
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(button, cost, Rect2(435, 6, 97, 36))
	var words := UI.prose(text, 20, INK if known else FADED)
	words.add_theme_constant_override("line_spacing", -3)
	_place(button, words, Rect2(216, 39, 319, 77))
	words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if reason != "":
		var status := UI.label(reason, 16, Color("164c46") if known and not _battle else Color("71391a"))
		_place(button, status, Rect2(216, 117, 318, 25))
	button.mouse_entered.connect(picture.preview.bind(true))
	button.mouse_exited.connect(picture.finish_preview)
	button.focus_entered.connect(picture.preview.bind(true))
	button.focus_exited.connect(picture.finish_preview)
	button.button_down.connect(picture.preview.bind(true))
	button.button_up.connect(picture.finish_preview)
	if picture.learned:
		picture.preview(false, 0.14 * (2 * index + side))
	return button

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, BOOK)
	var binding := UI._box(Color("102c36"), BRASS, 14, 3)
	binding.shadow_color = Color(0, 0, 0, 0.65)
	binding.shadow_size = 17
	binding.shadow_offset = Vector2(0, 6)
	draw_style_box(binding, rect)
	draw_style_box(UI._box(Color.TRANSPARENT, Color("876136"), 10, 1), rect.grow(-6))
	_gem(Vector2(272, 36), 10.0, Color("72d0e2"))
	for side in 2:
		var edge := 16.0 + side * 586
		var paper := Rect2(edge, 75, 582, 554)
		for n in range(3, 0, -1):
			draw_style_box(UI._box(Color("c9ac78"), Color("80613f"), 4, 1), Rect2(paper.position + Vector2(0, 2.5 * n), paper.size))
		draw_style_box(UI._box(Color("f5e3b9"), Color("ffecc6"), 4, 1), paper)
		for i in 36:
			var left := 598.0 - i if side == 0 else 602.0 + i
			draw_line(Vector2(left, 76), Vector2(left, 629), Color(0.26, 0.13, 0.05, 0.29 * pow(1.0 - i / 36.0, 2)), 1.1)
		for section in 2:
			var y := 99.0 if section == 0 else 444.0
			var ink: Color = HUES[side]
			_mark(Vector2(edge + 33, y), section + 2 * side, ink)
			var x := edge + (211.0 if section == 0 or side == 1 else 147.0)
			draw_line(Vector2(x, y), Vector2(edge + 555, y), Color("b4935c"), 1.1)
			_gem(Vector2(edge + 555, y), 4.5, ink)
		for i in 3:
			_gem(Vector2(edge + 291 + (i - 1) * 13, 619), 4.5 if i == 1 else 2.7, Color("aa8249"))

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
