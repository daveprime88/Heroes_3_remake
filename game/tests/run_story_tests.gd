extends SceneTree
## Runs the story tests. The flow suite needs a live scene tree and a save on
## disk, so this runner waits one frame and writes to its own save file.
## From the game folder:
##   Godot --headless --path . --script res://tests/run_story_tests.gd
## Exits with code 1 if any test fails.

const SoundExit := preload("res://tests/sound_exit.gd")

const SUITES := ["res://tests/test_story.gd", "res://tests/test_story_flow.gd", "res://tests/test_moment_flow.gd"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := root.get_node_or_null("Game")
	var passed := 0
	var failed := 0
	for path in SUITES:
		var flow: bool = path.ends_with("_flow.gd")
		game.save_enabled = flow
		game.save_path = "user://story_test_save.json"
		var suite = load(path).new()
		suite.game = game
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
	game.delete_save()
	print("%d passed, %d failed" % [passed, failed])
	await SoundExit.release(self)
	quit(1 if failed > 0 else 0)
