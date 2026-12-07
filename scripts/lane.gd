@tool
extends Node3D

# Regulation dimensions in meters (Foul line is at Z = 0, pins are toward -Z)
const LANE_WIDTH := 1.06
const LANE_THICKNESS := 0.1
const APPROACH_LENGTH := 4.57
const LANE_LENGTH := 19.16 # Foul line to back edge of pin deck

const GUTTER_WIDTH := 0.235
const GUTTER_DEPTH := 0.05
const WALL_THICKNESS := 0.05
const WALL_HEIGHT := 0.15

const HEADPIN_Z := -18.29
const PIN_SPACING := 0.3048 # 12 inches center-to-center

# Back-of-lane pit & pin-setter greybox dimensions (relative to Z = -19.16 back of lane)
const PIT_LENGTH := 2.4
const PIT_DROP := 0.22
const PIT_FLOOR_THICKNESS := 0.12
const BACK_WALL_HEIGHT := 1.55
const BACK_WALL_THICKNESS := 0.12
const PIT_SIDE_WALL_HEIGHT := 1.55

const SETTER_OVERHANG_LENGTH := 1.25
const SETTER_BOX_HEIGHT := 0.72
const SETTER_CLEARANCE_Y := 0.62 # Clearance above lane deck (Y = 0)
const SETTER_POST_THICKNESS := 0.18
const SETTER_DROP_DEPTH := 0.14
const SETTER_DROP_THICKNESS := 0.06

# Chunky wood boards (a real board is ~0.027 m; doubled so they read at phone size)
const BOARD_WIDTH := 0.053
const BOARDS_PER_TILE := 4

@export_range(0, 4) var adjacent_lane_pairs: int = 1:
	set(value):
		adjacent_lane_pairs = value
		if is_node_ready() or Engine.is_editor_hint():
			_build_lane()

@export var approach_side_margin: float = 0.6:
	set(value):
		approach_side_margin = value
		if is_node_ready() or Engine.is_editor_hint():
			_build_lane()

@export var rebuild_in_editor := false:
	set(value):
		if value:
			_build_lane()

var _c: Dictionary = {}
var _board_tex: ImageTexture

func _ready() -> void:
	_build_lane()

# ---------------------------------------------------------------------------
# Palette / material helpers
# ---------------------------------------------------------------------------

func _col(key: String) -> Color:
	return _c[key]

func _flt(key: String) -> float:
	return _c[key]

func _dim(color: Color) -> Color:
	return color.darkened(1.0 - _flt("side_dim"))

func _own(node: Node) -> void:
	if Engine.is_editor_hint():
		node.owner = get_tree().edited_scene_root

func _mat(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

# Wood: the albedo color tints a small board-stripe texture projected in world space,
# so the boards line up across the lane, approach and neighbouring lanes.
func _wood_mat(color: Color) -> StandardMaterial3D:
	var m := _mat(color, 0.38)
	m.albedo_texture = _board_tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / (BOARD_WIDTH * BOARDS_PER_TILE)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _make_board_texture() -> ImageTexture:
	var px_per_board := 8
	var width := px_per_board * BOARDS_PER_TILE
	var tones := [1.0, 0.93, 0.97, 0.89]
	var img := Image.create(width, 4, false, Image.FORMAT_RGBA8)
	for x in range(width):
		var board := floori(float(x) / float(px_per_board))
		var in_board := x % px_per_board
		var v: float = tones[board]
		if in_board == 0:
			v *= 0.85 # thin seam between boards
		for y in range(4):
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------

func _build_lane() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

	_c = AlleyPalette.get_colors()
	_board_tex = _make_board_texture()

	var gutter_center_z := -LANE_LENGTH * 0.5
	var gutter_x := (LANE_WIDTH + GUTTER_WIDTH) * 0.5
	var gutter_y := -LANE_THICKNESS * 0.5 - GUTTER_DEPTH

	var wall_x := gutter_x + (GUTTER_WIDTH + WALL_THICKNESS) * 0.5
	var wall_y := (WALL_HEIGHT * 0.5) - GUTTER_DEPTH
	var single_unit_half_width := wall_x + WALL_THICKNESS * 0.5
	var lane_pitch := single_unit_half_width * 2.0

	var rail_metallic := _flt("rail_metallic")
	var rail_mat := _mat(_col("rail"), 0.3 if rail_metallic > 0.0 else 0.7, rail_metallic)
	var gutter_mat := _mat(_col("gutter"), 0.9)

	# 1. Main Playable Lane (Z = 0.0 down to -19.16)
	_create_box_part(
		"LaneSurface",
		Vector3(LANE_WIDTH, LANE_THICKNESS, LANE_LENGTH),
		Vector3(0.0, -LANE_THICKNESS * 0.5, -LANE_LENGTH * 0.5),
		_wood_mat(_col("lane"))
	)

	# 2. Wide Main Approach Area (Z = 0.0 back to +4.57, covering side gaps without repeating)
	var total_span_half_width := single_unit_half_width + (float(adjacent_lane_pairs) * lane_pitch) + approach_side_margin
	var approach_width := total_span_half_width * 2.0
	_create_box_part(
		"ApproachSurface",
		Vector3(approach_width, LANE_THICKNESS, APPROACH_LENGTH),
		Vector3(0.0, -LANE_THICKNESS * 0.5, APPROACH_LENGTH * 0.5),
		_wood_mat(_col("approach"))
	)

	# 3. Gutters & Side Bumpers/Walls (Start at foul line Z = 0)
	for side in [-1.0, 1.0]:
		var side_name := "Left" if side < 0 else "Right"

		_create_box_part(
			side_name + "Gutter",
			Vector3(GUTTER_WIDTH, LANE_THICKNESS, LANE_LENGTH),
			Vector3(side * gutter_x, gutter_y, gutter_center_z),
			gutter_mat
		)

		_create_box_part(
			side_name + "Wall",
			Vector3(WALL_THICKNESS, WALL_HEIGHT, LANE_LENGTH),
			Vector3(side * wall_x, wall_y, gutter_center_z),
			rail_mat
		)

	# 4. Visual Foul Line Marker
	_create_box_part(
		"FoulLine",
		Vector3(LANE_WIDTH, 0.002, 0.02),
		Vector3(0.0, 0.001, 0.0),
		_mat(_col("foul_line"), 0.6),
		false
	)

	# 5. Arrows and dots (landmarks for aiming and positioning)
	_build_markings()

	# 6. Back of Lane Pit & Pin Setter Greybox
	_build_back_and_pin_setter(wall_x)

	# 7. Visual-Only Adjacent Lanes & Pin Setter Boxes (No approach repetition)
	if adjacent_lane_pairs > 0:
		_build_visual_side_lanes(lane_pitch, gutter_x, gutter_y, gutter_center_z, wall_x, wall_y)

	# 8. Generate Pin Triangle Marker3Ds
	_create_pin_markers()

func _build_markings() -> void:
	var root := Node3D.new()
	root.name = "LaneMarkings"
	add_child(root)
	_own(root)

	var mat := _mat(_col("markings"), 0.6)

	# Seven arrows in a V, tips pointing down the lane (centre arrow is furthest, ~4.9 m out).
	var arrow_mesh := PrismMesh.new()
	arrow_mesh.size = Vector3(0.075, 0.30, 0.004)
	var arrow_rot := Basis(Vector3.RIGHT, -PI * 0.5) # lay the prism flat, apex toward -Z
	var arrows: Array[Transform3D] = []
	for i in range(7):
		var off := i - 3
		var z := -(4.88 - absf(float(off)) * 0.30)
		arrows.append(Transform3D(arrow_rot, Vector3(float(off) * 0.14, 0.003, z)))
	_add_multimesh(root, "Arrows", arrow_mesh, mat, arrows)

	# Dots: a row on the lane (7 ft) and a row on the approach as a position reference.
	var dot_mesh := CylinderMesh.new()
	dot_mesh.top_radius = 0.022
	dot_mesh.bottom_radius = 0.022
	dot_mesh.height = 0.004
	dot_mesh.radial_segments = 8
	dot_mesh.rings = 1
	var dots: Array[Transform3D] = []
	for i in range(5):
		dots.append(Transform3D(Basis.IDENTITY, Vector3(float(i - 2) * 0.159, 0.003, -2.13)))
	for i in range(7):
		dots.append(Transform3D(Basis.IDENTITY, Vector3(float(i - 3) * 0.14, 0.003, 1.2)))
	_add_multimesh(root, "Dots", dot_mesh, mat, dots)

func _add_multimesh(parent: Node3D, part_name: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])

	var inst := MultiMeshInstance3D.new()
	inst.name = part_name
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	_own(inst)

func _build_visual_side_lanes(
	lane_pitch: float,
	gutter_x: float,
	gutter_y: float,
	gutter_center_z: float,
	wall_x: float,
	wall_y: float
) -> void:
	var side_root := Node3D.new()
	side_root.name = "VisualSideLanes"
	add_child(side_root)
	_own(side_root)

	var lane_back_z := -LANE_LENGTH
	var pit_back_z := lane_back_z - PIT_LENGTH
	var pit_center_z := (lane_back_z + pit_back_z) * 0.5
	var pit_span_width := (wall_x + WALL_THICKNESS * 0.5) * 2.0
	var pit_top_y := -PIT_DROP
	var pit_floor_center_y := pit_top_y - (PIT_FLOOR_THICKNESS * 0.5)

	var setter_front_z := lane_back_z + 0.35
	var setter_back_z := setter_front_z - SETTER_OVERHANG_LENGTH
	var setter_center_z := (setter_front_z + setter_back_z) * 0.5
	var setter_center_y := SETTER_CLEARANCE_Y + (SETTER_BOX_HEIGHT * 0.5)

	# Neighbouring lanes use dimmed versions so the player's lane is the clear stage.
	var rail_metallic := _flt("rail_metallic")
	var lane_mat := _wood_mat(_dim(_col("lane")))
	var gutter_mat := _mat(_dim(_col("gutter")), 0.9)
	var rail_mat := _mat(_dim(_col("rail")), 0.3 if rail_metallic > 0.0 else 0.7, rail_metallic)
	var pit_mat := _mat(_dim(_col("pit_floor")), 0.9)
	var setter_mat := _mat(_dim(_col("setter")), 0.7)
	var lip_mat := _mat(_dim(_col("setter_lip")), 0.6)

	for pair_idx in range(1, adjacent_lane_pairs + 1):
		for side in [-1.0, 1.0]:
			var offset_x = side * lane_pitch * float(pair_idx)
			var prefix := ("L%d_" % pair_idx) if side < 0.0 else ("R%d_" % pair_idx)

			# Side lane deck (Z = 0.0 down to -19.16 only)
			_create_visual_box(
				side_root,
				prefix + "LaneSurface",
				Vector3(LANE_WIDTH, LANE_THICKNESS, LANE_LENGTH),
				Vector3(offset_x, -LANE_THICKNESS * 0.5, gutter_center_z),
				lane_mat
			)

			# Gutters & side walls
			for g_side in [-1.0, 1.0]:
				var g_label := "LG_" if g_side < 0.0 else "RG_"
				_create_visual_box(
					side_root,
					prefix + g_label + "Gutter",
					Vector3(GUTTER_WIDTH, LANE_THICKNESS, LANE_LENGTH),
					Vector3(offset_x + g_side * gutter_x, gutter_y, gutter_center_z),
					gutter_mat
				)
				_create_visual_box(
					side_root,
					prefix + g_label + "Wall",
					Vector3(WALL_THICKNESS, WALL_HEIGHT, LANE_LENGTH),
					Vector3(offset_x + g_side * wall_x, wall_y, gutter_center_z),
					rail_mat
				)

			# Visual pit floor & pin-setter box
			_create_visual_box(
				side_root,
				prefix + "PitFloor",
				Vector3(pit_span_width, PIT_FLOOR_THICKNESS, PIT_LENGTH),
				Vector3(offset_x, pit_floor_center_y, pit_center_z),
				pit_mat
			)
			_create_visual_box(
				side_root,
				prefix + "PinSetterHousing",
				Vector3(LANE_WIDTH + (GUTTER_WIDTH * 2.0), SETTER_BOX_HEIGHT, SETTER_OVERHANG_LENGTH),
				Vector3(offset_x, setter_center_y, setter_center_z),
				setter_mat
			)
			_create_visual_box(
				side_root,
				prefix + "PinSetterFrontLip",
				Vector3(LANE_WIDTH, SETTER_DROP_DEPTH, SETTER_DROP_THICKNESS),
				Vector3(offset_x, SETTER_CLEARANCE_Y - (SETTER_DROP_DEPTH * 0.5), setter_front_z - (SETTER_DROP_THICKNESS * 0.5)),
				lip_mat
			)

func _create_visual_box(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	mesh_instance.position = pos

	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = mat

	mesh_instance.mesh = box_mesh
	parent.add_child(mesh_instance)
	_own(mesh_instance)

func _build_back_and_pin_setter(outer_wall_x: float) -> void:
	var lane_back_z := -LANE_LENGTH # -19.16
	var pit_back_z := lane_back_z - PIT_LENGTH
	var pit_center_z := (lane_back_z + pit_back_z) * 0.5
	var pit_span_width := (outer_wall_x + WALL_THICKNESS * 0.5) * 2.0
	var pit_top_y := -PIT_DROP
	var pit_floor_center_y := pit_top_y - (PIT_FLOOR_THICKNESS * 0.5)

	var pit_floor_mat := _mat(_col("pit_floor"), 0.9)
	var pit_wall_mat := _mat(_col("pit_wall"), 0.9)

	_create_box_part(
		"PitFloor",
		Vector3(pit_span_width, PIT_FLOOR_THICKNESS, PIT_LENGTH),
		Vector3(0.0, pit_floor_center_y, pit_center_z),
		pit_floor_mat
	)

	_create_box_part(
		"PitBackWall",
		Vector3(pit_span_width, BACK_WALL_HEIGHT, BACK_WALL_THICKNESS),
		Vector3(0.0, pit_top_y + (BACK_WALL_HEIGHT * 0.5), pit_back_z - (BACK_WALL_THICKNESS * 0.5)),
		pit_wall_mat
	)

	for side in [-1.0, 1.0]:
		var side_name := "Left" if side < 0 else "Right"
		_create_box_part(
			side_name + "PitWall",
			Vector3(WALL_THICKNESS, PIT_SIDE_WALL_HEIGHT, PIT_LENGTH + BACK_WALL_THICKNESS),
			Vector3(side * outer_wall_x, pit_top_y + (PIT_SIDE_WALL_HEIGHT * 0.5), pit_center_z - (BACK_WALL_THICKNESS * 0.5)),
			pit_wall_mat
		)

	var setter_front_z := lane_back_z + 0.35
	var setter_back_z := setter_front_z - SETTER_OVERHANG_LENGTH
	var setter_center_z := (setter_front_z + setter_back_z) * 0.5
	var setter_center_y := SETTER_CLEARANCE_Y + (SETTER_BOX_HEIGHT * 0.5)

	_create_box_part(
		"PinSetterHousing",
		Vector3(LANE_WIDTH + (GUTTER_WIDTH * 2.0), SETTER_BOX_HEIGHT, SETTER_OVERHANG_LENGTH),
		Vector3(0.0, setter_center_y, setter_center_z),
		_mat(_col("setter"), 0.7)
	)

	_create_box_part(
		"PinSetterFrontLip",
		Vector3(LANE_WIDTH, SETTER_DROP_DEPTH, SETTER_DROP_THICKNESS),
		Vector3(0.0, SETTER_CLEARANCE_Y - (SETTER_DROP_DEPTH * 0.5), setter_front_z - (SETTER_DROP_THICKNESS * 0.5)),
		_mat(_col("setter_lip"), 0.6)
	)

	var post_z := setter_back_z + (SETTER_POST_THICKNESS * 0.5)
	var post_bottom_y := pit_top_y
	var post_top_y := SETTER_CLEARANCE_Y + (SETTER_BOX_HEIGHT * 0.5)
	var post_height := post_top_y - post_bottom_y

	_create_box_part(
		"PinSetterSupportPost",
		Vector3(LANE_WIDTH, post_height, SETTER_POST_THICKNESS),
		Vector3(0.0, post_bottom_y + (post_height * 0.5), post_z),
		_mat(_col("setter_post"), 0.7)
	)

func _create_pin_markers() -> void:
	var pin_container := Node3D.new()
	pin_container.name = "PinMarkers"
	add_child(pin_container)
	_own(pin_container)

	var row_depth := PIN_SPACING * sqrt(3.0) * 0.5
	var pin_number := 1

	for row in range(4):
		var pins_in_row := row + 1
		var z_pos := HEADPIN_Z - (row * row_depth)
		var row_width := row * PIN_SPACING
		var start_x := -row_width * 0.5

		for col in range(pins_in_row):
			var marker := Marker3D.new()
			marker.name = "Pin_%02d" % pin_number
			marker.position = Vector3(start_x + (col * PIN_SPACING), 0.0, z_pos)
			marker.gizmo_extents = 0.15

			pin_container.add_child(marker)
			_own(marker)

			pin_number += 1

func _create_box_part(part_name: String, size: Vector3, pos: Vector3, mat: Material, has_collision := true) -> void:
	var body := StaticBody3D.new()
	body.name = part_name
	body.position = pos
	add_child(body)
	_own(body)

	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = mat

	mesh_instance.mesh = box_mesh
	body.add_child(mesh_instance)
	_own(mesh_instance)

	if has_collision:
		var col := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		col.shape = box_shape
		body.add_child(col)
		_own(col)
