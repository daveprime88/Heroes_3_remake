extends Control
## The adventure screen: the map, the objective, and an atlas sidebar with the
## minimap, the hero, the army and the main buttons. Walking happens here.
## Everything the walk reaches goes to `main` through the `reached` signal.
##
## A walk that needs more than today's moves becomes a journey. The journey
## keeps its destination across rests. When the hero runs out of moves, one
## "Camp and walk on" tap ends the day and walks the next day's part. It never
## ends more than one day, and it stops for guards, stories, closed roads and
## longer detours.

signal reached(result: String, obj: Dictionary)
signal open_town
signal open_journal
signal open_menu
signal day_ended(news: Array)

const Minimap := preload("res://ui/minimap.gd")
const Journey := preload("res://ui/journey.gd")
const HeroSheet := preload("res://ui/hero_sheet.gd")
const DayChange := preload("res://ui/day_change.gd")
const NewMark := preload("res://ui/new_mark.gd")
const UnitTile := preload("res://ui/unit_tile.gd")

## Sidebar width limits. The sidebar takes about a fifth of the screen.
const PANEL_MIN := 300.0
const PANEL_MAX := 344.0
const HINT := "Tap a place to see the way. Tap it again to go."
## The start of the hint line while End day waits for a second tap.
const REST_WARNING := "You still have "
## Short hints for a beginner. Each shows once, and the save records it.
## HINT is the first hint of all. The end_day and town hints show on the hint
## line after a walk, once no scene covers the map. The guard hint shows in
## the first Fight or Not yet panel.
const HINTS := {
	"guard": "You can fight now, or tap Not yet to step back and get ready.",
	"end_day": "You are out of moves, so tap End day to rest until morning.",
	"town": "Saltmere has gold to spend. Tap Town, and Hester can build and hire for you.",
}
## The town hint when the Town button shows a gold ring: every purchase would
## spend part of the reserve, so Hester would buy nothing.
const TOWN_RESERVE_HINT := "Saltmere can spend only from the reserve. Tap Town to see what it can buy."
const FRAME_GOLD := Color(0.86, 0.68, 0.36)
const FRAME_DARK := Color(0.3, 0.19, 0.08)
## A walk that passes this close to a candle with an unseen memory names the
## candle once on the hint line, in tiles each way.
const CANDLE_NOTICE := 2
## Taps on the map and the sidebar wait this long after the change of day
## ends, in milliseconds. `_tap_shield` takes them meanwhile.
const TAP_GRACE_MS := 350
var _tap_shield: Control
## The save key for the day whose morning report shows now. The change of
## day sets it, and its end removes it. A save without it, as from an older
## version, has no report waiting.
const REPORT_KEY := "report_day"
## The save key for the planned journey: {"goal": [x, y], "target_id": id or
## "", "label": name}. It changes with `journey`. A save without it, as from
## an older version, has no journey.
const JOURNEY_KEY := "journey"
## The lanterns that the map showed lit when the sidebar last refreshed.
var _lanterns_seen := -1
## Seconds a coin takes to fly to the gold figure, and the gap between coins.
const COIN_FLIGHT := 0.6
const COIN_GAP := 0.07
## The height of the lanterns and candles in the sidebar.
const TRACKER_H := 32.0
## The height of their row. With the gap above and below it, the row takes a
## tap across at least UI.TOUCH pixels.
const TRACKER_ROW_H := 46.0
## Where the sidebar has room to spare, a touch area grows to this height,
## about 48 Android dp on a Pixel 6a.
const TOUCH_ROOMY := 84.0
## The shortest that the army cells get, when a journey and seven stacks fill
## the sidebar.
const ARMY_MIN_H := 58.0
## The tallest the minimap grows. On a wide screen the look buttons take the
## width it leaves, so the lanterns, candles and materials fit under the army.
const MINIMAP_MAX_H := 128.0

var map: Control
var minimap: Control
## The destination that survives rests: goal (tile), target_id (object id or
## ""), label (what the player called it) and expected (moves the remaining
## route cost when the journey last stopped). Empty when there is none.
## The game keeps the goal, the target and the label under JOURNEY_KEY, so
## the way is there again after Continue.
var journey: Dictionary = {}:
	set(v):
		journey = v
		_keep_journey()
## Seconds per step while walking. Tests set 0 to walk without waiting.
var walk_step_time := -1.0
## Multiplies the length of the change of day. Tests set 0 to skip it.
var day_change_scale := 1.0

var _side: PanelContainer
var _top: PanelContainer
var _bottom: PanelContainer
var _objective: Label
var _info: Label
var _toast: Label
var _toast_t := 0.0
## The plate under the toast, and the big-map point it floats over, or
## (-1, -1) for the top of the map.
var _toast_plate: PanelContainer
var _toast_icon: TextureRect
## The size of the picture in a toast.
const TOAST_ICON := 34.0
var _toast_at := Vector2(-1, -1)
## `Engine.get_process_frames()` when the toast could last be seen, or -1
## while a page covers the map. The toast's time runs from the second frame
## after that. The first frame draws the map and the toast, and on a slow
## phone a new map's first frame is long, so its time does not count.
var _toast_seen := -1
## How far above its point a toast's plate ends, so it clears the hero.
const TOAST_ABOVE := 58.0
var _route_marks: Control
var _hero_card: PanelContainer
var _hero_portrait_slot: Control
var _hero_name: Label
var _hero_level: Label
var _xp_bar: Control
var _day: Label
var _gold: Label
## The gold that arrives each morning, as the sidebar shows it.
var _gold_income := 0
## The day, gold and material counters, and the row of materials in it.
var _stock_area: VBoxContainer
var _stock_row: Control
## The height of the material row: its pictures are STOCK_ICON tall.
const STOCK_ROW_H := 28.0
const STOCK_ICON := 26.0
var _moves_bar: Control
var _mana_bar: Control
var _army_strip: Control
var _comp_faces: VBoxContainer
var _spells: Label
## The gold mark beside the spells while the hero knows a spell whose card
## the player has not yet seen in the spellbook.
var _spell_mark: Control
var _spell_names: Array = []
var _action: PanelContainer
var _action_text: Label
var _action_btn: Button
var _cancel_btn: Button
var _end_day_btn: Button
var _town_btn: Button
## True while the Town button wears its gold frame.
var _town_glow := false
## True while the End day button wears its gold frame.
var _end_day_glow := false
## A walk has ended, and its hint waits until no scene covers the map. The
## count of frames in a row with a clear map, the walk's day news, and the
## candle that the walk passed close to, or "".
var _hint_due := false
var _hint_clear := 0
var _hint_summary := ""
var _hint_candle := ""
var _end_day_armed := false
## True while the way drawn on the map is the one that Goal planned and the
## view still shows the goal, so the next Goal tap walks it. When the goal
## stands next to the hero, `_goal_use` holds its id and the next Goal tap
## uses it, as a tap on it does.
var _goal_armed := false
var _goal_use := ""
## The camera position that shows the goal Goal armed.
var _goal_cam := Vector2.ZERO
## The objective's text when the sidebar last refreshed, so advice about an
## objective that is done can go.
var _objective_was := ""
## The glide of the last look, while it runs.
var _look_tween: Tween
var _busy := false
## True after the player was told that a longer route replaced the planned one.
var _detour := false
## Troops that joined at the last signal post or town, shown as badges.
var _joined: Dictionary = {}
## What the walk under way collected at stations with Auto-send, as one line
## for the hint, or "". The card that shows the troops as they join.
var _passing_text := ""
var _joined_card: Control
## True while the walk uses the station that it already collected from, so
## an empty call there keeps the hint line.
var _after_passing := false
## Seconds that the joined card stays, and its fade.
const JOINED_HOLD := 2.4
const JOINED_FADE := 0.4
var _panel_w := PANEL_MAX
var _since_side := 0.0
var _seen: Array = []
var _marks_cam := Vector2(INF, INF)
var _portrait_key := ""
## The change of day while it shows, and the moves the Moves bar shows until
## morning fills it. A negative value shows the hero's moves.
var _day_change: Control
## True while the change of day on screen replays a report after Continue.
var _replaying := false
var _moves_shown := -1.0
var _moves_fill: Tween
## Three lanterns and four candle memories under the army.
var _tracker: Control
## The Hero and Goal buttons beside the minimap.
var _look_buttons: Array = []
## The small gold dot on the Town button: something in town can be bought.
var _town_dot: Control
## The gold the counter last settled on, the place on screen where the next
## gold comes from, and the coins in flight to the counter.
var _gold_last := -1
var _gold_from := Vector2(-1, -1)
var _coin_layer: Control
var _coins: Array = []
var _coin_t := 0.0
var _gold_before := 0
var _gold_after := 0
var _gold_flash := 0.0
## True from the start of a night until the change of day shows, so the
## night's gold waits for morning.
var _night := false
## The last night's news as one line for the hint line, or "".
var _night_news := ""
## The hint line's words for the route that the map shows, or "". When the
## route goes and the line still says them, the line goes back to HINT.
var _route_hint := ""
## The last `_say()`: its news, its text and the words it showed, so that a
## new width of the hint line can fit the news again. [] when none shows.
var _said: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map = preload("res://ui/map_view.gd").new()
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.offset_right = -_panel_w
	add_child(map)
	map.walk_requested.connect(_walk)
	map.object_tapped.connect(_use_object)
	map.info.connect(_on_map_info)
	map.hero_tapped.connect(_on_hero_tapped)
	map.route_planned.connect(_on_route_planned)
	map.preview_changed.connect(_on_preview_changed)

	_route_marks = Control.new()
	_route_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route_marks.clip_contents = true
	_route_marks.draw.connect(_draw_route_marks)
	_route_marks.draw.connect(_draw_candle_mark)
	add_child(_route_marks)

	_top = UI.panel(null, Color(0.06, 0.08, 0.14, 0.88))
	_compact(_top, 14, 8)
	_top.gui_input.connect(_tap_handler(func(): look_at_goal()))
	_objective = UI.label("", 20, UI.GOLD, true)
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(_objective)
	add_child(_top)

	_bottom = UI.panel(null, Color(0.06, 0.08, 0.14, 0.84))
	_compact(_bottom, 14, 8)
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info = UI.label(HINT, 18, UI.INK, true)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.max_lines_visible = 2
	_info.resized.connect(_on_info_resized)
	_bottom.add_child(_info)
	add_child(_bottom)

	# The toast sits on a parchment plate like the map's place names.
	_toast = UI.label("", 18, Color(0.27, 0.17, 0.08))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_plate = PanelContainer.new()
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.94, 0.87, 0.7)
	plate.border_color = Color(0.55, 0.4, 0.22)
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(3)
	plate.content_margin_left = 12
	plate.content_margin_right = 12
	plate.content_margin_top = 4
	plate.content_margin_bottom = 4
	plate.shadow_color = Color(0, 0, 0, 0.35)
	plate.shadow_size = 3
	plate.shadow_offset = Vector2(1.5, 2.5)
	_toast_plate.add_theme_stylebox_override("panel", plate)
	_toast_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A gain of a material shows its picture before the words.
	var toast_row := UI.hbox(8)
	toast_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_icon = TextureRect.new()
	_toast_icon.custom_minimum_size = Vector2(TOAST_ICON, TOAST_ICON)
	_toast_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_toast_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_toast_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_icon.visible = false
	toast_row.add_child(_toast_icon)
	_toast.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toast_row.add_child(_toast)
	_toast_plate.add_child(toast_row)
	_toast_plate.visible = false
	add_child(_toast_plate)

	_build_sidebar()
	_coin_layer = Control.new()
	_coin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_coin_layer.draw.connect(_draw_coins)
	add_child(_coin_layer)
	resized.connect(_layout)
	_layout()
	Game.changed.connect(_refresh)
	_refresh()
	Sound.music_for("map", Game.state)
	_restore_journey()
	_replay_morning.call_deferred()

## Smaller margins than the shared panel, so the sidebar keeps its room for
## the minimap and the army.
func _compact(p: PanelContainer, h: int, v: int) -> void:
	var box: StyleBox = p.get_theme_stylebox("panel").duplicate()
	box.content_margin_left = h
	box.content_margin_right = h
	box.content_margin_top = v
	box.content_margin_bottom = v
	p.add_theme_stylebox_override("panel", box)

## A gui_input handler that calls `cb` on a tap, and ignores drags.
func _tap_handler(cb: Callable) -> Callable:
	var st := {"at": Vector2.ZERO, "down": false}
	return func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				st["down"] = true
				st["at"] = event.position
			elif st["down"]:
				st["down"] = false
				if event.position.distance_to(st["at"]) < 24.0:
					Sound.sfx("tap")
					cb.call()

static func _ignore_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse(c)

# --- Sidebar -------------------------------------------------------------

func _build_sidebar() -> void:
	_side = UI.panel(null, Color(0.09, 0.07, 0.06, 0.98))
	_compact(_side, 12, 10)
	add_child(_side)
	var decor := Control.new()
	decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	decor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	decor.draw.connect(func(): _draw_side_decor(decor))
	_side.resized.connect(decor.queue_redraw)

	var col := UI.vbox(5)
	_side.add_child(col)

	# The minimap, with the two look buttons beside it.
	var mrow := UI.hbox(6)
	minimap = Minimap.new()
	minimap.map = map
	minimap.look_requested.connect(func(px): look_at_world(px, false))
	mrow.add_child(minimap)
	var looks := UI.vbox(6)
	looks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_look_buttons = [_icon_button("Hero", "hero", func(): look_at_hero()), _icon_button("Goal", "goal", func(): look_at_goal())]
	for b in _look_buttons:
		looks.add_child(b)
	mrow.add_child(looks)
	col.add_child(mrow)

	# The hero: portrait, name, level and progress. A tap opens the sheet.
	var hrow := UI.hbox(10)
	_hero_portrait_slot = Control.new()
	_hero_portrait_slot.custom_minimum_size = Vector2(64, 64)
	hrow.add_child(_hero_portrait_slot)
	var who := UI.vbox(1)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_name = UI.label("", 22, UI.GOLD)
	who.add_child(_hero_name)
	_hero_level = UI.label("", 16, UI.INK)
	who.add_child(_hero_level)
	_xp_bar = _bar(Color(0.95, 0.76, 0.36))
	who.add_child(_xp_bar)
	_spells = UI.label("", 15, UI.BLUE)
	_spells.clip_text = true
	_spells.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_spells.custom_minimum_size.x = 40
	_spells.resized.connect(_fit_spells)
	_spells.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A gold mark before the spells while one is new to the spellbook.
	var spell_row := UI.hbox(4)
	spell_row.name = "SpellRow"
	_spell_mark = NewMark.new(20.0)
	_spell_mark.visible = false
	spell_row.add_child(_spell_mark)
	spell_row.add_child(_spells)
	who.add_child(spell_row)
	hrow.add_child(who)
	# Companions travel with the army. Their faces sit at the card's edge.
	_comp_faces = UI.vbox(4)
	_comp_faces.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(_comp_faces)
	_hero_card = UI.panel(hrow, Color(0.15, 0.12, 0.09, 0.95))
	_compact(_hero_card, 8, 6)
	_hero_card.gui_input.connect(_tap_handler(func(): open_sheet(-1)))
	col.add_child(_hero_card)

	# Day and gold, and under them the three materials. The whole area is
	# one touch target that opens the panel with the income and the market.
	# The moves and mana bars follow closely, so the sidebar fits 720 px.
	var counters := UI.vbox(2)
	_stock_area = ReachColumn.new()
	_stock_area.add_theme_constant_override("separation", 0)
	_stock_area.hit = _hit_local
	_stock_area.name = "StockArea"
	_stock_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_stock_area.gui_input.connect(_tap_handler(func():
		_disarm_end_day()
		open_stock()))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 2)
	_day = UI.label("", 17, UI.INK)
	_day.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gold = UI.label("", 17, UI.GOLD)
	_gold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Long numbers shorten with an ellipsis rather than widen the sidebar.
	for l in [_day, _gold]:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = 60
		grid.add_child(l)
	_stock_area.add_child(grid)
	_stock_row = Control.new()
	_stock_row.name = "StockRow"
	_stock_row.custom_minimum_size = Vector2(0, STOCK_ROW_H)
	_stock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stock_row.draw.connect(_draw_stock)
	_stock_area.add_child(_stock_row)
	counters.add_child(_stock_area)

	# Moves and mana.
	var bars := GridContainer.new()
	bars.columns = 2
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_theme_constant_override("h_separation", 10)
	_moves_bar = _bar(UI.GREEN)
	_mana_bar = _bar(UI.BLUE)
	for c in [_moves_bar, _mana_bar]:
		bars.add_child(c)
	counters.add_child(bars)
	col.add_child(counters)

	# The army: one cell per stack. A tap opens the sheet on that stack.
	_army_strip = Control.new()
	_army_strip.custom_minimum_size = Vector2(0, ARMY_MIN_H)
	_army_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	# The strip takes the sidebar's spare height, so a small screen keeps the
	# buttons and a tall one shows larger troops.
	_army_strip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_army_strip.draw.connect(_draw_army)
	_army_strip.gui_input.connect(_army_input)
	col.add_child(_army_strip)

	# The lanterns lit so far and the candle memories seen. The row is taller
	# than its icons, and its touch area reaches into the gaps around it.
	_tracker = ReachControl.new()
	_tracker.hit = _hit_local
	_tracker.custom_minimum_size = Vector2(0, TRACKER_ROW_H)
	_tracker.mouse_filter = Control.MOUSE_FILTER_STOP
	_tracker.tooltip_text = "Lanterns lit and candle memories seen"
	_tracker.draw.connect(_draw_tracker)
	_tracker.gui_input.connect(_tracker_input)
	col.add_child(_tracker)

	# The journey or reinforcement action. It shows only when it applies.
	var acol := UI.vbox(6)
	_action_text = UI.label("", 16, UI.INK, true)
	_action_text.custom_minimum_size.x = 0
	_action_text.max_lines_visible = 2
	# A line cut at two lines ends with an ellipsis, so nothing looks complete
	# that is not.
	_action_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	acol.add_child(_action_text)
	var arow := UI.hbox(6)
	_action_btn = UI.button("", _on_action)
	_action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_btn.add_theme_color_override("font_color", Color(0.12, 0.08, 0.03))
	_action_btn.add_theme_color_override("font_hover_color", Color(0.12, 0.08, 0.03))
	_action_btn.add_theme_color_override("font_pressed_color", Color(0.12, 0.08, 0.03))
	for s in ["normal", "hover", "pressed"]:
		var box := UI.panel_box(UI.GOLD if s != "pressed" else UI.GOLD.darkened(0.2))
		box.border_color = Color(1.0, 0.92, 0.7)
		box.shadow_size = 4
		box.content_margin_top = 8
		box.content_margin_bottom = 8
		box.content_margin_left = 6
		box.content_margin_right = 6
		_action_btn.add_theme_stylebox_override(s, box)
	arow.add_child(_action_btn)
	_cancel_btn = UI.button("✕", cancel_journey, UI.TOUCH)
	_cancel_btn.tooltip_text = "Cancel the journey"
	arow.add_child(_cancel_btn)
	acol.add_child(arow)
	_action = UI.panel(acol, Color(0.17, 0.13, 0.08, 0.96))
	_compact(_action, 8, 6)
	_action.visible = false
	col.add_child(_action)

	var buttons := GridContainer.new()
	buttons.columns = 2
	buttons.add_theme_constant_override("h_separation", 6)
	buttons.add_theme_constant_override("v_separation", 6)
	for pair in [["Town", func():
				_disarm_end_day()
				open_town.emit()],
			["Journal", func():
				_disarm_end_day()
				open_journal.emit()],
			["Menu", func():
				_disarm_end_day()
				open_menu.emit()]]:
		var b := UI.button(pair[0], pair[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(b)
		if pair[0] == "Town":
			_town_btn = b
			_town_dot = Control.new()
			_town_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_town_dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			_town_dot.offset_left = -22
			_town_dot.offset_right = -4
			_town_dot.offset_top = 4
			_town_dot.offset_bottom = 22
			_town_dot.visible = false
			_town_dot.draw.connect(_draw_town_dot)
			b.add_child(_town_dot)
	_end_day_btn = UI.button("End day", _end_day)
	_end_day_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(_end_day_btn)
	col.add_child(buttons)
	_side.add_child(decor)

## A square button with a drawn glyph and a short word under it. Its touch
## area reaches into the margins and gaps around it, as `_hit_local` says.
func _icon_button(word: String, glyph: String, cb: Callable) -> Button:
	var b := ReachButton.new()
	b.hit = _hit_local
	b.focus_mode = Control.FOCUS_ACCESSIBILITY
	b.pressed.connect(func():
		Sound.sfx("tap")
		cb.call())
	b.custom_minimum_size = Vector2(UI.TOUCH + 6, 0)
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.tooltip_text = "Show the hero" if glyph == "hero" else "Show the goal"
	var art := Control.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func():
		var c := Vector2(art.size.x / 2.0, art.size.y / 2.0 - 8)
		if glyph == "hero":
			art.draw_arc(c, 11, 0, TAU, 28, UI.GOLD, 2.5, true)
			art.draw_circle(c, 4.5, UI.INK)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				art.draw_line(c + d * 13, c + d * 18, UI.GOLD, 2.5)
		else:
			var gem := PackedVector2Array([c + Vector2(0, -13), c + Vector2(10, 0), c + Vector2(0, 13), c + Vector2(-10, 0)])
			art.draw_colored_polygon(gem, UI.GOLD)
			art.draw_colored_polygon(PackedVector2Array([gem[0], gem[1], c]), Color(1, 0.93, 0.7))
		var font := art.get_theme_default_font()
		art.draw_string(font, Vector2(0, art.size.y - 8), word, HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 14, UI.INK))
	b.add_child(art)
	b.resized.connect(art.queue_redraw)
	return b

## A button that takes taps in the rect that `hit` returns for it, in its own
## coordinates, and not only inside its own edges.
class ReachButton extends Button:
	var hit: Callable
	func _has_point(p: Vector2) -> bool:
		return (hit.call(self) as Rect2).has_point(p) if hit.is_valid() else Rect2(Vector2.ZERO, size).has_point(p)

## A control that takes taps in the rect that `hit` returns for it.
class ReachControl extends Control:
	var hit: Callable
	func _has_point(p: Vector2) -> bool:
		return (hit.call(self) as Rect2).has_point(p) if hit.is_valid() else Rect2(Vector2.ZERO, size).has_point(p)

## A column that takes taps in the rect that `hit` returns for it.
class ReachColumn extends VBoxContainer:
	var hit: Callable
	func _has_point(p: Vector2) -> bool:
		return (hit.call(self) as Rect2).has_point(p) if hit.is_valid() else Rect2(Vector2.ZERO, size).has_point(p)

## The rect of `c` that takes a tap, in the coordinates of `c`. The Hero and
## Goal buttons reach to the sidebar's edge and top, and halfway into the gaps
## beside the minimap and between each other. They stop at the minimap and at
## the hero card. The lanterns and candles reach into the gaps above and
## below their row and, where the army cells leave room, up toward the army
## until the area is TOUCH_ROOMY tall. The gold and materials reach into the
## gaps under the hero card and over the moves bar.
func _hit_local(c: Control) -> Rect2:
	var own := Rect2(Vector2.ZERO, c.size)
	if _side == null or _look_buttons.size() < 2:
		return own
	var g := c.get_global_rect()
	var left := 0.0
	var top := 0.0
	var right := 0.0
	var bottom := 0.0
	if c in _look_buttons:
		var side := _side.get_global_rect()
		var hero_b: Rect2 = (_look_buttons[0] as Control).get_global_rect()
		var goal_b: Rect2 = (_look_buttons[1] as Control).get_global_rect()
		var between := maxf(0.0, goal_b.position.y - hero_b.end.y) / 2.0
		left = maxf(0.0, g.position.x - minimap.get_global_rect().end.x) / 2.0
		right = maxf(0.0, side.end.x - g.end.x)
		if c == _look_buttons[0]:
			top = maxf(0.0, g.position.y - side.position.y)
			bottom = between
		else:
			top = between
			bottom = maxf(0.0, _hero_card.get_global_rect().position.y - g.end.y)
	elif c == _tracker:
		var strip := _army_strip.get_global_rect()
		var gap_above := maxf(0.0, g.position.y - strip.end.y)
		var below := _next_shown(c)
		bottom = maxf(0.0, below.get_global_rect().position.y - g.end.y) if below else 0.0
		# Below the army cells the strip is empty, and a tap there does nothing.
		var spare := maxf(0.0, _army_strip.size.y - _army_cell_h())
		top = minf(gap_above + spare, maxf(gap_above, TOUCH_ROOMY - g.size.y - bottom))
	elif c == _stock_area:
		top = maxf(0.0, g.position.y - _hero_card.get_global_rect().end.y)
		bottom = maxf(0.0, _moves_bar.get_global_rect().position.y - g.end.y)
	return Rect2(Vector2(-left, -top), c.size + Vector2(left + right, top + bottom))

## The next visible control after `c` in its container, or null.
func _next_shown(c: Control) -> Control:
	var parent := c.get_parent()
	for i in range(c.get_index() + 1, parent.get_child_count()):
		var n := parent.get_child(i) as Control
		if n and n.visible:
			return n
	return null

## The rect of `c` that takes a tap, on the screen.
func hit_rect(c: Control) -> Rect2:
	var r := _hit_local(c)
	return Rect2(c.get_global_rect().position + r.position, r.size)

## A labelled bar: Control with `value`, `max_value` and `text` metadata.
func _bar(col: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 24)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("value", 0.0)
	c.set_meta("max", 1.0)
	c.set_meta("text", "")
	c.draw.connect(func():
		var r := Rect2(Vector2(0, c.size.y - 7), Vector2(c.size.x, 6))
		var f := clampf(float(c.get_meta("value")) / maxf(1.0, float(c.get_meta("max"))), 0.0, 1.0)
		c.draw_rect(r, Color(0, 0, 0, 0.5))
		c.draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), col)
		c.draw_rect(r, Color(FRAME_GOLD, 0.5), false, 1.0)
		var t: String = c.get_meta("text")
		if t != "":
			c.draw_string(c.get_theme_default_font(), Vector2(0, c.size.y - 11), t, HORIZONTAL_ALIGNMENT_LEFT, c.size.x, 15, c.get_meta("ink", UI.INK)))
	return c

func _set_bar(c: Control, value: float, max_value: float, text: String) -> void:
	if c.get_meta("value") == value and c.get_meta("max") == max_value and c.get_meta("text") == text:
		return
	c.set_meta("value", value)
	c.set_meta("max", max_value)
	c.set_meta("text", text)
	c.queue_redraw()

func _draw_side_decor(d: Control) -> void:
	var r := Rect2(Vector2(3, 3), d.size - Vector2(6, 6))
	d.draw_rect(r, Color(FRAME_GOLD, 0.35), false, 1.0)
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var gem := PackedVector2Array([corner + Vector2(0, -4), corner + Vector2(4, 0), corner + Vector2(0, 4), corner + Vector2(-4, 0)])
		d.draw_colored_polygon(gem, FRAME_GOLD)

func _layout() -> void:
	if size.x <= 0:
		return
	_panel_w = clampf(roundf(size.x * 0.215), PANEL_MIN, PANEL_MAX)
	map.offset_right = -_panel_w
	_route_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_route_marks.offset_right = -_panel_w
	_side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_side.offset_left = -_panel_w
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top.offset_left = 12
	_top.offset_right = -_panel_w - 12
	_top.offset_top = 10
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.offset_left = 12
	_bottom.offset_right = -_panel_w - 12
	_bottom.offset_bottom = -10
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_info.custom_minimum_size.x = 0
	# The minimap keeps the world's shape in the width left by the look buttons.
	var inner := _panel_w - 24.0
	var mw := inner - (UI.TOUCH + 6) - 6
	var mh := roundf((mw - 12.0) * World.HEIGHT / World.WIDTH + 12.0)
	if mh > MINIMAP_MAX_H:
		mh = MINIMAP_MAX_H
		mw = roundf((mh - 12.0) * World.WIDTH / World.HEIGHT + 12.0)
	minimap.custom_minimum_size = Vector2(mw, mh)

# --- Refresh -------------------------------------------------------------

func _process(delta: float) -> void:
	_hint_when_clear()
	if not Game.state.is_empty():
		_hide_bars_in_scenes()
		_mark_new_crossing()
	if _toast_t > 0.0:
		# While a story page, a level-up page or the town covers the map, the
		# toast waits, and its time starts again once the map shows.
		var frames := Engine.get_process_frames()
		if _overlay_open() or not map.is_visible_in_tree():
			_toast_seen = -1
		elif _toast_seen < 0:
			_toast_seen = frames
			_place_toast()
		elif frames >= _toast_seen + 2:
			_toast_t -= delta
			_toast_plate.modulate.a = clampf(_toast_t, 0.0, 1.0)
			_toast_plate.visible = _toast_t > 0.0
			_place_toast()
	_advance_coins(delta)
	_advance_candle_mark(delta)
	# A story choice can pay gold without a change signal, so the counter
	# checks the treasury itself.
	if not Game.state.is_empty() and _gold_last >= 0 and int(Game.state["gold"]) != _gold_last and not day_changing():
		_refresh()
	# The sidebar follows the lanterns that the map shows lit.
	if not Game.state.is_empty() and map.lanterns_shown() != _lanterns_seen:
		_lanterns_seen = map.lanterns_shown()
		_refresh()
	# The town screen is opaque and covers the whole map, so the map hides
	# under it and its shaders cost nothing there.
	var covered := _town_open()
	if map.visible == covered:
		map.visible = not covered
	# The camp marks sit on the big map, so they follow each move of the view.
	if map.cam != _marks_cam:
		_marks_cam = map.cam
		_route_marks.queue_redraw()
	_since_side += delta
	_glow_town(_since_side >= 0.033)
	if _since_side < 0.033:
		return
	_since_side = 0.0
	# The minimap and the camp marks follow the camera, the route and the hero.
	var key := [map.cam.round(), map.hero_px.round(), map.preview_goal,
		map.preview.get("path", []).size(), int(Game.state.get("hero", {}).get("mp", 0))]
	if key != _seen:
		_seen = key
		minimap.queue_redraw()
		_route_marks.queue_redraw()

## Shows `text` on a small plate for `seconds`. With `at`, a point on the
## big map such as the hero, the plate floats just above that point and
## follows it as the view moves. Without it, the plate sits at the top of
## the map. The time counts only while the map shows and has drawn the
## toast, so a page over the map or a slow first frame takes none of it.
func toast(text: String, at := Vector2(-1, -1), icon: Texture2D = null, seconds := 3.2) -> void:
	_toast_seen = -1
	_toast.text = text
	_toast_icon.texture = icon
	_toast_icon.visible = icon != null
	_toast_at = at
	_toast_t = seconds
	_toast_plate.modulate.a = 1.0
	_toast_plate.visible = true
	_place_toast()

## Keeps the toast's plate over its point, inside the map and under the
## objective bar.
func _place_toast() -> void:
	_toast_plate.reset_size()
	var sz := _toast_plate.size
	var map_w := size.x - _panel_w
	var top := (_top.get_rect().end.y if _top.visible else 0.0) + 10.0
	var pos := Vector2((map_w - sz.x) / 2.0, top)
	if _toast_at.x >= 0.0:
		var c: Vector2 = _toast_at - map.cam
		pos = Vector2(c.x - sz.x / 2.0, c.y - TOAST_ABOVE - sz.y)
	pos.x = clampf(pos.x, 8.0, maxf(8.0, map_w - sz.x - 8.0))
	pos.y = clampf(pos.y, top, maxf(top, size.y - sz.y - 8.0))
	_toast_plate.position = pos.round()

func _refresh() -> void:
	if Game.state.is_empty():
		return
	_objective.text = "◆  " + Game.objective()["text"]
	_forget_old_goal()
	var st := Game.stats()
	var h: Dictionary = Game.state["hero"]
	if _portrait_key != h["class"]:
		_portrait_key = h["class"]
		for c in _hero_portrait_slot.get_children():
			c.queue_free()
		var p := UI.portrait(h["class"], 64)
		_hero_portrait_slot.add_child(p)
		_ignore_mouse(_hero_card)
	_hero_name.text = h["name"]
	_hero_level.text = "Level %d %s" % [Game.level(), Progression.CLASSES[h["class"]]["title"]]
	var xp := int(h["xp"])
	var lvl := Game.level()
	var nxt := Progression.xp_to_next(xp)
	var base: int = Progression.LEVEL_XP[lvl - 1]
	var waiting := Progression.pending_levels(Game.state) > 0
	_xp_bar.set_meta("ink", UI.GOLD if waiting else UI.INK)
	var xp_text := ("%d xp to level %d" % [nxt, lvl + 1]) if nxt > 0 else "Highest level"
	if waiting:
		xp_text = "Level %d reached" % lvl if int(Game.state["lanterns"]) >= 3 else "Level-up waiting"
	_set_bar(_xp_bar, xp - base, (xp - base + nxt) if nxt > 0 else 1, xp_text)
	var names: Array = []
	for sp in st["spells"]:
		names.append(Creatures.SPELLS[sp]["name"])
	_spell_names = names
	_fit_spells()
	var new_spell := not Progression.unseen_spells(Game.state).is_empty()
	if _spell_mark.visible != new_spell:
		_spell_mark.visible = new_spell
	var day := int(Game.state["day"])
	_day.text = "Day %d  ·  week %d" % [day, (day - 1) / 7 + 1]
	var income := Town.income(Game.state["town"]) + int(Game.state["mines"]) * 200
	# The market lantern reopens the market. Its gold shows once the map shows
	# the lantern lit, so the sidebar does not give the lantern moment away.
	if map.lanterns_shown() < 1 and Game.state["town"]["built"].has("market"):
		income -= int(Town.BUILDINGS["market"].get("income", 0))
	_refresh_gold()
	_gold_income = income
	_stock_row.queue_redraw()
	var mp := int(h["mp"]) if _moves_shown < 0.0 else int(round(_moves_shown))
	_set_bar(_moves_bar, mp, int(st["max_mp"]), "Moves %d / %d" % [mp, int(st["max_mp"])])
	_set_bar(_mana_bar, int(h["mana"]), int(st["max_mana"]), "Mana %d / %d" % [int(h["mana"]), int(st["max_mana"])])
	_army_strip.queue_redraw()
	_refresh_companions()
	_end_day_btn.text = "Rest anyway" if _end_day_armed else "End day"
	_update_action()
	_show_town_dot()
	_tracker.queue_redraw()
	minimap.queue_redraw()
	_route_marks.queue_redraw()

func _refresh_companions() -> void:
	var comps := HeroSheet.companions()
	var key := ",".join(comps)
	if _comp_faces.get_meta("key", "-") != key:
		_comp_faces.set_meta("key", key)
		for c in _comp_faces.get_children():
			c.queue_free()
		for c in comps:
			_comp_faces.add_child(UI.portrait(c, 34))
		_ignore_mouse(_hero_card)

## The three materials: a picture and the stock of each, in equal parts of
## the row.
func _draw_stock() -> void:
	var font := get_theme_default_font()
	var keys := Materials.keys()
	var part := _stock_row.size.x / keys.size()
	var y := (_stock_row.size.y - STOCK_ICON) / 2.0
	for i in keys.size():
		var key: String = keys[i]
		var x := part * i
		var tex := ResourceArt.texture(key)
		if tex != null:
			var sz := tex.get_size()
			var w := STOCK_ICON * sz.x / sz.y
			_stock_row.draw_texture_rect(tex, Rect2(x + (STOCK_ICON - w) / 2.0, y, w, STOCK_ICON), false)
		var n := str(Materials.have(Game.state, key))
		var base := (_stock_row.size.y + font.get_ascent(STOCK_TEXT) - font.get_descent(STOCK_TEXT)) / 2.0
		_stock_row.draw_string(font, Vector2(x + STOCK_ICON + 6, base), n, HORIZONTAL_ALIGNMENT_LEFT, part - STOCK_ICON - 8, STOCK_TEXT, UI.INK)

## The size of the numbers in the material row.
const STOCK_TEXT := 18

## The gold that arrives each morning, as the sidebar counts it.
func gold_income() -> int:
	return _gold_income

## The line that heads the material panel: gold, its daily income and the
## days until new recruits.
func stock_gold_line() -> String:
	var day := int(Game.state["day"])
	var to_week := 7 - ((day - 1) % 7)
	return "%s gold · +%s a day · %s" % [_thousands(int(Game.state["gold"])), _thousands(_gold_income),
		"recruits tomorrow" if to_week == 1 else "recruits in %d days" % to_week]

## Opens the panel of gold and materials: each material's stock, its daily
## gift and the market.
func open_stock() -> void:
	if map.walking or _busy or get_node_or_null("StockPanel") != null:
		return
	StockPanel.open(self, stock_gold_line, _refresh)

## The Town button's mark: a gold dot while Saltmere can buy something and
## keep its whole reserve, a gold ring while every purchase would spend part
## of the reserve, and nothing while it can buy nothing.
func _show_town_dot() -> void:
	var kind := Game.town_spend()
	_town_dot.visible = kind != ""
	if _town_dot.get_meta("kind", "") != kind:
		_town_dot.set_meta("kind", kind)
		_town_dot.queue_redraw()

func _draw_town_dot() -> void:
	var c := _town_dot.size / 2.0
	_town_dot.draw_circle(c + Vector2(0.5, 1.5), 7.5, Color(0, 0, 0, 0.5), true, -1.0, true)
	_town_dot.draw_circle(c, 7.5, FRAME_DARK, true, -1.0, true)
	if _town_dot.get_meta("kind", "") == "reserve":
		_town_dot.draw_arc(c, 5.0, 0, TAU, 24, UI.GOLD, 2.2, true)
		return
	_town_dot.draw_circle(c, 6.0, UI.GOLD, true, -1.0, true)
	_town_dot.draw_circle(c + Vector2(-1.8, -1.8), 2.0, Color(1, 0.96, 0.8), true, -1.0, true)

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

# --- Army strip ------------------------------------------------------------

## Cells grow with the spare height, up to a size where the troops read well.
func _army_cell_h() -> float:
	return clampf(_army_strip.size.y, ARMY_MIN_H, 100.0)

func _army_cell_w() -> float:
	var n: int = maxi(Game.state["army"].size(), 4)
	return _army_strip.size.x / n

func _draw_army() -> void:
	if Game.state.is_empty():
		return
	var army: Array = Game.state["army"]
	var w := _army_cell_w()
	var h := _army_cell_h()
	var font := _army_strip.get_theme_default_font()
	for i in range(army.size()):
		var a: Dictionary = army[i]
		var r := Rect2(Vector2(i * w + 2, 1), Vector2(w - 4, h - 2))
		_army_strip.draw_rect(r, Color(0.16, 0.12, 0.09))
		_army_strip.draw_rect(r, Color(FRAME_GOLD, 0.7), false, 1.5)
		var tex: Texture2D = UI.Art.troop(a["type"])
		if tex:
			var ts := tex.get_size()
			var ih := h - 18.0
			var iw := minf(r.size.x - 4, ih * ts.x / ts.y)
			ih = iw * ts.y / ts.x
			_army_strip.draw_texture_rect(tex, Rect2(Vector2(r.get_center().x - iw / 2, r.position.y + 2 + (h - 20 - ih) / 2), Vector2(iw, ih)), false)
		var n := int(a["count"])
		var txt := str(n) if n < 1000 else "%.1fk" % (n / 1000.0)
		var band := Rect2(Vector2(r.position.x, r.end.y - 18), Vector2(r.size.x, 18))
		_army_strip.draw_rect(band, Color(0.05, 0.04, 0.03, 0.85))
		_army_strip.draw_string(font, band.position + Vector2(0, 14), txt, HORIZONTAL_ALIGNMENT_CENTER, band.size.x, 15, UI.INK)
		if _joined.has(a["type"]):
			var badge := "+%d" % int(_joined[a["type"]])
			var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 8
			var br := Rect2(Vector2(r.end.x - bw, r.position.y), Vector2(bw, 17))
			_army_strip.draw_rect(br, UI.GREEN.darkened(0.45))
			_army_strip.draw_string(font, br.position + Vector2(4, 13), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.9, 1, 0.88))
	if army.is_empty():
		_army_strip.draw_string(font, Vector2(4, h / 2 + 6), "No troops", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.DIM)

var _army_press := Vector2(-1, -1)

func _army_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_army_press = event.position
		elif _army_press.x >= 0.0 and event.position.distance_to(_army_press) < 24.0 and event.position.y <= _army_cell_h():
			_army_press = Vector2(-1, -1)
			var i := int(event.position.x / _army_cell_w())
			Sound.sfx("tap")
			open_sheet(i if i < Game.state["army"].size() else -1)

## Opens the hero and army sheet over the whole screen. Main's Android Back
## handler closes it, because it is a closable child of main.
func open_sheet(focus: int) -> Control:
	_disarm_end_day()
	var ov := HeroSheet.build(focus)
	var host: Node = get_parent() if get_parent() != null else self
	host.add_child(ov)
	return ov

# --- Looking around --------------------------------------------------------

## Moves the view so `px` (big-map pixels) is in the middle. It never moves the hero.
## A look elsewhere disarms Goal.
func look_at_world(px: Vector2, smooth: bool = true) -> void:
	_goal_armed = false
	_disarm_end_day()
	var target: Vector2 = map.clamp_cam(px - map.size / 2.0)
	if not smooth or Sound.reduced_motion or not is_inside_tree():
		map.cam = target
		map.mark_dirty()
		return
	var tw := create_tween()
	_look_tween = tw
	tw.tween_method(func(c: Vector2):
		map.cam = c
		map.mark_dirty(), map.cam, target, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func look_at_hero() -> void:
	look_at_world(map.hero_px)

## Shows the objective and plans the way there, so a second tap on the goal
## or on Goal sets off. A goal next to the hero needs no way: the second Goal
## tap uses it, as a tap on it does, and whatever it opens still asks before
## a fight, a purchase or a companion. Both second taps need the view and the
## goal unchanged. If no way leads there, the hint says why.
func look_at_goal() -> void:
	var ob := Game.objective()
	var p: Vector2i = ob["pos"]
	# A drag of the map moves the view without a look. The glide to the goal
	# still counts as a view of the goal.
	var on_goal: bool = map.cam.distance_to(_goal_cam) < 1.0 or (_look_tween != null and _look_tween.is_running())
	if _goal_armed and on_goal and not map.walking and not _busy and not day_changing():
		var near := _goal_neighbour(p)
		# Goal stays armed, so after Not yet the hint line's "tap Goal again"
		# still holds. A new objective disarms it in `_forget_old_goal`.
		if _goal_use != "" and near.get("id", "") == _goal_use:
			map.clear_preview()
			_goal_armed = true
			_use_object(near)
			return
		if _goal_use == "" and map.preview_goal == p and not map.preview.is_empty():
			var plan: Dictionary = map.preview
			map.clear_preview()
			map.walk_requested.emit(plan["path"], plan["costs"], plan.get("target", {}))
			return
	# The hint plans the way first, so the view can frame it.
	var hint := _goal_hint(p)
	var focus := _goal_focus(p)
	look_at_world(focus)
	_goal_cam = map.clamp_cam(focus - map.size / 2.0)
	_info.text = "Goal: %s %s" % [ob["text"], hint]
	_route_hint = _info.text if not map.preview.is_empty() else ""
	_goal_use = String(_goal_neighbour(p).get("id", ""))
	_goal_armed = _goal_use != "" or (map.preview_goal == p and not map.preview.is_empty())

## Where Goal points the view: at a goal the player can see, the goal
## itself. A goal in unexplored fog would leave only the starfield in view,
## so the view frames the hero and the part of the planned way that the
## player can see, and the way runs on into the fog. With no way planned, the
## view shows the hero. The hero always stays GOAL_MARGIN inside the view.
func _goal_focus(p: Vector2i) -> Vector2:
	if Game.is_explored(p):
		return map.cell_center(p)
	var hero: Vector2 = map.cell_center(Game.hero_pos())
	var seen := hero
	if map.preview_goal == p:
		for cell in map.preview.get("path", []):
			if not Game.is_explored(cell):
				break
			seen = map.cell_center(cell)
	var focus := (hero + seen) / 2.0
	var half: Vector2 = (map.size / 2.0 - GOAL_MARGIN).max(Vector2.ZERO)
	return Vector2(clampf(focus.x, hero.x - half.x, hero.x + half.x), clampf(focus.y, hero.y - half.y, hero.y + half.y))

## The object on the goal tile `p` when it stands next to the hero and the
## player can see it, or {}.
func _goal_neighbour(p: Vector2i) -> Dictionary:
	var hero := Game.hero_pos()
	if hero == p or absi(p.x - hero.x) > 1 or absi(p.y - hero.y) > 1 or not Game.is_explored(p):
		return {}
	return Game.object_at(p)

## Once the objective changes, the hint line drops advice that names the old
## one, or that offers a way the map no longer shows, and Goal plans again. A
## tap on an object next to the hero skips the walk that would renew the hint
## line and clears the way, so the sidebar checks on each refresh.
func _forget_old_goal() -> void:
	var now: String = Game.objective()["text"]
	if now == _objective_was:
		return
	if _objective_was != "":
		_goal_armed = false
		_goal_use = ""
		var old_way: bool = map.preview.is_empty() and journey.is_empty() \
			and _info.text.contains("Tap it again to") and not _info.text.begins_with(HINT)
		if _info.text.contains(_objective_was) or old_way:
			_info.text = HINT
	_objective_was = now

## The objective and the hint line hide while a lantern scene, the ending or
## any other scene that brings a new goal plays, such as Mote's first words.
## The save moves on to the next objective before the scene that reaches it
## ends, so the bars would name a goal the player has not heard yet.
func _hide_bars_in_scenes() -> void:
	var pending := String(Game.state.get("pending_story", ""))
	var goal: String = Game.objective()["text"]
	var hide := pending.begins_with("lantern") or pending == "ending" or _lantern_moment_open() \
		or (pending != "" and goal != _goal_seen)
	if _top.visible == hide:
		_top.visible = not hide
		_bottom.visible = not hide
	if not hide and pending == "" and goal != _goal_seen:
		_goal_seen = goal
		_travellers_due = _choosing_companion()
	if _travellers_due and not _overlay_open() and not day_changing():
		_travellers_due = false
		point_at_travellers()

## The objective that the bars last showed with no scene open.
var _goal_seen := ""
## True from the moment the goal to choose a companion first shows until the
## travellers light up, which waits for any page over the map to close.
var _travellers_due := false
const TRAVELLERS_HINT := "Tap either traveller to compare them."

## True while the goal is to choose between the two travellers.
func _choosing_companion() -> bool:
	return Game.flag("moth") and int(Game.state["lanterns"]) >= 1 \
		and String(Game.state.get("companion", "")) == "" and String(Game.state.get("ending", "")) == ""

## Lights both travellers' portraits on the map for a moment and says what a
## tap on them does.
func point_at_travellers() -> void:
	map.light_travellers()
	_info.text = TRAVELLERS_HINT

## True once this screen has marked the tide road on the minimap.
var _crossing_marked := false

## When the ledger scene opens after the mill lantern, the minimap rings the
## tide road that the lantern raised, far outside the view, and shows its
## stones through the fog while the ring lasts. It rings once for each
## screen, so Continue during the scene rings it again.
func _mark_new_crossing() -> void:
	if _crossing_marked or String(Game.state.get("pending_story", "")) != "lantern2_after":
		return
	if _lantern_moment_open() or not _overlay_open():
		return
	_crossing_marked = true
	var road := tide_road()
	minimap.pulse(road[road.size() / 2], road)

## The tiles of the tide road, west to east.
static func tide_road() -> Array:
	var cells: Array = []
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			if World.tile(Vector2i(x, y)) == "w":
				cells.append(Vector2i(x, y))
	return cells

## True while the lighting of a lantern covers the map.
func _lantern_moment_open() -> bool:
	if map.lantern_moment_playing():
		return true
	var host := get_parent()
	if host == null:
		return false
	for c in host.get_children():
		if c.has_meta("lantern_moment") and not c.is_queued_for_deletion():
			return true
	return false

## The hint for a goal next to the hero. A tap on Goal adds GOAL_AGAIN, as
## the next Goal tap uses the goal. A tap on the lanterns does not add it.
const NEXT_TO_YOU := "It is next to you. Tap it"
const GOAL_AGAIN := ", or tap Goal again"
## How far inside the edges of the view Goal keeps the hero when the goal is
## in the fog, clear of the bars over the map.
const GOAL_MARGIN := Vector2(110, 150)

func _goal_hint(p: Vector2i) -> String:
	var hero := Game.hero_pos()
	var obj: Dictionary = Game.object_at(p) if Game.is_explored(p) else {}
	if hero == p and _choosing_companion():
		map.light_travellers()
		return TRAVELLERS_HINT
	if hero == p:
		return "You are there. Look at the people and places nearby."
	if not obj.is_empty() and absi(p.x - hero.x) <= 1 and absi(p.y - hero.y) <= 1:
		return NEXT_TO_YOU + GOAL_AGAIN + "."
	if map.walking or _busy:
		return ""
	var plan: Dictionary = map.preview_to(p)
	return _preview_text(plan["what"]) if plan["ok"] else plan["reason"]

# --- Map taps --------------------------------------------------------------

func _on_map_info(t: String) -> void:
	_end_day_armed = false
	_info.text = t
	_refresh()

func _on_hero_tapped() -> void:
	_end_day_armed = false
	_info.text = "%s and the army. Their strengths and spells are in the sheet." % Game.state["hero"]["name"]
	open_sheet(-1)
	_refresh()

func _on_route_planned(_found: Dictionary, _goal: Vector2i, what: String) -> void:
	_end_day_armed = false
	_info.text = _preview_text(what)
	_route_hint = _info.text
	_refresh()

func _on_preview_changed() -> void:
	_goal_armed = false
	# A tap on an object, a walk or a new plan clears the route. Words about
	# the old route would then ask for a tap that does nothing. After a rest
	# the words share the line with the day's news, which stays.
	if map.preview.is_empty():
		if _route_hint != "" and _info.text == _route_hint:
			_info.text = HINT
		elif _route_hint != "" and _said.size() == 3 and _info.text == _said[2] and _said[1] == _route_hint:
			_say(_said[0], HINT)
		_route_hint = ""
	_update_action()
	if minimap:
		minimap.queue_redraw()
	if _route_marks:
		_route_marks.queue_redraw()

## What the preview reaches, and when, using the exact day split of the route.
## A guard at the end of the route is named as a guard, so the player knows
## that arriving means a fight.
func _preview_text(what: String) -> String:
	var costs: Array = map.preview.get("costs", [])
	var sched := Journey.schedule(costs, int(Game.state["hero"]["mp"]), int(Game.stats()["max_mp"]))
	var when := Journey.arrival_text(sched["days"], int(Game.state["day"]))
	var target: Dictionary = map.preview.get("target", {})
	var guard: bool = target.get("type", "") == "guard"
	var head := ("Guards: %s." % _lower(what)) if guard else (_cap(what) + ":")
	if sched["days"] == 0:
		return "%s %d moves, arrival %s. Tap it again to go." % [head, Journey.total(map.preview), when]
	return "%s %s %s. Tap it again to set off. The way is kept when you camp." % [head, "Arrival" if guard else "arrival", when]

# --- Day -------------------------------------------------------------------

func _end_day() -> void:
	if map.walking or _busy or day_changing():
		return
	# Ending a day with moves left needs a second tap, so a mis-tap cannot waste a day.
	if int(Game.state["hero"]["mp"]) > 6 and not _end_day_armed:
		_end_day_armed = true
		_info.text = REST_WARNING + "%d moves. Tap Rest anyway to end the day." % int(Game.state["hero"]["mp"])
		_refresh()
		return
	_end_day_armed = false
	# A way that Goal drew stays on the map through the night, but Goal itself
	# starts each day unarmed, so its first tap shows the way and never walks.
	_goal_armed = false
	var summary := _rest()
	var tail := ""
	# Walk on shows only while the map draws the journey's way or no way.
	if not journey.is_empty() and (map.preview.is_empty() or map.preview_goal == journey["goal"]):
		tail = "Walk on to %s when you are ready." % journey["label"]
	elif not map.preview.is_empty():
		tail = _preview_text(_what_at(map.preview_goal))
		_route_hint = tail
	_say(summary, tail)
	# Without a change of day on screen, the morning is now.
	if not day_changing():
		_morning_troops()
	_refresh()

## "Rest anyway" stays armed only until the next action. Any press on the
## screen other than on End day disarms it, as does each sidebar action, so
## a later tap on End day never ends the day by surprise. The warning on the
## hint line goes with it.
func _disarm_end_day() -> void:
	if not _end_day_armed:
		return
	_end_day_armed = false
	if _info.text.begins_with(REST_WARNING):
		_info.text = HINT
	_refresh()

func _input(event: InputEvent) -> void:
	if not _end_day_armed or not is_visible_in_tree():
		return
	var press: bool = (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed
	if press and not _end_day_btn.get_global_rect().has_point(event.position):
		_disarm_end_day()
	elif event.is_action_pressed("ui_cancel"):
		# Escape opens the menu on a computer, as Back does on a phone.
		_disarm_end_day()

func _notification(what: int) -> void:
	# Android Back opens the menu, so it disarms Rest anyway as Menu does.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_disarm_end_day()

## Ends the day once and shows the change of day. A night on a journey is
## `short`. Returns the news as one line.
func _rest(short: bool = false) -> String:
	Sound.sfx("turn")
	# The army's "+N" badges belong to the day that ends.
	_joined = {}
	var mp_before := int(Game.state["hero"]["mp"])
	var growth := Town.weekly_growth(Game.state["town"])
	var gold_before := int(Game.state["gold"])
	if day_change_scale > 0.0:
		_moves_shown = mp_before
		_night = true
		# The save that ends the day records that its report waits to be seen,
		# so Continue after a stop during the report shows it again.
		Game.state[REPORT_KEY] = int(Game.state["day"]) + 1
	else:
		# Without the change of day, the day's gold comes from Saltmere.
		_gold_from = _screen_at(World.TOWN)
	var news := Game.end_day()
	day_ended.emit(news)
	_night_news = Journey.news_summary(news, int(Game.state["day"]))
	_show_day_change(news, growth, short, gold_before)
	return _night_news

# --- Change of day -------------------------------------------------------------

## True while the change of day covers the screen.
func day_changing() -> bool:
	return _day_change != null and is_instance_valid(_day_change) and not _day_change.is_over()

## Android Back ends the change of day, as a tap does. It opens no menu
## during the change or the short pause after it, so a Back that Android
## delivers twice cannot open the menu either. Over the panel of gold and
## materials, it closes the panel's reserve question, then the panel.
func handle_back() -> bool:
	if day_changing():
		_day_change.finish()
		return true
	if StockPanel.back(self):
		return true
	return _tap_shield != null and is_instance_valid(_tap_shield) and not _tap_shield.is_queued_for_deletion()

func _show_day_change(news: Array, growth: Dictionary, short: bool, gold_before: int) -> void:
	if day_change_scale <= 0.0:
		return
	var day := int(Game.state["day"])
	var dc: Control = DayChange.new()
	var report := DayChange.items(news, growth)
	DayChange.add_spending(report, gold_before, int(Game.state["gold"]))
	dc.setup(day, report, (day - 1) % 7 == 0, short, Sound.reduced_motion, day_change_scale)
	dc.morning.connect(_fill_moves)
	dc.morning.connect(_morning_gold)
	dc.finished.connect(_on_day_changed)
	_day_change = dc
	add_child(dc)
	_night = false
	_refresh()

## Morning sends the night's gold from the report's coin to the counter.
func _morning_gold(seconds: float) -> void:
	if Game.state.is_empty() or _day_change == null or not is_instance_valid(_day_change):
		return
	var gold := int(Game.state["gold"])
	if gold <= _gold_last:
		return
	var from: Vector2 = _day_change.coin_point()
	if seconds > 0.0 and from.x >= 0.0:
		_fly_gold(get_global_transform().affine_inverse() * from, _gold_last, gold)
	else:
		_gold_flash = 1.0
	_gold_last = gold
	_refresh_gold()

## Morning fills the Moves bar from last night's moves to full.
func _fill_moves(seconds: float) -> void:
	if _moves_fill:
		_moves_fill.kill()
	if seconds <= 0.0 or Sound.reduced_motion or not is_inside_tree():
		_moves_shown = -1.0
		_refresh()
		return
	_moves_fill = create_tween()
	_moves_fill.tween_method(func(v: float):
		_moves_shown = v
		_refresh(), _moves_shown, float(Game.state["hero"]["mp"]), seconds * 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _on_day_changed() -> void:
	if _moves_fill:
		_moves_fill.kill()
	_moves_shown = -1.0
	_day_change = null
	# A rest on a journey walks on at once, and the walk takes the troops.
	if not _busy:
		_morning_troops()
	# The save keeps the report's day until the next save, so a stop before
	# the player does anything more, as during the walk after Camp and walk
	# on, shows the report again on Continue. A replayed report shows once.
	if Game.state.has(REPORT_KEY):
		Game.state.erase(REPORT_KEY)
		if _replaying:
			Game.save()
	_replaying = false
	# A double tap that skips the night must not walk with its second tap, or
	# press a button in the sidebar.
	map.taps_ignored_until = Time.get_ticks_msec() + TAP_GRACE_MS
	_shield_taps()
	_refresh()

## Covers the screen with a clear panel that takes every press for
## TAP_GRACE_MS, and then goes.
func _shield_taps() -> void:
	if _tap_shield != null and is_instance_valid(_tap_shield):
		_tap_shield.queue_free()
	_tap_shield = Control.new()
	_tap_shield.name = "TapShield"
	_tap_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tap_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	var timer := Timer.new()
	timer.one_shot = true
	timer.autostart = true
	timer.wait_time = TAP_GRACE_MS / 1000.0
	timer.timeout.connect(_tap_shield.queue_free)
	_tap_shield.add_child(timer)
	add_child(_tap_shield)

## After a stop of the app during a morning report, or after it before the
## next save, Continue shows that report again. It waits a frame, so that a
## story, a level-up or a notice that Continue opens over the map comes first.
## After a story it shows nothing. After a level-up or a notice it shows once
## the page closes.
func _replay_morning() -> void:
	if Game.state.is_empty() or not is_inside_tree():
		return
	var day = Game.state.get(REPORT_KEY, 0)
	if not (day is int or day is float) or int(day) != int(Game.state["day"]):
		return
	await get_tree().process_frame
	while is_inside_tree() and _overlay_open() and _story_free():
		await get_tree().process_frame
	if not is_inside_tree() or Game.state.get(REPORT_KEY, 0) != day:
		return
	var calm: bool = _story_free() and not _overlay_open()
	var report := DayChange.last_morning(Game.state)
	if not calm or report.is_empty() or day_changing() or day_change_scale <= 0.0:
		Game.state.erase(REPORT_KEY)
		Game.save()
		return
	var dc: Control = DayChange.new()
	dc.setup(int(Game.state["day"]), report, (int(Game.state["day"]) - 1) % 7 == 0, false, Sound.reduced_motion, day_change_scale)
	dc.finished.connect(_on_day_changed)
	_day_change = dc
	_replaying = true
	add_child(dc)

## True while no story, ending or battle waits, so a morning report may show.
func _story_free() -> bool:
	return not Game.state.is_empty() and String(Game.state.get("pending_story", "")) == "" \
		and Game.state["ending"] == "" and Game.state.get("battle", {}).is_empty()

## With Auto-send on, the troops that came overnight to the station beside
## the camp join at dawn, after the morning report, as on a walk past it: by
## the Keep in town rule, with the card and the hint line. The night's news
## keeps the second line.
func _morning_troops() -> void:
	_passing_text = ""
	_collect_in_passing()
	if _passing_text == "":
		return
	if _night_news != "":
		_say(_night_news, _passing_text)
	Game.save()

## Returns once the change of day has ended, or at once when none shows.
func _day_changed() -> void:
	if day_changing():
		await _day_change.finished

# --- Journeys ----------------------------------------------------------------

## Names for the crossings that the map shows as their own ground.
const CROSSINGS := {"m": "the marsh path", "b": "the river bridge", "w": "the tide road", "f": "the old market road"}

## The name of what stands at `cell`, as the map would describe it. A
## crossing is named by its ground.
func _what_at(cell: Vector2i) -> String:
	var o: Dictionary = Game.object_at(cell) if Game.is_explored(cell) else {}
	if not o.is_empty():
		return _lower(map.describe(o))
	if not Game.is_explored(cell):
		return "the fog"
	return CROSSINGS.get(World.tile(cell), "the place you chose")

## A journey into the fog takes the place's name once the place is in view.
func _relabel() -> void:
	if journey.get("target_id", "") == "" and journey.get("label", "") == "the fog" and Game.is_explored(journey["goal"]):
		journey["label"] = _what_at(journey["goal"])
		_keep_journey()

## Copies the journey's goal, target and label into the game, so the next
## save holds them.
func _keep_journey() -> void:
	if Game.state.is_empty():
		return
	if journey.is_empty():
		Game.state.erase(JOURNEY_KEY)
		return
	var goal: Vector2i = journey["goal"]
	Game.state[JOURNEY_KEY] = {"goal": [goal.x, goal.y], "target_id": String(journey.get("target_id", "")),
		"label": String(journey.get("label", ""))}

## Takes up the journey that the save holds, as after Continue: the map shows
## its way again, and the sidebar offers Walk on. A journey whose goal the
## hero has reached, whose target has gone or that no way leads to any more
## is dropped. So is a key that this version cannot read.
func _restore_journey() -> void:
	if Game.state.is_empty() or not Game.state.has(JOURNEY_KEY):
		return
	var saved = Game.state[JOURNEY_KEY]
	Game.state.erase(JOURNEY_KEY)
	if Game.state["ending"] != "" or not saved is Dictionary:
		return
	var g = saved.get("goal")
	if not g is Array or g.size() != 2 or not (g[0] is int or g[0] is float) or not (g[1] is int or g[1] is float):
		return
	var goal := Vector2i(int(g[0]), int(g[1]))
	if goal.x < 0 or goal.y < 0 or goal.x >= World.WIDTH or goal.y >= World.HEIGHT:
		return
	var tid = saved.get("target_id", "")
	if not tid is String or (tid != "" and World.object_by_id(tid).is_empty()):
		return
	var label = saved.get("label", "")
	if not label is String or label == "":
		label = _what_at(goal)
	var planned := {"goal": goal, "target_id": tid, "label": label, "expected": 1 << 30}
	var r := Journey.reassess(Game, planned)
	if r["verdict"] != "go":
		return
	planned["route"] = r["found"]
	planned["expected"] = Journey.total(r["found"])
	journey = planned
	_show_route(r["found"])
	# The words name the button that the sidebar shows.
	if _can_walk_today():
		_info.text = "Walk on to %s when you are ready." % label
	else:
		_info.text = "Tap Camp and walk on to rest here and go on to %s." % label
	_refresh()

## The rest of the journey's way, as {path, costs}, without a new search.
## A journey without a stored route, such as one set by a test, searches once.
func _route() -> Dictionary:
	if journey.is_empty():
		return {"path": [], "costs": []}
	if not journey.has("route"):
		journey["route"] = Game.find_path(Game.hero_pos(), journey["goal"], true)
	return journey["route"]

func _can_walk_today() -> bool:
	if journey.is_empty():
		return false
	var costs: Array = _route()["costs"]
	return not costs.is_empty() and int(costs[0]) <= int(Game.state["hero"]["mp"])

## The journey action shows while the map shows the journey's own way, or no
## way. While the map shows the way to another place, the action hides, so
## its button never walks a way that is not on the map.
func _update_action() -> void:
	# A walk keeps the arrival that it showed at its start. The stored route
	# is the whole way, so a count from the moves left would be wrong.
	if map.walking:
		return
	var show := false
	_cancel_btn.visible = true
	if not journey.is_empty():
		show = map.preview.is_empty() or map.preview_goal == journey["goal"]
		_relabel()
		var sched := Journey.schedule(_route()["costs"], int(Game.state["hero"]["mp"]), int(Game.stats()["max_mp"]))
		var when := Journey.arrival_text(sched["days"], int(Game.state["day"]))
		if _detour:
			_action_text.text = "New way to %s. Arrival %s." % [journey["label"], when]
			_action_btn.text = "Take the new way"
		elif sched["today"] > 0:
			_action_text.text = "To %s. Arrival %s." % [journey["label"], when]
			_action_btn.text = "Walk on"
		else:
			# "Out of moves" is only for a hero who cannot step anywhere and
			# has no moves left. With any left, the hint line counts them.
			var head := "Out of moves. " if Game.out_of_moves() and int(Game.state["hero"]["mp"]) <= 0 else ""
			_action_text.text = "%sTo %s: arrival %s." % [head, journey["label"], when]
			_action_btn.text = "Camp and walk on"
		_action_btn.set_meta("kind", "journey")
	else:
		var here := _reinforce_place()
		if here != "":
			var troops := Journey.callable_troops(Game.state)
			if not troops.is_empty():
				show = true
				_action_text.text = call_text(here, troops)
				_action_btn.text = "Call them to the army"
				_action_btn.set_meta("kind", "call")
				_cancel_btn.visible = false
	_action.visible = show

## The troop call for the action box, in at most two lines: every kind with
## its count, or as many kinds as fit and "and N more kinds".
func call_text(place: String, troops: Dictionary) -> String:
	var parts: Array = Journey.troops_text(troops).split(", ")
	var font := _action_text.get_theme_font("font")
	var px := _action_text.get_theme_font_size("font_size")
	var width := _action_text.size.x
	for k in range(parts.size(), 0, -1):
		var rest := parts.size() - k
		var text := "New troops at %s: %s" % [place, ", ".join(parts.slice(0, k))]
		if rest > 0:
			text += " and %d more %s" % [rest, "kind" if rest == 1 else "kinds"]
		text += "."
		if width <= 0.0 or k == 1:
			return text
		var h := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, px).y
		if h <= font.get_height(px) * 2.0 + 1.0:
			return text
	return ""

## The hero's spells by name, or their number when the names do not fit. The
## hero sheet lists them all.
func _fit_spells() -> void:
	var line := " · ".join(_spell_names)
	var font := _spells.get_theme_font("font")
	var px := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, _spells.get_theme_font_size("font_size")).x
	if _spells.size.x > 0 and px > _spells.size.x:
		line = "%d spells" % _spell_names.size()
	_spells.text = line

## Lower-cases a leading article, so a name reads well inside a sentence.
static func _lower(s: String) -> String:
	for w in ["A ", "An ", "The ", "Lots ", "Something", "Gold", "Standing "]:
		if s.begins_with(w):
			return s.substr(0, 1).to_lower() + s.substr(1)
	return s

static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s

## A station can send troops from any adjacent tile. The town panel and
## the adventure shortcut use the same test after a walk or a reload, and
## Auto-send uses it on every step of a walk.
func nearby_station() -> String:
	return Game.station_near()

func _reinforce_place() -> String:
	return {"town": "Saltmere", "waypoint": "the signal post"}.get(nearby_station(), "")

func _on_action() -> void:
	_disarm_end_day()
	if _action_btn.get_meta("kind", "") == "call":
		_call_troops(_reinforce_place())
	else:
		walk_on()

func cancel_journey() -> void:
	if map.walking:
		return
	_disarm_end_day()
	var label: String = journey.get("label", "")
	journey = {}
	# The save holds the journey, so a stop after the cancel must not bring it back.
	Game.save()
	_detour = false
	map.clear_preview()
	_info.text = ("The journey to %s is cancelled. %s" % [label, HINT]) if label != "" else HINT
	_refresh()

## The sidebar action for a stored journey. If the hero can still step toward
## the goal today, it walks. Otherwise it ends the day once and walks the next
## day's part. It stops and explains when the way closed or became longer.
func walk_on() -> void:
	if journey.is_empty() or map.walking or _busy or _overlay_open() or day_changing():
		return
	_busy = true
	var summary := ""
	if not _detour and not _can_walk_today():
		summary = _rest(true)
		await _day_changed()
	_relabel()
	var r := Journey.reassess(Game, journey)
	var label: String = journey["label"]
	# After a night with no walk to follow, the morning's troops join here.
	# A walk takes them as it starts.
	var took := false
	if summary != "" and r["verdict"] != "go":
		_morning_troops()
		took = _passing_text != ""
	match r["verdict"]:
		"arrived":
			var tid: String = journey.get("target_id", "")
			journey = {}
			map.clear_preview()
			_busy = false
			_say(summary, "You are at %s." % label)
			if tid != "":
				_after_passing = took
				_use_object(World.object_by_id(tid))
				_after_passing = false
			return
		"gone":
			journey = {}
			map.clear_preview()
			_say(summary, "%s is no longer there. The journey ended." % _cap(label))
		"blocked":
			journey = {}
			map.clear_preview()
			_say(summary, "No way leads to %s from here now. The journey is cancelled. Tap a place to plan a new one." % label)
		"detour":
			if not _detour:
				_detour = true
				var was: Dictionary = journey.get("route", {})
				journey["route"] = r["found"]
				_show_route(r["found"])
				# The journey box names the new arrival day.
				_say(summary, detour_line("", longer_text(was, r["found"]), "Take the new way"))
			else:
				_busy = false
				_detour = false
				journey["route"] = r["found"]
				journey["expected"] = Journey.total(r["found"])
				await _start_walk(r["found"]["path"], World.object_by_id(journey.get("target_id", "")) if journey.get("target_id", "") != "" else {}, summary)
				return
		"go":
			_busy = false
			_detour = false
			journey["route"] = r["found"]
			await _start_walk(r["found"]["path"], World.object_by_id(journey.get("target_id", "")) if journey.get("target_id", "") != "" else {}, summary)
			return
	_busy = false
	_refresh()

## The hint shows two lines: `text`, the instruction, and below it the day's
## news `summary`. The instruction comes first, so a long day's news can
## never push it out of view. The news is cut to whole items and "and more"
## (`Journey.fit_news`), so that both fit the lines at the hint's width. With
## no `text`, the news may use both lines.
func _say(summary: String, text: String) -> void:
	if summary == "":
		_info.text = text
		_said = []
		return
	var head := (text + "\n") if text != "" else ""
	_info.text = head + _fit_news(summary, head)
	_said = [summary, text, _info.text]

func _fit_news(summary: String, head: String) -> String:
	var w := _info.size.x
	if w <= 0.0:
		return summary
	var font := _info.get_theme_font("font")
	var px := _info.get_theme_font_size("font_size")
	var most := _info.max_lines_visible
	return Journey.fit_news(summary, func(s: String) -> bool: return lines_at(head + s, w, font, px) <= most)

## The lines that `text` takes in a wrapping label `w` wide, as the hint
## line breaks it.
static func lines_at(text: String, w: float, font: Font, px: int) -> int:
	var n := 0
	for part in text.split("\n"):
		var p := TextParagraph.new()
		p.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		p.width = w
		p.add_string(part, font, px)
		n += maxi(1, p.get_line_count())
	return n

## A new width of the hint line fits the news of the last `_say()` again, if
## the line still shows it.
func _on_info_resized() -> void:
	if _said.size() == 3 and _info.text == _said[2]:
		_say(_said[0], _said[1])

## True while the town screen is open over this screen.
func _town_open() -> bool:
	var host := get_parent()
	if host == null:
		return false
	for i in range(host.get_child_count() - 1, -1, -1):
		var c := host.get_child(i)
		if c == self:
			return false
		if c.has_meta("town") and c is Control and (c as Control).visible and not c.is_queued_for_deletion():
			return true
	return false

## True while a story page, a level-up choice or a panel covers the map.
func _overlay_open() -> bool:
	var host := get_parent()
	if host == null:
		return false
	var after := false
	for c in host.get_children():
		if c == self:
			after = true
			continue
		if after and c is Control and (c as Control).visible and not c.is_queued_for_deletion():
			return true
	return false

## Shows the rest of the journey on the map. The target rides along, so a
## second tap on the goal walks on and still uses the object on arrival.
func _show_route(found: Dictionary) -> void:
	var shown := found.duplicate()
	var tid: String = journey.get("target_id", "")
	if tid != "":
		shown["target"] = World.object_by_id(tid)
	map.show_route(shown, journey["goal"])

# --- Walking -------------------------------------------------------------

## The map asks for a walk after the second tap. A walk that cannot finish
## today becomes a journey, so its destination survives the rest.
func _walk(path: Array, costs: Array, target: Dictionary) -> void:
	if map.walking or _busy or day_changing():
		return
	Game.mark_hint("move")
	var goal := Journey.goal_of(path, target)
	journey = {"goal": goal, "target_id": String(target.get("id", "")),
		"label": _what_at(goal) if target.is_empty() else _lower(map.describe(target)), "expected": 1 << 30,
		"route": {"path": path, "costs": costs}}
	_detour = false
	await _start_walk(path, target, "")

func _start_walk(path: Array, target: Dictionary, summary: String) -> void:
	# Yesterday's advice and arrival day go. The journey box shows the
	# destination and the arrival day once.
	_say(summary, "On the way.")
	_update_action()
	_end_day_armed = false
	_joined = {}
	_passing_text = ""
	map.walking = true
	# A hero who camped beside a station takes the troops hired overnight,
	# even when the first step leaves the station behind.
	_collect_in_passing()
	var prev := Game.hero_pos()
	var goal := Journey.goal_of(path, target)
	var route := {"path": path, "costs": Journey.costs_along(Game, prev, path)}
	# The guards that the player could see on the route when the walk began.
	# A guard seen on the way gets a new plan before the hero enters its zone.
	var expected: Array = Game.guards_on_path(prev, path)
	var walked := 0
	var step_time := walk_step_time if walk_step_time >= 0.0 else (0.05 if Sound.reduced_motion else 0.1)
	var stopped := ""
	var met: Dictionary = {}
	var spotted: Array = []
	# The rest of the way before the last new plan, to say how much longer a
	# way round is.
	var was: Dictionary = {}
	var replans := 0
	# The first candle with an unseen memory that the walk passes close to.
	var noticed := ""
	while walked < route["path"].size():
		var step: Vector2i = route["path"][walked]
		# A route leads through a guard's tile only when the guard holds the
		# only way, so that step is the guard's question, not a closed road.
		var there := Game.object_at(step)
		if not there.is_empty() and there["type"] == "guard":
			stopped = "guard"
			met = there
			break
		var fresh := Journey.new_guards(Game, prev, [step], expected)
		if not fresh.is_empty() or not Game.passable(step):
			spotted.append_array(fresh)
			was = Journey.rest_of(route, walked)
			var plan := Journey.replan(Game, prev, goal, was, expected)
			route = plan["route"]
			walked = 0
			replans += 1
			# Each new route starts with an open step, so this bound only guards
			# against a rule change that breaks that.
			if plan["verdict"] == "go" and replans <= 8:
				continue
			stopped = plan["verdict"] if plan["verdict"] != "go" else "detour"
			break
		var r := Game.step_to(step, Game.step_cost(prev, step))
		if r == "tired" or r == "blocked":
			stopped = r
			break
		Sound.sfx("step", 0.15)
		Sound.map_step(Game.state)
		if step_time > 0.0 and is_inside_tree():
			var tw := create_tween()
			tw.tween_property(map, "hero_px", map.cell_center(step), step_time)
			await tw.finished
		else:
			map.hero_px = map.cell_center(step)
		if Sound.reduced_motion:
			map.center_on(map.hero_px, true)
		else:
			map.follow_hero()
		prev = step
		walked += 1
		if noticed == "":
			noticed = candle_near(step)
		if r == "moved":
			_collect_in_passing()
		if r == "guard":
			stopped = "guard"
			met = Game.guard_near(step)
			break
	map.walking = false
	map.clear_preview()
	Game.save()
	match stopped:
		"tired", "blocked", "detour", "closed":
			if stopped == "tired" or stopped == "detour":
				journey["route"] = Journey.rest_of(route, walked)
			else:
				# Something now stands on the route, so the next look searches again.
				journey.erase("route")
			_stopped_short(summary, stopped, expected, spotted, was)
			return
		"guard":
			journey = {}
			# The panel that asks Fight or Not yet carries the guard hint.
			_say(summary, "Guards ahead: %s. Fight now, or back away." % _lower(map.describe(met)))
			_refresh()
			reached.emit("@battle:" + String(met["id"]), met)
			return
	journey = {}
	_say(summary, HINT if _passing_text == "" else _passing_text)
	_refresh()
	# Use the object the walk was heading for once the hero stands next to it.
	var used := ""
	if not target.is_empty() and Game.object_visible(target):
		var d: Vector2i = target["pos"] - Game.hero_pos()
		if absi(d.x) <= 1 and absi(d.y) <= 1:
			_after_passing = _passing_text != ""
			used = _use_object(target)
			_after_passing = false
	# Saltmere and a signal post open the town or put a troop call on the hint
	# line, so no hint follows them, and neither does a walk that collected
	# troops on the way. After any other object, the hint waits until its
	# scene closes, and only a walk that used no object names a candle.
	if used == "@town" or used == "@reinforce" or _passing_text != "":
		return
	_hint_due = true
	_hint_clear = 0
	_hint_summary = summary
	_hint_candle = noticed if used == "" else ""

## The buttons that a detour line can name: the question at the start of a
## walk, and the action after a walk stops on the way.
const DETOUR_TAKES := ["Take the new way", "Walk on", "Camp and walk on"]

## The hint line when the way round is longer and the walk waits for the
## player: the guard that came into view, if any, such as "A pack of reed
## drakes" (`MapView.describe()`), the sentence of `longer_text()`, and the
## button to tap. It fits one line of the hint at 1280, 1560 and 1600 wide, so
## the day's news after a camp shows below it.
static func detour_line(seen: String, longer: String, take: String) -> String:
	return "%s%s Tap %s, or ✕ to stop." % ["%s ahead. " % seen if seen != "" else "", longer, take]

## The sentence of `longer_text()` when the day of arrival changes, such as
## "You arrive on day 8, not day 7.": `d1` and `d0` are the days until the
## arrival by the way round and by the first way, and `day` is today's number.
static func later_arrival_text(d1: int, d0: int, day: int) -> String:
	return "You arrive on day %d, not %s." % [day + d1, "today" if d0 <= 0 else "day %d" % (day + d0)]

## How much longer the way `now` is than the way `was`, both from where the
## hero stands: the later arrival when the day of arrival changes, otherwise
## the extra moves. Both ways leave out guards that the player has not seen.
func longer_text(was: Dictionary, now: Dictionary) -> String:
	var before: Array = was.get("costs", [])
	var after: Array = now.get("costs", [])
	if before.is_empty() or after.is_empty():
		return "The way round is longer."
	var mp := int(Game.state["hero"]["mp"])
	var max_mp := int(Game.stats()["max_mp"])
	var day := int(Game.state["day"])
	var d0: int = Journey.schedule(before, mp, max_mp)["days"]
	var d1: int = Journey.schedule(after, mp, max_mp)["days"]
	if d1 != d0:
		return later_arrival_text(d1, d0, day)
	var extra := Journey.total(now) - Journey.total(was)
	if extra <= 0:
		return "The way round is longer."
	return "The way round is %d moves longer." % extra

## The walk stopped before the goal. The journey keeps the goal, and the map
## keeps showing the rest of the way. `expected` holds the guards the player
## saw on the route at the start, and `spotted` the guards seen on the way.
func _stopped_short(summary: String, why: String, expected: Array = [], spotted: Array = [], was: Dictionary = {}) -> void:
	if journey.is_empty():
		_say(summary, HINT)
		_refresh()
		return
	_relabel()
	# The rest of a route planned before a guard came into view may enter its
	# zone, so it is planned again with what the player knows now.
	if journey.has("route") and not Journey.new_guards(Game, Game.hero_pos(), journey["route"]["path"], expected).is_empty():
		journey.erase("route")
	var found: Dictionary = _route()
	if found["path"].is_empty():
		var label: String = journey.get("label", "there")
		journey = {}
		_say(summary, "No way leads to %s from here now. Tap a place to plan a new one." % label)
		_refresh()
		return
	journey["expected"] = Journey.total(found)
	_show_route(found)
	var sched := Journey.schedule(found["costs"], int(Game.state["hero"]["mp"]), int(Game.stats()["max_mp"]))
	var seen := ""
	var guard := ""
	if not spotted.is_empty():
		guard = map.describe(World.object_by_id(spotted[0]))
		seen = "You spot %s ahead. " % _lower(guard)
	# The journey box beside the map names the destination and the arrival
	# day, so the hint line gives only what happened and what to tap.
	if why == "tired":
		# With any moves left the line counts them, so it never contradicts
		# the counter in the sidebar.
		var mp := int(Game.state["hero"]["mp"])
		if mp <= 0:
			_say(summary, "%sOut of moves for today. Tap Camp and walk on to rest here and go on." % seen)
		else:
			_say(summary, "%sThe next step costs %d moves, and you have %d. Tap Camp and walk on to continue." % [seen, int(found["costs"][0]), mp])
	elif why == "detour":
		# The button names the way, so the line stays short enough to leave
		# room for the day's news below it.
		var take := "Walk on" if sched["today"] > 0 else "Camp and walk on"
		_say(summary, detour_line(guard, longer_text(was, found), take))
	else:
		_say(summary, "Something stands in the way. The map shows a new way.")
	_refresh()

## Uses `obj` and returns what `Game.interact()` returned. An empty result
## means that nothing opened and the hint line kept its text.
func _use_object(obj: Dictionary) -> String:
	_disarm_end_day()
	if obj.get("type", "") == "gold":
		_gold_from = _screen_at(obj["pos"])
	var r := Game.interact(obj)
	if Game.state["town"].get("auto_send", false):
		if r == "@reinforce":
			_call_troops("the signal post")
			return r
		if r == "@town":
			_call_troops("Saltmere")
	reached.emit(r, obj)
	_refresh()
	return r

func _call_troops(place: String) -> void:
	if place == "":
		return
	var res := Journey.call_troops(Game, place)
	# The walk already collected here, so an empty call says nothing new.
	if res["moved"].is_empty() and _after_passing:
		return
	_joined = res["moved"]
	_info.text = res["text"]
	if not res["moved"].is_empty():
		Sound.sfx("pickup")
		toast(joined_text(res["moved"]), map.hero_px)
	_refresh()

## The toast over the hero for troops that joined, such as "+1 Hillrunner"
## or "+8 Quay Guards, +2 Briar Scouts".
static func joined_text(moved: Dictionary) -> String:
	var parts: Array = []
	for t in moved:
		parts.append("+" + Journey.troops_text({t: moved[t]}))
	return ", ".join(parts)

## With Auto-send on, the spare troops at a station that the walk passes join
## the army without a stop. Their pictures show once, the hint line says
## that they joined, and the walk goes on. A station with nobody to send
## shows nothing.
func _collect_in_passing() -> void:
	var place := _reinforce_place()
	var moved := Game.send_in_passing()
	if moved.is_empty():
		return
	for t in moved:
		_joined[t] = int(_joined.get(t, 0)) + int(moved[t])
	_passing_text = passing_line(place, moved)
	_info.text = _passing_text
	_show_joined(moved)
	_refresh()

## The hint for troops that joined on the way, in one line, so that the
## day's news keeps the second line. It names the troops when they fit, and
## says why some stay in town. The card and the army strip show the
## troops as pictures.
func passing_line(place: String, moved: Dictionary) -> String:
	var rest := ""
	var stay: Dictionary = Journey.call_report(Game.state, place, moved)["stay"]
	if not stay.is_empty():
		rest = " Keep in town holds some back."
		for t in stay:
			if Game.state["army"].size() >= 7 and Game.state["army"].all(func(a): return a["type"] != t):
				rest = " New kinds wait in town: the army has 7 groups."
	var named := "Joined the army at %s: %s.%s" % [place, Journey.troops_text(moved), rest]
	var font := _info.get_theme_font("font")
	var px := _info.get_theme_font_size("font_size")
	if _info.size.x <= 0.0 or font.get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= _info.size.x:
		return named
	return "Troops joined the army at %s.%s" % [place, rest]

## The card of the troops that joined on the way: each kind's picture with
## the army's new count and a green "+N". It takes no taps, and it goes by
## itself. With reduced motion it appears at once and only fades out.
func _show_joined(moved: Dictionary) -> void:
	if _joined_card != null and is_instance_valid(_joined_card):
		_joined_card.queue_free()
	var row := UI.hbox(8)
	for t in moved:
		var now := 0
		for a in Game.state["army"]:
			if a["type"] == t:
				now += int(a["count"])
		var tile := UnitTile.new(t, now, 76.0)
		tile.badge = "+%d" % int(moved[t])
		row.add_child(tile)
	var col := UI.vbox(6)
	var head := UI.label("Joined the army", 18, UI.GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	var card := UI.panel(col, Color(0.06, 0.08, 0.14, 0.9))
	_compact(card, 12, 8)
	card.name = "JoinedCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ignore_mouse(card)
	add_child(card)
	# Above the map and its marks, under the sidebar's coins.
	move_child(card, _toast_plate.get_index() + 1)
	_joined_card = card
	card.reset_size()
	var map_w := size.x - _panel_w
	card.position = Vector2(roundf((map_w - card.size.x) / 2.0), _top.get_rect().end.y + 12.0)
	if not is_inside_tree():
		return
	var tw := card.create_tween()
	if Sound.reduced_motion:
		tw.tween_interval(JOINED_HOLD)
	else:
		card.modulate.a = 0.0
		var end_y := card.position.y
		card.position.y += 14.0
		tw.set_parallel()
		tw.tween_property(card, "modulate:a", 1.0, 0.25)
		tw.tween_property(card, "position:y", end_y, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.chain().tween_interval(JOINED_HOLD)
	tw.chain().tween_property(card, "modulate:a", 0.0, JOINED_FADE)
	tw.chain().tween_callback(card.queue_free)

## The card of the troops that joined on the way, while it shows, or null.
func joined_card() -> Control:
	if _joined_card != null and is_instance_valid(_joined_card) and not _joined_card.is_queued_for_deletion():
		return _joined_card
	return null

# --- Hints -------------------------------------------------------------------

## Offers a walk's hint once no story, panel or change of day has covered the
## map for two frames in a row. The second frame lets a level-up that waits for
## the end of the frame open first. A nearby candle comes before a one-time
## hint.
func _hint_when_clear() -> void:
	if not _hint_due:
		return
	if map.walking or _busy or day_changing() or _overlay_open():
		_hint_clear = 0
		return
	_hint_clear += 1
	if _hint_clear < 2:
		return
	_hint_due = false
	if not _name_candle(_hint_summary, _hint_candle):
		_offer_hint(_hint_summary)

## After a walk that ends where the player chose, the hint line can teach one
## new thing in place of HINT. A walk that ends at Saltmere opens the town, so
## it needs no town hint.
func _offer_hint(summary: String) -> void:
	if not Game.hint_shown("move"):
		return
	var key := ""
	if not Game.hint_shown("end_day") and Game.out_of_moves():
		key = "end_day"
	elif not Game.hint_shown("town") and not Game.hint_shown("town_opened") and Game.town_can_spend() \
			and nearby_station() != "town":
		key = "town"
	elif not Game.hint_shown("materials") and materials_hint() != "":
		key = "materials"
	if key == "":
		return
	var line := town_hint() if key == "town" else (materials_hint() if key == "materials" else (end_day_hint() if key == "end_day" else String(HINTS[key])))
	Game.mark_hint(key)
	_say(summary, line)

## Where each material comes from, for the materials hint.
const MATERIAL_SOURCE := {"timber": "the sawmill north of Saltmere", "stone": "the quarry south of the fog",
	"bronze": "the bell foundry east of the river"}

## The hint for the first time the plan's next building has its gold but
## lacks a material whose site Saltmere does not own yet: what it lacks and
## where that comes from, in the words of the building cards, such as "Hill
## Stables: 1 more timber needed. Win the sawmill north of Saltmere." ""
## otherwise, because a site that Saltmere owns sends its material each
## morning.
static func materials_hint() -> String:
	var nb := Town.next_building(Game.state["town"])
	if nb.is_empty():
		return ""
	var key: String = nb["key"]
	var short := Materials.shortfall(Game.state, Town.price(key), true)
	if short.has("gold"):
		return ""
	for k in Materials.materials_of(short):
		if Materials.claimed(Game.state, String(Materials.TABLE[k]["site"])):
			continue
		var market := " or buy it at the market" if Materials.market_open(Game.state) else ""
		return "%s: %s. Win %s%s." % [Town.BUILDINGS[key]["name"],
			Materials.more_needed_text(k, int(short[k])), MATERIAL_SOURCE[k], market]
	return ""

## The End day hint. With moves left that no step can use, it gives the cost
## of the cheapest step, so it never contradicts the counter in the sidebar.
func end_day_hint() -> String:
	var mp := int(Game.state["hero"]["mp"])
	if mp <= 0:
		return HINTS["end_day"]
	var here := Game.hero_pos()
	var cheapest := 1 << 30
	for d in Game.DIRS8:
		var p: Vector2i = here + d
		if Game._on_map(p) and Game.passable(p):
			cheapest = mini(cheapest, Game.step_cost(here, p))
	return END_DAY_COST % [cheapest, mp]

## The End day hint for a hero with moves left that no step can use.
const END_DAY_COST := "A step costs at least %d moves, and you have %d. Tap End day to rest until morning."
const END_DAY_COST_START := "A step costs at least "

## The words of the town hint for the mark that the Town button shows now: a
## full dot for gold above the reserve, a ring for the reserve only.
static func town_hint() -> String:
	return TOWN_RESERVE_HINT if Game.town_spend() == "reserve" else HINTS["town"]

## After the town hint, the Town button has a gold frame and pulses until the
## player opens the town. The End day button does the same while its hint is on
## the hint line and the hero is still out of moves. The pulse changes only
## when `tick` is true, at the sidebar's 30 frames a second.
func _glow_town(tick: bool = true) -> void:
	if _town_btn == null or Game.state.is_empty():
		return
	_town_glow = _glow(_town_btn, Game.hint_shown("town") and not Game.hint_shown("town_opened"), _town_glow, tick)
	var end_day_shown := _info.text.begins_with(HINTS["end_day"]) or _info.text.begins_with(END_DAY_COST_START)
	_end_day_glow = _glow(_end_day_btn, end_day_shown and Game.out_of_moves(), _end_day_glow, tick)

## Gives `b` a pulsing gold frame while `on`. `was_on` is the frame's state
## from the last call. The frame comes and goes at once, but the pulse changes
## only when `tick` is true. With reduced motion, and once ambient motion has
## settled, the frame holds still, so the phone draws no frames at rest.
## Returns `on`.
func _glow(b: Button, on: bool, was_on: bool, tick: bool) -> bool:
	if on == was_on and not tick:
		return on
	if on != was_on:
		for s in ["normal", "hover", "pressed"]:
			b.remove_theme_stylebox_override(s)
			if on:
				var box: StyleBox = b.get_theme_stylebox(s).duplicate()
				if box is StyleBoxFlat:
					box.border_color = UI.GOLD
					box.set_border_width_all(3)
					box.shadow_color = Color(UI.GOLD, 0.55)
					box.shadow_size = 8
				b.add_theme_stylebox_override(s, box)
		if on:
			b.add_theme_color_override("font_color", UI.GOLD)
		else:
			b.remove_theme_color_override("font_color")
	var k := 1.0
	if on and not Sound.reduced_motion and not preload("res://ui/calm.gd").settled():
		k += 0.35 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0))
	var tint := Color(k, k, k)
	if b.self_modulate != tint:
		b.self_modulate = tint
	return on

# --- Camp marks on the route -------------------------------------------------

## Marks each night's camp on the previewed route with a moon and its night
## number, and the arrival with its day. The map draws the route itself.
func _draw_route_marks() -> void:
	if map.preview.is_empty() or Game.state.is_empty():
		return
	var path: Array = map.preview["path"]
	if path.is_empty():
		return
	var sched := Journey.schedule(map.preview["costs"], int(Game.state["hero"]["mp"]), int(Game.stats()["max_mp"]))
	var font := get_theme_default_font()
	var day := int(Game.state["day"])
	var camps: Array = sched["camps"]
	for i in range(camps.size()):
		var idx: int = camps[i]
		var cell: Vector2i = path[idx] if idx >= 0 else Game.hero_pos()
		var c: Vector2 = map._center(cell) - map.cam + Vector2(30, -30)
		_route_marks.draw_circle(c + Vector2(1, 2), 15, Color(0, 0, 0, 0.45))
		_route_marks.draw_circle(c, 15, Color(0.12, 0.14, 0.3))
		_route_marks.draw_arc(c, 15, 0, TAU, 28, FRAME_GOLD, 2.0, true)
		_route_marks.draw_circle(c + Vector2(-2, 0), 8, Color(1.0, 0.92, 0.65))
		_route_marks.draw_circle(c + Vector2(2, -2), 7, Color(0.12, 0.14, 0.3))
		_route_marks.draw_string(font, c + Vector2(8, 16), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.95, 0.8))
	if sched["days"] > 0:
		var text := "Day %d" % (day + int(sched["days"]))
		var r := _day_label_rect(map.preview_goal if map.preview_goal.x >= 0 else path.back(), text, font)
		_route_marks.draw_rect(Rect2(r.position + Vector2(1, 2), r.size), Color(0, 0, 0, 0.4))
		_route_marks.draw_rect(r, Color(0.95, 0.88, 0.7))
		_route_marks.draw_rect(r, FRAME_DARK, false, 1.5)
		_route_marks.draw_string(font, r.position + Vector2(8, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.27, 0.17, 0.08))

## The arrival label for the goal `cell`, in screen coordinates. It sits over
## the goal. Where the objective bar would cover it, it sits beside the goal,
## on the right or, at the right edge of the map, on the left. A camp moon on
## the tile before the goal is never under it there.
func _day_label_rect(cell: Vector2i, text: String, font: Font) -> Rect2:
	var c: Vector2 = map._center(cell) - map.cam
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
	var r := Rect2(c + Vector2(-w / 2, -57), Vector2(w, 22))
	var below_bar := _top.get_rect().end.y + 4
	if r.position.y < below_bar:
		r.position = Vector2(c.x + 38, maxf(c.y - 11, below_bar))
		if r.end.x > _route_marks.size.x - 4:
			r.position.x = c.x - 38 - w
	r.position.x = clampf(r.position.x, 4.0, maxf(4.0, _route_marks.size.x - w - 4.0))
	return r

# --- Candle memories -----------------------------------------------------------

## The id of a candle within CANDLE_NOTICE tiles of `cell` whose memory the
## player has not seen and that the hint line has not named, or "". The
## candle that the goal already points at is left out.
func candle_near(cell: Vector2i) -> String:
	var goal: Vector2i = Game.objective()["pos"]
	for o in Game.visible_objects():
		if o["type"] != "candle" or Game.flag("memory_" + o["id"]) or Game.hint_shown("near_" + o["id"]):
			continue
		var p: Vector2i = o["pos"]
		if p == goal or not Game.is_explored(p):
			continue
		if absi(p.x - cell.x) <= CANDLE_NOTICE and absi(p.y - cell.y) <= CANDLE_NOTICE:
			return o["id"]
	return ""

## Names the candle `id` on the hint line once. A candle that the walk
## passed early, and that is now far from the hero, is one the hero passed.
## Returns false when there is no candle to name.
func _name_candle(summary: String, id: String) -> bool:
	if id == "" or Game.hint_shown("near_" + id):
		return false
	Game.mark_hint("near_" + id)
	var house: String = World.FAMILIES.get(id, {}).get("house", "")
	var where := (" on the %s steps" % house) if house != "" else ""
	var p: Vector2i = World.object_by_id(id)["pos"]
	var hero := Game.hero_pos()
	if absi(p.x - hero.x) <= CANDLE_NOTICE and absi(p.y - hero.y) <= CANDLE_NOTICE:
		_say(summary, "A blue candle burns%s, close by. Tap it to see a memory." % where)
	else:
		_say(summary, "You passed a blue candle%s. Tap it to see a memory." % where)
	return true

## The number of candle memories seen, of all the candles on the map.
func memories_seen() -> Vector2i:
	var seen := 0
	var all := 0
	for o in World.OBJECTS:
		if o["type"] == "candle":
			all += 1
			if Game.flag("memory_" + o["id"]):
				seen += 1
	return Vector2i(seen, all)

# --- Lanterns and candles in the sidebar -----------------------------------------

## The share of the tracker's width that the lanterns take. The candles take
## the rest.
const TRACKER_SPLIT := 0.48

## The lanterns that the tracker shows lit: those that the map shows lit, so
## a lantern moment lights the new lantern on the map first.
func tracker_lit() -> int:
	return map.lanterns_shown()

func _draw_tracker() -> void:
	if Game.state.is_empty():
		return
	var w := _tracker.size.x
	# The icons sit at the foot of the row, next to the buttons, and the room
	# above them only takes taps.
	var h := TRACKER_H
	var y := _tracker.size.y - h / 2.0
	var split := w * TRACKER_SPLIT
	var lit := tracker_lit()
	var lw := split / 3.0
	for i in range(3):
		_draw_lantern_icon(Vector2(lw * (i + 0.5), y), h, i < lit)
	_tracker.draw_line(Vector2(split, y - h / 2.0 + 6), Vector2(split, y + h / 2.0 - 6), Color(FRAME_GOLD, 0.35), 1.0)
	var mem := memories_seen()
	var cw := (w - split) / maxf(1.0, mem.y)
	var seen := 0
	for o in World.OBJECTS:
		if o["type"] != "candle":
			continue
		_draw_candle_icon(Vector2(split + cw * (seen + 0.5), y), h, candle_burns(o["id"]))
		seen += 1

## True if the sidebar shows candle `id` burning gold: the player saw its
## memory, or the map shows every candle gold for the lit coast. The
## homecoming holds the map's candles unlit until its page turns them gold.
func candle_burns(id: String) -> bool:
	return Game.flag("memory_" + id) or map.homecoming_gold() >= 0.5

## The map held its candles unlit for the homecoming, or began to turn them
## gold. The sidebar row follows once the map's candles are half way gold.
func follow_candles() -> void:
	_tracker.queue_redraw()
	var tw := create_tween()
	tw.tween_interval(map.CANDLES_TURN * 0.5 + 0.05)
	tw.tween_callback(_tracker.queue_redraw)
	tw.tween_interval(map.CANDLES_TURN * 0.5)
	tw.tween_callback(_tracker.queue_redraw)

## A hanging lantern about `h` pixels tall, centred on `c`. A lit one glows
## gold. A dark one keeps a pale frame, so it still reads as a lantern.
func _draw_lantern_icon(c: Vector2, h: float, lit: bool) -> void:
	var s := h / 30.0
	var glass := Color(1.0, 0.8, 0.38) if lit else Color(0.13, 0.16, 0.27)
	var metal := FRAME_GOLD if lit else Color(0.6, 0.62, 0.7)
	if lit:
		for k in range(4):
			_tracker.draw_circle(c + Vector2(0, 1) * s, (16.0 - k * 3.2) * s, Color(1.0, 0.72, 0.28, 0.08 + k * 0.06), true, -1.0, true)
	_tracker.draw_arc(c + Vector2(0, -12) * s, 2.6 * s, PI, TAU, 10, metal, 1.5 * s, true)
	var cap := PackedVector2Array([c + Vector2(-7, -7) * s, c + Vector2(0, -11.5) * s, c + Vector2(7, -7) * s])
	_tracker.draw_colored_polygon(cap, metal)
	var body := Rect2(c + Vector2(-5, -7) * s, Vector2(10, 14) * s)
	_tracker.draw_rect(body, glass)
	if lit:
		var f := c + Vector2(0, 1) * s
		_tracker.draw_colored_polygon(PackedVector2Array([f + Vector2(0, -5) * s, f + Vector2(2.6, 1) * s,
			f + Vector2(0, 3.5) * s, f + Vector2(-2.6, 1) * s]), Color(1.0, 0.97, 0.82))
	_tracker.draw_rect(body, metal, false, 1.6 * s)
	_tracker.draw_rect(Rect2(c + Vector2(-7, 7) * s, Vector2(14, 3.5) * s), metal)

## A candle about `h` pixels tall, centred on `c`. A candle whose memory the
## player saw burns with a gold flame. Another one stands unlit.
func _draw_candle_icon(c: Vector2, h: float, seen: bool) -> void:
	var s := h / 30.0
	var f := c + Vector2(0, -8) * s
	if seen:
		for k in range(3):
			_tracker.draw_circle(f, (10.0 - k * 2.6) * s, Color(1.0, 0.72, 0.28, 0.12 + k * 0.08), true, -1.0, true)
	var wax := Color(0.93, 0.9, 0.8) if seen else Color(0.55, 0.6, 0.72)
	var body := Rect2(c + Vector2(-3.5, -3) * s, Vector2(7, 12) * s)
	_tracker.draw_rect(body, wax)
	_tracker.draw_rect(body, Color(0.05, 0.04, 0.03, 0.9), false, 1.0)
	_tracker.draw_rect(Rect2(c + Vector2(-6.5, 9) * s, Vector2(13, 3) * s), FRAME_GOLD if seen else Color(0.45, 0.45, 0.5))
	_tracker.draw_line(c + Vector2(0, -3) * s, c + Vector2(0, -5.5) * s, Color(0.12, 0.1, 0.08), 1.4 * s)
	if seen:
		_tracker.draw_colored_polygon(PackedVector2Array([f + Vector2(0, -5.5) * s, f + Vector2(2.8, 0.5) * s,
			f + Vector2(0, 3) * s, f + Vector2(-2.8, 0.5) * s]), Color(1.0, 0.78, 0.32))
		_tracker.draw_circle(f + Vector2(0, 0.6) * s, 1.2 * s, Color(1, 0.97, 0.8), true, -1.0, true)

var _tracker_press := Vector2(-1, -1)

## A tap on the lanterns shows the goal. A tap on the candles shows a candle
## with a memory left. Neither tap ever walks.
func _tracker_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_tracker_press = event.position
		return
	if _tracker_press.x < 0.0 or event.position.distance_to(_tracker_press) >= 24.0:
		return
	_tracker_press = Vector2(-1, -1)
	Sound.sfx("tap")
	_disarm_end_day()
	if event.position.x < _tracker.size.x * TRACKER_SPLIT:
		show_goal()
	else:
		show_candle()

## Shows the goal and its way, as Goal does, but a second tap here never walks.
func show_goal() -> void:
	_goal_armed = false
	look_at_goal()
	_goal_armed = false
	var said := _info.text.replace(NEXT_TO_YOU + GOAL_AGAIN + ".", NEXT_TO_YOU + ".")
	_info.text = "%d of 3 lanterns lit. %s" % [int(Game.state["lanterns"]), said]

## Shows the nearest candle on explored land whose memory is unseen and marks
## it for a moment. It only moves the view: the hero, the planned way and the
## journey stay as they were. With no such candle in sight, the hint line says
## where to look. Once every memory is seen, it counts the hearths lit too.
func show_candle() -> void:
	var mem := memories_seen()
	var count := "Candle memories seen: %d of %d." % [mem.x, mem.y]
	if mem.x >= mem.y:
		_info.text = "%s Hearths lit: %d of %d." % [count, hearths_lit(), World.FAMILIES.size()]
		return
	var id := nearest_unseen_candle()
	if id == "":
		# The ledger names the families, and its light raises the tide road
		# to their houses. Before that, the other candles stand where the hero
		# cannot go yet, so the clue only says where they are.
		var clue := "Look beside the houses across the tide road." if Game.flag("lantern2") \
			else "The other candles are far to the east, past the cliffs."
		_info.text = "%s %s" % [count, clue]
		return
	var p: Vector2i = World.object_by_id(id)["pos"]
	look_at_world(map.cell_center(p))
	_mark_candle(p)
	var house: String = World.FAMILIES.get(id, {}).get("house", "")
	var where := (" on the %s steps" % house) if house != "" else ""
	_info.text = "%s A blue candle burns%s. Tap it to see the way there." % [count, where]

## The id of the candle with an unseen memory that stands on explored land
## nearest the hero, or "".
func nearest_unseen_candle() -> String:
	var hero := Game.hero_pos()
	var best := ""
	var best_d := INF
	for o in Game.visible_objects():
		if o["type"] != "candle" or Game.flag("memory_" + o["id"]) or not Game.is_explored(o["pos"]):
			continue
		var d := Vector2(o["pos"] - hero).length()
		if d < best_d:
			best_d = d
			best = o["id"]
	return best

## The family hearths that Hester has lit.
func hearths_lit() -> int:
	var n := 0
	var homes = Game.state.get("homes", {})
	if not homes is Dictionary:
		return 0
	for id in World.FAMILIES:
		if homes.get(id, false):
			n += 1
	return n

## Seconds that the mark on a shown candle lasts.
const CANDLE_MARK_TIME := 1.8
## The candle that the mark rings, and the seconds left.
var _mark_cell := Vector2i(-1, -1)
var _mark_t := 0.0

func _mark_candle(cell: Vector2i) -> void:
	_mark_cell = cell
	_mark_t = CANDLE_MARK_TIME
	_route_marks.queue_redraw()

func _advance_candle_mark(delta: float) -> void:
	if _mark_t <= 0.0:
		return
	_mark_t = maxf(0.0, _mark_t - delta)
	_route_marks.queue_redraw()

## Two gold rings grow out of the shown candle and fade. With reduced motion
## one ring holds still and fades out at the end.
func _draw_candle_mark() -> void:
	if _mark_t <= 0.0 or _mark_cell.x < 0:
		return
	var c: Vector2 = map._center(_mark_cell) - map.cam + Vector2(0, -6)
	var fade := clampf(_mark_t / 0.3, 0.0, 1.0)
	if Sound.reduced_motion:
		_route_marks.draw_arc(c, 34.0, 0, TAU, 40, Color(0, 0, 0, 0.5 * fade), 6.0, true)
		_route_marks.draw_arc(c, 34.0, 0, TAU, 40, Color(UI.GOLD, fade), 3.0, true)
		return
	var gone := CANDLE_MARK_TIME - _mark_t
	for k in 2:
		var phase := fmod(gone / 0.9 + k * 0.5, 1.0)
		var r := 14.0 + 34.0 * phase
		var a := (1.0 - phase) * fade
		_route_marks.draw_arc(c, r, 0, TAU, 40, Color(0, 0, 0, 0.45 * a), 5.0, true)
		_route_marks.draw_arc(c, r, 0, TAU, 40, Color(UI.GOLD, a), 2.5, true)

## True while the mark on a shown candle lasts.
func candle_marked() -> bool:
	return _mark_t > 0.0

# --- Gold to the counter ---------------------------------------------------------

## The middle of a map tile on this screen.
func _screen_at(cell: Vector2i) -> Vector2:
	return map.position + map.cell_center(cell) - map.cam

## The gold figure in the sidebar on this screen.
func _gold_point() -> Vector2:
	var r: Rect2 = _gold.get_global_rect()
	var font := _gold.get_theme_font("font")
	var tw := font.get_string_size(_gold.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _gold.get_theme_font_size("font_size")).x
	return get_global_transform().affine_inverse() * (r.position + Vector2(minf(tw, r.size.x) / 2.0, r.size.y / 2.0))

## Updates the gold figure. More gold than the counter showed flies in as
## coins from where it came from. The figure counts up as the coins land.
## During the change of day the figure waits for morning, until
## `_morning_gold()` sends the night's gold.
func _refresh_gold() -> void:
	var gold := int(Game.state["gold"])
	if _gold_last < 0:
		_gold_last = gold
	elif gold != _gold_last and _day_change == null and not _night:
		if gold > _gold_last:
			var from: Vector2 = _gold_from if _gold_from.x >= 0.0 else map.position + map.hero_px - map.cam
			_fly_gold(from, _gold_last, gold)
		else:
			_coins = []
		_gold_last = gold
	_gold_from = Vector2(-1, -1)
	var shown := _gold_last
	if not _coins.is_empty():
		var landed := 0
		for c in _coins:
			if _coin_t >= float(c["t0"]) + COIN_FLIGHT:
				landed += 1
		shown = _gold_before + (_gold_after - _gold_before) * landed / _coins.size()
	_gold.text = "%s gold" % _thousands(shown)
	var k := clampf(_gold_flash, 0.0, 1.0)
	_gold.add_theme_color_override("font_color", UI.GOLD.lerp(Color(1.0, 1.0, 0.86), k))

## Sends a few coins from `from` to the gold figure. With reduced motion the
## figure changes at once and lights up for a moment.
func _fly_gold(from: Vector2, before: int, after: int) -> void:
	if Sound.reduced_motion or not is_inside_tree():
		_coins = []
		_gold_flash = 1.0
		return
	if not _coins.is_empty():
		before = _gold_before
	_coins = []
	_coin_t = 0.0
	_gold_before = before
	_gold_after = after
	var n := clampi((after - before) / 100, 3, 8)
	var to := _gold_point()
	for i in range(n):
		var jitter := Vector2(sin(i * 2.4) * 16.0, cos(i * 1.7) * 10.0)
		_coins.append({"from": from + jitter, "to": to, "t0": i * COIN_GAP})
	move_child(_coin_layer, -1)
	_coin_layer.queue_redraw()

## True while coins fly to the counter.
func coins_flying() -> bool:
	return not _coins.is_empty()

func _advance_coins(delta: float) -> void:
	if _gold_flash > 0.0:
		_gold_flash = maxf(0.0, _gold_flash - delta * 2.0)
		if not Game.state.is_empty():
			_refresh_gold()
	if _coins.is_empty():
		return
	var before_landed := _landed()
	_coin_t += delta
	if _landed() > before_landed:
		_gold_flash = 0.6
	if _coin_t >= float(_coins.back()["t0"]) + COIN_FLIGHT:
		_coins = []
		_gold_flash = 1.0
	_refresh_gold()
	_coin_layer.queue_redraw()

func _landed() -> int:
	var n := 0
	for c in _coins:
		if _coin_t >= float(c["t0"]) + COIN_FLIGHT:
			n += 1
	return n

func _draw_coins() -> void:
	for c in _coins:
		var k := (_coin_t - float(c["t0"])) / COIN_FLIGHT
		if k < 0.0 or k >= 1.0:
			continue
		var a: Vector2 = c["from"]
		var b: Vector2 = c["to"]
		var e := k * k * (3.0 - 2.0 * k)
		# Each coin rises first, then drops onto the figure.
		var top := (a + b) / 2.0 + Vector2(0, -minf(160.0, a.distance_to(b) * 0.35))
		var p := a.lerp(top, e).lerp(top.lerp(b, e), e)
		var r := 9.0 + 3.0 * sin(k * PI)
		_coin_layer.draw_circle(p + Vector2(1, 2), r, Color(0, 0, 0, 0.35), true, -1.0, true)
		_coin_layer.draw_circle(p, r, Color(0.62, 0.42, 0.12), true, -1.0, true)
		_coin_layer.draw_circle(p - Vector2(0, 1), r - 1.5, Color(1.0, 0.8, 0.36), true, -1.0, true)
		_coin_layer.draw_arc(p, r * 0.6, 0, TAU, 16, Color(0.62, 0.42, 0.12), 1.5, true)
		_coin_layer.draw_circle(p + Vector2(-r * 0.35, -r * 0.4), r * 0.2, Color(1, 0.97, 0.8), true, -1.0, true)
