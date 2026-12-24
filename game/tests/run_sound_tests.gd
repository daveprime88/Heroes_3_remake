extends SceneTree
## Runs the sound tests. They wait for real frames, because the audio server
## mixes in real time. From the game folder:
##   Godot --headless --audio-driver Dummy --path . --script res://tests/run_sound_tests.gd
## Exits with code 1 if any test fails. The log must not report leaked
## instances at exit, because every test releases its playbacks.

const SoundExit := preload("res://tests/sound_exit.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := root.get_node_or_null("Game")
	game.save_enabled = false
	var suite = load("res://tests/test_sound.gd").new()
	suite.game = game
	var passed := 0
	var failed := 0
	for m in suite.get_method_list():
		var name: String = m["name"]
		if not name.begins_with("test_"):
			continue
		suite.failures = []
		await suite.call(name)
		if suite.failures.is_empty():
			passed += 1
			print("  ok   test_sound.%s" % name)
		else:
			failed += 1
			print("  FAIL test_sound.%s" % name)
			for f in suite.failures:
				print("       " + f)
	print("%d passed, %d failed" % [passed, failed])
	await SoundExit.release(self)
	quit(1 if failed > 0 else 0)
