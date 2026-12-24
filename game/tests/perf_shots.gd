extends Node
## Screenshots of the map, the town and a battle in fixed states, to check
## that a change for speed changes nothing on screen. The map shots use
## reduced motion, so nothing moves and two runs give the same pixels.
##
## It needs a window, because headless runs do not render. Run it from a copy
## of the game folder with a private HOME, once before and once after a
## change:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/perf_shots_main.gd \
##     -- --out=/abs/after --compare=/abs/before
## With --compare, it compares each shot with the shot of the same name in
## that folder, prints the number of pixels that differ and saves a picture
## of the differences as diff_<name>.png. It never writes a save.

const Adventure := preload("res://ui/adventure.gd")
const TownScreen := preload("res://ui/town_screen.gd")
const BattleScreen := preload("res://ui/battle_screen.gd")

var out := "user://perf_shots"
var compare := ""
var tag := ""
var game: Node
var holder: Control
var lines: Array = []

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--compare="):
			compare = arg.substr(10)
	DirAccess.make_dir_recursive_absolute(out)
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://perf_shots_save.json"
	var vs := get_viewport().get_visible_rect().size
	tag = "%dx%d_" % [int(vs.x), int(vs.y)]
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(name: String, wait: float = 0.4) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	var file := "%s%s.png" % [tag, name]
	img.save_png("%s/%s" % [out, file])
	if compare != "":
		_compare(file, img)

## Counts the pixels that differ by more than 8 of 255 in any channel from
## the shot of the same name in the compare folder.
func _compare(file: String, img: Image) -> void:
	var path := "%s/%s" % [compare, file]
	if not FileAccess.file_exists(path):
		lines.append("%s: no earlier shot" % file)
		return
	var old := Image.load_from_file(path)
	if old.get_size() != img.get_size():
		lines.append("%s: size %s, earlier %s" % [file, img.get_size(), old.get_size()])
		return
	old.convert(Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	var diff := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x, y)
			var b := old.get_pixel(x, y)
			if maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)) > 8.0 / 255.0:
				n += 1
				diff.set_pixel(x, y, Color(1, 0, 0))
			else:
				diff.set_pixel(x, y, Color(a.r, a.g, a.b).darkened(0.7))
	diff.save_png("%s/diff_%s" % [out, file])
	lines.append("%s: %d pixels differ" % [file, n])

func _clear() -> void:
	for c in holder.get_children():
		c.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

## The benchmark's game: day 5, the first lantern lit, the moth found and
## most of the west and middle explored.
func _mid_game() -> void:
	game.new_game("guardian", 1234)
	game.state["pending_story"] = ""
	game.state["day"] = 5
	game.state["lanterns"] = 1
	game.state["flags"]["moth"] = true
	game.state["gold"] = 4000
	game.state["hero"]["mp"] = 200
	for y in range(0, World.HEIGHT, 3):
		for x in range(0, 25, 3):
			game._reveal_around(Vector2i(x, y))
	game.state["hero"]["pos"] = [World.START.x, World.START.y]

func _press(map: Control, at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	map._gui_input(e)

func _move(map: Control, at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	map._gui_input(e)

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	Sound.reduced_motion = true

	# The map at the start, in the middle and at the harbour.
	_mid_game()
	var adv: Control = Adventure.new()
	adv.walk_step_time = 0.0
	holder.add_child(adv)
	await get_tree().process_frame
	var map: Control = adv.map
	map.center_on(map.hero_px, true)
	game.changed.emit()
	await shot("map_start", 1.0)
	map.cam = map.cam_for(Vector2i(12, 12))
	map.mark_dirty()
	await shot("map_middle")
	# A drag of 100 pixels, shot at once and again after the map settled.
	var mid: Vector2 = map.size / 2.0
	_press(map, mid, true)
	for i in 10:
		_move(map, mid + Vector2(-10.0 * (i + 1), 0))
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var during := get_tree().root.get_texture().get_image()
	_press(map, mid + Vector2(-100, 0), false)
	await shot("map_after_drag", 0.6)
	_compare_now("map_during_drag", during)
	# A route that needs two days, as after one tap.
	map.cam = map.cam_for(World.START)
	game.state["hero"]["mp"] = 10
	map.preview_to(Vector2i(14, 13))
	map.mark_dirty()
	await shot("map_route")
	game.state["hero"]["mp"] = 200
	map.clear_preview()
	map.cam = map.cam_for(Vector2i(22, 6))
	map.mark_dirty()
	await shot("map_mill")
	await _clear()

	# The town on two tabs.
	_mid_game()
	game.state["town"]["built"]["barracks"] = true
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["study"] = true
	var ts: Control = TownScreen.new()
	ts.at_town = true
	holder.add_child(ts)
	ts.show_page("buildings")
	await shot("town_buildings", 1.4)
	ts.show_page("troops")
	await shot("town_troops", 0.8)
	await _clear()

	# A battle on the player's first turn.
	game.new_game("guardian", 4242)
	var b: Battle = game.begin_battle("glade_wisps")
	var bs: Control = BattleScreen.new()
	bs.setup(b, "glade_wisps")
	holder.add_child(bs)
	for i in 300:
		if bs._can_act():
			break
		await _wait(0.05)
	await shot("battle_first_turn", 0.6)
	await _clear()

	for l in lines:
		print(l)
	get_tree().quit()

## The frame during the drag must match the frame after it, because both show
## the map at the same place.
func _compare_now(name: String, img: Image) -> void:
	var file := "%s%s.png" % [tag, name]
	img.save_png("%s/%s" % [out, file])
	var after := Image.load_from_file("%s/%smap_after_drag.png" % [out, tag])
	img.convert(Image.FORMAT_RGBA8)
	after.convert(Image.FORMAT_RGBA8)
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var a := img.get_pixel(x, y)
			var c := after.get_pixel(x, y)
			if maxf(maxf(absf(a.r - c.r), absf(a.g - c.g)), absf(a.b - c.b)) > 8.0 / 255.0:
				n += 1
	lines.append("%s: %d of every fourth pixel differ from the map after the drag" % [file, n])
	if compare != "":
		_compare(file, img)
