class_name VersusHud
extends PanelContainer

## Compact two-sided score display for CPU matches: player on the left, CPU on the right.
## Each side shows the frame being bowled, that frame's rolls and the running total.
## Tapping it emits `tapped` (main.gd uses that to open the full scoresheet).

signal tapped

@export var hud_margin: float = 16.0
@export var hud_top_margin: float = 24.0
@export var head_font: int = 34
@export var roll_font: int = 56
@export var total_font: int = 64
@export var player_title: String = "YOU"
@export var cpu_title: String = "CPU"

# Palette-driven (see AlleyPalette), same look as the scorecard strip.
var paper := Color(0.96, 0.92, 0.80)
var ink := Color(0.05, 0.04, 0.04)
var line_color := Color(0.25, 0.17, 0.10)
var accent := Color(0.80, 0.35, 0.08)
var active_bg := Color(0.90, 0.70, 0.55)
var muted := Color(0.45, 0.42, 0.38)

var _sides: Array = [] # [player, cpu], one Dictionary each

func _ready() -> void:
	_load_colors()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_left = hud_margin
	offset_right = -hud_margin
	offset_top = hud_top_margin
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_gui_input)
	_build()

func _load_colors() -> void:
	var c := AlleyPalette.get_colors()
	paper = c.get("paper", paper)
	ink = c.get("ink", ink)
	line_color = c.get("backdrop_wall", line_color)
	var stripes: Array = c.get("stripes", [])
	if stripes.size() > 0:
		accent = stripes[0]
	active_bg = accent.lerp(paper, 0.55)
	muted = ink.lerp(paper, 0.45)

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## active_side: 0 = player's turn, 1 = CPU's turn, -1 = nobody (match over).
func update_from_cards(player: Scorecard, cpu: Scorecard, active_side: int) -> void:
	if _sides.size() < 2:
		return
	_apply_side(0, player_title, player, active_side == 0)
	_apply_side(1, cpu_title, cpu, active_side == 1)

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------

func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_sides.clear()

	add_theme_stylebox_override("panel", _make_style(paper, line_color, 3, 3, 3, 3, 18, 3.0))

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	add_child(row)

	_sides.append(_build_side(row, true))
	_sides.append(_build_side(row, false))

func _build_side(parent: HBoxContainer, is_left: bool) -> Dictionary:
	# The left side carries the divider between the two sides.
	var side := PanelContainer.new()
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side_style := _make_style(paper, line_color, 0, 0, 3 if is_left else 0, 0, 0)
	side.add_theme_stylebox_override("panel", side_style)
	parent.add_child(side)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	side.add_child(col)

	# Header: who + which frame
	var head := _make_cell(paper.darkened(0.08), line_color, 0, 0, 0, 2)
	head.custom_minimum_size = Vector2(0, 44)
	col.add_child(head)
	var head_lbl := _make_label("", head_font, muted)
	head.add_child(head_lbl)

	# Rolls of that frame (third box only for frame 10)
	var rolls := HBoxContainer.new()
	rolls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rolls.add_theme_constant_override("separation", 0)
	col.add_child(rolls)

	var boxes: Array = []
	var lbls: Array = []
	var styles: Array = []
	for s in range(3):
		var right := 2 if s == 0 else 0
		var box := _make_cell(paper, line_color, 0, 0, right, 2)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.custom_minimum_size = Vector2(0, 72)
		rolls.add_child(box)
		var lbl := _make_label("", roll_font, ink)
		box.add_child(lbl)
		boxes.append(box)
		lbls.append(lbl)
		styles.append(box.get_theme_stylebox("panel"))

	# Running total
	var total := _make_cell(paper.darkened(0.03), line_color, 0, 0, 0, 0)
	total.custom_minimum_size = Vector2(0, 80)
	col.add_child(total)
	var total_lbl := _make_label("0", total_font, ink)
	total.add_child(total_lbl)

	return {
		"head_style": head.get_theme_stylebox("panel"),
		"head_lbl": head_lbl,
		"slot_boxes": boxes,
		"slot_lbls": lbls,
		"slot_styles": styles,
		"total_lbl": total_lbl,
	}

# ---------------------------------------------------------------------------
# Refresh
# ---------------------------------------------------------------------------

func _apply_side(i: int, title: String, card: Scorecard, is_active: bool) -> void:
	var d: Dictionary = _sides[i]

	# Which frame to show: the one being bowled on this side's turn, otherwise the one just
	# finished (the other side is still bowling the same frame number).
	var idx: int
	if card.is_game_over:
		idx = 9
	elif is_active:
		idx = card.get_current_frame() - 1
	else:
		idx = card.get_current_frame() - 2 # -1 = nothing thrown yet
	var shown := maxi(idx, 0)
	var tenth := (shown == 9)

	d["head_lbl"].text = "%s  -  FRAME %d" % [title, shown + 1]
	(d["head_style"] as StyleBoxFlat).bg_color = active_bg if is_active else paper.darkened(0.08)

	var cells: Array = card.get_frame_roll_cells()
	var slots: Array = cells[shown] if idx >= 0 else []
	for s in range(3):
		d["slot_boxes"][s].visible = (s < 2) or tenth
		d["slot_lbls"][s].text = slots[s] if s < slots.size() else ""
		(d["slot_styles"][s] as StyleBoxFlat).bg_color = paper.lerp(active_bg, 0.45) if is_active else paper

	# Frame 10 shows a third box, so the second box then needs its divider back.
	(d["slot_styles"][1] as StyleBoxFlat).border_width_right = 2 if tenth else 0

	d["total_lbl"].text = str(card.get_current_score())

func _on_gui_input(event: InputEvent) -> void:
	var is_tap := false
	if event is InputEventScreenTouch and event.pressed:
		is_tap = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		is_tap = true
	if is_tap:
		tapped.emit()

# ---------------------------------------------------------------------------
# Building blocks
# ---------------------------------------------------------------------------

func _make_style(
	bg: Color,
	border_color: Color,
	b_left: int,
	b_top: int,
	b_right: int,
	b_bottom: int,
	corner_radius: int = 0,
	margin: float = 0.0
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border_color
	style.border_width_left = b_left
	style.border_width_top = b_top
	style.border_width_right = b_right
	style.border_width_bottom = b_bottom
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = margin
	style.content_margin_top = margin
	style.content_margin_right = margin
	style.content_margin_bottom = margin
	return style

func _make_cell(
	bg: Color,
	border_color: Color,
	b_left: int,
	b_top: int,
	b_right: int,
	b_bottom: int
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_style(bg, border_color, b_left, b_top, b_right, b_bottom, 0))
	return panel

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl
