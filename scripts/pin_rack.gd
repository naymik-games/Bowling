@tool
extends Node3D

signal pin_states_updated(standing_mask: Array[bool])

@export var lane_path: NodePath = NodePath("../Lane")
@export var snap_now := false:
	set(value):
		if value:
			_snap_pins_to_markers()

var pins: Array[RigidBody3D] = []

func _ready() -> void:
	_collect_pins()
	_snap_pins_to_markers()

func _collect_pins() -> void:
	pins.clear()
	for child in get_children():
		if child is RigidBody3D:
			pins.append(child)

func _snap_pins_to_markers() -> void:
	if pins.is_empty():
		_collect_pins()

	var lane := get_node_or_null(lane_path)
	if lane == null:
		return
	var markers_parent := lane.get_node_or_null("PinMarkers")
	if markers_parent == null:
		return

	for i in range(min(pins.size(), markers_parent.get_child_count())):
		var pin := pins[i]
		var marker := markers_parent.get_child(i) as Marker3D
		if pin != null and marker != null:
			var target := Transform3D(Basis.IDENTITY, marker.global_position)
			if pin.has_method("set_home_transform") and not Engine.is_editor_hint():
				pin.set_home_transform(target)
			else:
				pin.global_transform = target

func reset_all_pins() -> void:
	for pin in pins:
		pin.reset_pin()
	pin_states_updated.emit(get_standing_mask())

func clear_fallen_pins() -> void:
	for pin in pins:
		if pin.evaluate_fallen():
			pin.clear_from_deck()
		else:
			# Stabilize any slightly nudged standing pins before Roll 2
			pin.linear_velocity = Vector3.ZERO
			pin.angular_velocity = Vector3.ZERO
	pin_states_updated.emit(get_standing_mask())

func are_pins_settled(linear_eps: float = 0.12, angular_eps: float = 0.25) -> bool:
	for pin in pins:
		if not pin.visible or pin.freeze:
			continue
		if pin.linear_velocity.length() > linear_eps or pin.angular_velocity.length() > angular_eps:
			return false
	return true

func count_fallen_pins() -> int:
	var down_count := 0
	for pin in pins:
		if pin.evaluate_fallen():
			down_count += 1
	return down_count

func get_standing_mask() -> Array[bool]:
	var mask: Array[bool] = []
	for pin in pins:
		mask.append(not pin.evaluate_fallen())
	return mask
