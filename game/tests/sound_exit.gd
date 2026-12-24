extends RefCounted
## Releases all sound before a test runner quits. Under a heavy load the
## engine can need longer than Sound.release() waits to free the last
## playbacks. Quitting then prints "resources still in use at exit", and the
## test script fails the run. A release that runs out of time gets two more
## seconds of frames.

static func release(tree: SceneTree) -> void:
	if await tree.root.get_node("Sound").release():
		return
	var until := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < until:
		await tree.process_frame
