extends RefCounted

const HARBOUR := preload("res://assets/art/harbour.png")
const TROOPS := preload("res://assets/art/troops.png")
const PORTRAITS := preload("res://assets/art/portraits.png")
const LANDMARKS := preload("res://assets/art/landmarks.png")
const JOURNEY := preload("res://assets/art/journey.png")
const RESOURCES := preload("res://assets/art/resources.png")
const FIELDS := preload("res://assets/art/battlefields.png")
const MILL := preload("res://assets/art/battlefield_mill.png")
const MARKET_STALLS := preload("res://assets/art/market_stalls.png")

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
const SCENERY := {
	"town": Rect2(0, 0, 445, 442),
	"cottage": Rect2(449, 8, 432, 428),
	"fishery": Rect2(886, 60, 447, 374),
	"mill": Rect2(1349, 0, 412, 442),
	"pines": Rect2(4, 444, 428, 430),
	"oak": Rect2(439, 457, 446, 412),
	"cliffs": Rect2(886, 463, 446, 403),
	"lighthouse": Rect2(1333, 444, 441, 443),
}
const ITEMS := {
	"chest": Rect2(55, 45, 283, 301),
	"gold": Rect2(369, 64, 335, 272),
	"well": Rect2(745, 0, 314, 366),
	"scholar": Rect2(1093, 0, 340, 357),
	"mine": Rect2(0, 371, 370, 322),
	"shrine": Rect2(370, 375, 355, 318),
	"waypoint": Rect2(775, 365, 271, 328),
	"candle": Rect2(1122, 358, 293, 335),
	"lantern": Rect2(70, 694, 246, 379),
	"boat": Rect2(365, 707, 328, 343),
	"guardian": Rect2(703, 694, 366, 377),
	"spellcaster": Rect2(1082, 694, 348, 378),
}
const FINDS := {
	"sawmill": Rect2(60, 72, 424, 399),
	"quarry": Rect2(606, 72, 419, 400),
	"foundry": Rect2(1148, 67, 423, 409),
	"log_desk": Rect2(1708, 78, 392, 387),
	"timber": Rect2(71, 635, 401, 361),
	"stone": Rect2(609, 642, 413, 347),
	"bronze": Rect2(1154, 632, 412, 367),
	"log_page": Rect2(1703, 646, 401, 340),
}
# Each pair shares a base width so the counter stays in place when the awning opens.
const STALLS := [
	[Rect2(14, 8, 489, 480), Rect2(14, 522, 489, 500)],
	[Rect2(526, 8, 489, 480), Rect2(526, 522, 489, 500)],
	[Rect2(1038, 8, 490, 480), Rect2(1038, 522, 490, 500)],
]
## One picture for each town building, all 3:2. `sheet` names a painting in
## this folder. Two crops of one painting share at most a tenth of either.
## `front` puts that creature in front of the crop, where the painting has no
## clear subject for the building. `at` is the creature's box as fractions of
## the picture, measured from the top left. Its bottom edge stands on ground
## in the painting. `tint` shades the creature to the painting's light.
const BUILDINGS := {
	"hall": {"sheet": "saltmere", "rect": Rect2(1185, 215, 375, 250)},
	"belltower": {"sheet": "homecoming", "rect": Rect2(1580, 0, 270, 180)},
	"inn": {"sheet": "saltmere", "rect": Rect2(840, 330, 375, 250)},
	"barracks": {"sheet": "saltmere", "rect": Rect2(420, 520, 330, 220),
		"front": "quay_guard", "at": Rect2(0.2, 0.12, 0.26, 0.5), "tint": Color(0.94, 0.94, 1.0)},
	"forge": {"sheet": "forge", "rect": Rect2(0, 0, 375, 250)},
	"study": {"sheet": "harbour", "rect": Rect2(1170, 250, 330, 220)},
	"library": {"sheet": "saltmere", "rect": Rect2(950, 20, 330, 220)},
	"granary": {"sheet": "saltmere", "rect": Rect2(1470, 0, 300, 200)},
	"stables": {"sheet": "homecoming", "rect": Rect2(1060, 40, 300, 200),
		"front": "hillrunner", "at": Rect2(0.46, 0.3, 0.5, 0.68), "tint": Color(1.0, 0.93, 0.86)},
	"briar": {"sheet": "harbour", "rect": Rect2(900, 560, 420, 280),
		"front": "briar_scout", "at": Rect2(0.02, 0.18, 0.44, 0.78), "tint": Color(0.8, 0.82, 0.92)},
	"lookout": {"sheet": "harbour", "rect": Rect2(1080, 15, 330, 220)},
	"market": {"sheet": "saltmere", "rect": Rect2(1130, 520, 390, 260)},
}
static var _regions: Dictionary = {}

## The painting behind a building's picture. The large paintings load on
## first use, so screens that never show a building never hold them.
static func building(key: String) -> Texture2D:
	if not BUILDINGS.has(key):
		return null
	var b: Dictionary = BUILDINGS[key]
	return _region("building/" + key, load("res://assets/art/%s.png" % b["sheet"]), b["rect"])

## The earned gold pile from the journey sheet, for income.
static func coins() -> Texture2D:
	return scenery("gold")

## The mounted hero and the portrait share a class name. Separate cache keys
## keep the first screen visited from choosing the art on later screens.
static func scenery(key: String) -> Texture2D:
	if SCENERY.has(key):
		return _region("map/" + key, LANDMARKS, SCENERY[key])
	if ITEMS.has(key):
		return _region("map/" + key, JOURNEY, ITEMS[key])
	return null

static func find(key: String) -> Texture2D:
	if not FINDS.has(key):
		return null
	return _region("find/" + key, RESOURCES, FINDS[key])

static func stall(index: int, open: bool) -> Texture2D:
	var design := posmod(index, STALLS.size())
	var state := int(open)
	return _region("stall/%d/%d" % [design, state], MARKET_STALLS, STALLS[design][state])

static func battlefield(terrain: String) -> Texture2D:
	if terrain == "mill":
		return _region("field/mill", MILL, Rect2(0, 0, 1254, 414))
	# Omit the two transition pixels along each painted horizon.
	var y := 419 if terrain == "market" else (837 if terrain == "shore" else 1)
	return _region("field/" + str(y), FIELDS, Rect2(0, y, 1254, 414))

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
