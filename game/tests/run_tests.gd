extends SceneTree
## Headless test runner. Run from the game folder:
##   Godot --headless --path . --script res://tests/run_tests.gd
## Exits with code 1 if any test fails.

const SUITES := [
	"res://tests/test_battle.gd",
	"res://tests/test_town.gd",
	"res://tests/test_materials.gd",
	"res://tests/test_progression.gd",
	"res://tests/test_world.gd",
	"res://tests/test_save.gd",
	"res://tests/test_save_files.gd",
	"res://tests/test_playthrough.gd",
	"res://tests/test_balance_rules.gd",
	"res://tests/test_balance_routes.gd",
	"res://tests/test_map_view.gd",
	"res://tests/test_screen_margins.gd",
]

func _initialize() -> void:
	var game := root.get_node_or_null("Game")
	if game:
		game.save_enabled = false
	var passed := 0
	var failed := 0
	for path in SUITES:
		var suite = load(path).new()
		suite.game = game
		for m in suite.get_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			suite.failures = []
			suite.call(name)
			if suite.failures.is_empty():
				passed += 1
				print("  ok   %s.%s" % [path.get_file().get_basename(), name])
			else:
				failed += 1
				print("  FAIL %s.%s" % [path.get_file().get_basename(), name])
				for f in suite.failures:
					print("       " + f)
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
