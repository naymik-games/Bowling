class_name BallSwatch
extends Button

## A round, drawn preview of a BallStyle (base color, swirl band, finger holes) used by the
## home screen's ball chooser. The selected one gets a thick ring and a highlighted plate.

var _style: BallStyle
var _selected: bool = false
var _line := Color(0.25, 0.17, 0.10)
var _paper := Color(0.96, 0.92, 0.80)
var _active := Color(0.90, 0.70, 0.55)

func setup(b_style: BallStyle, is_selected: bool, c_line: Color, c_paper: Color, c_active: Color, min_size: float) -> void:
	_style = b_style
	_selected = is_selected
	_line = c_line
	_paper = c_paper
	_active = c_active

	text = ""
	flat = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0, min_size)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
	queue_redraw()

func _draw() -> void:
	if _style == null:
		return
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var plate_r := maxf(r - 2.0, 1.0)

	# Plate + ring
	var plate := _active if _selected else _paper.darkened(0.04)
	if is_pressed():
		plate = plate.darkened(0.12)
	draw_circle(c, plate_r, plate)
	var ring_w := 6.0 if _selected else 2.0
	draw_arc(c, plate_r - ring_w * 0.5, 0.0, TAU, 48, _line, ring_w, true)

	# Ball
	var br := plate_r * 0.68
	draw_circle(c, br, _style.ball)
	draw_arc(c, br * 0.62, deg_to_rad(200.0), deg_to_rad(340.0), 24, _style.ball_swirl, br * 0.34, true)
	draw_circle(c + Vector2(-0.38, -0.40) * br, br * 0.14, Color(1, 1, 1, 0.35))

	# Finger holes + thumb hole
	draw_circle(c + Vector2(0.02, 0.14) * br, br * 0.10, _style.ball_hole)
	draw_circle(c + Vector2(0.32, 0.14) * br, br * 0.10, _style.ball_hole)
	draw_circle(c + Vector2(0.17, 0.46) * br, br * 0.12, _style.ball_hole)
