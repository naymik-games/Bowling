@tool
extends Node3D

@export var backdrop_width: float = 20.0
@export var backdrop_height: float = 16.0
@export var backdrop_thickness: float = 0.25
@export var screen_width: float = 7.5
@export var screen_height: float = 3.2
@export var screen_bottom_y: float = 2.15

## Closes off the sky above the wall with a ceiling that runs toward the camera.
@export var ceiling_enabled: bool = true
@export var ceiling_depth: float = 26.0

@export var rebuild_in_editor := false:
	set(value):
		if value:
			_build_backdrop()

const PIN_LIT_ENERGY := 1.5

var _c: Dictionary = {}

# Screen pins (index 0 = head pin, same numbering as the real pins 1..10)
var _pin_mats: Array[StandardMaterial3D] = []
var _pin_standing: Array[bool] = []
var _pin_tweens: Array = []
var _result_tween: Tween

func _ready() -> void:
	_build_backdrop()

func _col(key: String) -> Color:
	return _c[key]

func _flt(key: String) -> float:
	return _c[key]

func _mat(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _emissive_mat(color: Color, energy: float, albedo: Color = Color(-1, -1, -1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color if albedo.r < 0.0 else albedo
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func _build_backdrop() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

	_c = AlleyPalette.get_colors()
	var trim_mat := _mat(_col("trim_metal"), 0.3, _flt("trim_metallic"))

	# 1. Main wide & tall back wall filling the background view
	_create_part(
		"BackdropWall",
		Vector3(backdrop_width, backdrop_height, backdrop_thickness),
		Vector3(0.0, backdrop_height * 0.5, -backdrop_thickness * 0.5),
		_mat(_col("backdrop_wall"))
	)

	# 2. Lower ledge / scoring deck below the big display panel, with a metal cap
	var ledge_h := maxf(screen_bottom_y, 0.4)
	_create_part(
		"BackdropLedge",
		Vector3(backdrop_width, ledge_h, 0.35),
		Vector3(0.0, ledge_h * 0.5, 0.05),
		_mat(_col("backdrop_ledge"))
	)
	_create_part(
		"LedgeTrim",
		Vector3(backdrop_width, 0.06, 0.42),
		Vector3(0.0, ledge_h + 0.03, 0.08),
		trim_mat
	)

	# 3. Display screen: metal frame (top + sides, the ledge trim is the bottom) and emissive panel
	var screen_center_y := screen_bottom_y + screen_height * 0.5
	var screen_top_y := screen_bottom_y + screen_height
	var border := 0.15
	_create_part(
		"ScreenFrameTop",
		Vector3(screen_width + border * 2.0, border, 0.14),
		Vector3(0.0, screen_top_y + border * 0.5, 0.09),
		trim_mat
	)
	for side in [-1.0, 1.0]:
		_create_part(
			"ScreenFrameLeft" if side < 0.0 else "ScreenFrameRight",
			Vector3(border, screen_height + border, 0.14),
			Vector3(side * (screen_width * 0.5 + border * 0.5), screen_bottom_y + (screen_height + border) * 0.5, 0.09),
			trim_mat
		)
	_create_part(
		"BackdropScreenPanel",
		Vector3(screen_width, screen_height, 0.12),
		Vector3(0.0, screen_center_y, 0.06),
		_emissive_mat(_col("screen_base"), _flt("screen_energy"))
	)
	_build_screen_pins(screen_center_y)

	# 4. Three-band stripe above the screen
	var stripes: Array = _c["stripes"]
	var stripe_h := 0.22
	var stripe_gap := 0.06
	var stripe_y0 := screen_top_y + 0.45
	var stripe_total := float(stripes.size()) * stripe_h + float(stripes.size() - 1) * stripe_gap
	if stripe_y0 + stripe_total < backdrop_height - 0.2:
		for i in range(stripes.size()):
			var y := stripe_y0 + stripe_h * 0.5 + float(i) * (stripe_h + stripe_gap)
			_create_part(
				"Stripe%d" % i,
				Vector3(backdrop_width, stripe_h, 0.04),
				Vector3(0.0, y, 0.02),
				_mat(stripes[i], 0.8)
			)

	# 5. Ceiling with light strips, so there's no bare sky above the wall
	if ceiling_enabled:
		_build_ceiling()

# A ten-pin triangle on the screen (head pin at the bottom), like a classic scoreboard.
# Pin numbering matches the real rack: 1 = head pin, 2/3 = second row (left/right), and so on.
func _build_screen_pins(screen_center_y: float) -> void:
	_pin_mats.clear()
	_pin_standing.clear()
	_pin_tweens.clear()

	var spacing := screen_height * 0.17
	var row_h := spacing * 0.866
	var radius := spacing * 0.38
	var base_y := screen_center_y - row_h * 1.5

	var dot_mesh := CylinderMesh.new()
	dot_mesh.top_radius = radius
	dot_mesh.bottom_radius = radius
	dot_mesh.height = 0.03
	dot_mesh.radial_segments = 12
	dot_mesh.rings = 1

	var root := Node3D.new()
	root.name = "ScreenPins"
	add_child(root)
	_own(root)

	var n := 1
	for row in range(4):
		for i in range(row + 1):
			var mat := _emissive_mat(_col("screen_glow"), PIN_LIT_ENERGY)
			var dot := MeshInstance3D.new()
			dot.name = "ScreenPin_%02d" % n
			dot.mesh = dot_mesh
			dot.material_override = mat
			dot.rotation_degrees = Vector3(90.0, 0.0, 0.0) # face the camera (+Z)
			dot.position = Vector3((float(i) - float(row) * 0.5) * spacing, base_y + float(row) * row_h, 0.135)
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(dot)
			_own(dot)
			_pin_mats.append(mat)
			_pin_standing.append(true)
			_pin_tweens.append(null)
			n += 1

# ---------------------------------------------------------------------------
# Results display API (called by main.gd)
# ---------------------------------------------------------------------------

## flags[i] is true if pin i+1 is standing. Pins that go dark pop briefly, then fade;
## pins that relight fade back in. `stagger` ripples the change from the head pin up.
func set_pins_standing(flags: Array, animate: bool = true, stagger: float = 0.0) -> void:
	var k := 0
	for i in range(mini(flags.size(), _pin_mats.size())):
		var standing := bool(flags[i])
		if _pin_standing[i] != standing:
			set_pin_standing(i, standing, animate, float(k) * stagger)
			k += 1

func set_pin_standing(index: int, standing: bool, animate: bool = true, delay: float = 0.0) -> void:
	if index < 0 or index >= _pin_mats.size():
		return
	if _pin_standing[index] == standing:
		return
	_pin_standing[index] = standing

	_kill_pin_tween(index)
	var mat := _pin_mats[index]
	if not animate or not is_inside_tree():
		_apply_pin_look(mat, standing)
		return

	var tween := create_tween()
	_pin_tweens[index] = tween
	if delay > 0.0:
		tween.tween_interval(delay)
	if standing:
		tween.tween_property(mat, "emission_energy_multiplier", PIN_LIT_ENERGY, 0.25)
		tween.parallel().tween_property(mat, "albedo_color", _col("screen_glow"), 0.25)
	else:
		tween.tween_property(mat, "emission_energy_multiplier", PIN_LIT_ENERGY * 2.2, 0.07)
		tween.tween_property(mat, "emission_energy_multiplier", 0.0, 0.30)
		tween.parallel().tween_property(mat, "albedo_color", _col("screen_dim"), 0.30)

## Plays the result of a shot on the screen:
##   1. pins knocked down this shot go dark (rippling from the head pin up)
##   2. strike: every pin pulses; spare: the pins just knocked pulse
##   3. holds the result, then relights to `next_state` (the rack for the next ball / frame)
## `kind` is "strike", "spare", or "" for anything else.
func show_roll_result(after_roll: Array, kind: String, next_state: Array, hold_sec: float = 1.4) -> void:
	_kill_result_sequence()

	# Lit before this shot, dark after it = knocked down by this shot
	var knocked: Array = []
	for i in range(mini(after_roll.size(), _pin_mats.size())):
		if _pin_standing[i] and not bool(after_roll[i]):
			knocked.append(i)

	var stagger := 0.04
	set_pins_standing(after_roll, true, stagger)

	var seq := create_tween()
	_result_tween = seq
	seq.tween_interval(0.45 + stagger * float(knocked.size()))

	var pulses := 0
	var pulse_targets: Array = []
	if kind == "strike":
		pulses = 3
		for i in range(_pin_mats.size()):
			pulse_targets.append(i)
	elif kind == "spare":
		pulses = 2
		pulse_targets = knocked

	var hold := hold_sec
	if pulses > 0 and not pulse_targets.is_empty():
		seq.tween_callback(_pulse_pins.bind(pulse_targets, pulses))
		seq.tween_interval(float(pulses) * 0.30 + 0.45)
		if kind == "strike":
			hold = minf(hold_sec, 0.3) # a strike resets the rack right away
	seq.tween_interval(hold)
	seq.tween_callback(set_pins_standing.bind(next_state, true, stagger))

func _pulse_pins(indices: Array, pulses: int) -> void:
	for i in indices:
		var idx := int(i)
		if idx < 0 or idx >= _pin_mats.size():
			continue
		_kill_pin_tween(idx)
		var mat := _pin_mats[idx]
		var tween := create_tween()
		_pin_tweens[idx] = tween
		tween.tween_interval(0.04 * float(idx))
		for _p in range(pulses):
			tween.tween_property(mat, "emission_energy_multiplier", PIN_LIT_ENERGY * 2.0, 0.10)
			tween.tween_property(mat, "emission_energy_multiplier", 0.0, 0.20)

## Immediately relights all ten pins and cancels any running result sequence (new game).
func reset_pins() -> void:
	_kill_result_sequence()
	for i in range(_pin_mats.size()):
		_kill_pin_tween(i)
		_pin_standing[i] = true
		_apply_pin_look(_pin_mats[i], true)

func _kill_result_sequence() -> void:
	if _result_tween != null and _result_tween.is_valid():
		_result_tween.kill()
	_result_tween = null

func _kill_pin_tween(index: int) -> void:
	var old = _pin_tweens[index]
	if old != null and old.is_valid():
		old.kill()
	_pin_tweens[index] = null

func _apply_pin_look(mat: StandardMaterial3D, standing: bool) -> void:
	if standing:
		mat.albedo_color = _col("screen_glow")
		mat.emission_energy_multiplier = PIN_LIT_ENERGY
	else:
		mat.albedo_color = _col("screen_dim")
		mat.emission_energy_multiplier = 0.0

func _build_ceiling() -> void:
	var ceiling := _create_part(
		"Ceiling",
		Vector3(backdrop_width, 0.12, ceiling_depth),
		Vector3(0.0, backdrop_height + 0.06, ceiling_depth * 0.5),
		_mat(_col("ceiling"), 0.9)
	)
	# Never let the ceiling block the directional light's shadows.
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var light_mat := _emissive_mat(_col("ceiling_light"), _flt("ceiling_light_energy"))
	for x in [-3.0, 0.0, 3.0]:
		var strip := _create_part(
			"CeilingLight_%d" % int(x),
			Vector3(0.35, 0.03, ceiling_depth * 0.92),
			Vector3(x, backdrop_height - 0.015, ceiling_depth * 0.5),
			light_mat
		)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _own(node: Node) -> void:
	if Engine.is_editor_hint():
		node.owner = get_tree().edited_scene_root

func _create_part(part_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	mesh_instance.position = pos

	var box := BoxMesh.new()
	box.size = size
	box.material = mat

	mesh_instance.mesh = box
	add_child(mesh_instance)
	_own(mesh_instance)
	return mesh_instance
