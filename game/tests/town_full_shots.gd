extends Node
## Renders each tab of the town with an empty garrison, two kinds and four
## kinds in the garrison strip, the Buildings tab scrolled and with an armed
## Build button, the Troops tab before and after a hire and a send, with Keep
## in town at a quarter, with the hero away and with an army of seven groups,
## and saves screenshots. It needs a window. From a copy of the
## game folder, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/town_full_shots_main.gd -- --out=/tmp/town_full
## Add --inset=left,top,right,bottom to shrink the screen the way Android
## safe margins do. It never writes a save.

const TownScreen := preload("res://ui/town_screen.gd")
const GARRISONS := {
	"empty": {},
	"two": {"quay_guard": 12, "briar_scout": 8},
	"four": {"quay_guard": 12, "briar_scout": 8, "hillrunner": 4, "bell_warden": 2},
}

var out := "user://town_full_shots"
var game: Node
var holder: Control
var ts: Control
var tag := ""
var inset := Vector4.ZERO

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--inset="):
			var p := arg.substr(8).split(",")
			inset = Vector4(float(p[0]), float(p[1]), float(p[2]), float(p[3]))
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_node("/root/Sound").reduced_motion = true
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://town_full_shots_save.json"
	var vs := get_viewport().get_visible_rect().size
	tag = "%dx%d" % [int(vs.x), int(vs.y)]
	if inset != Vector4.ZERO:
		tag += "_inset_%s" % ("left" if inset.x > 0 else "right")
	_run.call_deferred()

## Midway through the adventure: three dwellings, recruits ready, two level-up
## choices and a find, with `garrison` waiting in the town.
func _setup(garrison: Dictionary) -> void:
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	game.state["day"] = 9
	game.state["town"]["last_day"] = 9
	game.state["gold"] = 3200
	game.state["lanterns"] = 1
	for k in ["hall", "briar", "stables", "study"]:
		Town.restore(game.state["town"], k)
	game.state["town"]["pool"] = {"quay_guard": 8, "briar_scout": 6, "hillrunner": 4}
	game.state["town"]["garrison"] = garrison.duplicate()
	game.state["hero"]["xp"] = 300
	game.state["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"},
		{"level": 3, "offers": ["spell:haste", "fortune"], "pick": "fortune"}]
	game.state["hero"]["artifacts"] = ["compass"]

func _open(garrison: Dictionary, at_town := true) -> void:
	if ts:
		ts.queue_free()
		await get_tree().process_frame
	_setup(garrison)
	ts = TownScreen.new()
	ts.at_town = at_town
	holder.add_child(ts)

## Waits `wait` seconds and some frames, so the layout is final, and saves
## the picture.
func shot(name: String, wait: float = 0.8) -> void:
	await get_tree().create_timer(wait).timeout
	for i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	var path := "%s/%s_%s.png" % [out, tag, name]
	img.save_png(path)
	print("shot ", path)

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_left = inset.x
	holder.offset_top = inset.y
	holder.offset_right = -inset.z
	holder.offset_bottom = -inset.w
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	add_child(holder)
	for g in GARRISONS:
		await _open(GARRISONS[g])
		for page in ["steward", "buildings", "troops", "hero"]:
			ts.show_page(page)
			await shot("%s_%s" % [g, page])
	await _open(GARRISONS["two"])
	ts.show_page("buildings")
	await shot("buildings_top", 0.6)
	ts._scroll.scroll_vertical = 420
	await shot("buildings_scrolled", 0.6)
	ts._scroll.scroll_vertical = 100000
	await shot("buildings_end", 0.6)
	ts._scroll.scroll_vertical = 0
	await get_tree().process_frame
	var view: Rect2 = ts._scroll.get_global_rect()
	for n in ts._scroll.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with("Build ·") and not b.disabled and view.encloses(b.get_global_rect()):
			b.pressed.emit()
			break
	await shot("buildings_armed", 0.4)
	ts.show_page("troops")
	await shot("troops_before_hire", 0.6)
	ts._hire_some("quay_guard", 4, true)
	await shot("troops_after_hire", 0.6)
	ts._troops_change("keep", "quarter")
	await shot("troops_keep_quarter", 0.8)
	ts._troops_at = -100000
	ts.call_troops()
	await shot("troops_after_send", 0.8)
	# The hero away from Saltmere and the signal posts, with four kinds waiting.
	await _open(GARRISONS["four"], false)
	ts.show_page("troops")
	await shot("troops_away", 0.6)
	ts._scroll.scroll_vertical = 100000
	await shot("troops_away_end", 0.6)
	# An army of seven groups, so the Bell Wardens cannot join.
	await _open(GARRISONS["four"])
	game.state["army"] = [{"type": "quay_guard", "count": 10}, {"type": "briar_scout", "count": 5},
		{"type": "hillrunner", "count": 3}, {"type": "moth_swarm", "count": 6}, {"type": "quay_guard", "count": 4},
		{"type": "briar_scout", "count": 2}, {"type": "hillrunner", "count": 1}]
	ts.show_page("troops")
	await shot("troops_army_full", 0.6)
	ts._scroll.scroll_vertical = 100000
	await shot("troops_army_full_end", 0.6)
	ts._troops_at = -100000
	ts.call_troops()
	ts._scroll.scroll_vertical = 100000
	await shot("troops_army_full_sent", 0.8)
	# The Anchor Forge card, scrolled into view on the Buildings tab.
	ts.show_page("buildings")
	await get_tree().process_frame
	ts._reveal(ts._cards["forge"])
	await shot("buildings_forge", 0.6)
	ts.show_page("hero")
	ts._scroll.scroll_vertical = 100000
	await shot("hero_end", 0.6)
	# The top bar with a fourth counter after the gold and the three
	# materials, the room that add_counter keeps at 1280.
	ts.add_counter(load("res://ui/town_icon.gd").new("hammer", 22), "99", "salt")
	ts.show_page("buildings")
	await shot("header_four_more", 0.6)
	print("town full shots done")
	Sound.release_and_quit()
