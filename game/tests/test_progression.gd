extends "res://tests/test_case.gd"

func _state(cls: String, seed_value: int = 42) -> Dictionary:
	return {"seed": seed_value, "hero": {"class": cls, "xp": 0, "picks": [], "mana": 0, "learned": [], "skills_taught": {}, "artifacts": []},
		"town": Town.new_town(), "companion": ""}

## Both classes can cast from the start.
func test_both_classes_start_with_a_spell() -> void:
	for cls in Progression.CLASSES:
		var s := Progression.stats(_state(cls))
		check(s["spells"].size() >= 2, "%s knows two spells" % cls)
		check(int(s["max_mana"]) >= 10, "%s has mana" % cls)

## A level offers two different upgrades, and the offer survives a reload.
func test_level_offers_are_two_and_stable() -> void:
	var st := _state("spellcaster")
	st["hero"]["xp"] = 70
	eq(Progression.pending_levels(st), 1, "pending levels at 70 xp")
	var o1 := Progression.offers(st, 2)
	var o2 := Progression.offers(st.duplicate(true), 2)
	eq(o1.size(), 2, "offer count")
	check(o1[0] != o1[1], "offers differ")
	eq(o1, o2, "offer after reload")
	for k in o1:
		check(Progression.UPGRADES.has(k) and Progression.UPGRADES[k]["text"] != "", "%s explains its effect" % k)

## Choosing applies the upgrade. Retraining swaps it for the other offer.
func test_choose_and_retrain() -> void:
	var st := _state("guardian")
	st["hero"]["xp"] = 70
	var o := Progression.offers(st, 2)
	check(Progression.choose(st, o[0]), "choice accepted")
	eq(Progression.pending_levels(st), 0, "no pending level after choosing")
	check(not Progression.choose(st, o[1]), "a second choice is refused")
	check(Progression.retrain(st, 0), "retrain accepted")
	eq(st["hero"]["picks"][0]["pick"], o[1], "pick after retraining")

## Plays every level from 2 to 8 for 30 seeds and both classes, with town
## spells, a shrine and scholars arriving part way. Each level must offer one
## magic and one army or travel upgrade, the class speciality first. Wren's
## army card and Thea's magic card come first. Neither card may be a spell the
## hero knows or a skill at its cap, and Power needs a spell that uses it.
## Both cards must change the hero, the plain preview must exist, and the
## magic kind must differ from the previous level whenever it can. Every swap
## preview must match the real retrain, and a pointless swap must say so.
func test_every_level_offer_across_seeds_and_classes() -> void:
	var town_events := [["study"], ["library"], ["shrine"], ["scholar"]]
	for cls in Progression.CLASSES:
		var lead: String = Progression.CLASSES[cls]["speciality"]
		for seed_value in range(1, 31):
			var st := _state(cls, seed_value)
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var last_magic := ""
			for level in range(2, Progression.LEVEL_XP.size() + 1):
				var tag := "%s seed %d level %d" % [cls, seed_value, level]
				if (seed_value * 7 + level) % 3 == 0:
					_town_event(st, town_events[(seed_value + level) % town_events.size()][0], rng)
				st["hero"]["xp"] = Progression.LEVEL_XP[level - 1]
				var o := Progression.offers(st, level)
				eq(o, Progression.offers(_reload(st), level), tag + ": offer after a save and load")
				eq(o.size(), 2, tag + ": two offers")
				eq(Progression.lane(o[0]), lead, tag + ": speciality first in " + str(o))
				check(Progression.lane(o[1]) != lead, tag + ": other lane second in " + str(o))
				var s := Progression.stats(st)
				var magic: String = o[0] if lead == "magic" else o[1]
				var army: String = o[1] if lead == "magic" else o[0]
				check(not (magic.begins_with("spell:") and magic.substr(6) in s["spells"]), tag + ": %s is not already known" % magic)
				if magic == "spell:starfall":
					check(level >= 4, tag + ": Starfall waits for level 4")
				if magic == "power":
					check(_knows_power_spell(s), tag + ": Power is offered with a spell that uses it")
				if army in Progression.SKILL_KEYS:
					check(int(s[army]) < Progression.SKILL_CAP, tag + ": %s is below its cap" % army)
				var kind := "spell" if magic.begins_with("spell:") else magic
				if last_magic != "" and kind == last_magic:
					check(_magic_kinds(st, s, level).size() == 1, tag + ": magic kind %s repeats with alternatives" % kind)
				last_magic = kind
				for k in o:
					check(not _gain(st, k).is_empty(), tag + ": %s changes the hero" % k)
					check(Progression.upgrade_preview(st, k) != "", tag + ": %s has a preview" % k)
				var pick: String = o[rng.randi_range(0, 1)]
				check(Progression.choose(st, pick), tag + ": choice accepted")
				_check_swaps(st, tag)

## A save and load through JSON, as the game writes it.
func _reload(st: Dictionary) -> Dictionary:
	var GameScript: Script = load("res://autoload/game.gd")
	return GameScript._from_json(JSON.parse_string(JSON.stringify(GameScript._to_json(st))))

func _town_event(st: Dictionary, what: String, rng: RandomNumberGenerator) -> void:
	match what:
		"study", "library":
			if what == "library":
				Town.restore(st["town"], "study")
			Town.restore(st["town"], what)
		"shrine":
			if not "haste" in st["hero"]["learned"]:
				st["hero"]["learned"].append("haste")
		"scholar":
			var sk: String = Progression.SKILL_KEYS[rng.randi_range(0, 3)]
			st["hero"]["skills_taught"][sk] = int(st["hero"]["skills_taught"].get(sk, 0)) + 1

func _knows_power_spell(s: Dictionary) -> bool:
	for sp in Progression.POWER_SPELLS:
		if sp in s["spells"]:
			return true
	return false

## The magic kinds that could be offered at `level`, before variety is applied.
func _magic_kinds(st: Dictionary, s: Dictionary, level: int) -> Array:
	var kinds := ["knowledge"]
	if _knows_power_spell(s):
		kinds.append("power")
	for key in Progression.UPGRADES:
		if key.begins_with("spell:") and not key.substr(6) in s["spells"] and not (key == "spell:starfall" and level < 4):
			kinds.append("spell")
			break
	return kinds

## What choosing `key` now would change, from the real stats.
func _gain(st: Dictionary, key: String) -> Array:
	var sim: Dictionary = st.duplicate(true)
	sim["hero"]["picks"].append({"level": 0, "offers": [key, key], "pick": key})
	return Progression.stat_changes(Progression.stats(st), Progression.stats(sim))

## Every swap preview must equal the real effect of the retrain, must leave the
## save untouched, and a swap that loses nothing must keep every spell.
func _check_swaps(st: Dictionary, tag: String) -> void:
	var before: String = JSON.stringify(st)
	for i in range(st["hero"]["picks"].size()):
		var pv := Progression.swap_preview(st, i)
		var sim: Dictionary = st.duplicate(true)
		Progression.retrain(sim, i)
		eq(pv["changes"], Progression.stat_changes(Progression.stats(st), Progression.stats(sim)), tag + ": swap %d preview matches the retrain" % i)
		eq(pv["worth_it"], not pv["gains"].is_empty(), tag + ": swap %d is offered only with a gain" % i)
		if pv["no_loss"]:
			check(pv["losses"].is_empty(), tag + ": lossless swap %d has no loss" % i)
			for sp in Progression.stats(st)["spells"]:
				check(sp in Progression.stats(sim)["spells"], tag + ": lossless swap %d keeps %s" % [i, sp])
		check(String(pv["text"]) != "", tag + ": swap %d explains itself" % i)
	eq(JSON.stringify(st), before, tag + ": previews leave the save untouched")

## When every spell is known and every skill is at its cap, a level still
## offers a magic upgrade and an army upgrade that each change the hero.
func test_offers_stay_useful_at_max_stats_with_every_spell_known() -> void:
	for cls in Progression.CLASSES:
		for seed_value in range(1, 25):
			var st := _state(cls, seed_value)
			for b in ["study", "library"]:
				Town.restore(st["town"], b)
			for sk in Progression.SKILL_KEYS:
				st["hero"]["skills_taught"][sk] = Progression.SKILL_CAP
			st["hero"]["learned"] = ["ember"]
			for level in range(2, 9):
				var o := Progression.offers(st, level)
				var tag := "%s seed %d level %d" % [cls, seed_value, level]
				for k in o:
					check(not k.begins_with("spell:"), tag + ": no spell is offered once all are known, got " + k)
					check(not k in Progression.SKILL_KEYS, tag + ": no capped skill, got " + k)
					check(not _gain(st, k).is_empty(), tag + ": %s still changes the hero" % k)
				st["hero"]["xp"] = Progression.LEVEL_XP[level - 1]
				Progression.choose(st, o[0])

## Picks from an older save keep their saved offers, including two army offers
## and the old order. Loading them changes no pick, stat or spell, and a swap
## still uses the saved alternative.
func test_saved_offers_from_an_older_save_are_kept() -> void:
	var st := _state("guardian", 7)
	st["version"] = 1
	st["hero"]["xp"] = 480
	st["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"},
		{"level": 3, "offers": ["fortune", "spell:mend"], "pick": "spell:mend"},
		{"level": 4, "offers": ["logistics", "archery"], "pick": "archery"},
	]
	var saved_picks: Array = st["hero"]["picks"].duplicate(true)
	var loaded := _reload(st)
	eq(loaded["hero"]["picks"], saved_picks, "picks and offers after loading")
	eq(Progression.stats(loaded), Progression.stats(st), "stats after loading")
	eq(Progression.pending_levels(loaded), 1, "one level still to choose")
	var o := Progression.offers(loaded, 5)
	eq(Progression.lane(o[0]), "army", "the next offer follows the new rule")
	eq(loaded["hero"]["picks"], saved_picks, "making the next offer changes no saved pick")
	check(Progression.retrain(loaded, 0), "an old pick can be swapped")
	eq(loaded["hero"]["picks"][0]["pick"], "leadership", "the swap uses the saved alternative")
	eq(loaded["hero"]["picks"][0]["offers"], ["attack", "leadership"], "the saved offers stay")

## A spell chosen at a level and later taught by the Lamp Study makes that
## pick redundant. The hero keeps the spell, and the alternative becomes a
## upgrade that loses nothing. Nothing changes until the player swaps.
func test_a_chosen_spell_taught_later_by_a_building_offers_a_swap_that_loses_nothing() -> void:
	var st := _state("spellcaster")
	st["hero"]["xp"] = 60
	st["hero"]["picks"] = [{"level": 2, "offers": ["spell:mend", "attack"], "pick": "spell:mend"}]
	var pv := Progression.swap_preview(st, 0)
	check(not pv["no_loss"], "before the Lamp Study, a swap costs Mend")
	check("Lose Mend" in pv["losses"], "the preview says Mend would go")
	eq(Progression.lossless_swaps(st), [], "no lossless swap yet")
	Town.restore(st["town"], "study")
	var picks_before: Array = st["hero"]["picks"].duplicate(true)
	pv = Progression.swap_preview(st, 0)
	check(pv["no_loss"], "after the Lamp Study, the swap loses nothing")
	eq(pv["gains"], ["+1 Attack"], "the swap gains Attack")
	eq(pv["pick_also_from"], ["the Lamp Study"], "the pick names the building")
	check(String(pv["text"]).contains("Lamp Study") and String(pv["text"]).contains("keep it"), "the text says the spell stays: " + pv["text"])
	eq(Progression.lossless_swaps(st), [0], "the lossless swap is listed")
	eq(Progression.swap_hint(st), "You also know Mend from the Lamp Study. In town, swap your level 2 choice for +1 Attack and keep Mend.", "the hint for the map")
	eq(st["hero"]["picks"], picks_before, "the pick is not changed for the player")
	Progression.retrain(st, 0)
	var s := Progression.stats(st)
	check("mend" in s["spells"], "Mend is still known after the swap")
	eq(int(s["attack"]), 1, "Attack rose by one")
	eq(Progression.lossless_swaps(st), [], "swapping back would now cost Attack")
	eq(Progression.swap_hint(st), "", "no hint once the swap is made")

## A spell from a shrine makes an earlier pick of the same spell redundant too.
func test_a_chosen_spell_from_a_shrine_offers_a_swap_that_loses_nothing() -> void:
	var st := _state("guardian")
	st["hero"]["xp"] = 60
	st["hero"]["picks"] = [{"level": 2, "offers": ["defense", "spell:haste"], "pick": "spell:haste"}]
	st["hero"]["learned"] = ["haste"]
	var pv := Progression.swap_preview(st, 0)
	check(pv["no_loss"], "the shrine makes the swap lose nothing")
	eq(pv["pick_also_from"], ["a shrine"], "the pick names the shrine")
	eq(pv["gains"], ["+1 Defence"], "the swap gains Defence")

## The opposite case: when the alternative is a spell the hero already knows
## from a building or another level, swapping to it gains nothing, so the
## preview marks it as not worth it and names the source.
func test_a_redundant_alternative_is_not_worth_swapping_to() -> void:
	var st := _state("guardian")
	st["hero"]["xp"] = 300
	st["hero"]["picks"] = [{"level": 2, "offers": ["attack", "spell:mend"], "pick": "attack"}]
	Town.restore(st["town"], "study")
	var pv := Progression.swap_preview(st, 0)
	check(not pv["worth_it"], "swapping to Mend gains nothing")
	eq(pv["gains"], [], "no gain")
	eq(pv["losses"], ["-1 Attack"], "only a loss")
	check(String(pv["text"]).contains("already know Mend from the Lamp Study"), "the text names the source: " + pv["text"])

	st = _state("guardian")
	st["hero"]["xp"] = 300
	st["hero"]["picks"] = [
		{"level": 2, "offers": ["attack", "spell:ember"], "pick": "attack"},
		{"level": 3, "offers": ["defense", "spell:ember"], "pick": "spell:ember"},
	]
	pv = Progression.swap_preview(st, 0)
	check(not pv["worth_it"], "Ember Bolt from level 3 makes the level 2 swap pointless")
	check(String(pv["text"]).contains("your level 3 choice"), "the text names the other level: " + pv["text"])
	check(not Progression.swap_preview(st, 1)["no_loss"], "level 3 is the only source, so its swap costs Ember Bolt")

## A skill at its cap is never offered, at a level or by the next offer after
## a scholar. Attack, Defence, Power and Knowledge have no cap and repeat.
## A swap into a skill past its cap previews the real change.
func test_capped_skills_are_not_offered_and_others_repeat() -> void:
	var seen := {}
	for seed_value in range(1, 41):
		var st := _state("guardian", seed_value)
		st["hero"]["skills_taught"] = {"leadership": 2, "fortune": 3, "archery": 3, "logistics": 3}
		st["hero"]["learned"] = ["ember"]
		for level in range(2, 9):
			var o := Progression.offers(st, level)
			for k in o:
				check(not k in Progression.SKILL_KEYS, "seed %d level %d: capped skill %s offered" % [seed_value, level, k])
				seen[k] = int(seen.get(k, 0)) + 1
			st["hero"]["xp"] = Progression.LEVEL_XP[level - 1]
			Progression.choose(st, o[0])
		var counts := {}
		for p in st["hero"]["picks"]:
			counts[p["pick"]] = int(counts.get(p["pick"], 0)) + 1
		for k in counts:
			if counts[k] > 1:
				check(not k.begins_with("spell:"), "seed %d: spell %s chosen twice" % [seed_value, k])
	for k in ["attack", "defense", "power", "knowledge"]:
		check(int(seen.get(k, 0)) > 40, "%s repeats across levels, seen %d times" % [k, int(seen.get(k, 0))])

	var st := _state("guardian")
	st["hero"]["xp"] = 300
	st["hero"]["skills_taught"] = {"leadership": 2}
	st["hero"]["picks"] = [{"level": 2, "offers": ["attack", "leadership"], "pick": "attack"}]
	eq(int(Progression.stats(st)["leadership"]), 3, "Leadership is at its cap")
	var pv := Progression.swap_preview(st, 0)
	eq(pv["changes"], ["-1 Attack", "+1 Morale"], "the swap preview shows the real change")

## Swapping is free and reversible. Swapping twice restores the hero exactly,
## changes no other pick, and never leaves mana above the new maximum.
func test_swapping_twice_restores_the_hero() -> void:
	var st := _state("spellcaster", 11)
	st["hero"]["xp"] = 480
	st["hero"]["picks"] = [
		{"level": 2, "offers": ["knowledge", "fortune"], "pick": "knowledge"},
		{"level": 3, "offers": ["spell:mend", "attack"], "pick": "spell:mend"},
	]
	st["hero"]["mana"] = int(Progression.stats(st)["max_mana"])
	var before := Progression.stats(st)
	var level3: Dictionary = st["hero"]["picks"][1].duplicate(true)
	check(Progression.retrain(st, 0), "first swap")
	eq(st["hero"]["picks"][0]["pick"], "fortune", "now Fortune")
	eq(int(st["hero"]["mana"]), int(Progression.stats(st)["max_mana"]), "mana fits the lower maximum")
	eq(st["hero"]["picks"][1], level3, "the other pick is untouched")
	check(Progression.retrain(st, 0), "second swap")
	eq(Progression.stats(st), before, "the hero is back as before")
	check(not Progression.retrain(st, 5), "a missing level is refused")

## The level-up preview uses the hero's real numbers.
func test_upgrade_preview_uses_real_numbers() -> void:
	var st := _state("spellcaster")
	eq(Progression.upgrade_preview(st, "power"), "Power 2 → 3. Ember Bolt 26 → 34 damage.", "Power preview")
	eq(Progression.upgrade_preview(st, "knowledge"), "Mana 20 → 30. That is about two more spells in each fight.", "Knowledge preview")
	eq(Progression.upgrade_preview(st, "logistics"), "Movement 36 → 44. Travel up to 4 more road tiles each day.", "Logistics preview")
	var mend := Progression.upgrade_preview(st, "spell:mend")
	check(mend.contains("29 health") and mend.contains("Lamp Study also teaches it"), "Mend preview: " + mend)
	var wren := _state("guardian")
	eq(Progression.upgrade_preview(wren, "leadership"), "Morale +1 → +2. Each stack has an 8% higher chance to act twice in a round.", "Leadership preview")
	check(Progression.upgrade_preview(wren, "spell:starfall").contains("Star Library"), "Starfall names the Star Library")
	eq([Progression.lane_label("spell:mend"), Progression.lane_label("power"), Progression.lane_label("fortune"), Progression.lane_label("logistics")],
		["Magic", "Magic", "Army", "Travel"], "card labels")
