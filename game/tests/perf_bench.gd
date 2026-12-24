extends Node
## A repeatable measure of the work that each screen does: the map at rest,
## a scroll across the map, a walk, the change of day, each town tab and a
## battle. It prints one table and writes it to `<out>/perf.md`.
##
## It needs a window, because a headless run draws nothing. It keeps the
## project's low processor mode and vsync, so it counts the frames that a
## phone would draw. Run it from a copy of the game folder with a private
## HOME, for example:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/perf_bench_main.gd \
##     -- --out=/abs/folder
## Add --novsync to draw as fast as low processor mode allows, which is closer
## to a 120 Hz phone than a 60 Hz monitor is. Add --tag=name to name the table.
## It never writes a save.
##
## Compare work, not speed, because a Mac is much faster than a phone:
## - drawn/s: frames drawn per second. Each drawn frame costs the GPU a full
##   screen of pixels.
## - redraws/s: canvas items that ran their draw code per second.
## - cpu ms: script and draw time per drawn frame, from the start of the
##   frame to the start of rendering. "worst" is the slowest frame.
## - map redraws/s and map µs: redraws of the map's objects, and the time
##   each took (MapView.draw_usec).
## - calls: draw calls per drawn frame.
## - stale: drawn frames in which the map's objects did not match the
##   ground under them, of the frames in which the view moved.
## - moving gap: milliseconds between two frames that both show the view
##   moving. At 60 Hz a smooth scroll gives 16.7. The count in brackets is
##   the gaps over 25 ms, each a frame that the scroll skipped.

const Adventure := preload("res://ui/adventure.gd")
const TownScreen := preload("res://ui/town_screen.gd")
const BattleScreen := preload("res://ui/battle_screen.gd")
const Tactics := preload("res://tests/balance_tactics.gd")

var out := ""
var tag := ""
var game: Node
var holder: Control
var rows: Array = []
var notes: Array = []

var _on := false
var _frame_start := 0
var _cpu: Array = []
var _calls: Array = []
var _stamps: Array = []
var _move_gaps: Array = []
var _was_moving := false
var _draws := 0
var _map: Control
var _map_draws := 0
var _map_usec := 0
var _map_usec_max := 0
var _drawn_cam := Vector2.ZERO
var _last_cam := Vector2.ZERO
var _moved := 0
var _stale := 0
var _driver: Callable
var _t := 0.0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--tag="):
			tag = arg.substr(6)
		if arg == "--novsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = get_node("/root/Game")
	game.save_enabled = false
	game.save_path = "user://perf_bench_save.json"
	get_tree().process_frame.connect(func(): _frame_start = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_post_draw.connect(_post_draw)
	_run.call_deferred()

func _process(delta: float) -> void:
	if _on:
		_t += delta
		if _driver.is_valid():
			_driver.call(_t, delta)

func _pre_draw() -> void:
	if not _on:
		return
	_cpu.append((Time.get_ticks_usec() - _frame_start) / 1000.0)

func _post_draw() -> void:
	if not _on:
		return
	var now := Time.get_ticks_usec() / 1000.0
	var prev: float = _stamps.back() if not _stamps.is_empty() else now
	_stamps.append(now)
	_calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	# After rendering, the layers are where this frame showed them.
	if _map != null and is_instance_valid(_map):
		var cam: Vector2 = _map.cam
		var shown: Vector2 = _map.call("objects_cam") if _map.has_method("objects_cam") else _drawn_cam
		var moving := cam.distance_to(_last_cam) > 0.5
		if moving:
			_moved += 1
			if _was_moving:
				_move_gaps.append(now - prev)
			if cam.distance_to(shown) > 0.5:
				_stale += 1
		_was_moving = moving
		_last_cam = cam

func _count_draw() -> void:
	_draws += 1

func _count_map_draw() -> void:
	_map_draws += 1
	_map_usec += int(_map.draw_usec)
	_map_usec_max = maxi(_map_usec_max, int(_map.draw_usec))
	_drawn_cam = _map.cam

## Counts the redraws of every canvas item under `root`.
func _watch(root: Node) -> void:
	if root is CanvasItem and not root.draw.is_connected(_count_draw):
		root.draw.connect(_count_draw)
	for c in root.get_children(true):
		_watch(c)

func _unwatch(root: Node) -> void:
	if root is CanvasItem and root.draw.is_connected(_count_draw):
		root.draw.disconnect(_count_draw)
	for c in root.get_children(true):
		_unwatch(c)

## Records a touch now, or moves the last touch `idle_ms` into the past, so
## that ambient motion runs or has settled. Builds without `ui/calm.gd` have
## no settling, and this does nothing there.
func _calm(idle_ms: int) -> void:
	if not ResourceLoader.exists("res://ui/calm.gd"):
		return
	var calm: Script = load("res://ui/calm.gd")
	if idle_ms <= 0:
		calm.touched()
	else:
		calm.pretend_idle(idle_ms)

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

## Measures `screen` for `sec` seconds, or until `until` returns true. The
## `driver` runs every process frame with the time since the start.
func measure(name: String, screen: Node, sec: float, driver := Callable(), until := Callable()) -> void:
	_watch(screen)
	_map = screen.map if screen is Adventure else null
	# The world layer draws the map's objects. Before it existed, the map
	# control drew them itself.
	var drawer: CanvasItem = null
	if _map:
		drawer = _map.get("_world") if _map.get("_world") != null else _map
		drawer.draw.connect(_count_map_draw)
		_drawn_cam = _map.cam
		_last_cam = _map.cam
	_cpu = []
	_calls = []
	_stamps = []
	_move_gaps = []
	_was_moving = false
	_draws = 0
	_map_draws = 0
	_map_usec = 0
	_map_usec_max = 0
	_moved = 0
	_stale = 0
	_t = 0.0
	_driver = driver
	var f0 := Engine.get_frames_drawn()
	var p0 := Engine.get_process_frames()
	var t0 := Time.get_ticks_usec()
	_on = true
	while true:
		await get_tree().process_frame
		var el := (Time.get_ticks_usec() - t0) / 1e6
		if el >= sec or (until.is_valid() and until.call()):
			break
	_on = false
	_driver = Callable()
	var secs := (Time.get_ticks_usec() - t0) / 1e6
	var drawn := Engine.get_frames_drawn() - f0
	var procs := Engine.get_process_frames() - p0
	if drawer and is_instance_valid(drawer):
		drawer.draw.disconnect(_count_map_draw)
	if is_instance_valid(screen):
		_unwatch(screen)
	var gaps: Array = []
	for i in range(1, _stamps.size()):
		gaps.append(_stamps[i] - _stamps[i - 1])
	rows.append({"name": name, "secs": secs, "drawn": drawn, "procs": procs,
		"redraws": _draws, "gap_avg": _avg(gaps), "gap_max": _max(gaps),
		"cpu_avg": _avg(_cpu), "cpu_max": _max(_cpu), "calls": _avg(_calls),
		"map_draws": _map_draws, "map_us": (_map_usec / _map_draws) if _map_draws > 0 else 0,
		"map_us_max": _map_usec_max, "moved": _moved, "stale": _stale,
		"move_avg": _avg(_move_gaps), "move_max": _max(_move_gaps),
		"move_long": _move_gaps.filter(func(g): return g > 25.0).size()})
	print("measured ", name)

func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += float(v)
	return s / a.size()

func _max(a: Array) -> float:
	var m := 0.0
	for v in a:
		m = maxf(m, float(v))
	return m

func _clear() -> void:
	for c in holder.get_children():
		c.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

## A game on day 5 with the first lantern lit, the moth found and most of the
## west and middle of the map explored, so that fog, objects and lit houses
## all show.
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
	game.changed.emit()

## Builds the map screen and returns the milliseconds until it is on screen.
func _open_map() -> Array:
	var t0 := Time.get_ticks_usec()
	var adv: Control = Adventure.new()
	holder.add_child(adv)
	var t1 := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var t2 := Time.get_ticks_usec()
	return [adv, (t1 - t0) / 1000.0, (t2 - t0) / 1000.0]

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	Sound.reduced_motion = false
	await _wait(0.5)
	var win := get_window().size
	notes.append("Window %dx%d pixels, canvas %s, refresh %.0f Hz, vsync %s, low processor mode %s, max_fps %d." % [
		win.x, win.y, str(get_viewport().get_visible_rect().size), DisplayServer.screen_get_refresh_rate(),
		"on" if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else "off",
		"on" if OS.low_processor_usage_mode else "off", Engine.max_fps])

	# The map: built twice, as at the start and after a battle.
	_mid_game()
	var opened: Array = await _open_map()
	var adv: Control = opened[0]
	notes.append("Map build, first time: %.0f ms to add, %.0f ms to the first frame." % [opened[1], opened[2]])
	await _clear()
	opened = await _open_map()
	adv = opened[0]
	notes.append("Map build, second time: %.0f ms to add, %.0f ms to the first frame." % [opened[1], opened[2]])
	adv.map.center_on(adv.map.hero_px, true)
	await _wait(1.5)
	_calm(0)
	await measure("map at rest", adv, 10.0)
	_calm(61000)
	await measure("map at rest, a minute after a touch", adv, 5.0)
	_calm(0)
	# The cost of one full redraw of the map's objects, hero and route, with a
	# redraw forced on every frame, so that the processor runs at the same
	# pace in every build.
	await measure("map, a redraw forced on every frame", adv, 3.0, func(_t: float, _d: float):
		var m: Control = adv.map
		if m.get("_world") != null:
			m._world.queue_redraw()
			m._hero_layer.queue_redraw()
		else:
			m.queue_redraw()
		m._top.queue_redraw())
	Sound.reduced_motion = true
	await _wait(0.5)
	await measure("map at rest, reduced motion", adv, 5.0)
	Sound.reduced_motion = false
	await _wait(0.5)

	# A scroll: eight swipes of 800 pixels in 0.5 s each, four to the east
	# and four back, with a short lift between swipes.
	var map: Control = adv.map
	map.cam = map.clamp_cam(Vector2(-1000, map.cam.y))
	map.mark_dirty()
	await _wait(0.5)
	var mid: Vector2 = map.size / 2.0
	var swipe := {"n": -1, "down": false}
	await measure("map scroll", adv, 5.0, func(t: float, _d: float):
		var n := int(t / 0.6)
		var k := fmod(t, 0.6) / 0.5
		if n > 7:
			return
		var dir := -1.0 if n < 4 else 1.0
		var start := mid + Vector2(400.0 * -dir, 60.0 * (1.0 if n % 2 == 0 else -1.0))
		if n != swipe["n"]:
			swipe["n"] = n
			swipe["down"] = true
			_press(map, start, true)
		if k <= 1.0:
			_move(map, start + Vector2(800.0 * dir * k, -30.0 * k))
		elif swipe["down"]:
			swipe["down"] = false
			_press(map, start + Vector2(800.0 * dir, -30.0), false))
	map.center_on(map.hero_px, true)
	map.mark_dirty()
	await _wait(1.0)

	# A walk of about ten steps.
	var found: Dictionary = game.find_path(game.hero_pos(), Vector2i(13, 13), true)
	if not found["path"].is_empty():
		adv._walk(found["path"], found["costs"], {})
		await measure("hero walk %d steps" % found["path"].size(), adv, 8.0, Callable(), func(): return not map.walking)
	else:
		notes.append("The walk found no path.")
	await _wait(1.0)

	# The change of day, with its report.
	game.state["hero"]["mp"] = 0
	adv._end_day()
	await measure("change of day", adv, 6.0)
	if adv.day_changing():
		adv._day_change.finish()
	await _clear()

	# The town, on each tab at rest.
	_mid_game()
	game.state["town"]["built"]["barracks"] = true
	game.state["town"]["built"]["briar"] = true
	game.state["town"]["built"]["study"] = true
	var ts: Control = TownScreen.new()
	ts.at_town = true
	holder.add_child(ts)
	await _wait(1.0)
	for page in ["buildings", "troops", "steward", "hero"]:
		ts.show_page(page)
		await _wait(1.0)
		_calm(0)
		await measure("town %s at rest" % page, ts, 5.0)
	_calm(61000)
	await measure("town hero, a minute after a touch", ts, 5.0)
	_calm(0)
	await _clear()

	# The town as the game opens it: over the map screen, which stays below.
	_mid_game()
	var under: Control = Adventure.new()
	holder.add_child(under)
	await _wait(0.5)
	var over: Control = TownScreen.new()
	over.set_meta("town", true)
	over.at_town = true
	holder.add_child(over)
	await _wait(1.5)
	_calm(0)
	await measure("town over the map at rest", holder, 5.0)
	await _clear()

	# A battle: the player's turn at rest, then one attack played out.
	game.new_game("guardian", 4242)
	var b: Battle = game.begin_battle("glade_wisps")
	var bs: Control = BattleScreen.new()
	bs.setup(b, "glade_wisps")
	holder.add_child(bs)
	for i in 300:
		if bs._can_act():
			break
		await _wait(0.05)
	await _wait(0.5)
	_calm(0)
	await _wait(2.5)
	await measure("battle at rest", bs, 5.0)
	_calm(61000)
	await measure("battle, a minute after a touch", bs, 5.0)
	_calm(0)
	for i in 3:
		if not bs._can_act():
			break
		var cmd: Dictionary = Tactics._choose(bs.battle, bs.battle.active())
		bs._command(cmd)
		await measure("battle order %d (%s)" % [i + 1, cmd["t"]], bs, 8.0, Callable(), func(): return bs._can_act() or bs.battle.outcome != "")
		await _wait(0.3)
	await _clear()
	_report()
	get_tree().quit()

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

func _report() -> void:
	var lines: Array = []
	lines.append("## Performance %s" % tag)
	lines.append("")
	for n in notes:
		lines.append("- " + n)
	lines.append("")
	lines.append("| Scene | s | drawn/s | redraws/s | gap ms avg/worst | cpu ms avg/worst | map redraws/s | map µs avg/worst | calls | stale | moving gap ms avg/worst (over 25 ms) |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for r in rows:
		var s: float = maxf(r["secs"], 0.001)
		lines.append("| %s | %.1f | %.1f | %.0f | %.1f / %.1f | %.2f / %.2f | %s | %s | %.0f | %s | %s |" % [
			r["name"], s, r["drawn"] / s, r["redraws"] / s, r["gap_avg"], r["gap_max"],
			r["cpu_avg"], r["cpu_max"],
			("%.1f" % (r["map_draws"] / s)) if r["map_draws"] > 0 else "-",
			("%d / %d" % [r["map_us"], r["map_us_max"]]) if r["map_draws"] > 0 else "-",
			r["calls"], ("%d of %d" % [r["stale"], r["moved"]]) if r["moved"] > 0 else "-",
			("%.1f / %.1f (%d)" % [r["move_avg"], r["move_max"], r["move_long"]]) if r["moved"] > 1 else "-"])
	var text := "\n".join(lines)
	print(text)
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		var f := FileAccess.open("%s/perf%s.md" % [out, ("_" + tag) if tag != "" else ""], FileAccess.WRITE)
		f.store_string(text + "\n")
