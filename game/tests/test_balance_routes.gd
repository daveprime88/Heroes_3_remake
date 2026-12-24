extends "res://tests/test_case.gd"
## Whole-campaign checks with the balance player.

const Player := preload("res://tests/balance_player.gd")
const Run := preload("res://tests/balance_run.gd")

func _play(hero: String, companion: String, style: String, seed_value: int) -> Object:
	game.new_game(hero, seed_value)
	var p = Player.new(game, companion, Run.STYLES[style])
	p.play()
	return p

## A Guardian can reach the ending on both routes even if the player uses
## quick combat, skips the chest and delegates all town orders to Hester.
func test_beginner_guardian_reaches_the_ending_with_the_steward() -> void:
	for companion in ["bram", "odile"]:
		for seed_value in [1, 2, 3]:
			var p = _play("guardian", companion, "beginner", seed_value)
			check(p.stuck_reason == "", "guardian/%s seed %d: %s" % [companion, seed_value, p.stuck_reason])
			eq(game.state["ending"], "beacon", "guardian/%s seed %d ending" % [companion, seed_value])

## Both heroes can finish this seed without a defeat when the test player
## chooses individual orders. This keeps tactical play worth the extra time.
func test_careful_player_wins_every_fight_first_time() -> void:
	for hero in ["guardian", "spellcaster"]:
		var p = _play(hero, "bram", "careful", 5)
		var losses := 0
		for b in p.battles:
			if b["outcome"] != "win":
				losses += 1
		eq(losses, 0, "%s defeats" % hero)
		eq(game.state["ending"], "beacon", "%s ending" % hero)

## Both heroes can win with manual orders, including on the route without
## the bridge. An implicit automatic purchase would invalidate this check.
func test_both_heroes_can_finish_under_manual_town_control() -> void:
	for hero in ["guardian", "spellcaster"]:
		for companion in ["bram", "odile"]:
			var player = _play(hero, companion, "manual_town", 5)
			check(player.stuck_reason == "", "%s/%s reached the ending" % [hero, companion])
			eq(game.state["ending"], "beacon", "homecoming")
			check(player.troops_called >= 8, "the player hired and collected the first group")
			for task in ["auto_build", "auto_recruit", "auto_send"]:
				eq(game.state["town"][task], false, task + " stayed off")

## On this route the starting army can lose at the breakwater. The player
## can accept help there without turning on any of the steward's jobs. Seed
## 16 is one of the few seeds in which Quick combat still loses there.
func test_a_manual_player_can_finish_with_help_only_after_defeat() -> void:
	var p = _play("guardian", "bram", "defeat_help", 16)
	eq(game.state["ending"], "beacon", "the boats return")
	check(p.troops_called > 0, "the player used the help offer")
	for task in ["auto_send", "auto_build", "auto_recruit"]:
		eq(game.state["town"][task], false, task + " stays off")

## Astra's chest route. Astra reached the breakwater with 542 experience, at
## level 5, before the log pages and the camps existed. The same hero now
## takes every experience find first: the three log pages and the three camps
## that guard the sites, in the order of the road. Each find brings at most
## one level, and each level gets its own page on the map, so the hero meets
## the breakwater at level 6 with the pick made. The breakwater brings level
## 7, which waits on its own page at the ending. The route ends at level 7
## with 1022 experience, 378 short of the last threshold.
func test_the_chest_route_with_every_experience_find_gets_a_page_for_each_level() -> void:
	game.new_game("guardian", 5)
	game.state["pending_story"] = ""
	game.state["hero"]["xp"] = 542
	eq(Progression.level_for_xp(542), 5, "542 experience is level 5")
	eq(_level_pages(), [2, 3, 4, 5], "a page for each level before the finds")
	var gained := 0
	for id in ["page_glade", "sawmill_camp", "quarry_camp", "page_mill", "foundry_camp", "page_harbour"]:
		var before: int = game.level()
		var xp := int(game.state["hero"]["xp"])
		var o := World.object_by_id(id)
		if o["type"] == "find":
			eq(game.interact(o), "@got:" + id, "%s is taken" % id)
		else:
			_win(id)
		var got := int(game.state["hero"]["xp"]) - xp
		eq(got, _find_xp(o), "%s gives its experience" % id)
		gained += got
		check(game.level() - before <= 1, "%s brings one level at most: %d to %d" % [id, before, game.level()])
		eq(_level_pages(), range(before + 1, game.level() + 1), "%s: a page for each new level" % id)
	eq(gained, 194, "the pages and the camps give 194 experience")
	eq(int(game.state["hero"]["xp"]), 736, "experience before the breakwater")
	eq(game.level(), 6, "the hero meets the breakwater at level 6")
	eq(Progression.pending_levels(game.state), 0, "with every level chosen")
	game.state["lanterns"] = 2
	for f in ["lantern1", "lantern2", "ferryman"]:
		game.set_flag(f)
	_win("lantern_breakwater")
	eq(int(game.state["hero"]["xp"]), 1022, "experience after the breakwater")
	eq(game.level(), 7, "the route ends at level 7")
	eq(Progression.xp_to_next(1022), 378, "the last threshold is still ahead")
	eq(_level_pages(), [], "the map shows no page after the last lantern")
	eq(Progression.pending_levels(game.state), 1, "level 7 waits for the ending")
	eq(_level_pages(true), [7], "the ending offers level 7 on its own page")
	var levels: Array = game.state["hero"]["picks"].map(func(p): return int(p["level"]))
	eq(levels, [2, 3, 4, 5, 6, 7], "one pick for each level, none skipped")

## Opens the level-up pages that the game would show now, as main.gd's
## _check_level does: on the map only before the last lantern, and at the
## ending when `at_ending`. Takes the first offer on each page and returns
## the level of each page in turn. Each page must offer two upgrades.
func _level_pages(at_ending := false) -> Array:
	var shown := []
	while Progression.pending_levels(game.state) > 0:
		if not at_ending and int(game.state["lanterns"]) >= 3:
			break
		var lvl: int = game.state["hero"]["picks"].size() + 2
		var o := Progression.offers(game.state, lvl)
		check(o.size() == 2 and o[0] != o[1], "level %d offers two upgrades: %s" % [lvl, str(o)])
		check(Progression.choose(game.state, o[0]), "level %d takes its pick" % lvl)
		shown.append(lvl)
	return shown

## Wins the battle at `id` with an army that cannot lose, through the same
## calls as a real fight.
func _win(id: String) -> void:
	game.state["army"] = [{"type": "quay_guard", "count": 90}, {"type": "briar_scout", "count": 60}, {"type": "hillrunner", "count": 30}]
	var b: Battle = game.begin_battle(id)
	b.apply({"t": "auto"})
	eq(b.outcome, "win", "%s is won" % id)
	game.finish_battle(b)

## The experience that a find or a won guard gives: a page's "xp", or the
## health of every creature in the guard's army.
func _find_xp(o: Dictionary) -> int:
	if o.has("gives"):
		return int(o["gives"].get("xp", 0))
	var hp := 0
	for s in o["army"]:
		hp += int(s["count"]) * int(Creatures.t(s["type"])["hp"])
	return hp
