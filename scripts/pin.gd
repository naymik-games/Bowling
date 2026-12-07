extends RigidBody3D

@export var fall_angle_deg: float = 35.0
@export var fall_y_threshold: float = -0.12

# Matches lane.gd: LANE_WIDTH = 1.06 (half-width = 0.53), foul line at Z = 0, back edge at -19.16
@export var deck_half_width: float = 0.53
@export var deck_front_z: float = 0.0
@export var deck_back_z: float = -19.16
@export var deck_edge_margin: float = 0.02

var is_down: bool = false
var _home_transform: Transform3D

func set_home_transform(target_transform: Transform3D) -> void:
	_home_transform = target_transform
	reset_pin()

func reset_pin() -> void:
	is_down = false
	freeze = false
	sleeping = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _home_transform
	visible = true

func clear_from_deck() -> void:
	is_down = true
	visible = false
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = Vector3(0.0, -25.0, 0.0)

func evaluate_fallen() -> bool:
	if is_down:
		return true

	# 1. Tilted past threshold
	var up_dot: float = global_transform.basis.y.dot(Vector3.UP)
	var min_up_dot: float = cos(deg_to_rad(fall_angle_deg))
	if up_dot < min_up_dot:
		is_down = true
		return true

	# 2. Dropped below deck level (into gutter or floor)
	if global_position.y < fall_y_threshold:
		is_down = true
		return true

	# 3. Slid sideways off the lane into the gutters, or past the back edge of the deck
	var max_x := deck_half_width - deck_edge_margin
	if absf(global_position.x) > max_x:
		is_down = true
		return true

	if global_position.z < deck_back_z or global_position.z > deck_front_z:
		is_down = true
		return true

	return false
