extends RigidBody3D

# Lane width is 1.06 m; keep ball center safely inside the lane edges
@export var min_aim_x: float = -0.41
@export var max_aim_x: float = 0.41
@export var min_angle_deg: float = -12.0
@export var max_angle_deg: float = 12.0
@export var launch_speed: float = 16.0

# Arcade hook tuning (-1.0 hooks left [-X], +1.0 hooks right [+X])
@export var curve_strength: float = 4.5
@export var hook_start_z: float = -1.5
@export var hook_end_z: float = -18.0
@export var spin_visual_rate: float = 18.0

@export_group("Look")
## Replaces the scene's ball mesh with a faceted, swirled low-poly ball with finger holes.
@export var apply_arcade_look: bool = true
## Used only if the scene's mesh isn't a SphereMesh (otherwise its radius is used).
@export var ball_radius: float = 0.11
@export var ball_lon_segments: int = 12
@export var ball_lat_segments: int = 7

@onready var mesh_instance: MeshInstance3D = $MeshInstance3D

var aim_x: float = 0.0
var aim_angle_deg: float = 0.0
var spin_amount: float = 0.0
var is_rolling: bool = false

var _rest_position: Vector3

func _ready() -> void:
	_rest_position = global_position
	freeze = true
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("load_settings"):
		gs.load_settings()
	if gs != null and gs.has_method("get_ball_mass_kg"):
		mass = gs.get_ball_mass_kg()
		launch_speed = gs.get_launch_speed()
		curve_strength = gs.get_curve_strength()
	if apply_arcade_look:
		_apply_arcade_look()

# keep_aim = true keeps the previous position / angle / spin (handy for spares)
func reset_to_aim(keep_aim: bool = false) -> void:
	is_rolling = false
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	rotation = Vector3.ZERO
	if mesh_instance != null:
		mesh_instance.rotation = Vector3.ZERO
	if keep_aim:
		global_position = Vector3(aim_x, _rest_position.y, _rest_position.z)
	else:
		aim_x = 0.0
		aim_angle_deg = 0.0
		spin_amount = 0.0
		global_position = _rest_position

func set_aim_x(new_x: float) -> void:
	if is_rolling:
		return
	aim_x = clampf(new_x, min_aim_x, max_aim_x)
	global_position = Vector3(aim_x, _rest_position.y, _rest_position.z)

func set_aim_angle(new_angle_deg: float) -> void:
	if is_rolling:
		return
	aim_angle_deg = clampf(new_angle_deg, min_angle_deg, max_angle_deg)

func set_aim_spin(new_spin: float) -> void:
	if is_rolling:
		return
	spin_amount = clampf(new_spin, -1.0, 1.0)

func launch() -> void:
	if is_rolling:
		return
	is_rolling = true
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

	# -Z is forward; negative Y rotation turns toward +X (right), positive turns toward -X (left)
	var dir := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-aim_angle_deg)).normalized()
	linear_velocity = dir * launch_speed

func _process(delta: float) -> void:
	if is_rolling and mesh_instance != null:
		# Visual roll + side-spin tilt so hook rotation reads clearly
		var roll_delta := (launch_speed / 0.11) * delta
		mesh_instance.rotate_x(-roll_delta)
		mesh_instance.rotate_z(-spin_amount * spin_visual_rate * delta)

func _physics_process(delta: float) -> void:
	if not is_rolling:
		return

	if absf(spin_amount) > 0.001 and absf(curve_strength) > 0.001:
		var forward_speed := maxf(-linear_velocity.z, 0.0)
		if forward_speed > 0.5 and global_position.z < hook_start_z and global_position.z > hook_end_z:
			var forward_factor := clampf(forward_speed / maxf(launch_speed, 0.1), 0.25, 1.25)
			var lateral_accel := spin_amount * curve_strength * forward_factor
			# F = m * a for RigidBody3D
			apply_central_force(Vector3(lateral_accel * mass, 0.0, 0.0))

# ---------------------------------------------------------------------------
# Look: faceted low-poly ball, marbled per face, with three finger holes
# ---------------------------------------------------------------------------

func _apply_arcade_look() -> void:
	if mesh_instance == null:
		return

	var base: Color
	var swirl: Color
	var hole_color: Color

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("get_ball_style"):
		var b_style: BallStyle = gs.get_ball_style()
		base = b_style.ball
		swirl = b_style.ball_swirl
		hole_color = b_style.ball_hole
	else:
		var colors := AlleyPalette.get_colors()
		base = colors["ball"]
		swirl = colors["ball_swirl"]
		hole_color = colors["ball_hole"]

	var radius := ball_radius
	if mesh_instance.mesh is SphereMesh:
		radius = (mesh_instance.mesh as SphereMesh).radius

	mesh_instance.mesh = _build_faceted_sphere(radius, base, swirl)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true # our colors are sRGB; without this they render washed out
	mat.roughness = 0.3
	mesh_instance.material_override = mat

	_add_finger_holes(radius, hole_color)

func _build_faceted_sphere(radius: float, base: Color, swirl: Color) -> ArrayMesh:
	var lon := maxi(ball_lon_segments, 6)
	var lat := maxi(ball_lat_segments, 4)

	var rows: Array = []
	for i in range(lat + 1):
		var theta := PI * float(i) / float(lat) # 0 = top pole, PI = bottom pole
		var row: Array[Vector3] = []
		for j in range(lon):
			var phi := TAU * float(j) / float(lon)
			row.append(Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi)) * radius)
		rows.append(row)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(lat):
		for j in range(lon):
			var j2 := (j + 1) % lon
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i][j2]
			var c: Vector3 = rows[i + 1][j]
			var d: Vector3 = rows[i + 1][j2]
			_add_flat_tri(st, a, b, c, base, swirl)
			_add_flat_tri(st, b, d, c, base, swirl)
	return st.commit()

# One flat-shaded, single-colored triangle with an outward normal.
func _add_flat_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, base: Color, swirl: Color) -> void:
	var cross := (b - a).cross(c - a)
	if cross.length_squared() < 0.0000001:
		return # degenerate triangle at a pole
	var centroid := (a + b + c) / 3.0
	if cross.dot(centroid) > 0.0:
		# Godot front faces wind clockwise as seen from outside
		var tmp := b
		b = c
		c = tmp
	var n := centroid.normalized()
	var col := _swirl_color(n, base, swirl)
	for v in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)

# One clean tilted band around the ball (big flat areas read better than a busy marble pattern).
func _swirl_color(n: Vector3, base: Color, swirl: Color) -> Color:
	var axis := Vector3(0.35, 0.9, 0.25).normalized()
	if absf(n.dot(axis)) < 0.2:
		return swirl
	return base

# Two finger holes and a thumb hole on the top-rear of the ball (facing the bowler at rest).
# They're children of the mesh, so they roll with it.
func _add_finger_holes(radius: float, color: Color) -> void:
	var hole_mesh := CylinderMesh.new()
	hole_mesh.top_radius = radius * 0.13
	hole_mesh.bottom_radius = radius * 0.13
	hole_mesh.height = radius * 0.09
	hole_mesh.radial_segments = 8
	hole_mesh.rings = 1

	var hole_mat := StandardMaterial3D.new()
	hole_mat.albedo_color = color
	hole_mat.roughness = 0.9

	var k := radius / 0.11
	var n := Vector3(0.0, 0.55, 0.83).normalized()
	var right := Vector3.RIGHT
	var up_t := n.cross(right).normalized() # "up" along the ball's surface at n
	var offsets := [Vector2(-0.024, 0.022), Vector2(0.024, 0.022), Vector2(0.0, -0.03)]

	for o in offsets:
		var dir = (n * radius + right * o.x * k + up_t * o.y * k).normalized()
		var hole := MeshInstance3D.new()
		hole.mesh = hole_mesh
		hole.material_override = hole_mat
		hole.position = dir * radius * 0.985
		hole.basis = Basis(Quaternion(Vector3.UP, dir))
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_instance.add_child(hole)
