extends "res://tests/town_shots.gd"
## The reviewer's screenshots of the town playtest fixes. Each step taps
## through the viewport as a player does, so the arming of a purchase, the
## disarming by a tap elsewhere and the double-tap guard run as on a phone,
## and the script prints what each tap did. Run it as town_shots.gd runs:
##   Godot --path . --resolution 1600x720 --audio-driver Dummy \
##     --rendering-method gl_compatibility \
##     --script res://tests/play_town_review_shots_main.gd -- --out=/tmp/shots
## It never writes a save.

func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()

func tap_at(p: Vector2, hold := 0.08) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	down.global_position = p
	get_viewport().push_input(down)
	await get_tree().create_timer(hold).timeout
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p
	up.global_position = p
	get_viewport().push_input(up)
	await get_tree().process_frame

func _run() -> void:
	holder = Control.new()
	holder.theme = UI.theme()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	add_child(holder)

	# A: the tester's steps: scroll the Buildings list, tap Build.
	await _open(true, false, func():
		game.state["gold"] = 2020)
	ts.show_page("buildings")
	await get_tree().create_timer(1.0).timeout
	ts._scroll.scroll_vertical = 260
	await get_tree().create_timer(0.4).timeout
	var b := _first_build_in_view()
	print("A build button: ", b.text if b else "none")
	var at: int = ts._scroll.scroll_vertical
	var gold0 := int(game.state["gold"])
	await tap_at(_center(b))
	print("A after one tap: armed=", ts.armed() != null, " gold=", game.state["gold"], " text=", b.text)
	await shot("r01_build_armed", 0.3)
	# A tap on the card's picture area elsewhere disarms.
	await tap_at(Vector2(ts._panel.get_global_rect().position.x + 30, ts._panel.get_global_rect().position.y + 120))
	print("A after tap elsewhere: armed=", ts.armed() != null, " text=", b.text if is_instance_valid(b) else "freed", " dialog=", ts._dialog)
	ts._close_dialog()
	await shot("r02_build_disarmed", 0.3)
	# Arm, then swipe the list starting on the armed button.
	b = _first_build_in_view()
	await tap_at(_center(b))
	# A desktop window has no touch scrolling, so the swipe is the
	# ScrollContainer's own signal, as on a phone.
	ts._scroll.scroll_started.emit()
	print("A after swipe: armed=", ts.armed() != null, " gold=", game.state["gold"])
	await get_tree().create_timer(0.3).timeout
	# Arm, wait for the time-out.
	b = _first_build_in_view()
	await tap_at(_center(b))
	print("A re-armed: ", ts.armed() != null)
	await get_tree().create_timer(4.3).timeout
	print("A after 4.3 s: armed=", ts.armed() != null, " text=", b.text)
	# A fast double tap: arms, buys nothing.
	await tap_at(_center(b), 0.04)
	await get_tree().create_timer(0.08).timeout
	await tap_at(_center(b), 0.04)
	print("A after double tap: armed=", ts.armed() != null, " gold=", game.state["gold"])
	await get_tree().create_timer(0.5).timeout
	# Second deliberate tap builds.
	at = ts._scroll.scroll_vertical
	var y0 := b.global_position.y
	var x0 := _center(b).x
	await tap_at(_center(b))
	print("A after the second tap: gold ", gold0, " -> ", game.state["gold"])
	await shot("r03_built_in_place", 0.8)
	print("A scroll ", at, " -> ", ts._scroll.scroll_vertical)
	# Tap the same spot again a second later: what is under the finger?
	await tap_at(Vector2(x0, y0 + 20))
	print("A tap on the same spot after a build: armed=", ts.armed() != null, " gold=", game.state["gold"], " dialog=", ts._dialog)
	await shot("r04_same_spot_after_build", 0.4)

	# B: arm on Buildings, then change tab.
	await _open(true, false, func(): game.state["gold"] = 6000)
	ts.show_page("buildings")
	await get_tree().create_timer(1.0).timeout
	b = _first_build_in_view()
	await tap_at(_center(b))
	var tab := _button_starting("Troops")
	await tap_at(_center(tab))
	print("B after a tab change: armed=", ts.armed() != null, " gold=", game.state["gold"], " page=", ts.page)
	await shot("r05_tab_after_arm", 0.6)

	# C: Hire all, real taps.
	await _open(true, false, func():
		game.state["gold"] = 3000
		game.state["town"]["pool"] = {"quay_guard": 12, "briar_scout": 8}
		Town.restore(game.state["town"], "briar"))
	ts.show_page("troops")
	await get_tree().create_timer(1.0).timeout
	var all := _button_starting("Hire")
	for n in ts._scroll.find_children("*", "Button", true, false):
		if n.text.begins_with("Hire all") or n.text.begins_with("Hire 2"):
			all = n
			break
	print("C button: ", all.text, " size=", all.size)
	await tap_at(_center(all))
	print("C armed text: ", all.text, " size=", all.size, " min=", all.get_combined_minimum_size())
	await shot("r06_hire_all_armed", 0.3)
	await get_tree().create_timer(0.5).timeout
	await tap_at(_center(all))
	print("C gold after: ", game.state["gold"], " garrison=", game.state["town"]["garrison"])
	await shot("r07_hired_all", 0.8)

	# D: send with four kinds, Thea, at 1280 the line may wrap.
	await _open(false, true, func():
		game.new_game("spellcaster", 1234)
		game.state["pending_story"] = ""
		game.state["town"]["garrison"] = {"quay_guard": 12, "briar_scout": 8, "hillrunner": 4, "bell_warden": 2})
	ts.show_page("troops")
	await get_tree().create_timer(1.0).timeout
	var send := _button_starting("Send troops")
	await tap_at(_center(send))
	await get_tree().create_timer(0.1).timeout
	print("D note: ", (ts._scroll.find_child("Note", true, false) as Label).text, " lines=", (ts._scroll.find_child("Note", true, false) as Label).get_line_count())
	await shot("r08_sent_four_kinds", 0.8)

	# E: away, Thea, auto-send off and on.
	for on in [false, true]:
		await _open(false, false, func():
			game.new_game("spellcaster", 1234)
			game.state["pending_story"] = ""
			game.state["town"]["auto_send"] = on
			game.state["town"]["garrison"] = {"quay_guard": 8})
		ts.show_page("troops")
		await get_tree().create_timer(1.0).timeout
		var note := ts._scroll.find_child("Note", true, false) as Label
		print("E note (auto ", on, "): lines=", note.get_line_count(), " w=", note.size.x)
		await shot("r09_away_auto_%s" % ("on" if on else "off"), 0.3)

	# F: library look, real tap on a spell.
	await _open(true, false, func(): game.state["gold"] = 1500)
	ts.show_page("buildings")
	ts.open_building("library")
	await get_tree().create_timer(0.8).timeout
	var cell: Control = ts._dialog.find_child("SpellCell_haste", true, false)
	print("F cell size: ", cell.size)
	await shot("r10_library_look", 0.2)
	await tap_at(_center(cell))
	print("F dialog after tap: ", ts._dialog.name if ts._dialog else "none")
	await shot("r11_book_from_look", 1.0)
	var close := _button_starting("Close")
	await tap_at(_center(close))
	print("F after Close: ", ts._dialog.name if ts._dialog else "none")
	await shot("r12_back_to_look", 0.6)
	ts._close_dialog()
	# A spell in a list card.
	await get_tree().create_timer(0.3).timeout
	print("F list cells: ", ts._scroll.find_children("SpellCell_*", "", true, false).size())

	# G: hero tab, day 1.
	await _open(true, false, func(): pass)
	ts.show_page("hero")
	await get_tree().create_timer(1.0).timeout
	ts._scroll.scroll_vertical = 100000
	await shot("r13_hero_first_pick", 0.6)
	var fp: Control = ts._scroll.find_child("FirstPick", true, false)
	print("G first pick rect: ", fp.get_global_rect())

	# H: unit looks.
	for t in ["quay_guard", "bell_warden", "hillrunner", "briar_scout", "moth_swarm"]:
		ts.open_unit(t)
		await shot("r14_look_" + t, 0.5)
		ts._close_dialog()

	# I: reserve: the first tap opens the reserve question.
	await _open(true, false, func():
		game.state["gold"] = 1700
		game.state["town"]["reserve"] = 500)
	ts.show_page("buildings")
	await get_tree().create_timer(1.0).timeout
	b = _first_build_in_view()
	print("I button: ", b.text if b else "none")
	if b:
		await tap_at(_center(b))
		print("I dialog after one tap: ", ts._dialog != null, " gold=", game.state["gold"])
		await shot("r15_reserve_question", 0.6)
	# J: the tester's F10 steps: day 1, away, Hire 8 on the Quay Guard card, confirm.
	await _open(false, false, func(): pass)
	ts.show_page("troops")
	await get_tree().create_timer(1.0).timeout
	var h: Button = ts._scroll.find_child("Hire_quay_guard", true, false)
	print("J hire button rect ", h.get_global_rect(), " view ", ts._scroll.get_global_rect())
	await tap_at(_center(h))
	await get_tree().create_timer(0.8).timeout
	var ok := _button_starting("Hire 8 for")
	await tap_at(_center(ok))
	await get_tree().create_timer(0.8).timeout
	var note: Label = ts._scroll.find_child("Note", true, false)
	var view: Rect2 = ts._scroll.get_global_rect()
	print("J note: ", note.text.replace("\n", " | "), " rect ", note.get_global_rect(), " visible in view: ", view.encloses(note.get_global_rect()), " scroll ", ts._scroll.scroll_vertical)
	var sc: Control = ts._scroll.find_child("SendCard", true, false)
	print("J send card rect ", sc.get_global_rect() if sc else "none")
	await shot("r16_tester_f10_after_hire", 0.4)
	# K: the town spellbook, a real tap on Ember Bolt, frames over time.
	await _open(true, false, func(): pass)
	ts.show_page("hero")
	await get_tree().create_timer(0.5).timeout
	ts._open_spellbook("")
	await get_tree().create_timer(3.5).timeout
	var ember: Button = ts._dialog.find_child("Spellbook", true, false).cards["ember"]
	var mend: Button = ts._dialog.find_child("Spellbook", true, false).cards["mend"]
	await shot("r17_book_still", 0.1)
	await tap_at(_center(ember))
	await shot("r17_book_tap_0_3", 0.2)
	await shot("r17_book_tap_0_9", 0.5)
	await shot("r17_book_tap_1_5", 0.5)
	await tap_at(_center(mend))
	await shot("r17_mend_0_9", 0.8)
	print("review shots done")
	Sound.release_and_quit()

func _first_build_in_view() -> Button:
	var view: Rect2 = ts._scroll.get_global_rect()
	for n in ts._panel.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and (b.text.begins_with("Build ·") or b.text.begins_with("Tap again")) and not b.disabled and view.encloses(b.get_global_rect()):
			return b
	return null

func _button_starting(text: String) -> Button:
	for n in ts.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text.begins_with(text):
			return b
	return null
