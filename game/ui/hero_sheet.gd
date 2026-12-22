extends RefCounted
## The hero and army sheet. It opens from the sidebar portrait, the army strip,
## the companions and the hero on the map. It only shows information, so it
## cannot change the game. Close and Android Back both close it.

const Spellbook := preload("res://ui/spellbook.gd")

const TRAITS := {
	"steadfast": "Strikes back after every melee attack, not only the first.",
	"flyer": "Flies over obstacles and other stacks.",
	"flank": "Deals 25% more damage to shooters.",
	"slow": "A bite slows the target by 2 for one round.",
	"ward": "Takes half damage from spells.",
	"drain": "Heals by half the damage it deals.",
}

const COMPANIONS := {
	"mote": "A memory moth. Its glow opened the old market road.",
	"bram": "Bram, the millwright: +1 defence for the army and +1 morale. He can mend the river bridge.",
	"odile": "Odile, the marsh guide: +8 moves a day and +1 morale. She leads the army across the marsh.",
}

const SKILLS := ["leadership", "fortune", "archery", "logistics"]

## Builds the sheet as a full-screen overlay. `focus` is the index of an army
## stack to highlight, or -1 to start with the hero.
static func build(focus: int = -1) -> Control:
	var h: Dictionary = Game.state["hero"]
	var st := Game.stats()
	var outer := UI.vbox(10)
	var head := UI.hbox(12)
	var title := UI.label("%s and the army" % h["name"], 28, UI.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	outer.add_child(head)

	var cols := UI.hbox(16)
	cols.add_child(_scroll(_hero_column(h, st), Vector2(470, 0)))
	var army := _army_column(focus)
	var army_scroll := _scroll(army["box"], Vector2(560, 0))
	cols.add_child(army_scroll)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(cols)
	var panel := UI.panel(outer)
	panel.custom_minimum_size = Vector2(0, 0)
	var ov := UI.overlay(panel, 0.55)
	ov.set_meta("closable", true)
	ov.set_meta("hero_sheet", true)
	head.add_child(UI.button("Spellbook", func():
		# Main closes its topmost child on Back. Keep the army sheet and
		# its two scroll positions underneath the book.
		var book := Spellbook.new().guide()
		book.set_meta("closable", true)
		ov.get_parent().add_child(book), 166))
	head.add_child(UI.button("Close", ov.queue_free, 140))
	# The panel never grows past the screen. Its height follows the viewport.
	ov.resized.connect(func():
		cols.custom_minimum_size.y = clampf(ov.size.y - 150.0, 240.0, 560.0))
	if army["focus"] != null:
		var target: Control = army["focus"]
		# A deferred call on the node is dropped if the sheet closes first.
		army_scroll.ready.connect(func(): army_scroll.call_deferred("ensure_control_visible", target))
	return ov

static func _scroll(child: Control, min_size: Vector2) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.custom_minimum_size = min_size
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s

static func _hero_column(h: Dictionary, st: Dictionary) -> VBoxContainer:
	var col := UI.vbox(8)
	var top := UI.hbox(12)
	top.add_child(UI.portrait(h["class"], 96))
	var who := UI.vbox(2)
	who.add_child(UI.label(h["name"], 26, UI.GOLD))
	who.add_child(UI.label("Level %d %s" % [Game.level(), Progression.CLASSES[h["class"]]["title"]], 19))
	var nxt := Progression.xp_to_next(int(h["xp"]))
	who.add_child(UI.label("%d xp. %s" % [int(h["xp"]), ("%d more to the next level." % nxt) if nxt > 0 else "Highest level."], 17, UI.DIM))
	who.add_child(UI.label("Mana %d of %d  ·  %d moves a day" % [int(h["mana"]), int(st["max_mana"]), int(st["max_mp"])], 17, UI.BLUE))
	top.add_child(who)
	col.add_child(top)

	col.add_child(UI.label("Strengths", 21, UI.GOLD))
	for row in [
		["Attack", st["attack"], "Each point: every stack deals about 5% more damage."],
		["Defence", st["defense"], "Each point: every stack takes about 3% less damage."],
		["Power", st["power"], "Makes Ember Bolt, Mend and Starfall stronger."],
		["Knowledge", st["knowledge"], "10 mana for each point."],
		["Morale", st["morale"], "Each point: 8% chance that a stack acts twice."],
		["Luck", st["luck"], "Each point: 8% chance that an attack deals double damage."],
	]:
		col.add_child(_stat_row(row[0], int(row[1]), row[2]))

	var skills: Array = []
	for k in SKILLS:
		if int(st.get(k, 0)) > 0:
			skills.append(k)
	if not skills.is_empty():
		col.add_child(UI.label("Skills", 21, UI.GOLD))
		for k in skills:
			col.add_child(UI.label("%s %d: %s" % [Progression.UPGRADES[k]["name"], int(st[k]), Progression.UPGRADES[k]["text"]], 17, UI.INK, true))

	var learned: Array[String] = []
	for sp in st["spells"]:
		learned.append(Creatures.SPELLS[sp]["name"])
	col.add_child(UI.label("Spells", 21, UI.GOLD))
	col.add_child(UI.label(" · ".join(learned), 18, UI.BLUE, true))

	if not h["artifacts"].is_empty():
		col.add_child(UI.label("Found on the road", 21, UI.GOLD))
		for a in h["artifacts"]:
			var info: Dictionary = Progression.ARTIFACTS[a]
			col.add_child(UI.label("%s: %s" % [info["name"], info["text"]], 17, UI.INK, true))

	var comps := companions()
	if not comps.is_empty():
		col.add_child(UI.label("Travelling with you", 21, UI.GOLD))
		for c in comps:
			var row := UI.hbox(10)
			row.add_child(UI.portrait(c, 48))
			row.add_child(UI.label(COMPANIONS[c], 17, UI.INK, true))
			col.add_child(row)
	return col

static func _stat_row(name: String, value: int, text: String) -> HBoxContainer:
	var row := UI.hbox(10)
	var n := UI.label("%s %+d" % [name, value] if name in ["Morale", "Luck"] else "%s %d" % [name, value], 18)
	n.custom_minimum_size = Vector2(130, 0)
	row.add_child(n)
	var t := UI.label(text, 16, UI.DIM, true)
	t.custom_minimum_size.x = 220
	row.add_child(t)
	return row

## The companions with the hero, by portrait key.
static func companions() -> Array:
	var out: Array = []
	if Game.flag("moth"):
		out.append("mote")
	if Game.state.get("companion", "") != "":
		out.append(String(Game.state["companion"]))
	return out

static func _army_column(focus: int) -> Dictionary:
	var col := UI.vbox(8)
	var army: Array = Game.state["army"]
	var total := 0
	for a in army:
		total += int(a["count"])
	col.add_child(UI.label("Army: %d creatures in %d stack%s" % [total, army.size(), "" if army.size() == 1 else "s"], 21, UI.GOLD))
	var focus_ctrl: Control = null
	for i in range(army.size()):
		var a: Dictionary = army[i]
		var card := _stack_card(String(a["type"]), int(a["count"]))
		var bg := Color(0.26, 0.2, 0.1, 0.96) if i == focus else Color(0.1, 0.12, 0.2, 0.92)
		var p := UI.panel(card, bg)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# A swipe that starts on a card scrolls the list.
		p.mouse_filter = Control.MOUSE_FILTER_PASS
		col.add_child(p)
		if i == focus:
			focus_ctrl = p
	return {"box": col, "focus": focus_ctrl}

static func _stack_card(type_key: String, count: int) -> HBoxContainer:
	var t: Dictionary = Creatures.t(type_key)
	var row := UI.hbox(12)
	row.add_child(UI.troop_icon(type_key, 76))
	var txt := UI.vbox(3)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_child(UI.label("%d %s" % [count, t["name"] if count == 1 else t["name"] + "s"], 21, UI.GOLD))
	txt.add_child(UI.label("Health %d each, %d in all  ·  Attack %d  ·  Defence %d" % [int(t["hp"]), int(t["hp"]) * count, int(t["atk"]), int(t["def"])], 16, UI.INK, true))
	var reach := "Shoots %d times a battle" % int(t["shots"]) if int(t["shots"]) > 0 else "Fights in melee"
	txt.add_child(UI.label("Damage %d–%d each  ·  Speed %d  ·  %s" % [int(t["dmin"]), int(t["dmax"]), int(t["speed"]), reach], 16, UI.INK, true))
	for tr in t["traits"]:
		if TRAITS.has(tr):
			txt.add_child(UI.label("· " + TRAITS[tr], 16, UI.BLUE, true))
	# A blurb names a creature's traits in short, so it shows only when no
	# trait line says the same.
	if t["traits"].is_empty():
		txt.add_child(UI.label(String(t["blurb"]), 16, UI.DIM, true))
	row.add_child(txt)
	return row
