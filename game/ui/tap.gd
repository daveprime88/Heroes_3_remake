extends RefCounted
## Tells a tap from a swipe on a control inside a scrolling list.
##
## On a touch screen the list moves with the finger, so the control under the
## finger moves too, and the release lands close to the press in the
## control's own coordinates. A tap therefore needs the press and the release
## close together both in the control and on the screen. A list that starts
## to scroll cancels the press, through `cancel`.

const SLOP := 24.0

var _local := Vector2.INF
var _screen := Vector2.INF

## Reads one input event. Returns true when the event ends a tap.
func feed(e: InputEvent) -> bool:
	if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		return false
	if e.pressed:
		_local = e.position
		_screen = e.global_position
		return false
	var tap: bool = _local != Vector2.INF and e.position.distance_to(_local) < SLOP \
		and e.global_position.distance_to(_screen) < SLOP
	cancel()
	return tap

## Forgets the press, so its release is no tap.
func cancel() -> void:
	_local = Vector2.INF
	_screen = Vector2.INF
