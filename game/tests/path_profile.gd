extends SceneTree
## Times Game.find_path() on fixed routes and dumps routes for comparison
## between two builds. It changes no save.
##
## Run from the game folder, with HOME pointing at a scratch folder:
##   Godot --headless --audio-driver Dummy --path . --script res://tests/path_profile.gd -- \
##     --mode=time --samples=40
##   Godot ... --script res://tests/path_profile.gd -- --mode=sweep --out=/tmp/routes.jsonl
## --known plans with only what the player has seen, where the build supports it.
##
## `time` prints the median, 90th percentile, minimum and maximum in
## milliseconds for each route. `sweep` writes one JSON line per start and goal
## pair: the path, the cumulative costs and the target id.

const ROUTES := [
	["early", Vector2i(4, 10), Vector2i(6, 7), "start to the Arden candle"],
	["early", Vector2i(4, 10), Vector2i(9, 1), "start to the moth in the fog"],
	["early", Vector2i(4, 10), Vector2i(12, 2), "start to the north gold"],
	["early", Vector2i(4, 10), Vector2i(10, 19), "start to the market, closed by starry fog"],
	["late", Vector2i(4, 10), Vector2i(32, 15), "start to Old Callum"],
	["late", Vector2i(10, 18), Vector2i(21, 2), "market to the mill through the sentries"],
	["late", Vector2i(21, 9), Vector2i(35, 6), "mill post to the breakwater"],
	["late", Vector2i(4, 10), Vector2i(30, 19), "start to the harbour gold"],
]

var game: Node
var known := false

func _initialize() -> void:
	game = root.get_node("Game")
	game.save_enabled = false
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	known = args.has("known")
	if known and not _supports_known():
		print("This build has no --known mode.")
		quit(2)
		return
	if args.get("mode", "time") == "sweep":
		_sweep(args.get("out", "user://routes.jsonl"))
	else:
		_time(int(args.get("samples", "40")))
	quit(0)

func _supports_known() -> bool:
	for m in game.get_method_list():
		if m["name"] == "find_path":
			return m["args"].size() >= 3
	return false

func _find(a: Vector2i, b: Vector2i) -> Dictionary:
	if known:
		return game.find_path(a, b, true)
	return game.find_path(a, b)

## The early state is a new game. The late state has the first two lanterns,
## Bram, the mended bridge, Callum's story and the whole map explored.
func _setup(which: String) -> void:
	game.new_game("guardian", 77)
	game.state["pending_story"] = ""
	if which == "late":
		game.set_flag("moth")
		game.set_flag("lantern1")
		game.set_flag("companion")
		game.set_flag("bridge_mended")
		game.set_flag("ferryman")
		game.state["lanterns"] = 2
		game.state["companion"] = "bram"
		for y in range(0, World.HEIGHT, 4):
			for x in range(0, World.WIDTH, 4):
				game._reveal_around(Vector2i(x, y))

func _time(samples: int) -> void:
	print("route | samples | median ms | p90 ms | min ms | max ms | steps | cost")
	for r in ROUTES:
		_setup(r[0])
		var found: Dictionary = {}
		for i in range(5):
			found = _find(r[1], r[2])
		var ms: Array = []
		for i in range(samples):
			var t0 := Time.get_ticks_usec()
			found = _find(r[1], r[2])
			ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		ms.sort()
		var cost: int = found["costs"].back() if not found["costs"].is_empty() else 0
		print("%s | %d | %.2f | %.2f | %.2f | %.2f | %d | %d" % [r[3], samples, ms[samples / 2],
			ms[int(samples * 0.9)], ms[0], ms[samples - 1], found["path"].size(), cost])

func _sweep(out: String) -> void:
	var f := FileAccess.open(out, FileAccess.WRITE)
	var starts := {"early": [Vector2i(4, 10), Vector2i(8, 3), Vector2i(12, 7)],
		"late": [Vector2i(4, 10), Vector2i(15, 10), Vector2i(21, 9), Vector2i(28, 10)]}
	for which in starts:
		_setup(which)
		for s in starts[which]:
			for y in range(World.HEIGHT):
				for x in range(World.WIDTH):
					if (x + y) % 2 == 1:
						continue
					var found := _find(s, Vector2i(x, y))
					var path: Array = found["path"].map(func(p): return [p.x, p.y])
					f.store_line(JSON.stringify({"state": which, "start": [s.x, s.y], "goal": [x, y],
						"path": path, "costs": found["costs"], "target": found.get("target", {}).get("id", "")}))
	f.close()
	print("Wrote " + out)
