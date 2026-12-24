extends SceneTree
## Runs the adventure screen tests, which need real frames for layout, input
## and tweens. Run from the game folder:
##   Godot --headless --audio-driver Dummy --path . --script res://tests/run_adventure_tests.gd
## Exits with code 1 if any test fails. It never writes a save.

const SoundExit := preload("res://tests/sound_exit.gd")

const SUITES := [
	"res://tests/test_journey.gd",
	"res://tests/test_adventure_screen.gd",
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := root.get_node_or_null("Game")
	game.save_enabled = false
	game.save_path = "user://adventure_tests_save.json"
	var holder := Control.new()
	# The runner compiles before the autoloads exist, so it loads UI at run time.
	holder.theme = load("res://ui/ui.gd").theme()
	root.add_child(holder)
	var passed := 0
	var failed := 0
	for path in SUITES:
		var suite = load(path).new()
		suite.game = game
		if "tree" in suite:
			suite.tree = self
			suite.holder = holder
		for m in suite.get_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			suite.failures = []
			await suite.call(name)
			if suite.failures.is_empty():
				passed += 1
				print("  ok   %s.%s" % [path.get_file().get_basename(), name])
			else:
				failed += 1
				print("  FAIL %s.%s" % [path.get_file().get_basename(), name])
				for f in suite.failures:
					print("       " + f)
	for c in holder.get_children():
		c.free()
	print("%d passed, %d failed" % [passed, failed])
	await SoundExit.release(self)
	quit(1 if failed > 0 else 0)
