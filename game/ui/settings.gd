extends Control
## The audio controls always use the game buses. Changing a slider or
## previewing a chime never changes the device volume.

var _music: HSlider
var _effects: HSlider
var _chime: Button
var _guide: Label
var _credits: Control

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var col := UI.vbox(12)
	col.custom_minimum_size.x = 620
	col.add_child(UI.heading("Settings", 31))
	_music = _volume(col, "Music", Sound.music_volume, Sound.set_music_volume)
	_effects = _volume(col, "Effects", Sound.sfx_volume, Sound.set_sfx_volume)
	var buttons := UI.hbox(12)
	_chime = Button.new()
	_chime.text = "Test chime"
	_chime.custom_minimum_size.y = UI.TOUCH
	_chime.focus_mode = Control.FOCUS_ACCESSIBILITY
	_chime.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chime.pressed.connect(func(): Sound.sfx("pickup"))
	buttons.add_child(_chime)
	buttons.add_child(UI.button("Reset sound", _reset_sound, 240))
	col.add_child(buttons)
	_guide = UI.label("", 17, UI.DIM, true)
	_guide.custom_minimum_size.y = 48
	col.add_child(_guide)
	_refresh()
	col.add_child(_switch("Reduced motion", Sound.reduced_motion, func(v): Sound.reduced_motion = v))
	col.add_child(_switch("Fast battle animations", Sound.fast_battles, func(v): Sound.fast_battles = v))
	var row := UI.hbox(12)
	row.add_child(UI.button("Credits", _show_credits, 200))
	var close := UI.button("Close", queue_free)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(close)
	col.add_child(row)
	add_child(UI.overlay(UI.panel(col)))

func _switch(title: String, value: bool, apply: Callable) -> CheckButton:
	var b := CheckButton.new()
	b.text = title
	b.button_pressed = value
	b.custom_minimum_size.y = UI.TOUCH
	b.focus_mode = Control.FOCUS_ACCESSIBILITY
	b.toggled.connect(func(v: bool):
		apply.call(v)
		Sound.save_settings())
	return b

func _volume(holder: Control, title: String, value: float, apply: Callable) -> HSlider:
	var row := UI.hbox(15)
	var name_label := UI.label(title, 21)
	name_label.custom_minimum_size.x = 104
	row.add_child(name_label)
	var s := HSlider.new()
	s.accessibility_name = title
	s.min_value = 0
	s.max_value = 1
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(320, UI.TOUCH)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	var level := UI.label(_percent(value), 20, UI.GOLD)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level.custom_minimum_size.x = 85
	row.add_child(level)
	s.value_changed.connect(func(v: float):
		apply.call(v)
		level.text = _percent(v)
		_refresh())
	holder.add_child(row)
	return s

func _percent(v: float) -> String:
	return "Muted" if v < Sound.MUTE_BELOW else "%d%%" % roundi(v * 100)

func _refresh() -> void:
	_chime.disabled = _effects.value < Sound.MUTE_BELOW
	if _chime.disabled:
		_guide.text = "Raise Effects to hear the test chime."
	elif _music.value < Sound.MUTE_BELOW:
		_guide.text = "Music is muted. The chime still plays at the Effects level."
	elif AudioServer.get_driver_name() == "Dummy":
		_guide.text = "This test window has no speaker output. Open the installed game to hear sound."
	else:
		_guide.text = "If the chime is silent, check your media volume and the selected speaker or headphones."

func _reset_sound() -> void:
	_music.value = Sound.DEFAULT_MUSIC
	_effects.value = Sound.DEFAULT_EFFECTS
	Sound.sfx("pickup")

func handle_back() -> bool:
	if is_instance_valid(_credits):
		_credits.queue_free()
		_credits = null
	else:
		queue_free()
	return true

func _show_credits() -> void:
	var col := UI.vbox(12)
	col.add_child(UI.heading("Credits and licences", 27))
	var reader := RichTextLabel.new()
	reader.custom_minimum_size = Vector2(880, 414)
	reader.selection_enabled = true
	reader.add_theme_font_size_override("normal_font_size", 17)
	reader.add_theme_color_override("default_color", UI.INK)
	col.add_child(reader)
	var tabs := UI.hbox(8)
	for name_key in ["Music", "Typefaces", "Godot", "Libraries"]:
		var load_page := func():
			reader.text = _credits_text(name_key)
			reader.scroll_to_line(0)
		tabs.add_child(UI.button(name_key, load_page, 166))
	var close := UI.button("Close", handle_back, 160)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(close)
	col.add_child(tabs)
	_credits = UI.overlay(UI.panel(col), 0.85)
	add_child(_credits)
	reader.text = _credits_text("Music")

## Build the longer notices on request. The engine includes all its bundled
## library licences in the exported executable, even when the phone is offline.
func _credits_text(section: String) -> String:
	match section:
		"Music":
			# The audio notes speak to developers. The page shows the quoted
			# licence notices from them, or the whole notes if none is quoted.
			var text := FileAccess.get_file_as_string("res://assets/audio/CREDITS.md")
			var notices := PackedStringArray()
			for line in text.split("\n"):
				if line.begins_with(">"):
					notices.append(line.trim_prefix(">").strip_edges())
			if notices.is_empty():
				return text.replace("# Audio credits", "The Three Lanterns")
			return "The Three Lanterns\n\nThe music and sound effects are original compositions for this game.\n\nThe orchestral sounds use free SoundFonts. Their licences ask the game to show these notices:\n\n" + "\n".join(notices)
		"Typefaces":
			return "Alegreya\n\n" + FileAccess.get_file_as_string("res://assets/fonts/Alegreya-OFL.txt") + "\n\nCinzel\n\n" + FileAccess.get_file_as_string("res://assets/fonts/Cinzel-OFL.txt")
		"Godot":
			return Engine.get_license_text()
	var lines := PackedStringArray()
	for component in Engine.get_copyright_info():
		lines.append(component["name"])
		for part in component["parts"]:
			lines.append_array(part["copyright"])
			lines.append(part["license"])
		lines.append("")
	var licences := Engine.get_license_info()
	for name_key in licences:
		lines.append(name_key)
		lines.append(licences[name_key])
	return "\n".join(lines)
