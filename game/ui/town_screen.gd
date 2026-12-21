extends Control
## Saltmere. The steward's plan and settings, buildings, troops, and hero retraining.
## The panorama brightens with each lit lantern. Calling troops into the army
## works only when the hero stands at the town or a signal post.

signal closed

const UIArt := preload("res://assets/art/art.gd")

var at_town := false
var at_post := false
var _tabs: TabContainer
var _steward: VBoxContainer
var _buildings: VBoxContainer
var _troops: VBoxContainer
var _hero: VBoxContainer
var _gold: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := TextureRect.new()
	bg.texture = UIArt.HARBOUR
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var lit := int(Game.state["lanterns"])
	bg.modulate = Color(0.45 + 0.17 * lit, 0.45 + 0.17 * lit, 0.55 + 0.15 * lit)
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.08, 0.35)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var root := UI.vbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 20
	root.offset_right = -20
	root.offset_top = 14
	root.offset_bottom = -14
	add_child(root)
	var head := UI.hbox(14)
	var title := UI.label("Saltmere  ·  %d of 3 lanterns lit" % lit, 28, UI.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_gold = UI.label("", 22)
	_gold.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(_gold)
	head.add_child(UI.button("Back to the map", func(): closed.emit(), 220))
	root.add_child(head)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.anchor_right = 1.0
	root.add_child(_tabs)
	_steward = _tab("Steward")
	_buildings = _tab("Buildings")
	_troops = _tab("Troops")
	_hero = _tab("Hero")
	if at_town or at_post:
		_tabs.current_tab = 2
	_refresh()
	Sound.music("town")

func _tab(name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	var v := UI.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(v)
	scroll.add_child(m)
	_tabs.add_child(scroll)
	return v

func _clear(v: Control) -> void:
	for c in v.get_children():
		c.queue_free()

func _refresh() -> void:
	var town: Dictionary = Game.state["town"]
	_gold.text = "Gold %d  ·  +%d a day" % [int(Game.state["gold"]), Town.income(town) + int(Game.state["mines"]) * 200]
	_fill_steward(town)
	_fill_buildings(town)
	_fill_troops(town)
	_fill_hero()

func _row_label(text: String, w: int = 190) -> Label:
	var l := UI.label(text, 19, UI.DIM)
	l.custom_minimum_size = Vector2(w, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

func _choice_row(title: String, options: Array, current, apply: Callable) -> HBoxContainer:
	var row := UI.hbox(8)
	row.add_child(_row_label(title))
	for opt in options:
		var val = opt[0]
		var b := UI.button(opt[1], func():
			apply.call(val)
			Game.save()
			_refresh(), 120)
		if val == current:
			b.add_theme_color_override("font_color", UI.GOLD)
			b.add_theme_stylebox_override("normal", UI.panel_box(Color(0.3, 0.24, 0.14)))
		row.add_child(b)
	return row

func _fill_steward(town: Dictionary) -> void:
	_clear(_steward)
	var intro := UI.hbox(14)
	intro.add_child(UI.portrait("hester", 96))
	var nb := Town.next_building(town)
	var say := "I build one thing a day and recruit what we can afford. I never spend below the reserve."
	if not town["auto_build"] and not town["auto_recruit"]:
		say = "I'm paused. I'll only collect income until you switch me back on."
	var t := UI.label("Hester: \"%s\"" % say, 20)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.add_child(t)
	_steward.add_child(intro)
	if not nb.is_empty():
		var b: Dictionary = Town.BUILDINGS[nb["key"]]
		var wait := ""
		var spend := Town.spendable(Game.state)
		if spend < int(nb["cost"]):
			wait = "  Needs %d more gold above the reserve." % (int(nb["cost"]) - spend)
		var card := UI.vbox(4)
		card.add_child(UI.label("Next: %s  ·  %d gold" % [b["name"], nb["cost"]], 22, UI.GOLD))
		card.add_child(UI.label("%s  Why: %s%s" % [b["text"], nb["reason"], wait], 18))
		_steward.add_child(UI.panel(card, Color(0.12, 0.14, 0.22, 0.95)))
	else:
		_steward.add_child(UI.label("Every building in this plan is complete.", 19, UI.DIM))
	var plans := []
	for k in Town.PLANS:
		plans.append([k, Town.PLANS[k]["name"]])
	_steward.add_child(_choice_row("Plan", plans, town["plan"], func(v): town["plan"] = v))
	_steward.add_child(_choice_row("Build each day", [[true, "On"], [false, "Paused"]], town["auto_build"], func(v): town["auto_build"] = v))
	_steward.add_child(_choice_row("Recruit each day", [[true, "On"], [false, "Paused"]], town["auto_recruit"], func(v): town["auto_recruit"] = v))
	var res := []
	for r in Town.RESERVES:
		res.append([r, str(r)])
	_steward.add_child(_choice_row("Gold reserve", res, int(town["reserve"]), func(v): town["reserve"] = v))
	_steward.add_child(_choice_row("Keep in town", [["none", "None"], ["quarter", "A quarter"], ["half", "Half"]], town["keep"], func(v): town["keep"] = v))
	if not town["news"].is_empty():
		_steward.add_child(UI.label("Recent news", 20, UI.GOLD))
		for n in town["news"].slice(-6):
			_steward.add_child(UI.label("· " + n, 17, UI.DIM))

func _fill_buildings(town: Dictionary) -> void:
	_clear(_buildings)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in Town.BUILDINGS:
		var b: Dictionary = Town.BUILDINGS[k]
		var built: bool = town["built"].has(k)
		var card := UI.vbox(4)
		card.custom_minimum_size = Vector2(460, 0)
		var status := "Built" if built else ("%d gold" % b["cost"] if not b.get("story", false) else "Restored by the story")
		card.add_child(UI.label("%s  ·  %s" % [b["name"], status], 20, UI.GOLD if built else UI.INK))
		card.add_child(UI.label(b["text"], 17, UI.DIM))
		if not built and Town.can_build(town, k):
			var key: String = k
			var btn := UI.button("Build now (%d)" % b["cost"], func():
				if Town.build(Game.state, key, false):
					Sound.sfx("build")
					Game.save()
					Game.changed.emit()
				_refresh())
			btn.disabled = int(Game.state["gold"]) < int(b["cost"])
			card.add_child(btn)
		elif not built and not b.get("story", false):
			var need := []
			for r in b["req"]:
				if not town["built"].has(r):
					need.append(Town.BUILDINGS[r]["name"])
			card.add_child(UI.label("Needs: " + ", ".join(need), 16, UI.DIM))
		var p := UI.panel(card, Color(0.1, 0.12, 0.2, 0.92) if not built else Color(0.16, 0.15, 0.1, 0.92))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(p)
	_buildings.add_child(grid)

func _fill_troops(town: Dictionary) -> void:
	_clear(_troops)
	var growth := Town.weekly_growth(town)
	var day := int(Game.state["day"])
	var to_week := 7 - ((day - 1) % 7)
	_troops.add_child(UI.label("New recruits arrive in %d day%s." % [to_week, "" if to_week == 1 else "s"], 19, UI.DIM))
	var kinds := {}
	for t in town["pool"]:
		kinds[t] = true
	for t in town["garrison"]:
		kinds[t] = true
	for t in growth:
		kinds[t] = true
	for t in kinds:
		var row := UI.hbox(12)
		row.add_child(UI.troop_icon(t, 64))
		var info := Creatures.t(t)
		var txt := "%s  ·  %d gold each\nWaiting to hire: %d   ·   In the garrison: %d   ·   +%d a week" % [info["name"], info["cost"],
			int(town["pool"].get(t, 0)), int(town["garrison"].get(t, 0)), int(growth.get(t, 0))]
		var l := UI.label(txt, 18)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		_troops.add_child(row)
	var hire := UI.button("Hire all I can afford now (ignores the reserve)", func():
		var got := Town.recruit_all(Game.state, false)
		if not got.is_empty():
			Sound.sfx("build")
		Game.save()
		Game.changed.emit()
		_refresh())
	_troops.add_child(hire)
	var r := Town.reinforcements(town)
	var parts := []
	for t in r:
		parts.append("%d %s" % [r[t], Creatures.t(t)["name"]])
	var call_text := "Call troops to the army: " + (", ".join(parts) if not parts.is_empty() else "nobody is free")
	var call := UI.button(call_text, func():
		var moved := Town.call_reinforcements(Game.state)
		if not moved.is_empty():
			Sound.sfx("pickup")
		Game.save()
		Game.changed.emit()
		_refresh())
	call.disabled = parts.is_empty() or not (at_town or at_post)
	_troops.add_child(call)
	if not (at_town or at_post):
		_troops.add_child(UI.label("Troops can join the army at Saltmere or at a signal post.", 17, UI.DIM))
	_troops.add_child(UI.label("Army: " + UI.army_text(Game.state["army"]), 18))

func _fill_hero() -> void:
	_clear(_hero)
	var st := Game.stats()
	var names := []
	for sp in st["spells"]:
		names.append(Creatures.SPELLS[sp]["name"])
	_hero.add_child(UI.label("Spells: " + ", ".join(names), 20, UI.BLUE))
	var picks: Array = Game.state["hero"]["picks"]
	if picks.is_empty():
		_hero.add_child(UI.label("Level-up choices appear here. You can swap each one for the other option at any time, for free.", 18, UI.DIM))
	for i in range(picks.size()):
		var p: Dictionary = picks[i]
		var idx := i
		var row := UI.hbox(10)
		row.add_child(_row_label("Level %d" % int(p["level"]), 100))
		for o in p["offers"]:
			var key: String = o
			var b := UI.button(Progression.UPGRADES[key]["name"], func():
				if p["pick"] != key:
					Progression.retrain(Game.state, idx)
					Game.save()
					Game.changed.emit()
					_refresh(), 200)
			if p["pick"] == key:
				b.add_theme_color_override("font_color", UI.GOLD)
				b.add_theme_stylebox_override("normal", UI.panel_box(Color(0.3, 0.24, 0.14)))
			row.add_child(b)
		_hero.add_child(row)
	if not Game.state["hero"]["artifacts"].is_empty():
		for a in Game.state["hero"]["artifacts"]:
			var info: Dictionary = Progression.ARTIFACTS[a]
			_hero.add_child(UI.label("%s: %s" % [info["name"], info["text"]], 18))
