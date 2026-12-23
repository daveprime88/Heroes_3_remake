extends "res://tests/town_shots.gd"
## Screenshots of the town screens that changed after the 0.5.0 playtest:
## a purchase that waits for its second tap, a built card in its place, a
## hire and a send with what they did, the Send card away from the town, the
## spell pictures in a building's closer look, the spellbook, the quiet
## level-up card and the Quay Guard's closer look. Run it as town_shots.gd
## runs, through its own entry point:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility --script res://tests/play_town_shots_main.gd \
##     -- --out=/tmp/play_town_shots
## It never writes a save.

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	add_child(holder)

	# F11: Build waits for a second tap, then the card says Built in place.
	await _open(true, false, func(): game.state["gold"] = 6000)
	ts.show_page("buildings")
	await shot("p01_buildings", 1.2)
	ts._scroll.scroll_vertical = 300
	await shot("p02_buildings_scrolled", 0.6)
	var b := _first_build_in_view()
	if b != null:
		b.pressed.emit()
		await shot("p03_build_armed", 0.3)
		await get_tree().create_timer(0.5).timeout
		b.pressed.emit()
		await shot("p04_built_in_place", 0.8)

	# F11: Hire all waits for a second tap. A hire of one kind marks its card.
	await _open(true, false, _several)
	ts.show_page("troops")
	var all := _button_starting("Hire all")
	if all != null:
		await get_tree().create_timer(1.0).timeout
		var inner: Control = ts._scroll.get_child(0)
		ts._scroll.scroll_vertical = int(all.global_position.y - inner.global_position.y - 200)
		await get_tree().create_timer(0.4).timeout
		all.pressed.emit()
		await shot("p05_hire_all_armed", 0.3)
		await get_tree().create_timer(0.5).timeout
		all.pressed.emit()
		await shot("p06_hired_all", 0.8)
	ts._scroll.scroll_vertical = 0
	ts._scroll.scroll_vertical = 100000
	await shot("p07_hired_all_cards", 0.6)

	# F12: after Send, the send card stays and says who joined the army.
	await _open(false, true, func():
		_several()
		game.state["town"]["garrison"] = {"briar_scout": 6, "quay_guard": 4})
	ts.show_page("troops")
	await shot("p08_send_ready", 0.8)
	ts._troops_at = -100000
	ts.call_troops()
	await shot("p09_sent", 0.8)

	# F10: away from Saltmere, the Send card says where the hero must stand.
	# As in the playtest: day 1, eight guards hired, the hero on the road.
	await _open(false, false, func(): game.state["gold"] = 1500)
	ts.show_page("troops")
	ts._hire_some("quay_guard", 8, true)
	await shot("p10_hired_away_in_place", 1.2)
	await _open(false, false, func():
		game.state["gold"] = 1500
		game.state["town"]["auto_send"] = false
		game.state["town"]["pool"] = {}
		game.state["town"]["garrison"] = {"quay_guard": 8})
	ts.show_page("troops")
	await shot("p10_send_away_autosend_off", 1.2)
	await _open(false, false, func():
		game.state["gold"] = 1500
		game.state["town"]["auto_send"] = true
		game.state["town"]["pool"] = {}
		game.state["town"]["garrison"] = {"quay_guard": 8})
	ts.show_page("troops")
	await shot("p11_send_away_autosend_on", 1.2)

	# F18: the spells in a closer look open the spellbook at that spell.
	await _open(true, false, func(): game.state["gold"] = 1500)
	ts.show_page("buildings")
	ts.open_building("library")
	await shot("p12_library_look", 0.8)
	var cell: Control = ts._dialog.find_child("SpellCell_haste", true, false)
	if cell != null:
		ts._open_spellbook("haste", ts._dialog_back)
		await shot("p13_book_from_look", 0.9)
		ts.handle_back()
		await shot("p14_back_to_look", 0.6)
	ts._close_dialog()
	ts.show_page("hero")
	ts._open_spellbook("")
	await get_tree().create_timer(3.0).timeout
	var card: Button = ts._dialog.find_child("Spellbook", true, false).cards["ember"]
	card.pressed.emit()
	await shot("p15_book_tap_ember", 0.7)
	ts._close_dialog()
	ts._scroll.scroll_vertical = 100000
	await shot("p16_hero_first_pick", 0.8)

	# F11: a building that the last build unlocked shows its Build button in
	# the group where it stood.
	await _open(true, false, func(): game.state["gold"] = 9000)
	ts.show_page("buildings")
	await get_tree().create_timer(1.0).timeout
	ts._build("study")
	ts.focus_building("library")
	await shot("p19_unlocked_in_place", 0.9)

	# The wording of the free swap hint.
	await _open(true, false, func():
		game.state["hero"]["xp"] = 60
		game.state["hero"]["picks"] = [{"level": 2, "offers": ["defense", "spell:mend"], "pick": "spell:mend"}]
		Town.restore(game.state["town"], "study"))
	ts.show_page("hero")
	await shot("p20_free_hint", 1.2)

	# F05: the Quay Guard's closer look says each thing once.
	ts.open_unit("quay_guard")
	await shot("p17_quay_guard_look", 0.6)
	ts._close_dialog()
	ts.open_unit("bell_warden")
	await shot("p18_bell_warden_look", 0.6)
	print("town shots done")
	Sound.release_and_quit()

func _first_build_in_view() -> Button:
	var view: Rect2 = ts._scroll.get_global_rect()
	for n in ts._panel.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with("Build ·") and not b.disabled and view.encloses(b.get_global_rect()):
			return b
	return null

func _button_starting(text: String) -> Button:
	for n in ts.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with(text):
			return b
	return null
