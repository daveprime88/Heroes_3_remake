extends "res://tests/test_case.gd"

const Margins := preload("res://ui/screen_margins.gd")

## A camera on the left cannot cover the goal banner. Turning the same phone
## over moves the inset to the minimap and keeps the drawing area the same size.
func test_landscape_camera_can_change_sides_without_a_resize() -> void:
	var screen := Vector2i(2400, 1080)
	var canvas := Vector2(1600, 720)
	var left := Margins.usable(canvas, screen, Rect2i(90, 0, 2310, 1080), [Rect2i(12, 500, 60, 60)])
	var right := Margins.usable(canvas, screen, Rect2i(), [Rect2i(2310, 500, 72, 72)])
	eq(left, Rect2(60, 0, 1540, 720), "left inset counted only once")
	eq(right, Rect2(0, 0, 1540, 720), "right inset from the camera")

## Ignore stale portrait bounds while Android rotates, so the hero and side
## panel stay reachable even if the window and cutout events arrive separately.
func test_orientation_change_tolerates_a_stale_android_safe_area() -> void:
	var canvas := Vector2(1560, 720)
	var area := Margins.usable(canvas, Vector2i(2340, 1080), Rect2i(0, 96, 1080, 2244), [])
	eq(area, Rect2(Vector2.ZERO, canvas), "portrait bounds discarded")

## Godot otherwise quits on Back before a town purchase question can close.
func test_back_goes_to_the_open_panel_before_android_quits() -> void:
	check(not ProjectSettings.get_setting("application/config/quit_on_go_back"), "Back must reach the open panel")
