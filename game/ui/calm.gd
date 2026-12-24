extends RefCounted
## When ambient motion may settle to save power.
##
## Ambient motion is the life on a screen at rest: water light, flames, smoke,
## fireflies, the town painting's mist and gulls, and the breathing of troops
## in a battle. It runs while the player plays. After SETTLE_AFTER_MS without
## a touch, a key or a new screen, the map, the town painting and a battle
## hold still, and the phone draws no frames until the next touch. The first
## touch starts the motion again, so a tap never meets a screen that looks
## stuck.
##
## The clock starts at the first call. Until then nothing settles, so a test
## that builds a screen without the main scene sees ambient motion.

## Milliseconds without a touch before ambient motion settles.
const SETTLE_AFTER_MS := 60000
## Seconds between two frames of ambient motion, for about 30 frames a
## second. It is a little under 1/30 s, so that two frames of a 60 Hz screen
## always reach it, also when frame times jitter round 1/60 s.
const AMBIENT_STEP := 0.03

## Milliseconds after the app returns from the background during which the
## game draws every frame (`woke()`).
const WAKE_MS := 3000

static var _touch_ms := 0
static var _started := false
static var _hooked := false
## True from a return to the game until WAKE_MS after the last return.
static var _waking := false
## The low-processor mode before the return, which `_wake_ended()` restores.
static var _wake_mode := true
## Counts the returns. Only the timer of the last return ends the wake.
static var _wake_count := 0

## Records a touch now. Call it on input and when a new screen opens.
static func touched() -> void:
	_touch_ms = Time.get_ticks_msec()
	_started = true
	_hook()

## True once SETTLE_AFTER_MS have passed since the last touch.
static func settled() -> bool:
	return _started and Time.get_ticks_msec() - _touch_ms > SETTLE_AFTER_MS

## Milliseconds since the last touch, or -1 before the first.
static func idle_ms() -> int:
	return Time.get_ticks_msec() - _touch_ms if _started else -1

## Moves the last touch `ms` milliseconds into the past, for tests and the
## benchmark.
static func pretend_idle(ms: int) -> void:
	_touch_ms = Time.get_ticks_msec() - ms
	_started = true
	_hook()

## Listens to every input event of the main window, so that a touch anywhere
## counts, also on a panel that handles the event itself.
static func _hook() -> void:
	if _hooked:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_hooked = true
	tree.root.window_input.connect(_on_input)

static func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey \
			or event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask != 0):
		_touch_ms = Time.get_ticks_msec()

## Call when the app returns from the background. Android can rebuild the
## window's surface after the return, and on the emulator one black frame
## then showed about 2 seconds later. For WAKE_MS the game turns off the
## low-processor mode, so it draws every frame and the next frame replaces
## one that the rebuild lost. Then the mode that was set before comes back,
## and a screen at rest settles as before. The return counts as a touch, so
## ambient motion runs again. A second return within WAKE_MS extends the
## time.
static func woke() -> void:
	touched()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	if not _waking:
		_waking = true
		_wake_mode = OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	_wake_count += 1
	tree.create_timer(WAKE_MS / 1000.0, true, false, true).timeout.connect(_wake_ended.bind(_wake_count))

## True while the game draws every frame after a return (`woke()`).
static func waking() -> bool:
	return _waking

## Restores the low-processor mode when the timer of return `count` ends,
## if no later return came. The timer counts frame times from the start of
## the frame of the return, so on a slow phone it can end a frame before
## WAKE_MS of the clock have passed. It does not compare with the clock, so
## that the mode always comes back.
static func _wake_ended(count: int) -> void:
	if not _waking or count != _wake_count:
		return
	_waking = false
	OS.low_processor_usage_mode = _wake_mode
