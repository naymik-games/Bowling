class_name Scorecard
extends RefCounted

var rolls: Array[int] = []
var is_game_over: bool = false

func reset() -> void:
	rolls.clear()
	is_game_over = false

func record_roll(pins_knocked: int) -> void:
	if is_game_over:
		return
	rolls.append(clampi(pins_knocked, 0, 10))
	_recompute_game_over()

func get_current_frame() -> int:
	var frame := 1
	var idx := 0
	while frame <= 10 and idx < rolls.size():
		if frame < 10:
			if rolls[idx] == 10:
				idx += 1
				frame += 1
			else:
				if idx + 1 < rolls.size():
					idx += 2
					frame += 1
				else:
					break
		else:
			# Frame 10
			break
	return clampi(frame, 1, 10)

func get_current_roll_in_frame() -> int:
	if is_game_over:
		return 0
	var frame := 1
	var idx := 0
	while frame < 10 and idx < rolls.size():
		if rolls[idx] == 10:
			idx += 1
			frame += 1
		elif idx + 1 < rolls.size():
			idx += 2
			frame += 1
		else:
			return 2

	# Inside Frame 10: idx points to the first roll of the 10th frame
	var tenth_rolls := rolls.size() - idx
	return tenth_rolls + 1

func should_reset_pins_after_roll() -> bool:
	if is_game_over:
		return true

	var frame := 1
	var idx := 0
	while frame < 10 and idx < rolls.size():
		if rolls[idx] == 10:
			idx += 1
			frame += 1
		elif idx + 1 < rolls.size():
			idx += 2
			frame += 1
		else:
			# Just finished Roll 1 of an open frame (1..9): clear knocked pins, keep standing
			return false

	# If we finished a frame 1..9 cleanly above, all 10 pins should be up for the new frame
	if frame < 10:
		return true

	# Frame 10 pin-reset rules:
	var tenth_rolls := rolls.size() - idx
	if tenth_rolls <= 0:
		return true

	var r1: int = rolls[idx]
	if tenth_rolls == 1:
		# Reset for Roll 2 if Roll 1 was a strike; otherwise keep remaining pins
		return r1 == 10

	if tenth_rolls == 2:
		var r2: int = rolls[idx + 1]
		# Reset for Roll 3 if Roll 2 was a strike or if R1+R2 made a spare
		if r1 == 10 and r2 == 10:
			return true
		if r1 != 10 and (r1 + r2) == 10:
			return true
		return false

	return true

func get_frame_totals() -> Array[int]:
	# Returns an array of 10 ints; -1 means score not yet finalized (awaiting bonus rolls)
	var totals: Array[int] = []
	totals.resize(10)
	totals.fill(-1)

	var running := 0
	var idx := 0

	for frame in range(1, 10):
		if idx >= rolls.size():
			break

		if rolls[idx] == 10:
			# Strike: needs 2 bonus rolls after idx
			if idx + 2 < rolls.size():
				running += 10 + rolls[idx + 1] + rolls[idx + 2]
				totals[frame - 1] = running
			idx += 1
		elif idx + 1 < rolls.size():
			var frame_pins := rolls[idx] + rolls[idx + 1]
			if frame_pins == 10:
				# Spare: needs 1 bonus roll after idx + 1
				if idx + 2 < rolls.size():
					running += 10 + rolls[idx + 2]
					totals[frame - 1] = running
			else:
				running += frame_pins
				totals[frame - 1] = running
			idx += 2
		else:
			# Roll 1 of frame completed, Roll 2 not thrown yet
			break

	# Frame 10
	if idx < rolls.size():
		var r1: int = rolls[idx]
		var r2: int = rolls[idx + 1] if idx + 1 < rolls.size() else -1
		var r3: int = rolls[idx + 2] if idx + 2 < rolls.size() else -1

		var frame_10_complete := false
		if r2 != -1:
			if r1 == 10 or (r1 + r2) == 10:
				frame_10_complete = (r3 != -1)
			else:
				frame_10_complete = true

		if frame_10_complete:
			var sum_10 := r1 + maxi(r2, 0) + maxi(r3, 0)
			running += sum_10
			totals[9] = running

	return totals

func get_current_score() -> int:
	var totals := get_frame_totals()
	var latest := 0
	for t in totals:
		if t >= 0:
			latest = t
	return latest

func get_frame_roll_cells() -> Array[Array]:
	# Returns 10 arrays: Frames 1-9 have 2 Strings [r1, r2]; Frame 10 has 3 Strings [r1, r2, r3]
	var cells: Array[Array] = []
	for f in range(9):
		cells.append(["", ""])
	cells.append(["", "", ""])

	var idx := 0
	for frame in range(1, 10):
		if idx >= rolls.size():
			break
		if rolls[idx] == 10:
			# Classic scorecard style: strike goes in the right sub-box
			cells[frame - 1] = ["", "X"]
			idx += 1
		elif idx + 1 < rolls.size():
			var a := rolls[idx]
			var b := rolls[idx + 1]
			var a_str := "-" if a == 0 else str(a)
			var b_str := "/" if (a + b) == 10 else ("-" if b == 0 else str(b))
			cells[frame - 1] = [a_str, b_str]
			idx += 2
		else:
			var a := rolls[idx]
			cells[frame - 1] = ["-" if a == 0 else str(a), ""]
			idx += 1

	# Frame 10 (3 sub-boxes)
	if idx < rolls.size():
		var r1 := rolls[idx]
		cells[9][0] = "X" if r1 == 10 else ("-" if r1 == 0 else str(r1))

		if idx + 1 < rolls.size():
			var r2 := rolls[idx + 1]
			if r1 == 10:
				cells[9][1] = "X" if r2 == 10 else ("-" if r2 == 0 else str(r2))
			else:
				cells[9][1] = "/" if (r1 + r2) == 10 else ("-" if r2 == 0 else str(r2))

		if idx + 2 < rolls.size():
			var r3 := rolls[idx + 2]
			var r2_prev := rolls[idx + 1]
			if r3 == 10:
				cells[9][2] = "X"
			elif r1 == 10 and r2_prev != 10 and (r2_prev + r3) == 10:
				cells[9][2] = "/"
			else:
				cells[9][2] = "-" if r3 == 0 else str(r3)

	return cells

func get_frame_rolls_display() -> Array[String]:
	# Returns 10 compact strings like "X", "7/", "81", or "X X 9" for HUD/scorecard
	var labels: Array[String] = []
	labels.resize(10)
	labels.fill("")

	var idx := 0
	for frame in range(1, 10):
		if idx >= rolls.size():
			break
		if rolls[idx] == 10:
			labels[frame - 1] = "X"
			idx += 1
		elif idx + 1 < rolls.size():
			var a := rolls[idx]
			var b := rolls[idx + 1]
			var a_str := "-" if a == 0 else str(a)
			var b_str := "/" if (a + b) == 10 else ("-" if b == 0 else str(b))
			labels[frame - 1] = "%s %s" % [a_str, b_str]
			idx += 2
		else:
			var a := rolls[idx]
			labels[frame - 1] = "-" if a == 0 else str(a)
			idx += 1

	if idx < rolls.size():
		var parts: Array[String] = []
		var r1: int = rolls[idx]
		parts.append("X" if r1 == 10 else ("-" if r1 == 0 else str(r1)))

		if idx + 1 < rolls.size():
			var r2: int = rolls[idx + 1]
			if r1 == 10:
				parts.append("X" if r2 == 10 else ("-" if r2 == 0 else str(r2)))
			else:
				parts.append("/" if (r1 + r2) == 10 else ("-" if r2 == 0 else str(r2)))

		if idx + 2 < rolls.size():
			var r3: int = rolls[idx + 2]
			if r3 == 10:
				parts.append("X")
			elif idx + 1 < rolls.size() and rolls[idx + 1] != 10 and (rolls[idx] + rolls[idx + 1]) == 10:
				parts.append("X" if r3 == 10 else ("-" if r3 == 0 else str(r3)))
			else:
				parts.append("-" if r3 == 0 else str(r3))

		labels[9] = " ".join(parts)

	return labels

func _recompute_game_over() -> void:
	var frame := 1
	var idx := 0
	while frame < 10 and idx < rolls.size():
		if rolls[idx] == 10:
			idx += 1
			frame += 1
		elif idx + 1 < rolls.size():
			idx += 2
			frame += 1
		else:
			is_game_over = false
			return

	var tenth_rolls := rolls.size() - idx
	if tenth_rolls < 2:
		is_game_over = false
		return

	var r1: int = rolls[idx]
	var r2: int = rolls[idx + 1]
	if r1 == 10 or (r1 + r2) == 10:
		is_game_over = (tenth_rolls >= 3)
	else:
		is_game_over = true
