extends SceneTree
## Entry point for the benchmark in `perf_bench.gd`. Scripts that name the
## Game and Sound autoloads must load after the autoloads exist, so this file
## loads the runner at start-up instead of preloading it.

func _initialize() -> void:
	root.add_child.call_deferred(load("res://tests/perf_bench.gd").new())
