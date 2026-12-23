extends SceneTree
## Entry point for the Hero page screenshots in `town_hero_shots.gd`. Scripts
## that name the Game and Sound autoloads must load after the autoloads exist,
## so this file loads the runner at start-up instead of preloading it.

func _initialize() -> void:
	root.add_child.call_deferred(load("res://tests/town_hero_shots.gd").new())
