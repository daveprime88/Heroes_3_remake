extends SceneTree
## Entry point for the full-page town screenshots in `town_full_shots.gd`.
## Scripts that name the Game and Sound autoloads must load after the
## autoloads exist, so this file loads the runner at start-up.

func _initialize() -> void:
	root.add_child.call_deferred(load("res://tests/town_full_shots.gd").new())
