class_name BallStyle
extends RefCounted

var id: String = "fifties"
var display_name: String = "50's Cherry"
var ball: Color = Color(0.78, 0.12, 0.16)
var ball_swirl: Color = Color(0.95, 0.88, 0.72)
var ball_hole: Color = Color(0.05, 0.05, 0.06)

func _init(
	p_id: String = "fifties",
	p_name: String = "50's Cherry",
	p_ball: Color = Color(0.78, 0.12, 0.16),
	p_swirl: Color = Color(0.95, 0.88, 0.72),
	p_hole: Color = Color(0.05, 0.05, 0.06)
) -> void:
	id = p_id
	display_name = p_name
	ball = p_ball
	ball_swirl = p_swirl
	ball_hole = p_hole

static func get_all() -> Array[BallStyle]:
	return [
		BallStyle.new(
			"fifties",
			"50's Diner",
			Color(0.78, 0.12, 0.16),
			Color(0.95, 0.88, 0.72),
			Color(0.05, 0.05, 0.06)
		),
		BallStyle.new(
			"seventies",
			"70's Retro",
			Color(0.46, 0.09, 0.11),
			Color(0.88, 0.48, 0.12),
			Color(0.05, 0.03, 0.03)
		),
		BallStyle.new(
			"turquoise_brass",
			"Alley Teal",
			Color(0.14, 0.58, 0.56),
			Color(0.88, 0.68, 0.25),
			Color(0.05, 0.08, 0.09)
		),
		BallStyle.new(
			"purple_gray",
			"Wizard",
			Color(0.571, 0.26, 0.629, 1.0),
			Color(0.481, 0.468, 0.459, 1.0),
			Color(0.05, 0.08, 0.09)
		),
	]

static func get_by_id(style_id: String) -> BallStyle:
	var all := get_all()
	for item in all:
		if item.id == style_id:
			return item
	return all[0]
