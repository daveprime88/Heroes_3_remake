extends RefCounted
## The static layer of the adventure map: ground, roads, trees, cliffs and
## buildings, in world pixels.
##
## The map view renders this layer once into a texture, so none of it costs
## anything per frame. Every placement comes from a hash of the tile position,
## so the same map looks the same on every launch and on every device.
## State changes (lit lanterns, the mended bridge, the opened fog road) are
## drawn on top by the map view, so the bake never needs to run again.

const MapArt := preload("res://ui/map/sprites.gd")
const TERRAIN := preload("res://ui/map/terrain.gdshader")

const TILE := 72.0
## Tiles baked outside the world on each side. The camera can show 1.5 tiles
## past the edge, and the fog there is soft, so the ground must exist.
const MARGIN := 1

## Sprites in draw order: {key, rect, flip, kind, district, cell}.
static var _props: Array = []
## Cobbled road runs as dense polylines in world pixels.
static var _roads: Array = []
static var _buildings: Array = []
static var _soft: Texture2D

# --- Tiles -----------------------------------------------------------------

## The tile at `p`, with positions off the map clamped to the nearest edge tile.
static func tile_at(p: Vector2i) -> String:
	return World.tile(Vector2i(clampi(p.x, 0, World.WIDTH - 1), clampi(p.y, 0, World.HEIGHT - 1)))

static func _inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < World.WIDTH and p.y < World.HEIGHT

## A road tile with open water above and below it is part of the breakwater.
static func is_pier(p: Vector2i) -> bool:
	return tile_at(p) == "=" and tile_at(p + Vector2i.UP) == "~" and tile_at(p + Vector2i.DOWN) == "~"

static func is_water(p: Vector2i) -> bool:
	var t := tile_at(p)
	return t == "~" or t == "b" or t == "w" or is_pier(p)

static func _roadish(p: Vector2i) -> bool:
	return _inside(p) and World.tile(p) in ["=", "w", "b", "f"]

## True where the painted road runs. This includes the fog road, which the map
## view covers with starry fog until the moth opens it, and single grass tiles
## that join a road to the bridge or the causeway.
static func is_road(p: Vector2i) -> bool:
	if not _inside(p):
		return false
	var t := World.tile(p)
	if t == "=":
		return not is_pier(p)
	if t == "f":
		return _roadish(p + Vector2i.UP) and _roadish(p + Vector2i.DOWN)
	if t in [".", ":", "T"]:
		return (_roadish(p + Vector2i.LEFT) and _roadish(p + Vector2i.RIGHT)) \
			or (_roadish(p + Vector2i.UP) and _roadish(p + Vector2i.DOWN))
	return false

## Stable pseudo-random value in [0, 1) for a tile and a salt.
static func hash01(x: int, y: int, k: int = 0) -> float:
	var h := (x * 374761393 + y * 668265263 + k * 1442695040 + 1013904223) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h % 100000) / 100000.0

## A soft round brush: white in the centre, transparent at the edge. Tint it
## with a modulate colour for shadows, glows and light pools.
static func soft() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 64
		t.height = 64
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_soft = t
	return _soft

## Two RGBA images with one texel per tile, for the terrain shader.
## A: water, sand, rock, forest. B: marsh, woods, meadow, road and yards.
static func tile_textures() -> Array:
	var a := Image.create(World.WIDTH, World.HEIGHT, false, Image.FORMAT_RGBA8)
	var b := Image.create(World.WIDTH, World.HEIGHT, false, Image.FORMAT_RGBA8)
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			var p := Vector2i(x, y)
			var t := World.tile(p)
			var sand := t == "s" or (t == "=" and tile_at(p + Vector2i.UP) == "s" and tile_at(p + Vector2i.DOWN) == "s")
			a.set_pixel(x, y, Color(1.0 if is_water(p) else 0.0, 1.0 if sand else 0.0,
				1.0 if t == "^" else 0.0, 1.0 if t == "F" else 0.0))
			var road := 1.0 if is_road(p) else (0.55 if t == "h" or t == "H" else 0.0)
			b.set_pixel(x, y, Color(1.0 if t == "m" else 0.0, 1.0 if t == "T" else 0.0,
				1.0 if t == ":" else 0.0, road))
	return [ImageTexture.create_from_image(a), ImageTexture.create_from_image(b)]

## A material that paints the ground (mode 0) or the water mask (mode 1).
static func terrain_material(mode: int, textures: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TERRAIN
	m.set_shader_parameter("tiles_a", textures[0])
	m.set_shader_parameter("tiles_b", textures[1])
	m.set_shader_parameter("grid", Vector2(World.WIDTH, World.HEIGHT))
	m.set_shader_parameter("tile", TILE)
	m.set_shader_parameter("mode", mode)
	return m

## The world rectangle the bake covers, margin included.
static func bake_rect() -> Rect2:
	var m := Vector2(MARGIN, MARGIN) * TILE
	return Rect2(-m, Vector2(World.WIDTH, World.HEIGHT) * TILE + m * 2.0)

# --- Layout ----------------------------------------------------------------

## Sprite placements. The map view reads the buildings to light them.
static func props() -> Array:
	if _props.is_empty():
		_layout_props()
	return _props

## The houses, the castle, the mill and the lighthouse, which light up.
static func buildings() -> Array:
	if _buildings.is_empty():
		for pr in props():
			if pr["kind"] in ["house", "town", "mill", "lighthouse"]:
				_buildings.append(pr)
	return _buildings

## The first building of a kind ("town", "mill" or "lighthouse"), or {}.
static func building(kind: String) -> Dictionary:
	for pr in buildings():
		if pr["kind"] == kind:
			return pr
	return {}

static func roads() -> Array:
	if _roads.is_empty():
		_layout_roads()
	return _roads

static func _add_prop(key: String, foot: Vector2, h: float, flip: bool, kind: String, cell: Vector2i, district: int = 0) -> void:
	var tex := MapArt.scenery(key)
	if tex == null:
		return
	var sz := tex.get_size()
	var w := h * sz.x / sz.y
	# Trees and peaks vary a little in tone, so repeated sprites read as a
	# landscape rather than as copies.
	var tint := Color.WHITE
	if kind in ["forest", "woods", "cliff"]:
		var v := lerpf(0.8, 1.04, hash01(cell.x, cell.y, 40))
		var warm := lerpf(-0.05, 0.05, hash01(cell.x, cell.y, 41))
		tint = Color(v + warm, v, v - warm)
		if kind == "cliff":
			w *= lerpf(0.88, 1.14, hash01(cell.x, cell.y, 42))
	_props.append({"key": key, "rect": Rect2(foot.x - w / 2.0, foot.y - h, w, h), "flip": flip,
		"kind": kind, "district": district, "cell": cell, "foot": foot, "tint": tint})

static func _district(x: int) -> int:
	return 1 if x < 14 else (2 if x < 23 else 3)

static func _layout_props() -> void:
	_props = []
	for y in range(-MARGIN, World.HEIGHT + MARGIN):
		for x in range(-MARGIN, World.WIDTH + MARGIN):
			var p := Vector2i(x, y)
			var t := tile_at(p)
			var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * TILE
			var r0 := hash01(x, y, 1)
			var r1 := hash01(x, y, 2)
			var r2 := hash01(x, y, 3)
			var flip := hash01(x, y, 4) < 0.5
			match t:
				"F":
					var oak := r0 > 0.74
					var h := lerpf(112.0, 140.0, r1) if oak else lerpf(118.0, 152.0, r1)
					_add_prop("oak" if oak else "pines", c + Vector2((r2 - 0.5) * 30.0, 30.0 + (r0 - 0.5) * 16.0), h, flip, "forest", p)
				"T":
					var pine := r0 > 0.62
					var h2 := lerpf(70.0, 92.0, r1)
					_add_prop("pines" if pine else "oak", c + Vector2((r2 - 0.5) * 22.0, 28.0 + (r0 - 0.5) * 10.0), h2, flip, "woods", p)
				"^":
					# Pines at the foot of the cliffs, on the side facing the meadow.
					for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
						if tile_at(p + d) in [".", ":", "T"] and r0 < 0.42:
							_add_prop("pines", c + Vector2(d) * 30.0 + Vector2((r2 - 0.5) * 16.0, 30.0), lerpf(58.0, 78.0, r1), flip, "woods", p)
							break
				"h":
					if not _inside(p):
						continue
					var key := "fishery" if x >= 26 and r0 < 0.6 else "cottage"
					var h4 := lerpf(80.0, 92.0, r1) * (0.92 if key == "fishery" else 1.0)
					_add_prop(key, c + Vector2((r2 - 0.5) * 10.0, 32.0), h4, flip, "house", p, _district(x))
	_layout_mountains()
	_add_prop("town", (Vector2(World.TOWN) + Vector2(0.5, 1.0)) * TILE + Vector2(2, 10), 178.0, false, "town", World.TOWN, 1)
	var mill := World.object_by_id("lantern_mill")
	if not mill.is_empty():
		var mp: Vector2i = mill["pos"]
		_add_prop("mill", (Vector2(mp) + Vector2(0.5, 1.0)) * TILE + Vector2(14, 4), 150.0, false, "mill", mp, 2)
	var beacon := World.object_by_id("lantern_breakwater")
	if not beacon.is_empty():
		var bp: Vector2i = beacon["pos"]
		_add_prop("lighthouse", (Vector2(bp) + Vector2(0.5, 0.0)) * TILE + Vector2(12, 16), 150.0, false, "lighthouse", bp, 3)
	_props.sort_custom(func(a, b): return a["foot"].y < b["foot"].y)

## Cliffs as a range of peaks of different sizes. Each peak covers the tiles
## under its body, and a cliff tile that no peak covers yet gets its own. Tiles
## beside water get low peaks, so the inlet and the tide road stay visible.
static func _layout_mountains() -> void:
	var rocks: Array = []
	for y in range(-MARGIN, World.HEIGHT + MARGIN):
		for x in range(-MARGIN, World.WIDTH + MARGIN):
			if tile_at(Vector2i(x, y)) == "^":
				rocks.append(Vector2i(x, y))
	rocks.sort_custom(func(a, b): return hash01(a.x, a.y, 30) < hash01(b.x, b.y, 30))
	var covered := {}
	var tex := MapArt.scenery("cliffs")
	if tex == null:
		return
	var aspect := tex.get_size().x / tex.get_size().y
	for p: Vector2i in rocks:
		if covered.has(p):
			continue
		var n := 0
		var wet := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := tile_at(p + Vector2i(dx, dy))
				if q == "^":
					n += 1
				elif q == "~" or q == "w":
					wet = true
		var r := hash01(p.x, p.y, 31)
		var h := lerpf(165.0, 245.0, r) if n >= 8 else lerpf(105.0, 150.0, r)
		if wet:
			h = lerpf(70.0, 92.0, r)
		var c := (Vector2(p) + Vector2(0.5, 0.5)) * TILE
		var foot := c + Vector2((hash01(p.x, p.y, 32) - 0.5) * 44.0, 32.0 + (hash01(p.x, p.y, 33) - 0.5) * 22.0)
		_add_prop("cliffs", foot, h, hash01(p.x, p.y, 34) < 0.5, "cliff", p)
		var w := h * aspect
		var body := foot - Vector2(0, h * 0.3)
		for dy in range(-3, 2):
			for dx in range(-2, 3):
				var q2 := p + Vector2i(dx, dy)
				var qc := (Vector2(q2) + Vector2(0.5, 0.5)) * TILE
				var e := Vector2((qc.x - body.x) / (w * 0.44), (qc.y - body.y) / (h * 0.42))
				if e.length() <= 1.0:
					covered[q2] = true

## Joins road tiles into chains and smooths each chain into a winding curve.
static func _layout_roads() -> void:
	_roads = []
	var nodes := {}
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			var p := Vector2i(x, y)
			var t := World.tile(p)
			if is_road(p) or t in ["b", "w", "H"] or is_pier(p):
				nodes[p] = true
	var adj := {}
	for p in nodes:
		var n: Array = []
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			if nodes.has(p + d):
				n.append(p + d)
		for d in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			if nodes.has(p + d) and not nodes.has(p + Vector2i(d.x, 0)) and not nodes.has(p + Vector2i(0, d.y)):
				n.append(p + d)
		adj[p] = n
	var used := {}
	var chains: Array = []
	for pass_i in range(2):
		for p in adj:
			if pass_i == 0 and adj[p].size() == 2:
				continue
			for q in adj[p]:
				if used.has(_edge(p, q)):
					continue
				used[_edge(p, q)] = true
				var chain: Array = [p, q]
				var prev: Vector2i = p
				var cur: Vector2i = q
				while adj[cur].size() == 2:
					var nxt: Vector2i = adj[cur][0] if adj[cur][1] == prev else adj[cur][1]
					if used.has(_edge(cur, nxt)):
						break
					used[_edge(cur, nxt)] = true
					chain.append(nxt)
					prev = cur
					cur = nxt
				chains.append(chain)
	for chain in chains:
		var pts := PackedVector2Array()
		for i in range(chain.size()):
			var cell: Vector2i = chain[i]
			var c := (Vector2(cell) + Vector2(0.5, 0.5)) * TILE
			var t := World.tile(cell)
			if t == "H":
				c += Vector2(10, 16)
			elif i > 0 and i < chain.size() - 1 and not is_water(cell):
				var dir := (Vector2(chain[i + 1]) - Vector2(chain[i - 1])).normalized()
				c += Vector2(-dir.y, dir.x) * (hash01(cell.x, cell.y, 9) - 0.5) * 18.0
			pts.append(c)
		var smooth := _catmull(pts, 9)
		var run := PackedVector2Array()
		for q in smooth:
			var cell2 := Vector2i((q / TILE).floor())
			if is_water(cell2):
				if run.size() >= 2:
					_roads.append(run)
				run = PackedVector2Array()
			else:
				run.append(q)
		if run.size() >= 2:
			_roads.append(run)

static func _edge(a: Vector2i, b: Vector2i) -> String:
	if a.x < b.x or (a.x == b.x and a.y < b.y):
		return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]
	return "%d,%d|%d,%d" % [b.x, b.y, a.x, a.y]

static func _catmull(pts: PackedVector2Array, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 2:
		return pts
	for i in range(pts.size() - 1):
		var p0 := pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(i + 2, pts.size() - 1)]
		for s in range(steps):
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[pts.size() - 1])
	return out

# --- Drawing ---------------------------------------------------------------

## Draws everything above the shader ground: small details, roads, then the
## sprites from back to front. With `silhouette`, only the sprites are drawn,
## in black, to cut them out of the water mask.
static func draw_decor(ci: CanvasItem, silhouette: bool) -> void:
	if not silhouette:
		_draw_ground_details(ci)
		for run in roads():
			_draw_road(ci, run)
	_draw_breakwater(ci, silhouette)
	var sh := soft()
	for pr in props():
		var tex := MapArt.scenery(pr["key"])
		var r: Rect2 = pr["rect"]
		if silhouette:
			_draw_flipped(ci, tex, r, pr["flip"], Color(0, 0, 0, 1))
			continue
		var foot: Vector2 = pr["foot"]
		var sw := r.size.x * (0.86 if pr["kind"] != "cliff" else 0.95)
		ci.draw_texture_rect(sh, Rect2(foot.x - sw / 2.0, foot.y - r.size.y * 0.1, sw, r.size.y * 0.2), false, Color(0, 0, 0, 0.42))
		_draw_flipped(ci, tex, r, pr["flip"], pr["tint"])

static func _draw_flipped(ci: CanvasItem, tex: Texture2D, r: Rect2, flip: bool, mod: Color) -> void:
	if flip:
		ci.draw_set_transform(Vector2(r.position.x * 2.0 + r.size.x, 0), 0.0, Vector2(-1, 1))
		ci.draw_texture_rect(tex, r, false, mod)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		ci.draw_texture_rect(tex, r, false, mod)

## The stone breakwater: road tiles that run out into the sea.
static func _draw_breakwater(ci: CanvasItem, silhouette: bool) -> void:
	var cells: Array = []
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			if is_pier(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	if cells.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var x0 := float(cells[0].x) * TILE - 10.0
	var x1 := float(cells[cells.size() - 1].x + 1) * TILE + TILE * 0.8
	var y := float(cells[0].y) * TILE + 16.0
	var h := 40.0
	if silhouette:
		ci.draw_rect(Rect2(x0, y - 6, x1 - x0, h + 16), Color(0, 0, 0))
		return
	ci.draw_rect(Rect2(x0, y + 6, x1 - x0, h), Color(0.0, 0.05, 0.12, 0.4))
	var bx := x0
	while bx < x1:
		ci.draw_circle(Vector2(bx, y + h + rng.randf_range(0, 3)), rng.randf_range(4, 8), Color(0.9, 0.96, 1.0, 0.55))
		ci.draw_circle(Vector2(bx + 6, y - rng.randf_range(0, 2)), rng.randf_range(3, 6), Color(0.9, 0.96, 1.0, 0.4))
		bx += rng.randf_range(7, 12)
	ci.draw_rect(Rect2(x0, y, x1 - x0, h), Color(0.22, 0.21, 0.2))
	for course in range(3):
		var cy := y + 1.0 + course * 13.0
		var cx := x0 + 1.0 - (course % 2) * 10.0
		while cx < x1 - 1.0:
			var bw := rng.randf_range(16, 28)
			var a := maxf(cx, x0 + 1.0)
			var b := minf(cx + bw - 1.5, x1 - 1.0)
			if b > a:
				var g := rng.randf_range(0.5, 0.66)
				var col := Color(g, g * 0.97, g * 0.92)
				ci.draw_rect(Rect2(a, cy, b - a, 11.5), col)
				ci.draw_rect(Rect2(a, cy, b - a, 2.5), col.lightened(0.22))
			cx += bw
	for i in range(int((x1 - x0) / 56.0)):
		var bp := Vector2(x0 + 26 + i * 56, y + 4)
		ci.draw_circle(bp + Vector2(1, 1.5), 3.6, Color(0, 0, 0, 0.4))
		ci.draw_circle(bp, 3.2, Color(0.28, 0.2, 0.12))

const FLOWERS := [Color(0.98, 0.96, 0.9), Color(0.98, 0.84, 0.3), Color(0.96, 0.6, 0.76),
	Color(0.74, 0.58, 0.98), Color(0.92, 0.32, 0.26), Color(0.55, 0.7, 1.0)]

static func _draw_ground_details(ci: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	var dark := PackedVector2Array()
	var light := PackedVector2Array()
	var reed := PackedVector2Array()
	var dry := PackedVector2Array()
	var sh := soft()
	for y in range(-MARGIN, World.HEIGHT + MARGIN):
		for x in range(-MARGIN, World.WIDTH + MARGIN):
			var p := Vector2i(x, y)
			var t := tile_at(p)
			if is_pier(p):
				continue
			var o := Vector2(x, y) * TILE
			rng.seed = int(hash01(x, y, 21) * 2147483646.0) + 1
			var near_water := false
			var near_rock := false
			for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if is_water(p + d) and tile_at(p + d) != "w":
					near_water = true
				if tile_at(p + d) == "^":
					near_rock = true
			match t:
				".", ":", "T", "h", "=":
					var tufts := rng.randi_range(4, 8) if t != "=" else 2
					for i in range(tufts):
						var base := o + Vector2(rng.randf_range(4, 68), rng.randf_range(8, 70))
						var buf := dark if rng.randf() < 0.55 else light
						for k in range(rng.randi_range(3, 5)):
							var a := rng.randf_range(-0.7, 0.7)
							var l := rng.randf_range(4.5, 9.5)
							buf.append(base + Vector2(k - 2, 0) * 1.2)
							buf.append(base + Vector2(sin(a), -cos(a)) * l)
					if t == ":" or (t == "." and rng.randf() < 0.32):
						var clusters := rng.randi_range(5, 9) if t == ":" else rng.randi_range(1, 2)
						for i in range(clusters):
							var cc := o + Vector2(rng.randf_range(8, 64), rng.randf_range(8, 64))
							var col: Color = FLOWERS[rng.randi() % FLOWERS.size()]
							for k in range(rng.randi_range(3, 6)):
								var fp := cc + Vector2(rng.randf_range(-7, 7), rng.randf_range(-5, 5))
								ci.draw_circle(fp + Vector2(0.5, 1.0), 2.4, Color(0.08, 0.18, 0.05, 0.6))
								ci.draw_circle(fp, 2.2, col)
								if rng.randf() < 0.5:
									ci.draw_circle(fp, 0.8, Color(0.95, 0.8, 0.25))
					if t == "." and rng.randf() < 0.13:
						_draw_bush(ci, o + Vector2(rng.randf_range(14, 58), rng.randf_range(18, 62)), rng.randf_range(6.5, 10.0), rng)
					for i in range(rng.randi_range(0, 2) + (2 if near_rock else 0)):
						var pp := o + Vector2(rng.randf_range(6, 66), rng.randf_range(6, 66))
						var pr := rng.randf_range(1.4, 2.6) * (2.0 if near_rock and rng.randf() < 0.4 else 1.0)
						_draw_pebble(ci, pp, pr, rng)
					if near_water:
						for i in range(rng.randi_range(2, 4)):
							_add_reeds(reed, dry, o + Vector2(rng.randf_range(6, 66), rng.randf_range(10, 66)), rng)
				"m":
					for i in range(rng.randi_range(10, 15)):
						_add_reeds(reed, dry, o + Vector2(rng.randf_range(2, 70), rng.randf_range(8, 70)), rng)
					for i in range(rng.randi_range(2, 4)):
						var lp := o + Vector2(rng.randf_range(8, 64), rng.randf_range(8, 64))
						ci.draw_circle(lp, rng.randf_range(2.5, 4.0), Color(0.24, 0.42, 0.18))
						if rng.randf() < 0.4:
							ci.draw_circle(lp + Vector2(1, -1), 1.3, Color(0.95, 0.88, 0.95))
				"s":
					for i in range(rng.randi_range(2, 5)):
						var sp := o + Vector2(rng.randf_range(4, 68), rng.randf_range(4, 68))
						ci.draw_circle(sp, rng.randf_range(1.0, 1.9), Color(0.97, 0.93, 0.86) if rng.randf() < 0.6 else Color(0.92, 0.7, 0.66))
					if rng.randf() < 0.25:
						var dp := o + Vector2(rng.randf_range(10, 60), rng.randf_range(10, 60))
						var da := Vector2.from_angle(rng.randf_range(-0.6, 0.6)) * rng.randf_range(7, 13)
						ci.draw_line(dp - da + Vector2(0, 1.5), dp + da + Vector2(0, 1.5), Color(0, 0, 0, 0.25), 3.5)
						ci.draw_line(dp - da, dp + da, Color(0.55, 0.42, 0.3), 3.0)
					if tile_at(p + Vector2i.LEFT) in [".", ":", "T", "h"]:
						for i in range(rng.randi_range(1, 3)):
							var bp := o + Vector2(rng.randf_range(2, 18), rng.randf_range(8, 66))
							for k in range(4):
								var a2 := rng.randf_range(-0.6, 0.6)
								light.append(bp)
								light.append(bp + Vector2(sin(a2), -cos(a2)) * rng.randf_range(5, 9))
				"F":
					for i in range(2):
						ci.draw_texture_rect(sh, Rect2(o + Vector2(rng.randf_range(-10, 40), rng.randf_range(-10, 40)), Vector2(44, 44)), false, Color(0.02, 0.07, 0.02, 0.4))
	if dark.size() > 0:
		ci.draw_multiline(dark, Color(0.1, 0.22, 0.07, 0.85), 1.3)
	if light.size() > 0:
		ci.draw_multiline(light, Color(0.5, 0.66, 0.24, 0.8), 1.2)
	if reed.size() > 0:
		ci.draw_multiline(reed, Color(0.36, 0.45, 0.17), 1.6)
	if dry.size() > 0:
		ci.draw_multiline(dry, Color(0.66, 0.6, 0.3), 1.4)

static func _add_reeds(green: PackedVector2Array, dry: PackedVector2Array, base: Vector2, rng: RandomNumberGenerator) -> void:
	for k in range(rng.randi_range(3, 6)):
		var a := rng.randf_range(-0.35, 0.35)
		var l := rng.randf_range(8.0, 15.0)
		var buf := green if rng.randf() < 0.7 else dry
		var b := base + Vector2((k - 2) * 1.6, 0)
		buf.append(b)
		buf.append(b + Vector2(sin(a), -cos(a)) * l)

static func _draw_bush(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	ci.draw_texture_rect(soft(), Rect2(c + Vector2(-r * 1.5, r * 0.2), Vector2(r * 3.2, r * 1.3)), false, Color(0, 0, 0, 0.45))
	var lobes := [Vector2(-0.6, 0.1), Vector2(0.55, 0.15), Vector2(0, -0.35), Vector2(-0.15, 0.3)]
	for l in lobes:
		ci.draw_circle(c + l * r, r * 0.78, Color(0.09, 0.23, 0.08))
	for l in lobes:
		ci.draw_circle(c + l * r + Vector2(-0.12, -0.18) * r, r * 0.55, Color(0.2, 0.4, 0.13))
	ci.draw_circle(c + Vector2(-0.3, -0.5) * r, r * 0.3, Color(0.38, 0.56, 0.2))
	if rng.randf() < 0.45:
		var bc: Color = [Color(0.9, 0.25, 0.25), Color(0.98, 0.95, 0.9), Color(0.95, 0.75, 0.3)][rng.randi() % 3]
		for i in range(3):
			ci.draw_circle(c + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.5, 0.3)) * r, 1.4, bc)

static func _draw_pebble(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	var g := rng.randf_range(0.5, 0.66)
	ci.draw_circle(c + Vector2(0.6, 0.9), r * 1.05, Color(0, 0, 0, 0.35))
	ci.draw_circle(c, r, Color(g, g * 0.97, g * 0.92))
	ci.draw_circle(c - Vector2(r, r) * 0.3, r * 0.4, Color(g + 0.2, g + 0.19, g + 0.16))

const COBBLES := [Color(0.64, 0.6, 0.53), Color(0.55, 0.51, 0.45), Color(0.72, 0.67, 0.58), Color(0.6, 0.53, 0.43)]

static func _draw_road(ci: CanvasItem, run: PackedVector2Array) -> void:
	ci.draw_polyline(run, Color(0.15, 0.12, 0.07, 0.5), 33.0, true)
	ci.draw_polyline(run, Color(0.38, 0.31, 0.21), 28.0, true)
	ci.draw_polyline(run, Color(0.5, 0.43, 0.31), 23.0, true)
	for end in [run[0], run[run.size() - 1]]:
		ci.draw_circle(end, 11.5, Color(0.5, 0.43, 0.31))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(run[0].x * 31.0 + run[0].y * 17.0) + 7
	var dist := 0.0
	var next := 0.0
	for i in range(run.size() - 1):
		var a := run[i]
		var b := run[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.001:
			continue
		var tdir := (b - a) / seg
		var n := Vector2(-tdir.y, tdir.x)
		while next <= dist + seg:
			var at := a + tdir * (next - dist)
			for k in [-1.5, -0.5, 0.5, 1.5]:
				if rng.randf() < 0.09:
					continue
				var cp: Vector2 = at + n * (k * 5.4 + rng.randf_range(-0.9, 0.9)) + tdir * rng.randf_range(-1.6, 1.6)
				var r := rng.randf_range(2.3, 3.2)
				var col: Color = COBBLES[rng.randi() % COBBLES.size()]
				col = col.lightened(rng.randf_range(-0.08, 0.1))
				ci.draw_circle(cp + Vector2(0.6, 0.9), r + 0.6, Color(0.16, 0.12, 0.08, 0.7))
				ci.draw_circle(cp, r, col)
				if rng.randf() < 0.5:
					ci.draw_circle(cp - Vector2(0.9, 0.9), r * 0.38, col.lightened(0.3))
			next += 5.6
		dist += seg
