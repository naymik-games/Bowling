extends PanelContainer

## Emitted by the "New Game" button on the final scoresheet.
signal new_game_requested
## Emitted by the "Home" button on the final scoresheet (if not handled directly).
signal home_requested

@export var home_scene_path: String = "res://scenes/home.tscn"
@export var player_name: String = "Player"

@export_group("Strip (collapsed)")
@export var strip_margin: float = 16.0
@export var strip_top_margin: float = 24.0
@export var strip_frame_font: int = 48
@export var strip_roll_font: int = 56
@export var strip_total_font: int = 64

@export_group("Sheet (expanded)")
@export var sheet_title_font: int = 48
@export var sheet_header_font: int = 28
@export var sheet_frame_font: int = 40
@export var sheet_roll_font: int = 52
@export var sheet_total_font: int = 54
@export var sheet_button_font: int = 40
@export var sheet_row_height: float = 92.0
## Quit (mid-game) needs a second tap within this many seconds, so a stray tap can't end a game.
@export var quit_confirm_sec: float = 2.5

const VISIBLE_FRAMES := 3
const TAP_GUARD_MS := 300 # ignore the duplicate mouse event a touch can emit

# Palette-driven (see AlleyPalette). Light paper with black ink.
var paper := Color(0.96, 0.92, 0.80)
var ink := Color(0.05, 0.04, 0.04)
var line_color := Color(0.25, 0.17, 0.10)
var accent := Color(0.80, 0.35, 0.08)
var active_bg := Color(0.90, 0.70, 0.55)
var muted := Color(0.45, 0.42, 0.38)

# Cached game state, so either view can be refreshed at any time
var _cells: Array = []
var _totals: Array = []
var _active: int = 0
var _score: int = 0
var _game_over: bool = false
var _was_game_over: bool = false
var _pending_open: bool = false
## Versus mode: main.gd sets this until the whole match is done, so the sheet doesn't
## declare "game over" (and pop open) when only the player has finished.
var defer_game_over: bool = false

# Strip
var _cols: Array = [] # one Dictionary per visible column

# Sheet
var _overlay: Control
var _rows: Array = [] # one Dictionary per frame
var _sheet_score_lbl: Label
var _new_game_btn: Button
var _right_action_btn: Button
var _quit_btn: Button
var _badge: String = ""
var _badge_lbl: Label
var _quit_armed: bool = false
var _quit_arm_id: int = 0
var _opened_at_ms: int = -10000
var _closed_at_ms: int = -10000

func _ready() -> void:
	_load_colors()

	# The strip is tappable: it opens the full scoresheet.
	mouse_filter = Control.MOUSE_FILTER_STOP
	offset_left = strip_margin
	offset_right = -strip_margin
	offset_top = strip_top_margin
	gui_input.connect(_on_strip_gui_input)

	_build_strip()
	_build_sheet.call_deferred()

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
# Public API (unchanged): main.gd calls this after every score change
# ---------------------------------------------------------------------------

func update_from_scorecard(scorecard: Scorecard) -> void:
	_cells = scorecard.get_frame_roll_cells()
	_totals = scorecard.get_frame_totals()
	_game_over = scorecard.is_game_over and not defer_game_over
	_active = -1 if _game_over else (scorecard.get_current_frame() - 1)
	_score = scorecard.get_current_score()
	_apply()

	# Open the full sheet automatically when the game ends; close it for a new game.
	if _game_over and not _was_game_over:
		if _overlay == null:
			_pending_open = true
		else:
			open_sheet()
	elif not _game_over and _was_game_over:
		_pending_open = false
		close_sheet()
	_was_game_over = _game_over

# main.gd sets this before game over ("" clears it); it's shown on the final scoresheet.
func set_result_badge(text: String) -> void:
	_badge = text
	_apply_sheet()

func open_sheet() -> void:
	if _overlay == null or _overlay.visible:
		return
	if Time.get_ticks_msec() - _closed_at_ms < TAP_GUARD_MS:
		return
	_opened_at_ms = Time.get_ticks_msec()
	_overlay.modulate.a = 0.0
	_overlay.visible = true
	create_tween().tween_property(_overlay, "modulate:a", 1.0, 0.15)

func close_sheet() -> void:
	if _overlay == null or not _overlay.visible:
		return
	_closed_at_ms = Time.get_ticks_msec()
	_overlay.visible = false
	_disarm_quit()

# ---------------------------------------------------------------------------
# Strip: three frames (the current one and the two before it)
# ---------------------------------------------------------------------------

func _build_strip() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_cols.clear()

	add_theme_stylebox_override("panel", _make_style(paper, line_color, 3, 3, 3, 3, 18, 3.0))

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 0)
	add_child(vbox)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	vbox.add_child(row)

	for i in range(VISIBLE_FRAMES):
		_cols.append(_build_strip_column(row, i == VISIBLE_FRAMES - 1))

	# A small pill under the frames hints that the strip can be tapped to expand
	var handle_row := CenterContainer.new()
	handle_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	handle_row.custom_minimum_size = Vector2(0, 24)
	vbox.add_child(handle_row)

	var pill := Panel.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.custom_minimum_size = Vector2(90, 8)
	pill.add_theme_stylebox_override("panel", _make_style(line_color.lerp(paper, 0.4), Color.TRANSPARENT, 0, 0, 0, 0, 4))
	handle_row.add_child(pill)

func _build_strip_column(parent: HBoxContainer, is_last: bool) -> Dictionary:
	var rb := 0 if is_last else 2 # the last column sits against the outer border

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	parent.add_child(col)

	var num_panel := _make_cell(paper.darkened(0.08), line_color, 0, 0, rb, 2)
	num_panel.custom_minimum_size = Vector2(0, 40)
	col.add_child(num_panel)
	var num_lbl := _make_label("", strip_frame_font, muted)
	num_panel.add_child(num_lbl)

	var rolls := HBoxContainer.new()
	rolls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rolls.add_theme_constant_override("separation", 0)
	col.add_child(rolls)

	var boxes: Array = []
	var lbls: Array = []
	var styles: Array = []
	for s in range(3):
		var right := 2 if s < 2 else rb
		var box := _make_cell(paper, line_color, 0, 0, right, 2)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.custom_minimum_size = Vector2(0, 72)
		rolls.add_child(box)
		var lbl := _make_label("", strip_roll_font, ink)
		box.add_child(lbl)
		boxes.append(box)
		lbls.append(lbl)
		styles.append(box.get_theme_stylebox("panel"))

	var total_panel := _make_cell(paper.darkened(0.03), line_color, 0, 0, rb, 0)
	total_panel.custom_minimum_size = Vector2(0, 80)
	col.add_child(total_panel)
	var total_lbl := _make_label("", strip_total_font, ink)
	total_panel.add_child(total_lbl)

	return {
		"col": col,
		"is_last": is_last,
		"num_style": num_panel.get_theme_stylebox("panel"),
		"num_lbl": num_lbl,
		"slot_boxes": boxes,
		"slot_lbls": lbls,
		"slot_styles": styles,
		"total_lbl": total_lbl,
	}

func _apply_strip() -> void:
	if _cols.is_empty() or _cells.is_empty():
		return

	var cur := clampi(_active if _active >= 0 else 9, 0, 9)
	var start := clampi(cur - (VISIBLE_FRAMES - 1), 0, 10 - VISIBLE_FRAMES)

	for i in range(VISIBLE_FRAMES):
		var f := start + i
		var d: Dictionary = _cols[i]
		var tenth := (f == 9)
		var is_active := (f == _active)

		d["col"].size_flags_stretch_ratio = 1.5 if tenth else 1.0
		d["num_lbl"].text = str(f + 1)
		(d["num_style"] as StyleBoxFlat).bg_color = active_bg if is_active else paper.darkened(0.08)

		var slots: Array = _cells[f]
		for s in range(3):
			d["slot_boxes"][s].visible = (s < 2) or tenth
			d["slot_lbls"][s].text = slots[s] if s < slots.size() else ""
			(d["slot_styles"][s] as StyleBoxFlat).bg_color = paper.lerp(active_bg, 0.45) if is_active else paper

		# Frame 10 shows a third box, so the second box then needs its divider back
		var s1 := d["slot_styles"][1] as StyleBoxFlat
		s1.border_width_right = 2 if (tenth or not d["is_last"]) else 0

		d["total_lbl"].text = "" if _totals[f] < 0 else str(_totals[f])

func _on_strip_gui_input(event: InputEvent) -> void:
	var tapped := false
	if event is InputEventScreenTouch and event.pressed:
		tapped = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tapped = true
	if tapped:
		open_sheet()

# ---------------------------------------------------------------------------
# Sheet: full scoresheet, all ten frames in a vertical list
# ---------------------------------------------------------------------------

func _build_sheet() -> void:
	if _overlay != null:
		return
	var parent := get_parent()
	if parent == null:
		return

	_overlay = Control.new()
	_overlay.name = "ScoresheetOverlay"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP # blocks the lane and buttons while open
	_overlay.visible = false
	_overlay.gui_input.connect(_on_overlay_gui_input)
	parent.add_child(_overlay) # added last, so it draws above the rest of the UI

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)

	var sheet := PanelContainer.new()
	sheet.custom_minimum_size = Vector2(get_viewport_rect().size.x - 96.0, 0)
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP # taps inside the sheet don't close it
	sheet.add_theme_stylebox_override("panel", _make_style(paper, line_color, 4, 4, 4, 4, 24, 0.0))
	center.add_child(sheet)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	sheet.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 0)
	margin.add_child(vbox)

	var title := _make_label(player_name, sheet_title_font, ink)
	title.custom_minimum_size = Vector2(0, 80)
	vbox.add_child(title)

	# Column titles
	var heads := HBoxContainer.new()
	heads.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heads.add_theme_constant_override("separation", 0)
	vbox.add_child(heads)
	var h_frame := _make_label("FRAME", sheet_header_font, muted)
	h_frame.custom_minimum_size = Vector2(150, 48)
	h_frame.size_flags_horizontal = Control.SIZE_FILL
	heads.add_child(h_frame)
	var h_rolls := _make_label("ROLLS", sheet_header_font, muted)
	h_rolls.custom_minimum_size = Vector2(0, 48)
	heads.add_child(h_rolls)
	var h_total := _make_label("TOTAL", sheet_header_font, muted)
	h_total.custom_minimum_size = Vector2(220, 48)
	h_total.size_flags_horizontal = Control.SIZE_FILL
	heads.add_child(h_total)

	# Ten frame rows, with a top rule above the first
	var rule := ColorRect.new()
	rule.color = line_color
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rule)

	_rows.clear()
	for f in range(10):
		_rows.append(_build_sheet_row(vbox, f))

	# Result badge ("NEW HIGH SCORE!" / "TOP 3 - #n"), shown only at game over when set
	_badge_lbl = _make_label("", sheet_header_font + 8, accent.darkened(0.15))
	_badge_lbl.custom_minimum_size = Vector2(0, 64)
	_badge_lbl.visible = false
	vbox.add_child(_badge_lbl)

	# Footer: score + buttons
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 16)
	footer.custom_minimum_size = Vector2(0, 120)
	vbox.add_child(footer)

	_sheet_score_lbl = _make_label("", sheet_title_font, ink)
	_sheet_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	footer.add_child(_sheet_score_lbl)

	_new_game_btn = _make_button("New Game")
	_new_game_btn.pressed.connect(_on_new_game_pressed)
	footer.add_child(_new_game_btn)

	# Mid-game only: leave to the home screen without a dedicated button on the lane view.
	_quit_btn = _make_button("Quit")
	_quit_btn.pressed.connect(_on_quit_pressed)
	footer.add_child(_quit_btn)


	_right_action_btn = _make_button("Close")
	_right_action_btn.pressed.connect(_on_right_action_pressed)
	footer.add_child(_right_action_btn)
	#var close_btn := _make_button("Close")
	#close_btn.pressed.connect(close_sheet)
	#footer.add_child(close_btn)

	_apply()
	if _pending_open:
		_pending_open = false
		open_sheet()

func _build_sheet_row(parent: VBoxContainer, f: int) -> Dictionary:
	var tenth := (f == 9)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	row.custom_minimum_size = Vector2(0, sheet_row_height)
	parent.add_child(row)

	var frame_cell := _make_cell(paper.darkened(0.08), line_color, 0, 0, 2, 2)
	frame_cell.custom_minimum_size = Vector2(150, 0)
	row.add_child(frame_cell)
	frame_cell.add_child(_make_label(str(f + 1), sheet_frame_font, muted))

	var rolls := HBoxContainer.new()
	rolls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rolls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rolls.add_theme_constant_override("separation", 0)
	row.add_child(rolls)

	var lbls: Array = []
	var styles: Array = []
	for s in range(3):
		var unused := (s == 2 and not tenth) # keeps columns aligned; frames 1-9 only use two boxes
		var box := _make_cell(paper.darkened(0.14) if unused else paper, line_color, 0, 0, 2, 2)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rolls.add_child(box)
		var lbl := _make_label("", sheet_roll_font, ink)
		box.add_child(lbl)
		lbls.append(lbl)
		styles.append(box.get_theme_stylebox("panel"))

	var total_cell := _make_cell(paper.darkened(0.03), line_color, 0, 0, 0, 2)
	total_cell.custom_minimum_size = Vector2(220, 0)
	row.add_child(total_cell)
	var total_lbl := _make_label("", sheet_total_font, ink)
	total_cell.add_child(total_lbl)

	return {
		"tenth": tenth,
		"frame_style": frame_cell.get_theme_stylebox("panel"),
		"slot_lbls": lbls,
		"slot_styles": styles,
		"total_lbl": total_lbl,
	}

func _apply_sheet() -> void:
	if _overlay == null or _rows.is_empty() or _cells.is_empty():
		return

	for f in range(10):
		var d: Dictionary = _rows[f]
		var is_active := (f == _active)
		(d["frame_style"] as StyleBoxFlat).bg_color = active_bg if is_active else paper.darkened(0.08)

		var slots: Array = _cells[f]
		for s in range(3):
			d["slot_lbls"][s].text = slots[s] if s < slots.size() else ""
			var unused = (s == 2 and not d["tenth"])
			if not unused:
				(d["slot_styles"][s] as StyleBoxFlat).bg_color = paper.lerp(active_bg, 0.45) if is_active else paper

		d["total_lbl"].text = "" if _totals[f] < 0 else str(_totals[f])

	_sheet_score_lbl.text = ("Final score  %d" if _game_over else "Score  %d") % _score
	_new_game_btn.visible = _game_over
	_quit_btn.visible = not _game_over
	_badge_lbl.text = _badge
	_badge_lbl.visible = _game_over and _badge != ""
	if _right_action_btn != null:
		_right_action_btn.text = "Home" if _game_over else "Close"

func _apply() -> void:
	_apply_strip()
	_apply_sheet()

func _on_overlay_gui_input(event: InputEvent) -> void:
	var tapped := false
	if event is InputEventScreenTouch and event.pressed:
		tapped = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tapped = true
	# Only taps outside the sheet reach here; the guard skips the duplicate event from the opening tap
	if tapped and Time.get_ticks_msec() - _opened_at_ms > TAP_GUARD_MS:
		close_sheet()

func _on_new_game_pressed() -> void:
	close_sheet()
	new_game_requested.emit()

func _on_right_action_pressed() -> void:
	if _game_over:
		_leave_to_home()
	else:
		close_sheet()

# First tap arms the button ("Tap again"); a second tap within quit_confirm_sec leaves.
func _on_quit_pressed() -> void:
	if not _quit_armed:
		_quit_armed = true
		_quit_arm_id += 1
		_quit_btn.text = "Tap again"
		get_tree().create_timer(quit_confirm_sec).timeout.connect(_on_quit_arm_timeout.bind(_quit_arm_id))
		return
	_leave_to_home()

func _on_quit_arm_timeout(arm_id: int) -> void:
	if arm_id == _quit_arm_id:
		_disarm_quit()

func _disarm_quit() -> void:
	_quit_armed = false
	if _quit_btn != null:
		_quit_btn.text = "Quit"

func _leave_to_home() -> void:
	home_requested.emit()
	if home_scene_path != "":
		get_tree().change_scene_to_file(home_scene_path)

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

func _make_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(260, 88)
	btn.add_theme_font_size_override("font_size", sheet_button_font)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(color_name, ink)
	btn.add_theme_stylebox_override("normal", _make_style(active_bg, line_color, 3, 3, 3, 3, 16, 8.0))
	btn.add_theme_stylebox_override("hover", _make_style(active_bg.lightened(0.1), line_color, 3, 3, 3, 3, 16, 8.0))
	btn.add_theme_stylebox_override("pressed", _make_style(active_bg.darkened(0.12), line_color, 3, 3, 3, 3, 16, 8.0))
	btn.add_theme_stylebox_override("focus", _make_style(Color.TRANSPARENT, line_color, 3, 3, 3, 3, 16, 8.0))
	return btn
