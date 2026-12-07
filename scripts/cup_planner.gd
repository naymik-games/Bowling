class_name CpuPlanner
extends RefCounted

## Plans one CPU shot: returns {"x", "angle", "spin"} in the same units the player's controls
## set on the ball. It uses the aim guide's own path simulation (the same preview the player
## sees), so it automatically follows the ball's speed and hook tuning.
##
## Every shot is: pick a target point on the pin deck -> add a human-sized miss -> solve for
## the start position / angle / hook that puts the ball on that point.

var ball: RigidBody3D
var aim_guide: Node3D
var pin_rack: Node3D

## Std dev of the CPU's miss at the pin deck, in meters, when skill = 1.0.
var aim_error_m: float = 0.06
## Multiplies aim_error_m. Higher = sloppier. main.gd adapts this to the player's scores.
var skill: float = 1.0

## +1: aim the 1-3 pocket (right of the head pin) and hook left. -1: mirror image.
var pocket_side: int = 1
## 0 = head pin center, 1 = center of the neighbouring pin. ~0.45 is the pocket.
var pocket_blend: float = 0.45
## How far the ball drifts sideways from its hook on a first ball, in meters.
var hook_drift_min_m: float = 0.15
var hook_drift_max_m: float = 0.32
## Pins within this distance of the target pin count as "pins I can take with me" on a spare.
var spare_neighbor_radius_m: float = 0.4

func setup(p_ball: RigidBody3D, p_guide: Node3D, p_rack: Node3D) -> void:
	ball = p_ball
	aim_guide = p_guide
	pin_rack = p_rack

func plan_shot() -> Dictionary:
	var standing := _standing_positions()
	if standing.is_empty():
		return {"x": 0.0, "angle": 0.0, "spin": 0.0}

	var target: Vector3
	var drift := 0.0
	if standing.size() >= 10:
		# Fresh rack: hook into the pocket.
		target = _pocket_target(standing)
		drift = -float(pocket_side) * randf_range(hook_drift_min_m, hook_drift_max_m)
	else:
		# Spare attempt: straight at the best pin.
		target = _spare_target(standing)

	target.x += randfn(0.0, aim_error_m * skill)
	return _solve(target, drift)

# ---------------------------------------------------------------------------
# Choosing the target
# ---------------------------------------------------------------------------

func _standing_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var mask: Array[bool] = pin_rack.get_standing_mask()
	for i in range(mini(mask.size(), pin_rack.pins.size())):
		if mask[i]:
			out.append(pin_rack.pins[i].global_position)
	return out

# Head pin = the pin nearest the bowler (largest Z). The pocket sits between it and the
# neighbouring pin of the second row on the chosen side.
func _pocket_target(all: Array[Vector3]) -> Vector3:
	var head := all[0]
	for p in all:
		if p.z > head.z:
			head = p

	var side_pin := head
	var found := false
	for p in all:
		var dz := head.z - p.z
		if dz < 0.05 or dz > 0.5:
			continue # not in the second row
		if not found or (pocket_side > 0 and p.x > side_pin.x) or (pocket_side < 0 and p.x < side_pin.x):
			side_pin = p
			found = true

	var t := head.lerp(side_pin, pocket_blend)
	t.z = head.z
	return t

# Picks the pin that takes the most other pins with it, then nudges the aim toward them.
# Splits come out hard on their own: lone pins have no neighbours to carry.
func _spare_target(standing: Array[Vector3]) -> Vector3:
	var best := standing[0]
	var best_score := -INF
	for p in standing:
		var score := 1.0 - absf(p.x) * 0.5 # ties go to the pin nearest the middle
		for q in standing:
			if q != p and _is_carried(p, q):
				score += 1.0
		if score > best_score:
			best_score = score
			best = p

	var sum := Vector3.ZERO
	var count := 0
	for q in standing:
		if q != best and _is_carried(best, q):
			sum += q
			count += 1
	if count == 0:
		return best
	return best + (sum / float(count) - best) * 0.35

# q is close to p and not in front of it, so a hit on p can send it into q.
func _is_carried(p: Vector3, q: Vector3) -> bool:
	return Vector2(p.x - q.x, p.z - q.z).length() < spare_neighbor_radius_m and q.z <= p.z + 0.05

# ---------------------------------------------------------------------------
# Solving for the shot
# ---------------------------------------------------------------------------

# drift = desired sideways travel from the hook alone, in meters (+ = toward +X).
func _solve(target: Vector3, drift: float) -> Dictionary:
	var z := target.z

	# Hook: lateral offset is exactly linear in spin, so two samples give the slope.
	var spin := 0.0
	var base_x := _path_x(0.0, 0.0, 0.0, z)
	if absf(drift) > 0.001:
		var slope := _path_x(0.0, 0.0, 1.0, z) - base_x
		if absf(slope) > 0.0001:
			spin = clampf(drift / slope, -1.0, 1.0)
	var drift_actual := _path_x(0.0, 0.0, spin, z) - base_x

	# Start position: undo the hook's drift, as far as the approach allows.
	var start_x := clampf(target.x - drift_actual, ball.min_aim_x, ball.max_aim_x)

	# Angle: x at the pin deck rises with angle, so bisect for the one that lands on target.
	var lo = ball.min_angle_deg
	var hi = ball.max_angle_deg
	var angle := 0.0
	if _path_x(start_x, lo, spin, z) >= target.x:
		angle = lo
	elif _path_x(start_x, hi, spin, z) <= target.x:
		angle = hi
	else:
		for _i in range(24):
			var mid = (lo + hi) * 0.5
			if _path_x(start_x, mid, spin, z) < target.x:
				lo = mid
			else:
				hi = mid
		angle = (lo + hi) * 0.5

	return {"x": start_x, "angle": angle, "spin": spin}

# Where the previewed path crosses depth z, for a given start x / angle / spin.
func _path_x(start_x: float, angle_deg: float, spin: float, z: float) -> float:
	var origin := Vector3(start_x, 0.0, ball.global_position.z)
	var pts: PackedVector3Array = aim_guide.compute_path(origin, angle_deg, spin)

	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		if b.z <= z:
			var dz := a.z - b.z
			var t := 0.0 if dz < 0.0001 else clampf((a.z - z) / dz, 0.0, 1.0)
			return lerpf(a.x, b.x, t)

	# The preview stops a little short of the pins: carry the last segment on.
	var a2 := pts[pts.size() - 2]
	var b2 := pts[pts.size() - 1]
	var dz2 := a2.z - b2.z
	if dz2 < 0.0001:
		return b2.x
	return lerpf(a2.x, b2.x, (a2.z - z) / dz2)
