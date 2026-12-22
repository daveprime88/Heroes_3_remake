extends Control
## The change of day over the whole screen. Dusk falls, the new day's number
## appears with a short morning report, and then morning lifts the dark.
##
## It lasts about 1.5 seconds, or 0.9 seconds for a night on a journey, so a
## walk of several days stays quick. With reduced motion the dark, the title
## and the report show at once and leave with one short fade. A tap ends it
## at once. The tap goes no further, so it never gives the map an order.
## The screen under it takes no input until it ends.

## Morning starts: the adventure screen fills the Moves bar in `seconds`.
signal morning(seconds: float)
signal finished

const NIGHT := Color(0.025, 0.035, 0.11)
const DAWN := Color(1.0, 0.8, 0.5)
## The darkest the night gets. The map stays faintly visible under it.
const VEIL := 0.9
## Seconds at normal speed.
const FULL := 1.5
const SHORT := 0.9
## The last part of a reduced-motion change, the only fade it has.
const STILL_FADE := 0.25
const MAX_LINES := 4

var day := 0
var lines: Array = []
var week_begins := false
var short := false
var still := false
var total := FULL
var t := 0.0
var _morning_sent := false
var _ended := false
var _veil := 0.0
var _dawn := 0.0
var _column: VBoxContainer
var _title: Label
var _week: Label
var _report: Label

## Sets the change up before it enters the tree. `scale` multiplies its length.
func setup(new_day: int, report_lines: Array, new_week: bool, is_short: bool, reduced: bool, scale: float = 1.0) -> void:
	day = new_day
	lines = report_lines.slice(0, MAX_LINES)
	week_begins = new_week
	short = is_short
	still = reduced
	total = (SHORT if short else FULL) * maxf(scale, 0.01)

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

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_column = UI.vbox(10)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.custom_minimum_size.x = minf(760.0, maxf(size.x - 120.0, 400.0))
	centre.add_child(_column)
	_title = UI.heading("Day %d" % day, 76, true)
	_column.add_child(_title)
	_week = UI.label("Week %d begins" % ((day - 1) / 7 + 1), 26, UI.GOLD)
	_week.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_week.visible = week_begins
	_column.add_child(_week)
	_report = UI.prose("\n".join(lines), 24)
	_report.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_report.visible = not lines.is_empty()
	_column.add_child(_report)
	for c in [_title, _week, _report]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(func(): _column.custom_minimum_size.x = minf(760.0, maxf(size.x - 120.0, 400.0)))
	_apply()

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

## The share of the change, from 0 to 1, at which morning begins.
func morning_at() -> float:
	return 1.0 - STILL_FADE / total if still else 0.73

func _gui_input(event: InputEvent) -> void:
	accept_event()
	if event is InputEventMouseButton and event.pressed:
		finish()

## How visible the title and the report are, from 0 to 1.
func text_alpha() -> float:
	return _column.modulate.a if _column else 0.0

## How dark the night is, from 0 to 1 of the full veil.
func veil() -> float:
	return _veil

func _apply() -> void:
	var k := clampf(t / total, 0.0, 1.0)
	var m := morning_at()
	if k >= m and not _morning_sent:
		_morning_sent = true
		morning.emit((1.0 - m) * total)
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
		_report.modulate.a = smoothstep(0.3, 0.5, k)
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
