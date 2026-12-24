extends Control
## Story pages at the bottom of the screen: portrait, speaker, text, and choices.
## A tap on the page advances it. A page with choices waits for a choice button,
## so a tap that was meant to skip text cannot pick a choice by accident. The
## choice buttons sit above the story box, never inside it, so a tap where the
## player tapped to continue lands on no choice, however late it comes. They
## also take a tap only CHOICE_DELAY_MS after their page appears. The dialogue
## emits `finished` once, however many taps arrive in its last frame.

signal finished(effect: String)
## Page `index` is now on screen.
signal page_shown(index: int)

const HomecomingRows := preload("res://ui/homecoming_rows.gd")

const CHOICE_DELAY_MS := 600
## The story box is at least this tall, so its top edge stays in one place
## from page to page and the choices above it stay clear of it.
const BOX_MIN_HEIGHT := 234.0
## The gap between the choices and the story box.
const CHOICE_GAP := 14

var pages: Array = []
var index := 0
## The choices and the story box, from the top, anchored to the bottom edge.
var _stack: VBoxContainer
## The choices of the page, above the story box, aligned with its text.
var _ask: MarginContainer
var _box: PanelContainer
var _portrait_slot: Control
var _name: Label
var _text: Label
var _choices: VBoxContainer
var _hint: Label
var _col: VBoxContainer
## The families' rows of the homecoming page, while it shows.
var _rows: Control
var _shown_at := 0
var _choices_live := false
var _closed := false
## Where the player's finger pressed or lifted while the dialogue was open,
## in canvas coordinates, oldest first. Points closer than SPOT_GAP to a
## later one count once, and the list keeps the last MAX_SPOTS.
var tap_spots: Array = []
const SPOT_GAP := 24.0
const MAX_SPOTS := 4

func setup(story_pages: Array) -> void:
	pages = story_pages
	index = 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_stack = UI.vbox(CHOICE_GAP)
	_stack.anchor_left = 0.5
	_stack.anchor_right = 0.5
	_stack.anchor_top = 1.0
	_stack.anchor_bottom = 1.0
	_stack.offset_left = -560
	_stack.offset_right = 560
	_stack.offset_top = -16 - BOX_MIN_HEIGHT
	_stack.offset_bottom = -16
	# A page with choices is taller. The stack grows upward from the bottom
	# edge, so the story box stays where it was on the page before.
	_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stack)
	_ask = MarginContainer.new()
	# The portrait column and the box's own margin come before the text.
	_ask.add_theme_constant_override("margin_left", 188)
	_ask.add_theme_constant_override("margin_right", 18)
	_ask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(_ask)
	_box = UI.panel(null, UI.PANEL)
	_box.custom_minimum_size.y = BOX_MIN_HEIGHT
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(_box)
	var row := UI.hbox(20)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(row)
	_portrait_slot = Control.new()
	_portrait_slot.custom_minimum_size = Vector2(150, 150)
	_portrait_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_portrait_slot)
	var col := UI.vbox(8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	_col = col
	_name = UI.label("", 24, UI.GOLD)
	_name.add_theme_font_override("font", UI.typeface(UI.STORY, 700))
	col.add_child(_name)
	_text = UI.prose("", 26)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_text)
	_choices = UI.vbox(8)
	_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ask.add_child(_choices)
	_hint = UI.label("Tap to continue", 16, UI.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_hint)
	_show()

func _who_key(who: String) -> String:
	if who == "hero":
		return Game.state["hero"]["class"]
	if who == "companion":
		return Game.state.get("companion", "")
	if who in ["hester", "bram", "odile", "callum", "mote"]:
		return who
	return ""

func _show() -> void:
	if _closed:
		return
	if index >= pages.size():
		_close("")
		return
	var p: Dictionary = pages[index]
	var who: String = p["who"]
	var info: Dictionary = World.PEOPLE.get(who, World.PEOPLE["narrator"])
	if who == "companion":
		info = World.PEOPLE.get(Game.state.get("companion", ""), World.PEOPLE["narrator"])
	_name.text = _fill(info["name"])
	_name.add_theme_color_override("font_color", info["color"])
	_text.text = _fill(p["text"])
	for c in _portrait_slot.get_children():
		c.queue_free()
	var key := _who_key(who)
	_portrait_slot.visible = key != "" or who == "memory" or who == "narrator"
	if key.is_empty():
		var seal := TextureRect.new()
		seal.texture = UI.Art.scenery("candle" if who == "memory" else "lantern")
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal.size = Vector2(135, 150)
		_portrait_slot.add_child(seal)
	else:
		_portrait_slot.add_child(UI.portrait(key, 150))
	# A page with "families" shows them as rows in place of its text.
	if _rows != null:
		_rows.queue_free()
		_rows = null
	var families: Array = p.get("families", [])
	_text.visible = families.is_empty()
	_name.visible = families.is_empty() or _name.text != ""
	if not families.is_empty():
		_portrait_slot.visible = false
		_rows = HomecomingRows.build(families, _fill)
		_col.add_child(_rows)
		_col.move_child(_rows, _text.get_index() + 1)
	for c in _choices.get_children():
		c.queue_free()
	var choices: Array = p.get("choices", [])
	_hint.visible = choices.is_empty()
	_ask.visible = not choices.is_empty()
	for ch in choices:
		var eff: String = ch["effect"]
		var b := UI.button(_fill(ch["text"]), func(): _choose(eff))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_choices.add_child(b)
	_choices_live = choices.is_empty()
	_shown_at = Time.get_ticks_msec()
	# On a slow phone the frame that first draws a page, such as the first page
	# after the map is built, can take seconds. Taps made meanwhile arrive after
	# it, so the page's time starts again once it is drawn.
	if not RenderingServer.frame_post_draw.is_connected(_on_drawn):
		RenderingServer.frame_post_draw.connect(_on_drawn, CONNECT_ONE_SHOT)
	page_shown.emit(index)

func _on_drawn() -> void:
	_shown_at = Time.get_ticks_msec()

func _process(_delta: float) -> void:
	if _choices_live or Time.get_ticks_msec() - _shown_at < CHOICE_DELAY_MS:
		return
	_choices_live = true
	for b in _choices.get_children():
		b.mouse_filter = Control.MOUSE_FILTER_STOP

## Where the story box is on the canvas.
func box_rect() -> Rect2:
	return _box.get_global_rect()

func _fill(s: String) -> String:
	return s.replace("{hero}", Game.state.get("hero", {}).get("name", "Captain"))

func _choose(effect: String) -> void:
	_close(effect)

func _close(effect: String) -> void:
	if _closed:
		return
	_closed = true
	finished.emit(effect)
	queue_free()

var _pressed_here := false

## Records each touch before the story box or a choice button takes it. The
## lift of a finger that pressed before the dialogue opened, such as the tap
## on a candle that opened it, does not count.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not event.pressed and not _pressed_here:
		return
	_pressed_here = event.pressed
	var at: Vector2 = event.position
	tap_spots = tap_spots.filter(func(q): return (q as Vector2).distance_to(at) > SPOT_GAP)
	tap_spots.append(at)
	if tap_spots.size() > MAX_SPOTS:
		tap_spots.pop_front()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _closed:
			accept_event()
			return
		var p: Dictionary = pages[index] if index < pages.size() else {}
		if p.get("choices", []).is_empty() and Time.get_ticks_msec() - _shown_at > 180:
			index += 1
			_show()
		accept_event()
