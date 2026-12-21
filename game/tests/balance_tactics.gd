extends RefCounted
## Hand-played battle tactics for the balance playtest.
##
## This stands in for a player who plays each turn instead of using quick
## combat. It uses only the commands that the battle screen sends: spell, shoot,
## attack, wait, defend and move. It is a plain, careful style, not an optimal
## one, so the gap between it and quick combat is a lower bound on how much
## skill can change a result.
##
## Each turn:
##   1. Cast one spell if a useful one is affordable (see _choose_spell).
##   2. The protected Lantern Moths always defend.
##   3. A shooter that is not blocked shoots the stack it would hurt most.
##   4. A melee stack attacks when the trade is good: the value it removes is at
##      least the value it expects to lose to the strike back.
##   5. Otherwise it waits once, so enemies come to it, and then defends. It
##      walks toward enemy shooters, because they would shoot it while it holds.

## Plays the battle to the end. Returns the number of player commands sent.
static func play(b: Battle) -> int:
	var sent := 0
	while b.outcome == "" and sent < 600:
		var s := b.active()
		if s.is_empty() or s["side"] != "player":
			break
		sent += 1
		if not b.apply(_choose(b, s)):
			# Never stall: an illegal choice falls back to defending.
			b.apply({"t": "defend"})
	return sent

static func _choose(b: Battle, s: Dictionary) -> Dictionary:
	if b.hero_cast_round != b.round_no:
		var sp := _choose_spell(b, s)
		if not sp.is_empty():
			return sp
	if s["type"] == b.protect_type:
		return {"t": "defend"}
	var foes := b.enemies_of(s)
	if b.can_shoot(s):
		var best := _best_by(b, foes, func(f): return b._value(f, b._avg(b.damage_range(s, f, "ranged"))))
		return {"t": "shoot", "target": best["id"]}
	var opt := _best_melee(b, s)
	var waited: bool = b.waited_this_round.has(s["id"])
	if not opt.is_empty() and (opt["gain"] >= opt["risk"] or waited or b.round_no >= 3):
		return {"t": "attack", "target": opt["target"], "from": [opt["cell"].x, opt["cell"].y]}
	if not waited:
		return {"t": "wait"}
	var shooters := []
	for f in foes:
		if f["shots"] > 0:
			shooters.append(f)
	if not shooters.is_empty():
		var cell := _closest_cell(b, s, shooters)
		if cell != s["pos"]:
			return {"t": "move", "to": [cell.x, cell.y]}
	return {"t": "defend"}

## The best melee attack this stack can make now, or {} if none is in reach.
static func _best_melee(b: Battle, s: Dictionary) -> Dictionary:
	var r := b.reach(s)
	var out := {}
	var best := -INF
	for f in b.enemies_of(s):
		for c in Hex.neighbors(f["pos"]):
			if not r.has(c):
				continue
			var gain: float = b._value(f, b._avg(b.damage_range(s, f, "melee")))
			var risk := 0.0
			if f["reaction"] or b._steadfast(f):
				# Strike back from what is left of the target after the hit.
				var left: Dictionary = f.duplicate()
				b._apply_damage_to(left, int(b._avg(b.damage_range(s, f, "melee"))))
				if b.alive(left):
					risk = b._value(s, b._avg(b.damage_range(left, s, "retaliate")))
			var score: float = gain - risk - 0.01 * r[c]
			if score > best:
				best = score
				out = {"target": f["id"], "cell": c, "gain": gain, "risk": risk}
	return out

static func _closest_cell(b: Battle, s: Dictionary, targets: Array) -> Vector2i:
	var r := b.reach(s)
	var best: Vector2i = s["pos"]
	var best_d := 999
	for c in r:
		for f in targets:
			var d := Hex.distance(c, f["pos"])
			if d < best_d:
				best_d = d
				best = c
	return best

static func _best_by(_b: Battle, items: Array, score: Callable) -> Dictionary:
	var best: Dictionary = {}
	var best_v := -INF
	for it in items:
		var v: float = score.call(it)
		if v > best_v:
			best_v = v
			best = it
	return best

## One spell per round, chosen in this order:
##   Starfall when two or more enemy stacks remain.
##   Ember Bolt on the enemy stack that would lose the most value.
##   Mend on an allied stack that lost a third of its creatures.
##   Glimmer on the target this stack is about to attack, if its defence is 5 or more.
##   Lantern Ward on the allied stack with the most health that an enemy can reach.
static func _choose_spell(b: Battle, s: Dictionary) -> Dictionary:
	var foes := b.side_alive("enemy")
	if foes.is_empty():
		return {}
	if b.can_cast("starfall") and foes.size() >= 2:
		return {"t": "spell", "spell": "starfall", "target": foes[0]["id"]}
	if b.can_cast("ember"):
		var amount := Creatures.spell_amount("ember", int(b.hero["power"]))
		var t := _best_by(b, foes, func(f): return b._value(f, float(amount)))
		return {"t": "spell", "spell": "ember", "target": t["id"]}
	if b.can_cast("mend"):
		for a in b.side_alive("player"):
			if a["count"] * 3 <= a["start_count"] * 2:
				return {"t": "spell", "spell": "mend", "target": a["id"]}
	if b.can_cast("glimmer") and s["type"] != b.protect_type:
		var target := {}
		if b.can_shoot(s):
			target = _best_by(b, foes, func(f): return b._value(f, b._avg(b.damage_range(s, f, "ranged"))))
		else:
			var opt := _best_melee(b, s)
			if not opt.is_empty():
				target = b.stack_by_id(opt["target"])
		if not target.is_empty() and not target["marked"] and b._defense_stat(target) >= 5:
			return {"t": "spell", "spell": "glimmer", "target": target["id"]}
	if b.can_cast("ward"):
		var best := {}
		var best_hp := 0
		for a in b.side_alive("player"):
			if a["ward"] > 0:
				continue
			var threatened := false
			for f in foes:
				if f["shots"] > 0 or b.reach(f).has(a["pos"]) or Hex.distance(f["pos"], a["pos"]) <= Creatures.t(f["type"])["speed"] + 1:
					threatened = true
					break
			if threatened and b.total_hp(a) > best_hp:
				best_hp = b.total_hp(a)
				best = a
		if not best.is_empty():
			return {"t": "spell", "spell": "ward", "target": best["id"]}
	return {}
