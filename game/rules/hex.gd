class_name Hex
extends RefCounted
## Hex grid helpers for the battlefield. Cells use "odd-r" offset coordinates:
## Vector2i(column, row), where odd rows are shifted half a cell to the right.

const COLS := 11
const ROWS := 7

const EVEN_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const ODD_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 1)]

static func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < COLS and p.y >= 0 and p.y < ROWS

static func neighbors(p: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dirs := ODD_DIRS if (p.y & 1) == 1 else EVEN_DIRS
	for d in dirs:
		var n := p + d
		if in_bounds(n):
			out.append(n)
	return out

static func to_cube(p: Vector2i) -> Vector3i:
	var x := p.x - (p.y - (p.y & 1)) / 2
	var z := p.y
	return Vector3i(x, -x - z, z)

static func distance(a: Vector2i, b: Vector2i) -> int:
	var ca := to_cube(a)
	var cb := to_cube(b)
	return maxi(maxi(absi(ca.x - cb.x), absi(ca.y - cb.y)), absi(ca.z - cb.z))

static func adjacent(a: Vector2i, b: Vector2i) -> bool:
	return distance(a, b) == 1

## Centre of a cell in pixels for a hex of the given radius (point-top layout).
static func to_pixel(p: Vector2i, radius: float) -> Vector2:
	var w := sqrt(3.0) * radius
	return Vector2(w * (p.x + 0.5 * (p.y & 1)), radius * 1.5 * p.y)

## Nearest cell to a pixel position, using cube rounding.
static func from_pixel(pos: Vector2, radius: float) -> Vector2i:
	var q := (sqrt(3.0) / 3.0 * pos.x - pos.y / 3.0) / radius
	var r := (2.0 / 3.0 * pos.y) / radius
	var x := q
	var z := r
	var y := -x - z
	var rx := roundf(x)
	var ry := roundf(y)
	var rz := roundf(z)
	var dx := absf(rx - x)
	var dy := absf(ry - y)
	var dz := absf(rz - z)
	if dx > dy and dx > dz:
		rx = -ry - rz
	elif dy > dz:
		ry = -rx - rz
	else:
		rz = -rx - ry
	var col := int(rx) + (int(rz) - (int(rz) & 1)) / 2
	return Vector2i(col, int(rz))

## Breadth-first search from `start`. Returns {cell: distance} for every cell
## reachable within `max_steps`. `blocked` maps cells that cannot be entered.
## A flyer may pass over blocked cells but can only stop on free ones.
static func reachable(start: Vector2i, max_steps: int, blocked: Dictionary, flyer: bool) -> Dictionary:
	var dist := {start: 0}
	var frontier: Array[Vector2i] = [start]
	while not frontier.is_empty():
		var next: Array[Vector2i] = []
		for c in frontier:
			var d: int = dist[c]
			if d >= max_steps:
				continue
			for n in neighbors(c):
				if dist.has(n):
					continue
				if blocked.has(n) and not flyer:
					continue
				dist[n] = d + 1
				next.append(n)
		frontier = next
	var out := {}
	for c in dist:
		if c == start or not blocked.has(c):
			out[c] = dist[c]
	return out

## Shortest walking path from `start` to `goal`, both included. Empty if none.
static func path(start: Vector2i, goal: Vector2i, blocked: Dictionary, flyer: bool) -> Array[Vector2i]:
	if start == goal:
		return [start]
	var prev := {start: start}
	var frontier: Array[Vector2i] = [start]
	while not frontier.is_empty():
		var next: Array[Vector2i] = []
		for c in frontier:
			for n in neighbors(c):
				if prev.has(n):
					continue
				if blocked.has(n) and not flyer and n != goal:
					continue
				prev[n] = c
				if n == goal:
					var out: Array[Vector2i] = [goal]
					var cur: Vector2i = goal
					while cur != start:
						cur = prev[cur]
						out.push_front(cur)
					return out
				next.append(n)
		frontier = next
	return []
