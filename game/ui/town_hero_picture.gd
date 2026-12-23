extends Control
## The picture of a level-up choice or a spell on the town's Hero page, drawn
## like a building picture: a spell shows its painting, any other choice shows
## its icon from the level-up card large on a dark ground with a soft glow.
##
## `ribbon` names the level in a band in the top left, as the Built ribbon does.
## `tag` is a gold-edged chip in the top right, such as "Free gain", and a gold
## frame goes with it. `corner` is a small chip in the bottom right, such as
## "3 mana".
##
## A tap emits `tapped`. A press still reaches the scroll behind it, so a swipe
## that starts on a picture scrolls the list and opens nothing.

signal tapped(key: String)

const UpgradeCard := preload("res://ui/upgrade_card.gd")
const SpellPicture := preload("res://ui/spell_picture.gd")
const Tap := preload("res://ui/tap.gd")

## The glow behind an icon: warm for the army, cool for magic.
const ARMY_GLOW := Color(1.0, 0.7, 0.32)
const MAGIC_GLOW := Color(0.5, 0.7, 1.0)

## The upgrade key, such as "attack" or "spell:mend".
var key := ""
var ribbon := ""
var tag := ""
var corner := ""
var _tap := Tap.new()
var _art: Control
var _marks: Control

func _init(k: String = "", w: float = 200.0, h: float = 100.0) -> void:
	key = k
	custom_minimum_size = Vector2(w, h)
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	if k.begins_with("spell:"):
		_art = SpellPicture.new(k.substr(6), true)
		_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		_art = UpgradeCard.picture(k, roundf(h * 0.78))
	if _art != null:
		_art.name = "Art"
		_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_art)
	# The marks sit on a child above the art, as on a building picture.
	_marks = Control.new()
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)

func is_spell() -> bool:
	return key.begins_with("spell:")

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _art != null and not is_spell():
		var s := _art.custom_minimum_size
		_art.size = s
		_art.position = (size - s) * 0.5
	elif what == NOTIFICATION_SCROLL_BEGIN:
		_tap.cancel()

func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area, Color(0.05, 0.06, 0.1))
	if is_spell():
		return
	var tint := ARMY_GLOW if Progression.lane(key) == "army" else MAGIC_GLOW
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.62
	for i in range(6):
		draw_circle(c, r * (1.0 - i * 0.14), Color(tint, 0.05), true, -1.0, true)

func _draw_marks() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var font := get_theme_default_font()
	if tag != "":
		_marks.draw_rect(area.grow(-1.5), UI.GOLD, false, 3.0)
	else:
		_marks.draw_rect(area.grow(-1.0), Color(UI.PANEL_EDGE, 0.8), false, 1.5)
	if ribbon != "":
		var w := font.get_string_size(ribbon, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 18
		var band := Rect2(Vector2(0, 0), Vector2(w, 28))
		_marks.draw_rect(band, Color(0.06, 0.08, 0.14, 0.9))
		_marks.draw_string(font, Vector2(9, 21), ribbon, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.INK)
	if tag != "":
		var px := 17 if size.x >= 200.0 else 16
		var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16
		var chip := Rect2(Vector2(size.x - tw - 4, 4), Vector2(tw, px + 11))
		_marks.draw_rect(chip, Color(0.06, 0.08, 0.14, 0.95))
		_marks.draw_rect(chip, UI.GOLD, false, 2.0)
		_marks.draw_string(font, chip.position + Vector2(8, px + 2), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UI.GOLD)
	if corner != "":
		var cw := font.get_string_size(corner, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 12
		var chip := Rect2(Vector2(size.x - cw - 3, size.y - 25), Vector2(cw, 22))
		_marks.draw_rect(chip, Color(0.04, 0.06, 0.12, 0.88))
		_marks.draw_string(font, chip.position + Vector2(6, 17), corner, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.BLUE)

func _gui_input(e: InputEvent) -> void:
	if _tap.feed(e):
		tapped.emit(key)
