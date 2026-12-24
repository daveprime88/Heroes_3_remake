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
