extends "res://autoload/game.gd"
## A Game that behaves as if Android stopped the app after every save. After
## each write it loads the file into a second Game, records any difference,
## and carries on with the loaded state instead of the state in memory. It
## also saves after every step, where the map screen saves after each walk.

const GameScript := preload("res://autoload/game.gd")

var saves := 0
var mismatches: Array = []

func save() -> bool:
	var ok := super()
	if not ok:
		return ok
	saves += 1
	var copy: Node = GameScript.new()
	copy.save_path = save_path
	if not copy.load_game():
		mismatches.append("save %d did not load" % saves)
	elif copy.snapshot() != snapshot():
		mismatches.append("save %d changed on load: %s" % [saves, first_difference(snapshot(), copy.snapshot())])
	else:
		state = copy.state
		_state_replaced()
	copy.free()
	return ok

func step_to(p: Vector2i, cost: int) -> String:
	var r := super(p, cost)
	save()
	return r

static func first_difference(a: String, b: String) -> String:
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]:
		i += 1
	return "at %d, '%s' and '%s'" % [i, a.substr(maxi(0, i - 40), 80), b.substr(maxi(0, i - 40), 80)]
