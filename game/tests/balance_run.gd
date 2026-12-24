extends SceneTree
## Headless balance playtest. Plays the whole adventure once for every
## combination of hero, companion, play style and seed, and writes one JSON
## line per run. tools/balance_report.py turns the lines into tables.
##
## Run from the game folder, with HOME pointing at a scratch folder so the
## real save is never touched:
##   Godot --headless --path . --script res://tests/balance_run.gd -- \
##     --out=/tmp/runs.jsonl --seeds=1-24 --styles=beginner,bot,careful
##
## Arguments after "--":
##   --out=PATH          JSON lines output. Required.
##   --seeds=A-B         Inclusive seed range. Default 1-24.
##   --heroes=a,b        Default guardian,spellcaster.
##   --companions=a,b    Default bram,odile.
##   --styles=a,b        Names from STYLES below. Default: all of them.
##   --label=TEXT        Copied into every line, to tell rule variants apart.

const Player := preload("res://tests/balance_player.gd")

## The moves that a site may cost from the hero's way for the steward styles
## to turn aside to it, about ten tiles of grass.
const SITE_NEAR := 30

## Play styles. Each one is a profile for balance_player.gd. Keys that a style
## leaves out keep the defaults in balance_player.gd.
const STYLES := {
	# The same opening hero can leave town untouched, hire by hand, or
	# authorise the steward. Keep those results separate in reports.
	"defeat_help": {"town": "help", "chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "auto"},
	"no_town": {"town": "idle", "chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "auto"},
	"manual_town": {"town": "manual", "chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto"},
	"manual_hint": {"town": "manual", "chest": "skip", "reinforce": "after_defeat", "pickups": "none", "level": "random", "combat": "auto"},
	# A player who builds troop dwellings by hand and hires before each lantern.
	"manual_build": {"town": "manual", "build": "plan", "plan": "defence", "chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto"},
	# A first-time player: quick combat, no detours for chests or gold, takes a
	# random level-up offer and never calls reinforcements.
	"beginner": {"chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "auto"},
	# The same beginner, who follows the defeat hint and fetches troops after a loss.
	"beginner_hint": {"chest": "skip", "reinforce": "after_defeat", "pickups": "none", "level": "random", "combat": "auto"},
	# The route of the original test bot: chest for experience, troops before
	# each lantern, first level offer, quick combat.
	"bot": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto"},
	# A thorough player who uses quick combat: takes every pickup on the way and
	# fetches troops before every fight.
	"thorough_auto": {"chest": "xp", "reinforce": "always", "pickups": "near", "level": "first", "combat": "auto"},
	# A careful player who plays each battle by hand, with the bot's route.
	"careful": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "careful"},
	# A beginner's route, but each battle played by hand.
	"beginner_manual": {"chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "careful"},
	# Strategy variants of the bot route, one change each.
	"bot_gold_chest": {"chest": "gold", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto"},
	"bot_second_pick": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "second", "combat": "auto"},
	"bot_defence_plan": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto", "plan": "defence"},
	"bot_magic_plan": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto", "plan": "magic"},
	# Styles for timber, stone and bell bronze. Each keeps a route above and
	# adds one habit with the materials.
	# A beginner who explores a little: takes the loose finds within a short
	# walk and claims the sawmill by Saltmere.
	"modest": {"chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "auto",
		"finds": "near", "sites": ["sawmill"]},
	# The bot's route, plus the one site that sends bell bronze.
	"one_site": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto",
		"sites": ["foundry"]},
	# The bot's route, plus every site and every loose find.
	"all_sites": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto",
		"finds": "all", "sites": ["all"]},
	# The hand builder, who buys at the market what the next building lacks.
	"market_buyer": {"town": "manual", "build": "plan", "plan": "defence", "chest": "xp", "reinforce": "before_lantern",
		"pickups": "none", "level": "first", "combat": "auto", "market": "missing"},
	# A player who aims for a Bell Warden: builds the dwellings by hand, takes
	# the finds, claims the foundry, buys what is missing and fetches the
	# Warden at once.
	"warden": {"town": "manual", "plan": "defence", "chest": "xp", "reinforce": "before_lantern", "pickups": "none",
		"level": "first", "combat": "auto", "finds": "near", "sites": ["foundry", "quarry"], "market": "missing", "aim": "warden"},
	# The same aim with the steward on the Defence plan, every site and the finds.
	"warden_steward": {"chest": "xp", "reinforce": "before_lantern", "pickups": "none", "level": "first", "combat": "auto",
		"plan": "defence", "finds": "all", "sites": ["all"]},
	# A beginner who leaves the town to Hester, with Auto-build, Auto-hire and
	# Auto-send on, under each plan. She claims a site when her way passes
	# within SITE_NEAR moves of it: the sawmill and the quarry near the start,
	# and the bell foundry beside the road east of the river.
	"steward_growth": {"chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "auto",
		"plan": "growth", "sites": ["all"], "site_reach": SITE_NEAR},
	"steward_defence": {"chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "auto",
		"plan": "defence", "sites": ["all"], "site_reach": SITE_NEAR},
	"steward_magic": {"chest": "skip", "reinforce": "never", "pickups": "none", "level": "random", "combat": "auto",
		"plan": "magic", "sites": ["all"], "site_reach": SITE_NEAR},
}

func _args() -> Dictionary:
	var a := {"seeds": "1-24", "heroes": "guardian,spellcaster", "companions": "bram,odile",
		"styles": ",".join(STYLES.keys()), "label": "", "out": ""}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv := arg.substr(2).split("=", true, 1)
			a[kv[0]] = kv[1]
	return a

func _initialize() -> void:
	var a := _args()
	var game := root.get_node("Game")
	game.save_enabled = false
	if a["out"] == "":
		push_error("--out is required")
		quit(2)
		return
	var f := FileAccess.open(a["out"], FileAccess.WRITE)
	var lo := int(a["seeds"].split("-")[0])
	var hi := int(a["seeds"].split("-")[-1])
	var n := 0
	for style in a["styles"].split(","):
		if not STYLES.has(style):
			push_error("unknown style " + style)
			quit(2)
			return
		for hero in a["heroes"].split(","):
			for comp in a["companions"].split(","):
				for seed_value in range(lo, hi + 1):
					f.store_line(JSON.stringify(_one(game, hero, comp, style, seed_value, a["label"])))
					n += 1
	f.close()
	print("wrote %d runs to %s" % [n, a["out"]])
	quit(0)

func _one(game: Node, hero: String, comp: String, style: String, seed_value: int, label: String) -> Dictionary:
	game.new_game(hero, seed_value)
	var p = Player.new(game, comp, STYLES[style])
	var ok: bool = p.play()
	var defeats := 0
	for bt in p.battles:
		if bt["outcome"] != "win":
			defeats += 1
	return {
		"label": label, "hero": hero, "companion": comp, "style": style, "seed": seed_value,
		"ending": ok, "stuck": p.stuck_reason, "day": int(game.state["day"]), "level": game.level(),
		"battles": p.battles, "defeats": defeats, "steps": p.steps,
		"reinforce_calls": p.reinforce_calls, "troops_called": p.troops_called,
		"passing_calls": p.passing_calls, "troops_passing": p.troops_passing,
		"picks": p.picked, "pickups": p.pickups_taken, "army_end": game.state["army"],
		"gold_end": int(game.state["gold"]), "built": game.state["town"]["built"].keys(),
		"stock_end": Materials.stock(game.state).duplicate(), "claims": p.claims, "abandoned": p.abandoned,
		"trades": p.trades, "level_days": p.level_days, "first_join": p.first_join,
		"steward_stuck_days": p.steward_stuck_days, "steward_skip_days": p.steward_skip_days,
		"by_hand": p.bought_by_hand, "built_days": p.built_days, "waits": p.waits, "town_joined": p.town_joined,
		"start_army": Progression.CLASSES[hero]["army"], "garrison_end": game.state["town"]["garrison"], "finds": p.pickups_taken.filter(func(id): return World.object_by_id(id).get("type", "") == "find"),
		"log": p.log_lines if not ok else [],
	}
