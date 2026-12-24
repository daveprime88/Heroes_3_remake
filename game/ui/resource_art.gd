class_name ResourceArt
extends RefCounted
## Pictures for the three materials, their sites and the loose finds.
##
## The painted sheet in assets/art/resources.png comes first. A key that the
## sheet lacks gets a simple picture drawn here, so every screen has a
## picture before the painting arrives. `drawn` gives the drawn picture
## alone, for a check of the fallback.

const Art := preload("res://assets/art/art.gd")

## Every key: the three sites, the log desk, the three materials and a page.
const KEYS := ["sawmill", "quarry", "foundry", "log_desk", "timber", "stone", "bronze", "log_page"]

## The picture for each material's site and for each kind of find.
const SITE_KEY := {"timber": "sawmill", "stone": "quarry", "bronze": "foundry"}

## A colour for each material, for marks too small for a picture.
const TINT := {"timber": Color(0.82, 0.56, 0.3), "stone": Color(0.72, 0.78, 0.86), "bronze": Color(0.9, 0.48, 0.28)}

## The size of a drawn picture. It is drawn at SUPER times this size and
## scaled down, which smooths its edges.
const SIZE := 128
const SUPER := 3

const INK := Color(0.16, 0.1, 0.06)

static var _drawn := {}

## The picture for `key`, or null for an unknown key.
static func texture(key: String) -> Texture2D:
	var painted: Texture2D = Art.find(key)
	if painted != null:
		return painted
	return drawn(key)

## The picture of what a find gives: a material, or a log page for
## experience.
static func find_key(o: Dictionary) -> String:
	for k in o.get("gives", {}):
		return "log_page" if k == "xp" else String(k)
	return ""

## The drawn stand-in for `key`, made once.
static func drawn(key: String) -> Texture2D:
	if not key in KEYS:
		return null
	if not _drawn.has(key):
		var img := Image.create(SIZE * SUPER, SIZE * SUPER, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		match key:
			"timber": _timber(img)
			"stone": _stone(img)
			"bronze": _bronze(img)
			"log_page": _page(img)
			"sawmill": _sawmill(img)
			"quarry": _quarry(img)
			"foundry": _foundry(img)
			"log_desk": _desk(img)
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		_drawn[key] = ImageTexture.create_from_image(img)
	return _drawn[key]

# --- Shapes ------------------------------------------------------------------

## Fills the polygon `pts`, given in 0..1 of the picture, with `col`.
static func _fill(img: Image, pts: PackedVector2Array, col: Color) -> void:
	var s := float(img.get_width())
	var lo := 1e9
	var hi := -1e9
	for p in pts:
		lo = minf(lo, p.y * s)
		hi = maxf(hi, p.y * s)
	var n := pts.size()
	for y in range(maxi(0, int(lo)), mini(img.get_height(), int(ceil(hi)))):
		var yc := y + 0.5
		var xs: Array[float] = []
		for i in n:
			var a := pts[i] * s
			var b := pts[(i + 1) % n] * s
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) * (b.x - a.x) / (b.y - a.y))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			var x0 := clampi(int(round(xs[k])), 0, img.get_width())
			var x1 := clampi(int(round(xs[k + 1])), 0, img.get_width())
			if x1 > x0:
				img.fill_rect(Rect2i(x0, y, x1 - x0, 1), col)

## The polygon grown by `d` away from its centre, for a dark edge.
static func _grow(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= pts.size()
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + (p - c).normalized() * d)
	return out

## A polygon with a dark edge.
static func _shape(img: Image, pts: PackedVector2Array, col: Color, edge := 0.014) -> void:
	_fill(img, _grow(pts, edge), INK)
	_fill(img, pts, col)

static func _ring(c: Vector2, rx: float, ry: float, steps := 28) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps:
		var a := TAU * i / steps
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out

static func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])

## A thick line from `a` to `b`.
static func _bar(img: Image, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var side := (b - a).normalized().orthogonal() * w / 2.0
	_shape(img, PackedVector2Array([a + side, b + side, b - side, a - side]), col, 0.01)

# --- Materials -----------------------------------------------------------------

## A log lying across the picture, its cut end facing us at `end`.
static func _log(img: Image, end: Vector2, r: float, length: float) -> void:
	var bark := Color(0.47, 0.29, 0.15)
	_shape(img, PackedVector2Array([end + Vector2(0, -r), end + Vector2(length, -r * 0.8), end + Vector2(length, r * 0.8), end + Vector2(0, r)]), bark)
	_fill(img, _rect(end.x, end.y - r * 0.35, length, r * 0.18), Color(0.36, 0.21, 0.1))
	_shape(img, _ring(end, r * 0.72, r), Color(0.93, 0.8, 0.58))
	_fill(img, _ring(end, r * 0.45, r * 0.62), Color(0.84, 0.66, 0.42))
	_fill(img, _ring(end, r * 0.16, r * 0.22), Color(0.66, 0.46, 0.26))

static func _timber(img: Image) -> void:
	_log(img, Vector2(0.27, 0.66), 0.16, 0.5)
	_log(img, Vector2(0.53, 0.66), 0.16, 0.36)
	_log(img, Vector2(0.4, 0.38), 0.16, 0.42)
	_fill(img, _rect(0.62, 0.3, 0.05, 0.52), Color(0.82, 0.68, 0.42))

## A dressed block, seen from the front and a little from above.
static func _block(img: Image, x: float, y: float, w: float, h: float) -> void:
	var top := h * 0.3
	_shape(img, PackedVector2Array([Vector2(x, y + top), Vector2(x + w, y + top), Vector2(x + w, y + h), Vector2(x, y + h)]), Color(0.52, 0.58, 0.66))
	_shape(img, PackedVector2Array([Vector2(x + w * 0.12, y), Vector2(x + w * 1.08, y), Vector2(x + w, y + top), Vector2(x, y + top)]), Color(0.74, 0.79, 0.85))
	_fill(img, _rect(x + w * 0.08, y + top + h * 0.08, w * 0.3, h * 0.08), Color(0.62, 0.68, 0.75))

static func _stone(img: Image) -> void:
	_block(img, 0.1, 0.5, 0.38, 0.34)
	_block(img, 0.52, 0.5, 0.38, 0.34)
	_block(img, 0.3, 0.18, 0.4, 0.34)

## A bronze ingot, wider at the base.
static func _ingot(img: Image, x: float, y: float, w: float, h: float) -> void:
	var top := h * 0.4
	_shape(img, PackedVector2Array([Vector2(x, y + h), Vector2(x + w, y + h), Vector2(x + w * 0.88, y + top), Vector2(x + w * 0.12, y + top)]), Color(0.62, 0.3, 0.16))
	_shape(img, PackedVector2Array([Vector2(x + w * 0.12, y + top), Vector2(x + w * 0.88, y + top), Vector2(x + w * 0.8, y), Vector2(x + w * 0.2, y)]), Color(0.86, 0.5, 0.3))

static func _bronze(img: Image) -> void:
	_ingot(img, 0.1, 0.52, 0.62, 0.3)
	_ingot(img, 0.3, 0.28, 0.62, 0.3)
	# A small bell stamped into the top ingot.
	var b := Vector2(0.61, 0.33)
	_fill(img, PackedVector2Array([b + Vector2(-0.05, 0.06), b + Vector2(-0.035, -0.02), b + Vector2(0, -0.04), b + Vector2(0.035, -0.02), b + Vector2(0.05, 0.06)]), Color(0.42, 0.18, 0.09))

static func _page(img: Image) -> void:
	_shape(img, PackedVector2Array([Vector2(0.2, 0.14), Vector2(0.68, 0.14), Vector2(0.8, 0.26), Vector2(0.8, 0.86), Vector2(0.2, 0.86)]), Color(0.95, 0.89, 0.74))
	_fill(img, PackedVector2Array([Vector2(0.68, 0.14), Vector2(0.8, 0.26), Vector2(0.68, 0.26)]), Color(0.83, 0.74, 0.56))
	for i in 4:
		_fill(img, _rect(0.28, 0.3 + i * 0.1, 0.4 - (0.12 if i == 3 else 0.0), 0.025), Color(0.55, 0.45, 0.33))
	_shape(img, _ring(Vector2(0.62, 0.72), 0.13, 0.13), Color(0.18, 0.33, 0.78))
	_fill(img, _ring(Vector2(0.6, 0.7), 0.06, 0.06), Color(0.36, 0.52, 0.92))

# --- Sites -----------------------------------------------------------------------

## A small patch of grass and stones under a site.
static func _ground(img: Image) -> void:
	_shape(img, _ring(Vector2(0.5, 0.84), 0.44, 0.11), Color(0.36, 0.52, 0.24))
	_fill(img, _ring(Vector2(0.3, 0.86), 0.05, 0.03), Color(0.58, 0.58, 0.55))
	_fill(img, _ring(Vector2(0.75, 0.83), 0.04, 0.025), Color(0.58, 0.58, 0.55))

static func _sawmill(img: Image) -> void:
	_ground(img)
	_shape(img, _rect(0.36, 0.42, 0.5, 0.4), Color(0.6, 0.4, 0.22))
	_shape(img, PackedVector2Array([Vector2(0.3, 0.44), Vector2(0.61, 0.2), Vector2(0.92, 0.44)]), Color(0.42, 0.25, 0.14))
	_fill(img, _rect(0.56, 0.58, 0.12, 0.24), Color(0.24, 0.14, 0.08))
	_shape(img, _ring(Vector2(0.26, 0.6), 0.2, 0.2), Color(0.5, 0.34, 0.2))
	_fill(img, _ring(Vector2(0.26, 0.6), 0.14, 0.14), Color(0.33, 0.22, 0.12))
	for i in 4:
		var a := PI * i / 4.0
		_bar(img, Vector2(0.26, 0.6) + Vector2(cos(a), sin(a)) * 0.19, Vector2(0.26, 0.6) - Vector2(cos(a), sin(a)) * 0.19, 0.03, Color(0.66, 0.47, 0.28))
	_log(img, Vector2(0.72, 0.86), 0.05, 0.2)

static func _quarry(img: Image) -> void:
	_ground(img)
	_shape(img, PackedVector2Array([Vector2(0.08, 0.82), Vector2(0.12, 0.36), Vector2(0.3, 0.3), Vector2(0.34, 0.5), Vector2(0.52, 0.48), Vector2(0.56, 0.66), Vector2(0.74, 0.66), Vector2(0.78, 0.82)]), Color(0.8, 0.78, 0.68))
	_fill(img, PackedVector2Array([Vector2(0.12, 0.36), Vector2(0.3, 0.3), Vector2(0.32, 0.4), Vector2(0.14, 0.44)]), Color(0.92, 0.9, 0.82))
	_bar(img, Vector2(0.82, 0.84), Vector2(0.82, 0.18), 0.04, Color(0.56, 0.38, 0.2))
	_bar(img, Vector2(0.82, 0.2), Vector2(0.5, 0.14), 0.035, Color(0.56, 0.38, 0.2))
	_bar(img, Vector2(0.54, 0.16), Vector2(0.54, 0.3), 0.012, Color(0.3, 0.25, 0.2))
	_block(img, 0.46, 0.3, 0.16, 0.13)

static func _foundry(img: Image) -> void:
	_ground(img)
	_shape(img, _rect(0.66, 0.12, 0.1, 0.32), Color(0.5, 0.26, 0.2))
	_shape(img, _rect(0.18, 0.42, 0.64, 0.4), Color(0.64, 0.32, 0.24))
	_shape(img, PackedVector2Array([Vector2(0.12, 0.44), Vector2(0.3, 0.26), Vector2(0.7, 0.26), Vector2(0.88, 0.44)]), Color(0.3, 0.6, 0.5))
	_fill(img, PackedVector2Array([Vector2(0.38, 0.82), Vector2(0.38, 0.62), Vector2(0.44, 0.55), Vector2(0.56, 0.55), Vector2(0.62, 0.62), Vector2(0.62, 0.82)]), Color(1.0, 0.55, 0.16))
	_fill(img, PackedVector2Array([Vector2(0.43, 0.82), Vector2(0.43, 0.66), Vector2(0.5, 0.6), Vector2(0.57, 0.66), Vector2(0.57, 0.82)]), Color(1.0, 0.82, 0.4))

static func _desk(img: Image) -> void:
	_bar(img, Vector2(0.24, 0.56), Vector2(0.18, 0.9), 0.035, Color(0.44, 0.27, 0.14))
	_bar(img, Vector2(0.76, 0.56), Vector2(0.82, 0.9), 0.035, Color(0.44, 0.27, 0.14))
	_shape(img, PackedVector2Array([Vector2(0.1, 0.58), Vector2(0.9, 0.58), Vector2(0.84, 0.48), Vector2(0.16, 0.48)]), Color(0.6, 0.38, 0.2))
	_shape(img, PackedVector2Array([Vector2(0.2, 0.5), Vector2(0.5, 0.46), Vector2(0.5, 0.34), Vector2(0.24, 0.38)]), Color(0.95, 0.89, 0.74))
	_shape(img, PackedVector2Array([Vector2(0.5, 0.46), Vector2(0.74, 0.5), Vector2(0.72, 0.38), Vector2(0.5, 0.34)]), Color(0.9, 0.84, 0.68))
	_shape(img, _rect(0.66, 0.22, 0.14, 0.24), Color(0.98, 0.78, 0.36))
	_shape(img, PackedVector2Array([Vector2(0.64, 0.24), Vector2(0.73, 0.14), Vector2(0.82, 0.24)]), Color(0.52, 0.38, 0.18))
