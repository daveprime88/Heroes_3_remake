extends Control
## The battle screen. Shows the rules' events as animation and turns taps into commands.
##
## A first tap on a hex or an enemy shows a preview: the path, expected kills and the
## counter-strike. A second tap on the same place confirms. While events play, a tap
## finishes the animation up to the next decision and is then discarded, so it
## can never issue an order.
##
## Everything drawn here is cosmetic. The rules decide every number before the
## animation starts, so playback speed, reduced motion and a skip change only
## what the player sees, never the result.

signal done(result: Dictionary)

const UIArt := preload("res://assets/art/art.gd")
const FX := preload("res://ui/battle_fx.gd")
const Spellbook := preload("res://ui/spellbook.gd")
const NewMark := preload("res://ui/new_mark.gd")
const Pictures := preload("res://ui/result_pictures.gd")
const R := 50.0
const STEP_TIME := 0.09
const FLOAT_RISE := 40.0
const FLOAT_TIME := 1.1
## Font sizes the hint steps down through to stay within two lines. Three lines
## would make the bottom bar taller than its band on a 1280-wide screen.
const INFO_SIZES := [19, 17, 15]

## How each creature fights on screen. `scale` sizes the art, `hit` picks the
## impact effect, `shot` the projectile and `tint` the colour of its effects.
## `lunge` is how far a melee blow travels in pixels. A spirit hovers and
## dissolves when it falls, where a body topples.
const LOOK := {
	"quay_guard": {"scale": 1.0, "hit": "thrust", "tint": Color(1.0, 0.92, 0.7), "lunge": 20.0},
	"briar_scout": {"scale": 0.97, "hit": "thrust", "shot": "arrow", "tint": Color(0.85, 1.0, 0.7), "lunge": 14.0},
	"hillrunner": {"scale": 1.06, "hit": "slash", "tint": Color(1.0, 0.96, 0.85), "lunge": 32.0},
	"bell_warden": {"scale": 1.1, "hit": "slam", "tint": Color(1.0, 0.82, 0.4), "lunge": 14.0, "heavy": true},
	"moth_swarm": {"scale": 0.95, "hit": "dust", "tint": Color(1.0, 0.9, 0.55), "lunge": 22.0, "spirit": true},
	"fog_wisp": {"scale": 0.92, "hit": "mist", "tint": Color(0.72, 0.95, 1.0), "lunge": 22.0, "spirit": true},
	"coal_sprite": {"scale": 0.9, "hit": "claw", "shot": "ember", "tint": Color(1.0, 0.6, 0.25), "lunge": 16.0},
	"dusk_moth": {"scale": 0.98, "hit": "claw", "tint": Color(0.82, 0.5, 1.0), "lunge": 24.0, "spirit": true},
	"reed_drake": {"scale": 1.05, "hit": "claw", "tint": Color(0.62, 0.92, 0.4), "lunge": 22.0},
	"storm_spirit": {"scale": 1.1, "hit": "bolt", "tint": Color(0.62, 0.8, 1.0), "lunge": 18.0, "spirit": true},
}
## Obstacle art for each battlefield. A cell always gets the same picture.
const OBSTACLE_ART := {
	"glade": ["pines", "oak", "pines", "shrine"],
	"meadow": ["oak", "pines", "oak", "shrine"],
	"mill": ["pines", "oak", "well", "oak"],
	"market": ["scholar", "well", "waypoint", "well"],
	"shore": ["cliffs", "boat", "cliffs", "shrine"],
}
## Painted lamps on each backdrop, in backdrop pixels. The screen adds a glow.
const LIGHTS := {
	"market": [Vector2(158, 43), Vector2(1143, 68)],
	"shore": [Vector2(1170, 21)],
}
const SPELL_TINT := {
	"glimmer": Color(0.7, 0.88, 1.0), "ember": Color(1.0, 0.55, 0.2), "mend": Color(0.6, 1.0, 0.6),
	"ward": Color(0.55, 0.8, 1.0), "haste": Color(0.88, 0.96, 1.0), "starfall": Color(0.8, 0.85, 1.0),
}

var battle: Battle
var object_id := ""
var terrain := "glade"
var disp := {}
var field_origin := Vector2.ZERO
var fx := FX.new()
var _ev_i := 0
var _playing := false
var _skip_release := false
var _anim: Tween
var _floaters: Array = []
var _projectile := {}
var _stars: Array = []
var _star_t := 0.0
var _banner := ""
var _banner_t := 0.0
var _time := 0.0
var _acting_id := -1
var _pending_deaths := {}
var _hero_cast := 0.0
var _so := Vector2.ZERO
## The round, mana and number of log lines that the screen has shown. The rules
## run ahead of the animation, so the HUD reads these until playback ends.
var _shown_round := 0
var _shown_mana := 0
var _log_seen := 0
var _fast := false
## Stacks that still have a turn in the shown round, as far as the screen has shown.
var _waiting: Array = []
## The hint text and width that _fit_info() last measured.
var _info_fit := ""

var sel_cell := Vector2i(-1, -1)
var sel_target := -1
var sel_kind := ""
var spell_mode := ""
var _auto_armed := false
## Numbers shown on the field for the current preview. Empty when nothing is selected.
var _pv := {}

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
## The objective chip for a battle with a stack to protect: the count, the
## shield and the rounds of ward left. Null otherwise.
var _objective: Label
var _objective_shield: ShieldBadge
var _objective_ward: Label
## A one-time line that replaces the action in the turn prompt until the
## player gives an order. Empty when there is none.
var _hint_line := ""

func setup(b: Battle, obj_id: String) -> void:
	battle = b
	object_id = obj_id
	if obj_id in ["lantern_breakwater", "harbour_storm"]:
		terrain = "shore"
	elif obj_id in ["lantern_mill", "mill_drakes"]:
		terrain = "mill"
	elif obj_id in ["bridge_sentries", "moth_guard"]:
		terrain = "meadow"
	elif obj_id == "lantern_market":
		terrain = "market"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_fast = Sound.fast_battles
	_build_ui()
	# The mill road is grass like the meadow, so it has the meadow's drifting life.
	fx.setup_ambient("meadow" if terrain == "mill" else terrain)
	for s in battle.stacks:
		disp[s["id"]] = {"pos": _px(s["pos"]), "count": s["start_count"], "alpha": 1.0, "flash": 0.0, "white": 0.0,
			"off": Vector2.ZERO, "lift": 0.0, "face": _rest_face(s), "squash": 0.0, "rot": 0.0, "sink": 0.0, "bump": 0.0,
			"ward": s["ward"]}
	# Stacks that the replay already moved, killed or changed appear in their saved state.
	_sync_all()
	_ev_i = battle.events.size()
	_after_events()
	Sound.music_for("battle", Game.state, Sound.LANTERN_BATTLE_TRACKS.get(object_id, ""))

## Dark outline so a label stays readable over the painted field.
func _outline(l: Label, px: int = 6) -> void:
	l.add_theme_constant_override("outline_size", px)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))

func _build_ui() -> void:
	var top := UI.hbox(8)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 8
	top.offset_bottom = 64
	add_child(top)
	var ol := UI.label("Next:", 18, UI.INK)
	ol.autowrap_mode = TextServer.AUTOWRAP_OFF
	_outline(ol)
	top.add_child(ol)
	_order_row = UI.hbox(6)
	_order_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_order_row)
	if battle.protect_type != "":
		top.add_child(_build_objective())
	_round_label = UI.label("", 18, UI.INK)
	_round_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_outline(_round_label)
	top.add_child(_round_label)
	_mana_label = UI.label("", 18, UI.BLUE)
	_mana_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_outline(_mana_label)
	top.add_child(_mana_label)
	var log_btn := UI.button("Log", _toggle_log, 80)
	top.add_child(log_btn)

	var bottom := UI.hbox(8)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 16
	bottom.offset_right = -16
	bottom.offset_top = -72
	bottom.offset_bottom = -10
	# If the bar ever needs more height, it grows up into the field, never off the screen.
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bottom)
	_btn_wait = UI.button("Wait", func(): _command({"t": "wait"}), 100)
	_btn_defend = UI.button("Defend", func(): _command({"t": "defend"}), 110)
	_btn_spell = UI.button("Spells", _open_spells, 110)
	var new_mark := NewMark.new(24.0)
	new_mark.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	new_mark.offset_left = -27
	new_mark.offset_right = -3
	new_mark.offset_top = 3
	new_mark.offset_bottom = 27
	_btn_spell.add_child(new_mark)
	_show_new_spell_mark()
	_btn_auto = UI.button("Quick combat", _quick, 160)
	_btn_speed = UI.button("Speed ×1", _toggle_speed, 120)
	for b in [_btn_wait, _btn_defend, _btn_spell]:
		bottom.add_child(b)
	_info = UI.label("", 19, UI.INK, true)
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# A dark plate keeps the hint readable over bright grass and pale sand.
	var plate := UI.panel_box(Color(0.05, 0.06, 0.1, 0.78))
	plate.shadow_size = 0
	plate.set_border_width_all(0)
	plate.content_margin_top = 4
	plate.content_margin_bottom = 4
	plate.content_margin_left = 12
	plate.content_margin_right = 12
	_info.add_theme_stylebox_override("normal", plate)
	bottom.add_child(_info)
	bottom.add_child(_btn_auto)
	bottom.add_child(_btn_speed)
	_update_speed_label()

	_log_label = UI.label("", 16)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_log_label.clip_text = true
	_log_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_log_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_log_label.offset_left = 24
	_log_label.offset_right = -24
	_log_label.offset_top = -104
	_log_label.offset_bottom = -76
	_log_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outline(_log_label, 5)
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

## The stack the player must keep alive, in the top bar: its picture and
## count, as the Fight panel words it, and its gold shield with the rounds left.
func _build_objective() -> Control:
	var chip := PanelContainer.new()
	var st := UI.panel_box(Color(0.1, 0.16, 0.26, 0.92))
	st.shadow_size = 0
	st.border_color = UI.GOLD
	st.set_border_width_all(2)
	st.content_margin_left = 6
	st.content_margin_right = 10
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", st)
	var row := UI.hbox(6)
	row.add_child(UI.troop_icon(battle.protect_type, 34))
	_objective = UI.label("", 17, UI.GREEN)
	_objective.autowrap_mode = TextServer.AUTOWRAP_OFF
	_objective.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_objective)
	_objective_shield = ShieldBadge.new()
	row.add_child(_objective_shield)
	_objective_ward = UI.label("", 17, UI.INK)
	_objective_ward.autowrap_mode = TextServer.AUTOWRAP_OFF
	_objective_ward.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_objective_ward)
	chip.add_child(row)
	return chip

## Reads the shown counts and wards, not the rules' final state, so a loss
## appears when its blow lands and the ward fades with the shown round.
func _update_objective() -> void:
	if _objective == null or disp.is_empty():
		return
	var count := 0
	var start := 0
	var ward := 0
	for s in battle.stacks:
		if s["side"] == "player" and s["type"] == battle.protect_type:
			count += int(disp[s["id"]]["count"])
			start += int(s["start_count"])
			ward = maxi(ward, int(disp[s["id"]]["ward"]))
	var txt := "Keep alive: %d/%d" % [count, start]
	if _objective.text != txt:
		_objective.text = txt
	var left: String = "%d %s" % [ward, "round" if ward == 1 else "rounds"] if ward > 0 else "No shield"
	if _objective_ward.text != left:
		_objective_ward.text = left
		_objective_ward.add_theme_color_override("font_color", UI.INK if ward > 0 else Color(1.0, 0.7, 0.45))
		_objective_shield.full = ward > 0
		_objective_shield.queue_redraw()

## The gold shield of the stack to protect, as the field draws it: gold while
## its ward lasts, a dark plate with a gold rim once the ward is gone.
class ShieldBadge extends Control:
	var full := true

	func _init() -> void:
		custom_minimum_size = Vector2(24, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		preload("res://ui/battle_fx.gd").shield(self, size / 2.0, size.y - 4.0, full)

## Shrinks the hint's font until the text fits in two lines at the hint's width.
## The text is measured off the label: a trial size on the label itself would
## stretch the label to that size's height and leave it there.
func _fit_info() -> void:
	var key := "%s|%d" % [_info.text, int(_info.size.x)]
	if key == _info_fit or _info.size.x <= 0.0:
		return
	_info_fit = key
	var plate := _info.get_theme_stylebox("normal")
	var font := _info.get_theme_font("font")
	var fit: int = INFO_SIZES.back()
	for fs in INFO_SIZES:
		var para := TextParagraph.new()
		para.width = _info.size.x - plate.get_margin(SIDE_LEFT) - plate.get_margin(SIDE_RIGHT)
		para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		para.add_string(_info.text, font, fs)
		if para.get_line_count() <= 2:
			fit = fs
			break
	if _info.get_theme_font_size("font_size") != fit:
		_info.add_theme_font_size_override("font_size", fit)

## The battle resolves before its animations play. Reveal an event's lines
## together, so Starfall and its casualties appear at the same instant.
func _reveal_log(count: int) -> void:
	if count == _log_seen:
		return
	_log_seen = count
	_refresh_log()

func _refresh_log() -> void:
	var lines := battle.log_lines.slice(maxi(0, _log_seen - 2), _log_seen)
	var text := "  ·  ".join(lines)
	var font := _log_label.get_theme_font("font")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	if lines.size() > 1 and width > size.x - 48:
		text = lines.back()
	_log_label.text = text
	if _log_panel.visible:
		_log_text.text = "\n".join(battle.log_lines.slice(maxi(0, _log_seen - 60), _log_seen))

func _toggle_log() -> void:
	_log_panel.visible = not _log_panel.visible
	_refresh_log()
	_log_panel.reset_size()
	_log_panel.position = (size - _log_panel.size) / 2

func _speed() -> float:
	return 2.2 if _fast else 1.0

func _toggle_speed() -> void:
	_fast = not _fast
	Sound.fast_battles = _fast
	Sound.save_settings()
	_update_speed_label()

func _update_speed_label() -> void:
	_btn_speed.text = "Speed ×2" if _fast else "Speed ×1"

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

## The direction a stack faces at rest: towards the other army.
func _rest_face(s: Dictionary) -> float:
	return 1.0 if s["side"] == "player" else -1.0

func _look(type_key: String) -> Dictionary:
	return LOOK.get(type_key, {"scale": 1.0, "hit": "thrust", "tint": Color.WHITE, "lunge": 20.0})

func _hovers(type_key: String) -> bool:
	return Creatures.has_trait(type_key, "flyer") or _look(type_key).get("spirit", false)

## The painted creature's size on the field, before squash and stretch.
func _sprite_size(type_key: String) -> Vector2:
	var tex: Texture2D = UIArt.troop(type_key)
	if tex == null:
		return Vector2(R, R)
	var sz := tex.get_size()
	var k: float = _look(type_key)["scale"]
	var h := R * 1.62 * k
	var w := h * sz.x / sz.y
	if w > R * 1.85 * k:
		w = R * 1.85 * k
		h = w * sz.y / sz.x
	return Vector2(w, h)

## Where a stack's body is, for effects that hit it.
func _chest(id: int) -> Vector2:
	var d: Dictionary = disp[id]
	return d["pos"] + d["off"] + Vector2(0, -R * 0.45 - d["lift"])

func _feet(id: int) -> Vector2:
	var d: Dictionary = disp[id]
	return d["pos"] + d["off"] + Vector2(0, R * 0.42)

## The mounted hero beside the player's army. Returns an empty rect when the
## screen is too narrow to fit the hero next to the field.
func _hero_rect() -> Rect2:
	var cls := String(Game.state.get("hero", {}).get("class", ""))
	var tex: Texture2D = UIArt.scenery(cls) if cls in ["guardian", "spellcaster"] else null
	var field_left := field_origin.x - sqrt(3.0) * R / 2.0
	if tex == null or field_left < 110.0:
		return Rect2()
	var h := minf(R * 2.5, field_left * 0.95)
	var w := h * tex.get_size().x / tex.get_size().y
	var feet := Vector2(field_left - w * 0.55 - 8.0, field_origin.y + R * 1.3)
	return Rect2(feet - Vector2(w / 2.0, h), Vector2(w, h))

## Where the hero's spells start: the raised hand, or the top corner of the
## player's side when the hero is not drawn.
func _hero_hand() -> Vector2:
	var r := _hero_rect()
	if r.size == Vector2.ZERO:
		return Vector2(field_origin.x - R, field_origin.y - R * 1.5)
	return r.position + Vector2(r.size.x * 0.8, r.size.y * 0.08)

## The windmill in the mill painting, sails and garden wall included, in
## painting pixels.
const WINDMILL := Rect2(899, 2, 227, 220)
## Space between the field's right edge and the windmill's left sail.
const WINDMILL_GAP := 12.0

## Where the painted battlefield goes: scaled to cover the screen and centred.
## The windmill of the mill painting stands in the meadow, as tall as half the
## field. Centred, its sails would stand behind the hexes at the right, where
## enemy stacks stand. So the mill painting moves right until the windmill
## clears the field, as far as the painting still covers the screen. On a
## narrow screen part of the windmill is then past the right edge.
func _bg_rect() -> Rect2:
	var tex: Texture2D = UIArt.battlefield(terrain)
	var sz := tex.get_size()
	var k := maxf(size.x / sz.x, size.y / sz.y)
	var s := sz * k
	var r := Rect2((size - s) / 2.0, s)
	if terrain == "mill":
		var want := _field_right() + WINDMILL_GAP - WINDMILL.position.x * k
		r.position.x = clampf(want, size.x - s.x, 0.0)
	return r

## The right edge of the hex field: the far corner of the last hex in an odd row.
func _field_right() -> float:
	return field_origin.x - sqrt(3.0) * R / 2.0 + sqrt(3.0) * R * (Hex.COLS + 0.5)

## Where the windmill of the mill painting is on the screen.
func _windmill_rect() -> Rect2:
	var bg := _bg_rect()
	var k := bg.size.y / UIArt.battlefield(terrain).get_size().y
	return Rect2(bg.position + WINDMILL.position * k, WINDMILL.size * k)

# --- Event playback ------------------------------------------------------

func _process(delta: float) -> void:
	# Once ambient motion has settled, the troops hold still until the next
	# touch, so the field needs no redraw. See _schedule_redraw().
	if not Calm.settled() or _busy():
		_time += delta
	fx.update(delta * _speed())
	if _banner_t > 0:
		_banner_t -= delta
	for f in _floaters:
		f["t"] += delta
	_floaters = _floaters.filter(func(f): return f["t"] < FLOAT_TIME)
	for id in disp:
		var d: Dictionary = disp[id]
		d["flash"] = maxf(0.0, d["flash"] - delta * 3.0)
		d["white"] = maxf(0.0, d["white"] - delta * 7.0)
		d["bump"] = maxf(0.0, d["bump"] - delta * 4.0)
	_update_objective()
	_fit_info()
	_hero_cast = maxf(0.0, _hero_cast - delta * 1.6 * _speed())
	if fx.shake > 0.0 and not Sound.reduced_motion:
		_so = Vector2(sin(_time * 93.0), cos(_time * 71.0)) * fx.shake
	else:
		_so = Vector2.ZERO
	_schedule_redraw(delta)

const Calm := preload("res://ui/calm.gd")
## Seconds after a touch during which the field redraws on every frame, so a
## tap's highlight shows at once.
const TOUCH_FRESH := 1.5
var _redraw_t := 0.0
var _was_busy := true

## True while anything on the field moves for a reason other than ambient
## motion: an order plays, an effect runs, or a number or banner shows.
func _busy() -> bool:
	var busy := _playing or (_anim != null and _anim.is_running()) or fx.busy() or not _floaters.is_empty() \
		or _banner_t > 0.0 or _hero_cast > 0.0
	for id in disp:
		var d: Dictionary = disp[id]
		busy = busy or d["flash"] > 0.0 or d["white"] > 0.0 or d["bump"] > 0.0
	return busy

## Redraws on every frame while anything moves or just after a touch. At
## rest the troops breathe and the active ring pulses at 30 frames a second.
## Once ambient motion has settled, the field holds still and draws nothing
## until the next touch. Returns true if it asked for a redraw.
func _schedule_redraw(delta: float) -> bool:
	var busy := _busy()
	var idle := Calm.idle_ms()
	var fresh := idle < 0 or idle < TOUCH_FRESH * 1000.0
	_redraw_t += delta
	var due := busy or _was_busy or fresh or (_redraw_t >= Calm.AMBIENT_STEP and not Calm.settled())
	if due:
		_redraw_t = 0.0
		queue_redraw()
	_was_busy = busy
	return due

func _after_events() -> void:
	if _ev_i < battle.events.size():
		_playing = true
		_play_next()
		return
	_playing = false
	_acting_id = -1
	_shown_round = battle.round_no
	_shown_mana = int(battle.hero["mana"])
	_sync_all()
	_refresh_hud()
	_reveal_log(battle.log_lines.size())
	if battle.outcome != "":
		_info.text = "Victory!" if battle.outcome == "win" else "The army falls back."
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
	# Death can precede its spell in the record. Reveal the hit in the
	# animation callback and the outcome only after playback finishes.
	if not e["t"] in ["attack", "spell", "death", "end"]:
		_reveal_log(e["log_end"])
	match e["t"]:
		"round":
			# The same countdown as Battle._new_round(), for the shown ward.
			for id in disp:
				if e["n"] > 1 and disp[id]["ward"] > 0:
					disp[id]["ward"] -= 1
			_shown_round = e["n"]
			_acting_id = -1
			_waiting = []
			for s in battle.stacks:
				if disp[s["id"]]["count"] > 0:
					_waiting.append(s["id"])
			_refresh_hud()
			_banner = "Round %d" % e["n"]
			_banner_t = 0.7 / sp
			_anim.tween_interval(0.35 / sp)
		"turn":
			_acting_id = e["id"]
			_waiting.erase(e["id"])
			_refresh_hud()
			var who := battle.stack_by_id(e["id"])
			var shown := Creatures.group_text(who["type"], disp[e["id"]]["count"])
			if who["side"] == "enemy":
				_info.text = "Enemy turn: %s. Tap to skip to %s." % [shown, "the result" if battle.auto_player else "your turn"]
			elif battle.auto_player:
				_info.text = "Quick combat: %s. Tap to skip to the result." % shown
			if who["side"] == "enemy":
				Sound.sfx("turn")
				_anim.tween_interval(0.12 / sp)
			else:
				_anim.tween_interval(0.01)
		"move":
			_animate_move(e, sp, reduced)
		"attack":
			_animate_attack(e, sp, reduced)
		"spell":
			_shown_mana -= int(Creatures.SPELLS[e["spell"]]["cost"])
			_refresh_counters()
			_animate_spell(e, sp, reduced)
		"death":
			if _killed_by_next_spell(e["id"]):
				# The rules log a spell's deaths before the spell itself. The
				# stack stays visible until the spell lands, then falls.
				_pending_deaths[e["id"]] = true
				_anim.tween_interval(0.01)
			else:
				_animate_death(e["id"], sp, reduced)
		"defend":
			_float(disp[e["id"]]["pos"], "Defend", UI.BLUE)
			Sound.sfx("defend")
			if not reduced:
				fx.add("dome", _feet(e["id"]), 0.5, Color(0.55, 0.8, 1.0, 0.9), R * 0.75)
			_anim.tween_interval(0.25 / sp)
		"wait":
			# A stack that waits acts again later in the round.
			_waiting.append(e["id"])
			_float(disp[e["id"]]["pos"], "Wait", UI.DIM)
			_anim.tween_interval(0.2 / sp)
		"morale":
			_float(disp[e["id"]]["pos"], "Morale! Acts again", UI.GOLD)
			if not reduced:
				fx.burst(_feet(e["id"]), Color(1.0, 0.85, 0.4), 16, 90.0, 0.8, 4.0, {"dir": Vector2.UP, "spread": 1.4, "shape": "star", "jitter": 20.0})
				fx.add("column", _feet(e["id"]), 0.6, Color(1.0, 0.85, 0.45, 0.8), R * 0.6, {"layer": FX.GROUND})
			_anim.tween_interval(0.45 / sp)
		_:
			_anim.tween_interval(0.01)
	_anim.tween_callback(_play_next)

## True if this death belongs to a spell event that has not played yet.
func _killed_by_next_spell(id: int) -> bool:
	var j := _ev_i
	while j < battle.events.size() and battle.events[j]["t"] == "death":
		j += 1
	if j >= battle.events.size() or battle.events[j]["t"] != "spell":
		return false
	for h in battle.events[j]["hits"]:
		if h["id"] == id:
			return true
	return false

func _animate_move(e: Dictionary, sp: float, reduced: bool) -> void:
	var s := battle.stack_by_id(e["id"])
	var d: Dictionary = disp[e["id"]]
	var path: Array = e["path"]
	var first := _px(battle._cell(path[0]))
	var last := _px(battle._cell(path.back()))
	Sound.sfx("step", 0.1)
	if absf(last.x - first.x) > 1.0:
		d["face"] = signf(last.x - first.x)
	if reduced:
		_anim.tween_method(func(v): d["pos"] = v, d["pos"], last, 0.12 / sp)
	elif Creatures.has_trait(s["type"], "flyer"):
		# A flyer takes off, arcs over everything in the way and lands.
		var hexes := maxi(2, Hex.distance(battle._cell(path[0]), battle._cell(path.back())))
		var dur := STEP_TIME * hexes * 0.8 / sp
		_anim.tween_callback(func(): _dust(e["id"], 5))
		_anim.tween_method(func(v):
			var k: float = ease(v, -1.8)
			d["pos"] = first.lerp(last, k)
			d["lift"] = sin(PI * v) * R * 0.7, 0.0, 1.0, dur)
		_anim.tween_callback(func(): _dust(e["id"], 5))
	else:
		for i in range(1, path.size()):
			var a := _px(battle._cell(path[i - 1]))
			var b := _px(battle._cell(path[i]))
			if absf(b.x - a.x) > 1.0:
				_anim.tween_callback(func(): d["face"] = signf(b.x - a.x))
			# Each step is a small hop that lands with a puff of dust.
			_anim.tween_method(func(v):
				d["pos"] = a.lerp(b, v)
				d["lift"] = sin(PI * v) * 5.0, 0.0, 1.0, STEP_TIME / sp)
			_anim.tween_callback(func(): _dust(e["id"], 3))
	_anim.tween_callback(func():
		d["lift"] = 0.0
		d["face"] = _rest_face(s))

## A puff of ground dust or spray at a stack's feet.
func _dust(id: int, n: int) -> void:
	if Sound.reduced_motion:
		return
	var col := Color(0.62, 0.52, 0.36, 0.55)
	if terrain == "shore":
		col = Color(0.75, 0.82, 0.88, 0.5)
	elif terrain == "market":
		col = Color(0.55, 0.45, 0.42, 0.5)
	fx.burst(_feet(id), col, n, 40.0, 0.45, 5.0, {"dir": Vector2.UP, "spread": 2.6, "shape": "soft", "jitter": 12.0, "layer": FX.GROUND})

func _animate_attack(e: Dictionary, sp: float, reduced: bool) -> void:
	var a: Dictionary = disp[e["id"]]
	var t: Dictionary = disp[e["target"]]
	var att := battle.stack_by_id(e["id"])
	var look := _look(att["type"])
	var dir: Vector2 = (t["pos"] - a["pos"]).normalized()
	if absf(dir.x) > 0.05:
		a["face"] = signf(dir.x)
	var impact := func():
		Sound.sfx("melee" if e["kind"] != "ranged" else "arrow", 0.08)
		var drained: int = e["self_count"] - a["count"]
		t["count"] = e["count"]
		t["flash"] = 1.0
		t["white"] = 1.0
		t["bump"] = 1.0
		var txt := "-%d" % e["kills"] if e["kills"] > 0 else "%d dmg" % e["dmg"]
		if e["lucky"]:
			txt = "Lucky! " + txt
		_float(t["pos"], txt, UI.GOLD if e["lucky"] else UI.RED)
		a["count"] = e["self_count"]
		if drained > 0:
			a["bump"] = 1.0
			_float(a["pos"] + Vector2(0, -R * 0.5), "+%d" % drained, UI.GREEN)
		if Creatures.has_trait(att["type"], "slow") and e["count"] > 0:
			_float(t["pos"] + Vector2(0, R * 0.5), "Slowed", UI.BLUE)
		_reveal_log(e["log_end"])
		_refresh_hud()
		_impact_fx(e, look, dir, drained, reduced)
	if e["kind"] == "ranged":
		var from: Vector2 = a["pos"] + Vector2(a["face"] * R * 0.3, -R * 0.85)
		var to: Vector2 = _chest(e["target"])
		var dist := from.distance_to(to)
		var kind: String = look.get("shot", "arrow")
		var arc := minf(90.0, dist * 0.16) if kind == "arrow" else minf(60.0, dist * 0.1)
		# Draw back, loose, and a visible arc to the target.
		_anim.tween_method(func(v):
			a["off"] = -dir * 6.0 * v
			a["squash"] = 0.6 * v, 0.0, 1.0, (0.06 if reduced else 0.12) / sp)
		_anim.tween_method(func(v):
			a["off"] = -dir * 6.0 * (1.0 - v)
			a["squash"] = 0.6 * (1.0 - v)
			_projectile = {"from": from, "to": to, "t": v, "kind": kind, "arc": arc}
			if kind == "ember" and not reduced:
				fx.burst(_projectile_pos(), Color(1.0, 0.55, 0.15), 1, 30.0, 0.35, 3.5, {"grav": -40.0}), 0.0, 1.0, clampf(dist / 1300.0, 0.2, 0.36) / sp)
		_anim.tween_callback(func():
			_projectile = {}
			a["off"] = Vector2.ZERO
			a["squash"] = 0.0
			impact.call())
		_recoil(t, dir, sp, reduced)
		_anim.tween_interval(0.2 / sp)
		_anim.tween_callback(func(): a["face"] = _rest_face(att))
		return
	if e["kind"] == "retaliate":
		_float(a["pos"], "Strikes back", UI.DIM)
	if reduced:
		_anim.tween_interval(0.1 / sp)
		_anim.tween_callback(impact)
		_anim.tween_interval(0.2 / sp)
		_anim.tween_callback(func(): a["face"] = _rest_face(att))
		return
	# Wind-up, contact, recovery: the readable rhythm of every melee blow.
	# A retaliation is a little quicker than the blow that provoked it.
	var quick := 0.8 if e["kind"] == "retaliate" else 1.0
	var heavy: bool = look.get("heavy", false)
	var lunge: float = look["lunge"]
	var wind := (0.2 if heavy else 0.13) * quick / sp
	_anim.tween_method(func(v):
		a["off"] = -dir * 10.0 * v
		a["squash"] = 0.9 * v
		a["lift"] = (16.0 * v) if heavy else 0.0, 0.0, 1.0, wind)
	_anim.tween_method(func(v):
		a["off"] = dir * lunge * v - dir * 10.0 * (1.0 - v)
		a["squash"] = 0.9 - 1.6 * v
		a["lift"] = (16.0 * (1.0 - v)) if heavy else 0.0, 0.0, 1.0, 0.07 * quick / sp)
	_anim.tween_callback(impact)
	# A short hit-stop lets the eye register the contact.
	_anim.tween_interval(0.05 / sp)
	_anim.tween_method(func(v):
		a["off"] = dir * lunge * (1.0 - v)
		a["squash"] = -0.7 * (1.0 - v), 0.0, 1.0, 0.16 * quick / sp)
	_recoil(t, dir, sp, reduced)
	_anim.tween_interval(0.08 / sp)
	_anim.tween_callback(func(): a["face"] = _rest_face(att))

## The target rocks back from a blow, alongside the attacker's recovery.
func _recoil(t: Dictionary, dir: Vector2, sp: float, reduced: bool) -> void:
	if reduced:
		return
	_anim.parallel().tween_method(func(v):
		t["off"] = dir * 9.0 * sin(PI * v)
		t["squash"] = 0.5 * sin(PI * v), 0.0, 1.0, 0.22 / sp)

## The flash, sparks and shapes at the moment a blow or a shot lands.
func _impact_fx(e: Dictionary, look: Dictionary, dir: Vector2, drained: int, reduced: bool) -> void:
	var p := _chest(e["target"])
	var tint: Color = look["tint"]
	fx.add("glow", p, 0.25, Color(1, 0.95, 0.8, 0.9), R * 0.7)
	if reduced:
		return
	var big: bool = e["kills"] >= 3 or e["lucky"]
	if e["kind"] == "ranged":
		if look.get("shot", "arrow") == "ember":
			fx.burst(p, Color(1.0, 0.6, 0.2), 16, 160.0, 0.5, 4.0, {"grav": 120.0, "shape": "spark"})
			fx.add("glow", p, 0.4, Color(1.0, 0.5, 0.15, 1.0), R * 1.1)
			fx.add("scorch", _feet(e["target"]), 2.6, Color.BLACK, R * 0.45, {"layer": FX.GROUND})
		else:
			fx.burst(p, Color(0.95, 0.88, 0.7), 8, 140.0, 0.3, 3.0, {"dir": dir, "spread": 1.6, "shape": "spark"})
	else:
		match look["hit"]:
			"thrust":
				fx.add("thrust", p, 0.22, tint, 34.0, {"dir": dir})
				fx.burst(p, Color(1.0, 0.95, 0.75), 8, 170.0, 0.3, 3.0, {"dir": dir, "spread": 1.2, "shape": "spark"})
			"slash":
				fx.add("slash", p, 0.26, tint, 38.0, {"dir": dir})
				fx.burst(p, Color(1.0, 0.95, 0.8), 10, 180.0, 0.3, 3.0, {"dir": dir, "spread": 2.0, "shape": "spark"})
			"slam":
				fx.add("ring", _feet(e["target"]), 0.45, tint, R * 1.6, {"layer": FX.GROUND})
				fx.burst(_feet(e["target"]), Color(0.6, 0.5, 0.35, 0.7), 12, 90.0, 0.6, 6.0, {"dir": Vector2.UP, "spread": 2.8, "shape": "soft", "layer": FX.GROUND})
				fx.shake = maxf(fx.shake, 7.0)
			"bolt":
				fx.add("bolt", p, 0.3, tint, 1.0, {"from": _chest(e["id"]) + Vector2(0, -10)})
				fx.flash(Color(0.6, 0.75, 1.0, 0.22), 0.18)
				fx.burst(p, Color(0.8, 0.9, 1.0), 10, 160.0, 0.35, 3.0, {"shape": "spark"})
			"mist":
				fx.burst(p, Color(tint, 0.5), 12, 60.0, 0.7, 10.0, {"shape": "soft", "jitter": 10.0})
			"dust":
				fx.burst(p, Color(tint, 0.9), 14, 90.0, 0.6, 3.0, {"shape": "star", "jitter": 8.0})
			_:
				fx.add("claw", p, 0.24, tint, 30.0, {"dir": dir})
				fx.burst(p, Color(tint, 0.9), 8, 120.0, 0.35, 3.0, {"dir": dir, "spread": 1.8})
	if drained > 0:
		# Stolen strength streams back to the attacker.
		var back := _chest(e["id"]) - p
		fx.burst(p, Color(0.85, 0.55, 1.0), 12, back.length() * 2.4, 0.45, 3.5, {"dir": back, "spread": 0.35, "drag": 2.0, "shape": "soft"})
	if e["lucky"]:
		fx.burst(p, UI.GOLD, 14, 150.0, 0.7, 6.0, {"shape": "star"})
		fx.flash(Color(1.0, 0.85, 0.4, 0.18), 0.2)
	if big:
		fx.shake = maxf(fx.shake, 4.0)

func _animate_death(id: int, sp: float, reduced: bool) -> void:
	var d: Dictionary = disp[id]
	var s := battle.stack_by_id(id)
	if reduced:
		_anim.tween_method(func(v): d["alpha"] = v, 1.0, 0.0, 0.3 / sp)
		return
	var look := _look(s["type"])
	if look.get("spirit", false):
		# A spirit unravels upwards into motes of its own colour.
		_anim.tween_callback(func(): fx.burst(_chest(id), Color(look["tint"], 0.8), 18, 70.0, 0.8, 4.0, {"dir": Vector2.UP, "spread": 2.0, "shape": "soft", "jitter": 18.0}))
		_anim.tween_method(func(v):
			d["alpha"] = 1.0 - v
			d["lift"] = 22.0 * v
			d["squash"] = -0.8 * v, 0.0, 1.0, 0.36 / sp)
	else:
		# A body topples away from the enemy and sinks into a puff of dust.
		_anim.tween_callback(func(): _dust(id, 8))
		_anim.tween_method(func(v):
			d["alpha"] = 1.0 - v * v
			d["rot"] = -d["face"] * 0.55 * v
			d["sink"] = 8.0 * v, 0.0, 1.0, 0.36 / sp)

func _animate_spell(e: Dictionary, sp: float, reduced: bool) -> void:
	Sound.sfx("spell")
	var spell: String = e["spell"]
	var tint: Color = SPELL_TINT.get(spell, UI.BLUE)
	var ids := []
	if e["hits"].is_empty() and e["target"] >= 0:
		ids.append(e["target"])
	for h in e["hits"]:
		ids.append(h["id"])
	var apply := func():
		for h in e["hits"]:
			disp[h["id"]]["count"] = h["count"]
			disp[h["id"]]["flash"] = 1.0
			disp[h["id"]]["white"] = 1.0
			disp[h["id"]]["bump"] = 1.0
			_float(disp[h["id"]]["pos"], "-%d" % h["kills"] if h["kills"] > 0 else "%d dmg" % h["dmg"], UI.RED)
		if spell == "mend":
			disp[e["target"]]["count"] = e["count"]
			disp[e["target"]]["alpha"] = 1.0
			disp[e["target"]]["bump"] = 1.0
			_float(disp[e["target"]]["pos"], "Mended", UI.GREEN)
		elif spell in ["ward", "haste", "glimmer"]:
			_float(disp[e["target"]]["pos"], Creatures.SPELLS[spell]["name"], UI.BLUE)
			if spell == "ward":
				disp[e["target"]]["ward"] = 2
		_reveal_log(e["log_end"])
		_refresh_hud()
	if reduced:
		for id in ids:
			fx.add("glow", _chest(id), 0.45, Color(tint, 0.9), R * 0.9)
		_anim.tween_interval(0.35 / sp)
		_anim.tween_callback(apply)
		_queue_spell_deaths(sp, true)
		_anim.tween_interval(0.25 / sp)
		return
	# The hero raises a hand and the light gathers before it flies.
	var hand := _hero_hand()
	_anim.tween_callback(func():
		_hero_cast = 1.0
		fx.add("glow", hand, 0.4, Color(tint, 1.0), R * 0.9)
		fx.burst(hand, tint, 10, 60.0, 0.4, 3.0, {"shape": "star"}))
	_anim.tween_interval(0.12 / sp)
	match spell:
		"starfall":
			_stars = []
			for i in ids.size():
				var to := _chest(ids[i])
				_stars.append({"from": Vector2(to.x - 120.0, maxf(-20.0, to.y - 340.0)), "to": to, "delay": 0.12 * i, "landed": false})
			_anim.tween_method(func(v): fx.dim = v, 0.0, 1.0, 0.15 / sp)
			_anim.tween_method(func(v):
				_star_t = v
				for st in _stars:
					if not st["landed"] and v >= st["delay"] + 0.6:
						st["landed"] = true
						fx.burst(st["to"], Color(0.85, 0.9, 1.0), 14, 180.0, 0.5, 4.5, {"shape": "star"})
						fx.add("glow", st["to"], 0.4, Color(0.75, 0.85, 1.0, 1.0), R)
						fx.add("ring", st["to"] + Vector2(0, R * 0.85), 0.4, Color(0.8, 0.9, 1.0, 0.8), R * 1.2, {"layer": FX.GROUND}),
				0.0, 0.6 + 0.12 * maxf(0, ids.size() - 1), (0.36 + 0.07 * ids.size()) / sp)
			_anim.tween_callback(func():
				_stars = []
				fx.shake = maxf(fx.shake, 5.0))
			_anim.tween_callback(apply)
			_anim.tween_method(func(v): fx.dim = 1.0 - v, 0.0, 1.0, 0.2 / sp)
		"ember", "glimmer":
			var to := _chest(e["target"])
			var kind := "fireball" if spell == "ember" else "mote"
			_anim.tween_method(func(v):
				_projectile = {"from": hand, "to": to, "t": v, "kind": kind, "arc": 70.0}
				if spell == "ember":
					fx.burst(_projectile_pos(), Color(1.0, 0.5, 0.15), 2, 40.0, 0.4, 5.0, {"grav": -50.0, "shape": "soft"})
				else:
					fx.burst(_projectile_pos(), Color(0.75, 0.9, 1.0), 1, 20.0, 0.4, 2.5, {"shape": "star"}), 0.0, 1.0, 0.3 / sp)
			_anim.tween_callback(func():
				_projectile = {}
				if spell == "ember":
					fx.burst(to, Color(1.0, 0.6, 0.2), 22, 220.0, 0.55, 4.0, {"grav": 140.0, "shape": "spark"})
					fx.burst(to, Color(1.0, 0.45, 0.1, 0.6), 10, 60.0, 0.6, 12.0, {"shape": "soft"})
					fx.add("glow", to, 0.5, Color(1.0, 0.55, 0.2, 1.0), R * 1.4)
					fx.add("scorch", _feet(e["target"]), 2.6, Color.BLACK, R * 0.55, {"layer": FX.GROUND})
					fx.flash(Color(1.0, 0.6, 0.3, 0.16), 0.2)
					fx.shake = maxf(fx.shake, 5.0)
				else:
					fx.add("rune", to, 0.7, Color(0.7, 0.9, 1.0, 0.95), R * 0.55)
					fx.burst(to, Color(0.8, 0.92, 1.0), 10, 110.0, 0.5, 4.0, {"shape": "star"})
				apply.call())
		"mend":
			var feet := _feet(e["target"])
			_anim.tween_callback(func():
				fx.add("column", feet, 0.75, Color(0.6, 1.0, 0.65, 0.9), R * 0.8, {"layer": FX.GROUND})
				fx.burst(feet, Color(0.7, 1.0, 0.6), 18, 80.0, 0.9, 3.5, {"dir": Vector2.UP, "spread": 0.9, "shape": "star", "jitter": 26.0}))
			_anim.tween_interval(0.3 / sp)
			_anim.tween_callback(apply)
		"ward":
			var feet := _feet(e["target"])
			_anim.tween_callback(func():
				fx.add("dome", feet, 0.8, Color(0.55, 0.8, 1.0, 0.95), R * 1.0)
				fx.burst(_chest(e["target"]), Color(0.7, 0.88, 1.0), 10, 90.0, 0.5, 3.0, {"shape": "star"}))
			_anim.tween_interval(0.3 / sp)
			_anim.tween_callback(apply)
		"haste":
			var feet := _feet(e["target"])
			_anim.tween_callback(func():
				fx.add("swirl", feet + Vector2(0, -R * 0.2), 0.7, Color(0.9, 0.97, 1.0, 0.9), R * 0.8)
				fx.burst(feet, Color(0.9, 0.97, 1.0, 0.8), 10, 140.0, 0.4, 3.0, {"dir": Vector2.RIGHT * _rest_face(battle.stack_by_id(e["target"])), "spread": 0.6, "shape": "spark"}))
			_anim.tween_interval(0.3 / sp)
			_anim.tween_callback(apply)
		_:
			for id in ids:
				fx.add("glow", _chest(id), 0.45, Color(tint, 0.9), R * 0.9)
			_anim.tween_interval(0.3 / sp)
			_anim.tween_callback(apply)
	_queue_spell_deaths(sp, false)
	_anim.tween_interval(0.25 / sp)

## Fades the stacks that the spell just killed. See _killed_by_next_spell().
func _queue_spell_deaths(sp: float, reduced: bool) -> void:
	if _pending_deaths.is_empty():
		return
	var ids := _pending_deaths.keys()
	_pending_deaths.clear()
	for id in ids:
		_anim.tween_callback(func():
			if not reduced:
				fx.burst(_chest(id), Color(_look(battle.stack_by_id(id)["type"])["tint"], 0.8), 14, 70.0, 0.7, 4.0, {"dir": Vector2.UP, "spread": 2.0, "shape": "soft", "jitter": 16.0}))
	_anim.tween_method(func(v):
		for id in ids:
			disp[id]["alpha"] = 1.0 - v
			disp[id]["lift"] = 0.0 if reduced else 16.0 * v, 0.0, 1.0, 0.32 / sp)

func _projectile_pos() -> Vector2:
	if _projectile.is_empty():
		return Vector2.ZERO
	var v: float = _projectile["t"]
	return (_projectile["from"] as Vector2).lerp(_projectile["to"], v) + Vector2(0, -sin(v * PI) * _projectile["arc"])

## Positions are baselines in field pixels. Leave room for the entire rise
## and the largest type, even on the top row directly under the turn order.
func _float(pos: Vector2, text: String, color: Color) -> void:
	var font := get_theme_default_font()
	var margin := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x / 2.0 + 8.0
	var top := 72.0 + font.get_ascent(32) + FLOAT_RISE
	var bottom := size.y - 112.0 - font.get_descent(32)
	var y := pos.y - R * 1.2
	if y < top:
		y = pos.y + R * 2.1
	var start := Vector2(clampf(pos.x, margin, size.x - margin), clampf(y, top, bottom))
	# A counterattack often lands while the damage number is still rising.
	# Reserve separate lines for messages above adjacent hexes.
	for i in range(6):
		var clear := true
		for f in _floaters:
			var other: Vector2 = _floating_position(f)
			if absf(other.x - start.x) < margin + f["margin"] and absf(other.y - start.y) < 37.0:
				clear = false
				break
		if clear:
			break
		start.y = clampf(start.y + (39.0 if y < size.y * 0.5 else -39.0), top, bottom)
	_floaters.append({"pos": start, "margin": margin, "text": text, "color": color, "t": 0.0})

func _floating_position(f: Dictionary) -> Vector2:
	var rise := 0.0 if Sound.reduced_motion else FLOAT_RISE * float(f["t"]) / FLOAT_TIME
	return f["pos"] - Vector2(0, rise)

## Finishes every pending animation at once and shows the true state.
func _skip() -> void:
	if _anim:
		_anim.kill()
	_projectile = {}
	_stars = []
	_pending_deaths.clear()
	_floaters.clear()
	_banner_t = 0.0
	_so = Vector2.ZERO
	fx.clear()
	_ev_i = battle.events.size()
	_after_events()

func _sync_all() -> void:
	for s in battle.stacks:
		var d: Dictionary = disp[s["id"]]
		d["pos"] = _px(s["pos"])
		d["count"] = s["count"]
		d["alpha"] = 1.0 if battle.alive(s) else 0.0
		d["off"] = Vector2.ZERO
		d["lift"] = 0.0
		d["squash"] = 0.0
		d["rot"] = 0.0
		d["sink"] = 0.0
		d["face"] = _rest_face(s)
		d["ward"] = s["ward"]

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
	_hint_line = ""
	# A cast leaves the same stack active. Wait adds it back to the queue
	# when the wait animation starts.
	_acting_id = battle.active_id
	_waiting = battle.upcoming(battle.stacks.size() * 2)
	_waiting.erase(battle.active_id)
	if battle.apply(cmd):
		Game.record_command(cmd)
		_info.text = "Tap anywhere to skip to your next decision."
		_after_events()
	else:
		_info.text = "That is not possible right now."

func _quick() -> void:
	if not _can_act():
		return
	if not _auto_armed:
		_auto_armed = true
		var spends := "Your hero may spend mana. " if _quick_spends_mana() else ""
		_info.text = "Fight automatically? %sLosses stay after a win. Tap again." % spends
		return
	_auto_armed = false
	# Quick combat speeds up this fight. Only the speed button changes
	# the player's preference for the next battle.
	_fast = true
	_update_speed_label()
	_command({"t": "auto"})

## True if Quick combat would cast a spell. A copy of the battle plays the
## rest on its own from the same seed and orders, so the answer is exact and
## the battle on screen does not change.
func _quick_spends_mana() -> bool:
	var trial := Battle.replay(battle.setup_data, battle.commands + [{"t": "auto"}])
	return int(trial.hero["mana"]) < int(battle.hero["mana"])

func _clear_selection() -> void:
	sel_cell = Vector2i(-1, -1)
	sel_target = -1
	sel_kind = ""
	spell_mode = ""
	_auto_armed = false
	_pv = {}

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if _log_panel.visible:
		# The open log takes the field's taps. A tap outside it closes it.
		if not event.pressed and not _log_panel.get_rect().has_point(event.position):
			_toggle_log()
		return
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
		_clear_selection()
		_info.text = _describe(st)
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
		_info.text = "Shoot %s: %s.%s No counter-strike. Tap again to shoot." % [_name(enemy), _effect(p, enemy), _luck_note()]
		_pv = {"target": enemy["id"], "text": _kill_label(p, enemy), "color": UI.RED}
		return
	var from := _attack_cell(enemy, pos, act)
	if from.x < 0:
		# The reason comes before the stack's numbers, where a quick read finds it.
		_info.text = "Out of reach this turn. " + _describe(enemy)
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
	var txt := "Attack %s: %s.%s" % [_name(enemy), _effect(p, enemy), _luck_note()]
	var react := ""
	# The rules let a target strike back only if it survives the blow and still
	# has its reaction, or is steadfast. kmin is the fewest it can lose.
	var can_react: bool = enemy["reaction"] or Creatures.has_trait(enemy["type"], "steadfast")
	if not can_react:
		txt += " It already struck back this round."
	elif p["kmin"] >= enemy["count"]:
		txt += " It falls and cannot strike back."
	elif p["kmax"] >= enemy["count"] and p["rmax"] > 0:
		txt += " If it survives, it strikes back: you lose up to %d." % p["rmax"]
		react = "Counter: lose up to %d" % p["rmax"]
	elif p["kmax"] >= enemy["count"]:
		txt += " If it survives, it strikes back, but none of yours fall."
		react = "Counter: no losses"
	elif p["rmax"] > 0:
		txt += " It strikes back: you lose %s." % _range(p["rmin"], p["rmax"])
		react = "Counter: lose %s" % _range(p["rmin"], p["rmax"])
	else:
		txt += " It strikes back, but none of yours fall."
		react = "Counter: no losses"
	_info.text = txt + " Tap again to attack."
	_pv = {"target": enemy["id"], "text": _kill_label(p, enemy), "color": UI.RED, "react": react}

## The chance that the hero's luck doubles the player's blow, which the kill
## range leaves out. Empty without luck.
func _luck_note() -> String:
	var luck := int(battle.hero.get("luck", 0))
	if luck <= 0:
		return ""
	return " Luck may double it (%d%%)." % mini(100, roundi(Battle.LUCK_CHANCE_PER_POINT * luck * 100))

## What a previewed blow does in the hint: the kill range, or the damage range
## when no creature can fall.
func _effect(p: Dictionary, target: Dictionary) -> String:
	if p["kmax"] == 0:
		return "%s damage, %s" % [_range(p["dmin"], p["dmax"]), "it survives" if target["count"] == 1 else "none fall"]
	return "kills %s" % _range(p["kmin"], p["kmax"])

## The short label over a previewed target: the kill range, or that it falls.
func _kill_label(p: Dictionary, target: Dictionary) -> String:
	if p["kmin"] >= target["count"]:
		return "Defeated"
	if p["kmax"] == 0:
		return "%s dmg" % _range(p["dmin"], p["dmax"])
	return "Kills %s" % _range(p["kmin"], p["kmax"])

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

## True if the enemy can be shot or reached for a melee attack this turn.
func _attackable(enemy: Dictionary, act: Dictionary, reach: Dictionary) -> bool:
	if battle.can_shoot(act):
		return true
	for n in Hex.neighbors(enemy["pos"]):
		if n == act["pos"] or reach.has(n):
			return true
	return false

func _open_spells() -> void:
	if not _can_act():
		return
	if _spell_popup:
		_close_spells()
		return
	# The book covers the whole field. A chosen spell closes it, and the
	# field shows the targets.
	var book := Spellbook.new()
	book.setup(battle, _pick_spell, _close_spells)
	_spell_popup = book.cover()
	add_child(_spell_popup)
	_show_new_spell_mark()

func _close_spells() -> void:
	if _spell_popup:
		_spell_popup.queue_free()
		_spell_popup = null

## The gold mark on Spells while the hero knows a spell whose card the
## player has not yet seen in the spellbook.
func _show_new_spell_mark() -> void:
	var mark := _btn_spell.get_node_or_null("NewMark")
	if mark == null:
		return
	var known: Array = battle.hero.get("spells", [])
	mark.visible = Progression.unseen_spells(Game.state).any(func(sp): return sp in known)

func _pick_spell(sp: String) -> void:
	_close_spells()
	_clear_selection()
	var info: Dictionary = Creatures.SPELLS[sp]
	spell_mode = sp
	if info["target"] == "all_enemies":
		_forecast_all_enemies(sp)
		return
	_info.text = "%s: tap %s." % [info["name"], "an enemy stack" if info["target"] == "enemy" else "one of your stacks"]

## Shows what a spell on every enemy stack would do, before the player commits.
## A tap on any enemy casts it. Back cancels.
func _forecast_all_enemies(sp: String) -> void:
	var info: Dictionary = Creatures.SPELLS[sp]
	var hits := battle.spell_forecast(sp, -1)
	var multi := []
	var fall := 0
	var wiped := 0
	var dmg_lo := 999999
	var dmg_hi := 0
	for h in hits:
		multi.append({"target": h["id"], "text": _spell_hit_label(h), "color": UI.RED})
		fall += int(h["kills"])
		wiped += 1 if h["count"] == 0 else 0
		dmg_lo = mini(dmg_lo, h["dmg"])
		dmg_hi = maxi(dmg_hi, h["dmg"])
	_pv = {"multi": multi}
	var who: String = "all %d enemy stacks" % hits.size() if hits.size() > 1 else "the last enemy stack"
	var dmg: String = ("%d damage each" % dmg_hi) if dmg_lo == dmg_hi else ("%s damage" % _range(dmg_lo, dmg_hi))
	var result := "None fall."
	if wiped == hits.size():
		result = "Every enemy falls."
	elif fall > 0:
		result = "%d %s." % [fall, "creature falls" if fall == 1 else "creatures fall"]
	_info.text = "%s costs %d of %d mana and hits %s for %s. %s Tap any enemy to cast." % [
		info["name"], info["cost"], int(battle.hero["mana"]), who, dmg, result]

## The short label over one stack that a damage spell would hit.
func _spell_hit_label(h: Dictionary) -> String:
	if h["count"] == 0:
		return "Defeated"
	if h["kills"] > 0:
		return "Kills %d" % h["kills"]
	return "%d dmg" % h["dmg"]

## True if a spell aims at the enemy side.
func _spell_hits_enemies(sp: String) -> bool:
	return Creatures.SPELLS[sp]["target"] in ["enemy", "all_enemies"]

## The rules' own target test, for highlighting. A spell on every enemy stack
## takes a tap on any living enemy as its confirmation.
func _spell_target_ok(sp: String, st: Dictionary) -> bool:
	if st.is_empty() or not battle.alive(st):
		return false
	if Creatures.SPELLS[sp]["target"] == "all_enemies":
		return st["side"] == "enemy"
	return battle.spell_would_help(sp, st["id"])

func _tap_spell(st: Dictionary) -> void:
	var info: Dictionary = Creatures.SPELLS[spell_mode]
	if not _spell_target_ok(spell_mode, st):
		if spell_mode == "glimmer" and st.get("marked", false):
			_info.text = "Already marked. Attack this stack to ignore its defence."
		elif spell_mode == "ward" and st.get("ward", 0) >= 2:
			_info.text = "Already protected through the next round. Choose another stack."
		elif spell_mode == "mend" and not st.is_empty() and st["side"] == "player":
			_info.text = "%s %s unhurt. Mend needs a wounded stack." % [_name(st), "is" if st["count"] == 1 else "are"]
		else:
			_info.text = "%s needs %s." % [info["name"], "an enemy stack" if _spell_hits_enemies(spell_mode) else "one of your stacks"]
		return
	if info["target"] == "all_enemies" or sel_target == st["id"]:
		var sp := spell_mode
		_command({"t": "spell", "spell": sp, "target": st["id"]})
		return
	sel_target = st["id"]
	var txt := "Cast %s on %s" % [info["name"], _name(st)]
	var label: String = info["name"]
	var color := UI.BLUE
	if spell_mode == "ember":
		var h: Dictionary = battle.spell_forecast("ember", st["id"])[0]
		var fall := "all fall" if h["count"] == 0 else "kills %d" % h["kills"]
		if h["kills"] == 0:
			fall = "it survives" if st["count"] == 1 else "none fall"
		txt += ": %d damage, %s" % [h["dmg"], fall]
		label = _spell_hit_label(h)
		color = UI.RED
	elif spell_mode == "mend":
		var gain := battle.mend_result(st)
		txt += ": restores %d health" % gain["heal"]
		label = "Heals %d" % gain["heal"]
		if gain["back"] > 0:
			txt += ", %d %s again" % [gain["back"], "stands" if gain["back"] == 1 else "stand"]
			label = "+%d" % gain["back"]
		color = UI.GREEN
	txt += ". Tap again to cast."
	_info.text = txt
	_pv = {"target": st["id"], "text": label, "color": color}

## Android Back. Closes the spellbook or the log, or cancels a chosen target, a
## spell forecast or an armed Quick combat. After the battle it declines a help
## offer and otherwise leaves the result open. On a defeat it lights Retry and
## Back to the map. It never gives an order. Returns false when there is
## nothing to close.
func handle_back() -> bool:
	if _help_panel:
		_close_help()
		return true
	if _result_panel:
		_light_result_choices()
		return true
	if _spell_popup:
		_close_spells()
		return true
	if _log_panel.visible:
		_toggle_log()
		return true
	if spell_mode != "" or sel_kind != "" or sel_target >= 0 or _auto_armed:
		_clear_selection()
		_refresh_hud()
		return true
	return false

func _range(a: int, b: int) -> String:
	return str(a) if a == b else "%d–%d" % [a, b]

func _name(s: Dictionary) -> String:
	return Creatures.group_text(s["type"], s["count"])

func _describe(s: Dictionary) -> String:
	var t := Creatures.t(s["type"])
	var shots := " Shots %d." % s["shots"] if t["shots"] > 0 else ""
	return "%s: attack %d, defence %d, damage %d–%d, health %d, speed %d.%s %s" % [_name(s), t["atk"], t["def"],
		t["dmin"], t["dmax"], t["hp"], battle.speed(s), shots, t["blurb"]]

# --- HUD -----------------------------------------------------------------

## The turn order while events play: the acting stack, the turns still to play
## in the shown round, then the stacks on screen that have no turn left in the
## record. Those keep their slot, so the bar never shows a coming death or the
## end of the battle before the field does.
func _shown_order(slots: int) -> Array:
	var ids := []
	if _acting_id >= 0 and disp[_acting_id]["count"] > 0:
		ids.append(_acting_id)
	var j := _ev_i
	while j < battle.events.size() and battle.events[j]["t"] != "round":
		if battle.events[j]["t"] == "turn" and not ids.has(battle.events[j]["id"]):
			ids.append(battle.events[j]["id"])
		j += 1
	# The record stops at the player's next decision, so the rules' order is
	# the rest of this round, then the next round.
	if j >= battle.events.size():
		for id in battle.turn_order(slots):
			if not ids.has(id):
				ids.append(id)
	for id in _waiting:
		if not ids.has(id) and disp[id]["count"] > 0:
			ids.append(id)
	# A stack that the record lets fall later this round keeps its slot for
	# the next round while the field still shows it.
	if j >= battle.events.size():
		for st in battle.stacks:
			if not ids.has(st["id"]) and disp[st["id"]]["count"] > 0:
				ids.append(st["id"])
	return ids.slice(0, slots)

func _refresh_counters() -> void:
	_round_label.text = "Round %d" % _shown_round
	_mana_label.text = "Mana %d" % _shown_mana

func _refresh_hud() -> void:
	for c in _order_row.get_children():
		_order_row.remove_child(c)
		c.queue_free()
	# The objective chip takes the room of two turn-order slots.
	var slots := 7 if _objective else 9
	var ids := _shown_order(slots) if _playing else battle.turn_order(slots)
	for i in range(mini(ids.size(), slots)):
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
		var l := UI.label(str(disp[s["id"]]["count"]), 16)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		h.add_child(l)
		if _protected(s):
			# The same gold shield marks the stack to protect in the turn order.
			var mark := ShieldBadge.new()
			mark.name = "ProtectMark"
			mark.full = disp[s["id"]]["ward"] > 0
			mark.custom_minimum_size = Vector2(16, 20)
			h.add_child(mark)
		box.add_child(h)
		_order_row.add_child(box)
	_refresh_counters()
	var can := _can_act()
	for b in [_btn_wait, _btn_defend, _btn_spell, _btn_auto]:
		b.disabled = not can
	if can:
		var a := battle.active()
		_btn_wait.disabled = battle.waited_this_round.has(a["id"])
		# After a cast the player can still read the book and plan next round.
		_btn_spell.disabled = battle.hero["spells"].is_empty()
		if sel_kind == "" and spell_mode == "":
			# The first turn of the stack to protect says what it is for, once.
			if _protected(a) and not Game.hint_shown("protect"):
				Game.mark_hint("protect")
				_hint_line = _protect_line()
			_info.text = _turn_prompt(a)

## The hint at the start of a player decision. It offers an attack only when
## the acting stack can reach or shoot an enemy this turn. Otherwise it offers
## Wait and a move, or Defend when one of those is not possible.
func _turn_prompt(a: Dictionary) -> String:
	var txt := "Your turn: %s." % _name(a)
	# A cast leaves the same stack to act, with nothing recorded after the spell.
	if not battle.events.is_empty() and battle.events.back()["t"] == "spell":
		txt += " Your troops can still act."
	if _hint_line != "":
		return txt + " " + _hint_line
	var reach := battle.reach(a)
	if battle.can_shoot(a):
		return txt + " Shoot an enemy, or move."
	for e in battle.enemies_of(a):
		if _attackable(e, a, reach):
			return txt + " Tap an enemy to attack, or a glowing hex to move."
	var can_wait: bool = not battle.waited_this_round.has(a["id"])
	var can_move := reach.size() > 1
	var defend := "Defend to take %d%% less damage until its next turn" % roundi((1.0 - Battle.DEFEND_FACTOR) * 100)
	txt += " No enemy in reach."
	if can_wait and can_move:
		return txt + " Wait to act later this round, or tap a glowing hex to move."
	if can_wait:
		return txt + " Wait to act later this round, or %s." % defend.to_lower()
	if can_move:
		return txt + " Tap a glowing hex to move, or %s." % defend.to_lower()
	return txt + " %s." % defend

## The job of the stack to protect, with the damage cut of its ward from the rules.
func _protect_line() -> String:
	return "Keep at least one gold moth alive. Their shield cuts damage by %d%%." % roundi((1.0 - Battle.WARD_FACTOR) * 100)

# --- Drawing -------------------------------------------------------------

func _draw() -> void:
	var reduced := Sound.reduced_motion
	var act := battle.active()
	var can := _can_act()
	var reach := {}
	if can:
		reach = battle.reach(act)
	# The forecast's place is set before the figures draw. See _forecast_layout().
	var pills := _forecast_layout() if can else []
	_draw_backdrop()
	# The bands sit under the stacks: they darken the art behind the bars, never a creature.
	_draw_hud_backing()
	draw_set_transform(_so)
	fx.draw_ambient_ground(self, size, reduced)
	_draw_grid(act, reach)
	fx.draw(self, FX.GROUND)
	if can:
		_draw_plan(act)
	_draw_hero()
	# Obstacles, stacks and the preview ghost are drawn back to front so that a
	# figure in a lower row overlaps the one behind it.
	var items := []
	for cell in battle.obstacles:
		items.append([_px(cell).y, 0, cell])
	for s in battle.stacks:
		items.append([disp[s["id"]]["pos"].y, 1, s])
	var ghost := _ghost_cell(act) if can else Vector2i(-1, -1)
	if ghost.x >= 0:
		items.append([_px(ghost).y - 0.5, 2, ghost])
	items.sort_custom(func(a, b): return a[0] < b[0])
	var att_ok := {}
	if can and spell_mode == "":
		for e in battle.enemies_of(act):
			att_ok[e["id"]] = _attackable(e, act, reach)
	for it in items:
		match it[1]:
			0:
				_draw_obstacle(it[2])
			1:
				_draw_stack(it[2], act, can, att_ok)
			2:
				_draw_ghost(act, it[2])
	# Counts go on top of every figure, so a stack in front never hides one.
	# A plate stays on its hex while the body lunges, so plates never collide.
	for s in battle.stacks:
		var d: Dictionary = disp[s["id"]]
		if d["alpha"] > 0.01:
			_draw_count(s, d, d["pos"])
	if fx.dim > 0.0:
		draw_rect(Rect2(Vector2(-40, -40), size + Vector2(80, 80)), Color(0.02, 0.03, 0.12, 0.38 * fx.dim))
	_draw_stars()
	_draw_projectile()
	fx.draw(self, FX.AIR)
	if can:
		_draw_preview_labels(pills)
	fx.draw_ambient_air(self, size, _bg_rect(), LIGHTS.get(terrain, []), reduced)
	draw_set_transform(Vector2.ZERO)
	var font := get_theme_default_font()
	for f in _floaters:
		var k: float = f["t"] / FLOAT_TIME
		var col: Color = f["color"]
		col.a = 1.0 - k * k
		# Numbers pop in large, then settle while they rise.
		var fs := 24 if reduced else int(24 + 8 * maxf(0.0, 1.0 - f["t"] / 0.15))
		var pos := _floating_position(f)
		var w := font.get_string_size(f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, pos - Vector2(w / 2, 0), f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0, 0, 0, col.a))
		draw_string(font, pos - Vector2(w / 2, 0), f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	if _banner_t > 0:
		_draw_banner(font)
	fx.draw_flash(self, size)

## The painted battlefield, scaled to cover the screen, with a gentle vignette.
func _draw_backdrop() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.08, 0.1))
	draw_texture_rect(UIArt.battlefield(terrain), _bg_rect(), false)
	if terrain == "glade":
		# The glade shares the meadow painting, cooled towards evening.
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.12, 0.2, 0.2))
	var dark := Color(0.02, 0.03, 0.05, 0.5)
	var clear := Color(dark, 0.0)
	var edge := minf(220.0, size.x * 0.16)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(edge, 0), Vector2(edge, size.y), Vector2(0, size.y)]),
		PackedColorArray([dark, clear, clear, dark]))
	draw_polygon(PackedVector2Array([Vector2(size.x - edge, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(size.x - edge, size.y)]),
		PackedColorArray([clear, dark, dark, clear]))

## Dark bands behind the top and bottom bars, so text stays readable over art.
func _draw_hud_backing() -> void:
	var top := Color(0.03, 0.04, 0.07, 0.72)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, 84), Vector2(0, 84)]),
		PackedColorArray([top, top, Color(top, 0.0), Color(top, 0.0)]))
	var mid := size.y - 112.0
	var low := Color(0.03, 0.04, 0.07, 0.6)
	draw_polygon(PackedVector2Array([Vector2(0, mid - 36), Vector2(size.x, mid - 36), Vector2(size.x, mid), Vector2(0, mid)]),
		PackedColorArray([Color(low, 0.0), Color(low, 0.0), low, low]))
	var bot := Color(0.03, 0.04, 0.07, 0.85)
	draw_polygon(PackedVector2Array([Vector2(0, mid), Vector2(size.x, mid), Vector2(size.x, size.y), Vector2(0, size.y)]),
		PackedColorArray([low, low, bot, bot]))

func _hex_pts(cell: Vector2i, inset: float = 2.0) -> PackedVector2Array:
	var c := _px(cell)
	var pts := PackedVector2Array()
	for i in range(6):
		var a := deg_to_rad(60 * i - 30)
		pts.append(c + Vector2(cos(a), sin(a)) * (R - inset))
	return pts

func _hex(cell: Vector2i, fill: Color, edge: Color, width: float) -> void:
	var pts := _hex_pts(cell)
	if fill.a > 0.0:
		draw_colored_polygon(pts, fill)
	if edge.a > 0.0:
		pts.append(pts[0])
		draw_polyline(pts, edge, width, true)

## The hex grid, the reachable area and the chosen destination.
func _draw_grid(act: Dictionary, reach: Dictionary) -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	for r in range(Hex.ROWS):
		for c in range(Hex.COLS):
			var cell := Vector2i(c, r)
			# A faint etched grid: a dark line with a light edge reads on grass,
			# cobbles and wet sand alike.
			_hex(cell, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.2), 1.5)
	# While a spell waits for a target, the movement area would only distract.
	if not reach.is_empty() and spell_mode == "":
		for cell in reach:
			if cell == act["pos"]:
				continue
			_hex(cell, Color(0.04, 0.03, 0.0, 0.26), Color(1.0, 0.88, 0.52, 0.5), 2.0)
	if spell_mode == "" and sel_cell.x >= 0 and sel_kind in ["move", "attack"]:
		_hex(sel_cell, Color(1.0, 0.86, 0.45, 0.32 + 0.12 * pulse), Color(1.0, 0.92, 0.6, 0.95), 3.0)

## The previewed route: footsteps for walkers, a flight arc for flyers, an
## arrow onto the target for a melee attack and a ballistic arc for a shot.
func _draw_plan(act: Dictionary) -> void:
	var gold := Color(1.0, 0.9, 0.55, 0.95)
	if sel_kind in ["move", "attack"] and sel_cell.x >= 0 and sel_cell != act["pos"]:
		var path := battle.path_for(act, sel_cell)
		if battle.is_flyer(act):
			var a := _px(act["pos"])
			var b := _px(sel_cell)
			var n := int(a.distance_to(b) / 18.0)
			for i in range(1, n):
				var v := float(i) / n
				var p := a.lerp(b, v) + Vector2(0, -sin(PI * v) * R * 0.7)
				draw_circle(p, 4.0, Color(0, 0, 0, 0.5))
				draw_circle(p, 2.8, gold)
		else:
			for i in range(1, path.size()):
				var a := _px(battle._cell(path[i - 1]))
				var b := _px(battle._cell(path[i]))
				for k in [0.5, 1.0]:
					if k == 1.0 and i == path.size() - 1:
						continue
					var p := a.lerp(b, k)
					draw_circle(p, 6.0 if k == 1.0 else 3.5, Color(0, 0, 0, 0.5))
					draw_circle(p, 4.5 if k == 1.0 else 2.5, gold)
	if sel_kind == "attack" and sel_target >= 0 and sel_cell.x >= 0:
		var a := _px(sel_cell)
		var b := _px(battle.stack_by_id(sel_target)["pos"])
		_arrow(a.lerp(b, 0.25), a.lerp(b, 0.72), Color(1.0, 0.45, 0.35, 0.95), 5.0)
	elif sel_kind == "shoot" and sel_target >= 0:
		var a := _px(act["pos"]) + Vector2(0, -R * 0.6)
		var b := _chest(sel_target)
		var arc := minf(90.0, a.distance_to(b) * 0.16)
		var n := int(a.distance_to(b) / 22.0)
		for i in range(1, n):
			var v := float(i) / n
			var p := a.lerp(b, v) + Vector2(0, -sin(PI * v) * arc)
			draw_circle(p, 3.6, Color(0, 0, 0, 0.45))
			draw_circle(p, 2.4, Color(1.0, 0.6, 0.45, 0.95))

func _arrow(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var d := (b - a).normalized()
	var n := d.orthogonal()
	draw_line(a, b - d * 8.0, Color(0, 0, 0, 0.5), w + 3.0)
	draw_line(a, b - d * 8.0, col, w)
	var head := PackedVector2Array([b + d * 4.0, b - d * 14.0 + n * 10.0, b - d * 14.0 - n * 10.0])
	draw_colored_polygon(head, Color(0, 0, 0, 0.5))
	draw_colored_polygon(PackedVector2Array([b, b - d * 12.0 + n * 8.0, b - d * 12.0 - n * 8.0]), col)

## Where a semi-transparent copy of the active stack previews its new position.
func _ghost_cell(act: Dictionary) -> Vector2i:
	if spell_mode == "" and sel_kind in ["move", "attack"] and sel_cell.x >= 0 and sel_cell != act["pos"]:
		return sel_cell
	return Vector2i(-1, -1)

func _draw_ghost(act: Dictionary, cell: Vector2i) -> void:
	var tex: Texture2D = UIArt.troop(act["type"])
	if tex == null:
		return
	var c := _px(cell)
	var feet := c + Vector2(0, R * 0.42)
	draw_colored_polygon(FX.ellipse(feet, R * 0.55, R * 0.18), Color(0, 0, 0, 0.25))
	var sz := _sprite_size(act["type"])
	var face := 1.0
	if absf(c.x - _px(act["pos"]).x) > 1.0:
		face = signf(c.x - _px(act["pos"]).x)
	if sel_kind == "attack" and sel_target >= 0:
		face = signf(_px(battle.stack_by_id(sel_target)["pos"]).x - c.x)
	draw_set_transform(feet + _so, 0.0, Vector2(face * _natural_face(act["type"]), 1.0))
	draw_texture_rect(tex, Rect2(-sz.x / 2.0, -sz.y, sz.x, sz.y), false, Color(1, 1, 1, 0.45))
	draw_set_transform(_so)

## The direction the painted art faces: player creatures right, enemies left.
func _natural_face(type_key: String) -> float:
	return 1.0 if Creatures.t(type_key)["side"] == "player" else -1.0

func _draw_hero() -> void:
	var r := _hero_rect()
	if r.size == Vector2.ZERO:
		return
	var cls := String(Game.state["hero"]["class"])
	var tex: Texture2D = UIArt.scenery(cls)
	var bob := 0.0 if Sound.reduced_motion else sin(_time * 1.6) * 1.5
	var lift := 8.0 * _hero_cast
	var feet := Vector2(r.get_center().x, r.end.y)
	draw_colored_polygon(FX.ellipse(feet + Vector2(4, -4), r.size.x * 0.42, r.size.x * 0.1), Color(0, 0, 0, 0.35))
	draw_texture_rect(tex, Rect2(r.position + Vector2(0, bob - lift), r.size), false)
	if _hero_cast > 0.0:
		var hand := _hero_hand() + Vector2(0, bob - lift)
		for i in 3:
			draw_circle(hand, 8.0 + 10.0 * i, Color(0.75, 0.88, 1.0, 0.16 * _hero_cast))

func _draw_obstacle(cell: Vector2i) -> void:
	var c := _px(cell)
	var names: Array = OBSTACLE_ART.get(terrain, OBSTACLE_ART["glade"])
	var tex: Texture2D = UIArt.scenery(names[(cell.x * 7 + cell.y * 13) % names.size()])
	var feet := c + Vector2(0, R * 0.5)
	draw_colored_polygon(FX.ellipse(feet + Vector2(6, -4), R * 0.82, R * 0.26), Color(0, 0, 0, 0.32))
	if tex == null:
		draw_circle(c, R * 0.5, Color(0.2, 0.3, 0.2))
		return
	var sz := tex.get_size()
	var w := R * 1.9
	var h := w * sz.y / sz.x
	if h > R * 2.1:
		h = R * 2.1
		w = h * sz.x / sz.y
	draw_texture_rect(tex, Rect2(feet + Vector2(-w / 2.0, -h * 0.94), Vector2(w, h)), false)

func _draw_stack(s: Dictionary, act: Dictionary, can: bool, att_ok: Dictionary) -> void:
	var d: Dictionary = disp[s["id"]]
	if d["alpha"] <= 0.01:
		return
	var reduced := Sound.reduced_motion
	var id: int = s["id"]
	var a: float = d["alpha"]
	var look := _look(s["type"])
	var hover := 0.0
	if _hovers(s["type"]) and not reduced:
		hover = 5.0 + 4.0 * sin(_time * 2.3 + id * 1.3)
	var lift: float = d["lift"] + hover
	var c: Vector2 = d["pos"] + d["off"]
	var feet := c + Vector2(0, R * 0.42)
	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	# A soft shadow anchors the figure. It shrinks as the stack rises.
	var sh := R * 0.58 * float(look["scale"]) * (1.0 - clampf(lift / 140.0, 0.0, 0.45))
	draw_colored_polygon(FX.ellipse(feet + Vector2(5, 0), sh * 1.25, sh * 0.4), Color(0, 0, 0, 0.16 * a))
	draw_colored_polygon(FX.ellipse(feet + Vector2(3, 0), sh, sh * 0.3), Color(0, 0, 0, 0.36 * a))
	var is_active: bool = can and act["id"] == id
	var dim := 1.0
	if is_active:
		for i in 3:
			draw_colored_polygon(FX.ellipse(feet, R * (0.7 + 0.14 * i), R * (0.25 + 0.05 * i)), Color(1.0, 0.82, 0.4, 0.1 + 0.04 * pulse))
		draw_polyline(FX.ellipse(feet, R * 0.78, R * 0.28, 28, true), Color(1.0, 0.86, 0.45, 0.65 + 0.3 * pulse), 3.0, true)
	elif _playing and id == _acting_id:
		var ring := Color(1.0, 0.86, 0.45, 0.7) if s["side"] == "player" else Color(1.0, 0.45, 0.35, 0.7)
		draw_polyline(FX.ellipse(feet, R * 0.74, R * 0.26, 28, true), ring, 2.5, true)
	if can and spell_mode != "":
		if _spell_target_ok(spell_mode, s):
			var sc := Color(0.75, 0.6, 1.0) if _spell_hits_enemies(spell_mode) else Color(0.55, 1.0, 0.7)
			draw_polyline(FX.ellipse(feet, R * 0.76, R * 0.27, 28, true), Color(sc, 0.5 + 0.4 * pulse), 3.0, true)
		else:
			dim = 0.55
	elif can and att_ok.get(id, false) and id != sel_target:
		draw_polyline(FX.ellipse(feet, R * 0.72, R * 0.25, 28, true), Color(1.0, 0.42, 0.32, 0.35 + 0.3 * pulse), 2.5, true)
	if id == sel_target and can:
		var tc := UI.RED
		if spell_mode != "" and not _spell_hits_enemies(spell_mode):
			tc = UI.GREEN
		draw_polyline(FX.ellipse(feet, R * 0.8, R * 0.29, 28, true), Color(0, 0, 0, 0.5), 7.0, true)
		draw_polyline(FX.ellipse(feet, R * 0.8, R * 0.29, 28, true), tc, 4.0, true)
	if s["slowed"] > 0:
		draw_polyline(FX.ellipse(feet, R * 0.6, R * 0.2, 20, true), Color(0.45, 0.8, 0.7, 0.6), 2.0, true)
	var tex: Texture2D = UIArt.troop(s["type"])
	var sz := _sprite_size(s["type"])
	if tex:
		var breath := 0.0 if reduced else sin(_time * 2.0 + id * 1.7) * 0.012
		var sq: float = d["squash"]
		var flip: float = d["face"] * _natural_face(s["type"])
		var scale := Vector2((1.0 + 0.07 * sq - breath) * flip, 1.0 - 0.07 * sq + breath)
		draw_set_transform(feet + _so + Vector2(0, d["sink"] - lift), d["rot"], scale)
		var rect := Rect2(-sz.x / 2.0, -sz.y, sz.x, sz.y)
		if s["haste"] > 0 and not reduced:
			# Faint after-images trail a hasted stack.
			for i in 2:
				draw_texture_rect(tex, Rect2(rect.position + Vector2(-10.0 * (i + 1), 0), rect.size), false, Color(0.85, 0.95, 1.0, 0.14 * a))
		draw_texture_rect(tex, rect, false, Color(dim, dim, dim, a))
		if d["white"] > 0:
			draw_texture_rect(tex, rect, false, Color(2.6, 2.4, 2.2, d["white"] * 0.75 * a))
		if d["flash"] > 0:
			draw_texture_rect(tex, rect, false, Color(1, 0.35, 0.25, d["flash"] * 0.5 * a))
		draw_set_transform(_so)
	var head := feet + Vector2(0, -sz.y - lift + d["sink"])
	if is_active and not reduced:
		var y := head.y - 8.0 - 4.0 * sin(_time * 4.0)
		var tri := PackedVector2Array([Vector2(feet.x - 9, y - 10), Vector2(feet.x + 9, y - 10), Vector2(feet.x, y)])
		draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(-2, -2), tri[1] + Vector2(2, -2), tri[2] + Vector2(0, 3)]), Color(0, 0, 0, 0.55))
		draw_colored_polygon(tri, UI.GOLD)
	if s["haste"] > 0:
		var edge := head + Vector2(25.0 * _rest_face(s), 12.0)
		for i in 2:
			var tip := edge + Vector2(0.0, i * 6.0)
			var points := PackedVector2Array([tip + Vector2(-7, 6), tip, tip + Vector2(7, 6)])
			draw_polyline(points, Color(0.0, 0.08, 0.08, a), 5.0, true)
			draw_polyline(points, Color(0.7, 1.0, 0.9, a), 2.5, true)
	if s["marked"]:
		FX.star(self, head + Vector2(R * 0.45 * _rest_face(s), 12), 9.0 + 2.0 * pulse, Color(0.65, 0.88, 1.0, 0.75 + 0.25 * pulse))
	if s["defending"]:
		var b := feet + Vector2(-R * 0.55 * _rest_face(s), -R * 0.95)
		draw_colored_polygon(PackedVector2Array([b + Vector2(-11, -12), b + Vector2(11, -12), b + Vector2(11, 2), b + Vector2(0, 13), b + Vector2(-11, 2)]), Color(0, 0, 0, 0.5 * a))
		draw_colored_polygon(PackedVector2Array([b + Vector2(-9, -10), b + Vector2(9, -10), b + Vector2(9, 1), b + Vector2(0, 10), b + Vector2(-9, 1)]), Color(UI.BLUE, a))
	if s["ward"] > 0:
		# The ward over the stack to protect has the gold of its shield.
		var wc := FX.SHIELD_GOLD if _protected(s) else Color(0.6, 0.85, 1.0)
		draw_arc(feet + Vector2(0, -R * 0.1), R * 0.95, PI * 1.05, PI * 1.95, 28, Color(wc, (0.35 + 0.2 * pulse) * a), 3.0, true)

## True for a stack of the player's that the battle is lost without.
func _protected(s: Dictionary) -> bool:
	return s["side"] == "player" and s["type"] == battle.protect_type

## The stack's creature count on a small plate at its front corner, where it
## stays inside the stack's own hex.
func _draw_count(s: Dictionary, d: Dictionary, c: Vector2) -> void:
	var a: float = d["alpha"]
	if d["count"] <= 0:
		return
	var font := get_theme_default_font()
	var fs := 19
	var txt := str(d["count"])
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var k: float = 1.0 + 0.3 * d["bump"]
	var w := maxf(30.0, tw + 14.0) * k
	var h := 24.0 * k
	var side := _plate_side(s)
	var centre := c + Vector2(R * 0.4 * side, R * 0.5)
	var rect := Rect2(centre - Vector2(w / 2.0, h / 2.0), Vector2(w, h))
	var bcol := Color(0.13, 0.27, 0.52, 0.96 * a) if s["side"] == "player" else Color(0.52, 0.14, 0.13, 0.96 * a)
	draw_rect(Rect2(rect.position + Vector2(1, 2), rect.size), Color(0, 0, 0, 0.45 * a))
	draw_rect(rect, bcol)
	draw_rect(rect, Color(1, 0.85, 0.5, 0.9 * a), false, 1.5)
	var fsk := int(fs * k)
	var tw2 := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsk).x
	var base := Vector2(centre.x - tw2 / 2.0, centre.y + fsk * 0.36)
	draw_string_outline(font, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsk, 4, Color(0, 0, 0, 0.6 * a))
	draw_string(font, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsk, Color(1, 1, 1, a))
	if _protected(s):
		# The same gold shield as the top bar, with the rounds of ward left on it.
		var ward: int = d["ward"]
		var at := Vector2(rect.position.x - 14.0, centre.y) if side > 0 else Vector2(rect.end.x + 14.0, centre.y)
		FX.shield(self, at, 30.0, ward > 0, a, font, str(ward) if ward > 0 else "")

## The side of its hex where a stack's count plate goes: 1 for the right,
## -1 for the left. It goes at the stack's front corner, unless a stack
## stands beside it on that side in the same row and the other side is free.
## Two stacks that stand face to face then keep their plates apart.
func _plate_side(s: Dictionary) -> float:
	var front := _rest_face(s)
	var c: Vector2 = disp[s["id"]]["pos"]
	if _stack_beside(s, c, front) and not _stack_beside(s, c, -front):
		return -front
	return front

## True if a shown stack other than `s` stands next to `c` in the same row,
## on `side`: 1 for the right, -1 for the left.
func _stack_beside(s: Dictionary, c: Vector2, side: float) -> bool:
	var step := R * sqrt(3.0)
	for o in battle.stacks:
		if o["id"] == s["id"]:
			continue
		var d: Dictionary = disp[o["id"]]
		if d["alpha"] <= 0.01 or d["count"] <= 0:
			continue
		var dx: float = (d["pos"].x - c.x) * side
		if absf(d["pos"].y - c.y) < R * 0.5 and dx > 0.0 and dx < step * 1.3:
			return true
	return false

## Expected results on the field, stacked over the target so the kills and the
## counter-strike read together. See _forecast_layout().
func _draw_preview_labels(pills: Array) -> void:
	var font := get_theme_default_font()
	for p in pills:
		_pill(font, p)

## Where every forecast pill of the current preview goes, as {rect, text,
## color, size}. _draw() asks for it before it draws the figures, so the space
## for the pills is set aside first. A Starfall forecast has one smaller pill
## for each enemy stack. They are placed from the top row down, and a pill
## never covers a pill placed before it.
func _forecast_layout() -> Array:
	if _pv.is_empty():
		return []
	# The battle redraws often at rest, and a crowd can need a long search, so
	# the layout is kept until the forecast, the screen or a stack changes.
	var key := [_pv, size, battle.active_id, sel_kind, sel_cell, spell_mode]
	for s in battle.stacks:
		key.append([s["id"], battle.alive(s), disp[s["id"]]["pos"] if disp.has(s["id"]) else null, s["defending"]])
	var h := key.hash()
	if h == _layout_hash:
		return _layout_pills
	_layout_pills = _forecast_layout_now()
	_layout_hash = h
	return _layout_pills

## The last result of _forecast_layout() and the hash of what it depends on.
var _layout_pills: Array = []
var _layout_hash := 0

func _forecast_layout_now() -> Array:
	var font := get_theme_default_font()
	if not _pv.has("multi"):
		var lines := [[_pv["text"], _pv["color"], 22]]
		var react: String = _pv.get("react", "")
		if react != "":
			lines.append([react, Color(1.0, 0.7, 0.4), 17])
		return _pill_layout(font, _pv["target"], lines)
	var multi: Array = _pv["multi"].filter(func(m): return disp.has(m["target"]))
	multi.sort_custom(func(a, b): return disp[a["target"]]["pos"].y < disp[b["target"]]["pos"].y)
	var placed := []
	for m in multi:
		for p in _pill_layout(font, m["target"], [[m["text"], m["color"], 18]], placed):
			p["target"] = m["target"]
			placed.append(p)
	return placed

## Where the pills for `lines` over stack `id` go, as {rect, text, color, size}.
## The places to try are above the stack's head, under its feet, beside it on
## the left or the right, low beside it, over its head just below the top bar,
## and beside it one hex further out. A place must stay between the top bar and the log line. A pill never
## covers a face, a count plate, a shield or a pill in `taken` where a place
## that fits avoids them all. Of those places, the one that covers the least of
## the figures wins, and on a tie the first in the order above. When none of
## them is clear, the nearest clear place around the figure wins. See
## _clear_place_near().
func _pill_layout(font: Font, id: int, lines: Array, taken: Array = []) -> Array:
	var t := battle.stack_by_id(id)
	if t.is_empty() or not battle.alive(t):
		return []
	var sz := _sprite_size(t["type"])
	var feet := _feet(t["id"])
	var head := feet.y - sz.y - 16.0 - (9.0 if _hovers(t["type"]) else 0.0)
	var above := _pills_at(font, feet.x, head, -32.0, lines)
	var top := INF
	for p in above:
		top = minf(top, (p["rect"] as Rect2).position.y)
	# Beside the figure the pills run down from its shoulders, inside the field.
	var half := sz.x / 2.0 + 8.0
	var band_end := size.y - 112.0 - 32.0 * lines.size()
	var side := clampf(feet.y - sz.y * 0.7, 101.0, band_end)
	var low := clampf(feet.y - 4.0, 101.0, band_end)
	var places := [above, _pills_at(font, feet.x, feet.y + 40.0, 32.0, lines),
		_pills_at(font, feet.x - half, side, 32.0, lines, -1.0), _pills_at(font, feet.x + half, side, 32.0, lines, 1.0),
		_pills_at(font, feet.x - half, low, 32.0, lines, -1.0), _pills_at(font, feet.x + half, low, 32.0, lines, 1.0),
		_pills_at(font, feet.x, head + maxf(0.0, 84.0 - top), -32.0, lines)]
	# In a crowd the next hex out on either side is often free.
	var far := half + sqrt(3.0) * R / 2.0
	for y in [side, low]:
		places.append(_pills_at(font, feet.x - far, y, 32.0, lines, -1.0))
		places.append(_pills_at(font, feet.x + far, y, 32.0, lines, 1.0))
	var keep_clear := _keep_clear()
	for p in taken:
		keep_clear.append(p["rect"])
	var bodies := _figure_rects(-1)
	var best: Array = []
	var best_cost := INF
	for place in places:
		var fits := true
		var cost := 0.0
		for p in place:
			var r: Rect2 = p["rect"]
			fits = fits and r.position.y >= 84.0 and r.end.y <= size.y - 112.0
			for k: Rect2 in keep_clear:
				cost += 1000.0 * r.intersection(k).get_area()
			for f: Rect2 in bodies:
				cost += r.intersection(f).get_area()
		if fits and cost < best_cost:
			best = place
			best_cost = cost
	# In a crowd every place above can touch a face. Then the nearest clear
	# place around the figure wins.
	if best_cost >= 1000.0:
		var near := _clear_place_near(font, Vector2(feet.x, feet.y - sz.y / 2.0), lines, keep_clear, bodies)
		if not near.is_empty():
			best = near
	# A field too short for every place keeps the pills under the feet.
	return best if not best.is_empty() else places[1]

## How far from the middle of a figure its forecast may stand, and the step
## of the search for a clear place.
const NEAR_REACH := 150.0
const NEAR_STEP := 6.0
## The offsets that _clear_place_near() tries, nearest first.
static var _near_offsets: Array = []

## The pills for `lines` at the place nearest to `mid` that covers nothing in
## `keep_clear` and stays inside the screen and the field's band. Covering a
## body costs a little distance. Empty when no such place is within NEAR_REACH.
func _clear_place_near(font: Font, mid: Vector2, lines: Array, keep_clear: Array, bodies: Array) -> Array:
	if _near_offsets.is_empty():
		var n := int(NEAR_REACH / NEAR_STEP)
		for i in range(-n, n + 1):
			for j in range(-n, n + 1):
				var o := Vector2(i, j) * NEAR_STEP
				if o.length() <= NEAR_REACH:
					_near_offsets.append(o)
		_near_offsets.sort_custom(func(a: Vector2, b: Vector2): return a.length() < b.length())
	# The pills keep their sizes and their order down the column, so they are
	# measured once and moved.
	var at := _pills_at(font, 0.0, 0.0, 32.0, lines)
	for p in at:
		var r: Rect2 = p["rect"]
		r.position.x = -r.size.x / 2.0
		p["rect"] = r
	var best: Array = []
	var best_score := INF
	for o: Vector2 in _near_offsets:
		var d := o.length()
		if d >= best_score:
			break
		var c := mid + o
		var score := d
		var ok := true
		for p in at:
			var r: Rect2 = p["rect"]
			r.position += c
			if r.position.x < 0.0 or r.end.x > size.x or r.position.y < 84.0 or r.end.y > size.y - 112.0:
				ok = false
				break
			for k: Rect2 in keep_clear:
				if r.intersects(k):
					ok = false
					break
			if not ok:
				break
			for f: Rect2 in bodies:
				score += r.intersection(f).get_area() * 0.02
		if ok and score < best_score:
			best_score = score
			best = []
			for p in at:
				var q: Dictionary = p.duplicate()
				q["rect"] = Rect2((p["rect"] as Rect2).position + c, (p["rect"] as Rect2).size)
				best.append(q)
	return best

## What a forecast pill must never cover: the face of every living stack and
## of the ghost of the acting stack, every count plate and every shield. A
## face is the upper two thirds of the figure, with room for a hovering
## spirit to rise.
func _keep_clear() -> Array:
	var out := []
	var figures := []
	for s in battle.stacks:
		if battle.alive(s) and disp.has(s["id"]):
			figures.append([s["type"], disp[s["id"]]["pos"]])
			var plate := _plate_rect(disp[s["id"]]["pos"], _plate_side(s))
			# A count of three figures makes the plate a little wider.
			out.append(plate.grow(3.0))
			if _protected(s):
				var at := plate.position.x - 14.0 if _plate_side(s) > 0 else plate.end.x + 14.0
				out.append(Rect2(at - 16.0, plate.get_center().y - 18.0, 32.0, 36.0))
			if s["defending"]:
				var b: Vector2 = disp[s["id"]]["pos"] + Vector2(0, R * 0.42) + Vector2(-R * 0.55 * _rest_face(s), -R * 0.95)
				out.append(Rect2(b - Vector2(12, 13), Vector2(24, 27)))
	var act := battle.active()
	var ghost := _ghost_cell(act) if not act.is_empty() else Vector2i(-1, -1)
	if ghost.x >= 0:
		figures.append([act["type"], _px(ghost)])
	for f in figures:
		var sz := _sprite_size(f[0])
		var feet: Vector2 = f[1] + Vector2(0, R * 0.42)
		var rise := 9.0 if _hovers(f[0]) else 0.0
		out.append(Rect2(feet.x - sz.x / 2.0, feet.y - sz.y - rise, sz.x, sz.y * 0.67 + rise))
	return out

## Pills for `lines` at `x`, the first at `y` and each next one `step` further.
## With `side` 0 each pill is centred on `x`. With -1 it ends at `x`, and with
## 1 it starts there.
func _pills_at(font: Font, x: float, y: float, step: float, lines: Array, side := 0.0) -> Array:
	var out := []
	for l in lines:
		var fs: int = l[2]
		var tw := font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var w := tw + 20.0
		var cx := clampf(x + side * w / 2.0, w / 2.0, size.x - w / 2.0)
		out.append({"rect": Rect2(cx - w / 2.0, y - fs * 0.75, w, fs * 1.45), "text": l[0], "color": l[1], "size": fs})
		y += step
	return out

## The figures and count plates of every living stack other than `id`, and the
## ghost of the acting stack at its chosen hex, that a pill over stack `id`
## could hide. With `id` -1 they include every living stack.
func _figure_rects(id: int) -> Array:
	var out := []
	for s in battle.stacks:
		if s["id"] != id and battle.alive(s):
			out.append(_figure_rect(s["type"], disp[s["id"]]["pos"], _plate_side(s)))
	var act := battle.active()
	var ghost := _ghost_cell(act) if not act.is_empty() else Vector2i(-1, -1)
	if ghost.x >= 0:
		out.append(_figure_rect(act["type"], _px(ghost), _rest_face(act)))
	return out

## The space a figure standing on a hex centred at `c` takes, with its count plate.
func _figure_rect(type_key: String, c: Vector2, face: float) -> Rect2:
	var sz := _sprite_size(type_key)
	var feet := c + Vector2(0, R * 0.42)
	return Rect2(feet.x - sz.x / 2.0, feet.y - sz.y, sz.x, sz.y).merge(_plate_rect(c, face))

## About where _draw_count() puts the count plate of a stack on the hex centred at `c`.
func _plate_rect(c: Vector2, face: float) -> Rect2:
	return Rect2(c + Vector2(R * 0.4 * face, R * 0.5) - Vector2(20, 12), Vector2(40, 24))

func _pill(font: Font, p: Dictionary) -> void:
	var rect: Rect2 = p["rect"]
	var col: Color = p["color"]
	var fs: int = p["size"]
	draw_rect(rect, Color(0.04, 0.05, 0.09, 0.85))
	draw_rect(rect, Color(col, 0.9), false, 2.0)
	draw_string(font, Vector2(rect.position.x + 10.0, rect.position.y + fs * 0.75 + fs * 0.36), p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _draw_projectile() -> void:
	if _projectile.is_empty():
		return
	var f: Vector2 = _projectile["from"]
	var t: Vector2 = _projectile["to"]
	var v: float = _projectile["t"]
	var arc: float = _projectile["arc"]
	var p := _projectile_pos()
	var tan := ((t - f) + Vector2(0, -cos(v * PI) * PI * arc)).normalized()
	match _projectile["kind"]:
		"arrow":
			# Drawn a little larger than life so a phone shows the flight clearly.
			var tail := p - tan * 36.0
			var n := tan.orthogonal()
			draw_line(p - tan * 110.0, tail, Color(1, 1, 0.9, 0.12), 6.0)
			draw_line(p - tan * 80.0, tail, Color(1, 1, 0.9, 0.3), 2.0)
			draw_line(tail, p, Color(0, 0, 0, 0.55), 6.0)
			draw_line(tail, p, Color(0.7, 0.5, 0.28), 3.5)
			draw_colored_polygon(PackedVector2Array([p + tan * 10.0, p - tan * 4.0 + n * 6.0, p - tan * 4.0 - n * 6.0]), Color(0.92, 0.94, 0.98))
			draw_line(tail, tail - tan * 9.0 + n * 7.0, Color(0.95, 0.98, 0.88), 3.0)
			draw_line(tail, tail - tan * 9.0 - n * 7.0, Color(0.95, 0.98, 0.88), 3.0)
		"ember":
			for i in 3:
				draw_circle(p, 13.0 - 4.0 * i, Color(1.0, 0.5 + 0.15 * i, 0.15, 0.25 + 0.25 * i))
			draw_circle(p, 3.5, Color(1, 1, 0.85))
		"fireball":
			for i in 4:
				draw_circle(p, 22.0 - 5.0 * i, Color(1.0, 0.45 + 0.12 * i, 0.12, 0.18 + 0.2 * i))
			draw_circle(p, 5.0, Color(1, 1, 0.9))
		"mote":
			var sp := p + Vector2(cos(v * 14.0), sin(v * 14.0)) * 10.0 * (1.0 - v)
			for i in 3:
				draw_circle(sp, 12.0 - 4.0 * i, Color(0.7, 0.88, 1.0, 0.2 + 0.25 * i))
			FX.star(self, sp, 7.0, Color(1, 1, 1, 0.95))

## Starfall: each star streaks down and bursts where it lands.
func _draw_stars() -> void:
	for st in _stars:
		var v := clampf((_star_t - st["delay"]) / 0.6, 0.0, 1.0)
		if v <= 0.0 or v >= 1.0:
			continue
		var k := v * (0.35 + 0.65 * v)
		var p: Vector2 = (st["from"] as Vector2).lerp(st["to"], k)
		var dir: Vector2 = ((st["to"] as Vector2) - st["from"]).normalized()
		draw_line(p - dir * 90.0, p, Color(0.75, 0.85, 1.0, 0.25), 6.0)
		draw_line(p - dir * 60.0, p, Color(0.9, 0.95, 1.0, 0.7), 2.5)
		draw_circle(p, 12.0, Color(0.8, 0.88, 1.0, 0.3))
		FX.star(self, p, 11.0, Color(1, 1, 1, 0.95))

func _draw_banner(font: Font) -> void:
	var a := clampf(_banner_t / 0.2, 0.0, 1.0)
	var fs := 40
	var w2 := font.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var y := size.y * 0.42
	var band := Rect2(size.x / 2 - w2 / 2 - 70, y - 44, w2 + 140, 60)
	draw_rect(band, Color(0.04, 0.05, 0.09, 0.7 * a))
	draw_line(band.position, band.position + Vector2(band.size.x, 0), Color(UI.GOLD, 0.8 * a), 2.0)
	draw_line(band.position + Vector2(0, band.size.y), band.end, Color(UI.GOLD, 0.8 * a), 2.0)
	var bp := Vector2(size.x / 2 - w2 / 2, y)
	draw_string_outline(font, bp, _banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.8 * a))
	draw_string(font, bp, _banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.GOLD, a))

# --- Result --------------------------------------------------------------

## The result of the finished battle, kept so the panel can be rebuilt.
var _res := {}
var _result_panel: Control
## The hero's experience before the battle, for the bar on the result.
var _xp_before := 0
## The help offer under review. Empty when the review panel is closed.
var _help_offer := {}
var _help_panel: Control
## Troops that joined after the player accepted help. One help per defeat.
var _helped := {}

func _show_result() -> void:
	var xp_before := int(Game.state.get("hero", {}).get("xp", 0))
	var res := Game.finish_battle(battle)
	if res.is_empty():
		return
	_xp_before = xp_before
	Sound.sfx("victory" if res["outcome"] == "win" else "defeat")
	_res = res
	_build_result()

func _build_result() -> void:
	if _result_panel:
		_result_panel.queue_free()
	var res := _res
	var col := UI.vbox(12)
	col.custom_minimum_size = Vector2(680, 0)
	var win: bool = res["outcome"] == "win"
	var title := UI.hbox(14)
	if String(res.get("story", "")).begins_with("lantern") or World.object_by_id(object_id).get("type", "") == "lantern":
		title.add_child(Pictures.lantern(win))
	var heading := UI.label("Victory" if win else "The army falls back", 34, UI.GOLD if win else UI.RED)
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(heading)
	col.add_child(title)
	col.add_child(Pictures.army_row(battle, "player"))
	col.add_child(UI.label("Your losses: %s" % _losses_text(res["lost"]), 20))
	col.add_child(Pictures.army_row(battle, "enemy"))
	col.add_child(UI.label("Enemy losses: %s" % _losses_text(res["killed"]), 20))
	if win:
		col.add_child(Pictures.xp_row(int(res["xp"]), _xp_before, _xp_before + int(res["xp"])))
		# A win keeps the mana that is left. A defeat gives it all back.
		var mana_before := int(battle.setup_data.get("hero", {}).get("mana", 0))
		if int(battle.hero["mana"]) != mana_before:
			col.add_child(Pictures.mana_row(mana_before, int(battle.hero["mana"])))
	else:
		var hint_pages: Array = World.STORY.get(res["story"], [])
		if battle.protect_type != "":
			col.add_child(_protect_advice())
		elif not hint_pages.is_empty():
			col.add_child(UI.label(String(hint_pages[0]["text"]), 19, UI.INK, true))
		col.add_child(UI.label("Your troops and mana are back to their strength before the fight.", 18, UI.DIM, true))
		if not res.get("reinforced", {}).is_empty():
			col.add_child(UI.label("Hester sent reinforcements. " + _losses_text(res["reinforced"]) + " joined your army.", 19, UI.GREEN, true))
		if not _helped.is_empty():
			col.add_child(UI.label(_losses_text(_helped) + " joined your army.", 19, UI.GREEN, true))
	var row := UI.hbox(12)
	_lit_buttons = []
	if not win:
		var retry := UI.button("Try again", func(): done.emit({"retry": object_id}), 200)
		retry.name = "Retry"
		row.add_child(retry)
		_lit_buttons.append(retry)
		var offer := Town.help_offer(Game.state) if _helped.is_empty() else {}
		if not offer.is_empty():
			var help := UI.button(_help_button_text(offer), _open_help, 180)
			help.name = "Help"
			row.add_child(help)
	# Lambdas capture a local by value when they are made, so the callback
	# reads the button through this dictionary, which is filled in afterwards.
	var h := {}
	h["leave"] = UI.button("Continue" if win else "Back to the map", func(): _leave(h["leave"], res), 220)
	h["leave"].name = "Leave"
	row.add_child(h["leave"])
	if not win:
		_lit_buttons.append(h["leave"])
	col.add_child(row)
	_result_panel = UI.overlay(UI.panel(col), 0.55)
	add_child(_result_panel)

## The help button names what the offer brings, such as "Review help · 8 Quay
## Guards", or the number of troops when several kinds would join.
func _help_button_text(offer: Dictionary) -> String:
	var join: Dictionary = offer["join"]
	if join.size() == 1:
		var t: String = join.keys()[0]
		return "Review help · " + Creatures.group_text(t, int(join[t]))
	var n := 0
	for t in join:
		n += int(join[t])
	return "Review help · %d troops" % n

## The colour that Retry and Back to the map light up in after Android Back on
## a defeat, and how long they take to fade back.
const LIT := Color(1.6, 1.4, 0.8)
const LIT_TIME := 0.9
## Retry and Back to the map on a defeat. Empty after a win.
var _lit_buttons: Array = []
## The fade of the last light. A new Back stops it, so that two fades never
## set the same buttons.
var _lit_tween: Tween

## Android Back on a defeat takes no decision. It lights Retry and Back to the
## map for a moment, so the player sees the two ways on.
func _light_result_choices() -> void:
	var lit := _lit_buttons.filter(func(b): return is_instance_valid(b) and not b.disabled)
	if lit.is_empty():
		return
	if _lit_tween and _lit_tween.is_valid():
		_lit_tween.kill()
	_lit_tween = create_tween().set_parallel(true)
	for b: Button in lit:
		b.modulate = LIT
		_lit_tween.tween_property(b, "modulate", Color.WHITE, LIT_TIME).set_delay(0.3)

## The advice after a lost battle with a stack to protect, beside its picture.
## Renewing the shield is advice only when the hero knows Lantern Ward and the
## next try starts with the mana for it. Otherwise the advice is to hold the
## stack back and go for the enemies that shoot.
func _protect_advice() -> Control:
	var row := UI.hbox(10)
	row.name = "ProtectAdvice"
	row.add_child(UI.troop_icon(battle.protect_type, 56))
	var line := UI.label(_protect_advice_text(), 19, UI.INK, true)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(line)
	return row

func _protect_advice_text() -> String:
	var who: String = Creatures.t(battle.protect_type)["many"]
	# The checkpoint gives the next try the hero of this battle's start.
	var hero: Dictionary = battle.setup_data.get("hero", {})
	if "ward" in hero.get("spells", []) and int(hero.get("mana", 0)) >= int(Creatures.SPELLS["ward"]["cost"]):
		return "Keep the %s behind your guards. Cast %s on them when their shield fades." % [who, Creatures.SPELLS["ward"]["name"]]
	var shooters := []
	for s in battle.stacks:
		var name := Creatures.group_name(s["type"], 2)
		if s["side"] == "enemy" and Creatures.t(s["type"])["shots"] > 0 and not name in shooters:
			shooters.append(name)
	if shooters.is_empty():
		return "Hold the %s back behind your guards." % who
	return "Hold the %s back behind your guards, and attack the %s that shoot." % [who, " and ".join(shooters)]

## The map can take a moment to open on a phone. The button says at once that
## the map is on its way, and every result button stops taking taps. The
## battle ends after a frame with that text is drawn.
func _leave(b: Button, res: Dictionary) -> void:
	for other in b.get_parent().get_children():
		if other is Button:
			other.disabled = true
	b.text = "Returning to the map…"
	for i in 2:
		await get_tree().process_frame
	done.emit(res)

## Shows what help would cost and who would join or stay. Nothing changes
## until the player accepts.
func _open_help() -> void:
	var offer := Town.help_offer(Game.state)
	if offer.is_empty() or _help_panel or not _helped.is_empty():
		return
	_help_offer = offer
	var hiring: bool = not offer["hire"].is_empty()
	var col := UI.vbox(10)
	col.custom_minimum_size = Vector2(620, 0)
	col.add_child(UI.label("Help from Saltmere", 30, UI.GOLD))
	if hiring:
		col.add_child(UI.label("No troops wait in town. Hester can hire some with gold above your %d reserve." % int(Game.state["town"]["reserve"]), 19, UI.INK, true))
		col.add_child(UI.label("Hire: " + _losses_text(offer["hire"]), 20))
		var price := {"gold": int(offer["cost"])}
		price.merge(offer.get("materials", {}))
		col.add_child(UI.label("Cost: %s. You keep %d." % [Materials.price_text(price), offer["gold_after"]], 20, UI.GOLD, true))
	else:
		col.add_child(UI.label("These troops wait in town. Sending them is free.", 19, UI.INK, true))
	col.add_child(UI.label("Join your army: " + _losses_text(offer["join"]), 20, UI.GREEN, true))
	col.add_child(UI.label("Stay in town: " + _losses_text(offer["stay"]), 20, UI.INK, true))
	var row := UI.hbox(12)
	row.add_child(UI.button("Hire and send" if hiring else "Send them", _accept_help, 220))
	row.add_child(UI.button("Not now", _close_help, 180))
	col.add_child(row)
	_help_panel = UI.overlay(UI.panel(col), 0.35)
	add_child(_help_panel)

func _close_help() -> void:
	if _help_panel:
		_help_panel.queue_free()
		_help_panel = null
	_help_offer = {}

## Buys and moves only what the panel showed, then saves. A second tap or a
## changed town gets nothing.
func _accept_help() -> void:
	if _help_offer.is_empty() or not _helped.is_empty():
		return
	var offer := _help_offer
	_close_help()
	var moved := Town.accept_help(Game.state, offer)
	if not moved.is_empty():
		_helped = moved
		Game.save()
		Game.changed.emit()
	_build_result()

func _losses_text(d: Dictionary) -> String:
	if d.is_empty():
		return "none"
	var parts := []
	for t in d:
		parts.append(Creatures.group_text(t, d[t]))
	return ", ".join(parts)
