extends "res://tests/test_case.gd"
## The music and effects mix. Each test makes its own Sound node with a test
## settings file, so the player's real settings.json is never read or written.
## Most tests step the fades by hand with _advance(). The tests that read the
## Master peak meter wait for real frames, because the audio server mixes in
## real time, also with the Dummy driver.

const SoundScript := preload("res://autoload/sound.gd")
const Adventure := preload("res://ui/adventure.gd")
const BattleScreen := preload("res://ui/battle_screen.gd")
const TownScreen := preload("res://ui/town_screen.gd")
const TEST_SETTINGS := "user://test_sound_settings.json"
const STEP := 1.0 / 60.0
const SILENT := -150.0

func _sound() -> Node:
	var s: Node = SoundScript.new()
	s.settings_path = TEST_SETTINGS
	game.get_tree().root.add_child(s)
	return s

## Frees the node only after its playbacks are gone, so the test run itself
## exits clean. Then the real Sound node sets the shared buses back.
func _done(s: Node) -> void:
	check(await s.release(), "release() frees every playback")
	s.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	var real: Node = game.get_tree().root.get_node_or_null("Sound")
	if real:
		real._apply_buses()

func _clean_settings() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))

func _run_for(s: Node, seconds: float, each := Callable()) -> void:
	var t := 0.0
	while t < seconds:
		s._advance(STEP)
		t += STEP
		if each.is_valid():
			each.call()

func _voice(s: Node, name: String):
	for v in s._music + s._stings:
		if v.name == name:
			return v
	return null

func _playing_music(s: Node) -> Array:
	var out := []
	for v in s._music:
		if v.player.playing:
			out.append(v.name)
	return out

func _music_gain_sum(s: Node) -> float:
	var sum := 0.0
	for v in s._music:
		sum += v.gain
	return sum

func _peak() -> float:
	return maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0))

## The loudest Master peak over `seconds` of real frames.
func _max_peak(seconds: float) -> float:
	var tree := game.get_tree()
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	var top := -200.0
	while Time.get_ticks_msec() < until:
		await tree.process_frame
		top = maxf(top, _peak())
	return top

func _wait(seconds: float) -> void:
	await game.get_tree().create_timer(seconds).timeout

## Starting a battle swaps the map tune for the battle tune within 0.8 s. The
## map player lets go of its stream, so the map tune cannot play on beneath
## the fight.
func test_battle_start_fades_map_out_and_battle_in() -> void:
	_clean_settings()
	var s := _sound()
	s.music("map")
	_run_for(s, 1.0)
	eq(_voice(s, "map").gain, 1.0, "map level after its fade-in")
	s.music("battle")
	_run_for(s, 0.3)
	check(absf(_voice(s, "map").gain - 0.5) < 0.03, "map is half way out after 0.3 s")
	_run_for(s, 0.7)
	eq(_voice(s, "map"), null, "map voice after the crossfade")
	eq(_playing_music(s), ["battle"], "music players still playing")
	var b = _voice(s, "battle")
	eq(b.gain, 1.0, "battle level")
	check(absf(b.player.volume_db - SoundScript.MUSIC_TRIM_DB["battle"]) < 0.01, "battle plays at its loudness trim")
	for v in s._music:
		if v != b:
			eq(v.player.stream, null, "an idle music player holds no stream")
	await _done(s)

## Tapping through five screens in half a second never stacks tunes: the
## summed music level stays at or below one track, and the last screen's tune
## is the only one left.
func test_quick_scene_changes_never_stack_tracks() -> void:
	_clean_settings()
	var s := _sound()
	var worst := {"sum": 0.0, "playing": 0}
	var watch := func():
		worst["sum"] = maxf(worst["sum"], _music_gain_sum(s))
		worst["playing"] = maxi(worst["playing"], _playing_music(s).size())
	for name in ["title", "map", "town", "battle", "map"]:
		s.music(name)
		_run_for(s, 0.1, watch)
	_run_for(s, 2.0, watch)
	check(worst["sum"] <= 1.0001, "summed music level stays at one track (got %.3f)" % worst["sum"])
	check(worst["playing"] <= 3, "at most three music players run at once")
	eq(_playing_music(s), ["map"], "music players after the changes settle")
	eq(_voice(s, "map").gain, 1.0, "map level after the changes settle")
	await _done(s)

## Leaving town and coming straight back fades the town tune back up from
## its current level and position. It does not restart from bar one.
func test_back_and_forth_resumes_the_same_tune() -> void:
	_clean_settings()
	var s := _sound()
	s.music("town")
	_run_for(s, 1.0)
	var town = _voice(s, "town")
	s.music("map")
	_run_for(s, 0.2)
	var level: float = town.gain
	s.music("town")
	check(_voice(s, "town") == town, "the same player carries the town tune")
	_run_for(s, STEP)
	check(town.gain > level, "the town tune rises from %.2f, not from silence" % level)
	_run_for(s, 1.0)
	eq(town.gain, 1.0, "town level after it returns")
	await _done(s)

## Screens can call Sound before the autoload is ready, as the main test
## runner does. Those calls do nothing, and they do not raise a script error.
func test_calls_before_ready_do_nothing() -> void:
	var s: Node = SoundScript.new()
	s.music("map")
	s.sfx("tap")
	eq(s._current, "", "current track before ready")
	s.free()

## A player who drags the Music slider during a scene change keeps the level
## they chose. The fade moves only the player's own level, never the slider's
## bus volume.
func test_volume_change_during_fade_is_kept() -> void:
	_clean_settings()
	var s := _sound()
	var bus := AudioServer.get_bus_index(SoundScript.MUSIC_BUS)
	s.music("title")
	_run_for(s, 0.4)
	s.set_music_volume(0.3)
	_run_for(s, 1.0)
	check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.3)) < 0.01, "Music bus keeps the 0.3 setting after the fade")
	check(absf(_voice(s, "title").player.volume_db - SoundScript.MUSIC_TRIM_DB["title"]) < 0.01, "the fade ends at the track trim")
	s.music("map")
	_run_for(s, 0.3)
	s.set_music_volume(0.9)
	_run_for(s, 1.0)
	check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.9)) < 0.01, "Music bus keeps the 0.9 setting after a crossfade")
	eq(s.music_volume, 0.9, "music_volume")
	await _done(s)

## With Music at zero, nothing reaches the speaker, even while one tune fades
## into another. Turning Music up again brings the tune back.
func test_muted_music_is_silent_through_a_transition() -> void:
	_clean_settings()
	var s := _sound()
	s.set_music_volume(0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(SoundScript.MUSIC_BUS)), "Music bus is muted")
	s.music("title")
	await _wait(0.3)
	s.music("battle")
	var top: float = await _max_peak(0.8)
	check(top <= SILENT, "Master peak while muted and crossfading: %.1f dB" % top)
	s.set_music_volume(0.7)
	top = await _max_peak(1.0)
	check(top > -60.0, "Master peak after unmute shows the tune plays: %.1f dB" % top)
	await _done(s)

## With Effects at zero, no effect or sting plays. Muting during a fanfare
## silences it at once.
func test_muted_effects_are_silent() -> void:
	_clean_settings()
	var s := _sound()
	s.set_sfx_volume(0.0)
	s.sfx("melee")
	s.sfx("victory")
	check(s._sfx.all(func(p): return not p.playing), "no effect player starts while muted")
	eq(_voice(s, "victory"), null, "no sting starts while muted")
	var top: float = await _max_peak(0.3)
	check(top <= SILENT, "Master peak with effects muted: %.1f dB" % top)
	s.set_sfx_volume(0.8)
	s.sfx("victory")
	top = await _max_peak(0.4)
	check(top > -60.0, "Master peak during the fanfare: %.1f dB" % top)
	s.set_sfx_volume(0.0)
	await _wait(0.15)
	top = await _max_peak(0.3)
	check(top <= SILENT, "Master peak after muting mid-fanfare: %.1f dB" % top)
	await _done(s)

## The victory and defeat fanfares play alone, as the score requires: the
## battle tune fades out in 0.3 s. Retry still brings the battle tune back.
func test_result_sting_fades_battle_music_out() -> void:
	_clean_settings()
	var s := _sound()
	for sting in ["victory", "defeat"]:
		s.music("battle")
		_run_for(s, 1.0)
		s.sfx(sting)
		check(_voice(s, sting) != null, "%s sting plays" % sting)
		_run_for(s, SoundScript.STING_STOP_FADE + 0.05)
		eq(_voice(s, "battle"), null, "battle tune after the %s sting starts" % sting)
		eq(s._current, "", "no current track after %s" % sting)
		s.music("battle")
		check(_voice(s, "battle") != null, "retry after %s starts the battle tune again" % sting)
		_run_for(s, 1.0)
	await _done(s)

## Tapping past the result panel starts the map tune at once. The fanfare
## steps aside in 0.35 s, the fanfare and the map tune never sum above one
## track's level, and the battle tune still ends 0.3 s after the fanfare starts.
func test_quick_dismiss_hands_over_to_the_map() -> void:
	_clean_settings()
	var s := _sound()
	s.music("battle")
	_run_for(s, 1.0)
	var battle = _voice(s, "battle")
	s.sfx("victory")
	_run_for(s, 0.1)
	s.music("map")
	var sting = _voice(s, "victory")
	var map = _voice(s, "map")
	eq(sting.target, 0.0, "the fanfare fades when the map tune is asked for")
	var worst := [0.0]
	_run_for(s, 0.2 + 0.01)
	eq(battle.name, "", "battle tune 0.3 s after the fanfare starts")
	_run_for(s, 1.0, func():
		var g: float = sting.gain if sting.name == "victory" else 0.0
		worst[0] = maxf(worst[0], g + map.gain))
	eq(_voice(s, "victory"), null, "fanfare after the hand-over")
	eq(_voice(s, "map").gain, 1.0, "map level after the hand-over")
	check(worst[0] <= 1.0001, "fanfare plus music stays at one track's level (got %.3f)" % worst[0])
	await _done(s)

## The level-up and lantern stings duck the tune by about 9 dB while they
## ring, and the tune comes back to full level after them. The call order in
## main._after_battle, music("map") then sfx("lantern"), ducks as well.
func test_level_sting_ducks_and_restores() -> void:
	_clean_settings()
	var s := _sound()
	var trim: float = SoundScript.MUSIC_TRIM_DB["map"]
	for sting in ["level", "lantern"]:
		s.music("map")
		_run_for(s, 1.0)
		s.sfx(sting)
		_run_for(s, SoundScript.DUCK_ATTACK + 0.02)
		var map = _voice(s, "map")
		eq(s._duck, SoundScript.DUCK_GAIN, "duck under %s" % sting)
		check(absf(map.player.volume_db - (trim + linear_to_db(SoundScript.DUCK_GAIN))) < 0.05, "map is about 9 dB down under %s" % sting)
		eq(map.gain, 1.0, "the map tune keeps playing under %s" % sting)
		_voice(s, sting).player.stop() # the sting ends
		_run_for(s, SoundScript.DUCK_RELEASE + 0.02)
		eq(s._duck, 1.0, "duck after %s ends" % sting)
		check(absf(map.player.volume_db - trim) < 0.01, "map is back at its trim after %s" % sting)
	await _done(s)

## When Android puts the app in the background, the tune holds its place and
## goes quiet. On return it plays on at the same level, and a fade that was
## under way neither jumps nor restarts.
func test_pause_and_resume_keep_level_and_place() -> void:
	_clean_settings()
	var s := _sound()
	s.music("town")
	_run_for(s, 1.0)
	await _wait(0.4)
	var town = _voice(s, "town")
	var db: float = town.player.volume_db
	s.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _wait(0.1)
	var pos: float = town.player.get_playback_position()
	check(town.player.stream_paused, "the town player is paused")
	var top: float = await _max_peak(0.4)
	check(top <= SILENT, "Master peak while paused: %.1f dB" % top)
	check(absf(town.player.get_playback_position() - pos) < 0.02, "the tune holds its place while paused")
	s.sfx("tap")
	check(s._sfx.all(func(p): return not p.playing), "no effect starts while paused")
	s.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _wait(0.4)
	check(not town.player.stream_paused, "the town player resumes")
	eq(town.player.volume_db, db, "level after resume")
	check(town.player.get_playback_position() > pos + 0.1, "the tune plays on from %.2f s" % pos)
	# A fade under way holds still while paused.
	s.music("battle")
	_run_for(s, 0.3)
	var b = _voice(s, "battle")
	var g: float = b.gain
	s.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_run_for(s, 1.0)
	eq(b.gain, g, "a fade does not move while paused")
	s.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_run_for(s, 1.0)
	eq(b.gain, 1.0, "the fade finishes after resume")
	await _done(s)

func _with_settings(text: String) -> Node:
	var f := FileAccess.open(TEST_SETTINGS, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	return _sound()

## A hand-edited or damaged settings file never gives a volume above full,
## below zero, or not a number. Each bad value falls back to its default, so
## the game always starts with working sound.
func test_invalid_preferences_fall_back_or_clamp() -> void:
	var s := _with_settings('{"music": 7, "sfx": -2, "reduced_motion": true, "fast_battles": 1}')
	eq(s.music_volume, 1.0, "music 7 clamps to")
	eq(s.sfx_volume, 0.0, "sfx -2 clamps to")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(SoundScript.EFFECTS_BUS)), "Effects bus is muted at 0")
	eq(s.reduced_motion, true, "reduced_motion true")
	eq(s.fast_battles, true, "fast_battles 1")
	await _done(s)
	s = _with_settings('{"music": "loud", "sfx": null, "reduced_motion": "yes", "fast_battles": [1]}')
	eq(s.music_volume, 0.7, "music \"loud\" falls back to")
	eq(s.sfx_volume, 0.8, "sfx null falls back to")
	eq(s.reduced_motion, false, "reduced_motion \"yes\" falls back to")
	eq(s.fast_battles, false, "fast_battles [1] falls back to")
	await _done(s)
	for text in ["not json {", "[0.2, 0.3]", '{"music": {"level": 1}}', ""]:
		s = _with_settings(text)
		eq(s.music_volume, 0.7, "music from %s" % text)
		eq(s.sfx_volume, 0.8, "sfx from %s" % text)
		await _done(s)
	_clean_settings()
	s = _sound()
	s.set_music_volume(NAN)
	eq(s.music_volume, 0.7, "set_music_volume(NAN) keeps")
	s.set_music_volume(INF)
	eq(s.music_volume, 0.7, "set_music_volume(INF) keeps")
	s.set_sfx_volume(1.5)
	eq(s.sfx_volume, 1.0, "set_sfx_volume(1.5) clamps to")
	s.set_music_volume(0.25)
	s.reduced_motion = true
	s.save_settings()
	s.free()
	s = _sound()
	eq(s.music_volume, 0.25, "music after save and load")
	eq(s.sfx_volume, 1.0, "sfx after save and load")
	eq(s.reduced_motion, true, "reduced_motion after save and load")
	check(not FileAccess.file_exists(TEST_SETTINGS + ".tmp"), "no temporary settings file is left")
	await _done(s)

## In a busy fight the newest hit always sounds, because it takes the player
## that started first. A double call within 35 ms plays once, so hits do not
## stack into a louder sound.
func test_busy_effects_take_the_oldest_player() -> void:
	_clean_settings()
	var s := _sound()
	for name in ["build", "pickup", "turn", "spell", "melee", "arrow"]:
		s.sfx(name)
	s.sfx("defend")
	eq(s._sfx[0].stream, load("res://assets/audio/defend.wav"), "the seventh effect takes the first player")
	check(s._sfx.all(func(p): return p.playing), "all six effect players play")
	for p in s._sfx:
		p.stop()
	s.sfx("tap")
	s.sfx("tap")
	eq(s._sfx.filter(func(p): return p.playing).size(), 1, "players for two taps within 35 ms")
	await _done(s)

## Plays of `name` called every `every_ms` for `for_ms`. Returns the times of
## the calls that played.
func _plays(s: Node, name: String, every_ms: int, for_ms: int, jitter := 0.0) -> Array:
	var out := []
	for t in range(10000, 10000 + for_ms, every_ms):
		s._sfx_at(name, jitter, t)
		if int(s._last_sfx.get(name, -1)) == t:
			out.append(t)
	return out

## A map walk asks for a step on every tile, ten a second. The player hears
## at most four footsteps a second. Enemy turns in a fast battle thin out the
## same way.
func test_a_fast_walk_plays_at_most_four_steps_a_second() -> void:
	_clean_settings()
	var s := _sound()
	for name in ["step", "turn"]:
		var played := _plays(s, name, 100, 2000, 0.15)
		check(played.size() <= 8, "%s plays %d times in 2 s of calls every 100 ms" % [name, played.size()])
		check(played.size() >= 6, "%s still plays during the run: %d times" % [name, played.size()])
		for i in range(1, played.size()):
			check(played[i] - played[i - 1] >= 250, "%s plays are 250 ms or more apart" % name)
	await _done(s)

## Quick presses each confirm with a tap, up to eight a second. A tap that
## follows another within a quarter second plays at least 3 dB quieter.
func test_quick_taps_thin_out_and_soften() -> void:
	_clean_settings()
	var s := _sound()
	var played := _plays(s, "tap", 50, 1000)
	check(played.size() <= 8, "taps in 1 s of presses every 50 ms: %d" % played.size())
	check(played.size() >= 5, "most quick presses still tap: %d" % played.size())
	for p in s._sfx:
		p.stop()
	s._sfx_at("tap", 0.0, 20000)
	var first: float = s._sfx.filter(func(p): return p.playing)[0].volume_db
	for p in s._sfx:
		p.stop()
	s._sfx_at("tap", 0.0, 20150)
	var second: float = s._sfx.filter(func(p): return p.playing)[0].volume_db
	check(second <= SoundScript.EFFECT_TRIM_DB - 3.0 + 0.01, "a quick second tap plays at %.1f dB" % second)
	check(first >= SoundScript.EFFECT_TRIM_DB - 1.51, "a lone tap plays at %.1f dB" % first)
	await _done(s)

## Repeated footsteps and taps differ a little in pitch and level, so a run
## of them never sounds like one sample on a loop. Every effect stays at or
## under its trim.
func test_repeats_vary_in_pitch_and_level() -> void:
	_clean_settings()
	var s := _sound()
	for name in ["step", "tap"]:
		var pitches := {}
		var levels := {}
		for i in range(12):
			for p in s._sfx:
				p.stop()
			s._sfx_at(name, 0.0, 30000 + i * 1000)
			var p: AudioStreamPlayer = s._sfx.filter(func(q): return q.playing)[0]
			pitches[snappedf(p.pitch_scale, 0.001)] = true
			levels[snappedf(p.volume_db, 0.01)] = true
			check(p.volume_db <= SoundScript.EFFECT_TRIM_DB + 0.001, "%s at or under its trim" % name)
			check(absf(p.pitch_scale - 1.0) <= 0.06 + 0.001, "%s pitch within 6%%" % name)
		check(pitches.size() > 3, "%s pitches differ: %d of 12" % [name, pitches.size()])
		check(levels.size() > 3, "%s levels differ: %d of 12" % [name, levels.size()])
	await _done(s)

## Effects and stings sit 0.8 times their amplitude under the trims that
## leave headroom over the score, whatever the Effects slider says.
func test_effects_and_stings_sit_under_the_score() -> void:
	eq(snappedf(db_to_linear(SoundScript.QUIETER_DB), 0.01), 0.8, "amplitude of the quieter trim")
	check(SoundScript.EFFECT_TRIM_DB <= -4.9, "effect trim %.2f dB" % SoundScript.EFFECT_TRIM_DB)
	for sting in SoundScript.STING_TRIM_DB:
		check(SoundScript.STING_TRIM_DB[sting] <= -3.9, "%s trim %.2f dB" % [sting, SoundScript.STING_TRIM_DB[sting]])
	_clean_settings()
	var s := _sound()
	s._sfx_at("melee", 0.0, 40000)
	var p: AudioStreamPlayer = s._sfx.filter(func(q): return q.playing)[0]
	check(absf(p.volume_db - SoundScript.EFFECT_TRIM_DB) < 0.01, "melee plays at the effect trim")
	await _done(s)

## Every sound at full volume at once stays under the Master limiter's
## -1 dBFS ceiling, so the phone speaker never gets a clipped peak.
func test_full_volume_burst_stays_under_the_ceiling() -> void:
	_clean_settings()
	var s := _sound()
	check(AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter, "Master ends in a hard limiter")
	s.set_music_volume(1.0)
	s.set_sfx_volume(1.0)
	s.music("battle")
	_run_for(s, 1.0)
	for name in ["melee", "arrow", "spell", "defend", "pickup", "build", "victory"]:
		s.sfx(name)
	var top: float = await _max_peak(1.2)
	check(top <= SoundScript.LIMITER_CEILING_DB + 0.1, "Master peak at full volume: %.2f dBFS" % top)
	check(top > -30.0, "the burst was measured: %.2f dBFS" % top)
	await _done(s)

## The game can call release() just before quit() and exit without the
## engine's leaked-playback report. The wait stays under half a second, and
## no sound can start again afterwards.
func test_release_frees_every_playback_quickly() -> void:
	_clean_settings()
	var s := _sound()
	s.music("battle")
	s.sfx("melee")
	s.sfx("pickup")
	s.sfx("victory")
	await _wait(0.2)
	var refs := []
	for p in s._all_players():
		if p.has_stream_playback():
			refs.append(weakref(p.get_stream_playback()))
	check(refs.size() >= 3, "playbacks exist before release (%d)" % refs.size())
	var t0 := Time.get_ticks_msec()
	var ok: bool = await s.release()
	var ms := Time.get_ticks_msec() - t0
	check(ok, "release() reports success")
	check(ms < SoundScript.RELEASE_TIMEOUT_MS, "release() took %d ms" % ms)
	check(refs.all(func(r): return r.get_ref() == null), "every playback is freed")
	s.music("map")
	s.sfx("tap")
	check(s._all_players().all(func(p): return not p.playing), "no sound starts after release()")
	print("       release() freed %d playbacks in %d ms" % [refs.size(), ms])
	await _done(s)

## Continuing to the final painting keeps the same playback, so the opening
## fanfare plays once and the quieter passage loops while the player lingers.
func test_homecoming_keeps_the_reprise_under_the_painting() -> void:
	_clean_settings()
	var s := _sound()
	for track in ["beacon", "flotilla"]:
		s.music(track)
		_run_for(s, 1.0)
		var voice = _voice(s, track)
		check(voice != null, track + " playing")
		if voice == null:
			continue
		var stream: AudioStreamOggVorbis = voice.player.stream
		check(stream.loop and absf(stream.loop_offset - 21.977347) < 0.001, "repeat from the first bar of the reprise")
		var playing: WeakRef = weakref(voice.player.get_stream_playback())
		s.music(track)
		eq(playing.get_ref(), voice.player.get_stream_playback(), "same player on the last page")
	await _done(s)

func _at(x: int, y := 10, day := 1) -> Dictionary:
	return {"hero": {"pos": [x, y]}, "day": day}

## Each town visit plays one of the three town tracks, never the one of the
## visit before. Over 200 seeded visits each track plays.
func test_town_visits_never_repeat_a_track() -> void:
	_clean_settings()
	var s := _sound()
	s.seed_shuffle(11)
	var last := ""
	var seen := {}
	var repeats := 0
	for visit in range(200):
		s.music_for("town", _at(2))
		check(s._current in SoundScript.TRACKS["town"], "visit %d plays a town track: %s" % [visit, s._current])
		if s._current == last:
			repeats += 1
		last = s._current
		seen[last] = true
		_run_for(s, 0.1)
		s.music_for("map", _at(4))
		_run_for(s, 0.1)
	eq(repeats, 0, "visits that repeat the track of the visit before")
	eq(seen.size(), 3, "town tracks heard over 200 visits")
	await _done(s)

## Each crossing into a new area of the map crossfades to another map track.
## Over 200 seeded crossings the track always changes, and each area hears
## each of the three tracks.
func test_map_crossings_always_change_the_track() -> void:
	_clean_settings()
	var s := _sound()
	s.seed_shuffle(23)
	s.music_for("map", _at(4))
	var walk := [16, 28, 16, 4]
	var heard := {0: {}, 1: {}, 2: {}}
	var same := 0
	for crossing in range(200):
		var before: String = s._current
		s.map_step(_at(walk[crossing % walk.size()]))
		if s._current == before:
			same += 1
		heard[s._map_area][s._current] = true
		_run_for(s, 0.05)
	eq(same, 0, "crossings that keep the track")
	for area in heard:
		eq(heard[area].size(), 3, "map tracks heard in area %d" % area)
	await _done(s)

## Back on the map in the same area after the town, a battle, a story scene or
## a menu, the map track plays on. Back in another area, another track plays.
func test_a_return_to_the_same_area_keeps_the_map_track() -> void:
	_clean_settings()
	var s := _sound()
	s.seed_shuffle(5)
	for start in range(20):
		s.music_for("map", _at(4))
		var track: String = s._current
		s.music_for("town", _at(4))
		s.music_for("map", _at(4))
		eq(s._current, track, "the map track after the town")
		s.music_for("battle", {})
		_run_for(s, 0.5)
		s._sfx_at("victory", 0.0, 200000 + start * 1000)
		_run_for(s, 0.5)
		s.music_for("map", _at(5))
		eq(s._current, track, "the map track after a won battle")
		# A story scene and the in-game menu keep the map music, and the
		# adventure screen asks again when it is built.
		s.music_for("map", _at(5))
		eq(s._current, track, "the map track after a story scene or a menu")
		s.music_for("town", _at(5))
		s.music_for("map", _at(16))
		check(s._current != track, "the town closes on the far side of the river: %s after %s" % [s._current, track])
		s.music_for("map", _at(4))
		_run_for(s, SoundScript.AREA_FADE + 0.1)
	await _done(s)

## Each battle plays one of the three battle tracks, never the one of the
## battle before, whatever its field. Over 200 seeded battles each track plays.
func test_battles_never_repeat_a_track() -> void:
	_clean_settings()
	var s := _sound()
	s.seed_shuffle(31)
	s.music_for("map", _at(4))
	var last := ""
	var seen := {}
	var repeats := 0
	for fight in range(200):
		s.music_for("battle", {})
		if s._current == last:
			repeats += 1
		last = s._current
		seen[last] = true
		_run_for(s, 0.1)
		# The fights end in each way the game has: a win, a loss with a retry,
		# a loss that goes back to the map, and a retry with Effects at zero,
		# where no defeat sting stops the battle track.
		match fight % 4:
			0:
				s._sfx_at("victory", 0.0, 300000 + fight * 1000)
				s.music_for("map", _at(4))
			1:
				s._sfx_at("defeat", 0.0, 300000 + fight * 1000)
			2:
				s.music_for("map", _at(4))
		_run_for(s, 0.1)
	eq(repeats, 0, "battles that repeat the track of the battle before")
	eq(seen.size(), 3, "battle tracks heard over 200 battles")
	await _done(s)

## A battle with a fixed track plays it, also straight after the same track,
## and the next shuffled battle avoids it. A name that is no battle track is
## ignored. Every lantern on the map has a fixed track that exists.
func test_a_lantern_battle_keeps_its_track() -> void:
	_clean_settings()
	var s := _sound()
	s.seed_shuffle(5)
	for turn in range(20):
		s.music_for("battle", {}, "battle_3")
		eq(s._current, "battle_3", "the fixed track plays")
		_run_for(s, 0.1)
		s.music_for("battle", {})
		check(s._current != "battle_3", "the next shuffled battle plays another track: %s" % s._current)
		_run_for(s, 0.1)
	s.music_for("battle", {}, "town")
	check(s._current in SoundScript.TRACKS["battle"], "a fixed name outside the battle tracks is ignored: %s" % s._current)
	var lanterns := 0
	for o in World.OBJECTS:
		if o.get("type", "") == "lantern":
			lanterns += 1
			check(SoundScript.LANTERN_BATTLE_TRACKS.get(o["id"], "") in SoundScript.TRACKS["battle"],
				"%s has a battle track" % o["id"])
	eq(lanterns, SoundScript.LANTERN_BATTLE_TRACKS.size(), "lanterns on the map")
	await _done(s)

## A new adventure and Continue start on any of the three map tracks. The
## same seed gives the same pick, so a test never depends on chance.
func test_a_new_game_picks_its_first_map_track_at_random() -> void:
	_clean_settings()
	var s := _sound()
	var seen := {}
	var picks := []
	for value in range(30):
		s.music("title")
		s.seed_shuffle(value)
		s.music_for("map", _at(4))
		seen[s._current] = true
		picks.append(s._current)
	eq(seen.size(), 3, "first map tracks over 30 new games")
	for value in range(30):
		s.music("title")
		s.seed_shuffle(value)
		s.music_for("map", _at(4))
		eq(s._current, picks[value], "the first map track again with seed %d" % value)
	await _done(s)

## The shuffle draws only from its own random source. A battle plays and
## replays from its saved seed with the same events while the shuffle picks
## tracks around it, and the engine's global random numbers do not move.
func test_a_battle_replays_the_same_with_the_shuffle_on() -> void:
	var real := _quiet_real()
	real.seed_shuffle(7)
	game.new_game("guardian", 21)
	game.state["pending_story"] = ""
	var id := "glade_wisps"
	var plain := Battle.new()
	plain.setup(game.battle_setup(id))
	plain.start()
	plain.apply({"t": "auto"})
	check(plain.outcome != "", "the plain battle ends")
	var shuffle := func():
		for i in range(50):
			real.music_for("map", game.state)
			real.music_for("battle", game.state)
			real.music_for("town", game.state)
	seed(99)
	var want := randi()
	seed(99)
	shuffle.call()
	eq(randi(), want, "the next global random number after 150 picks")
	randomize()
	var b: Battle = game.begin_battle(id)
	shuffle.call()
	b.apply({"t": "auto"})
	game.record_command({"t": "auto"})
	shuffle.call()
	eq(JSON.stringify(Game._to_json(b.events)), JSON.stringify(Game._to_json(plain.events)), "events with the shuffle on")
	eq(b.rng.state, plain.rng.state, "battle random state with the shuffle on")
	var r: Battle = game.resume_battle()
	shuffle.call()
	eq(JSON.stringify(Game._to_json(r.events)), JSON.stringify(Game._to_json(plain.events)), "events of the replay from the saved seed")
	eq(r.outcome, plain.outcome, "outcome of the replay")
	game.state["battle"] = {}
	_quiet_real()

## The area borders sit on the river and the cliffs of the map. Only the
## bridge, the marsh and the tide road cross them, so the hero can change area
## only at a crossing.
func test_area_borders_follow_the_river_and_the_cliffs() -> void:
	var walls := {SoundScript.AREA_BORDERS[0]: "~bm", SoundScript.AREA_BORDERS[1]: "~^w"}
	for x in walls:
		var open := []
		for y in range(World.HEIGHT):
			var t := World.tile(Vector2i(x, y))
			check(t in walls[x], "tile '%s' at %d,%d on the border" % [t, x, y])
			if t in "bmw":
				open.append(y)
		check(not open.is_empty(), "the border at column %d has a crossing" % x)
	# A place to visit sits clear of a border, so its track is never in doubt.
	for o in World.OBJECTS:
		if o["type"] == "bridge":
			continue
		var x: int = o["pos"].x
		for b in SoundScript.AREA_BORDERS:
			check(absi(x - b) >= SoundScript.AREA_MARGIN, "%s lies outside the border margin" % o["id"])

## Each place lies in its planned area, so the music changes between the
## places on either side of the river and of the cliffs. The far end of each
## crossing is in the new area.
func test_each_place_lies_in_its_area() -> void:
	var areas := {
		"town": 0, "candle_steps": 0, "glade_wisps": 0, "lantern_market": 0, "bram": 0,
		"bridge_sentries": 1, "lantern_mill": 1, "mine_salt": 1, "moth_guard": 1,
		"harbour_storm": 2, "ferryman": 2, "lantern_breakwater": 2, "scholar_harbour": 2,
	}
	for id in areas:
		var p: Vector2i = World.object_by_id(id)["pos"]
		eq(SoundScript.map_area(p.x), areas[id], "area of %s" % id)
	eq(SoundScript.map_area(15, 0), 1, "area of the east tile of the marsh and the bridge")
	eq(SoundScript.map_area(25, 1), 2, "area of the east tile of the tide road")

## A step back and forth at a crossing keeps the track. The hero changes area
## only one column past the border, and changes back only one column before it.
func test_border_margin_stops_a_flip_on_one_step() -> void:
	for border in SoundScript.AREA_BORDERS:
		var west: int = SoundScript.AREA_BORDERS.find(border)
		var area := -1
		var seen := []
		for x in [border - 1, border, border - 1, border, border + 1, border, border + 1, border, border - 1]:
			area = SoundScript.map_area(x, area)
			seen.append(area)
		eq(seen, [west, west, west, west, west + 1, west + 1, west + 1, west + 1, west], "areas on a walk over column %d" % border)
	eq(SoundScript.map_area(14, -1), 1, "a border column without a last area counts as east")
	eq(SoundScript.map_area(30, 0), 2, "a jump across both borders lands in the harbour")
	_clean_settings()
	var s := _sound()
	s.seed_shuffle(3)
	s.music_for("map", _at(13))
	_run_for(s, 1.0)
	var first: String = s._current
	var playback: WeakRef = weakref(_voice(s, first).player.get_stream_playback())
	for x in [14, 13, 14, 13]:
		s.music_for("map", _at(x))
		_run_for(s, 0.2)
	eq(s._current, first, "track after steps back and forth on the bridge")
	eq(playback.get_ref(), _voice(s, first).player.get_stream_playback(), "the map track never restarts")
	eq(_playing_music(s), [first], "no other map track starts")
	await _done(s)

## Walking over the bridge crossfades from one map track to another over
## AREA_FADE seconds. Walking back crossfades again.
func test_area_change_crossfades() -> void:
	_clean_settings()
	var s := _sound()
	s.set_next_pick("map", "map")
	s.music_for("map", _at(12))
	_run_for(s, 1.0)
	var first = _voice(s, "map")
	s.set_next_pick("map", "map_2")
	for x in [13, 14, 15]:
		s.music_for("map", _at(x))
	eq(s._current, "map_2", "track one column past the river")
	var second = _voice(s, "map_2")
	check(second != null, "map_2 starts")
	_run_for(s, 0.8)
	check(first.gain > 0.5 and first.gain < 1.0, "map fades out slowly, at %.2f after 0.8 s" % first.gain)
	check(second.gain > 0.0 and second.gain < 0.5, "map_2 fades in slowly, at %.2f after 0.8 s" % second.gain)
	_run_for(s, SoundScript.AREA_FADE)
	eq(_playing_music(s), ["map_2"], "music players after the crossfade")
	eq(second.gain, 1.0, "map_2 level after the crossfade")
	check(absf(second.player.volume_db - SoundScript.MUSIC_TRIM_DB["map"]) < 0.01, "map_2 plays at the map trim")
	s.set_next_pick("map", "map")
	s.music_for("map", _at(12))
	eq(s._current, "map", "track back over the river")
	_run_for(s, SoundScript.AREA_FADE + 0.1)
	eq(_playing_music(s), ["map"], "music players after walking back")
	await _done(s)

## An area change keeps the summed power of the two tunes at one track's, so
## the level neither dips nor swells. Half way, each tune is 3 dB down.
func test_area_change_keeps_the_power_steady() -> void:
	_clean_settings()
	var s := _sound()
	var trim: float = SoundScript.MUSIC_TRIM_DB["map"]
	s.set_next_pick("map", "map")
	s.music_for("map", _at(12))
	_run_for(s, 1.0)
	s.set_next_pick("map", "map_2")
	s.music_for("map", _at(15))
	var worst := [0.0]
	var power := func() -> float:
		var sum := 0.0
		for v in s._music:
			if v.name != "":
				sum += pow(db_to_linear(v.player.volume_db - trim), 2.0)
		return sum
	_run_for(s, SoundScript.AREA_FADE / 2.0, func(): worst[0] = maxf(worst[0], absf(power.call() - 1.0)))
	for name in ["map", "map_2"]:
		check(absf(_voice(s, name).player.volume_db - (trim - 3.01)) < 0.2, "%s at %.2f dB half way" % [name, _voice(s, name).player.volume_db])
	_run_for(s, SoundScript.AREA_FADE, func(): worst[0] = maxf(worst[0], absf(power.call() - 1.0)))
	check(worst[0] < 0.03, "summed power stays within 3%% of one track (worst %.3f)" % worst[0])
	# A screen change after the walk fades as before, in 0.8 s.
	s.music("town")
	_run_for(s, SoundScript.FADE_IN + 0.05)
	eq(_playing_music(s), ["town"], "music players 0.85 s after the town opens")
	await _done(s)

## A walk that crosses both borders within one area fade starts a second
## crossfade while the first still runs. The summed power of all the tunes
## still stays at one track's, at a normal walk and at a reduced-motion walk.
## Walking back and forth over one border keeps it there too.
func test_two_area_changes_in_one_fade_keep_the_power_steady() -> void:
	var trim: float = SoundScript.MUSIC_TRIM_DB["map"]
	for walk in [[0.1, range(3, 33)], [0.05, range(3, 33)], [0.6, [16, 12, 16, 12, 16, 12]]]:
		_clean_settings()
		var s := _sound()
		s.seed_shuffle(walk[1].size() + int(walk[0] * 100.0))
		s.music_for("map", _at(walk[1][0]))
		_run_for(s, 1.0)
		var worst := [0.0]
		var check_power := func():
			var sum := 0.0
			for v in s._music:
				if v.name != "":
					sum += pow(db_to_linear(v.player.volume_db - trim), 2.0)
			worst[0] = maxf(worst[0], absf(sum - 1.0))
		for x in walk[1]:
			s.map_step(_at(x))
			_run_for(s, walk[0], check_power)
		_run_for(s, SoundScript.AREA_FADE + 0.1, check_power)
		check(worst[0] < 0.03, "%.2f s a step: summed power stays within 3%% of one track (worst %.3f)" % [walk[0], worst[0]])
		eq(_playing_music(s), [s._current], "%.2f s a step: one tune after the walk" % walk[0])
		await _done(s)

## A walk over a border is no new scene, so a level-up or lantern sting that
## still rings plays on, and the tune stays ducked under it.
func test_an_area_change_keeps_a_ringing_sting() -> void:
	for sting_name in ["level", "lantern"]:
		_clean_settings()
		var s := _sound()
		s.set_next_pick("map", "map")
		s.music_for("map", _at(12))
		_run_for(s, 1.0)
		s._sfx_at(sting_name, 0.0, 100000)
		_run_for(s, 0.3)
		var sting = _voice(s, sting_name)
		s.map_step(_at(16))
		check(s._current != "map", "the step changes the map track to %s" % s._current)
		_run_for(s, 0.4)
		eq(sting.name, sting_name, "the %s sting still rings after the step" % sting_name)
		eq(sting.gain, 1.0, "the %s sting keeps its level" % sting_name)
		eq(s._duck, SoundScript.DUCK_GAIN, "the tune stays ducked under the %s sting" % sting_name)
		# A new scene still dismisses it.
		s.music("town")
		_run_for(s, SoundScript.STING_DISMISS + 0.05)
		eq(_voice(s, sting_name), null, "the town screen dismisses the %s sting" % sting_name)
		await _done(s)

## While the app is paused, a request for a track that is fading out takes
## that voice back. It does not start a second voice for the same track, and
## the track plays on from its place after the resume.
func test_a_request_while_paused_reuses_the_paused_voice() -> void:
	_clean_settings()
	var s := _sound()
	s.set_next_pick("map", "map")
	s.music_for("map", _at(12))
	_run_for(s, 1.0)
	await _wait(0.3)
	s.music("town")
	_run_for(s, 0.2)
	var map = _voice(s, "map")
	s.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var pos: float = map.player.get_playback_position()
	s.music_for("map", _at(12))
	var maps: Array = s._music.filter(func(v): return v.name == "map")
	eq(maps.size(), 1, "one voice plays the map track")
	check(maps[0] == map, "the paused map voice comes back")
	s.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_run_for(s, 1.0)
	eq(_playing_music(s), ["map"], "music players after the resume")
	check(map.player.get_playback_position() >= pos, "the map track plays on from %.2f s" % pos)
	# A track that stops while the app is paused keeps its place for later.
	s.music("town")
	_run_for(s, 0.2)
	await _wait(0.2)
	s.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var at: float = _voice(s, "map").player.get_playback_position()
	s._stop(_voice(s, "map"))
	check(absf(float(s._resume_at.get("map", -1.0)) - at) < 0.05, "the map track keeps its place: %.2f s, stopped at %.2f s" % [float(s._resume_at.get("map", -1.0)), at])
	s.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _done(s)

## A town screen opened during a walk keeps the town track. The walk's steps
## ask for the map track only while a map track plays.
func test_map_step_follows_the_area_only_on_the_map() -> void:
	_clean_settings()
	var s := _sound()
	s.map_step(_at(4))
	eq(s._current, "", "a step before any music starts nothing")
	s.set_next_pick("map", "map")
	s.music_for("map", _at(4))
	s.set_next_pick("map", "map_2")
	s.map_step(_at(15))
	eq(s._current, "map_2", "a step over the river changes the map track")
	s.set_next_pick("town", "town")
	s.music_for("town", _at(15))
	for x in [16, 17, 30]:
		s.map_step(_at(x))
	eq(s._current, "town", "steps under the town screen keep the town track")
	eq(s._map_area, 1, "steps under the town screen keep the map area")
	s.music_for("map", _at(30))
	check(s._current in ["map", "map_3"], "closing the town in a new area plays another map track, got %s" % s._current)
	eq(s._map_area, 2, "map area after the town closes in the harbour")
	s.set_next_pick("battle", "battle_2")
	s.music_for("battle", {})
	s.map_step(_at(30))
	eq(s._current, "battle_2", "a step during a battle keeps the battle track")
	await _done(s)

## A track whose file is missing plays the first track of its mode. When that
## track already plays, it carries on and does not restart.
func test_missing_track_falls_back_to_the_first() -> void:
	_clean_settings()
	var s := _sound()
	for track in ["map_2", "map_3", "town_2", "town_3", "battle_2", "battle_3"]:
		s._found[track] = false
	s.set_next_pick("town", "town_2")
	s.music_for("town", _at(2))
	eq(s._current, "town", "a town visit that picks town_2 without its file plays")
	_run_for(s, 1.0)
	var playback: WeakRef = weakref(_voice(s, "town").player.get_stream_playback())
	s.music("town_3")
	eq(s._current, "town", "town_3 without its file plays")
	eq(playback.get_ref(), _voice(s, "town").player.get_stream_playback(), "the town track does not restart")
	for mode in SoundScript.TRACKS:
		for track in SoundScript.TRACKS[mode]:
			s.music(track)
			eq(s._current, mode, "%s without its file plays" % track)
	s.music("battle_3")
	_run_for(s, 1.0)
	eq(_playing_music(s), ["battle"], "music players after a missing battle track")
	check(absf(_voice(s, "battle").player.volume_db - SoundScript.MUSIC_TRIM_DB["battle"]) < 0.01, "the fallback plays at its own trim")
	await _done(s)

## With one track of each mode missing, the shuffle picks between the tracks
## that can play, so each town visit, map crossing and battle still changes
## the music.
func test_a_missing_track_never_stops_the_shuffle() -> void:
	_clean_settings()
	var s := _sound()
	for track in ["map_2", "town_3", "battle_2"]:
		s._found[track] = false
	s.seed_shuffle(17)
	s.music_for("map", _at(4))
	var walk := [16, 4]
	var kept := {"map": 0, "town": 0, "battle": 0}
	var last := {"town": "", "battle": ""}
	for i in range(60):
		var before: String = s._current
		s.map_step(_at(walk[i % walk.size()]))
		if s._current == before:
			kept["map"] += 1
		for mode in ["town", "battle"]:
			s.music_for(mode, {})
			if s._current == last[mode]:
				kept[mode] += 1
			last[mode] = s._current
			s.music_for("map", _at(walk[i % walk.size()]))
	for mode in kept:
		eq(kept[mode], 0, "%s changes that keep the track with one file missing" % mode)
	await _done(s)

## A new track uses the trim of the first track of its mode, unless the trim
## table gives it its own.
func test_new_tracks_use_the_trim_of_their_mode() -> void:
	for mode in SoundScript.TRACKS:
		for track in SoundScript.TRACKS[mode]:
			var want: float = SoundScript.MUSIC_TRIM_DB.get(track, SoundScript.MUSIC_TRIM_DB[mode])
			eq(SoundScript.music_trim_db(track), want, "%s trim" % track)
	eq(SoundScript.music_trim_db("title"), SoundScript.MUSIC_TRIM_DB["title"], "title trim")

## Asking again for the track that plays keeps the same playback: the town
## track asked for twice, or a step inside one area of the map.
func test_same_track_twice_does_not_restart() -> void:
	_clean_settings()
	var s := _sound()
	s.set_next_pick("town", "town_2")
	s.music_for("town", _at(2))
	_run_for(s, 1.0)
	var town = _voice(s, "town_2")
	var playback: WeakRef = weakref(town.player.get_stream_playback())
	s.music("town_2")
	_run_for(s, 0.5)
	eq(playback.get_ref(), town.player.get_stream_playback(), "same town playback after a second call")
	eq(town.gain, 1.0, "town level after a second call")
	s.set_next_pick("map", "map")
	s.music_for("map", _at(4))
	_run_for(s, 1.0)
	var map = _voice(s, "map")
	playback = weakref(map.player.get_stream_playback())
	for x in range(5, 12):
		s.music_for("map", _at(x))
		_run_for(s, 0.1)
	eq(playback.get_ref(), map.player.get_stream_playback(), "same map playback on a walk inside one area")
	eq(map.gain, 1.0, "map level on the walk")
	await _done(s)

## Screens can ask for their track before the node is ready. The call does nothing.
func test_music_for_before_ready_does_nothing() -> void:
	var s: Node = SoundScript.new()
	s.music_for("map", _at(30))
	eq(s._current, "", "current track before ready")
	eq(s._map_area, -1, "map area before ready")
	check(s._picked.is_empty(), "no track picked before ready")
	s.free()

## Each of the map, the town and the battle has its three tracks on disk, and
## each track is imported to loop.
func test_every_mode_track_exists_and_loops() -> void:
	for mode in SoundScript.TRACKS:
		eq(SoundScript.TRACKS[mode].size(), 3, "number of %s tracks" % mode)
		for track in SoundScript.TRACKS[mode]:
			var path: String = SoundScript.DIR + track + ".ogg"
			check(ResourceLoader.exists(path), "%s exists" % path)
			if ResourceLoader.exists(path):
				check(FileAccess.get_file_as_string(path + ".import").contains("loop=true"), "%s.import has loop=true" % path)

## Returning from a town visit or a battle plays the map tune on from where it
## stopped, so the player does not hear its opening bars again and again. The
## town tune does the same. A battle starts its tune from the first bar.
func test_map_and_town_tracks_play_on_from_where_they_stopped() -> void:
	_clean_settings()
	var s := _sound()
	s.set_next_pick("map", "map")
	s.set_next_pick("town", "town")
	s.set_next_pick("battle", "battle")
	s.music_for("map", _at(4))
	_run_for(s, 1.0)
	await _wait(0.6)
	s.music_for("town", _at(4))
	_run_for(s, 1.0)
	eq(_voice(s, "map"), null, "the map tune stops under the town")
	var stopped: float = s._resume_at.get("map", 0.0)
	check(stopped > 0.4, "the map tune stopped at %.2f s" % stopped)
	await _wait(0.4)
	s.music_for("battle", {})
	_run_for(s, 1.0)
	check(s._resume_at.get("town", 0.0) > 0.2, "the town tune stopped at %.2f s" % s._resume_at.get("town", 0.0))
	s.sfx("victory")
	_run_for(s, 1.0)
	eq(s._resume_at.has("battle"), false, "a battle tune keeps no place")
	s.music_for("map", _at(4))
	var map = _voice(s, "map")
	var at: float = map.player.get_playback_position()
	check(absf(at - stopped) < 0.1, "the map tune plays on from %.2f s (at %.2f s)" % [stopped, at])
	s.music_for("battle", {})
	var battle = _voice(s, s._current)
	check(s._current != "battle", "the next battle plays another battle track: %s" % s._current)
	check(battle.player.get_playback_position() < 0.1, "the next battle starts its tune from the start")
	await _done(s)

## The title music clears the places, the map area and the map track of the
## last game, so a new or loaded game starts the same way as after a fresh app
## start.
func test_title_music_forgets_the_last_game() -> void:
	_clean_settings()
	var s := _sound()
	s.set_next_pick("map", "map")
	s.music_for("map", _at(4))
	_run_for(s, 1.0)
	s.music_for("map", _at(15))
	_run_for(s, SoundScript.AREA_FADE + 0.1)
	check(s._resume_at.has("map"), "the map tune's place is kept within a game")
	eq(s._map_area, 1, "map area before the title")
	s.music("title")
	eq(s._map_area, -1, "map area after the title")
	eq(s._picked.has("map"), false, "the map track is forgotten after the title")
	check(s._resume_at.is_empty(), "no places kept after the title")
	s.music_for("map", _at(14))
	eq(s._map_area, 1, "a load on the bridge counts as the mill country, as after a fresh start")
	check(s._current in SoundScript.TRACKS["map"], "a load plays a map track: %s" % s._current)
	await _done(s)

## The real Sound node, with its music stopped and its memory cleared.
func _quiet_real() -> Node:
	var real: Node = game.get_tree().root.get_node("Sound")
	for v in real._music:
		real._stop(v)
	real._current = ""
	real._map_area = -1
	real._resume_at.clear()
	real._picked.clear()
	real._next_pick.clear()
	return real

func _holder() -> Control:
	var h := Control.new()
	h.theme = UI.theme()
	h.size = Vector2(1600, 720)
	game.get_tree().root.add_child(h)
	return h

## A walk in the adventure screen changes the map track at the river. A town
## screen that opens during a walk keeps the town track to the end of the walk.
func test_adventure_walk_follows_the_area_and_keeps_the_town() -> void:
	var real := _quiet_real()
	for open_town in [false, true]:
		real.set_next_pick("map", "map")
		game.new_game("guardian", 77)
		game.state["pending_story"] = ""
		game.state["companion"] = "odile"
		game.state["done"]["bridge_sentries"] = true
		game.set_flag("bridge_mended")
		game.state["hero"]["mp"] = 99
		game.state["hero"]["pos"] = [11, 10]
		game._reveal_around(Vector2i(11, 10))
		var h := _holder()
		var adv: Control = Adventure.new()
		adv.walk_step_time = 0.05
		adv.day_change_scale = 0.0
		h.add_child(adv)
		await game.get_tree().process_frame
		eq(real._current, "map", "track at the start of the walk")
		real.set_next_pick("map", "map_2")
		var route: Dictionary = game.find_path(Vector2i(11, 10), Vector2i(18, 10))
		check(route["path"].size() == 7, "a 7-step route over the bridge")
		adv._walk(route["path"], route["costs"], {})
		if open_town:
			await _wait(0.12)
			check(adv.map.walking, "the hero still walks when the town opens")
			real.music_for("town", game.state)
		var until := Time.get_ticks_msec() + 3000
		while adv.map.walking and Time.get_ticks_msec() < until:
			await game.get_tree().process_frame
		eq(game.hero_pos(), Vector2i(18, 10), "the hero reaches the far side")
		if open_town:
			check(real._current in SoundScript.TRACKS["town"], "a town track after the walk with the town open: %s" % real._current)
		else:
			eq(real._current, "map_2", "track after the walk")
		h.free()
	_quiet_real()

## Each town screen that opens after the map plays a town track other than
## the one of the visit before, whatever the day.
func test_each_town_screen_picks_a_new_town_track() -> void:
	var real := _quiet_real()
	real.seed_shuffle(9)
	var last := ""
	for visit in range(6):
		game.new_game("guardian", 5)
		game.state["pending_story"] = ""
		game.state["day"] = 1 + visit % 2
		real.music_for("map", game.state)
		var h := _holder()
		var ts: Control = TownScreen.new()
		ts.at_town = true
		h.add_child(ts)
		check(real._current in SoundScript.TRACKS["town"], "visit %d plays a town track: %s" % [visit, real._current])
		check(real._current != last, "visit %d plays another track than %s" % [visit, last])
		last = real._current
		h.free()
	_quiet_real()

## Each battle screen asks for a battle track. A lantern battle plays its own
## track. Any other battle plays another track than the battle before it.
func test_each_battle_screen_picks_a_new_battle_track() -> void:
	var real := _quiet_real()
	real.seed_shuffle(13)
	var last := ""
	for id in ["glade_wisps", "lantern_market", "harbour_storm", "glade_wisps", "lantern_mill", "harbour_storm",
			"lantern_breakwater", "glade_wisps", "harbour_storm", "lantern_market", "lantern_mill"]:
		game.new_game("guardian", 5)
		game.state["pending_story"] = ""
		real.music_for("map", game.state)
		var h := _holder()
		var bs: Control = BattleScreen.new()
		bs.setup(game.begin_battle(id), id)
		h.add_child(bs)
		check(real._current in SoundScript.TRACKS["battle"], "%s plays a battle track: %s" % [id, real._current])
		if SoundScript.LANTERN_BATTLE_TRACKS.has(id):
			eq(real._current, SoundScript.LANTERN_BATTLE_TRACKS[id], "%s plays its own track" % id)
		else:
			check(real._current != last, "%s plays another track than %s" % [id, last])
		last = real._current
		h.free()
		game.state["battle"] = {}
	_quiet_real()
