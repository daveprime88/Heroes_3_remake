extends RefCounted
## Android reports camera cutouts in physical pixels. Godot places controls in
## logical canvas units, including extra width on wide landscape screens.

static func usable(canvas: Vector2, window: Vector2i, safe: Rect2i, cutouts: Array) -> Rect2:
	var full := Rect2(Vector2.ZERO, canvas)
	if window.x <= 0 or window.y <= 0:
		return full
	var bounds := Rect2i(Vector2i.ZERO, window)
	# The old orientation can survive one frame of a rotation. Ignore it so
	# the map cannot collapse to a narrow strip while Android is relaying out.
	if not bounds.encloses(safe) or not safe.has_area():
		safe = bounds
	for hole in cutouts:
		var rect := Rect2i(hole)
		if not bounds.encloses(rect) or not rect.has_area():
			continue
		# In landscape a hole or notch can sit a few pixels inside the edge.
		# Ignore the top and bottom distance of a corner cutout.
		if rect.end.x < window.x * 0.2:
			safe = safe.intersection(Rect2i(rect.end.x, 0, window.x - rect.end.x, window.y))
		elif rect.position.x > window.x * 0.8:
			safe = safe.intersection(Rect2i(0, 0, rect.position.x, window.y))
	if safe.size.x < window.x * 0.65 or safe.size.y < window.y * 0.65:
		return full
	var units := canvas / Vector2(window)
	var start := (Vector2(safe.position) * units).ceil()
	return Rect2(start, (Vector2(safe.end) * units).floor() - start)
