extends Control
## The change of day over the whole screen. Dusk falls, the new day's number
## appears with a short morning report, and then morning lifts the dark.
##
## The report is pictures with numbers: a coin with the gold that came in,
## the new recruits as troop tiles with their counts, a building that Hester
## built as its picture with its name, and the troops she hired. Only news
## with no picture stays a short line of text.
##
## It lasts about 1.5 seconds, or 0.9 seconds for a night on a journey, so a
## walk of several days stays quick. A night that brings more than gold holds
## the report for HOLD seconds more, so the player can read it. With reduced
## motion the dark, the title and the report show at once and leave with one
## short fade. A tap ends it at once. The tap goes no further, so it never
## gives the map an order. The screen under it takes no input until it ends.

## Morning starts: the adventure screen fills the Moves bar in `seconds`.
signal morning(seconds: float)
signal finished

const UnitTile := preload("res://ui/unit_tile.gd")
const Icon := preload("res://ui/town_icon.gd")
const BuildingPicture := preload("res://ui/building_picture.gd")

const NIGHT := Color(0.025, 0.035, 0.11)
const DAWN := Color(1.0, 0.8, 0.5)
## The darkest the night gets. The map stays faintly visible under it.
const VEIL := 0.9
## Seconds at normal speed.
const FULL := 1.5
const SHORT := 0.9
## Seconds the report holds still on a night that brings more than gold.
const HOLD := 2.2
## The share of the change at which the report is fully in and the hold runs.
const HOLD_AT := 0.5
## The last part of a reduced-motion change, the only fade it has.
const STILL_FADE := 0.25
## The size of a troop tile and a building picture in the report.
const TILE_PX := 84.0
const BUILDING := Vector2(132, 88)

var day := 0
## The report: one dictionary for each entry, from `items()`.
var entries: Array = []
var week_begins := false
var short := false
var still := false
## The length without the hold, and the hold, in seconds.
var base := FULL
var hold := 0.0
var total := FULL
var t := 0.0
var _morning_sent := false
var _ended := false
var _veil := 0.0
var _dawn := 0.0
var _column: VBoxContainer
var _title: Label
var _week: Label
var _report: VBoxContainer
var _coin: Control

## Sets the change up before it enters the tree. `scale` multiplies its length.
## `report_items` comes from `items()`.
func setup(new_day: int, report_items: Array, new_week: bool, is_short: bool, reduced: bool, scale: float = 1.0) -> void:
	day = new_day
	entries = report_items
	week_begins = new_week
	short = is_short
	still = reduced
	var k := maxf(scale, 0.01)
	base = (SHORT if short else FULL) * k
	hold = HOLD * k if has_news(entries) else 0.0
	total = base + hold

## True if the report holds more than the gold line.
static func has_news(report_items: Array) -> bool:
	for e in report_items:
		if e["kind"] != "gold":
			return true
	return false

## The morning report from the news of `Game.end_day()`: the gold that came
## in, the new recruits when a week starts, and what Hester built or hired.
## `growth` is the weekly growth of the dwellings before the night, which is
## the growth the night added.
static func report(news: Array, growth: Dictionary) -> Array:
	var gold := 0
	var out: Array = []
	var income := RegEx.create_from_string("^Day \\d+: \\+(\\d+) gold\\.$")
	var mine := RegEx.create_from_string("^The salt mine sent (\\d+) gold\\.$")
	for n in news:
		var line := String(n)
		var m := income.search(line)
		if m == null:
			m = mine.search(line)
		if m:
			gold += int(m.get_string(1))
		elif line.begins_with("A new week"):
			var parts: Array = []
			for k in growth:
				parts.append(Creatures.group_text(k, int(growth[k])))
			out.append(("New recruits wait in Saltmere: %s." % ", ".join(parts)) if not parts.is_empty() else "New recruits wait in Saltmere.")
		elif line.begins_with("Hester built"):
			out.append(line.split(". ")[0] + ".")
		else:
			out.append(line)
	if gold > 0:
		out.push_front("You earned %d gold." % gold)
	return out

## The morning report as entries for pictures, in this order:
## {"kind": "gold", "amount": n}
## {"kind": "recruits", "troops": {type: count}}, new recruits in Saltmere
## {"kind": "built", "key": building key, "name": name}, one for each building
## {"kind": "hired", "troops": {type: count}}, all that Hester hired
## {"kind": "text", "text": line}, news that has no picture
static func items(news: Array, growth: Dictionary) -> Array:
	var gold := 0
	var recruits := {}
	var built: Array = []
	var hired := {}
	var text: Array = []
	var income := RegEx.create_from_string("^Day \\d+: \\+(\\d+) gold\\.$")
	var mine := RegEx.create_from_string("^The salt mine sent (\\d+) gold\\.$")
	var hire := RegEx.create_from_string("^Hester hired (\\d+) (.+) for the garrison\\.$")
	for n in news:
		var line := String(n)
		var m := income.search(line)
		if m == null:
			m = mine.search(line)
		if m:
			gold += int(m.get_string(1))
			continue
		if line.begins_with("A new week"):
			for k in growth:
				if int(growth[k]) > 0:
					recruits[k] = int(recruits.get(k, 0)) + int(growth[k])
			continue
		if line.begins_with("Hester built the "):
			var name := line.trim_prefix("Hester built the ").split(". ")[0].trim_suffix(".")
			var key := ""
			for b in Town.BUILDINGS:
				if Town.BUILDINGS[b]["name"] == name:
					key = b
			if key != "":
				built.append({"kind": "built", "key": key, "name": name})
				continue
		m = hire.search(line)
		if m:
			var count := int(m.get_string(1))
			var kind := ""
			for k in Creatures.TYPES:
				if Creatures.group_text(k, count) == "%d %s" % [count, m.get_string(2)]:
					kind = k
			if kind != "":
				hired[kind] = int(hired.get(kind, 0)) + count
				continue
		text.append(line)
	var out: Array = []
	if gold > 0:
		out.append({"kind": "gold", "amount": gold})
	if not recruits.is_empty():
		out.append({"kind": "recruits", "troops": recruits})
	out.append_array(built)
	if not hired.is_empty():
		out.append({"kind": "hired", "troops": hired})
	for line in text:
		out.append({"kind": "text", "text": line})
	return out

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_column = UI.vbox(10)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.custom_minimum_size.x = _width()
	centre.add_child(_column)
	_title = UI.heading("Day %d" % day, 76, true)
	_column.add_child(_title)
	_week = UI.label("Week %d begins" % ((day - 1) / 7 + 1), 26, UI.GOLD)
	_week.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_week.visible = week_begins
	_column.add_child(_week)
	_report = _build_report()
	_report.visible = not entries.is_empty()
	_column.add_child(_report)
	for c in [_title, _week]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ignore_mouse(_report)
	resized.connect(func(): _column.custom_minimum_size.x = _width())
	_apply()

func _width() -> float:
	return minf(1000.0, maxf(size.x - 120.0, 400.0))

static func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)

## The gold line on its own row. The troops and the buildings share a row of
## groups that wraps when it is too wide. Each group has a short caption.
func _build_report() -> VBoxContainer:
	var box := UI.vbox(14)
	var groups := HFlowContainer.new()
	groups.alignment = FlowContainer.ALIGNMENT_CENTER
	groups.add_theme_constant_override("h_separation", 34)
	groups.add_theme_constant_override("v_separation", 12)
	for e in entries:
		match e["kind"]:
			"gold":
				var row := UI.hbox(12)
				row.alignment = BoxContainer.ALIGNMENT_CENTER
				_coin = Icon.new("coin", 46.0)
				row.add_child(_coin)
				var amount := UI.label("+%d" % int(e["amount"]), 36, UI.GOLD)
				amount.add_theme_font_override("font", UI.typeface(UI.DISPLAY, 700))
				row.add_child(amount)
				box.add_child(row)
			"recruits":
				groups.add_child(_group("New recruits", _tiles(e["troops"])))
			"hired":
				groups.add_child(_group("Hester hired", _tiles(e["troops"])))
			"built":
				var pic := BuildingPicture.new(String(e["key"]), "plain", BUILDING.x, BUILDING.y)
				var col := UI.vbox(4)
				col.add_child(pic)
				var name := UI.label(String(e["name"]), 18, UI.INK)
				name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				col.add_child(name)
				groups.add_child(_group("Hester built", col))
	if groups.get_child_count() > 0:
		box.add_child(groups)
	else:
		groups.free()
	for e in entries:
		if e["kind"] == "text":
			var line := UI.prose(String(e["text"]), 22)
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(line)
	return box

## A caption over its pictures.
func _group(caption: String, content: Control) -> VBoxContainer:
	var g := UI.vbox(6)
	var c := UI.label(caption, 19, UI.DIM)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.add_child(c)
	var row := UI.hbox(0)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(content)
	g.add_child(row)
	return g

## A row of troop tiles, each with "+count" in its band.
func _tiles(troops: Dictionary) -> HBoxContainer:
	var row := UI.hbox(8)
	for k in troops:
		var tile: Control = UnitTile.new(String(k), int(troops[k]), TILE_PX)
		tile.band_text = "+%d" % int(troops[k])
		row.add_child(tile)
	return row

## The middle of the report's coin in global coordinates, or (-1, -1) when
## the report has no gold line.
func coin_point() -> Vector2:
	if _coin == null or not is_instance_valid(_coin) or not _coin.is_visible_in_tree():
		return Vector2(-1, -1)
	return _coin.get_global_rect().get_center()

func _process(delta: float) -> void:
	advance(delta)

## Moves the change on by `delta` seconds. It ends by itself at `total`.
func advance(delta: float) -> void:
	if _ended:
		return
	t += delta
	_apply()
	if t >= total:
		finish()

## Ends the change at once, as a tap does.
func finish() -> void:
	if _ended:
		return
	_ended = true
	queue_free()
	if not _morning_sent:
		_morning_sent = true
		morning.emit(0.0)
	finished.emit()

func is_over() -> bool:
	return _ended

## The share of the change, from 0 to 1, at which morning begins. Without
## reduced motion it is a share of the change without the hold.
func morning_at() -> float:
	return 1.0 - STILL_FADE / total if still else 0.73

## The share of the change without the hold that `t` has reached. The hold
## stops it at HOLD_AT, where the report is fully in.
func progress() -> float:
	if still:
		return clampf(t / total, 0.0, 1.0)
	var at := HOLD_AT * base
	if t <= at:
		return t / base
	if t <= at + hold:
		return HOLD_AT
	return clampf((t - hold) / base, 0.0, 1.0)

func _gui_input(event: InputEvent) -> void:
	accept_event()
	if event is InputEventMouseButton and event.pressed:
		finish()

## How visible the title and the report are, from 0 to 1.
func text_alpha() -> float:
	return _column.modulate.a if _column else 0.0

## How visible the report is, from 0 to 1.
func report_alpha() -> float:
	return text_alpha() * (_report.modulate.a if _report else 0.0)

## How dark the night is, from 0 to 1 of the full veil.
func veil() -> float:
	return _veil

func _apply() -> void:
	var k := progress()
	var m := morning_at()
	if k >= m and not _morning_sent:
		_morning_sent = true
		morning.emit(STILL_FADE if still else (1.0 - m) * base)
	var text := 1.0
	if still:
		# One fade: the night, the title and the report show at once and leave together.
		var out := clampf((k - m) / (1.0 - m), 0.0, 1.0)
		_veil = 1.0 - out
		_dawn = 0.0
		text = 1.0 - out
	else:
		var dusk := smoothstep(0.0, 0.27, k)
		var rise := smoothstep(m, 1.0, k)
		_veil = dusk * (1.0 - rise)
		_dawn = sin(rise * PI) if k > m else 0.0
		text = smoothstep(0.17, 0.4, k) * (1.0 - smoothstep(m + 0.05, 0.97, k))
		if _report:
			_report.modulate.a = smoothstep(0.3, HOLD_AT, k)
	if _column:
		_column.modulate.a = text
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(NIGHT, VEIL * _veil))
	if _dawn > 0.0:
		# Morning light rises from the bottom edge as the dark lifts.
		var h := size.y * 0.8
		var top := Color(DAWN, 0.0)
		var low := Color(DAWN, 0.45 * _dawn)
		draw_polygon(PackedVector2Array([Vector2(0, size.y - h), Vector2(size.x, size.y - h), Vector2(size.x, size.y), Vector2(0, size.y)]),
			PackedColorArray([top, top, low, low]))
