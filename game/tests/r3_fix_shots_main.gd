extends SceneTree
## Entry point for the screenshots in `r3_fix_shots.gd`. Scripts that name
## the Game and Sound autoloads must load after the autoloads exist, so this
## file loads the runner at start-up.

func _initialize() -> void:
	root.add_child.call_deferred(load("res://tests/r3_fix_shots.gd").new())
