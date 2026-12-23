extends Node
## Music and sound effects, with separate volume settings.
##
## Music loops in res://assets/audio/. Each ending plays its opening once
## before repeating the reprise at the offset stored in the Ogg import. The
## map, the town and the battle ask music_for() for one of their three tracks,
## which it picks at random. A map or town track that comes back plays on from
## where it stopped, until the title music plays again.
## Effects: step, pickup, turn, build, lantern, melee, arrow, spell, defend,
## victory, defeat, level, tap (.wav).
##
## The volume sliders set the "Music" and "Effects" buses. Fades and ducking
## set each player's own level, so a slider change never fights a fade. A
## volume below 0.01 mutes its bus, which outputs true silence.
## Victory and defeat fade the music out. Level and lantern duck it while they
## ring. A music change fades out any sting that still rings.
## Before the app quits, call `await Sound.release()` or
## `Sound.release_and_quit()`, or the engine reports leaked playbacks.

const SETTINGS_PATH := "user://settings.json"
const DEFAULT_MUSIC := 0.7
const DEFAULT_EFFECTS := 0.8
const DIR := "res://assets/audio/"
const MUSIC_BUS := "Music"
const EFFECTS_BUS := "Effects"

# Trims from the measured masters (tools/score/analyse.py). Each track lands
# near -20 LUFS before the slider. Battle stays 0.5 dB hotter.
const MUSIC_TRIM_DB := {
	"title": -2.0, "map": -1.5, "town": -1.0, "battle": -2.5,
	"beacon": -1.5, "flotilla": -1.5,
}
# The map, the town and the battle each have three tracks. The first is the
# mode's main track. It plays when the file of another track is missing, and a
# track without its own trim above uses the trim of the first track.
const TRACKS := {
	"map": ["map", "map_2", "map_3"],
	"town": ["town", "town_2", "town_3"],
	"battle": ["battle", "battle_2", "battle_3"],
}
# A lantern battle keeps one track, so that the three heavy fights sound heavy:
# the square tune for the market and the mill, the storm tune for the
# breakwater. Every other battle shuffles. The keys are map object ids.
const LANTERN_BATTLE_TRACKS := {
	"lantern_market": "battle_3", "lantern_mill": "battle_3", "lantern_breakwater": "battle",
}
# The map track changes when the hero enters a new area. Area 0 is Saltmere,
# the glade and the market road. Area 1 is the mill country and the marsh.
# Area 2 is the tide road and the harbour. The borders are map columns: the
# river (14), crossed by the bridge and the marsh, and the cliffs (24), crossed
# by the tide road. The hero leaves an area only on a tile AREA_MARGIN or more
# columns past a border, so a step back and forth at a crossing keeps the track.
const AREA_BORDERS := [14, 24]
const AREA_MARGIN := 1
# Effects and stings play at 0.8 times their amplitude (-1.94 dB), so they
# accompany the score without crowding it.
const QUIETER_DB := -1.94
# Effects sit 3 dB under their masters, to leave headroom over the score.
const EFFECT_TRIM_DB := -3.0 + QUIETER_DB
# Stings land near -22 LUFS, just under the music they replace or duck.
const STING_TRIM_DB := {
	"victory": -4.5 + QUIETER_DB, "defeat": -2.0 + QUIETER_DB,
	"level": -3.0 + QUIETER_DB, "lantern": -2.5 + QUIETER_DB,
}
# true: the sting ends the scene and stops the music. false: it ducks the music.
const STING_STOPS_MUSIC := {"victory": true, "defeat": true, "level": false, "lantern": false}

const FADE_IN := 0.8
const FADE_OUT := 0.6
# A change of map area crossfades over this many seconds at equal power, so
# the level holds steady while one area's tune gives way to the next.
const AREA_FADE := 2.5
# Modes whose tracks play on from where they stopped when they come back.
const RESUME_MODES := ["map", "town"]
const STING_STOP_FADE := 0.3
const STING_DISMISS := 0.35
const DUCK_GAIN := 0.35 # about -9 dB
const DUCK_ATTACK := 0.25
const DUCK_RELEASE := 0.8
const MUTE_BELOW := 0.01
const SILENT_DB := -80.0
const SFX_VOICES := 6
# The same effect twice within this time plays once, so hits do not stack.
const REPEAT_MS := 35
# Effects that can repeat quickly: a map walk, a run of enemy turns, quick
# button presses. "gap": a call sooner than this many ms after the last play
# of the same effect is dropped, so step and turn play at most four times a
# second and tap at most eight. "run_db": a play within RUN_MS of the last
# one is this much quieter. "pitch" and "level": each play varies at random
# by up to this pitch scale and this many dB down, so repeats never sound
# identical. A call site can ask for a wider pitch spread.
const REPEATS := {
	"step": {"gap": 250, "pitch": 0.06, "level": 2.0},
	"tap": {"gap": 125, "run_db": -3.0, "pitch": 0.04, "level": 1.5},
	"turn": {"gap": 250, "level": 1.0},
	"build": {"level": 1.0},
	"defend": {"pitch": 0.04, "level": 1.5},
}
const RUN_MS := 250
const RELEASE_TIMEOUT_MS := 500
const LIMITER_CEILING_DB := -1.0

## One player and the level that its fade or duck has reached.
class Voice:
	var player: AudioStreamPlayer
	var name := ""
	var gain := 0.0
	var target := 0.0
	var rate := 1.0 # gain change per second
	var trim_db := 0.0
	# true: the amplitude is scale * sin(gain * PI / 2), so two voices whose
	# gains sum to one keep a constant power. false: the amplitude is the gain.
	var power := false
	# With `power`, the share of the outgoing power that this voice carries.
	# An area crossfade that starts during another fades every outgoing voice
	# on one curve, so their summed power is that of one voice.
	var scale := 1.0

var settings_path := SETTINGS_PATH

var music_volume := DEFAULT_MUSIC:
	set(v):
		music_volume = _unit(v, music_volume)
		_apply_buses()
var sfx_volume := DEFAULT_EFFECTS:
	set(v):
		sfx_volume = _unit(v, sfx_volume)
		_apply_buses()
var reduced_motion := false
var fast_battles := false

var _music: Array[Voice] = []
var _stings: Array[Voice] = []
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_started: Array[int] = []
var _last_sfx := {}
var _cache := {}
var _current := ""
# The map area whose track played last, or -1 before the first map visit.
var _map_area := -1
# The track that music_for() picked last for each mode, by mode. The map entry
# goes when the title music plays.
var _picked := {}
# A track that the next pick of a mode must return, by mode. Tests set it.
var _next_pick := {}
# The shuffle's own random source. The game rules and the battles never draw
# from it, so a battle replays the same whatever music played.
var _shuffle := RandomNumberGenerator.new()
# Where each map and town track stopped, in seconds, by track name.
var _resume_at := {}
# Whether the file of each optional track exists, by track name.
var _found := {}
var _duck := 1.0
var _app_paused := false
var _released := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shuffle.randomize()
	_setup_buses()
	# Three music players, so a third quick scene change still crossfades.
	for i in range(3):
		_music.append(_voice(MUSIC_BUS))
	for i in range(2):
		_stings.append(_voice(EFFECTS_BUS))
	for i in range(SFX_VOICES):
		var p := AudioStreamPlayer.new()
		p.bus = EFFECTS_BUS
		add_child(p)
		_sfx.append(p)
		_sfx_started.append(0)
	load_settings()
	_apply_buses()

func _voice(bus: String) -> Voice:
	var v := Voice.new()
	v.player = AudioStreamPlayer.new()
	v.player.bus = bus
	v.player.volume_db = SILENT_DB
	add_child(v.player)
	return v

func _setup_buses() -> void:
	for bus in [MUSIC_BUS, EFFECTS_BUS]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	# A safety net for loud moments. The trims above keep normal play below it.
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = LIMITER_CEILING_DB
		AudioServer.add_bus_effect(0, lim)

func _stream(name: String, ext: String) -> AudioStream:
	var path := DIR + name + "." + ext
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	if s == null:
		push_warning("Audio file unavailable: " + path)
	if s is AudioStreamOggVorbis:
		s.loop = true
	_cache[path] = s
	return s

## Crossfades to a track of `mode` ("map", "town" or "battle") for the game
## `state`. The town screen calls it once for each visit and the battle screen
## once for each battle. Each call picks one of the mode's tracks at random,
## never the one of the visit or the battle before. A battle with a `fixed`
## track plays that track, as a lantern battle does. On the map, a new area
## crossfades to one of the other two map tracks over AREA_FADE seconds. A
## return to the map in the same area plays the same track on. The first map
## visit of a game picks any of the three.
func music_for(mode: String, state: Dictionary, fixed := "") -> void:
	if _released or not is_node_ready():
		return
	if not TRACKS.has(mode):
		music(mode)
		return
	if mode != "map":
		_picked[mode] = fixed if fixed in TRACKS[mode] else _pick(mode, _picked.get(mode, ""))
		music(_picked[mode])
		return
	var pos = state.get("hero", {}).get("pos", [World.START.x, World.START.y])
	var area := map_area(int(pos[0]), _map_area)
	var new_area := area != _map_area or not _picked.has("map")
	_map_area = area
	if new_area:
		_picked["map"] = _pick("map", _picked.get("map", ""))
	if _first_of_mode(_current) == "map":
		if new_area:
			_crossfade(_picked["map"], AREA_FADE, AREA_FADE, true)
		return
	music(_picked["map"])

## The map track for the hero's area after one step of a walk. It does nothing
## unless a map track plays, so a town screen that opens during a walk keeps
## the town track.
func map_step(state: Dictionary) -> void:
	if _first_of_mode(_current) == "map":
		music_for("map", state)

## Seeds the shuffle, so that a test gets the same picks on every run.
func seed_shuffle(value: int) -> void:
	_shuffle.seed = value

## Makes the next pick of `mode` return `track`. Tests use it.
func set_next_pick(mode: String, track: String) -> void:
	_next_pick[mode] = track

## A track of `mode` at random that sounds different from `last`. A track whose
## file is missing counts as the first track of its mode, which plays instead.
func _pick(mode: String, last: String) -> String:
	if _next_pick.has(mode):
		var track: String = _next_pick[mode]
		_next_pick.erase(mode)
		return track
	var heard := _playable(last)
	var options: Array[String] = []
	for t in TRACKS[mode]:
		var p := _playable(t)
		if p != heard and not p in options:
			options.append(p)
	if options.is_empty():
		return heard
	return options[_shuffle.randi_range(0, options.size() - 1)]

## The map area of column `x`. A hero in `last` stays there until the tile is
## AREA_MARGIN columns past a border. With `last` at -1, a border column
## counts as the area east of it.
static func map_area(x: int, last := -1) -> int:
	var least := 0 # borders with the hero AREA_MARGIN or more columns east of them
	var most := 0 # borders without the hero AREA_MARGIN or more columns west of them
	var plain := 0
	for b in AREA_BORDERS:
		if x >= b + AREA_MARGIN:
			least += 1
		if x > b - AREA_MARGIN:
			most += 1
		if x >= b:
			plain += 1
	return plain if last < 0 else clampi(last, least, most)

## The level trim of a music track, in dB.
static func music_trim_db(name: String) -> float:
	return MUSIC_TRIM_DB.get(name, MUSIC_TRIM_DB.get(_first_of_mode(name), 0.0))

## The first track of the mode that `name` belongs to, or "" for a track outside the modes.
static func _first_of_mode(name: String) -> String:
	for mode in TRACKS:
		if name in TRACKS[mode]:
			return TRACKS[mode][0]
	return ""

## `name`, or the first track of its mode when the file of `name` is missing.
func _playable(name: String) -> String:
	var first := _first_of_mode(name)
	if first == "" or first == name:
		return name
	if not _found.has(name):
		_found[name] = ResourceLoader.exists(DIR + name + ".ogg")
	return name if _found[name] else first

## Crossfades to a music track. Calling it with the track already playing does
## nothing. A mode track whose file is missing plays the mode's first track.
## A track outside the modes, such as the title, makes the next game pick its
## first map track afresh and start its map and town tracks from their beginnings.
func music(name: String) -> void:
	_crossfade(name, FADE_IN, FADE_OUT, false)

## music() with its own fade times. With `equal_power`, the fades keep the
## summed power of the voices steady, as a long crossfade between two tunes needs.
func _crossfade(name: String, fade_in: float, fade_out: float, equal_power: bool) -> void:
	# The main test runner calls into screens before this node is ready.
	if _released or not is_node_ready():
		return
	name = _playable(name)
	if name == _current:
		return
	_current = name
	if _first_of_mode(name) == "":
		_map_area = -1
		_picked.erase("map")
		_resume_at.clear()
	# A new scene: stings that still ring bow out quickly. A walk into the
	# next map area is no new scene.
	if not equal_power:
		for v in _stings:
			_fade_out(v, STING_DISMISS)
	var incoming: Voice = null
	for v in _music:
		if v.name == name and _sounding(v):
			incoming = v # still fading out, so it fades back in from its level
	if incoming == null:
		var s := _stream(name, "ogg")
		if s != null:
			incoming = _quietest(_music)
			_start(incoming, name, s, music_trim_db(name), _resume_at.get(name, 0.0))
	for v in _music:
		_set_power(v, equal_power)
	# With equal power, the outgoing voices fade out together on the curve
	# that mirrors the incoming voice, so their summed power falls as the
	# incoming power rises, also when an earlier crossfade still runs.
	var left := 1.0 - incoming.gain if equal_power and incoming != null else 1.0
	var mirror := sin(left * PI / 2.0)
	for v in _music:
		if v == incoming:
			_fade(v, 1.0, fade_in)
		elif equal_power and v.name != "" and mirror > 0.001:
			v.scale = _amplitude(v) / mirror
			v.gain = left
			_fade(v, 0.0, fade_out)
		else:
			_fade_out(v, fade_out)
	_apply_voices()

## True if the voice holds a track, also while the app is paused.
func _sounding(v: Voice) -> bool:
	return v.name != "" and (v.player.playing or v.player.stream_paused)

## Switches the fade curve of a voice and keeps its present level. The whole
## level moves into the gain, and the scale goes back to one.
func _set_power(v: Voice, on: bool) -> void:
	if v.power == on and v.scale == 1.0:
		return
	var amp := clampf(_amplitude(v), 0.0, 1.0)
	v.gain = asin(amp) * 2.0 / PI if on else amp
	v.power = on
	v.scale = 1.0

## The amplitude of a voice, from its gain and its fade curve.
func _amplitude(v: Voice) -> float:
	return v.scale * sin(v.gain * PI / 2.0) if v.power else v.gain

func sfx(name: String, pitch_jitter := 0.0) -> void:
	_sfx_at(name, pitch_jitter, Time.get_ticks_msec())

## sfx() at a given clock time in ms. Tests call it with their own times.
func _sfx_at(name: String, pitch_jitter: float, now: int) -> void:
	if _released or _app_paused or not is_node_ready() or sfx_volume < MUTE_BELOW:
		return
	var s := _stream(name, "wav")
	if s == null:
		return
	var rule: Dictionary = REPEATS.get(name, {})
	var since: int = now - int(_last_sfx[name]) if _last_sfx.has(name) else 1 << 30
	if since < maxi(REPEAT_MS, int(rule.get("gap", 0))):
		return
	_last_sfx[name] = now
	if STING_STOPS_MUSIC.has(name):
		_sting(name, s)
		return
	# A free player, or else the one that started first.
	var best := 0
	for i in range(_sfx.size()):
		if not _sfx[i].playing:
			best = i
			break
		if _sfx_started[i] < _sfx_started[best]:
			best = i
	var p := _sfx[best]
	p.stop()
	p.stream = s
	p.volume_db = EFFECT_TRIM_DB - randf() * float(rule.get("level", 0.0))
	if since < RUN_MS:
		p.volume_db += float(rule.get("run_db", 0.0))
	var j := clampf(maxf(pitch_jitter, float(rule.get("pitch", 0.0))), 0.0, 0.5)
	p.pitch_scale = 1.0 + randf_range(-j, j)
	p.play()
	_sfx_started[best] = now

func _sting(name: String, s: AudioStream) -> void:
	var v := _quietest(_stings)
	_start(v, name, s, STING_TRIM_DB[name])
	v.gain = 1.0
	v.target = 1.0
	if STING_STOPS_MUSIC[name]:
		# The scene is over. The next music() call starts its track fresh,
		# even the same track after a retry.
		_current = ""
		for m in _music:
			_fade_out(m, STING_STOP_FADE)
	_apply_voices()

func _quietest(voices: Array[Voice]) -> Voice:
	var best: Voice = voices[0]
	for v in voices:
		if v.name == "":
			return v
		if _amplitude(v) < _amplitude(best):
			best = v
	return best

## Starts `s` on voice `v`, silent, at `from` seconds into the stream.
func _start(v: Voice, name: String, s: AudioStream, trim_db: float, from := 0.0) -> void:
	_remember(v)
	v.player.stop()
	v.player.stream = s
	v.name = name
	v.gain = 0.0
	v.target = 0.0
	v.trim_db = trim_db
	v.power = false
	v.scale = 1.0
	v.player.volume_db = SILENT_DB
	v.player.play(from)
	v.player.stream_paused = _app_paused

## Stores where a map or town track stops, so it can play on from there.
func _remember(v: Voice) -> void:
	if _sounding(v) and _first_of_mode(v.name) in RESUME_MODES:
		_resume_at[v.name] = v.player.get_playback_position()

func _stop(v: Voice) -> void:
	_remember(v)
	v.player.stop()
	# Dropping the stream lets the engine free the playback now.
	v.player.stream = null
	v.name = ""
	v.gain = 0.0
	v.target = 0.0
	v.scale = 1.0

func _fade(v: Voice, target: float, seconds: float) -> void:
	v.target = target
	v.rate = 1.0 / maxf(seconds, 0.001)

## Fades a playing voice out, but never slows a faster fade-out already under way.
func _fade_out(v: Voice, seconds: float) -> void:
	if v.name == "" or (v.target <= 0.0 and v.rate >= 1.0 / seconds):
		return
	_fade(v, 0.0, seconds)

func _process(delta: float) -> void:
	_advance(delta)

## Moves fades and ducking on by `delta` seconds. Tests call it directly.
func _advance(delta: float) -> void:
	if _app_paused or _released:
		return
	for v in _music + _stings:
		if v.name == "":
			continue
		v.gain = move_toward(v.gain, v.target, v.rate * delta)
		if (v.gain <= 0.0 and v.target <= 0.0) or not v.player.playing:
			_stop(v)
	var duck_to := 1.0
	for v in _stings:
		if v.name != "" and v.target > 0.0 and not STING_STOPS_MUSIC[v.name]:
			duck_to = DUCK_GAIN
	var speed := (1.0 - DUCK_GAIN) / (DUCK_ATTACK if duck_to < _duck else DUCK_RELEASE)
	_duck = move_toward(_duck, duck_to, speed * delta)
	_apply_voices()

func _apply_voices() -> void:
	for v in _music:
		v.player.volume_db = _level_db(_amplitude(v) * _duck, v.trim_db)
	for v in _stings:
		v.player.volume_db = _level_db(_amplitude(v), v.trim_db)

func _level_db(gain: float, trim_db: float) -> float:
	if gain <= 0.0001:
		return SILENT_DB
	return maxf(linear_to_db(gain) + trim_db, SILENT_DB)

func _apply_buses() -> void:
	for pair in [[MUSIC_BUS, music_volume], [EFFECTS_BUS, sfx_volume]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i == -1:
			continue
		var vol: float = pair[1]
		AudioServer.set_bus_mute(i, vol < MUTE_BELOW)
		AudioServer.set_bus_volume_db(i, SILENT_DB if vol < MUTE_BELOW else linear_to_db(vol))

## A volume in 0..1. Anything else keeps the old value.
static func _unit(v, fallback: float) -> float:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return fallback
	var f := float(v)
	if not is_finite(f):
		return fallback
	return clampf(f, 0.0, 1.0)

static func _flag(v, fallback: bool) -> bool:
	if typeof(v) == TYPE_BOOL:
		return v
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return v != 0
	return fallback

func set_music_volume(v: float) -> void:
	music_volume = v
	save_settings()

func set_sfx_volume(v: float) -> void:
	sfx_volume = v
	save_settings()

func _notification(what: int) -> void:
	# Android sends these when the app goes to the background and comes back.
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_set_app_paused(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_set_app_paused(false)

## Holds every sound where it is. Levels and fades resume unchanged.
func _set_app_paused(paused: bool) -> void:
	_app_paused = paused
	for v in _music + _stings:
		v.player.stream_paused = paused and v.name != ""
	for p in _sfx:
		p.stream_paused = paused and p.playing

## Stops all sound and waits until the engine frees every playback, for at
## most RELEASE_TIMEOUT_MS. Returns false on timeout. After this call, music()
## and sfx() do nothing. The engine reports leaked playbacks at exit if the
## app quits while a sound still plays.
func release() -> bool:
	_released = true
	var refs := []
	for p in _all_players():
		if p.has_stream_playback():
			refs.append(weakref(p.get_stream_playback()))
		p.stop()
		p.stream = null
	for v in _music + _stings:
		v.name = ""
		v.gain = 0.0
		v.target = 0.0
	_cache.clear()
	if not is_inside_tree():
		return refs.is_empty()
	var until := Time.get_ticks_msec() + RELEASE_TIMEOUT_MS
	while refs.any(func(r): return r.get_ref() != null):
		if Time.get_ticks_msec() > until:
			push_warning("Sound.release(): playbacks still held after %d ms." % RELEASE_TIMEOUT_MS)
			return false
		await get_tree().process_frame
	return true

## Releases all sound, then quits the app.
func release_and_quit(exit_code := 0) -> void:
	await release()
	get_tree().quit(exit_code)

func _all_players() -> Array[AudioStreamPlayer]:
	var out: Array[AudioStreamPlayer] = []
	for v in _music + _stings:
		out.append(v.player)
	out.append_array(_sfx)
	return out

func save_settings() -> void:
	# Write a temporary file first, so a killed app never leaves half a file.
	var tmp := settings_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"music": music_volume, "sfx": sfx_volume,
		"reduced_motion": reduced_motion, "fast_battles": fast_battles}))
	f.close()
	DirAccess.rename_absolute(tmp, settings_path)

## Reads the saved settings. A missing, broken or out-of-range value keeps its default.
func load_settings() -> void:
	if not FileAccess.file_exists(settings_path):
		return
	# An instance parse returns an error code. JSON.parse_string() would log one.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(settings_path)) != OK:
		return
	var d = json.data
	if typeof(d) != TYPE_DICTIONARY:
		return
	music_volume = _unit(d.get("music"), music_volume)
	sfx_volume = _unit(d.get("sfx"), sfx_volume)
	reduced_motion = _flag(d.get("reduced_motion"), false)
	fast_battles = _flag(d.get("fast_battles"), false)
