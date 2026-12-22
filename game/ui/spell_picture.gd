extends Control
## Each preview draws moving light over a still illustration. All geometry
## below uses fractions of the picture, measured from the top left.

const SHEET := preload("res://assets/art/spellbook.png")
const FRAMES := {
	"ember": Rect2(2, 2, 764, 336), "starfall": Rect2(770, 2, 764, 336),
	"mend": Rect2(2, 343, 764, 336), "ward": Rect2(770, 343, 764, 336),
	"haste": Rect2(2, 684, 764, 338), "glimmer": Rect2(770, 684, 764, 338),
}
const DURATION := 2.4
const GOLD := Color("ffda77")
const ICE := Color("bdeaff")

var spell: String
var learned: bool
var _elapsed := 0.0
var _active := false
var _loop := false

func _init(key: String, known: bool) -> void:
	spell = key
	learned = known
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _ready() -> void:
	# Godot enables _process when the picture enters the tree. A static
	# page needs no frames, even if it opened with reduced motion on.
	set_process(_active)

func preview(hold := false, delay := 0.0) -> void:
	if Sound.reduced_motion or not learned:
		return
	_loop = hold
	_active = true
	_elapsed = -delay
	set_process(true)
	queue_redraw()

func finish_preview() -> void:
	_loop = false

func _process(delta: float) -> void:
	_elapsed += delta
	if _loop:
		_elapsed = fposmod(_elapsed, DURATION) if _elapsed >= DURATION else _elapsed
	elif _elapsed >= DURATION:
		_active = false
		set_process(false)
	queue_redraw()

func _draw() -> void:
	# Preserve the painting's proportions by trimming equal amounts from
	# both edges. The source rectangle also maps the spell's moving lights.
	var source: Rect2 = FRAMES[spell]
	var crop_width := source.size.y * size.x / size.y
	source.position.x += (source.size.x - crop_width) * 0.5
	source.size.x = crop_width
	var area := Rect2(Vector2.ZERO, size)
	draw_texture_rect_region(SHEET, area, source)
	if not learned:
		draw_rect(area, Color("d0b885ac"))
	if _active and _elapsed >= 0.0:
		var t := _elapsed / DURATION
		var alpha := smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.78, 1.0, t))
		match spell:
			"ember": _embers(t, alpha)
			"starfall": _comets(t, alpha)
			"mend": _pollen(t, alpha)
			"ward": _shield(t, alpha)
			"haste": _wind(t, alpha)
			"glimmer": _motes(t, alpha)
	draw_rect(area.grow(-1.0), Color("604020"), false, 2.0)
	draw_rect(area.grow(-3.0), Color("ffdf96ba"), false, 1.0)

func _halo(at: Vector2, radius: float, tint: Color, alpha: float) -> void:
	for n in range(5, 0, -1):
		draw_circle(at, radius * n / 5.0, Color(tint, alpha * (6 - n) * 0.06), true, -1.0, true)

func _spark(at: Vector2, r: float, tint: Color, alpha: float) -> void:
	_halo(at, 2.5 * r, tint, alpha)
	var offsets := PackedVector2Array([Vector2(0, -1.5), Vector2(0.25, -0.25), Vector2(1, 0),
		Vector2(0.25, 0.25), Vector2(0, 1.5), Vector2(-0.25, 0.25), Vector2(-1, 0), Vector2(-0.25, -0.25)])
	for i in offsets.size():
		offsets[i] = at + offsets[i] * r
	draw_colored_polygon(offsets, Color(Color.WHITE, alpha))

func _embers(t: float, alpha: float) -> void:
	var core := size * Vector2(0.75, 0.51)
	_halo(core, 23.0 + 4.0 * sin(t * TAU * 3), GOLD, alpha * 0.75)
	for i in 19:
		var u := fposmod(t * 1.8 + i * 0.413, 1.0)
		var velocity := Vector2(-112.0 - 56.0 * sin(i * 4.0), -18.0 - 80.0 * absf(cos(i)))
		var pos := core + u * velocity + Vector2(0, 26.0 * u * u)
		var intensity := alpha * sin(PI * u)
		draw_line(pos, pos + velocity * 0.06, Color(GOLD, intensity), 1.6, true)
		draw_circle(pos, 1.6, Color(Color.WHITE, intensity))

func _comets(t: float, alpha: float) -> void:
	for i in 5:
		var u := clampf((t - 0.08 * i) * 1.85, 0.0, 1.0)
		if u <= 0.0 or u >= 1.0:
			continue
		var a := Vector2(0.25 + i * 0.21, -0.08) * size
		var b := a + Vector2(-0.55, 0.60 + 0.06 * sin(i)) * size
		var head := a.lerp(b, u * u)
		var strength := alpha * sin(u * PI)
		for j in 7:
			var end := head + (a - b) * (0.04 * j)
			draw_line(end, end + (a - b) * 0.045, Color(ICE, strength * (1.0 - j / 7.0)), 2.5, true)
		_spark(head, 4.0, ICE, strength)

func _pollen(t: float, alpha: float) -> void:
	var heart := Vector2(0.53, 0.35) * size
	_halo(heart, 30.0 + 7.0 * sin(TAU * t), GOLD, 0.65 * alpha)
	for i in 14:
		var u := fposmod(t + i * 0.307, 1.0)
		var drift := 66.0 * sin(i * 4.2) + 12.0 * sin(u * TAU + i)
		var pos := heart + Vector2(drift * (0.45 + u), 62.0 - 112.0 * u)
		_spark(pos, 1.5 + 2.5 * u, Color("ccff94"), sin(PI * u) * alpha)

func _shield(t: float, alpha: float) -> void:
	var lamp := Vector2(0.55, 0.46) * size
	_halo(lamp, 18.0 + sin(t * TAU * 4.0) * 4.0, GOLD, alpha * 0.8)
	var centre := Vector2(0.53, 0.72) * size
	for i in 2:
		var u := fposmod(t * 1.2 + i * 0.45, 1.0)
		var r := lerpf(size.y * 0.4, size.y * 0.76, u)
		draw_arc(centre, r, PI * 1.05, PI * 1.95, 56, Color(GOLD, (1.0 - u) * alpha), 2.5, true)
		var angle := PI * (1.05 + 0.9 * u)
		_spark(centre + Vector2.from_angle(angle) * r, 5.0, GOLD, alpha * sin(PI * u))

func _wind(t: float, alpha: float) -> void:
	for i in 5:
		var u := fposmod(t * 1.55 + i * 0.373, 1.0)
		var points := PackedVector2Array()
		for j in 20:
			var x := 1.35 * u - j * 0.016
			var y := 0.12 + 0.17 * i + 0.07 * sin(TAU * x + 1.4 * i) - 0.1 * x
			points.append(Vector2(x, y) * size)
		draw_polyline(points, Color(Color.WHITE, alpha * 0.72 * sin(PI * u)), 1.7, true)
		_spark(points[0], 2.3, ICE, alpha)

func _motes(t: float, alpha: float) -> void:
	var centre := Vector2(0.455, 0.38) * size
	for i in 8:
		var angle := (t + i / 8.0) * TAU
		var p := centre + Vector2(77.0 * cos(angle), 29.0 * sin(angle) + 7.0 * sin(2.0 * angle))
		var pulse := 0.5 + 0.5 * sin(angle * 3.0)
		_spark(p, 2.0 + 3.2 * pulse, ICE, alpha * (0.4 + 0.6 * pulse))
	_halo(size * Vector2(0.46, 0.60), 20.0 + sin(20.0 * t) * 5.0, ICE, alpha * 0.65)
