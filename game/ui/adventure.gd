extends Control
## The adventure screen: the map, the objective, and a side panel with the hero,
## the army and the main buttons. Walking happens here. Everything the walk
## reaches goes to `main` through the `reached` signal.

signal reached(result: String, obj: Dictionary)
signal open_town
signal open_journal
signal open_menu
signal day_ended(news: Array)

const PANEL_W := 300.0

var map: Control
var _side: PanelContainer
var _objective: Label
var _info: Label
var _hero_box: VBoxContainer
var _toast: Label
var _toast_t := 0.0
var _end_day_armed := false
var _end_day_btn: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map = preload("res://ui/map_view.gd").new()
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.offset_right = -PANEL_W
	add_child(map)
	map.walk_requested.connect(_walk)
	map.object_tapped.connect(_use_object)
	map.info.connect(func(t): _info.text = t; _end_day_armed = false; _refresh())

	var top := UI.panel(null, Color(0.06, 0.08, 0.14, 0.86))
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_right = -PANEL_W - 12
	top.offset_top = 10
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective = UI.label("", 20, UI.GOLD, true)
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_objective)
	add_child(top)

	var bottom := UI.panel(null, Color(0.06, 0.08, 0.14, 0.8))
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 12
	bottom.offset_right = -PANEL_W - 12
	bottom.offset_top = -64
	bottom.offset_bottom = -10
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info = UI.label("Tap a place to see the path. Tap it again to walk.", 18, UI.INK)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_info)
	add_child(bottom)

	_toast = UI.label("", 24, UI.GOLD, true)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 90
	_toast.offset_left = -400
	_toast.offset_right = 400 - PANEL_W
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)

	_side = UI.panel(null, Color(0.07, 0.09, 0.15, 0.97))
	_side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_side.offset_left = -PANEL_W
	add_child(_side)
	var col := UI.vbox(8)
	_side.add_child(col)
	_hero_box = UI.vbox(6)
	_hero_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_hero_box)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for pair in [["Town", func(): open_town.emit()], ["Journal", func(): open_journal.emit()], ["Menu", func(): open_menu.emit()]]:
		var b := UI.button(pair[0], pair[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	_end_day_btn = UI.button("End day", _end_day)
	_end_day_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_end_day_btn)
	col.add_child(grid)
	Game.changed.connect(_refresh)
	_refresh()
	Sound.music("map")

func _process(delta: float) -> void:
	if _toast_t > 0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)

func toast(text: String) -> void:
	_toast.text = text
	_toast_t = 2.8
	_toast.modulate.a = 1.0

func _refresh() -> void:
	if Game.state.is_empty():
		return
	_objective.text = "◆ " + Game.objective()["text"]
	for c in _hero_box.get_children():
		c.queue_free()
	var st := Game.stats()
	var h: Dictionary = Game.state["hero"]
	var head := UI.hbox(10)
	head.add_child(UI.portrait(h["class"], 76))
	var who := UI.vbox(2)
	who.add_child(UI.label(h["name"], 22, UI.GOLD))
	who.add_child(UI.label("Level %d %s" % [Game.level(), Progression.CLASSES[h["class"]]["title"]], 16, UI.DIM))
	var next := Progression.xp_to_next(int(h["xp"]))
	who.add_child(UI.label("%d xp to next level" % next if next > 0 else "Highest level", 15, UI.DIM))
	head.add_child(who)
	_hero_box.add_child(head)
	var res := UI.label("Day %d   ·   Gold %d" % [int(Game.state["day"]), int(Game.state["gold"])], 18)
	_hero_box.add_child(res)
	_hero_box.add_child(UI.label("Moves %d / %d   ·   Mana %d / %d" % [int(h["mp"]), int(st["max_mp"]), int(h["mana"]), int(st["max_mana"])], 16, UI.BLUE))
	_hero_box.add_child(UI.label("Atk %d  Def %d  Pow %d  Know %d  Morale %+d  Luck %+d" % [st["attack"], st["defense"], st["power"], st["knowledge"], st["morale"], st["luck"]], 14, UI.DIM))
	var army := GridContainer.new()
	army.columns = 4
	army.add_theme_constant_override("h_separation", 4)
	for a in Game.state["army"]:
		var cell := UI.vbox(0)
		cell.add_child(UI.troop_icon(a["type"], 56))
		var l := UI.label(str(int(a["count"])), 16)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(l)
		army.add_child(cell)
	_hero_box.add_child(army)
	if Game.state["companion"] != "" or Game.flag("moth"):
		var names := []
		if Game.flag("moth"):
			names.append("Mote")
		if Game.state["companion"] != "":
			names.append(World.PEOPLE[Game.state["companion"]]["name"].split(",")[0])
		_hero_box.add_child(UI.label("With you: " + ", ".join(names), 15, UI.DIM))
	var pending := Progression.pending_levels(Game.state)
	if pending > 0:
		_hero_box.add_child(UI.label("A level-up is waiting.", 16, UI.GOLD))
	_end_day_btn.text = "Rest?" if _end_day_armed else "End day"

func _end_day() -> void:
	if map.walking:
		return
	# Ending a day with moves left needs a second tap, so a mis-tap cannot waste a day.
	if int(Game.state["hero"]["mp"]) > 6 and not _end_day_armed:
		_end_day_armed = true
		_info.text = "You still have %d moves. Tap Rest? to end the day anyway." % int(Game.state["hero"]["mp"])
		_refresh()
		return
	_end_day_armed = false
	Sound.sfx("turn")
	var news := Game.end_day()
	_info.text = "Day %d. The army is rested: %d moves." % [int(Game.state["day"]), int(Game.state["hero"]["mp"])]
	day_ended.emit(news)
	_refresh()

# --- Walking -------------------------------------------------------------

func _walk(path: Array, _costs: Array, target: Dictionary) -> void:
	if map.walking:
		return
	_end_day_armed = false
	map.walking = true
	var prev := Game.hero_pos()
	var step_time := 0.05 if Sound.reduced_motion else 0.13
	var stopped := ""
	for step in path:
		var r := Game.step_to(step, Game.step_cost(prev, step))
		if r == "tired" or r == "blocked":
			stopped = r
			break
		Sound.sfx("step", 0.15)
		var tw := create_tween()
		tw.tween_property(map, "hero_px", map._center(step), step_time)
		await tw.finished
		map.follow_hero()
		prev = step
		if r == "guard":
			stopped = "guard"
			break
	map.walking = false
	Game.save()
	_refresh()
	match stopped:
		"tired":
			_info.text = "The army is tired. End the day to rest, then tap the place again."
			return
		"guard":
			var g := Game.guard_near(Game.hero_pos())
			reached.emit("@battle:" + String(g["id"]), g)
			return
		"blocked":
			return
	# Use the object the walk was heading for once the hero stands next to it.
	if not target.is_empty() and Game.object_visible(target):
		var d: Vector2i = target["pos"] - Game.hero_pos()
		if absi(d.x) <= 1 and absi(d.y) <= 1:
			_use_object(target)

func _use_object(obj: Dictionary) -> void:
	_end_day_armed = false
	var r := Game.interact(obj)
	reached.emit(r, obj)
	_refresh()
