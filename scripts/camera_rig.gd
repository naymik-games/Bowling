extends Node3D

enum Mode { AIM, FOLLOW_BALL, PIN_DECK }

@export var aim_pos := Vector3(0.0, 1.65, 6.4)
@export var aim_target := Vector3(0.0, 0.15, -12.0)
@export var aim_fov := 55.0

# Smooth chase view while ball rolls down-lane
@export var follow_back_offset: float = 2.2
@export var follow_height: float = 0.95
# 0 = hold the camera / look target on the lane center (x); 1 = track the ball's x fully
@export var follow_lateral_factor: float = 0.0
@export var follow_look_lateral_factor: float = 0.0
@export var follow_fov := 46.0

# Snappy close-up framed on the pin deck (HEADPIN_Z = -18.29)
@export var pin_deck_pos := Vector3(0.0, 1.15, -15.4)
@export var pin_deck_target := Vector3(0.0, 0.22, -18.65)
@export var pin_deck_fov := 42.0

@export var move_speed: float = 9.0
@export var look_speed: float = 10.0
@export var fov_speed: float = 8.0

# How close to the aim view the camera must be for is_aim_view_settled() to report true
@export var settled_pos_tolerance: float = 0.6
@export var settled_look_tolerance: float = 0.8
@export var settled_fov_tolerance: float = 3.0

@onready var camera: Camera3D = $Camera3D

var _mode: Mode = Mode.AIM
var _ball: Node3D
var _current_look_target: Vector3

func _ready() -> void:
	_current_look_target = aim_target
	snap_to_aim()

func set_ball_target(ball_node: Node3D) -> void:
	_ball = ball_node

func snap_to_aim() -> void:
	_mode = Mode.AIM
	global_position = aim_pos
	_current_look_target = aim_target
	camera.fov = aim_fov
	camera.look_at(_current_look_target, Vector3.UP)

func enter_aim_mode() -> void:
	_mode = Mode.AIM

func enter_follow_mode() -> void:
	_mode = Mode.FOLLOW_BALL

## True once the camera has (nearly) returned to the aim view after a shot.
## main.gd waits for this before playing the shot's result on the backdrop screen.
func is_aim_view_settled() -> bool:
	if _mode != Mode.AIM:
		return false
	return global_position.distance_to(aim_pos) <= settled_pos_tolerance \
		and _current_look_target.distance_to(aim_target) <= settled_look_tolerance \
		and absf(camera.fov - aim_fov) <= settled_fov_tolerance

func snap_to_pin_deck() -> void:
	_mode = Mode.PIN_DECK
	global_position = pin_deck_pos
	_current_look_target = pin_deck_target
	camera.fov = pin_deck_fov
	camera.look_at(_current_look_target, Vector3.UP)

func _process(delta: float) -> void:
	# In PIN_DECK mode, stay locked on the close-up until the next roll's aim phase
	if _mode == Mode.PIN_DECK:
		return

	var desired_pos := aim_pos
	var desired_look := aim_target
	var desired_fov := aim_fov

	if _mode == Mode.FOLLOW_BALL:
		if _ball != null:
			var b_pos := _ball.global_position
			var z_follow := clampf(b_pos.z + follow_back_offset, pin_deck_pos.z, aim_pos.z)
			var x_follow := lerpf(aim_pos.x, b_pos.x, follow_lateral_factor)
			desired_pos = Vector3(x_follow, follow_height, z_follow)
			var x_look := lerpf(aim_target.x, b_pos.x, follow_look_lateral_factor)
			desired_look = Vector3(x_look, 0.15, minf(b_pos.z - 3.5, -18.5))
			desired_fov = follow_fov

	var pos_t := 1.0 - exp(-move_speed * delta)
	var look_t := 1.0 - exp(-look_speed * delta)
	var fov_t := 1.0 - exp(-fov_speed * delta)

	global_position = global_position.lerp(desired_pos, pos_t)
	_current_look_target = _current_look_target.lerp(desired_look, look_t)
	camera.fov = lerpf(camera.fov, desired_fov, fov_t)

	if global_position.distance_to(_current_look_target) > 0.05:
		camera.look_at(_current_look_target, Vector3.UP)
