extends SceneTree
## Entry point for the choice screenshots in `choice_shots.gd`. Scripts that
## name the Game and Sound autoloads must load after the autoloads exist.

func _initialize() -> void:
	root.add_child.call_deferred(load("res://tests/choice_shots.gd").new())
