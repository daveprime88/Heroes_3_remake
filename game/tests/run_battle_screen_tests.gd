extends SceneTree
## Runs the battle screen tests, which need a live scene tree. The main runner
## calls its suites before the tree is ready, so this one waits one frame.
## From the game folder:
##   Godot --headless --path . --script res://tests/run_battle_screen_tests.gd
## Exits with code 1 if any test fails.

const SoundExit := preload("res://tests/sound_exit.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := root.get_node_or_null("Game")
	game.save_enabled = false
	# The screen records orders in the game state, so a game must exist.
	game.new_game("guardian", 5)
	var suite = load("res://tests/test_battle_screen.gd").new()
	suite.game = game
	var passed := 0
	var failed := 0
	for m in suite.get_method_list():
		var name: String = m["name"]
		if not name.begins_with("test_"):
			continue
		suite.failures = []
		suite.call(name)
		if suite.failures.is_empty():
			passed += 1
			print("  ok   test_battle_screen.%s" % name)
		else:
			failed += 1
			print("  FAIL test_battle_screen.%s" % name)
			for f in suite.failures:
				print("       " + f)
	print("%d passed, %d failed" % [passed, failed])
	await SoundExit.release(self)
	quit(1 if failed > 0 else 0)
