extends Node
## Music and sound effects, with separate volume settings.
##
## Files live in res://assets/audio/. Each one is optional: a missing file is
## skipped silently, so the game runs before the score is finished.
## Music: title, map, town, battle (.ogg, looped).
## Effects: step, pickup, turn, build, lantern, melee, arrow, spell, defend,
## victory, defeat, level, tap (.wav).

const SETTINGS_PATH := "user://settings.json"
const DIR := "res://assets/audio/"

var music_volume := 0.7
var sfx_volume := 0.8
var reduced_motion := false
var fast_battles := false

var _music: AudioStreamPlayer
var _fade: Tween
var _current := ""
var _sfx: Array[AudioStreamPlayer] = []
var _cache := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = AudioStreamPlayer.new()
	_music.bus = "Master"
	add_child(_music)
	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx.append(p)
	load_settings()

func _stream(name: String, ext: String) -> AudioStream:
	var path := DIR + name + "." + ext
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	_cache[path] = s
	return s

## Crossfades to a music track. Calling it with the track already playing does nothing.
func music(name: String) -> void:
	if name == _current:
		return
	_current = name
	var s := _stream(name, "ogg")
	if _fade:
		_fade.kill()
	_fade = create_tween()
	if _music.playing:
		_fade.tween_property(_music, "volume_db", -40.0, 0.6)
	_fade.tween_callback(func():
		_music.stop()
		if s == null:
			return
		if s is AudioStreamOggVorbis:
			s.loop = true
		_music.stream = s
		_music.volume_db = -40.0
		_music.play()
		var t := create_tween()
		t.tween_property(_music, "volume_db", _db(music_volume), 0.8))

func sfx(name: String, pitch_jitter := 0.0) -> void:
	if sfx_volume <= 0.01:
		return
	var s := _stream(name, "wav")
	if s == null:
		return
	for p in _sfx:
		if not p.playing:
			p.stream = s
			p.volume_db = _db(sfx_volume)
			p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
			p.play()
			return

func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))

func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	if _music.playing:
		_music.volume_db = _db(music_volume)
	save_settings()

func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	save_settings()

func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"music": music_volume, "sfx": sfx_volume,
			"reduced_motion": reduced_motion, "fast_battles": fast_battles}))

func load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return
	music_volume = float(d.get("music", music_volume))
	sfx_volume = float(d.get("sfx", sfx_volume))
	reduced_motion = bool(d.get("reduced_motion", false))
	fast_battles = bool(d.get("fast_battles", false))
