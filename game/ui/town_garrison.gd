extends PanelContainer
## The garrison strip of the town: the troops already hired that wait in
## Saltmere until they join the hero (`state.town.garrison`). Each kind is a
## picture with its count, drawn as the army is in the map's sidebar
## (unit_tile.gd). The strip shows on every tab: across the bottom of a full
## page, and along the bottom of the painting beside the steward panel.
##
## It keeps one height, about a fifth of the screen, also when nobody waits,
## so the page above it never jumps. A tap on a picture emits `unit_tapped`
## and a tap on the word "Garrison" emits `label_tapped`. Neither spends gold
## or moves troops.
##
## On the Troops tab the town screen puts its send controls at the right end
## of the strip (`set_controls`): Keep in town, the Send button and the
## Auto-send switch. The pictures then share the rest of the width.

signal unit_tapped(type_key: String, count: int)
signal label_tapped

const UnitTile := preload("res://ui/unit_tile.gd")
const TownIcon := preload("res://ui/town_icon.gd")
const Tap := preload("res://ui/tap.gd")

## The strip's height on the 720-unit screen: a little under a fifth.
const HEIGHT := 136.0
## The inner margins of the strip's frame.
const PAD_X := 12.0
const PAD_Y := 10.0
## The largest and the smallest picture. Many kinds on a narrow strip take
## smaller pictures, never under a touch target.
const TILE_MAX := 108.0
const TILE_MIN := 56.0
const TILE_GAP := 8.0
## The width of the "Garrison" column at the left end.
const LABEL_W := 128.0

## The kinds and counts shown, in the order of their tiers.
var counts := {}
var _label: VBoxContainer
var _total: Label
var _tiles: HBoxContainer
var _empty: Label
var _row: HBoxContainer
## The controls at the right end of the strip, or null.
var controls: Control = null
var _tap := Tap.new()

func _init() -> void:
	name = "GarrisonStrip"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.y = HEIGHT
	var box := UI.panel_box(Color(0.06, 0.08, 0.14, 0.94))
	box.content_margin_left = PAD_X
	box.content_margin_right = PAD_X
	box.content_margin_top = PAD_Y
	box.content_margin_bottom = PAD_Y
	add_theme_stylebox_override("panel", box)
	var row := UI.hbox(int(TILE_GAP) * 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_row = row

	_label = UI.vbox(2)
	_label.name = "Label"
	_label.custom_minimum_size.x = LABEL_W
	_label.alignment = BoxContainer.ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_label.gui_input.connect(func(e: InputEvent):
		if _tap.feed(e):
			label_tapped.emit())
	var house := TownIcon.new("house", 32)
	house.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	house.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_child(house)
	var word := UI.label("Garrison", 20, UI.GOLD)
	word.name = "Word"
	word.autowrap_mode = TextServer.AUTOWRAP_OFF
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_child(word)
	_total = UI.label("", 16, UI.DIM)
	_total.name = "Total"
	_total.autowrap_mode = TextServer.AUTOWRAP_OFF
	_total.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_child(_total)
	row.add_child(_label)

	_tiles = UI.hbox(int(TILE_GAP))
	_tiles.name = "Tiles"
	_tiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tiles.alignment = BoxContainer.ALIGNMENT_BEGIN
	_tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_tiles)
	_empty = UI.label("No troops wait here", 18, UI.DIM)
	_empty.name = "Empty"
	_empty.autowrap_mode = TextServer.AUTOWRAP_OFF
	_empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tiles.add_child(_empty)
	resized.connect(_fit)

## Shows `troops` ({type: count}) as pictures with counts, smallest tier
## first. `badges` puts a green "+N" on a kind, such as the troops just hired.
func show_troops(troops: Dictionary, badges := {}) -> void:
	counts = {}
	var kinds: Array = []
	for t in troops:
		if int(troops[t]) > 0:
			kinds.append(t)
	kinds.sort_custom(func(a, b): return Creatures.t(a)["tier"] < Creatures.t(b)["tier"])
	var total := 0
	for t in kinds:
		counts[t] = int(troops[t])
		total += int(troops[t])
	for c in _tiles.get_children():
		if c != _empty:
			_tiles.remove_child(c)
			c.queue_free()
	_empty.visible = kinds.is_empty()
	_total.text = "%d troops" % total if total != 1 else "1 troop"
	_total.visible = total > 0
	for t in kinds:
		var tile := UnitTile.new(t, counts[t], TILE_MAX)
		tile.name = "Tile_" + t
		tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if badges.has(t) and int(badges[t]) > 0:
			tile.badge = "+%d" % int(badges[t])
		var k: String = t
		tile.tapped.connect(func(_k): unit_tapped.emit(k, counts.get(k, 0)))
		_tiles.add_child(tile)
	_fit()

## Puts `c` at the right end of the strip in place of the controls there
## before, or takes them away when `c` is null. The old controls are freed.
func set_controls(c: Control) -> void:
	if controls != null:
		_row.remove_child(controls)
		controls.queue_free()
	controls = c
	if c != null:
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_row.add_child(c)
	_fit()

## The picture size that fits every kind into the strip's width and height,
## beside the controls when the strip has them.
func tile_size() -> float:
	var n := counts.size()
	var inner_h := (size.y if size.y > 0.0 else HEIGHT) - 2.0 * PAD_Y
	var px := minf(TILE_MAX, inner_h)
	if n > 0 and size.x > 0.0:
		var room := size.x - 2.0 * PAD_X - LABEL_W - 2.0 * TILE_GAP
		if controls != null:
			room -= controls.get_combined_minimum_size().x + 2.0 * TILE_GAP
		px = minf(px, floorf((room - (n - 1) * TILE_GAP) / n))
	return maxf(px, TILE_MIN)

func _fit() -> void:
	var px := tile_size()
	for c in _tiles.get_children():
		if c != _empty:
			(c as Control).custom_minimum_size = Vector2(px, px)
			(c as Control).queue_redraw()

## The tiles, smallest tier first.
func tiles() -> Array:
	return _tiles.get_children().filter(func(c): return c != _empty)
