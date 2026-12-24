extends SceneTree
## Plays the title and the chime through the game's actual Settings screen.
## The release checks select Dummy. A local run with --audio-driver CoreAudio
## and -- --native also fails if the engine falls back to silent output.

const SoundExit := preload("res://tests/sound_exit.gd")

var _failures: Array[String] = []
var _sound: Node
var _main: Control
var _panel: Control

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)

func _peak(seconds: float) -> float:
	var peak := -200.0
	var until := Time.get_ticks_msec() + roundi(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
		peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(0, 0))
		peak = maxf(peak, AudioServer.get_bus_peak_volume_right_db(0, 0))
	return peak

func _run() -> void:
	var game := root.get_node("Game")
	game.save_enabled = false
	game.save_path = "user://output_test_save.json"
	_sound = root.get_node("Sound")
	_sound.settings_path = "user://output_test_settings.json"
	_sound.music_volume = _sound.DEFAULT_MUSIC
	_sound.sfx_volume = _sound.DEFAULT_EFFECTS
	_main = load("res://ui/main.gd").new()
	root.add_child(_main)
	_main.show_settings()
	_panel = _main.get_child(-1)
	await process_frame
	print("Output driver %s, %d Hz" % [AudioServer.get_driver_name(), AudioServer.get_mix_rate()])
	if "--native" in OS.get_cmdline_user_args():
		_expect(AudioServer.get_driver_name() != "Dummy", "silent output driver")
	await _test_listening()
	await _test_credits()
	await _test_back()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_sound.settings_path))
	_main.free()
	await SoundExit.release(self)
	for failure in _failures:
		print("  FAIL " + failure)
	print("%d passed, %d failed" % [3 if _failures.is_empty() else 0, _failures.size()])
	quit(0 if _failures.is_empty() else 1)

## Check the mixed samples. A running audio player alone cannot prove the
## user will hear music or that the chime works independently of music.
func _test_listening() -> void:
	var music := await _peak(2.0)
	_panel._music.value = 0.0
	await create_timer(0.28).timeout
	var quiet := await _peak(0.18)
	_panel._chime.pressed.emit()
	var chime := await _peak(1.25)
	print("Master peak in dBFS, title %.1f, muted %.1f, chime %.1f" % [music, quiet, chime])
	_expect(music > -55.0, "title music below threshold")
	_expect(quiet <= -90.0, "music audible at zero")
	_expect(chime > -50.0, "chime missing with music muted")
	_panel._effects.value = 0.0
	_expect(_panel._chime.disabled, "mute must explain why the chime cannot play")
	_panel._reset_sound()
	_expect(not _panel._chime.disabled and is_equal_approx(_sound.music_volume, 0.7) and is_equal_approx(_sound.sfx_volume, 0.8), "reset restores both sliders")
	_expect(await _peak(0.9) > -55.0, "sound did not resume after reset")

## All notices are available offline and fit an ordinary phone screen.
func _test_credits() -> void:
	_panel._show_credits()
	await process_frame
	for section in ["Music", "Typefaces", "Godot", "Libraries"]:
		_expect(_panel._credits_text(section).length() > 1000, section + " notices missing")
	_expect(_panel._credits.get_rect().size == _main.size, "credits escaped the screen")

## Two notifications from one press must close only the innermost panel.
func _test_back() -> void:
	_main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_expect(is_instance_valid(_panel) and _panel._credits == null, "Back skipped two panels")
	await create_timer(0.2).timeout
	_main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_expect(not is_instance_valid(_panel), "the next Back press did not close Settings")
