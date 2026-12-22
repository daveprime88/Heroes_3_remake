extends SceneTree
## Entry point for `adventure_shots.gd`. It loads the runner after the Game
## and Sound autoloads exist.

func _initialize() -> void:
	root.add_child.call_deferred(load("res://tests/adventure_shots.gd").new())
