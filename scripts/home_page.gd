extends Control

@export var game_scene_path: String = "res://scenes/main.tscn"
@export var content_max_width: float = 960.0
@export var section_spacing: int = 24
@export var title_font_size: int = 56
@export var play_button_font_size: int = 44
@export var section_title_font_size: int = 26
@export var list_item_font_size: int = 26
@export var ball_swatch_size: float = 132.0
@export var allow_reset_scores: bool = false
## Gap above the title block and between the title block and the options, as a share of the
## free vertical space. Raise top_space_ratio to push title/Play/Scores further down.
@export var top_space_ratio: float = 1.0
@export var middle_space_ratio: float = 1.0
## Spacing between the title, PLAY and the scores button.
@export var main_group_spacing: int = 36

const PAGE_MARGIN_V: float = 64.0 # top 28 + bottom 36, matches _make_page()

var paper := Color(0.96, 0.92, 0.80)
var ink := Color(0.05, 0.04, 0.04)
var line_color := Color(0.25, 0.17, 0.10)
var accent := Color(0.80, 0.35, 0.08)
var active_bg := Color(0.90, 0.70, 0.55)
var muted := Color(0.45, 0.42, 0.38)
var stripes: Array = []

var _home_layer: Control
var _scores_layer: Control
var _home_scroll: ScrollContainer
var _scores_scroll: ScrollContainer
var _columns: Array[Control] = []
var _home_column: VBoxContainer
var _best_btn: Button
var _top_list_box: VBoxContainer
var _recent_list_box: VBoxContainer
var _showing_scores: bool = false

func _ready() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("load_settings"):
		gs.load_settings()
	_rebuild_all()
	resized.connect(_update_centered_width)
	_update_centered_width.call_deferred()

func _notification(what: int) -> void:
	# Android back: close the scores page first; from the home page, leave the app.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _showing_scores:
			_show_scores(false)
		else:
			get_tree().quit()

func _rebuild_all() -> void:
	# Keep the scroll position, so tapping an option doesn't jump the page back to the top.
	var keep_scroll := 0
	if _home_scroll != null and is_instance_valid(_home_scroll):
		keep_scroll = _home_scroll.scroll_vertical
	_load_palette()
	_build_ui()
	_refresh_scores()
	_apply_page_visibility()
	if keep_scroll > 0:
		_restore_scroll.call_deferred(keep_scroll)

func _restore_scroll(value: int) -> void:
	if _home_scroll != null and is_instance_valid(_home_scroll):
		_home_scroll.scroll_vertical = value

func _load_palette() -> void:
	var c := AlleyPalette.get_colors()
	paper = c.get("paper", paper)
	ink = c.get("ink", ink)
	line_color = c.get("backdrop_wall", line_color)
	stripes = c.get("stripes", [])
	if stripes.size() > 0:
		accent = stripes[0]
	active_bg = accent.lerp(paper, 0.55)
	muted = ink.lerp(paper, 0.45)

func _get_active_ball_id() -> String:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		return str(gs.ball_id)
	return BallStyle.get_all()[0].id

func _is_sound_enabled() -> bool:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and "sound_enabled" in gs:
		return bool(gs.sound_enabled)
	return true

# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_columns.clear()

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = line_color.darkened(0.18)
	add_child(bg)

	var home := _make_page()
	_home_layer = home["layer"]
	_home_scroll = home["scroll"]
	add_child(_home_layer)
	_build_home_content(home["column"])

	var scores := _make_page()
	_scores_layer = scores["layer"]
	_scores_scroll = scores["scroll"]
	add_child(_scores_layer)
	_build_scores_content(scores["column"])

	_update_centered_width()

# A full-screen page: margins > scroll > centered column. Returns the column to fill.
func _make_page() -> Dictionary:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 36)
	layer.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", section_spacing)
	center.add_child(column)
	_columns.append(column)

	return {"layer": layer, "scroll": scroll, "column": column}

func _build_home_content(column: VBoxContainer) -> void:
	_home_column = column

	column.add_child(_make_flex_space(top_space_ratio))

	# Title block
	var main_group := VBoxContainer.new()
	main_group.add_theme_constant_override("separation", main_group_spacing)
	column.add_child(main_group)

	main_group.add_child(_make_hero_card())

	# Primary action
	var play_btn := _make_retro_button("PLAY", play_button_font_size, accent, paper)
	play_btn.custom_minimum_size = Vector2(0, 120)
	play_btn.pressed.connect(_on_play_pressed.bind(false))
	main_group.add_child(play_btn)
	
	var vs_btn := _make_retro_button(_vs_button_text(), section_title_font_size + 6, paper)
	vs_btn.custom_minimum_size = Vector2(0, 96)
	vs_btn.pressed.connect(_on_play_pressed.bind(true))
	main_group.add_child(vs_btn)
	
	# Secondary: opens the scores page. The label is filled in by _refresh_scores().
	_best_btn = _make_retro_button("SCORES", section_title_font_size + 2, paper)
	_best_btn.custom_minimum_size = Vector2(0, 80)
	_best_btn.pressed.connect(_show_scores.bind(true))
	main_group.add_child(_best_btn)

	column.add_child(_make_flex_space(middle_space_ratio))

	# Options sit at the bottom of the screen
	var options_group := VBoxContainer.new()
	options_group.add_theme_constant_override("separation", section_spacing)
	column.add_child(options_group)
	options_group.add_child(_make_style_selector_card())
	options_group.add_child(_make_ball_selector_card())
	options_group.add_child(_make_tuning_card())   # new
	options_group.add_child(_make_sound_toggle())


func _vs_button_text() -> String:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null or not gs.has_method("get_setting"):
		return "VS COMPUTER"
	var played := int(gs.get_setting("vs_played", 0))
	if played == 0:
		return "VS COMPUTER"
	return "VS COMPUTER   %d / %d WON" % [int(gs.get_setting("vs_won", 0)), played]

# Stretchy gap; ratios between several of these split the page's free height.
func _make_flex_space(ratio: float) -> Control:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = maxf(ratio, 0.01)
	return spacer

func _build_scores_content(column: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	column.add_child(bar)

	var back_btn := _make_retro_button("< BACK", section_title_font_size + 2, paper)
	back_btn.custom_minimum_size = Vector2(230, 84)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_btn.pressed.connect(_show_scores.bind(false))
	bar.add_child(back_btn)

	bar.add_child(_make_label("SCORES", 44, paper, HORIZONTAL_ALIGNMENT_CENTER))
	var balance := Control.new() # keeps the title visually centered against the Back button
	balance.custom_minimum_size = Vector2(230, 0)
	bar.add_child(balance)

	var top_card := _make_card("TOP 3 SCORES")
	column.add_child(top_card["card"])
	_top_list_box = top_card["body"]

	var recent_card := _make_card("LAST 10 GAMES")
	column.add_child(recent_card["card"])
	_recent_list_box = recent_card["body"]

	if allow_reset_scores:
		var reset_btn := _make_retro_button("RESET SCORES", section_title_font_size, paper.darkened(0.08))
		reset_btn.custom_minimum_size = Vector2(0, 76)
		reset_btn.pressed.connect(_on_reset_scores_pressed)
		column.add_child(reset_btn)

func _make_hero_card() -> PanelContainer:
	var hero_card := PanelContainer.new()
	hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_card.add_theme_stylebox_override("panel", _make_style(paper, line_color, 4, 4, 4, 4, 20, 0.0))

	var hero_vbox := VBoxContainer.new()
	hero_vbox.add_theme_constant_override("separation", 0)
	hero_card.add_child(hero_vbox)

	var stripe_bar := HBoxContainer.new()
	stripe_bar.custom_minimum_size = Vector2(0, 14)
	stripe_bar.add_theme_constant_override("separation", 0)
	hero_vbox.add_child(stripe_bar)

	var palette_stripes: Array = stripes if stripes.size() > 0 else [accent, active_bg, line_color]
	for col_val in palette_stripes:
		var s_rect := ColorRect.new()
		s_rect.color = col_val
		s_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stripe_bar.add_child(s_rect)

	var title_pad := MarginContainer.new()
	title_pad.add_theme_constant_override("margin_left", 24)
	title_pad.add_theme_constant_override("margin_right", 24)
	title_pad.add_theme_constant_override("margin_top", 22)
	title_pad.add_theme_constant_override("margin_bottom", 24)
	hero_vbox.add_child(title_pad)
	title_pad.add_child(_make_label("RETRO BOWLING", title_font_size, ink, HORIZONTAL_ALIGNMENT_CENTER))
	return hero_card

# A titled card. The header sits inside the card's border and follows its rounded corners.
func _make_card(header_text: String) -> Dictionary:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_style(paper, line_color, 4, 4, 4, 4, 18, -1.0))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	card.add_child(vbox)

	var header := PanelContainer.new()
	header.custom_minimum_size = Vector2(0, 54)
	header.add_theme_stylebox_override("panel", _make_header_style())
	vbox.add_child(header)
	header.add_child(_make_label(header_text, section_title_font_size, ink, HORIZONTAL_ALIGNMENT_CENTER))

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 18)
	vbox.add_child(pad)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	pad.add_child(body)
	return {"card": card, "body": body}

func _make_header_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = paper.darkened(0.08)
	sb.border_color = line_color
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	return sb

# ---------------------------------------------------------------------------
# Home page sections
# ---------------------------------------------------------------------------

func _make_style_selector_card() -> PanelContainer:
	var parts := _make_card("ALLEY STYLE")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parts["body"].add_child(row)

	var options := [
		{"style": AlleyPalette.Style.FIFTIES, "label": "50's DINER"},
		{"style": AlleyPalette.Style.SEVENTIES, "label": "70's RETRO"},
	]
	for opt in options:
		var st: int = opt["style"]
		row.add_child(_make_style_option_button(opt["label"], st, AlleyPalette.active_style == st))
	return parts["card"]

func _make_style_option_button(label_text: String, style_id: int, is_selected: bool) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 88)
	btn.pressed.connect(_on_style_selected.bind(style_id))
	_apply_option_styles(btn, is_selected, 14, 0.0)

	var opt_colors := AlleyPalette.get_colors(style_id)
	var opt_stripes: Array = opt_colors.get("stripes", [])

	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("separation", 0)
	btn.add_child(inner)

	var swatch := HBoxContainer.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.custom_minimum_size = Vector2(0, 12)
	swatch.add_theme_constant_override("separation", 0)
	inner.add_child(swatch)
	for s_col in opt_stripes:
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = s_col
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.add_child(bar)

	var text_lbl := _make_label(label_text, list_item_font_size, ink if is_selected else muted, HORIZONTAL_ALIGNMENT_CENTER)
	text_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(text_lbl)
	return btn

func _make_ball_selector_card() -> PanelContainer:
	var parts := _make_card("BOWLING BALL")
	var body: VBoxContainer = parts["body"]

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)

	var current_id := _get_active_ball_id()
	var current_name := ""
	for b_style in BallStyle.get_all():
		var is_selected: bool = b_style.id == current_id
		if is_selected:
			current_name = b_style.display_name
		var swatch := BallSwatch.new()
		swatch.setup(b_style, is_selected, line_color, paper, active_bg, ball_swatch_size)
		swatch.pressed.connect(_on_ball_selected.bind(b_style.id))
		row.add_child(swatch)

	body.add_child(_make_label(current_name, list_item_font_size, ink, HORIZONTAL_ALIGNMENT_CENTER))
	return parts["card"]

func _make_tuning_card() -> PanelContainer:
	var parts := _make_card("BALL TUNING")
	var body: VBoxContainer = parts["body"]
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null or not gs.has_method("step_tuning"):
		return parts["card"]

	body.add_child(_make_stepper_row("WEIGHT", "%d lb" % gs.ball_weight_lb, "weight",
		gs.ball_weight_lb == gs.WEIGHT_OPTIONS_LB.front(), gs.ball_weight_lb == gs.WEIGHT_OPTIONS_LB.back()))
	body.add_child(_make_stepper_row("SPEED", "%d" % gs.launch_speed, "speed",
		gs.launch_speed == gs.SPEED_OPTIONS.front(), gs.launch_speed == gs.SPEED_OPTIONS.back()))
	body.add_child(_make_stepper_row("HOOK", "%d / 5" % gs.hook_level, "hook",
		gs.hook_level == gs.HOOK_OPTIONS.front(), gs.hook_level == gs.HOOK_OPTIONS.back()))
	return parts["card"]

func _make_stepper_row(title: String, value_text: String, kind: String, at_min: bool, at_max: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_label(title, list_item_font_size, ink, HORIZONTAL_ALIGNMENT_LEFT))
	row.add_child(_make_step_button("-", kind, -1, at_min))
	var val := _make_label(value_text, list_item_font_size, ink, HORIZONTAL_ALIGNMENT_CENTER)
	val.custom_minimum_size = Vector2(150, 0)
	val.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_child(val)
	row.add_child(_make_step_button("+", kind, 1, at_max))
	return row

func _make_step_button(text: String, kind: String, dir: int, disabled: bool) -> Button:
	var btn := _make_retro_button(text, 40, paper.darkened(0.04))
	btn.custom_minimum_size = Vector2(92, 72)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	btn.add_theme_stylebox_override("disabled", btn.get_theme_stylebox("normal"))
	btn.disabled = disabled
	btn.modulate.a = 0.35 if disabled else 1.0
	btn.pressed.connect(_on_tuning_step.bind(kind, dir))
	return btn

func _on_tuning_step(kind: String, dir: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("step_tuning"):
		gs.step_tuning(kind, dir)
	_rebuild_all()

func _make_sound_toggle() -> Button:
	var enabled := _is_sound_enabled()
	var btn := _make_retro_button(
		"SOUND EFFECTS:  %s" % ("ON" if enabled else "OFF"),
		section_title_font_size + 2,
		active_bg if enabled else paper.darkened(0.06),
		ink if enabled else muted)
	btn.custom_minimum_size = Vector2(0, 80)
	btn.pressed.connect(_on_sound_toggled)
	return btn

func _apply_option_styles(btn: Button, is_selected: bool, radius: int, margin: float) -> void:
	var bg := active_bg if is_selected else paper.darkened(0.04)
	var bw := 4 if is_selected else 2
	btn.add_theme_stylebox_override("normal", _make_style(bg, line_color, bw, bw, bw, bw, radius, margin))
	btn.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.06), line_color, bw, bw, bw, bw, radius, margin))
	btn.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.10), line_color, bw, bw, bw, bw, radius, margin))
	btn.add_theme_stylebox_override("focus", _make_style(Color.TRANSPARENT, line_color, bw, bw, bw, bw, radius, margin))

# ---------------------------------------------------------------------------
# Scores
# ---------------------------------------------------------------------------

func _refresh_scores() -> void:
	var top_scores: Array = []
	var recent_scores: Array = []

	var score_save := get_node_or_null("/root/ScoreSave")
	if score_save != null and score_save.has_method("get_scores_dict"):
		var data: Dictionary = score_save.get_scores_dict()
		top_scores = data.get("top_scores", [])
		recent_scores = data.get("recent_scores", [])

	if _best_btn != null:
		_best_btn.text = "BEST ROUND:  %d" % top_scores[0] if not top_scores.is_empty() else "SCORES"

	_populate_top_three(top_scores)
	_populate_recent_ten(recent_scores)

func _populate_top_three(top_scores: Array) -> void:
	for child in _top_list_box.get_children():
		_top_list_box.remove_child(child)
		child.queue_free()

	for i in range(3):
		var value := str(top_scores[i]) if i < top_scores.size() else "—"
		_top_list_box.add_child(_make_score_row("#%d" % (i + 1), value, i == 0))

func _populate_recent_ten(recent_scores: Array) -> void:
	for child in _recent_list_box.get_children():
		_recent_list_box.remove_child(child)
		child.queue_free()

	if recent_scores.is_empty():
		_recent_list_box.add_child(_make_label("No games recorded yet", list_item_font_size, muted, HORIZONTAL_ALIGNMENT_CENTER))
		return

	for i in range(mini(recent_scores.size(), 10)):
		var when := "Latest" if i == 0 else ("1 game ago" if i == 1 else "%d games ago" % i)
		_recent_list_box.add_child(_make_score_row(when, str(recent_scores[i]), false))

func _make_score_row(left_text: String, right_text: String, highlight: bool) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.custom_minimum_size = Vector2(0, 58)
	var bg_col := active_bg.lerp(paper, 0.35) if highlight else paper.darkened(0.03)
	row_panel.add_theme_stylebox_override("panel", _make_style(bg_col, line_color.lerp(paper, 0.35), 2, 2, 2, 2, 10, 12.0))

	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.add_child(hbox)
	hbox.add_child(_make_label(left_text, list_item_font_size, muted if not highlight else ink, HORIZONTAL_ALIGNMENT_LEFT))
	hbox.add_child(_make_label(right_text, list_item_font_size, ink, HORIZONTAL_ALIGNMENT_RIGHT))
	return row_panel

# ---------------------------------------------------------------------------
# Navigation + handlers
# ---------------------------------------------------------------------------

func _show_scores(show_page: bool) -> void:
	_showing_scores = show_page
	_apply_page_visibility()
	if show_page and _scores_scroll != null:
		_scores_scroll.scroll_vertical = 0

func _apply_page_visibility() -> void:
	if _home_layer != null:
		_home_layer.visible = not _showing_scores
	if _scores_layer != null:
		_scores_layer.visible = _showing_scores

func _update_centered_width() -> void:
	var avail_w := maxf(size.x - 48.0, 240.0)
	for column in _columns:
		if is_instance_valid(column):
			column.custom_minimum_size = Vector2(minf(content_max_width, avail_w), 0.0)
	# Make the home column at least screen-tall so the flexible gaps can push the options down.
	if _home_column != null and is_instance_valid(_home_column):
		_home_column.custom_minimum_size.y = maxf(size.y - PAGE_MARGIN_V, 0.0)

func _on_play_pressed(vs_cpu: bool = false) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.play_vs_ai = vs_cpu
	get_tree().change_scene_to_file(game_scene_path)

func _on_sound_toggled() -> void:
	var next_state := not _is_sound_enabled()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_sound_enabled"):
		gs.set_sound_enabled(next_state)
	elif gs != null and "sound_enabled" in gs:
		gs.sound_enabled = next_state
		if gs.has_method("save_settings"):
			gs.save_settings()
	_rebuild_all()

func _on_style_selected(style_id: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_alley_style"):
		gs.set_alley_style(style_id)
	else:
		AlleyPalette.set_style(style_id)
	_rebuild_all()

func _on_ball_selected(new_ball_id: String) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_ball_id"):
		gs.set_ball_id(new_ball_id)
	_rebuild_all()

func _on_reset_scores_pressed() -> void:
	var score_save := get_node_or_null("/root/ScoreSave")
	if score_save != null and score_save.has_method("reset_scores"):
		score_save.reset_scores()
	_refresh_scores()

# ---------------------------------------------------------------------------
# Building blocks
# ---------------------------------------------------------------------------

# margin < 0 uses the border width as the content margin (the default for StyleBoxFlat).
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

func _make_label(
	text: String,
	font_size: int,
	color: Color,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl

func _make_retro_button(text: String, font_size: int, base_color: Color, font_color: Color = Color.TRANSPARENT) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", font_size)
	var text_color := ink if font_color.a == 0.0 else font_color
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(color_name, text_color)
	btn.add_theme_stylebox_override("normal", _make_style(base_color, line_color, 4, 4, 4, 4, 16, 12.0))
	btn.add_theme_stylebox_override("hover", _make_style(base_color.lightened(0.08), line_color, 4, 4, 4, 4, 16, 12.0))
	btn.add_theme_stylebox_override("pressed", _make_style(base_color.darkened(0.12), line_color, 4, 4, 4, 4, 16, 12.0))
	btn.add_theme_stylebox_override("focus", _make_style(Color.TRANSPARENT, line_color, 4, 4, 4, 4, 16, 12.0))
	return btn
