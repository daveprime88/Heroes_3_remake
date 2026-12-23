extends SceneTree
## Entry point for `play_map_shots.gd`. It loads the runner after the Game
## and Sound autoloads exist.

func _initialize() -> void:
	root.add_child.call_deferred(load("res://tests/play_map_shots.gd").new())
