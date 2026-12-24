extends "res://tests/test_case.gd"
## The save files on disk: restarts at any decision, damaged and interrupted
## saves, failed writes and a new adventure. Each test makes its own Game with
## its own slot under user://, so it never touches a player's save or the Game
## that the other suites share.

const GameScript := preload("res://autoload/game.gd")
const ReloadingGame := preload("res://tests/reloading_game.gd")
const Bot := preload("res://tests/bot.gd")

var _made: Array = []
var _messages: Array = []

## A Game on an empty slot. Messages from `save_problem` go to `_messages`.
func _game(slot: String, script = GameScript) -> Node:
	var g: Node = script.new()
	g.save_path = "user://save_files_test_%s.json" % slot
	g.delete_save()
	return _track(g)

## A second Game on the slot of `g`, as after a restart. It keeps the files.
func _restart(g: Node) -> Node:
	var h: Node = GameScript.new()
	h.save_path = g.save_path
	return _track(h)

func _track(g: Node) -> Node:
	g.save_problem.connect(func(m: String): _messages.append(m))
	_made.append(g)
	return g

func _done() -> void:
	for g in _made:
		g.delete_save()
		var dir: String = ProjectSettings.globalize_path(g.save_path) + ".tmp"
		if DirAccess.dir_exists_absolute(dir):
			DirAccess.remove_absolute(dir)
		g.free()
	_made = []
	_messages = []

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

## The gold in a save file, or -1 if the file does not hold a save.
func _gold_in(path: String) -> int:
	var data = JSON.parse_string(_read(path)) if FileAccess.file_exists(path) else null
	return int(data["gold"]) if data is Dictionary and data.has("gold") else -1

## The state as JSON, with whole numbers as ints and without the start time,
## which differs between two runs of the same seed.
func _norm(s: Dictionary) -> String:
	var d: Dictionary = GameScript._from_json(GameScript._to_json(s))
	d.erase("stats")
	return JSON.stringify(GameScript._to_json(d))

func _same(a: String, b: String, msg: String) -> void:
	if a != b:
		failures.append("%s: %s" % [msg, ReloadingGame.first_difference(a, b)])

# --- Every decision survives a restart -------------------------------------

## Android can stop the app after any save. On both routes, a game that
## reloads its save after every write reaches the same ending as a game that
## never stopped, with the same days, battles, gold and army. A player who is
## interrupted at any decision loses nothing and gains nothing, and the
## finished adventure loads after the final victory.
func test_both_routes_reach_the_same_ending_when_reloaded_after_every_save() -> void:
	for run in [["guardian", "bram", "beacon", 1234], ["spellcaster", "odile", "flotilla", 99]]:
		var straight := _game("route_straight")
		straight.save_enabled = false
		straight.new_game(run[0], run[3])
		var b1 = Bot.new(straight, run[1], run[2])
		b1.play()
		var reloading := _game("route_reloading", ReloadingGame)
		reloading.new_game(run[0], run[3])
		var b2 = Bot.new(reloading, run[1], run[2])
		b2.play()
		var label := "%s/%s" % [run[0], run[1]]
		print("    %s seed %d: %d saves reloaded, ending %s on day %d" % [label, run[3], reloading.saves, reloading.state["ending"], int(reloading.state["day"])])
		eq(reloading.mismatches, [], label + " saves that differ after loading")
		check(reloading.saves > 100, "%s wrote %d saves" % [label, reloading.saves])
		eq(reloading.state["ending"], run[2], label + " ending")
		_same(_norm(reloading.state), _norm(straight.state), label + " final state")
		eq(b2.log_lines, b1.log_lines, label + " battles and choices")
		var after := _restart(reloading)
		check(after.load_game(), label + " loads after the final victory")
		eq(after.state.get("ending", ""), run[2], label + " ending after a restart")
		_same(after.snapshot(), reloading.snapshot(), label + " finished save")
		eq(_messages, [], label + " messages to the player")
		_done()

## A lost battle sends the hero back to the checkpoint before the fight. If
## Android stops the app between orders or after the loss, the player resumes
## the same battle at the same order, and then the same checkpoint, with the
## loss counted once and the same reinforcements and next battle.
func test_a_lost_battle_resumes_the_same_way_after_a_restart() -> void:
	var straight := _game("loss_straight")
	straight.save_enabled = false
	var reloading := _game("loss_reloading", ReloadingGame)
	var results := []
	for g in [straight, reloading]:
		g.new_game("spellcaster", 10)
		g.state["army"] = [{"type": "quay_guard", "count": 1}]
		g.save()
		var b: Battle = g.begin_battle("lantern_market")
		for cmd in [{"t": "defend"}, {"t": "wait"}, {"t": "defend"}]:
			if b.apply(cmd):
				g.record_command(cmd)
		if g == reloading:
			var mid := _restart(g)
			check(mid.load_game(), "the battle loads between orders")
			var r: Battle = mid.resume_battle()
			eq(JSON.stringify(GameScript._to_json(r.stacks)), JSON.stringify(GameScript._to_json(b.stacks)), "stacks after a restart mid-battle")
			eq(r.rng.state, b.rng.state, "next random draw after a restart mid-battle")
		b.apply({"t": "auto"})
		eq(b.outcome, "lose", "one guard loses the market fight")
		results.append(g.finish_battle(b))
	eq(reloading.mismatches, [], "saves that differ after loading")
	_same(_norm(reloading.state), _norm(straight.state), "state after the loss")
	_same(JSON.stringify(results[1]), JSON.stringify(results[0]), "the defeat result")
	eq(int(reloading.state["battles_lost"]), 1, "losses counted")
	check(reloading.state["battle"].is_empty(), "battle record cleared")
	var after := _restart(reloading)
	check(after.load_game(), "the checkpoint loads after the loss")
	eq(after.battle_setup("lantern_market")["seed"], straight.battle_setup("lantern_market")["seed"], "the retry's battle seed")
	_done()

## Each choice a player makes outside battle is still there after a restart:
## the hero, the chest, the companion, a scholar's skill, a level-up pick, the
## town settings, a candle memory, the guess about the candles, readied homes
## and the ending.
func test_every_choice_outside_battle_survives_a_restart() -> void:
	var cases := {
		"chest_gold": func(s): return s["town"]["built"].has("inn") and int(s["gold"]) == 1800,
		"chest_xp": func(s): return int(s["hero"]["xp"]) == 120,
		"recruit_bram": func(s): return s["companion"] == "bram",
		"recruit_odile": func(s): return s["companion"] == "odile",
		"guess_callum": func(s): return s["guess"] == "callum",
		"guess_hester": func(s): return s["guess"] == "hester",
		"guess_families": func(s): return s["guess"] == "families",
		"home:candle_steps": func(s): return s["homes"].get("candle_steps", false),
		"home:candle_quill": func(s): return s["homes"].get("candle_quill", false),
		"ending_beacon": func(s): return s["ending"] == "beacon",
		"ending_flotilla": func(s): return s["ending"] == "flotilla",
	}
	for cls in Progression.CLASSES:
		for effect in cases:
			var one := _game("choice", ReloadingGame)
			one.new_game(cls, 31)
			one.apply_effect(effect)
			var restarted := _restart(one)
			check(restarted.load_game(), "%s %s loads" % [cls, effect])
			check(cases[effect].call(restarted.state), "%s %s after a restart" % [cls, effect])
			eq(one.mismatches, [], "%s %s saves that differ after loading" % [cls, effect])
			_done()
		var g := _game("choice", ReloadingGame)
		g.new_game(cls, 32)
		g.learn_skill("scholar_road", "fortune")
		g.glimmer_candle("candle_steps")
		g.add_xp(Progression.LEVEL_XP[1])
		var offer: String = Progression.offers(g.state, 2)[0]
		Progression.choose(g.state, offer)
		g.state["town"]["plan"] = "magic"
		g.state["town"]["reserve"] = 1000
		g.state["town"]["keep"] = "half"
		g.state["town"]["auto_build"] = true
		g.state["town"]["auto_recruit"] = false
		g.state["town"]["auto_send"] = true
		g.save()
		var after := _restart(g)
		check(after.load_game(), cls + " loads after the choices")
		var s: Dictionary = after.state
		eq(s["hero"]["class"], cls, "hero class")
		eq(int(s["hero"]["skills_taught"].get("fortune", 0)), 1, cls + " scholar skill")
		check(s["done"].has("scholar_road"), cls + " scholar used")
		check(s["flags"].get("memory_candle_steps", false), cls + " candle memory")
		eq(s["hero"]["picks"][0]["pick"], offer, cls + " level-up pick")
		eq([s["town"]["plan"], int(s["town"]["reserve"]), s["town"]["keep"], s["town"]["auto_recruit"]],
			["magic", 1000, "half", false], cls + " town settings")
		check(s["town"]["auto_build"] and s["town"]["auto_send"], "independent orders survived")
		eq(g.mismatches, [], cls + " saves that differ after loading")
		_done()

## A player who updates the app keeps the adventure. A save written before the
## guess and the readied homes existed, in the middle of a battle, still loads,
## resumes the battle and pays for a home.
func test_a_save_from_before_guess_and_homes_still_loads() -> void:
	var old := _game("legacy_source")
	old.save_enabled = false
	old.new_game("guardian", 12)
	old.state.erase("guess")
	old.state.erase("homes")
	old.state.erase("stats")
	old.state["town"].erase("auto_send")
	old.state["town"]["auto_build"] = true
	var b: Battle = old.begin_battle("glade_wisps")
	b.apply({"t": "defend"})
	old.record_command({"t": "defend"})
	var g := _game("legacy")
	_write(g.save_path, old.snapshot())
	check(g.load_game(), "the old save loads")
	check(g.state["town"]["auto_build"], "the existing construction choice survives")
	check(not g.state["town"].get("auto_send", false), "no new automatic transfers")
	check(not g.state.has("guess") and not g.state.has("homes"), "the load adds no keys")
	var r: Battle = g.resume_battle()
	eq(r.rng.state, b.rng.state, "the battle resumes at the same draw")
	r.apply({"t": "auto"})
	g.finish_battle(r)
	check(g.ready_home("candle_morrow"), "a home can be readied")
	eq(_messages, [], "messages to the player")
	var after := _restart(g)
	check(after.load_game(), "the old adventure loads after saving with this version")
	check(after.state["homes"].get("candle_morrow", false), "the readied home")
	_done()

## A player who updates the app in the middle of a battle sees the battle she
## left. Each save in tests/old_saves was written mid-battle by an earlier
## build (version code 1 or 2, or version 0.5.0), and its .expect file holds the outcome and the
## stacks that build showed: [id, count, top health, marked, cell]. In these
## battles a counter-strike hit a stack that Glimmer had marked.
func test_a_battle_saved_by_an_earlier_build_resumes_as_it_was() -> void:
	var dir := "res://tests/old_saves/"
	var files := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".json"))
	files.sort()
	eq(files.size(), 5, "old saves")
	for f in files:
		var want: Dictionary = JSON.parse_string(_read(dir + f.replace(".json", ".expect")))
		var g := _game("old_battle")
		_write(g.save_path, _read(dir + f))
		check(g.load_game(), f + " loads")
		eq(Progression.unseen_spells(g.state), [], f + " shows no new spell")
		var r: Battle = g.resume_battle()
		eq(r.outcome, want["outcome"], f + " outcome")
		eq(r.commands.size(), g.state["battle"]["commands"].size(), f + " orders that replay")
		var shown := []
		for s in r.stacks:
			shown.append([int(s["count"]), bool(s["marked"])])
		var saw := []
		for s in want["stacks"]:
			saw.append([int(s[1]), bool(s[3])])
		eq(shown, saw, f + " stack counts and marks")
		eq(_messages, [], f + " messages to the player")
		_done()

# --- Damaged files ----------------------------------------------------------

## If the latest save is cut short, Continue loads the save before it, and the
## player is told to repeat the last move. The cut file is kept as .corrupt,
## and the next save keeps the backup that rescued the game.
func test_a_cut_short_save_loads_the_save_before_it() -> void:
	var g := _game("cut")
	g.new_game("guardian", 5)
	var first: int = g.state["gold"]
	g.state["gold"] = 1234
	g.save()
	var text := _read(g.save_path)
	_write(g.save_path, text.substr(0, text.length() / 2))
	var after := _restart(g)
	check(after.load_game(), "the backup loads")
	eq(int(after.state["gold"]), first, "gold from the backup")
	eq(_messages, [GameScript.MSG_RECOVERED], "messages to the player")
	eq(_read(g.save_path + ".corrupt"), text.substr(0, text.length() / 2), "the damaged save is kept")
	after.state["gold"] = 4321
	check(after.save(), "the next save")
	eq(_gold_in(g.save_path), 4321, "gold in the new save")
	eq(_gold_in(g.save_path + ".bak"), first, "the backup still holds the save that loaded")
	_done()

## A save that is complete JSON but has the wrong shape would stop the game on
## the map or in a battle. Continue loads the backup instead. With no backup,
## Continue reports one problem, keeps the file, and offers no broken game.
func test_a_save_with_the_wrong_shape_is_not_loaded() -> void:
	var src := _game("shape_source")
	src.save_enabled = false
	src.new_game("spellcaster", 6)
	var good: String = src.snapshot()
	var bad := {
		"empty file": "",
		"an array": "[]",
		"null": "null",
		"an empty object": "{}",
		"a number for the hero": "{\"hero\": 3}",
	}
	var edits := {
		"no day": func(s): s.erase("day"),
		"a text army": func(s): s["army"] = "x",
		"an unknown hero class": func(s): s["hero"]["class"] = "pirate",
		"a newer version": func(s): s["version"] = 2,
		"an unknown town plan": func(s): s["town"]["plan"] = "trade",
		"a missing build preference": func(s): s["town"].erase("auto_build"),
		"a string instead of a transfer preference": func(s): s["town"]["auto_send"] = "false",
		"invalid transfers": func(s): s["town"]["sent"] = "four",
		"unknown recruit": func(s): s["town"]["pool"]["seagull"] = 1,
		"negative garrison": func(s): s["town"]["garrison"]["quay_guard"] = -1,
		"unknown building": func(s): s["town"]["built"]["garage"] = true,
		"army with a missing unit": func(s): s["army"][0]["type"] = "missing",
		"outside the map": func(s): s["hero"]["pos"] = [World.WIDTH, 0],
		"a short fog map": func(s): s["explored"] = "AAAA",
		"a cut battle checkpoint": func(s): s["battle"] = {"setup": {}, "commands": [], "checkpoint": "{\"day\""},
		"a checkpoint without a hero": func(s): s["battle"] = {"setup": {}, "commands": [], "checkpoint": "{\"day\": 1}"},
		"an unknown companion": func(s): s["companion"] = "nobody",
		"an unknown ending": func(s): s["ending"] = "moon",
		"an unknown artifact": func(s): s["hero"]["artifacts"] = ["ring"],
		"an unknown learned spell": func(s): s["hero"]["learned"] = ["fly"],
		"an unknown town spell": func(s): s["town"]["spells"] = ["fly"],
		"a level pick without a choice": func(s): s["hero"]["picks"] = [{"level": 2}],
		"an unknown level pick": func(s): s["hero"]["picks"] = [{"level": 2, "offers": ["attack", "wings"], "pick": "wings"}],
		"an unknown taught skill": func(s): s["hero"]["skills_taught"] = {"juggling": 1},
		"a battle without a setup": func(s): s["battle"] = {"setup": {}, "commands": [], "checkpoint": good},
		"a battle at an unknown place": func(s): s["battle"] = {"setup": {"object_id": "moon", "player": [], "enemy": [], "hero": {}}, "commands": [], "checkpoint": good},
	}
	for name in edits:
		var s: Dictionary = GameScript._from_json(JSON.parse_string(good))
		edits[name].call(s)
		bad[name] = JSON.stringify(GameScript._to_json(s))
	for name in bad:
		var g := _game("shape")
		_write(g.save_path, bad[name])
		_write(g.save_path + ".bak", good)
		check(g.load_game(), name + ": the backup loads")
		_same(g.snapshot(), good, name + ": the state from the backup")
		eq(_messages, [GameScript.MSG_RECOVERED], name + ": messages with a backup")
		_done()
		var h := _game("shape")
		_write(h.save_path, bad[name])
		check(not h.load_game(), name + ": nothing loads without a backup")
		check(h.state.is_empty(), name + ": no broken game in memory")
		check(not h.has_save(), name + ": the title offers no Continue")
		eq(_read(h.save_path + ".corrupt"), bad[name], name + ": the file is kept")
		eq(_messages, [GameScript.MSG_UNREADABLE], name + ": messages without a backup")
		_done()

## Every companion, ending, artifact, spell, level pick and taught skill that
## the game can write passes the check, so no real save is turned away.
func test_every_name_the_game_writes_passes_the_check() -> void:
	var src := _game("names_source")
	src.save_enabled = false
	src.new_game("guardian", 7)
	var s: Dictionary = src.state
	s["hero"]["artifacts"] = Progression.ARTIFACTS.keys()
	s["hero"]["learned"] = Creatures.SPELLS.keys()
	s["town"]["spells"] = Creatures.SPELLS.keys()
	s["hero"][Progression.SEEN_SPELLS] = Creatures.SPELLS.keys()
	s["hero"]["picks"] = []
	for key in Progression.UPGRADES:
		s["hero"]["picks"].append({"level": 2, "offers": [key, "attack"], "pick": key})
	for k in Progression.SKILL_KEYS:
		s["hero"]["skills_taught"][k] = 1
	for companion in ["", "bram", "odile"]:
		for ending in ["", "beacon", "flotilla"]:
			s["companion"] = companion
			s["ending"] = ending
			var loaded: Dictionary = GameScript._from_json(JSON.parse_string(src.snapshot()))
			eq(GameScript._check_state(loaded), "", "companion '%s', ending '%s'" % [companion, ending])
	for o in World.OBJECTS:
		if o.has("army"):
			s["battle"] = {}
			var b: Battle = src.begin_battle(o["id"])
			b.apply({"t": "defend"})
			src.record_command({"t": "defend"})
			var loaded: Dictionary = GameScript._from_json(JSON.parse_string(src.snapshot()))
			eq(GameScript._check_state(loaded), "", "a battle at " + o["id"])
	_done()

## A bug that breaks the game in memory must not overwrite a good save. The
## save is refused, the player sees one message, and Continue loads the last
## good save from disk.
func test_a_broken_game_in_memory_is_never_written() -> void:
	var g := _game("broken")
	g.new_game("guardian", 7)
	var good := _read(g.save_path)
	g.state["army"] = null
	check(not g.save(), "the save is refused")
	check(not g.save(), "the next save is refused")
	eq(_read(g.save_path), good, "the save on disk")
	eq(_messages, [GameScript.MSG_BAD_STATE], "messages to the player")
	check(g.load_game(), "Continue loads the save on disk")
	_same(g.snapshot(), good, "the state after Continue")
	_done()

# --- Failed and interrupted writes -----------------------------------------

## If the phone cannot write, for example because storage is full, the last
## save and its backup stay as they were and the player sees one message. The
## newer progress stays in memory: Continue from the title resumes it, and the
## next save that works writes it.
func test_a_failed_write_keeps_the_last_save_and_the_newer_game() -> void:
	var g := _game("full")
	g.new_game("guardian", 8)
	g.state["gold"] = 1111
	g.save()
	var tmp_dir := ProjectSettings.globalize_path(g.save_path) + ".tmp"
	DirAccess.make_dir_absolute(tmp_dir)
	g.state["gold"] = 2222
	check(not g.save(), "the save fails")
	g.state["gold"] = 3333
	check(not g.save(), "the next save fails")
	eq(_gold_in(g.save_path), 1111, "gold in the save")
	eq(_gold_in(g.save_path + ".bak"), 1500, "gold in the backup")
	eq(_messages, [GameScript.MSG_WRITE_FAILED], "messages to the player")
	check(g.has_save(), "the title offers Continue")
	check(g.load_game(), "Continue")
	eq(int(g.state["gold"]), 3333, "gold after Continue")
	DirAccess.remove_absolute(tmp_dir)
	check(g.save(), "the save works again")
	var after := _restart(g)
	check(after.load_game(), "the newer game loads after a restart")
	eq(int(after.state["gold"]), 3333, "gold after a restart")
	eq(_messages, [GameScript.MSG_WRITE_FAILED], "messages after the save works")
	_done()

## If the old save cannot become the backup, the save is not replaced either.
## A first save into a folder that does not exist fails, and the new game in
## memory still counts as a game to continue.
func test_a_write_that_fails_at_another_step_keeps_the_last_save() -> void:
	var g := _game("rotate")
	g.new_game("guardian", 9)
	var bak_dir := ProjectSettings.globalize_path(g.save_path) + ".bak"
	DirAccess.make_dir_absolute(bak_dir)
	_write(bak_dir + "/keep", "x")
	g.state["gold"] = 2222
	check(not g.save(), "the save fails")
	eq(_gold_in(g.save_path), 1500, "gold in the save")
	DirAccess.remove_absolute(bak_dir + "/keep")
	DirAccess.remove_absolute(bak_dir)
	_done()
	var h: Node = _track(GameScript.new())
	h.save_path = "user://save_files_test_missing_folder/save.json"
	h.new_game("spellcaster", 10)
	eq(_messages, [GameScript.MSG_WRITE_FAILED], "messages to the player")
	check(h.has_save(), "the title offers Continue")
	check(h.load_game(), "Continue keeps the new game")
	eq(h.state["hero"]["class"], "spellcaster", "hero after Continue")
	_done()

## Android can stop the app between the steps of a save. Whatever the step,
## Continue loads the newest complete save or the one before it, never a cut
## file, and the next save leaves a save and a backup.
func test_a_save_stopped_at_any_step_loads_a_complete_game() -> void:
	var g := _game("steps")
	g.new_game("guardian", 11)
	g.state["gold"] = 2000
	g.save()
	var b_text := _read(g.save_path)
	var c := _game("steps_source")
	c.save_enabled = false
	c.state = GameScript._from_json(JSON.parse_string(b_text))
	c.state["gold"] = 3000
	var c_text: String = c.snapshot()
	# Stopped while writing the new file.
	_write(g.save_path + ".tmp", c_text.substr(0, 100))
	var h := _restart(g)
	check(h.load_game(), "stopped mid-write: loads")
	eq(int(h.state["gold"]), 2000, "stopped mid-write: the last complete save")
	# Stopped after the old save became the backup, before the new file
	# became the save.
	DirAccess.rename_absolute(ProjectSettings.globalize_path(g.save_path), ProjectSettings.globalize_path(g.save_path) + ".bak")
	_write(g.save_path + ".tmp", c_text)
	var k := _restart(g)
	check(k.has_save(), "stopped between renames: the title offers Continue")
	check(k.load_game(), "stopped between renames: loads")
	eq(int(k.state["gold"]), 3000, "stopped between renames: the newest save")
	eq(_gold_in(g.save_path), 3000, "stopped between renames: the save is in place")
	k.state["gold"] = 4000
	check(k.save(), "the next save")
	eq(_gold_in(g.save_path + ".bak"), 3000, "the backup after the next save")
	eq(_messages, [], "messages to the player")
	_done()

## Android sends focus-out and pause together, and the screens save after each
## decision. An unchanged game is written once, so the backup still holds the
## save before the last change.
func test_an_unchanged_game_is_written_once() -> void:
	var g := _game("same")
	g.new_game("guardian", 13)
	g.state["gold"] = 1700
	g.save()
	g.state["gold"] = 1900
	g.save()
	g.save()
	g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	g._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	eq(_gold_in(g.save_path), 1900, "gold in the save")
	eq(_gold_in(g.save_path + ".bak"), 1700, "gold in the backup")
	_done()

# --- A new adventure ---------------------------------------------------------

## After the player confirms a new adventure and it saves, nothing brings back
## the old one, even if the new save is damaged before its next save. After
## the next save, the backup holds the new adventure.
func test_a_saved_new_adventure_never_brings_back_the_old_one() -> void:
	var g := _game("new")
	g.new_game("guardian", 14)
	g.end_day()
	g.new_game("spellcaster", 15)
	check(not FileAccess.file_exists(g.save_path + ".bak"), "no backup of the old adventure")
	_write(g.save_path, "{")
	var h := _restart(g)
	check(not h.load_game(), "a damaged new save loads nothing")
	check(h.state.is_empty(), "no old adventure in memory")
	eq(_messages, [GameScript.MSG_UNREADABLE], "messages to the player")
	_done()
	var k := _game("new")
	k.new_game("guardian", 16)
	k.end_day()
	k.new_game("spellcaster", 17)
	k.end_day()
	_write(k.save_path, "{")
	var m := _restart(k)
	check(m.load_game(), "the backup loads")
	eq(m.state["hero"]["class"], "spellcaster", "the backup is the new adventure")
	_done()

## If Android stops the app after the old backup is gone but before the new
## adventure replaces the save, Continue still offers the old adventure. The
## player has not lost it, and can start again.
func test_a_new_adventure_stopped_before_it_saves_keeps_the_old_one() -> void:
	var g := _game("new_stop")
	g.new_game("guardian", 18)
	g.end_day()
	var n := _game("new_stop_source")
	n.save_enabled = false
	n.new_game("spellcaster", 19)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.save_path) + ".bak")
	_write(g.save_path + ".tmp", n.snapshot())
	var h := _restart(g)
	check(h.load_game(), "loads")
	eq(h.state["hero"]["class"], "guardian", "the old adventure")
	eq(int(h.state["day"]), 2, "the day of the old adventure")
	_done()

## Teaches `g`'s hero spells `way`: a building, a level-up or the standing
## stones. Returns the new spells.
func _learn(g: Node, way: String) -> Array:
	match way:
		"building":
			g.state["gold"] = 5000
			g.state["stock"] = {"timber": 9, "stone": 9, "bronze": 9}
			check(Town.build(g.state, "study", false), "the Lamp Study is built")
			return ["mend", "ward"]
		"level-up":
			g.state["hero"]["xp"] = 70
			for s in range(1, 400):
				g.state["seed"] = s
				for key in Progression.offers(g.state, 2):
					if String(key).begins_with("spell:"):
						check(Progression.choose(g.state, key), "the level-up teaches a spell")
						return [String(key).substr(6)]
		"shrine":
			var stones := World.object_by_id("shrine_star")
			eq(g.interact(stones), "shrine", "the standing stones teach")
			return [String(stones["spell"])]
	return []

## A spell that the hero learns by a building, a level-up or the standing
## stones is new until the spellbook opens. The save keeps the new mark, and
## the save after the book keeps it gone.
func test_a_new_spell_stays_marked_until_the_book_opens() -> void:
	for way in ["building", "level-up", "shrine"]:
		var g := _game("marks_" + way)
		g.new_game("spellcaster", 31)
		eq(Progression.unseen_spells(g.state), [], way + ": no mark at the start")
		var spells := _learn(g, way)
		check(not spells.is_empty() and spells.all(func(sp): return sp in g.stats()["spells"]), way + ": the hero knows %s" % [spells])
		eq(Progression.unseen_spells(g.state), spells, way + ": the new spell is marked")
		check(g.save(), way + ": saved")
		var after := _restart(g)
		check(after.load_game(), way + ": the game loads")
		eq(Progression.unseen_spells(after.state), spells, way + ": the save keeps the mark")
		check(Progression.see_spells(after.state), way + ": the book shows a new spell")
		eq(Progression.unseen_spells(after.state), [], way + ": the open book removes the mark")
		check(not Progression.see_spells(after.state), way + ": a second look changes nothing")
		check(after.save(), way + ": saved after the book")
		var again := _restart(after)
		check(again.load_game(), way + ": the game loads again")
		eq(Progression.unseen_spells(again.state), [], way + ": the mark stays gone")
	_done()

## A save from before the new marks loads with none, also for a spell that
## it learned before the update. A spell learned after the update is marked.
func test_a_save_from_before_the_marks_loads_with_none() -> void:
	var old := _game("marks_old_source")
	old.save_enabled = false
	old.new_game("spellcaster", 32)
	Town.restore(old.state["town"], "study")
	old.state["hero"].erase(Progression.SEEN_SPELLS)
	eq(Progression.unseen_spells(old.state), [], "a game without the list marks nothing")
	var g := _game("marks_old")
	_write(g.save_path, old.snapshot())
	check(g.load_game(), "the old save loads")
	eq(Progression.unseen_spells(g.state), [], "no mark after the load")
	Town.restore(g.state["town"], "library")
	eq(Progression.unseen_spells(g.state), ["haste", "starfall"], "spells learned after the update are marked")
	_done()

## A spell card seen in a battle stays seen after the battle is lost and the
## game goes back to the checkpoint.
func test_a_lost_battle_keeps_the_spells_seen_in_it() -> void:
	var g := _game("marks_defeat")
	g.save_enabled = false
	g.new_game("spellcaster", 33)
	Town.restore(g.state["town"], "study")
	g.state["army"] = [{"type": "quay_guard", "count": 1}]
	var b: Battle = g.begin_battle("lantern_market")
	eq(Progression.unseen_spells(g.state), ["mend", "ward"], "the Lamp Study's spells are new")
	check(Progression.see_spells(g.state), "the book opened in the battle")
	b.apply({"t": "auto"})
	eq(b.outcome, "lose", "one guard loses")
	g.finish_battle(b)
	eq(Progression.unseen_spells(g.state), [], "the spells stay seen")
	_done()

## A save whose seen spells are not a list of spells does not load.
func test_a_save_with_a_broken_seen_list_is_not_loaded() -> void:
	var src := _game("marks_shape_source")
	src.save_enabled = false
	src.new_game("spellcaster", 34)
	for bad in ["mend", ["mend", "fireball"], [3]]:
		var s: Dictionary = GameScript._from_json(JSON.parse_string(src.snapshot()))
		s["hero"][Progression.SEEN_SPELLS] = bad
		check(GameScript._check_state(s) != "", "the check refuses %s" % [bad])
	_done()
