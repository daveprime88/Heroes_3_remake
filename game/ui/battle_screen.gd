extends Control
## The battle screen. Shows the rules' events as animation and turns taps into commands.
##
## A first tap on a hex or an enemy shows a preview: the path, expected kills and the
## counter-strike. A second tap on the same place confirms. While events play, a tap
## finishes the animation up to the next decision and is then discarded, so it
## can never issue an order.

signal done(result: Dictionary)

const UIArt := preload("res://assets/art/art.gd")
const R := 50.0
const STEP_TIME := 0.09

var battle: Battle
var object_id := ""
var terrain := "glade"
var disp := {}
var field_origin := Vector2.ZERO
var _ev_i := 0
var _playing := false
var _skip_release := false
var _anim: Tween
var _floaters: Array = []
var _projectile := {}
var _sparkles: Array = []
var _banner := ""
var _banner_t := 0.0
var _time := 0.0

var sel_cell := Vector2i(-1, -1)
var sel_target := -1
var sel_kind := ""
var spell_mode := ""
var _auto_armed := false

var _order_row: HBoxContainer
var _round_label: Label
var _mana_label: Label
var _info: Label
var _log_label: Label
var _log_panel: PanelContainer
var _log_text: Label
var _btn_wait: Button
var _btn_defend: Button
var _btn_spell: Button
var _btn_auto: Button
var _btn_speed: Button
var _spell_popup: Control
var _result_shown := false

func setup(b: Battle, obj_id: String) -> void:
	battle = b
	object_id = obj_id
	if obj_id in ["lantern_breakwater", "harbour_storm"]:
		terrain = "shore"
	elif obj_id in ["lantern_mill", "mill_drakes", "bridge_sentries", "moth_guard"]:
		terrain = "meadow"
	elif obj_id == "lantern_market":
		terrain = "market"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	for s in battle.stacks:
		disp[s["id"]] = {"pos": _px(s["pos"]), "count": s["start_count"], "alpha": 1.0, "flash": 0.0, "off": Vector2.ZERO}
	# Stacks that the replay already moved, killed or changed appear in their saved state.
	_sync_all()
	_ev_i = battle.events.size()
	_after_events()
	Sound.music("battle")

func _build_ui() -> void:
	var top := UI.hbox(8)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 8
	top.offset_bottom = 64
	add_child(top)
	var ol := UI.label("Next:", 18, UI.DIM)
	ol.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(ol)
	_order_row = UI.hbox(6)
	_order_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_order_row)
	_round_label = UI.label("", 18, UI.DIM)
	_round_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(_round_label)
	_mana_label = UI.label("", 18, UI.BLUE)
	_mana_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(_mana_label)
	var log_btn := UI.button("Log", _toggle_log, 80)
	top.add_child(log_btn)

	var bottom := UI.hbox(8)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 16
	bottom.offset_right = -16
	bottom.offset_top = -72
	bottom.offset_bottom = -10
	add_child(bottom)
	_btn_wait = UI.button("Wait", func(): _command({"t": "wait"}), 100)
	_btn_defend = UI.button("Defend", func(): _command({"t": "defend"}), 110)
	_btn_spell = UI.button("Spells", _open_spells, 110)
	_btn_auto = UI.button("Quick combat", _quick, 160)
	_btn_speed = UI.button("Speed ×1", _toggle_speed, 120)
	for b in [_btn_wait, _btn_defend, _btn_spell]:
		bottom.add_child(b)
	_info = UI.label("", 19, UI.INK, true)
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_info)
	bottom.add_child(_btn_auto)
	bottom.add_child(_btn_speed)
	_update_speed_label()

	_log_label = UI.label("", 16, UI.DIM, true)
	_log_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_log_label.offset_left = 24
	_log_label.offset_right = -24
	_log_label.offset_top = -104
	_log_label.offset_bottom = -76
	_log_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_log_label)

	_log_text = UI.label("", 17, UI.INK, true)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(_log_text)
	_log_text.custom_minimum_size = Vector2(600, 0)
	var col := UI.vbox(8)
	col.add_child(UI.label("Battle log", 22, UI.GOLD))
	col.add_child(scroll)
	col.add_child(UI.button("Close", _toggle_log))
	_log_panel = UI.panel(col)
	_log_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_log_panel.visible = false
	add_child(_log_panel)

func _toggle_log() -> void:
	_log_panel.visible = not _log_panel.visible
	_log_text.text = "\n".join(battle.log_lines.slice(-60))
	_log_panel.reset_size()
	_log_panel.position = (size - _log_panel.size) / 2

func _speed() -> float:
	return 2.2 if Sound.fast_battles else 1.0

func _toggle_speed() -> void:
	Sound.fast_battles = not Sound.fast_battles
	Sound.save_settings()
	_update_speed_label()

func _update_speed_label() -> void:
	_btn_speed.text = "Speed ×2" if Sound.fast_battles else "Speed ×1"

# --- Geometry ------------------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()

func _layout() -> void:
	var fw := sqrt(3.0) * R * (Hex.COLS + 0.5)
	var fh := R * (1.5 * (Hex.ROWS - 1) + 2.0)
	var area_top := 70.0
	var area_bottom := size.y - 108.0
	field_origin = Vector2((size.x - fw) / 2.0 + sqrt(3.0) * R / 2.0, area_top + (area_bottom - area_top - fh) / 2.0 + R + 10)
	for s in battle.stacks if battle else []:
		if disp.has(s["id"]) and not _playing:
			disp[s["id"]]["pos"] = _px(s["pos"])

func _px(c: Vector2i) -> Vector2:
	return field_origin + Hex.to_pixel(c, R)

func _cell_at(pos: Vector2) -> Vector2i:
	# Unit art stands above its hex, so a tap on the art selects that stack.
	var best := Vector2i(-1, -1)
	var best_y := -INF
	for s in battle.stacks:
		if not battle.alive(s):
			continue
		var c := _px(s["pos"])
		var r := Rect2(c + Vector2(-R * 0.75, -R * 1.55), Vector2(R * 1.5, R * 2.15))
		if r.has_point(pos) and c.y > best_y:
			best_y = c.y
			best = s["pos"]
	if best.x >= 0:
		return best
	return Hex.from_pixel(pos - field_origin, R)

# --- Event playback ------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if _banner_t > 0:
		_banner_t -= delta
	for f in _floaters:
		f["t"] += delta
	_floaters = _floaters.filter(func(f): return f["t"] < 1.1)
	for sp in _sparkles:
		sp["t"] += delta
	_sparkles = _sparkles.filter(func(sp): return sp["t"] < 0.7)
	for id in disp:
		disp[id]["flash"] = maxf(0.0, disp[id]["flash"] - delta * 3.0)
	queue_redraw()

func _after_events() -> void:
	if _ev_i < battle.events.size():
		_playing = true
		_play_next()
		return
	_playing = false
	_sync_all()
	_refresh_hud()
	if battle.outcome != "" and not _result_shown:
		_result_shown = true
		await get_tree().create_timer(0.5 / _speed()).timeout
		_show_result()

func _play_next() -> void:
	if _ev_i >= battle.events.size():
		_after_events()
		return
	var e: Dictionary = battle.events[_ev_i]
	_ev_i += 1
	var sp := _speed()
	var reduced := Sound.reduced_motion
	_anim = create_tween()
	match e["t"]:
		"round":
			_banner = "Round %d" % e["n"]
			_banner_t = 0.7 / sp
			_anim.tween_interval(0.35 / sp)
		"turn":
			_refresh_hud(e["id"])
			if battle.stack_by_id(e["id"])["side"] == "enemy":
				Sound.sfx("turn")
				_anim.tween_interval(0.12 / sp)
			else:
				_anim.tween_interval(0.01)
		"move":
			var d: Dictionary = disp[e["id"]]
			var path: Array = e["path"]
			Sound.sfx("step", 0.1)
			if reduced:
				_anim.tween_method(func(v): d["pos"] = v, d["pos"], _px(battle._cell(path.back())), 0.12 / sp)
			else:
				for i in range(1, path.size()):
					var to := _px(battle._cell(path[i]))
					_anim.tween_method(func(v): d["pos"] = v, _px(battle._cell(path[i - 1])), to, STEP_TIME / sp)
		"attack":
			_animate_attack(e, sp, reduced)
		"spell":
			Sound.sfx("spell")
			var ids := []
			if e["hits"].is_empty():
				ids.append(e["target"])
			for h in e["hits"]:
				ids.append(h["id"])
			for id in ids:
				if id >= 0:
					_sparkles.append({"pos": disp[id]["pos"] + Vector2(0, -R * 0.6), "t": 0.0, "color": UI.BLUE})
			_anim.tween_interval(0.35 / sp)
			_anim.tween_callback(func():
				for h in e["hits"]:
					disp[h["id"]]["count"] = h["count"]
					disp[h["id"]]["flash"] = 1.0
					_float(disp[h["id"]]["pos"], "-%d" % h["kills"] if h["kills"] > 0 else "%d dmg" % h["dmg"], UI.RED)
				if e["spell"] == "mend":
					disp[e["target"]]["count"] = e["count"]
					disp[e["target"]]["alpha"] = 1.0
					_float(disp[e["target"]]["pos"], "Mended", UI.GREEN)
				elif e["spell"] in ["ward", "haste", "glimmer"]:
					_float(disp[e["target"]]["pos"], Creatures.SPELLS[e["spell"]]["name"], UI.BLUE))
			_anim.tween_interval(0.25 / sp)
		"death":
			var d: Dictionary = disp[e["id"]]
			_anim.tween_method(func(v): d["alpha"] = v, 1.0, 0.0, 0.3 / sp)
		"defend":
			_float(disp[e["id"]]["pos"], "Defend", UI.BLUE)
			Sound.sfx("defend")
			_anim.tween_interval(0.25 / sp)
		"wait":
			_float(disp[e["id"]]["pos"], "Wait", UI.DIM)
			_anim.tween_interval(0.2 / sp)
		"morale":
			_float(disp[e["id"]]["pos"], "Morale! Acts again", UI.GOLD)
			_anim.tween_interval(0.45 / sp)
		_:
			_anim.tween_interval(0.01)
	_anim.tween_callback(_play_next)

func _animate_attack(e: Dictionary, sp: float, reduced: bool) -> void:
	var a: Dictionary = disp[e["id"]]
	var t: Dictionary = disp[e["target"]]
	var dir: Vector2 = (t["pos"] - a["pos"]).normalized()
	var impact := func():
		Sound.sfx("melee" if e["kind"] != "ranged" else "arrow", 0.08)
		t["count"] = e["count"]
		t["flash"] = 1.0
		var txt := "-%d" % e["kills"] if e["kills"] > 0 else "%d dmg" % e["dmg"]
		if e["lucky"]:
			txt = "Lucky! " + txt
		_float(t["pos"], txt, UI.GOLD if e["lucky"] else UI.RED)
		a["count"] = e["self_count"]
	if e["kind"] == "ranged":
		var from: Vector2 = a["pos"] + Vector2(0, -R * 0.8)
		var to: Vector2 = t["pos"] + Vector2(0, -R * 0.6)
		_anim.tween_method(func(v): a["off"] = -dir * 6.0 * v, 0.0, 1.0, 0.1 / sp)
		_anim.tween_method(func(v):
			_projectile = {"from": from, "to": to, "t": v}, 0.0, 1.0, 0.3 / sp)
		_anim.tween_callback(func():
			_projectile = {}
			a["off"] = Vector2.ZERO
			impact.call())
		_anim.tween_interval(0.25 / sp)
		return
	if e["kind"] == "retaliate":
		_float(a["pos"] + Vector2(0, -R * 1.6), "Strikes back", UI.DIM)
	if reduced:
		_anim.tween_interval(0.1 / sp)
		_anim.tween_callback(impact)
		_anim.tween_interval(0.2 / sp)
		return
	# Wind-up, contact, recovery: the readable rhythm of every melee blow.
	_anim.tween_method(func(v): a["off"] = -dir * 10.0 * v, 0.0, 1.0, 0.12 / sp)
	_anim.tween_method(func(v): a["off"] = dir * 22.0 * v - dir * 10.0 * (1.0 - v), 0.0, 1.0, 0.08 / sp)
	_anim.tween_callback(impact)
	_anim.tween_method(func(v): a["off"] = dir * 22.0 * (1.0 - v), 0.0, 1.0, 0.16 / sp)
	_anim.tween_interval(0.12 / sp)

func _float(pos: Vector2, text: String, color: Color) -> void:
	_floaters.append({"pos": pos + Vector2(0, -R * 1.2), "text": text, "color": color, "t": 0.0})

## Finishes every pending animation at once and shows the true state.
func _skip() -> void:
	if _anim:
		_anim.kill()
	_projectile = {}
	_ev_i = battle.events.size()
	_after_events()

func _sync_all() -> void:
	for s in battle.stacks:
		var d: Dictionary = disp[s["id"]]
		d["pos"] = _px(s["pos"])
		d["count"] = s["count"]
		d["alpha"] = 1.0 if battle.alive(s) else 0.0
		d["off"] = Vector2.ZERO

# --- Commands ------------------------------------------------------------

func _can_act() -> bool:
	if _playing or battle.outcome != "" or _result_shown:
		return false
	var a := battle.active()
	return not a.is_empty() and a["side"] == "player"

func _command(cmd: Dictionary) -> void:
	if not _can_act() and cmd.get("t") != "auto":
		return
	_clear_selection()
	if battle.apply(cmd):
		Game.record_command(cmd)
		_after_events()
	else:
		_info.text = "That is not possible right now."

func _quick() -> void:
	if not _can_act():
		return
	if not _auto_armed:
		_auto_armed = true
		_info.text = "Tap Quick combat again: the army fights the rest of the battle on its own."
		return
	_auto_armed = false
	Sound.fast_battles = true
	_update_speed_label()
	_command({"t": "auto"})

func _clear_selection() -> void:
	sel_cell = Vector2i(-1, -1)
	sel_target = -1
	sel_kind = ""
	spell_mode = ""
	_auto_armed = false

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if event.pressed:
		if _playing:
			# This tap only skips. Its release must not become an order.
			_skip_release = true
			_skip()
		return
	if _skip_release:
		_skip_release = false
		return
	if not _can_act():
		return
	_tap(event.position)

func _tap(pos: Vector2) -> void:
	var cell := _cell_at(pos)
	if not Hex.in_bounds(cell):
		_clear_selection()
		_refresh_hud()
		return
	var act := battle.active()
	var st := battle.stack_at(cell)
	if spell_mode != "":
		_tap_spell(st)
		return
	if not st.is_empty() and st["side"] == "enemy":
		_tap_enemy(st, pos, act)
		return
	if not st.is_empty():
		_info.text = _describe(st)
		sel_cell = Vector2i(-1, -1)
		return
	var r := battle.reach(act)
	if not r.has(cell):
		_info.text = "Out of reach this turn." if not battle.obstacles.has(cell) else "Blocked."
		_clear_selection()
		return
	if sel_kind == "move" and sel_cell == cell:
		_command({"t": "move", "to": [cell.x, cell.y]})
		return
	_clear_selection()
	sel_kind = "move"
	sel_cell = cell
	_info.text = "Move here? Tap again to confirm."

func _tap_enemy(enemy: Dictionary, pos: Vector2, act: Dictionary) -> void:
	if battle.can_shoot(act):
		if sel_kind == "shoot" and sel_target == enemy["id"]:
			_command({"t": "shoot", "target": enemy["id"]})
			return
		_clear_selection()
		sel_kind = "shoot"
		sel_target = enemy["id"]
		var p := battle.preview(act["id"], enemy["id"], act["pos"], "ranged")
		_info.text = "Shoot %s: kills %s. No counter-strike. Tap again to shoot." % [_name(enemy), _range(p["kmin"], p["kmax"])]
		return
	var from := _attack_cell(enemy, pos, act)
	if from.x < 0:
		_info.text = _describe(enemy) + "  Out of reach."
		_clear_selection()
		return
	if sel_kind == "attack" and sel_target == enemy["id"] and sel_cell == from:
		_command({"t": "attack", "target": enemy["id"], "from": [from.x, from.y]})
		return
	_clear_selection()
	sel_kind = "attack"
	sel_target = enemy["id"]
	sel_cell = from
	var p := battle.preview(act["id"], enemy["id"], from, "melee")
	var txt := "Attack %s: kills %s." % [_name(enemy), _range(p["kmin"], p["kmax"])]
	if p["rmax"] > 0:
		txt += " It strikes back: you lose %s." % _range(p["rmin"], p["rmax"])
	elif enemy["reaction"]:
		txt += " It cannot strike back if it falls."
	else:
		txt += " It already struck back this round."
	_info.text = txt + " Tap again to attack."

## The hex to attack from: the side of the enemy that was tapped, if reachable,
## otherwise the reachable side closest to the attacker.
func _attack_cell(enemy: Dictionary, pos: Vector2, act: Dictionary) -> Vector2i:
	var r := battle.reach(act)
	var options := []
	for n in Hex.neighbors(enemy["pos"]):
		if n == act["pos"] or r.has(n):
			options.append(n)
	if options.is_empty():
		return Vector2i(-1, -1)
	if sel_kind == "attack" and sel_target == enemy["id"] and sel_cell in options:
		return sel_cell
	var centre := _px(enemy["pos"])
	var want := (pos - centre)
	if want.length() > R * 0.35:
		var best: Vector2i = options[0]
		var best_dot := -INF
		for n in options:
			var dot := (_px(n) - centre).normalized().dot(want.normalized())
			if dot > best_dot:
				best_dot = dot
				best = n
		return best
	if act["pos"] in options:
		return act["pos"]
	options.sort_custom(func(a, b): return r.get(a, 0) < r.get(b, 0))
	return options[0]

func _open_spells() -> void:
	if not _can_act():
		return
	if _spell_popup:
		_spell_popup.queue_free()
		_spell_popup = null
		return
	var col := UI.vbox(8)
	col.add_child(UI.label("Spellbook  ·  %d mana" % int(battle.hero["mana"]), 22, UI.GOLD))
	if battle.hero_cast_round == battle.round_no:
		col.add_child(UI.label("The hero has already cast a spell this round.", 18, UI.DIM))
	for sp in battle.hero["spells"]:
		var info: Dictionary = Creatures.SPELLS[sp]
		var b := UI.button("%s  (%d)" % [info["name"], info["cost"]], func(): _pick_spell(sp))
		b.disabled = not battle.can_cast(sp)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		col.add_child(b)
		var amount := Creatures.spell_amount(sp, int(battle.hero["power"]))
		var t := String(info["text"]).split(" Outside battle")[0]
		if amount > 0:
			t += " Now: %d." % amount
		col.add_child(UI.label(t, 16, UI.DIM))
	col.add_child(UI.button("Close", func():
		_spell_popup.queue_free()
		_spell_popup = null))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.custom_minimum_size = Vector2(540, 0)
	scroll.add_child(col)
	_spell_popup = UI.overlay(UI.panel(scroll), 0.4)
	add_child(_spell_popup)

func _pick_spell(sp: String) -> void:
	_spell_popup.queue_free()
	_spell_popup = null
	_clear_selection()
	var info: Dictionary = Creatures.SPELLS[sp]
	if info["target"] == "all_enemies":
		_command({"t": "spell", "spell": sp, "target": -1})
		return
	spell_mode = sp
	_info.text = "%s: tap %s." % [info["name"], "an enemy stack" if info["target"] == "enemy" else "one of your stacks"]

func _tap_spell(st: Dictionary) -> void:
	var info: Dictionary = Creatures.SPELLS[spell_mode]
	var want := "enemy" if info["target"] == "enemy" else "player"
	if st.is_empty() or st["side"] != want:
		_info.text = "%s needs %s." % [info["name"], "an enemy stack" if want == "enemy" else "one of your stacks"]
		return
	if sel_target == st["id"]:
		var sp := spell_mode
		_command({"t": "spell", "spell": sp, "target": st["id"]})
		return
	sel_target = st["id"]
	var amount := Creatures.spell_amount(spell_mode, int(battle.hero["power"]))
	var txt := "Cast %s on %s" % [info["name"], _name(st)]
	if spell_mode == "ember":
		var dmg := amount / 2 if Creatures.has_trait(st["type"], "ward") else amount
		txt += ": kills %d" % battle.kills_for(st, dmg)
	txt += ". Tap again to cast."
	_info.text = txt

func _range(a: int, b: int) -> String:
	return str(a) if a == b else "%d–%d" % [a, b]

func _name(s: Dictionary) -> String:
	return "%d %s" % [s["count"], Creatures.t(s["type"])["name"]]

func _describe(s: Dictionary) -> String:
	var t := Creatures.t(s["type"])
	var shots := " Shots %d." % s["shots"] if t["shots"] > 0 else ""
	return "%s: attack %d, defence %d, damage %d–%d, health %d, speed %d.%s %s" % [_name(s), t["atk"], t["def"],
		t["dmin"], t["dmax"], t["hp"], battle.speed(s), shots, t["blurb"]]

# --- HUD -----------------------------------------------------------------

func _refresh_hud(active_override: int = -1) -> void:
	for c in _order_row.get_children():
		c.queue_free()
	var ids := battle.upcoming(9)
	if active_override >= 0 and (ids.is_empty() or ids[0] != active_override):
		ids.push_front(active_override)
	for i in range(mini(ids.size(), 9)):
		var s := battle.stack_by_id(ids[i])
		var box := PanelContainer.new()
		var st := UI.panel_box(Color(0.16, 0.22, 0.34) if s["side"] == "player" else Color(0.34, 0.14, 0.14))
		st.content_margin_left = 4
		st.content_margin_right = 4
		st.content_margin_top = 2
		st.content_margin_bottom = 2
		st.shadow_size = 0
		if i == 0:
			st.border_color = UI.GOLD
			st.set_border_width_all(3)
		box.add_theme_stylebox_override("panel", st)
		var h := UI.hbox(2)
		h.add_child(UI.troop_icon(s["type"], 40))
		var l := UI.label(str(s["count"]), 16)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		h.add_child(l)
		box.add_child(h)
		_order_row.add_child(box)
	_round_label.text = "Round %d" % battle.round_no
	_mana_label.text = "Mana %d" % int(battle.hero["mana"])
	var can := _can_act()
	for b in [_btn_wait, _btn_defend, _btn_spell, _btn_auto]:
		b.disabled = not can
	if can:
		var a := battle.active()
		_btn_wait.disabled = battle.waited_this_round.has(a["id"])
		_btn_spell.disabled = battle.hero_cast_round == battle.round_no or battle.hero["spells"].is_empty()
		if sel_kind == "" and spell_mode == "":
			var hint := "Shoot an enemy, or move." if battle.can_shoot(a) else "Tap an enemy to attack, or a glowing hex to move."
			_info.text = "%s acts. %s" % [_name(a), hint]
	var lines := battle.log_lines.slice(-2)
	_log_label.text = "  ·  ".join(lines)

# --- Drawing -------------------------------------------------------------

func _draw() -> void:
	_draw_ground()
	var act := battle.active()
	var reach := {}
	if _can_act():
		reach = battle.reach(act)
	for r in range(Hex.ROWS):
		for c in range(Hex.COLS):
			var cell := Vector2i(c, r)
			var fill := Color(1, 1, 1, 0.035 if (c + r) % 2 == 0 else 0.06)
			if reach.has(cell) and cell != act["pos"]:
				fill = Color(1, 0.86, 0.5, 0.2)
			if cell == sel_cell:
				fill = Color(1, 0.86, 0.5, 0.45)
			_hex(cell, fill, Color(1, 1, 1, 0.14), 1.5)
	if _can_act() and sel_kind in ["move", "attack"] and sel_cell.x >= 0:
		var path := battle.path_for(act, sel_cell)
		for i in range(1, path.size()):
			draw_line(_px(battle._cell(path[i - 1])), _px(battle._cell(path[i])), Color(1, 0.9, 0.6, 0.8), 4.0)
	for cell in battle.obstacles:
		_draw_obstacle(cell)
	var order := battle.stacks.duplicate()
	order.sort_custom(func(a, b): return disp[a["id"]]["pos"].y < disp[b["id"]]["pos"].y)
	for s in order:
		_draw_stack(s, act)
	if not _projectile.is_empty():
		var f: Vector2 = _projectile["from"]
		var t: Vector2 = _projectile["to"]
		var v: float = _projectile["t"]
		var p := f.lerp(t, v) + Vector2(0, -sin(v * PI) * 70.0)
		var p2 := f.lerp(t, maxf(0, v - 0.08)) + Vector2(0, -sin(maxf(0, v - 0.08) * PI) * 70.0)
		draw_line(p2, p, Color(1, 0.9, 0.6), 3.0)
		draw_circle(p, 4, Color(1, 0.95, 0.8))
	for sp in _sparkles:
		var k: float = sp["t"] / 0.7
		for i in range(8):
			var a := TAU * i / 8.0 + k * 2.0
			draw_circle(sp["pos"] + Vector2(cos(a), sin(a)) * (10 + 36 * k), 4 * (1 - k), sp["color"])
	var font := get_theme_default_font()
	for f in _floaters:
		var k: float = f["t"] / 1.1
		var col: Color = f["color"]
		col.a = 1.0 - k * k
		var pos: Vector2 = f["pos"] + Vector2(0, -40 * k)
		var w := font.get_string_size(f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string_outline(font, pos - Vector2(w / 2, 0), f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0, 0, 0, col.a))
		draw_string(font, pos - Vector2(w / 2, 0), f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
	if _banner_t > 0:
		var w2 := font.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var bp := Vector2(size.x / 2 - w2 / 2, size.y * 0.42)
		draw_string_outline(font, bp, _banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 8, Color(0, 0, 0, 0.8))
		draw_string(font, bp, _banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.GOLD)

func _draw_ground() -> void:
	var top := Color(0.12, 0.2, 0.16)
	var bot := Color(0.2, 0.3, 0.18)
	match terrain:
		"shore":
			top = Color(0.1, 0.18, 0.3)
			bot = Color(0.45, 0.42, 0.36)
		"market":
			top = Color(0.14, 0.13, 0.22)
			bot = Color(0.32, 0.3, 0.3)
		"meadow":
			top = Color(0.16, 0.24, 0.2)
			bot = Color(0.3, 0.38, 0.22)
	var steps := 12
	for i in range(steps):
		var y0 := size.y * i / steps
		draw_rect(Rect2(0, y0, size.x, size.y / steps + 1), top.lerp(bot, float(i) / (steps - 1)))
	if terrain == "shore":
		for i in range(6):
			var y := 40.0 + i * 14
			draw_line(Vector2(0, y), Vector2(size.x, y + sin(_time + i) * 6), Color(0.6, 0.75, 0.9, 0.12), 2.0)
	if terrain == "market":
		for i in range(14):
			draw_rect(Rect2(i * size.x / 14.0 + 10, 64, 60, 20), Color(0.5, 0.3, 0.25, 0.25))
	for i in range(30):
		var p := Vector2(fmod(i * 197.0, size.x), 80 + fmod(i * 131.0, maxf(1.0, size.y - 160)))
		draw_circle(p, 2, Color(1, 1, 1, 0.05))

func _hex(cell: Vector2i, fill: Color, edge: Color, width: float) -> void:
	var c := _px(cell)
	var pts := PackedVector2Array()
	for i in range(6):
		var a := deg_to_rad(60 * i - 30)
		pts.append(c + Vector2(cos(a), sin(a)) * (R - 2))
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, edge, width, true)

func _draw_obstacle(cell: Vector2i) -> void:
	var c := _px(cell)
	match terrain:
		"shore":
			draw_circle(c + Vector2(0, 6), 26, Color(0.35, 0.36, 0.4))
			draw_circle(c + Vector2(-8, 0), 16, Color(0.48, 0.5, 0.55))
		"market":
			draw_rect(Rect2(c + Vector2(-22, -16), Vector2(44, 34)), Color(0.45, 0.3, 0.18))
			draw_line(c + Vector2(-22, -16), c + Vector2(22, 18), Color(0.3, 0.2, 0.1), 3.0)
		_:
			draw_rect(Rect2(c + Vector2(-5, -6), Vector2(10, 24)), Color(0.35, 0.24, 0.14))
			draw_circle(c + Vector2(0, -16), 24, Color(0.14, 0.32, 0.18))
			draw_circle(c + Vector2(-7, -22), 14, Color(0.2, 0.42, 0.24))

func _draw_stack(s: Dictionary, act: Dictionary) -> void:
	var d: Dictionary = disp[s["id"]]
	if d["alpha"] <= 0.01:
		return
	var c: Vector2 = d["pos"] + d["off"]
	var mod := Color(1, 1, 1, d["alpha"])
	var is_active: bool = not act.is_empty() and act["id"] == s["id"] and not _playing
	draw_set_transform(c + Vector2(0, R * 0.42), 0.0, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, R * 0.62, Color(0, 0, 0, 0.35 * d["alpha"]))
	if is_active:
		draw_circle(Vector2.ZERO, R * 0.8, Color(1, 0.82, 0.4, 0.35 + 0.15 * sin(_time * 5)))
	if s["id"] == sel_target:
		draw_arc(Vector2.ZERO, R * 0.8, 0, TAU, 32, UI.RED, 6.0)
	draw_set_transform(Vector2.ZERO)
	var tex: Texture2D = UIArt.troop(s["type"])
	if tex:
		var sz := tex.get_size()
		var h := R * 1.75
		var w := h * sz.x / sz.y
		if w > R * 1.9:
			w = R * 1.9
			h = w * sz.y / sz.x
		var feet := c + Vector2(0, R * 0.42)
		var rect := Rect2(feet + Vector2(-w / 2, -h), Vector2(w, h))
		draw_texture_rect(tex, rect, false, mod)
		if d["flash"] > 0:
			draw_texture_rect(tex, rect, false, Color(1, 0.4, 0.3, d["flash"] * 0.6 * d["alpha"]))
	if s["marked"]:
		draw_circle(c + Vector2(R * 0.55, -R * 1.1), 9, Color(0.6, 0.85, 1.0, 0.6 + 0.4 * sin(_time * 6)))
	if s["defending"]:
		draw_colored_polygon(PackedVector2Array([c + Vector2(-R * 0.75, -R * 0.9), c + Vector2(-R * 0.45, -R * 0.95), c + Vector2(-R * 0.45, -R * 0.6), c + Vector2(-R * 0.6, -R * 0.45), c + Vector2(-R * 0.75, -R * 0.6)]), UI.BLUE)
	if s["ward"] > 0:
		draw_arc(c + Vector2(0, -R * 0.5), R * 0.95, 0, TAU, 40, Color(0.6, 0.85, 1.0, 0.45), 3.0)
	var font := get_theme_default_font()
	var txt := str(d["count"])
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var badge := Rect2(c + Vector2(-tw / 2 - 10, R * 0.48), Vector2(tw + 20, 26))
	var bcol := Color(0.15, 0.3, 0.55, 0.95 * d["alpha"]) if s["side"] == "player" else Color(0.55, 0.16, 0.14, 0.95 * d["alpha"])
	draw_rect(badge, bcol)
	draw_rect(badge, Color(1, 0.85, 0.5, 0.8 * d["alpha"]), false, 1.5)
	draw_string(font, badge.position + Vector2(10, 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, d["alpha"]))

# --- Result --------------------------------------------------------------

func _show_result() -> void:
	var res := Game.finish_battle(battle)
	if res.is_empty():
		return
	Sound.sfx("victory" if res["outcome"] == "win" else "defeat")
	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(620, 0)
	var win: bool = res["outcome"] == "win"
	col.add_child(UI.label("Victory" if win else "The army falls back", 34, UI.GOLD if win else UI.RED))
	col.add_child(UI.label("Your losses: %s" % _losses_text(res["lost"]), 20))
	col.add_child(UI.label("Enemy losses: %s" % _losses_text(res["killed"]), 20))
	if win:
		col.add_child(UI.label("Experience: +%d" % res["xp"], 20, UI.BLUE))
	else:
		var hint_pages: Array = World.STORY.get(res["story"], [])
		if not hint_pages.is_empty():
			col.add_child(UI.label("Hint: " + String(hint_pages[0]["text"]), 19, UI.DIM))
		col.add_child(UI.label("Nothing was lost. The army is back where it stood before the battle.", 18, UI.DIM))
	var row := UI.hbox(12)
	if not win:
		row.add_child(UI.button("Try again", func(): done.emit({"retry": object_id}), 200))
	row.add_child(UI.button("Continue" if win else "Back to the map", func(): done.emit(res), 220))
	col.add_child(row)
	add_child(UI.overlay(UI.panel(col), 0.55))

func _losses_text(d: Dictionary) -> String:
	if d.is_empty():
		return "none"
	var parts := []
	for t in d:
		parts.append("%d %s" % [d[t], Creatures.t(t)["name"]])
	return ", ".join(parts)
