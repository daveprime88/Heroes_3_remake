extends RefCounted

const HARBOUR := preload("res://assets/art/harbour.png")
const TROOPS := preload("res://assets/art/troops.png")
const PORTRAITS := preload("res://assets/art/portraits.png")

# Source pixels measured from the top left. The wings and spears extend past
# nominal grid lines, so equal-sized cells would clip the painted silhouettes.
const BOUNDS := {
	"quay_guard": Rect2(22, 0, 304, 393),
	"briar_scout": Rect2(404, 0, 338, 393),
	"hillrunner": Rect2(772, 0, 372, 393),
	"bell_warden": Rect2(1168, 0, 412, 393),
	"moth_swarm": Rect2(1590, 0, 393, 393),
	"fog_wisp": Rect2(24, 394, 330, 399),
	"coal_sprite": Rect2(380, 394, 352, 399),
	"dusk_moth": Rect2(760, 394, 389, 399),
	"reed_drake": Rect2(1149, 394, 424, 399),
	"storm_spirit": Rect2(1578, 394, 405, 399),
}
const FACES := {
	"guardian": Vector2i(0, 0), "spellcaster": Vector2i(1, 0), "hester": Vector2i(2, 0),
	"bram": Vector2i(0, 1), "odile": Vector2i(1, 1), "callum": Vector2i(2, 1),
}
static var _regions: Dictionary = {}

static func troop(type_key: String) -> Texture2D:
	if not BOUNDS.has(type_key):
		return null
	return _region(type_key, TROOPS, BOUNDS[type_key])

static func portrait(who: String) -> Texture2D:
	var key := who.to_lower()
	match key:
		"mote": return troop("moth_swarm")
		"wren": key = "guardian"
		"thea": key = "spellcaster"
	if not FACES.has(key):
		return null
	# Inset the crop to keep seams between the portraits out of the filter.
	var pos := Vector2(FACES[key]) * 512.0 + Vector2(6.0, 6.0)
	return _region(key, PORTRAITS, Rect2(pos, Vector2(500, 500)))

static func _region(key: String, sheet: Texture2D, bounds: Rect2) -> AtlasTexture:
	if not _regions.has(key):
		var tile := AtlasTexture.new()
		tile.atlas = sheet
		tile.region = bounds
		tile.filter_clip = true
		_regions[key] = tile
	return _regions[key]
