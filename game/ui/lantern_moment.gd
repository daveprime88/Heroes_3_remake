extends Control
## The moment a lantern is lit, played on the map after its battle. The map
## shows the lantern dark, the view glides to it, its flame grows, and its
## district lights up. Then `finished` fires once, and the moment goes.
##
## The moment covers the screen and takes every tap. A tap or Android Back
## shows the lit map at once. A tap in the first TAP_GRACE_MS does nothing, so
## the second tap of a double tap on the result's Continue cannot skip the
## moment. After a skip the moment waits a short time before it finishes, so
## that tap can never reach what opens next. Later taps change nothing. With
## reduced motion the view moves to the lit lantern at once, under one short
## fade.
##
## The save already holds the lit lantern and the pending victory scene, so a
## stop at any point loses nothing.

signal finished

## Seconds for each part: the glide, the flame and the light that spreads.
const GLIDE := 0.8
const BLOOM := 0.55
const SPREAD := 0.65
const DURATION := GLIDE + BLOOM + SPREAD
## The fade with reduced motion, and the pause after a skip.
const FADE := 0.35
const HOLD := 0.4
## A tap this soon after the moment opens does not skip it, in milliseconds.
const TAP_GRACE_MS := 400

var map: Control
var lantern := 0
var cell := Vector2i(-1, -1)
var _t := 0.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _started := false
## True once the lit map shows. The moment then only waits to finish.
var _shown := false
var _wait := 0.0
var _sent := false
var _still := false
var _shade := 0.0
var _opened_ms := 0

## `map_view` is the adventure map. `number` is the lantern's number and
## `at` its tile.
func setup(map_view: Control, number: int, at: Vector2i) -> void:
	map = map_view
	lantern = number
	cell = at

func _ready() -> void:
	set_meta("lantern_moment", true)
	_opened_ms = Time.get_ticks_msec()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_still = Sound.reduced_motion
	if _still:
		_shade = 1.0
	elif is_instance_valid(map):
		map.begin_lantern_moment(cell, lantern - 1)

func _exit_tree() -> void:
	if is_instance_valid(map) and map.lantern_moment_playing():
		map.end_lantern_moment()

func _process(delta: float) -> void:
	if _sent:
		return
	if not is_instance_valid(map):
		_send()
		return
	if not _started:
		# The map takes its size in the first layout after it opens.
		if map.size.x <= 0.0 or map.size.y <= 0.0:
			return
		_started = true
		_from = map.cam
		_to = map.cam_for(cell)
		if _still:
			_show_lit()
			_wait = FADE
		elif _shown:
			# A skip came before the map had its size. Now the view can move.
			_show_lit()
	if _shown:
		_wait -= delta
		if _still:
			_shade = clampf(_wait / FADE, 0.0, 1.0)
			queue_redraw()
		if _wait <= 0.0:
			_send()
		return
	_t += delta
	var glide := smoothstep(0.0, 1.0, clampf(_t / GLIDE, 0.0, 1.0))
	map.cam = _from.lerp(_to, glide)
	var bloom := clampf((_t - GLIDE) / BLOOM, 0.0, 1.0)
	var lit := _t >= GLIDE + BLOOM
	var flash := 1.0 - clampf((_t - GLIDE - BLOOM) / SPREAD, 0.0, 1.0) if lit else 0.0
	map.set_lantern_moment(bloom, lit, flash)
	map.mark_dirty()
	if _t >= DURATION:
		_show_lit()
		_send()

## Puts the view on the lantern and shows the map in its saved, lit state.
func _show_lit() -> void:
	_shown = true
	if is_instance_valid(map):
		if _started:
			map.cam = _to
		map.end_lantern_moment()
		map.mark_dirty()

## Jumps to the lit map. Nothing else starts until the pause ends.
func skip() -> void:
	if _sent or _shown:
		return
	if not _started and is_instance_valid(map) and map.size.x > 0.0:
		_started = true
		_to = map.cam_for(cell)
	_show_lit()
	_wait = HOLD
	if _still:
		_shade = 0.0
		queue_redraw()

func _send() -> void:
	if _sent:
		return
	_sent = true
	finished.emit()
	queue_free()

func _gui_input(event: InputEvent) -> void:
	accept_event()
	if event is InputEventMouseButton and event.pressed and Time.get_ticks_msec() - _opened_ms >= TAP_GRACE_MS:
		skip()

## Android Back shows the lit map, as a tap does. It decides nothing.
func handle_back() -> bool:
	skip()
	return true

func _draw() -> void:
	if _shade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.06, 0.75 * _shade))

## True while the map still shows the lantern dark or its light spreading.
func playing() -> bool:
	return not _shown and not _sent
