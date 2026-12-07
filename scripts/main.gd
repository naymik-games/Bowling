extends Node3D

enum State { AIMING, ROLLING, SETTLING, GAME_OVER }
enum Drag { NONE, POSITION, ANGLE, HOOK }

# Must match AimGuide.Handle
const HANDLE_NONE := 0
const HANDLE_HOOK := 1

@export_group("Rules / timing")
@export var settle_trigger_z: float = -16.5
@export var settle_grace_sec: float = 0.45
@export var next_turn_delay_sec: float = 1.0
@export var pin_contact_snap_z: float = -18.0

@export_group("Aim controls")
## Touch radius (viewport px) for grabbing the hook handle.
@export var handle_touch_radius_px: float = 70.0
## Touch radius (viewport px) around the ball that always counts as "grabbing the ball".
@export var ball_touch_radius_px: float = 90.0
## Touches that land at or behind this Z (toward the camera) slide the ball; touches further
## down the lane aim. The foul line is at Z = 0.
@export var approach_boundary_z: float = 0.0
## Aiming drag: degrees of angle per meter of sideways finger travel on the lane.
@export var angle_deg_per_lane_meter: float = 14.0
## Swipe up from the ball to throw (the Throw button always works too).
@export var enable_swipe_throw: bool = true
@export var swipe_throw_min_px: float = 160.0
## Upward travel must be at least this many times the sideways travel.
@export var swipe_throw_vertical_ratio: float = 2.0
## While the finger has moved up less than this, the ball position is remembered as "stable".
## On a swipe-throw the ball snaps back to it so the upward flick doesn't shift your position.
@export var swipe_stable_zone_px: float = 40.0
## Keep position / angle / spin for the next roll instead of resetting to center.
@export var keep_aim_between_rolls: bool = true
## Magnetic snap to a straight shot (degrees) and to no hook.
@export var angle_snap_deg: float = 0.5
@export var spin_snap: float = 0.05

@export_group("Navigation")
## Scene the Home button / back gesture returns to. Change to your home screen's path.
@export var home_scene_path: String = "res://scenes/home.tscn"
## Press back (or Home) twice within this many seconds to leave a game in progress.
@export var leave_confirm_sec: float = 2.5

@export_group("Game over")
## Extra beat after the last shot's screen result, before the scoresheet opens.
@export var game_over_extra_hold_sec: float = 0.4

@export_group("Screen pins")
## The camera zooms in on the pins during a shot, so the screen only plays the result once the aim
## camera is back (CameraRig.is_aim_view_settled). Small extra beat, in seconds, after it arrives.
@export var screen_reveal_delay: float = 0.1
## Safety limit: play the result anyway if the camera hasn't settled after this many seconds.
@export var screen_reveal_max_wait: float = 1.5
## How long the result stays up before the screen relights to the next rack.
@export var screen_result_hold_sec: float = 1.4
## Prints what the screen-pin display sees to the Output panel. Turn off once it works.
@export var debug_screen_pins: bool = true

@export_group("Versus (CPU opponent)")
## Pause at the start of the CPU's turn, so the last result can play on the backdrop screen.
@export var ai_think_sec: float = 2.0
## How long the CPU's aim guide stays up before it throws.
@export var ai_aim_show_sec: float = 1.0
## Std dev of the CPU's miss at the pin deck (meters) at skill 1.0. Lower = better bowler.
@export var ai_aim_error_m: float = 0.06
## Scales the score the CPU aims for. 1.0 = your recent average, 1.1 = 10% tougher.
@export var ai_target_scale: float = 1.0
## Target used until you have at least 3 saved games (and no top scores to go by).
@export var ai_default_target: float = 100.0
## How fast the CPU's skill adapts after each match. 0 = never adapt.
@export var ai_calibration_rate: float = 0.5
## Prints the CPU's target, score and skill after each match.
@export var ai_debug: bool = true

@onready var ball: RigidBody3D = $BowlingBall
@onready var pin_rack: Node3D = $PinRack
@onready var aim_guide: Node3D = $AimGuide
@onready var settle_timer: Timer = $SettleTimer
@onready var status_label: Label = $UI/StatusLabel
@onready var action_button: Button = $UI/ActionButton
@onready var reset_button: Button = $UI/ResetButton
@onready var camera_rig: Node3D = $CameraRig
@onready var scorecard_ui: PanelContainer = $UI/ScorecardPanel
@onready var backdrop: Node3D = get_node_or_null("ally_backdrop")
@onready var sfx: Node = $BowlingSFX
## Optional: add a Button named HomeButton under UI and it is wired up automatically.
@onready var home_button: Button = get_node_or_null("UI/HomeButton")

# Versus mode: _cards[0] is the player, _cards[1] the CPU. `scorecard` is whoever is bowling,
# so the solo code paths below work unchanged.
var vs_ai: bool = false
var vs_hud: VersusHud
var _ai_planner: CpuPlanner
var _ai_target: float = 100.0
var _cpu_name: String = "CPU"

# The Throw button and status text are placed from the top in the scene; on taller screens
# they are pushed down by the extra height so they stay at the bottom edge.
var _design_viewport_h: float = 1920.0
var _bottom_ui: Array[Control] = []
var _bottom_ui_y: Array[float] = []
var _cards: Array[Scorecard] = [Scorecard.new(), Scorecard.new()]
var _turn: int = 0
var _player_aim := {"x": 0.0, "angle": 0.0, "spin": 0.0}
var scorecard: Scorecard:
	get:
		return _cards[_turn]
var state: State = State.AIMING

var _drag_mode: int = Drag.NONE
var _drag_index: int = -2
var _grab_offset_x: float = 0.0
var _angle_start_deg: float = 0.0
var _angle_anchor_x: float = 0.0
var _drag_start_pos: Vector2 = Vector2.ZERO
var _ball_grabbed: bool = false
var _stable_x: float = 0.0
var _angle_snapped: bool = true
var _spin_snapped: bool = true

var _settle_elapsed: float = 0.0
var _pins_down_at_rack_start: int = 0
var _advancing_turn: bool = false
var _snapped_to_deck: bool = false

var _roll_result_standing: Array[bool] = []
var _roll_result_kind: String = ""
var _screen_result_pending: bool = false
var _screen_seq_id: int = 0

var _saved_this_game: bool = false
var _game_id: int = 0
var _game_over_badge: String = ""
var _home_confirm_until_msec: int = 0


func _ready() -> void:
	_setup_bottom_ui()
	settle_timer.one_shot = true
	settle_timer.timeout.connect(_on_settle_timeout)
	action_button.pressed.connect(_on_action_pressed)
	reset_button.pressed.connect(_start_new_game)
	if home_button != null:
		home_button.pressed.connect(_request_home)
	if scorecard_ui.has_signal("new_game_requested"):
		scorecard_ui.connect("new_game_requested", _start_new_game)
	camera_rig.set_ball_target(ball)
	camera_rig.snap_to_aim()
	_sync_guide_tuning()
	_setup_versus()
	_start_new_game()

	# Ensure RigidBody3D collision signals fire when hitting pins
	ball.contact_monitor = true
	ball.max_contacts_reported = maxi(ball.max_contacts_reported, 8)
	if not ball.body_entered.is_connected(_on_ball_body_entered):
		ball.body_entered.connect(_on_ball_body_entered)

func _sync_guide_tuning() -> void:
	if aim_guide == null or ball == null:
		return
	aim_guide.preview_speed = ball.launch_speed
	aim_guide.preview_curve_strength = ball.curve_strength
	aim_guide.hook_start_z = ball.hook_start_z
	aim_guide.hook_end_z = ball.hook_end_z

func _start_new_game() -> void:
	_game_id += 1
	_game_over_badge = ""
	_home_confirm_until_msec = 0
	scorecard_ui.set_result_badge("")
	_saved_this_game = false
	_advancing_turn = false
	settle_timer.stop()
	for card in _cards:
		card.reset()
	_turn = 0
	if vs_ai:
		scorecard_ui.defer_game_over = true
		_begin_ai_match()
	_pins_down_at_rack_start = 0
	pin_rack.reset_all_pins()
	_screen_result_pending = false
	_screen_seq_id += 1
	if backdrop != null and backdrop.has_method("reset_pins"):
		backdrop.reset_pins()
	_enter_aiming_step(false)

# ---------------------------------------------------------------------------
# State transitions
# ---------------------------------------------------------------------------

func _enter_aiming_step(keep_aim: bool) -> void:
	if scorecard.is_game_over:
		_enter_game_over()
		return

	state = State.AIMING
	_cancel_drag()
	_advancing_turn = false
	ball.reset_to_aim(keep_aim)
	_present_screen_results.call_deferred()
	camera_rig.enter_aim_mode()
	_refresh_guide()
	if _is_ai_turn():
		_refresh_hud(_frame_roll_text())
	else:
		_refresh_hud("%s | Drag ball/approach to move, drag lane to aim, orange handle to hook" % _frame_roll_text())
	
	action_button.disabled = _is_ai_turn()
	if _is_ai_turn():
		_run_ai_turn()

func _enter_rolling_step() -> void:
	_cancel_drag()
	if not _is_ai_turn():
		_player_aim = {"x": ball.aim_x, "angle": ball.aim_angle_deg, "spin": ball.spin_amount}
	state = State.ROLLING
	_settle_elapsed = 0.0
	_snapped_to_deck = false
	aim_guide.hide_guide()
	action_button.disabled = true
	_refresh_hud("%s | Rolling..." % _frame_roll_text())
	ball.launch()
	if sfx != null and sfx.has_method("play_launch"):
		sfx.play_launch()
	camera_rig.enter_follow_mode()

func _enter_settling_step() -> void:
	if state == State.SETTLING:
		return
	state = State.SETTLING
	_settle_elapsed = 0.0
	if settle_timer.wait_time <= 0.0:
		settle_timer.wait_time = 3.5
	settle_timer.start()
	_refresh_hud("%s | Pins settling..." % _frame_roll_text())

func _enter_game_over() -> void:
	state = State.GAME_OVER
	_cancel_drag()
	aim_guide.hide_guide()
	action_button.disabled = true

	var final_score := _cards[0].get_current_score() # the player's score, in versus mode too
	if not _saved_this_game:
		_saved_this_game = true
		var prev_best: int = ScoreSave.top_scores[0] if not ScoreSave.top_scores.is_empty() else -1
		var saved_data: Dictionary = ScoreSave.save_game_score(final_score)
		_game_over_badge = _score_badge_text(final_score, prev_best, saved_data.get("top_scores", []))

	var badge := _game_over_badge
	var summary := "FINAL SCORE: %d" % final_score
	if vs_ai:
		var cpu_score := _cards[1].get_current_score()
		var verdict := "YOU WIN" if final_score > cpu_score else ("YOU LOSE" if final_score < cpu_score else "TIE GAME")
		badge = "%s  %d - %d" % [verdict, final_score, cpu_score] + ("\n" + _game_over_badge if _game_over_badge != "" else "")
		summary = "%s   %d - %d" % [verdict, final_score, cpu_score]
		scorecard_ui.defer_game_over = false # now the sheet may show "Final score" and open itself
		_update_ai_skill(cpu_score)
		_record_vs_result(final_score > cpu_score)

	scorecard_ui.set_result_badge(badge)
	_refresh_hud(summary) # the scoresheet opens itself at game over
	
	
	
func _process(delta: float) -> void:
	if state == State.ROLLING:
		var passed_deck := ball.global_position.z <= settle_trigger_z
		var stopped_early := ball.linear_velocity.length() < 0.25 and ball.global_position.z < 0.0
		if not _snapped_to_deck and ball.global_position.z <= pin_contact_snap_z:
			_snapped_to_deck = true
			camera_rig.snap_to_pin_deck()
		if passed_deck or stopped_early:
			_enter_settling_step()

	elif state == State.SETTLING and not _advancing_turn:
		_settle_elapsed += delta
		if _settle_elapsed >= settle_grace_sec and pin_rack.are_pins_settled():
			_complete_roll_scoring()

func _on_ball_body_entered(body: Node) -> void:
	if state in [State.ROLLING, State.SETTLING]:
		if body is RigidBody3D and body.is_in_group("pins"):
			if state == State.ROLLING and not _snapped_to_deck:
				_snapped_to_deck = true
				camera_rig.snap_to_pin_deck()
			if sfx != null and sfx.has_method("play_pin_hit"):
				sfx.play_pin_hit(ball.linear_velocity.length())

func _on_settle_timeout() -> void:
	if state in [State.ROLLING, State.SETTLING] and not _advancing_turn:
		_complete_roll_scoring()

func _complete_roll_scoring() -> void:
	var game_id := _game_id
	_advancing_turn = true
	settle_timer.stop()
	_roll_result_standing = _read_standing_pins()
	_debug("shot settled; pins standing: %s" % str(_roll_result_standing))

	var total_down_on_rack: int = pin_rack.count_fallen_pins()
	var knocked_this_roll: int = maxi(total_down_on_rack - _pins_down_at_rack_start, 0)
	var roll_num := scorecard.get_current_roll_in_frame()
	var frame_num := scorecard.get_current_frame()

	scorecard.record_roll(knocked_this_roll)

	# Versus: the turn passes when this player's frame is done (frame 10: when their game is done).
	var turn_over := vs_ai and (scorecard.is_game_over \
			or (frame_num < 10 and scorecard.get_current_frame() > frame_num))

	var callout := "%d pins" % knocked_this_roll
	var outcome := ""
	if knocked_this_roll == 0:
		callout = "Gutter / Miss"
		outcome = "gutter"
	elif knocked_this_roll == 10 and _pins_down_at_rack_start == 0:
		# Cleared a full rack with one ball (works for every frame, incl. 10th-frame fill balls).
		callout = "STRIKE!"
		outcome = "strike"
	elif total_down_on_rack == 10:
		# The rack was finished off with this ball: a spare in any frame.
		callout = "SPARE!"
		outcome = "spare"

	if sfx != null:
		if outcome == "strike" and sfx.has_method("play_strike"):
			sfx.play_strike()
		elif outcome == "spare" and sfx.has_method("play_spare"):
			sfx.play_spare()
		elif outcome == "gutter" and sfx.has_method("play_gutter"):
			sfx.play_gutter()

	_roll_result_kind = outcome if outcome in ["strike", "spare"] else ""
	_screen_result_pending = true

	_refresh_hud("%sF%d R%d: %s" % [_cpu_name + "  " if _is_ai_turn() else "", frame_num, roll_num, callout])

	await get_tree().create_timer(next_turn_delay_sec).timeout
	if game_id != _game_id:
		return # a new game was started while waiting

	if _match_over():
		await _play_final_result(game_id)
		if game_id != _game_id:
			return
		_enter_game_over()
		return

	if scorecard.should_reset_pins_after_roll():
		pin_rack.reset_all_pins()
		_pins_down_at_rack_start = 0
	else:
		pin_rack.clear_fallen_pins()
		_pins_down_at_rack_start = pin_rack.count_fallen_pins()

	var turn_changed := false
	if turn_over:
		_turn = 1 - _turn
		turn_changed = true
	_enter_aiming_step(keep_aim_between_rolls and not turn_changed)
	if turn_changed and not _is_ai_turn() and keep_aim_between_rolls:
		_restore_player_aim()

# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func _frame_roll_text() -> String:
	var text := "F%d R%d" % [scorecard.get_current_frame(), scorecard.get_current_roll_in_frame()]
	return _cpu_name + "  " + text if _is_ai_turn() else text

func _refresh_hud(summary: String) -> void:
	scorecard_ui.update_from_scorecard(_cards[0]) # the sheet always shows the player
	if vs_hud != null:
		vs_hud.update_from_cards(_cards[0], _cards[1], -1 if _match_over() else _turn)
	status_label.text = summary

func _aim_status_text() -> String:
	var hook_txt := "none"
	if absf(ball.spin_amount) > 0.01:
		hook_txt = "%s %d%%" % ["R" if ball.spin_amount > 0.0 else "L", roundi(absf(ball.spin_amount) * 100.0)]
	return "%s | Angle %+.1f°   Hook %s" % [_frame_roll_text(), ball.aim_angle_deg, hook_txt]

func _refresh_guide() -> void:
	aim_guide.update_guide(ball.global_position, ball.aim_angle_deg, ball.spin_amount)

# ---------------------------------------------------------------------------
# Throw button
# ---------------------------------------------------------------------------

func _on_action_pressed() -> void:
	if state == State.AIMING and not _is_ai_turn():
		_enter_rolling_step()

# ---------------------------------------------------------------------------
# Input: ball / aim handle / hook handle are always live while aiming
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_request_home()
		return

	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_start_new_game()
		return

	if state != State.AIMING or _is_ai_turn():
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			_begin_drag(event.index, event.position)
		else:
			_end_drag(event.index, event.position)
	elif event is InputEventScreenDrag:
		if _drag_mode != Drag.NONE and event.index == _drag_index:
			_update_drag(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_drag(-1, event.position)
		else:
			_end_drag(-1, event.position)
	elif event is InputEventMouseMotion and _drag_mode != Drag.NONE and _drag_index == -1:
		_update_drag(event.position)

# Projects a screen position onto the lane plane (y = 0). Returns null if the ray misses.
func _screen_to_lane(pos: Vector2) -> Variant:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	var from := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)

# Is the finger on the hook handle?
func _touching_hook_handle(cam: Camera3D, pos: Vector2) -> bool:
	var world_pos: Vector3 = aim_guide.hook_handle_pos
	if cam.is_position_behind(world_pos):
		return false
	return cam.unproject_position(world_pos).distance_to(pos) <= handle_touch_radius_px

func _begin_drag(index: int, pos: Vector2) -> void:
	if _drag_mode != Drag.NONE:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var hit: Variant = _screen_to_lane(pos)
	if hit == null:
		return
	var hit_pos: Vector3 = hit

	_drag_index = index
	_drag_start_pos = pos
	_stable_x = ball.aim_x
	_angle_snapped = absf(ball.aim_angle_deg) < 0.001
	_spin_snapped = absf(ball.spin_amount) < 0.001

	var near_ball := cam.unproject_position(ball.global_position).distance_to(pos) <= ball_touch_radius_px

	if _touching_hook_handle(cam, pos):
		_drag_mode = Drag.HOOK
		_grab_offset_x = aim_guide.hook_handle_pos.x - hit_pos.x
		aim_guide.set_active_handle(HANDLE_HOOK)
	elif near_ball or hit_pos.z >= approach_boundary_z:
		# Ball or approach area: slide the ball. The offset keeps it from jumping to the finger.
		_drag_mode = Drag.POSITION
		_grab_offset_x = ball.aim_x - hit_pos.x
		_ball_grabbed = near_ball
		aim_guide.set_active_handle(HANDLE_NONE)
	else:
		# Down the lane: relative drag that rotates the aim. Where you touch doesn't matter,
		# so your finger can stay clear of the pins' contact point.
		_drag_mode = Drag.ANGLE
		_angle_start_deg = ball.aim_angle_deg
		_angle_anchor_x = hit_pos.x
		aim_guide.set_active_handle(HANDLE_NONE)

func _update_drag(pos: Vector2) -> void:
	var hit: Variant = _screen_to_lane(pos)
	if hit == null:
		return
	var hit_pos: Vector3 = hit

	match _drag_mode:
		Drag.POSITION:
			ball.set_aim_x(hit_pos.x + _grab_offset_x)
			if _drag_start_pos.y - pos.y < swipe_stable_zone_px:
				_stable_x = ball.aim_x
		Drag.ANGLE:
			var angle := _angle_start_deg + (hit_pos.x - _angle_anchor_x) * angle_deg_per_lane_meter
			angle = clampf(angle, ball.min_angle_deg, ball.max_angle_deg)
			ball.set_aim_angle(_snap_angle(angle))
		Drag.HOOK:
			var spin: float = aim_guide.solve_spin_for_hook_x(
				ball.global_position, ball.aim_angle_deg, hit_pos.x + _grab_offset_x)
			ball.set_aim_spin(_snap_spin(spin))

	_refresh_guide()
	status_label.text = _aim_status_text()

func _end_drag(index: int, pos: Vector2) -> void:
	if _drag_mode == Drag.NONE or index != _drag_index:
		return

	var was_ball_drag := _drag_mode == Drag.POSITION and _ball_grabbed
	var up_px := _drag_start_pos.y - pos.y
	var side_px := absf(pos.x - _drag_start_pos.x)
	_cancel_drag()

	if enable_swipe_throw and was_ball_drag \
			and up_px >= swipe_throw_min_px \
			and up_px >= side_px * swipe_throw_vertical_ratio:
		ball.set_aim_x(_stable_x)
		_refresh_guide()
		_enter_rolling_step()

func _cancel_drag() -> void:
	_drag_mode = Drag.NONE
	_drag_index = -2
	_ball_grabbed = false
	if aim_guide != null:
		aim_guide.set_active_handle(HANDLE_NONE)

# ---------------------------------------------------------------------------
# Snapping + haptics
# ---------------------------------------------------------------------------

func _snap_angle(angle: float) -> float:
	if absf(angle) < angle_snap_deg:
		if not _angle_snapped:
			_angle_snapped = true
			_haptic()
		return 0.0
	_angle_snapped = false
	return angle

func _snap_spin(spin: float) -> float:
	if absf(spin) < spin_snap:
		if not _spin_snapped:
			_spin_snapped = true
			_haptic()
		return 0.0
	_spin_snapped = false
	return spin

func _haptic() -> void:
	Input.vibrate_handheld(12)

# ---------------------------------------------------------------------------
# Backdrop screen: pin results display
# ---------------------------------------------------------------------------

func _debug(msg: String) -> void:
	if debug_screen_pins:
		print("[ScreenPins] ", msg)

# The pin rack already knows which pins are down (the same check the scoring uses).
# Index i is pin i+1: 1 = head pin, then each row left to right, matching the screen.
func _read_standing_pins() -> Array[bool]:
	return pin_rack.get_standing_mask()

# Called when the aim camera is back. Plays the last shot's result on the backdrop screen:
# knocked pins go dark, strike/spare pulse, then the screen relights to the rack as it is now.
func _present_screen_results() -> void:
	var script_path := "none"
	if backdrop != null and backdrop.get_script() != null:
		script_path = str(backdrop.get_script().resource_path)
	_debug("present: backdrop=%s script=%s compiled=%s has_show_roll_result=%s pending=%s" % [
		str(backdrop != null),
		script_path,
		str(backdrop != null and backdrop.has_method("_build_backdrop")),
		str(backdrop != null and backdrop.has_method("show_roll_result")),
		str(_screen_result_pending)])

	if backdrop == null:
		push_warning("ScreenPins: no node named 'ally_backdrop' under Main.")
		return
	if not backdrop.has_method("show_roll_result"):
		push_warning("ScreenPins: the backdrop's script has no show_roll_result(). Replace ally_backdrop.gd with the latest version.")
		return

	var next_standing := _read_standing_pins()
	if not _screen_result_pending:
		backdrop.set_pins_standing(next_standing, false)
		return

	_screen_result_pending = false
	_screen_seq_id += 1
	var seq_id := _screen_seq_id

	# The camera is still pulling back from the pin deck; wait until the panel is in view.
	var waited := 0.0
	while waited < screen_reveal_max_wait \
			and camera_rig.has_method("is_aim_view_settled") \
			and not camera_rig.is_aim_view_settled():
		await get_tree().process_frame
		if seq_id != _screen_seq_id:
			return # a new game started while we waited
		waited += get_process_delta_time()

	await get_tree().create_timer(screen_reveal_delay).timeout
	if seq_id != _screen_seq_id:
		return

	_debug("showing result: after shot %s, kind '%s', next rack %s" % [str(_roll_result_standing), _roll_result_kind, str(next_standing)])
	backdrop.show_roll_result(_roll_result_standing, _roll_result_kind, next_standing, screen_result_hold_sec)

# ---------------------------------------------------------------------------
# Game over: final result, navigation
# ---------------------------------------------------------------------------

# Brings the aim camera back so the backdrop screen can play the last shot's result
# (the final strike / spare used to be skipped). The scoresheet opens afterwards.
func _play_final_result(game_id: int) -> void:
	_cancel_drag()
	ball.reset_to_aim(true)
	camera_rig.enter_aim_mode()
	await _present_screen_results()
	if game_id != _game_id:
		return
	await get_tree().create_timer(screen_result_hold_sec + game_over_extra_hold_sec).timeout

func _score_badge_text(final_score: int, prev_best: int, top_scores: Array) -> String:
	if final_score <= 0:
		return ""
	if final_score > prev_best:
		return "NEW HIGH SCORE!"
	var idx := top_scores.find(final_score)
	if idx >= 0:
		return "TOP 3  -  #%d" % (idx + 1)
	return ""

# Back gesture (Android), Escape, or a HomeButton node all land here.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_request_home()

# Leaves immediately when nothing would be lost (game over, or nothing thrown yet);
# otherwise the first press asks, a second press within leave_confirm_sec confirms.
func _request_home() -> void:
	var now := Time.get_ticks_msec()
	var untouched := state == State.AIMING \
			and _cards[0].rolls.is_empty() \
			and _cards[1].rolls.is_empty()
	if state == State.GAME_OVER or untouched or now <= _home_confirm_until_msec:
		_go_home()
		return
	_home_confirm_until_msec = now + int(leave_confirm_sec * 1000.0)
	status_label.text = "Leave this game? Press back again to confirm"

func _go_home() -> void:
	get_tree().change_scene_to_file(home_scene_path)

# ---------------------------------------------------------------------------
# Versus mode: CPU opponent
# ---------------------------------------------------------------------------

func _is_ai_turn() -> bool:
	return vs_ai and _turn == 1

# The whole match is over when the player is done and, in versus mode, the CPU is too.
func _match_over() -> bool:
	return _cards[0].is_game_over and (not vs_ai or _cards[1].is_game_over)

# Chosen on the home screen (GameSettings.play_vs_ai). Solo play never touches any of this.
func _setup_versus() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	vs_ai = gs != null and "play_vs_ai" in gs and bool(gs.play_vs_ai)
	if not vs_ai:
		return
	vs_hud = VersusHud.new()
	vs_hud.name = "VersusHud"
	$UI.add_child(vs_hud)
	vs_hud.tapped.connect(scorecard_ui.open_sheet)
	scorecard_ui.visible = false # the versus HUD replaces the 3-frame strip; the full sheet still works
	scorecard_ui.defer_game_over = true
	_ai_planner = CpuPlanner.new()
	_ai_planner.setup(ball, aim_guide, pin_rack)

func _restore_player_aim() -> void:
	ball.set_aim_x(float(_player_aim["x"]))
	ball.set_aim_angle(float(_player_aim["angle"]))
	ball.set_aim_spin(float(_player_aim["spin"]))
	_refresh_guide()

# The CPU takes its shot the way a player would: set position, angle and hook, show the guide
# for a moment, then throw. Everything after that is the normal physics and scoring.
func _run_ai_turn() -> void:
	var game_id := _game_id
	await get_tree().create_timer(ai_think_sec).timeout
	if game_id != _game_id or state != State.AIMING or not _is_ai_turn():
		return

	var plan := _ai_plan_shot()
	ball.set_aim_x(plan["x"])
	ball.set_aim_angle(plan["angle"])
	ball.set_aim_spin(plan["spin"])
	_refresh_guide()

	await get_tree().create_timer(ai_aim_show_sec).timeout
	if game_id != _game_id or state != State.AIMING or not _is_ai_turn():
		return
	_enter_rolling_step()

func _ai_plan_shot() -> Dictionary:
	return _ai_planner.plan_shot()

# ---------------------------------------------------------------------------
# CPU skill: tuned to the player's saved scores
# ---------------------------------------------------------------------------

# Target = the average of the last 10 saved games. With fewer than 3 games it falls back to
# 75% of the saved top scores, then to ai_default_target.
func _compute_ai_target() -> float:
	var recent: Array = []
	var top: Array = []
	var score_save := get_node_or_null("/root/ScoreSave")
	if score_save != null and score_save.has_method("get_scores_dict"):
		var data: Dictionary = score_save.get_scores_dict()
		recent = data.get("recent_scores", [])
		top = data.get("top_scores", [])

	var target := ai_default_target
	if recent.size() >= 3:
		var n := mini(recent.size(), 10)
		var sum := 0.0
		for i in range(n):
			sum += float(recent[i])
		target = sum / float(n)
	elif not top.is_empty():
		var top_sum := 0.0
		for v in top:
			top_sum += float(v)
		target = 0.75 * top_sum / float(top.size())
	return maxf(target * ai_target_scale, 20.0)

func _begin_ai_match() -> void:
	_ai_target = _compute_ai_target()
	_cpu_name = OpponentNames.pick(_cpu_name)
	if vs_hud != null:
		vs_hud.cpu_title = _cpu_name.to_upper()
	var skill := 1.0
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("get_setting"):
		skill = float(gs.get_setting("ai_skill", 1.0))
	_ai_planner.skill = clampf(skill, 0.2, 6.0)
	_ai_planner.aim_error_m = ai_aim_error_m
	_ai_planner.pocket_side = 1 if randf() < 0.5 else -1 # the CPU's "handedness" for this match
	if ai_debug:
		print("[CPU] match start: %s, target %.0f, skill %.2f" % [_cpu_name, _ai_target, _ai_planner.skill])

# Higher skill = sloppier aim. If the CPU beat its target it gets sloppier, and vice versa,
# so over a handful of matches its average settles on the player's.
func _update_ai_skill(cpu_score: int) -> void:
	if _ai_planner == null or ai_calibration_rate <= 0.0:
		return
	var error := (float(cpu_score) - _ai_target) / maxf(_ai_target, 20.0)
	var new_skill := clampf(_ai_planner.skill * exp(ai_calibration_rate * error), 0.2, 6.0)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_setting"):
		gs.set_setting("ai_skill", new_skill)
	if ai_debug:
		print("[CPU] match end: target %.0f, scored %d, skill %.2f -> %.2f" % [_ai_target, cpu_score, _ai_planner.skill, new_skill])

# ---------------------------------------------------------------------------
# Versus record (games won / games played), kept in GameSettings
# ---------------------------------------------------------------------------

# A tie counts as played, not won.
func _record_vs_result(won: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null or not gs.has_method("set_setting"):
		return
	gs.set_setting("vs_played", int(gs.get_setting("vs_played", 0)) + 1)
	if won:
		gs.set_setting("vs_won", int(gs.get_setting("vs_won", 0)) + 1)

# ---------------------------------------------------------------------------
# Bottom-anchored UI
# ---------------------------------------------------------------------------

# Add any other control that should hug the bottom edge to this list.
func _setup_bottom_ui() -> void:
	_design_viewport_h = float(ProjectSettings.get_setting("display/window/size/viewport_height", 1920))
	for c in [action_button, status_label]:
		# Controls already anchored to the bottom in the scene need nothing.
		if c != null and c.anchor_top < 0.5 and c.anchor_bottom < 0.5:
			_bottom_ui.append(c)
			_bottom_ui_y.append(c.position.y)
	get_viewport().size_changed.connect(_place_bottom_ui)
	_place_bottom_ui()

func _place_bottom_ui() -> void:
	var extra := maxf(get_viewport().get_visible_rect().size.y - _design_viewport_h, 0.0)
	for i in range(_bottom_ui.size()):
		_bottom_ui[i].position.y = _bottom_ui_y[i] + extra
