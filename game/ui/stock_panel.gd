class_name StockPanel
extends RefCounted
## The panel behind the gold and material counters, on the map and in the
## town. For each material it shows the stock, what arrives each morning and
## from which site, and, once the Moonlit Market is open, a purchase of one.
## A purchase takes two taps, as every purchase in the town does. A purchase
## that would dip into the reserve asks first, as every purchase by the
## player does: the first tap opens the question, and the question is the
## second step.

const Forecast := preload("res://ui/town_forecast.gd")

## The wait before an armed purchase disarms, the same as the town's.
const ARM_MS := 8000
## A story choice's wait, which the panel's buttons share.
const CHOICE_DELAY_MS := preload("res://ui/dialogue.gd").CHOICE_DELAY_MS

## Opens the panel over `parent`. `gold_line` returns the line that heads
## it, such as "1,820 gold · +550 a day". `changed` runs after each purchase.
static func open(parent: Node, gold_line: Callable, changed: Callable) -> Control:
	var h := {"armed": "", "at": 0, "gold_line": gold_line}
	var col := UI.vbox(10)
	col.custom_minimum_size = Vector2(600, 0)
	col.add_child(UI.label("Gold and materials", 28, UI.GOLD))
	h["gold"] = UI.label("", 19, UI.INK)
	h["gold"].name = "GoldLine"
	col.add_child(h["gold"])
	var rows := UI.vbox(8)
	rows.name = "Rows"
	col.add_child(rows)
	var close := UI.button("Close", func(): h["ov"].queue_free(), 160)
	close.name = "Close"
	var foot := UI.hbox(12)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(close)
	col.add_child(foot)
	h["rows"] = rows
	h["changed"] = changed
	_fill(h)
	h["ov"] = UI.overlay(UI.panel(col))
	h["ov"].name = "StockPanel"
	h["ov"].set_meta("closable", true)
	parent.add_child(h["ov"])
	# The panel opens under the finger that tapped the counters. Its buttons
	# take a tap only after the same delay as a story choice.
	_hold(h["ov"])
	return h["ov"]

## Shuts the buttons of `ov` for a story choice's wait, because `ov` opens
## under the finger that opened it.
static func _hold(ov: Control) -> void:
	var gate := Timer.new()
	gate.one_shot = true
	gate.wait_time = CHOICE_DELAY_MS / 1000.0
	gate.autostart = true
	ov.set_meta("gated", true)
	gate.timeout.connect(func():
		ov.set_meta("gated", false)
		_gate(ov, false))
	ov.add_child(gate)
	_gate(ov, true)

static func _gate(n: Node, shut: bool) -> void:
	for c in n.get_children():
		if c is Button:
			(c as Button).mouse_filter = Control.MOUSE_FILTER_IGNORE if shut else Control.MOUSE_FILTER_STOP
		_gate(c, shut)

## One row for each material.
static func _fill(h: Dictionary) -> void:
	(h["gold"] as Label).text = (h["gold_line"] as Callable).call()
	var rows: VBoxContainer = h["rows"]
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	var state: Dictionary = Game.state
	var daily := Materials.daily(state)
	for key in Materials.keys():
		var row := UI.hbox(14)
		row.name = "Row_" + key
		var pic := TextureRect.new()
		pic.texture = ResourceArt.texture(key)
		pic.custom_minimum_size = Vector2(52, 52)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(pic)
		var words := UI.vbox(0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name := String(Materials.TABLE[key]["many"])
		words.add_child(UI.label("%s%s  %d" % [name.substr(0, 1).to_upper(), name.substr(1), Materials.have(state, key)], 22, UI.GOLD))
		var site := Materials.site_of(key)
		var site_name := String(Materials.TABLE[key]["site_name"])
		if int(daily.get(key, 0)) > 0:
			words.add_child(UI.label("+%d each morning from the %s" % [int(daily[key]), site_name], 17, UI.GREEN))
		else:
			words.add_child(UI.label("Win the %s for +%d each morning" % [site_name, int(site.get("daily", 0))], 17, UI.DIM))
		row.add_child(words)
		if Materials.market_open(state):
			row.add_child(_buy_button(h, key))
		rows.add_child(row)
	if not Materials.market_open(state):
		rows.add_child(UI.label("The Moonlit Market sells materials once it opens.", 17, UI.DIM))

static func _buy_button(h: Dictionary, key: String) -> Button:
	var price := int(Materials.MARKET[key])
	var b := UI.button("", func(): _tap_buy(h, key), 210)
	b.name = "Buy_" + key
	b.disabled = int(Game.state["gold"]) < price
	b.text = ("Tap again · %d gold" if h["armed"] == key else "Buy 1 · %d gold") % price
	return b

## The first tap arms the purchase, the second buys. An armed purchase
## disarms after ARM_MS.
static func _tap_buy(h: Dictionary, key: String) -> void:
	if h["ov"].get_meta("gated", false):
		return
	if Forecast.reserve_used(Game.state, int(Materials.MARKET[key])) > 0:
		h["armed"] = ""
		_fill(h)
		_ask(h, key)
		return
	if h["armed"] != key:
		h["armed"] = key
		var stamp := Time.get_ticks_msec()
		h["at"] = stamp
		_fill(h)
		var tree: SceneTree = Engine.get_main_loop()
		tree.create_timer(ARM_MS / 1000.0).timeout.connect(func():
			if is_instance_valid(h["ov"]) and h["armed"] == key and h["at"] == stamp:
				h["armed"] = ""
				_fill(h))
		return
	h["armed"] = ""
	_buy(h, key)

static func _buy(h: Dictionary, key: String) -> void:
	if Town.trade(Game.state, key):
		Game.save()
		(h["changed"] as Callable).call()
	_fill(h)

## The reserve question over the panel, with the exact amounts, in the words
## of the town's question. Keep my reserve buys nothing. Its buttons wait as
## the panel's do, so the tap that opened it cannot answer it.
static func _ask(h: Dictionary, key: String) -> void:
	var q := {}
	var col := UI.vbox(14)
	col.custom_minimum_size = Vector2(600, 0)
	col.add_child(UI.label("Use your reserve?", 26, UI.GOLD))
	col.add_child(UI.label(Forecast.trade_question(Game.state, key, 1), 19, UI.INK, true))
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_END
	var keep := UI.button("Keep my reserve", func():
		if not q["ov"].get_meta("gated", false):
			q["ov"].queue_free(), 220)
	keep.name = "Keep"
	row.add_child(keep)
	var yes := UI.button("Buy anyway", func():
		if q["ov"].get_meta("gated", false):
			return
		q["ov"].queue_free()
		_buy(h, key), 200)
	yes.name = "BuyAnyway"
	row.add_child(yes)
	col.add_child(row)
	q["ov"] = UI.overlay(UI.panel(col), 0.55)
	q["ov"].name = "ReserveQuestion"
	h["ov"].add_child(q["ov"])
	_hold(q["ov"])

## Android Back over `parent`, the map or the town. An open reserve question
## closes as Keep my reserve closes it, and buys nothing. Without a question,
## the panel closes. Returns false when no panel is open.
static func back(parent: Node) -> bool:
	var ov := parent.get_node_or_null("StockPanel")
	if ov == null or ov.is_queued_for_deletion():
		return false
	var q := ov.get_node_or_null("ReserveQuestion")
	if q != null and not q.is_queued_for_deletion():
		q.queue_free()
	else:
		ov.queue_free()
	return true

## The three materials in a row: each picture, its stock and, with `income`,
## the green "+n" that arrives each morning. Its width follows its numbers.
class Strip extends Control:
	var icon := 26.0
	var text_px := 20
	var income := true
	const GAP := 14.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## The parts of the strip, as [key, stock text, income text, width].
	func _parts() -> Array:
		var font := get_theme_default_font()
		var daily := Materials.daily(Game.state) if income else {}
		var out := []
		for key in Materials.keys():
			var n := str(Materials.have(Game.state, key))
			var plus := ("+%d" % int(daily[key])) if int(daily.get(key, 0)) > 0 else ""
			var w := icon + 5.0 + font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px).x
			if plus != "":
				w += 4.0 + font.get_string_size(plus, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px - 4).x
			out.append([key, n, plus, w])
		return out

	## Sets the width the numbers need and draws again.
	func refresh() -> void:
		var w := 0.0
		for p in _parts():
			w += float(p[3]) + GAP
		custom_minimum_size = Vector2(maxf(0.0, w - GAP), icon)
		queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		var x := 0.0
		var y := (size.y - icon) / 2.0
		var base := (size.y + font.get_ascent(text_px) - font.get_descent(text_px)) / 2.0
		for p in _parts():
			var tex := ResourceArt.texture(p[0])
			if tex != null:
				var sz := tex.get_size()
				var w := icon * sz.x / sz.y
				draw_texture_rect(tex, Rect2(x + (icon - w) / 2.0, y, w, icon), false)
			var tx := x + icon + 5.0
			draw_string(font, Vector2(tx, base), p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, text_px, UI.INK)
			if p[2] != "":
				tx += font.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, text_px).x + 4.0
				draw_string(font, Vector2(tx, base), p[2], HORIZONTAL_ALIGNMENT_LEFT, -1, text_px - 4, UI.GREEN)
			x += float(p[3]) + GAP
