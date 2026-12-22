extends SceneTree
## Plays every imported sound through Godot's dummy audio driver and checks it.
##
## Music must import as looping Ogg Vorbis, last at least 60 s, make sound
## and keep playing past its end. The position wraps to the start, or for an
## ending to its loop_offset at bar 7. Effects must import as non-looping
## WAV, make sound and stop by themselves.
## Exits with status 1 if a check fails. Run it headless, in a scratch
## project made by import_and_check.sh, not in the game checkout.

const DIR := "res://assets/audio/"
const MUSIC := ["title", "map", "town", "battle", "map_2", "map_3", "town_2", "town_3", "battle_2", "battle_3"]
## Endings play an opening once, then loop from a later point.
const ENDINGS := ["beacon", "flotilla"]
const EFFECTS := ["step", "pickup", "turn", "build", "lantern", "melee", "arrow", "spell",
	"defend", "victory", "defeat", "level", "tap"]

var capture := AudioEffectCapture.new()
var failures := 0


func _initialize() -> void:
	capture.buffer_length = 3.0
	AudioServer.add_bus_effect(0, capture)
	_run()


func _check(ok: bool, message: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + message)
	if not ok:
		failures += 1


## Root mean square of the audio the master bus mixed since the last call.
func _captured_rms() -> float:
	var buffer := capture.get_buffer(capture.get_frames_available())
	var total := 0.0
	for frame in buffer:
		total += frame.x * frame.x + frame.y * frame.y
	return sqrt(total / maxf(1.0, buffer.size() * 2.0))


func _run() -> void:
	var player := AudioStreamPlayer.new()
	root.add_child(player)
	await process_frame

	for name in MUSIC + ENDINGS:
		var stream: AudioStream = load(DIR + name + ".ogg")
		_check(stream is AudioStreamOggVorbis, "%s.ogg imports as AudioStreamOggVorbis" % name)
		if not stream is AudioStreamOggVorbis:
			continue
		_check(stream.loop, "%s.ogg has looping on" % name)
		var length := stream.get_length()
		_check(length >= 60.0, "%s.ogg lasts %.2f s" % [name, length])
		var offset: float = stream.loop_offset
		if name in ENDINGS:
			_check(offset > 0.0 and offset < length - 30.0,
				"%s.ogg loops from %.3f s, after its opening" % [name, offset])
		else:
			_check(offset == 0.0, "%s.ogg loops from the start" % name)
		player.stream = stream
		player.play(length - 1.0)
		capture.clear_buffer()
		await create_timer(2.0).timeout
		var position := player.get_playback_position()
		_check(player.playing and position >= offset and position < offset + 1.5,
			"%s.ogg plays across its loop point (position %.2f s after 2 s from 1 s before the end)" % [name, position])
		var rms := _captured_rms()
		_check(rms > 0.002, "%s.ogg makes sound across the loop point (RMS %.4f)" % [name, rms])
		player.stop()

	for name in EFFECTS:
		var stream: AudioStream = load(DIR + name + ".wav")
		_check(stream is AudioStreamWAV, "%s.wav imports as AudioStreamWAV" % name)
		if not stream is AudioStreamWAV:
			continue
		_check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s.wav does not loop" % name)
		var length := stream.get_length()
		player.stream = stream
		capture.clear_buffer()
		player.play()
		await create_timer(minf(length, 1.0)).timeout
		var rms := _captured_rms()
		_check(rms > 0.0005, "%s.wav (%.2f s) makes sound (RMS %.4f)" % [name, length, rms])
		# The dummy driver can mix a little slower than real time, so poll for
		# the end with a generous limit instead of waiting a fixed time.
		var waited := 0.0
		while player.playing and waited < length * 1.5 + 2.0:
			await create_timer(0.1).timeout
			waited += 0.1
		_check(not player.playing, "%s.wav stops by itself (%.1f s after the 1 s check)" % [name, waited])

	print("%d check(s) failed" % failures)
	quit(1 if failures > 0 else 0)
