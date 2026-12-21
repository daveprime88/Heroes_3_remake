extends "res://tests/test_case.gd"

const Bot := preload("res://tests/bot.gd")

func _run(cls: String, companion: String, ending: String, seed_value: int) -> Object:
	game.new_game(cls, seed_value)
	var bot = Bot.new(game, companion, ending)
	var ok: bool = bot.play()
	print("    %s/%s seed %d: %s in %d days, %d battles, %d defeats, level %d" % [cls, companion, seed_value,
		"ending" if ok else "STUCK", int(game.state["day"]), bot.battles, bot.defeats, game.level()])
	if not ok:
		for l in bot.log_lines.slice(-12):
			print("      " + l)
	return bot

## A guardian who travels with Bram can finish the adventure with quick combat.
func test_guardian_with_bram_reaches_the_ending() -> void:
	var bot = _run("guardian", "bram", "beacon", 1234)
	eq(game.state["ending"], "beacon", "ending")
	check(int(game.state["day"]) <= 40, "finished within 40 days")

## A spellcaster who travels with Odile can finish the adventure by the marsh path.
func test_spellcaster_with_odile_reaches_the_ending() -> void:
	var bot = _run("spellcaster", "odile", "flotilla", 99)
	eq(game.state["ending"], "flotilla", "ending")
	check(game.flag("marsh_crossed"), "crossed the marsh")
	check(not game.state["done"].has("bridge_sentries"), "skipped the bridge sentries")

## The route completes across several seeds, so a lucky seed does not hide a dead end.
func test_routes_complete_across_seeds() -> void:
	for seed_value in [3, 17, 2026]:
		for combo in [["guardian", "odile"], ["spellcaster", "bram"]]:
			_run(combo[0], combo[1], "beacon", seed_value)
			eq(game.state["ending"], "beacon", "%s/%s seed %d ending" % [combo[0], combo[1], seed_value])
