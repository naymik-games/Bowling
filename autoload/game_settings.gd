extends Node

signal settings_changed(key: String, value: Variant)

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_APPEARANCE := "appearance"
const SECTION_TUNING := "tuning"
const SECTION_EXTRA := "extra"

const KEY_ALLEY_STYLE := "alley_style"
const KEY_BALL_ID := "ball_id"
const KEY_SOUND_ENABLED := "sound_enabled"
const KEY_BALL_WEIGHT_LB := "ball_weight_lb"
const KEY_LAUNCH_SPEED := "launch_speed"
const KEY_HOOK_LEVEL := "hook_level"

# Gameplay tuning (steps shown on the home screen)
const WEIGHT_OPTIONS_LB: Array[int] = [12, 13, 14, 15, 16, 17, 18]
const SPEED_OPTIONS: Array[int] = [13, 14, 15, 16, 17, 18, 19, 20]
const HOOK_OPTIONS: Array[int] = [1, 2, 3, 4, 5]
const DEFAULT_WEIGHT_LB := 15 # 15 lb = 6.8 kg
const DEFAULT_SPEED := 16
const DEFAULT_HOOK_LEVEL := 3
const LB_TO_KG := 0.45359237
const BASE_CURVE_STRENGTH := 4.5 # hook level 3
const CURVE_STRENGTH_PER_LEVEL := 0.75

var sound_enabled: bool = true
var ball_weight_lb: int = DEFAULT_WEIGHT_LB
var launch_speed: int = DEFAULT_SPEED
var hook_level: int = DEFAULT_HOOK_LEVEL
var alley_style: int = AlleyPalette.DEFAULT_STYLE
var ball_id: String = "fifties"
var _extra: Dictionary = {}
var play_vs_ai: bool = false

func _ready() -> void:
	load_settings()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err == OK:
		alley_style = int(cfg.get_value(SECTION_APPEARANCE, KEY_ALLEY_STYLE, AlleyPalette.DEFAULT_STYLE))
		ball_id = str(cfg.get_value(SECTION_APPEARANCE, KEY_BALL_ID, "fifties"))
		sound_enabled = bool(cfg.get_value(SECTION_APPEARANCE, KEY_SOUND_ENABLED, true))
		ball_weight_lb = int(cfg.get_value(SECTION_TUNING, KEY_BALL_WEIGHT_LB, DEFAULT_WEIGHT_LB))
		launch_speed = int(cfg.get_value(SECTION_TUNING, KEY_LAUNCH_SPEED, DEFAULT_SPEED))
		hook_level = int(cfg.get_value(SECTION_TUNING, KEY_HOOK_LEVEL, DEFAULT_HOOK_LEVEL))
		_extra.clear()
		if cfg.has_section(SECTION_EXTRA):
			for k in cfg.get_section_keys(SECTION_EXTRA):
				_extra[str(k)] = cfg.get_value(SECTION_EXTRA, k)
	else:
		alley_style = AlleyPalette.DEFAULT_STYLE
		ball_id = "fifties"
		ball_weight_lb = DEFAULT_WEIGHT_LB
		launch_speed = DEFAULT_SPEED
		hook_level = DEFAULT_HOOK_LEVEL

	_sanitize_tuning()
	AlleyPalette.set_style(alley_style)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION_APPEARANCE, KEY_ALLEY_STYLE, alley_style)
	cfg.set_value(SECTION_APPEARANCE, KEY_BALL_ID, ball_id)
	cfg.set_value(SECTION_APPEARANCE, KEY_SOUND_ENABLED, sound_enabled)
	cfg.set_value(SECTION_TUNING, KEY_BALL_WEIGHT_LB, ball_weight_lb)
	cfg.set_value(SECTION_TUNING, KEY_LAUNCH_SPEED, launch_speed)
	cfg.set_value(SECTION_TUNING, KEY_HOOK_LEVEL, hook_level)
	for k in _extra.keys():
		cfg.set_value(SECTION_EXTRA, k, _extra[k])

	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("GameSettings: failed to save '%s' (error %d)" % [SETTINGS_PATH, err])

func set_alley_style(style_id: int) -> void:
	alley_style = style_id
	AlleyPalette.set_style(alley_style)
	save_settings()
	settings_changed.emit(KEY_ALLEY_STYLE, alley_style)

func get_ball_style() -> BallStyle:
	return BallStyle.get_by_id(ball_id)

func set_ball_id(new_ball_id: String) -> void:
	var resolved := BallStyle.get_by_id(new_ball_id).id
	ball_id = resolved
	save_settings()
	settings_changed.emit(KEY_BALL_ID, ball_id)

# --- Gameplay tuning ---------------------------------------------------------

func get_ball_mass_kg() -> float:
	return ball_weight_lb * LB_TO_KG

func get_launch_speed() -> float:
	return float(launch_speed)

# Hook level 1..5 -> curve_strength 3.0 .. 6.0
func get_curve_strength() -> float:
	return BASE_CURVE_STRENGTH + (hook_level - DEFAULT_HOOK_LEVEL) * CURVE_STRENGTH_PER_LEVEL

# kind: "weight", "speed" or "hook"; dir: -1 or +1
func step_tuning(kind: String, dir: int) -> void:
	match kind:
		"weight":
			ball_weight_lb = _step(WEIGHT_OPTIONS_LB, ball_weight_lb, dir)
			settings_changed.emit(KEY_BALL_WEIGHT_LB, ball_weight_lb)
		"speed":
			launch_speed = _step(SPEED_OPTIONS, launch_speed, dir)
			settings_changed.emit(KEY_LAUNCH_SPEED, launch_speed)
		"hook":
			hook_level = _step(HOOK_OPTIONS, hook_level, dir)
			settings_changed.emit(KEY_HOOK_LEVEL, hook_level)
		_:
			return
	save_settings()

func _step(options: Array, current: int, dir: int) -> int:
	var i := options.find(current)
	if i == -1:
		return current
	return options[clampi(i + dir, 0, options.size() - 1)]

# A missing or hand-edited value falls back to its default.
func _sanitize_tuning() -> void:
	if not WEIGHT_OPTIONS_LB.has(ball_weight_lb):
		ball_weight_lb = DEFAULT_WEIGHT_LB
	if not SPEED_OPTIONS.has(launch_speed):
		launch_speed = DEFAULT_SPEED
	if not HOOK_OPTIONS.has(hook_level):
		hook_level = DEFAULT_HOOK_LEVEL

func set_setting(key: String, value: Variant) -> void:
	_extra[key] = value
	save_settings()
	settings_changed.emit(key, value)

func set_sound_enabled(enabled: bool) -> void:
	sound_enabled = enabled
	save_settings()
	settings_changed.emit(KEY_SOUND_ENABLED, sound_enabled)

func get_setting(key: String, default_value: Variant = null) -> Variant:
	return _extra.get(key, default_value)
