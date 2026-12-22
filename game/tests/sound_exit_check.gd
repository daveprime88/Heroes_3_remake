extends SceneTree
## Plays the battle tune and three effects, then quits at once, as the test
## runners do. With --release it calls Sound.release() first. Read the log:
##   Godot --headless --audio-driver Dummy --path . --script res://tests/sound_exit_check.gd [-- --release]
## Without release, Godot prints "ObjectDB instances were leaked at exit".

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sound := root.get_node("Sound")
	sound.music("battle")
	await create_timer(0.5).timeout
	sound.sfx("melee")
	sound.sfx("defend")
	sound.sfx("victory")
	if "--release" in OS.get_cmdline_user_args():
		var t := Time.get_ticks_msec()
		var ok: bool = await sound.release()
		print("release() returned %s after %d ms" % [ok, Time.get_ticks_msec() - t])
	quit()
