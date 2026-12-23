extends RefCounted
## The two travellers in the market, side by side as cards in the look of the
## level-up cards: the portrait and name, the road to the mill as a picture
## with a few words, and what the companion gives as a picture with a number.
## Each card has its own Choose button. Not yet closes the panel.

const TownIcon := preload("res://ui/town_icon.gd")
const RewardIcon := preload("res://ui/reward_icon.gd")
const CompanionIcon := preload("res://ui/companion_icon.gd")
const UpgradeCard := preload("res://ui/upgrade_card.gd")

## The road each companion takes to the mill, as a picture and a few words.
const ROUTES := {
	"bram": {"icon": "bridge", "words": "Fight the sentries"},
	"odile": {"icon": "reeds", "words": "Skip the sentries"},
}

## What companion `comp` adds to the hero's stats in `state`, from the rules:
## {"defence": 1, "road_tiles": 0, "morale": 1}. Road tiles are the extra
## movement a day divided by the cost of a road tile.
static func gains(state: Dictionary, comp: String) -> Dictionary:
	var alone: Dictionary = state.duplicate(true)
	alone["companion"] = ""
	var joined: Dictionary = state.duplicate(true)
	joined["companion"] = comp
	var a := Progression.stats(alone)
	var b := Progression.stats(joined)
	return {"defence": int(b["defense"]) - int(a["defense"]),
		"road_tiles": (int(b["max_mp"]) - int(a["max_mp"])) / int(World.COST["="]),
		"morale": int(b["morale"]) - int(a["morale"])}

## The companion's main gift as a card figure: {"icon": ..., "to": "+1",
## "unit": "Defence"}.
static func figure(state: Dictionary, comp: String) -> Dictionary:
	var g := gains(state, comp)
	if g["defence"] > 0:
		return {"icon": "defence", "to": "+%d" % g["defence"], "unit": "Defence"}
	return {"icon": "movement", "to": "+%d" % g["road_tiles"], "unit": "road tiles a day"}

## "Bram" and "Millwright" from "Bram, millwright".
static func _names(comp: String) -> Array:
	var full: String = World.PEOPLE[comp]["name"]
	var role := full.get_slice(", ", 1)
	return [full.get_slice(",", 0), role.substr(0, 1).to_upper() + role.substr(1)]

static func _icon(kind: String, px: float) -> Control:
	if kind == "movement":
		return RewardIcon.new(kind, px)
	return TownIcon.new(kind, px)

## One traveller's card. `on_choose` runs when the player taps Choose.
static func card(state: Dictionary, comp: String, on_choose: Callable) -> PanelContainer:
	var names := _names(comp)
	var col := UI.vbox(10)
	col.custom_minimum_size = Vector2(360, 0)
	var head := UI.hbox(14)
	head.add_child(UI.portrait(comp, 104))
	var who := UI.vbox(2)
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(UI.heading(names[0], 30))
	who.add_child(UI.label(names[1], 18, UI.DIM))
	head.add_child(who)
	col.add_child(head)

	var route := UI.hbox(12)
	route.name = "Route"
	route.add_child(CompanionIcon.new(ROUTES[comp]["icon"], 60))
	var words := UI.label(ROUTES[comp]["words"], 22, UI.INK)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	route.add_child(words)
	col.add_child(route)

	var f := figure(state, comp)
	var gift := UI.hbox(12)
	gift.name = "Gift"
	gift.add_child(_icon(f["icon"], 60))
	var nums := UI.vbox(0)
	nums.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# The figure typeface of the level-up cards, in which "+1" never reads as "+I".
	var big := UpgradeCard.figure_label(f["to"], 40)
	big.name = "Figure"
	nums.add_child(big)
	nums.add_child(UI.label(f["unit"], 17, UI.DIM))
	gift.add_child(nums)
	var morale := UI.hbox(6)
	morale.name = "Morale"
	morale.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	morale.alignment = BoxContainer.ALIGNMENT_END
	morale.add_child(TownIcon.new("morale", 32))
	var m := UI.label("+%d Morale" % int(gains(state, comp)["morale"]), 18, UI.INK)
	m.name = "Count"
	morale.add_child(m)
	gift.add_child(morale)
	col.add_child(gift)

	var b := UI.large_button("Choose", on_choose)
	b.name = "Choose" + names[0]
	col.add_child(b)
	var p := UI.panel(col)
	p.name = "Card" + names[0]
	return p

## The whole panel as a full-screen overlay. `on_choose` gets "bram" or
## "odile". Its buttons take a tap only after the delay of a story choice, so
## a tap that was meant for the map cannot pick a companion.
static func build(state: Dictionary, on_choose: Callable, on_not_yet: Callable) -> Control:
	var col := UI.vbox(12)
	col.add_child(UI.heading("Choose a companion", 32, true))
	var sub := UI.label("One comes with you to the mill. The other stays in town.", 18, UI.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var row := UI.hbox(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for comp in World.COMPANIONS:
		var c: String = comp
		row.add_child(card(state, c, func(): on_choose.call(c)))
	col.add_child(row)
	var later := UI.button("Not yet", on_not_yet, 220)
	later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(later)
	var ov := UI.overlay(col, 0.7)
	ov.set_meta("companions", true)
	var buttons := col.find_children("*", "Button", true, false)
	for b in buttons:
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The timer is a child of the overlay, so it never fires after it goes.
	var gate := Timer.new()
	gate.one_shot = true
	gate.wait_time = preload("res://ui/dialogue.gd").CHOICE_DELAY_MS / 1000.0
	gate.autostart = true
	gate.timeout.connect(func():
		for b in buttons:
			if is_instance_valid(b):
				b.mouse_filter = Control.MOUSE_FILTER_STOP)
	ov.add_child(gate)
	return ov
