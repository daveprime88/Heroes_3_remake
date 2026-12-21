extends "res://tests/test_case.gd"

## A state survives the JSON round trip with integer types intact.
func test_json_round_trip_keeps_types() -> void:
	game.new_game("guardian", 5)
	var text: String = game.snapshot()
	var before: Dictionary = game.state.duplicate(true)
	game.restore_snapshot(text)
	eq(typeof(game.state["gold"]), TYPE_INT, "gold type after load")
	eq(game.snapshot(), text, "snapshot after a round trip")
	eq(int(game.state["hero"]["pos"][0]), int(before["hero"]["pos"][0]), "hero position after load")

## A battle saved mid-fight resumes with the same stacks and the same next draw.
func test_battle_resumes_after_the_process_stops() -> void:
	game.new_game("guardian", 8)
	var b: Battle = game.begin_battle("glade_wisps")
	var cmd := {"t": "defend"}
	b.apply(cmd)
	game.record_command(cmd)
	var saved: String = game.snapshot()
	game.restore_snapshot(saved)
	var r: Battle = game.resume_battle()
	eq(JSON.stringify(Game._to_json(r.stacks)), JSON.stringify(Game._to_json(b.stacks)), "stacks after resume")
	eq(r.rng.state, b.rng.state, "random state after resume")

## Finishing a battle pays the reward once, even if the view calls it again.
func test_battle_reward_is_paid_once() -> void:
	game.new_game("guardian", 9)
	var b: Battle = game.begin_battle("glade_wisps")
	b.apply({"t": "auto"})
	var first: Dictionary = game.finish_battle(b)
	var xp: int = game.state["hero"]["xp"]
	var second: Dictionary = game.finish_battle(b)
	check(second.is_empty(), "second finish is ignored")
	eq(int(game.state["hero"]["xp"]), xp, "xp after a second finish")
	check(first["outcome"] == "win", "the tutorial fight is winnable with quick combat")

## A defeat restores the checkpoint from before the battle and keeps the guard.
func test_defeat_restores_the_checkpoint() -> void:
	game.new_game("spellcaster", 10)
	game.state["army"] = [{"type": "quay_guard", "count": 1}]
	var gold: int = game.state["gold"]
	var b: Battle = game.begin_battle("lantern_market")
	b.apply({"t": "auto"})
	eq(b.outcome, "lose", "one guard loses")
	var res: Dictionary = game.finish_battle(b)
	eq(int(game.state["gold"]), gold, "gold after defeat")
	eq(int(game.state["army"][0]["count"]), 1, "army restored from the checkpoint")
	eq(int(game.state["battles_lost"]), 1, "defeat counted")
	check(String(res["story"]).begins_with("defeat_hint"), "defeat gives a hint")
	check(game.state["battle"].is_empty(), "battle record cleared")
