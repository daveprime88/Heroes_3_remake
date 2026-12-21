extends "res://tests/test_case.gd"

func _state(cls: String) -> Dictionary:
	return {"seed": 42, "hero": {"class": cls, "xp": 0, "picks": [], "mana": 0, "learned": [], "skills_taught": {}, "artifacts": []},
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
