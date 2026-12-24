extends RefCounted
## Mipmapped copies of the painted sprite sheets for the adventure map.
##
## The map draws the sheets at a quarter to a tenth of their painted size.
## Without mipmaps, that minification sparkles as the camera moves. The copies
## are built once from the imported textures, so the import settings that
## other screens use stay unchanged. The regions come from `art.gd`.

const UIArt := preload("res://assets/art/art.gd")

static var _sheets: Dictionary = {}
static var _regions: Dictionary = {}

## A landmark or journey sprite by its `art.gd` key, or null.
static func scenery(key: String) -> Texture2D:
	if UIArt.SCENERY.has(key):
		return _region("s/" + key, UIArt.LANDMARKS, UIArt.SCENERY[key])
	if UIArt.ITEMS.has(key):
		return _region("s/" + key, UIArt.JOURNEY, UIArt.ITEMS[key])
	return null

## A creature figure by its type key, or null.
static func troop(type_key: String) -> Texture2D:
	if not UIArt.BOUNDS.has(type_key):
		return null
	return _region("t/" + type_key, UIArt.TROOPS, UIArt.BOUNDS[type_key])

## A face for a companion or hero, matching `art.gd` portrait names.
static func portrait(who: String) -> Texture2D:
	var key := who.to_lower()
	match key:
		"mote": return troop("moth_swarm")
		"wren": key = "guardian"
		"thea": key = "spellcaster"
	if not UIArt.FACES.has(key):
		return null
	var pos := Vector2(UIArt.FACES[key]) * 512.0 + Vector2(6.0, 6.0)
	return _region("p/" + key, UIArt.PORTRAITS, Rect2(pos, Vector2(500, 500)))

## A painted market stall: one of the designs in `art.gd`, closed or open.
static func stall(index: int, open: bool) -> Texture2D:
	var design := posmod(index, UIArt.STALLS.size())
	return _region("m/%d/%d" % [design, int(open)], UIArt.MARKET_STALLS, UIArt.STALLS[design][int(open)])

static func _sheet(src: Texture2D) -> Texture2D:
	var id := src.get_rid().get_id()
	if _sheets.has(id):
		return _sheets[id]
	var out: Texture2D = src
	var img := src.get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		img.generate_mipmaps()
		out = ImageTexture.create_from_image(img)
	_sheets[id] = out
	return out

static func _region(key: String, sheet: Texture2D, bounds: Rect2) -> Texture2D:
	if not _regions.has(key):
		var t := AtlasTexture.new()
		t.atlas = _sheet(sheet)
		t.region = bounds
		t.filter_clip = true
		_regions[key] = t
	return _regions[key]
