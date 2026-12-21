extends "res://tests/test_case.gd"

## Every map row has the declared width and every object sits on the map.
func test_map_shape_and_objects() -> void:
	eq(World.ROWS.size(), World.HEIGHT, "row count")
	for i in range(World.ROWS.size()):
		eq(World.ROWS[i].length(), World.WIDTH, "width of row %d" % i)
	for o in World.OBJECTS:
		var p: Vector2i = o["pos"]
		check(p.x >= 0 and p.y >= 0 and p.x < World.WIDTH and p.y < World.HEIGHT, "%s is on the map" % o["id"])

## Every story key that an object or effect uses exists.
func test_story_keys_exist() -> void:
	for o in World.OBJECTS:
		if o.has("memory"):
			check(World.STORY.has(o["memory"]), "memory %s exists" % o["memory"])
		if o.has("text"):
			check(World.STORY.has(o["text"]), "sign %s exists" % o["text"])
	for k in ["intro", "moth", "chest", "bram", "odile", "ferryman", "lantern1_after", "lantern2_after", "lantern3_after",
			"ending_beacon", "ending_flotilla", "ending_common"]:
		check(World.STORY.has(k), "story %s exists" % k)
