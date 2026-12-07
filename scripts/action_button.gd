extends Button

@export var diameter: float = 128.0
@export var border_width: int = 4
@export var arrow_color_override: Color = Color.TRANSPARENT

var _fill_normal := Color(0.80, 0.35, 0.08)
var _fill_hover := Color(0.88, 0.42, 0.12)
var _fill_pressed := Color(0.65, 0.26, 0.05)
var _fill_disabled := Color(0.45, 0.42, 0.38)
var _border_color := Color(0.05, 0.04, 0.04)
var _arrow_color := Color(0.97, 0.95, 0.88)

func _ready() -> void:
	text = ""
	custom_minimum_size = Vector2(diameter, diameter)
	size = Vector2(diameter, diameter)
	_load_palette()
	_apply_styleboxes()
	resized.connect(queue_redraw)
	pressed.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func _load_palette() -> void:
	var c := AlleyPalette.get_colors()
	var paper: Color = c.get("paper", Color(0.97, 0.95, 0.88))
	var ink: Color = c.get("ink", Color(0.05, 0.04, 0.04))
	var stripes: Array = c.get("stripes", [])
	var accent: Color = stripes[0] if stripes.size() > 0 else Color(0.80, 0.35, 0.08)

	_fill_normal = accent
	_fill_hover = accent.lightened(0.10)
	_fill_pressed = accent.darkened(0.16)
	_fill_disabled = ink.lerp(paper, 0.55)
	_border_color = ink
	_arrow_color = arrow_color_override if arrow_color_override.a > 0.0 else paper

func _apply_styleboxes() -> void:
	var radius := int(round(minf(size.x, size.y) * 0.5))
	add_theme_stylebox_override("normal", _circle_style(_fill_normal, radius))
	add_theme_stylebox_override("hover", _circle_style(_fill_hover, radius))
	add_theme_stylebox_override("pressed", _circle_style(_fill_pressed, radius))
	add_theme_stylebox_override("disabled", _circle_style(_fill_disabled, radius))
	add_theme_stylebox_override("focus", _circle_style(_fill_normal, radius))

func _circle_style(bg: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = _border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_bottom = 0.0
	return sb

func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED:
		queue_redraw()

func _draw() -> void:
	text = ""
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var cy := h * 0.5
	var r := minf(w, h) * 0.5

	# Crisp outer punchy ring + fill so it pops even if custom theme overrides exist
	var fill := _fill_disabled if disabled else (_fill_pressed if is_pressed() else (_fill_hover if has_focus() else _fill_normal))
	draw_circle(Vector2(cx, cy), maxf(r - 1.0, 1.0), _border_color)
	draw_circle(Vector2(cx, cy), maxf(r - float(border_width), 1.0), fill)

	var col := _arrow_color.lerp(fill, 0.45) if disabled else _arrow_color
	var nudge_y := 3.0 if (is_pressed() and not disabled) else 0.0

	# Bold upward arrow (head + stem)
	var head_top_y := cy - r * 0.44 + nudge_y
	var head_base_y := cy + r * 0.02 + nudge_y
	var head_half_w := r * 0.36
	var stem_half_w := r * 0.15
	var stem_bottom_y := cy + r * 0.44 + nudge_y

	var head_pts := PackedVector2Array([
		Vector2(cx, head_top_y),
		Vector2(cx + head_half_w, head_base_y),
		Vector2(cx - head_half_w, head_base_y),
	])
	draw_colored_polygon(head_pts, col)

	var stem_rect := Rect2(
		Vector2(cx - stem_half_w, head_base_y - 1.0),
		Vector2(stem_half_w * 2.0, maxf(stem_bottom_y - (head_base_y - 1.0), 2.0))
	)
	draw_rect(stem_rect, col, true)
