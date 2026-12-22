extends Control
## The harbour at dusk opens the mystery. At dawn the quay fills with families.
## The controls occupy the quiet water on the left at every landscape width.

const Art := preload("res://assets/art/art.gd")
const MORNING := "res://assets/art/homecoming.png"
const BRASS := Color("e9bd70")

var _morning := false
var _lights: Control
var _time := 0.0
var _last_frame := -1.0
var _painting: TextureRect
var _box: CenterContainer
var column: VBoxContainer

func build(morning: bool) -> VBoxContainer:
	_morning = morning
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	_painting = TextureRect.new()
	_painting.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_painting.stretch_mode = TextureRect.STRETCH_SCALE
	_painting.texture = load(MORNING) if morning else Art.HARBOUR
	_painting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_painting)
	_lights = Control.new()
	_lights.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lights.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lights.draw.connect(_draw_lights)
	add_child(_lights)
	var wash := TextureRect.new()
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var texture := GradientTexture2D.new()
	texture.width = 512
	texture.height = 1
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.33, 0.45, 0.61])
	var teal := Color("051b28")
	texture.gradient.colors = PackedColorArray([Color(teal, 0.88), Color(teal, 0.86), Color(teal, 0.72), Color(teal, 0.22), Color(teal, 0.0)])
	wash.texture = texture
	add_child(wash)
	_box = CenterContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	add_child(_box)
	column = UI.vbox(13)
	_box.add_child(column)
	resized.connect(_layout)
	_layout()
	return column

func _layout() -> void:
	if size.x < 1 or size.y < 1 or _painting == null:
		return
	var source := _painting.texture.get_size()
	_painting.size = source * maxf(size.x / source.x, size.y / source.y)
	# Keep the two people at the right of the homecoming visible at 16:9.
	_painting.position = (size - _painting.size) * Vector2(0.92 if _morning else 0.58, 0.5)
	# The ending's column is as wide on the desktop as on a phone, so its
	# longest recap still fits the height.
	_box.offset_right = maxf(565.0 if _morning else 516.0, size.x * (0.372 if _morning else 0.42))
	column.custom_minimum_size.x = minf(490.0, _box.offset_right - 75)
	_lights.queue_redraw()

## The lanterns are placed in the painting's own coordinates. Their glints
## stay attached to the glass when a camera cutout changes the crop.
func _process(delta: float) -> void:
	if Sound.reduced_motion or not get_window().has_focus() or not is_visible_in_tree():
		return
	_time += delta
	if _time - _last_frame > 1.0 / 15.0:
		_last_frame = _time
		_lights.queue_redraw()

func _draw_lights() -> void:
	var s := _painting.size
	var p := _painting.position
	if _morning:
		_halo(p + s * Vector2(0.413, 0.58), 1.0)
	else:
		_halo(p + s * Vector2(0.662, 0.122), 0.7)
		_halo(p + s * Vector2(0.642, 0.597), 3.0)
		_halo(p + s * Vector2(0.497, 0.514), 1.7)
	# Small horizontal glints on the water vary with distance from the quay.
	for i in 32:
		var a := float(i) * 2.39996
		var length := 1.0 + float(i % 7)
		var alpha := maxf(0, sin(a + _time * 1.7)) * 0.65
		var t := (i + 0.5) / 32.0
		var point := Vector2(0.502 + 0.072 * sin(a) * t, 0.537 + t * 0.225)
		if _morning:
			point = Vector2(0.54 + 0.065 * sin(a), 0.431 + t * 0.05)
		var xy := p + s * point + Vector2(3 * sin(_time + a), 0)
		_lights.draw_line(xy, xy + Vector2(length, 0), Color(1.0, 0.88, 0.48, alpha), 1.5, true)

func _halo(point: Vector2, phase: float) -> void:
	var glow := 0.86 + 0.09 * sin(_time * 2.7 + phase) + 0.05 * sin(_time * 6.2 + phase * 2)
	for j in 5:
		_lights.draw_circle(point, (39 - 7 * j) * glow, Color(1, 0.68, 0.17, 0.027 + 0.016 * j), true, -1, true)

## Three suspended lanterns and a brass line form the title ornament.
static func crest() -> Control:
	var art := Control.new()
	art.custom_minimum_size.y = 68
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_crest.bind(art))
	return art

static func _draw_crest(art: Control) -> void:
	var center := Vector2(art.size.x * 0.5, 17)
	for side in [-1.0, 1.0]:
		var tip := center + Vector2(52.0 * side, 12)
		var outer := center + Vector2(152 * side, 12)
		art.draw_line(tip, outer, Color(BRASS, 0.92), 1.5, true)
		art.draw_line(tip + Vector2(18 * side, 5), outer + Vector2(-44 * side, 5), Color(BRASS, 0.6), 1.0, true)
		for delta in [5, 17]:
			var pt := outer + Vector2(delta * side, 0)
			art.draw_circle(pt, 3.0 if delta == 5 else 1.7, BRASS, true, -1, true)
	for i in [-1, 0, 1]:
		var pos := center + Vector2(i * 37, 12 if i == 0 else 3)
		var scale_factor := 1.0 if i == 0 else 0.71
		art.draw_set_transform(pos, 0.0, Vector2.ONE * scale_factor)
		art.draw_circle(Vector2(0,-16), 4, BRASS, false, 1.7, true)
		art.draw_polyline(PackedVector2Array([Vector2(-14, 0), Vector2(0, -12), Vector2(14, 0), Vector2(-14, 0), Vector2(-10, 24), Vector2(10, 24), Vector2(14, 0)]), BRASS, 2.0, true)
		art.draw_line(Vector2(-11,28), Vector2(11,28), BRASS, 2.0, true)
		var light := Color("9edfff") if i == 0 else Color("ffce72")
		for k in 4:
			art.draw_circle(Vector2(0, 14), 7 + 5 * k, Color(light, 0.075), true, -1, true)
		art.draw_colored_polygon(PackedVector2Array([Vector2(0,4), Vector2(5,15), Vector2(0,21), Vector2(-5,15)]), light)
	art.draw_set_transform(Vector2.ZERO)
