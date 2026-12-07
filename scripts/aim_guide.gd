extends Node3D

enum Handle { NONE, HOOK }

@export var guide_length: float = 17.5
@export var segment_count: int = 18
@export var segment_thickness: float = 0.024
@export var guide_color := Color(0.15, 0.85, 1.0, 0.88)

# Should match BowlingBall's launch_speed & curve_strength for accurate aim preview
@export var preview_speed: float = 14.0
@export var preview_curve_strength: float = 4.5
@export var hook_start_z: float = -1.5
@export var hook_end_z: float = -18.0

@export_group("Look")
## Use the alley palette's guide color instead of guide_color / hook_handle_color.
@export var use_palette_colors: bool = true
## Opacity of the thin base line under the chevrons.
@export var line_alpha: float = 0.65
@export var chevron_width: float = 0.11
@export var chevron_length: float = 0.17
@export var chevron_spacing: float = 0.55
## Distance from the ball before the first chevron appears, so none sit against the ball's silhouette.
@export var chevron_start_offset: float = 0.6
## How fast the chevrons march toward the pins (m/s).
@export var chevron_speed: float = 2.5
## Chevron opacity at the far end (they fade out along the path).
@export var chevron_far_alpha: float = 0.3

@export_group("Handles")
# Handles keep a constant on-screen size regardless of camera distance
@export var handle_diameter_px: float = 46.0
@export var handle_active_scale: float = 1.35
@export var hook_handle_color := Color(1.0, 0.65, 0.15, 0.55)

# World position of the hook handle (read by main.gd for touch hit-testing)
var hook_handle_pos := Vector3.ZERO

var _segments: Array[MeshInstance3D] = []
var _segment_mesh: BoxMesh
var _hook_handle: MeshInstance3D
var _active_handle: int = Handle.NONE

var _chevrons: MultiMeshInstance3D
var _chevron_count: int = 0
var _path_pts := PackedVector3Array()
var _phase: float = 0.0

func _ready() -> void:
	if use_palette_colors:
		var palette := AlleyPalette.get_colors()
		var g: Color = palette["guide"]
		guide_color = Color(g.r, g.g, g.b, guide_color.a)
		hook_handle_color = Color(g.r, g.g, g.b, hook_handle_color.a)

	# Thin base line under the chevrons
	_segment_mesh = BoxMesh.new()
	_segment_mesh.size = Vector3(segment_thickness, 0.004, 1.0)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(guide_color.r, guide_color.g, guide_color.b, line_alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_segment_mesh.material = mat

	var count := maxi(segment_count, 2)
	for i in range(count):
		var seg := MeshInstance3D.new()
		seg.mesh = _segment_mesh
		add_child(seg)
		_segments.append(seg)

	_build_chevrons()
	_hook_handle = _make_handle(hook_handle_color)

	visible = false

# ---------------------------------------------------------------------------
# Marching chevrons
# ---------------------------------------------------------------------------

func _build_chevrons() -> void:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(chevron_width, chevron_length, 0.004)

	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.vertex_color_use_as_albedo = true
	cmat.albedo_color = Color.WHITE
	mesh.material = cmat

	_chevron_count = ceili(guide_length / maxf(chevron_spacing, 0.1)) + 1

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = _chevron_count

	_chevrons = MultiMeshInstance3D.new()
	_chevrons.multimesh = mm
	_chevrons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Transforms change every frame; keep the bounds generous so it never gets culled.
	_chevrons.custom_aabb = AABB(Vector3(-4.0, -0.5, -guide_length - 4.0), Vector3(8.0, 1.0, guide_length + 8.0))
	add_child(_chevrons)

func _update_chevrons() -> void:
	if _chevrons == null or _path_pts.size() < 2:
		return
	var mm := _chevrons.multimesh

	# Cumulative distance along the previewed path
	var cum := PackedFloat32Array([0.0])
	var total := 0.0
	for i in range(1, _path_pts.size()):
		total += _path_pts[i - 1].distance_to(_path_pts[i])
		cum.append(total)
	if total < 0.01:
		return

	var flat := Basis(Vector3.RIGHT, -PI * 0.5) # lay the prism flat, apex toward -Z
	var seg := 0
	for k in range(_chevron_count):
		var s := _phase + float(k) * chevron_spacing
		if s < chevron_start_offset or s >= total:
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			continue

		while seg < cum.size() - 2 and cum[seg + 1] < s:
			seg += 1
		var span := maxf(cum[seg + 1] - cum[seg], 0.0001)
		var f := clampf((s - cum[seg]) / span, 0.0, 1.0)
		var p := _path_pts[seg].lerp(_path_pts[seg + 1], f)
		var t := _path_pts[seg + 1] - _path_pts[seg]

		var yaw := atan2(-t.x, -t.z) # rotate -Z to face along the path
		var rot := Basis(Vector3.UP, yaw) * flat
		mm.set_instance_transform(k, Transform3D(rot, Vector3(p.x, 0.02, p.z)))

		# Fade in after the start offset, fade out toward the pins
		var alpha := lerpf(1.0, chevron_far_alpha, s / total) * clampf((s - chevron_start_offset) / 0.5, 0.0, 1.0)
		mm.set_instance_color(k, Color(guide_color.r, guide_color.g, guide_color.b, alpha))

# ---------------------------------------------------------------------------
# Handles
# ---------------------------------------------------------------------------

func _make_handle(color: Color) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 24
	sphere.rings = 12

	var outer := MeshInstance3D.new()
	outer.mesh = sphere
	outer.material_override = _handle_material(color, 5)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var core := MeshInstance3D.new()
	core.mesh = sphere
	core.scale = Vector3.ONE * 0.4
	core.material_override = _handle_material(Color(1.0, 1.0, 1.0, 0.95), 6)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outer.add_child(core)

	add_child(outer)
	return outer

func _handle_material(color: Color, priority: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	return m

func set_active_handle(handle: int) -> void:
	_active_handle = handle
	_update_handles()

func _process(delta: float) -> void:
	if not visible:
		return
	_phase = fposmod(_phase + chevron_speed * delta, maxf(chevron_spacing, 0.1))
	_update_chevrons()
	_update_handles()

func _update_handles() -> void:
	var cam := get_viewport().get_camera_3d()
	_place_handle(_hook_handle, hook_handle_pos, Handle.HOOK, cam)

func _place_handle(h: MeshInstance3D, world_pos: Vector3, id: int, cam: Camera3D) -> void:
	if h == null:
		return
	h.global_position = world_pos
	if cam == null or cam.is_position_behind(world_pos):
		h.visible = false
		return
	h.visible = true
	# Scale so the handle is ~handle_diameter_px wide on screen at any distance
	var right := cam.global_transform.basis.x
	var px_per_unit := cam.unproject_position(world_pos + right).distance_to(cam.unproject_position(world_pos))
	if px_per_unit < 0.001:
		return
	var diameter_px := handle_diameter_px
	if _active_handle == id:
		diameter_px *= handle_active_scale
	h.scale = Vector3.ONE * (diameter_px / px_per_unit)

# ---------------------------------------------------------------------------
# Path simulation (shared by drawing and by the hook solver)
# ---------------------------------------------------------------------------

# Returns segment_count + 1 points describing the previewed ball path.
func compute_path(origin: Vector3, angle_deg: float, spin_amount: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var pos := Vector3(origin.x, 0.01, origin.z)
	pts.append(pos)

	var dir := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-angle_deg)).normalized()
	var vel := dir * preview_speed

	var num_segs := maxi(segment_count, 2)
	var step_dist := guide_length / float(num_segs)
	var dt := step_dist / maxf(preview_speed, 0.1)
	var steps_sub := 4
	var sub_dt := dt / float(steps_sub)

	for i in range(num_segs):
		var next_pos := pos
		for _s in range(steps_sub):
			if absf(spin_amount) > 0.001 and pos.z < hook_start_z and pos.z > hook_end_z:
				var forward_factor := clampf(-vel.z / maxf(preview_speed, 0.1), 0.25, 1.25)
				vel.x += spin_amount * preview_curve_strength * forward_factor * sub_dt
			next_pos += vel * sub_dt
		pts.append(next_pos)
		pos = next_pos
	return pts

func _hook_index() -> int:
	return maxi(segment_count, 2) >> 1

# Spin that makes the path pass through target_x at the hook handle (middle of path).
# Lateral offset is exactly linear in spin, so two samples are enough.
func solve_spin_for_hook_x(origin: Vector3, angle_deg: float, target_x: float) -> float:
	var idx := _hook_index()
	var x0 := compute_path(origin, angle_deg, 0.0)[idx].x
	var x1 := compute_path(origin, angle_deg, 1.0)[idx].x
	var slope := x1 - x0
	if absf(slope) < 0.0001:
		return 0.0
	return clampf((target_x - x0) / slope, -1.0, 1.0)

# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func update_guide(origin: Vector3, angle_deg: float, spin_amount: float = 0.0) -> void:
	visible = true
	var pts := compute_path(origin, angle_deg, spin_amount)
	_path_pts = pts

	for i in range(_segments.size()):
		var pos := pts[i]
		var next_pos := pts[i + 1]
		var delta_vec := next_pos - pos
		var seg_len := maxf(delta_vec.length(), 0.01)
		var seg := _segments[i]

		seg.scale = Vector3(1.0, 1.0, seg_len)
		seg.global_position = pos + delta_vec * 0.5
		if delta_vec.length_squared() > 0.00001:
			seg.look_at(next_pos, Vector3.UP)
			# BoxMesh extends along local Z; look_at points -Z toward target, so rotate 180 deg around Y
			seg.rotate_object_local(Vector3.UP, PI)

	hook_handle_pos = pts[_hook_index()]
	_update_chevrons()
	_update_handles()

func hide_guide() -> void:
	_active_handle = Handle.NONE
	visible = false
