extends Control
## The change of day over the whole screen. Dusk falls, the new day's number
## appears with a short morning report, and then morning lifts the dark.
##
## The report is pictures with numbers: a coin with the gold that came in,
## the week's recruits that are still ready to hire, as troop tiles with
## their counts, a building that Hester built as its picture with its name and
## what it gives, and the troops she hired, which wait in town. Only news with
## no picture stays a short line of text. On a day that starts no week, one
## line under the day says how many days remain until the next recruits.
##
## It lasts about 1.5 seconds, or 0.9 seconds for a night on a journey, so a
## walk of several days stays quick. A night that brings more than gold holds
## the report for HOLD seconds more, so the player can read it. With reduced
## motion the dark, the title and the report show at once and leave with one
## short fade. A tap ends it at once, but only TAP_DELAY_MS after it starts,
## so the second tap of a double tap on End day cannot skip the report. The
## tap goes no further, so it never gives the map an order. The screen under
## it takes no input until it ends.
##
## While the app is away, as after Home on a phone, the change stands still.
## When the app comes back, the report shows in full again and holds for
## HOLD + RETURN_HOLD seconds, so a player who left during it still reads it.

## Morning starts: the adventure screen fills the Moves bar in `seconds`.
signal morning(seconds: float)
signal finished

const UnitTile := preload("res://ui/unit_tile.gd")
const Icon := preload("res://ui/town_icon.gd")
const BuildingPicture := preload("res://ui/building_picture.gd")
const TownBuildings := preload("res://ui/town_buildings.gd")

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
## A press this soon after the change starts does not end it.
const TAP_DELAY_MS := 400
## Seconds the report holds after the app comes back, on top of HOLD. A phone
## can show a black screen for about a second as it comes back.
const RETURN_HOLD := 1.0
## The longest step of one frame, in seconds. The first frame after the app
## comes back can report the whole time away.
const MAX_STEP := 0.1
## The colour of the gold that Hester spent.
const SPENT := Color(0.94, 0.62, 0.5)
## The captions over the troop groups. The week's recruits wait in the town
## until someone hires them. Hired troops stay in the town until they are
## sent to the army. Neither group is in the army yet.
const READY_CAPTION := "Ready to hire"
const HIRED_CAPTION := "Hired in town"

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
var _opened_ms := 0
## The length multiplier from `setup()`, and true while the app is away.
var _scale := 1.0
var _away := false
var _morning_sent := false
var _ended := false
var _veil := 0.0
var _dawn := 0.0
var _column: VBoxContainer
var _title: Label
var _week: Label
var _recruits: Label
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
	_scale = k
	base = (SHORT if short else FULL) * k
	hold = HOLD * k if has_news(entries) else 0.0
	total = base + hold

## True if the report holds more than the gold line.
static func has_news(report_items: Array) -> bool:
	for e in report_items:
		if e["kind"] != "gold":
			return true
	return false

## The morning report from the news of `Game.end_day()` as entries for
## pictures, in this order:
## {"kind": "gold", "amount": n}
## {"kind": "materials", "stock": {material: count}}, what the sites sent
## {"kind": "recruits", "troops": {type: count}}, new recruits in Saltmere
## {"kind": "built", "key": building key, "name": name}, one for each
##   building. A dwelling also has "troops": {type: count}, its first recruits.
## {"kind": "hired", "troops": {type: count}}, all that Hester hired
## {"kind": "waits", "key": building key, "missing": {material: n}, "text":
##   line}, when Hester waits for materials (`waits_line()`). The news line
##   may also say what she keeps (`Town.waits_news()`).
## {"kind": "text", "text": line}, news that has no picture
## `add_spending()` can add {"kind": "spent", "amount": n} after the gold.
## `growth` is the weekly growth of the dwellings before the night, which is
## the growth the night added. `state` is the save after the night. It says
## which sites Saltmere owns and whether the market is open. Without it,
## `Game.state` does.
static func items(news: Array, growth: Dictionary, state: Dictionary = {}) -> Array:
	var gold := 0
	var recruits := {}
	var built: Array = []
	var hired := {}
	var sent := {}
	var waits: Array = []
	var text: Array = []
	var income := RegEx.create_from_string("^Day \\d+: \\+(\\d+) gold\\.$")
	var mine := RegEx.create_from_string("^The salt mine sent (\\d+) gold\\.$")
	var hire := RegEx.create_from_string("^Hester hired (\\d+) (.+) for the garrison\\.$")
	# "Hester built the Town Hall. ..." or, for a dwelling, "Hester built the
	# Briar Range, and 6 Briar Scouts arrived. ..." (see `Town.process_days()`).
	var building := RegEx.create_from_string("^Hester built the (.+?)(?:, and (\\d+) (.+) arrived)?\\.(?: |$)")
	for n in news:
		var line := String(n)
		var m := income.search(line)
		if m == null:
			m = mine.search(line)
		if m:
			gold += int(m.get_string(1))
			continue
		var got := Materials.parse_news(line)
		if not got.is_empty():
			sent[got["key"]] = int(sent.get(got["key"], 0)) + int(got["amount"])
			continue
		if line.begins_with("A new week"):
			for k in growth:
				if int(growth[k]) > 0:
					recruits[k] = int(recruits.get(k, 0)) + int(growth[k])
			continue
		m = building.search(line)
		if m:
			var name := m.get_string(1)
			var key := ""
			for b in Town.BUILDINGS:
				if Town.BUILDINGS[b]["name"] == name:
					key = b
			var first := {}
			if m.get_string(2) != "":
				var kind := _troop_kind(int(m.get_string(2)), m.get_string(3))
				if kind != "":
					first[kind] = int(m.get_string(2))
				else:
					key = ""
			if key != "":
				var entry := {"kind": "built", "key": key, "name": name}
				if not first.is_empty():
					entry["troops"] = first
				built.append(entry)
				continue
		m = hire.search(line)
		if m:
			var count := int(m.get_string(1))
			var kind := _troop_kind(count, m.get_string(2))
			if kind != "":
				hired[kind] = int(hired.get(kind, 0)) + count
				continue
		var wait := Town.parse_waits_news(line)
		if not wait.is_empty():
			var st: Dictionary = state if not state.is_empty() else Game.state
			waits.append({"kind": "waits", "key": wait["key"], "missing": wait["missing"],
				"text": waits_line(wait["missing"], st, wait.get("kept", {}), wait.get("aim", ""))})
			continue
		text.append(line)
	var out: Array = []
	if gold > 0:
		out.append({"kind": "gold", "amount": gold})
	if not sent.is_empty():
		out.append({"kind": "materials", "stock": sent})
	if not recruits.is_empty():
		out.append({"kind": "recruits", "troops": recruits})
	out.append_array(built)
	if not hired.is_empty():
		out.append({"kind": "hired", "troops": hired})
	out.append_array(waits)
	for line in text:
		out.append({"kind": "text", "text": line})
	return out

## Where each material comes from, for the line on a morning when Hester
## waits for materials. The places are those of the hint on the map.
const SOURCE := {"timber": "the sawmill north of Saltmere", "stone": "the quarry south of the fog",
	"bronze": "the bell foundry east of the river"}
## The same sites by name alone: a site that Saltmere owns, and every site in
## a line that would be too long with SOURCE.
const SITE := {"timber": "the sawmill", "stone": "the quarry", "bronze": "the bell foundry"}
## The most characters in the line. At the report's size, 100 characters fit
## one line of the report at 1280 by 720.
const WAITS_CHARS := 100

## The line for a morning on which Hester has the gold for a building but
## waits for `missing` ({material: n}): what she waits for and where it comes
## from, such as "Hester waits for 2 timber. The sawmill north of Saltmere has
## it." A site that Saltmere owns sends more each morning. The market counts
## once it is open. `state` says which sites Saltmere owns. A line longer than
## WAITS_CHARS names the sites without where they lie, and if it is still too
## long, it names every site and the market as places that have them.
## When the stock holds `kept` ({material: n}) of what is missing, and the
## plan keeps it for `aim`, the line says so first, such as "Hester keeps 2
## bell bronze for a Bell Warden and waits for 1 more." Such a line leaves out
## where the material comes from when that does not fit.
static func waits_line(missing: Dictionary, state: Dictionary, kept: Dictionary = {}, aim := "") -> String:
	var line := ""
	for form in 4 if not kept.is_empty() else 3:
		line = _waits_line(missing, state, form, kept, aim)
		if line.length() <= WAITS_CHARS:
			break
	return line

## `waits_line()` in one form. Form 0 says where an unowned site lies, form 1
## names the sites alone, form 2 also counts an owned site as a place, and
## form 3 names no place.
static func _waits_line(missing: Dictionary, state: Dictionary, form: int, kept: Dictionary = {}, aim := "") -> String:
	var head := "Hester waits for %s." % Materials.price_text(missing)
	if not kept.is_empty():
		var more: Array = []
		for k in Materials.keys():
			if missing.has(k):
				if not kept.has(k):
					more.append(Materials.amount_text(k, int(missing[k])))
				elif missing.size() == 1:
					more.append("%d more" % int(missing[k]))
				else:
					more.append(Materials.more_needed_text(k, int(missing[k])).trim_suffix(" needed"))
		head = "Hester keeps %s for %s and waits for %s." % [Materials.price_text(kept), aim, _listed(more)]
	if form == 3:
		return head
	var owned: Array = []
	var places: Array = []
	for k in Materials.keys():
		if not missing.has(k):
			continue
		if form < 2 and Materials.claimed(state, String(Materials.TABLE[k]["site"])):
			owned.append(SITE[k])
		else:
			places.append(SOURCE[k] if form == 0 else SITE[k])
	var sites := places.size()
	if Materials.market_open(state):
		places.append("the market")
	var parts: Array = []
	if not owned.is_empty():
		parts.append("%s %s more each morning" % [_listed(owned), "sends" if owned.size() == 1 else "send"])
	if not places.is_empty():
		var what := "it" if missing.size() == 1 else "them"
		if not owned.is_empty() and sites > 0:
			what = "the rest"
		parts.append("%s %s %s" % [_listed(places), "has" if places.size() == 1 else "have", what])
	var where := ", and ".join(parts) + "."
	return "%s %s" % [head, where[0].to_upper() + where.substr(1)]

## "a", "a and b" or "a, b and c".
static func _listed(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, -1)) + " and " + names[-1]

## Adds {"kind": "spent", "amount": n} after the gold entry when Hester
## spent gold in the night, so the report says why the counter rises less
## than the income, or goes down. `before` and `after` are the gold before
## and after the night.
static func add_spending(report: Array, before: int, after: int) -> void:
	var came := 0
	var at := 0
	for i in report.size():
		if report[i]["kind"] == "gold":
			came = int(report[i]["amount"])
			at = i + 1
	var spent := before + came - after
	if spent > 0:
		report.insert(at, {"kind": "spent", "amount": spent})

## The report of the morning of `state["day"]` again, as `items()` and
## `add_spending()` made it, from what the save keeps: the town's news lines
## from that day's gold line on, and the salt mine's gold. The gold that
## Hester spent is the price of what she built and hired. Returns [] when the
## save no longer holds that day's news.
static func last_morning(state: Dictionary) -> Array:
	var town: Dictionary = state["town"]
	var lines: Array = town["news"]
	var head := "Day %d:" % int(state["day"])
	var from := -1
	for i in range(lines.size() - 1, -1, -1):
		if String(lines[i]).begins_with(head):
			from = i
			break
	if from < 0:
		return []
	var news: Array = lines.slice(from)
	if int(state["mines"]) > 0:
		news.push_front("The salt mine sent %d gold." % (int(state["mines"]) * 200))
	# The week's growth comes before the night's building, so it is the
	# growth of the town without what Hester built that night.
	var before: Dictionary = town.duplicate(true)
	var spent := 0
	for e in items(news, {}, state):
		if e["kind"] == "built":
			before["built"].erase(e["key"])
			spent += int(Town.BUILDINGS[e["key"]]["cost"])
		elif e["kind"] == "hired":
			for k in e["troops"]:
				spent += int(Creatures.t(k)["cost"]) * int(e["troops"][k])
	var report := items(news, Town.weekly_growth(before), state)
	var came := 0
	for e in report:
		if e["kind"] == "gold":
			came = int(e["amount"])
	var after := int(state["gold"])
	add_spending(report, after - came + spent, after)
	return report

## `n` with commas between groups of three digits, as the gold counter shows it.
static func _grouped(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

## The creature type that `Creatures.group_text()` names as `count` and
## `name`, such as 6 and "Briar Scouts", or "" if none does.
static func _troop_kind(count: int, name: String) -> String:
	for k in Creatures.TYPES:
		if Creatures.group_text(k, count) == "%d %s" % [count, name]:
			return k
	return ""

func _ready() -> void:
	_opened_ms = Time.get_ticks_msec()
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
	# On the other days of a week, one line says when the next recruits come.
	_recruits = UI.label(recruits_line(day), 22, UI.INK)
	_recruits.name = "RecruitsIn"
	_recruits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_recruits.visible = not week_begins
	_column.add_child(_recruits)
	_report = _build_report()
	_report.visible = not entries.is_empty()
	_column.add_child(_report)
	for c in [_title, _week, _recruits]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ignore_mouse(_report)
	resized.connect(func(): _column.custom_minimum_size.x = _width())
	_apply()

## The days from the morning of `on_day` to the next week's recruits, as
## "Recruits tomorrow" or "Recruits in 3 days". A week begins on days 1, 8,
## 15 and so on.
static func recruits_line(on_day: int) -> String:
	var days := 7 - (on_day - 1) % 7
	return "Recruits tomorrow" if days == 1 else "Recruits in %d days" % days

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
	var gold_row: HBoxContainer
	for e in entries:
		match e["kind"]:
			"gold":
				gold_row = UI.hbox(12)
				gold_row.alignment = BoxContainer.ALIGNMENT_CENTER
				_coin = Icon.new("coin", 46.0)
				gold_row.add_child(_coin)
				var amount := UI.label("+%s" % _grouped(int(e["amount"])), 36, UI.GOLD)
				amount.add_theme_font_override("font", UI.typeface(UI.DISPLAY, 700))
				gold_row.add_child(amount)
				box.add_child(gold_row)
			"spent":
				# What Hester spent sits beside the income, as a coin with a minus.
				if gold_row == null:
					gold_row = UI.hbox(12)
					gold_row.alignment = BoxContainer.ALIGNMENT_CENTER
					box.add_child(gold_row)
				var gap := Control.new()
				gap.custom_minimum_size.x = 22
				gold_row.add_child(gap)
				var spent_coin := Icon.new("coin", 34.0)
				spent_coin.modulate = Color(1, 1, 1, 0.75)
				spent_coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				gold_row.add_child(spent_coin)
				var minus := UI.label("−%s" % _grouped(int(e["amount"])), 30, SPENT)
				minus.name = "Spent"
				minus.add_theme_font_override("font", UI.typeface(UI.DISPLAY, 700))
				minus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				gold_row.add_child(minus)
			"materials":
				box.add_child(_materials_row(e["stock"]))
			"recruits":
				var ready := still_for_hire(e["troops"], _hired())
				if not ready.is_empty():
					groups.add_child(_group(READY_CAPTION, _tiles(ready)))
			"hired":
				groups.add_child(_group(HIRED_CAPTION, _tiles(e["troops"])))
			"built":
				var pic := BuildingPicture.new(String(e["key"]), "plain", BUILDING.x, BUILDING.y)
				var col := UI.vbox(4)
				col.add_child(pic)
				var name := UI.label(String(e["name"]), 18, UI.INK)
				name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				col.add_child(name)
				# What the building gives, as its card in the town shows it.
				var gives := TownBuildings.benefit_row(String(e["key"]))
				gives.alignment = BoxContainer.ALIGNMENT_CENTER
				col.add_child(gives)
				var content: Control = col
				# A new dwelling's first recruits stand beside it. Their tile
				# is the unit picture, so the row under the name keeps only
				# "+4 a week".
				if not e.get("troops", {}).is_empty():
					var unit := gives.get_node_or_null("Unit")
					if unit != null:
						gives.remove_child(unit)
						unit.free()
					content = UI.hbox(12)
					content.add_child(col)
					var tiles := _tiles(e["troops"])
					tiles.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
					content.add_child(tiles)
				groups.add_child(_group("Hester built", content))
	if groups.get_child_count() > 0:
		box.add_child(groups)
	else:
		groups.free()
	for e in entries:
		if e["kind"] == "waits" or e["kind"] == "text":
			var line := UI.prose(String(e["text"]), 22)
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(line)
	return box

## What the sites sent in the night: each material's picture and "+n", in
## one centred row under the gold.
static func _materials_row(stock: Dictionary) -> HBoxContainer:
	var row := UI.hbox(30)
	row.name = "MaterialsRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for key in Materials.keys():
		if int(stock.get(key, 0)) <= 0:
			continue
		var part := UI.hbox(10)
		part.name = "Got_" + key
		var pic := TextureRect.new()
		pic.texture = ResourceArt.texture(key)
		pic.custom_minimum_size = Vector2(MATERIAL_ICON, MATERIAL_ICON)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		part.add_child(pic)
		var n := UI.label("+%d" % int(stock[key]), 32, UI.INK)
		n.add_theme_font_override("font", UI.typeface(UI.DISPLAY, 700))
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		part.add_child(n)
		row.add_child(part)
	return row

## The size of a material's picture in the morning report.
const MATERIAL_ICON := 46.0

## The troops that Hester hired in the night, by type, or {}.
func _hired() -> Dictionary:
	for e in entries:
		if e["kind"] == "hired":
			return e["troops"]
	return {}

## The week's `recruits` that are still for hire after Hester hired `hired`
## on the same night, by type. A type with none left is left out.
static func still_for_hire(recruits: Dictionary, hired: Dictionary) -> Dictionary:
	var out := {}
	for k in recruits:
		var n := int(recruits[k]) - int(hired.get(k, 0))
		if n > 0:
			out[k] = n
	return out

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
	if not _away:
		advance(minf(delta, MAX_STEP))

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_away = true
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			if _away:
				_away = false
				come_back()

## Shows the report in full again and holds it for HOLD + RETURN_HOLD
## seconds, as when the app comes back. A tap ends it only TAP_DELAY_MS
## later, as at the start.
func come_back() -> void:
	if _ended:
		return
	_opened_ms = Time.get_ticks_msec()
	hold = (HOLD + RETURN_HOLD) * _scale
	total = base + hold
	t = 0.0 if still else HOLD_AT * base
	_apply()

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
	if event is InputEventMouseButton and event.pressed and Time.get_ticks_msec() - _opened_ms >= TAP_DELAY_MS:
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
