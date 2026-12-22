extends RefCounted
## The tiles the hero can still reach today without a fight. The map draws a
## thin green dotted border round them.
##
## One search from the hero covers the whole map. It weighs each step as
## `Game.find_path()` does with `hide_unseen_guards`, and it breaks ties in
## the same way, so the way to each tile is the way that the path preview
## draws. A tile counts when that way costs no more than the moves left and
## never steps into the zone of a guard that the player has seen, because
## the walk stops there for a fight. A tile that holds a chest, a candle or
## another object that is not a guard counts when the way to the tile beside
## it counts, because a tap there walks beside it and uses it.
## `test_map_view.gd` compares the result with `Game.find_path()` for every
## tile.

## Returns one byte for each map tile, in `y * World.WIDTH + x` order. A tile
## is 1 when the hero can stand on it, or use the object on it, by the end of
## today's moves. The hero's own tile is always 1.
static func cells(game: Node) -> PackedByteArray:
	var w := World.WIDTH
	var n := w * World.HEIGHT
	var out := PackedByteArray()
	out.resize(n)
	var start: Vector2i = game.hero_pos()
	if not game._on_map(start):
		return out
	var si := start.y * w + start.x
	out[si] = 1
	var mp := int(game.state["hero"]["mp"])
	if mp <= 0:
		return out
	var grid: Dictionary = game._search_grid(true)
	var cost: PackedInt32Array = grid["cost"]
	var objs: Dictionary = grid["objs"]
	var zone: PackedByteArray = grid["zone"]
	var guards := _guard_masks(game)
	var bits: int = game._IDX_BITS
	var mask: int = game._IDX_MASK
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	var order := PackedInt32Array()
	order.resize(n)
	order.fill(-1)
	# The moves that the preview's way to each tile costs, and 1 where that
	# way steps onto a guard or into the zone of a guard not met at the start.
	var moves := PackedInt32Array()
	moves.resize(n)
	var fight := PackedByteArray()
	fight.resize(n)
	var closed := PackedByteArray()
	closed.resize(n)
	# The order in which the search settled each tile, for ties at an object.
	var settled := PackedInt32Array()
	settled.resize(n)
	var settled_count := 0
	dist[si] = 0
	order[si] = 0
	var next_order := 1
	var heap: Array[int] = [si]
	while not heap.is_empty():
		var key: int = game._heap_pop(heap)
		var ci := key & mask
		var cd := key >> (bits * 2)
		if closed[ci] == 1 or cd != dist[ci]:
			continue
		closed[ci] = 1
		settled[ci] = settled_count
		settled_count += 1
		var cx := ci % w
		var cy := ci / w
		for d in game.DIRS8:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= World.HEIGHT:
				continue
			var ni := ny * w + nx
			var t := cost[ni]
			if t <= 0:
				continue
			var c := t
			var on_guard := false
			if objs.has(ni):
				if objs[ni]["type"] != "guard":
					continue
				c += 100
				on_guard = true
			var step := t
			if d.x != 0 and d.y != 0:
				if game._cost_at(cost, cx + d.x, cy) <= 0 and game._cost_at(cost, cx, cy + d.y) <= 0:
					continue
				c = int(round(c * 1.4))
				step = int(round(t * 1.4))
			if zone[ni] == 1:
				c += 20
			var nd: int = cd + c
			if dist[ni] < 0 or nd < dist[ni]:
				dist[ni] = nd
				moves[ni] = moves[ci] + step
				var enters: bool = (guards[ni] & ~guards[ci]) != 0
				fight[ni] = 1 if fight[ci] == 1 or on_guard or enters else 0
				if order[ni] < 0:
					order[ni] = next_order
					next_order += 1
				game._heap_push(heap, (nd << (bits * 2)) | (order[ni] << bits) | ni)
	for i in range(n):
		if closed[i] == 1 and fight[i] == 0 and moves[i] <= mp:
			out[i] = 1
	for i in objs:
		if objs[i]["type"] == "guard":
			continue
		var gx: int = i % w
		var gy: int = i / w
		if absi(gx - start.x) <= 1 and absi(gy - start.y) <= 1:
			out[i] = 1
			continue
		# `Game.find_path()` ends the way at the neighbour from which the step
		# onto the object weighs least. On a tie, the neighbour settled first wins.
		var best := -1
		var best_val := 0
		for d in game.DIRS8:
			var px: int = gx - d.x
			var py: int = gy - d.y
			if px < 0 or py < 0 or px >= w or py >= World.HEIGHT:
				continue
			var pi := py * w + px
			if closed[pi] == 0:
				continue
			var c := maxi(cost[i], 2)
			if d.x != 0 and d.y != 0:
				if game._cost_at(cost, px + d.x, py) <= 0 and game._cost_at(cost, px, py + d.y) <= 0:
					continue
				c = int(round(c * 1.4))
			var val: int = dist[pi] + c
			if best < 0 or val < best_val or (val == best_val and settled[pi] < settled[best]):
				best = pi
				best_val = val
		if best >= 0 and fight[best] == 0 and moves[best] <= mp:
			out[i] = 1
	return out

## One bit for each guard that the player has seen, set on every tile of
## that guard's zone. A step enters a zone when the new tile has a bit that
## the tile before it lacks, as in `Game.guards_on_path()`.
static func _guard_masks(game: Node) -> PackedInt64Array:
	var w := World.WIDTH
	var out := PackedInt64Array()
	out.resize(w * World.HEIGHT)
	var bit := 0
	for o in game.visible_objects():
		if not game.guard_seen(o):
			continue
		assert(bit < 63, "The map has more guards than a zone mask can hold.")
		var p: Vector2i = o["pos"]
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := p + Vector2i(dx, dy)
				if game._on_map(q):
					out[q.y * w + q.x] |= 1 << bit
		bit += 1
	return out

## Dashes along the border of the reach, in big-map pixels, as pairs of
## points for `draw_multiline()`. A border edge is drawn only between two
## explored tiles, so the line never shows what the fog hides. The line stops
## at the edge of the fog, because the hero may walk on into it.
static func border_dashes(game: Node, reach: PackedByteArray, tile: float, dash: float, gap: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var w := World.WIDTH
	var sides := [[Vector2i(1, 0), Vector2(1, 0), Vector2(1, 1)], [Vector2i(-1, 0), Vector2(0, 1), Vector2(0, 0)],
		[Vector2i(0, 1), Vector2(1, 1), Vector2(0, 1)], [Vector2i(0, -1), Vector2(0, 0), Vector2(1, 0)]]
	var period := dash + gap
	var count := int(floor(tile / period))
	var lead := (tile - count * period + gap) / 2.0
	for y in range(World.HEIGHT):
		for x in range(w):
			if reach[y * w + x] == 0 or not game.is_explored(Vector2i(x, y)):
				continue
			for s in sides:
				var q: Vector2i = Vector2i(x, y) + s[0]
				if not game._on_map(q) or not game.is_explored(q) or reach[q.y * w + q.x] == 1:
					continue
				var a: Vector2 = (Vector2(x, y) + s[1]) * tile
				var b: Vector2 = (Vector2(x, y) + s[2]) * tile
				var dir := (b - a).normalized()
				for k in range(count):
					var from := lead + k * period
					out.append(a + dir * from)
					out.append(a + dir * (from + dash))
	return out
