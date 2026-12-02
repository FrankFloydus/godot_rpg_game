@tool
extends RefCounted
## Wall-backed holding cell with a stone reveal, full gate frame, and an occupied recess.

const Props := preload("res://scenes/locations/dungeon_preview/dungeon_preview_props.gd")
const MASONRY := preload("res://shared/world/materials/masonry/crypt_wall.png")
const PAVERS := preload("res://shared/world/materials/masonry/crypt_floor.png")
const LIMESTONE := preload("res://scenes/locations/training_ground/architecture/ruin_pillar/training_ruin_pillar_chisel_limestone.jpg")
const IRON := preload("res://shared/world/props/lighting/brazier/crypt_forged_brazier_hammered_iron.jpg")
const WOOD := preload("res://shared/materials/aged_wood.tres")
const OPENING_HALF_WIDTH := 0.815
const SPRING_LINE := 1.47
const INNER_RISE := 0.68
const FRONT := 0.76
const GATE_PLANE := 0.60
const BACK := -0.91
const STONE_BLOCKS := 9
const BAY_CENTERS := [-1.30, 1.30]

static var _bays: Dictionary[int, Bay] = {}
static var _surfaces: Dictionary[String, Material] = {}
static var _box_mesh := BoxMesh.new()
static var _cylinder := _make_cylinder()


class Bay:
	var channels: Dictionary[String, SurfaceTool] = {}
	var mesh: ArrayMesh
	var solids: Array[AABB] = []

	func surface(material: String) -> SurfaceTool:
		if not channels.has(material):
			var channel := SurfaceTool.new()
			channel.begin(Mesh.PRIMITIVE_TRIANGLES)
			channels[material] = channel
		return channels[material]


static func place(target: Node3D, center: Vector3, facing: Vector2i, variant: int = 0) -> Array[AABB]:
	var style := posmod(variant, 3)
	if not _bays.has(style):
		_bays[style] = _build(style)
	var bay := _bays[style]
	var model := MeshInstance3D.new()
	model.name = ["BoltedHoldingBay", "JammedHoldingBay", "BreachedHoldingBay"][style]
	var yaw := atan2(float(facing.x), float(facing.y))
	model.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	model.mesh = bay.mesh
	target.add_child(model, true)
	if style != 0:
		Props.place(model, "bone_pile", Vector3(-0.34, 0.08, -0.26), Vector2i.LEFT)
	var bounds: Array[AABB] = []
	for solid in bay.solids:
		bounds.append(model.transform * solid)
	return bounds


static func _build(style: int) -> Bay:
	var bay := Bay.new()
	_masonry(bay, style)
	_gate(bay, style)
	_cell_interior(bay, style)
	bay.mesh = ArrayMesh.new()
	for material in bay.channels:
		var channel := bay.channels[material]
		channel.index()
		channel.set_material(_material(material))
		channel.commit(bay.mesh)
	bay.channels.clear()
	return bay


static func _masonry(bay: Bay, style: int) -> void:
	var depth_center := (FRONT + BACK) * 0.5
	_box(bay, "rear", Vector3(0, 1.20, -0.82), Vector3(3.34, 2.40, 0.178), true)
	for x: float in BAY_CENTERS:
		# Thick running walls form the useful cavity depth behind the front arch ring.
		_box(bay, "rear", Vector3(x, 0.742, depth_center - 0.04), Vector3(0.96, 1.484, 1.59), true)
		_box(bay, "mortar", Vector3(x, 1.78, depth_center - 0.04), Vector3(0.96, 0.61, 1.59), true)
		_box(bay, "cut", Vector3(x, 0.078, 0.54), Vector3(1.06, 0.156, 0.64))
		var side := signf(x)
		bay.solids.append(AABB(Vector3(x - 0.548, 0, 0.45), Vector3(1.096, 1.535, 0.43)))
		var elevation := 0.153
		for index in range(4):
			var height: float = [0.335, 0.264, 0.359, 0.368][index]
			var offset := 0.028 if (index % 2 == 0) == (side > 0.0) else -0.041
			var width := 0.95 if index != 2 else 0.90
			var stone_center := Vector3(x + side * offset, elevation + height * 0.5, 0.67)
			var course := "cut" if index != 1 else "weathered"
			_block(bay, course, stone_center, Vector3(width, height - 0.013, 0.40), 0.026)
			elevation += height
		_block(bay, "cut", Vector3(x - side * 0.02, SPRING_LINE, 0.67),
			Vector3(1.06, 0.13, 0.411), 0.029)
		for index in range(3):
			var height := 1.72 + index * 0.205
			var width := 0.57 - index * 0.12
			_block(bay, "rear", Vector3(x + side * (0.07 - index * 0.08), height, 0.59),
				Vector3(width, 0.198, 0.37), 0.019)
	_box(bay, "paver", Vector3(0, 0.031, 0.06), Vector3(1.64, 0.062, 1.51), true)
	_block(bay, "cut", Vector3(0, 0.044, FRONT + 0.018), Vector3(1.72, 0.088, 0.215), 0.021)
	bay.solids.append(AABB(Vector3(-0.86, 0.0, FRONT - 0.090), Vector3(1.72, 0.087, 0.216)))

	# Individual voussoirs support the front edge. A deeper, continuous ring forms the vault behind.
	for index in range(STONE_BLOCKS):
		var a := PI * float(index) / STONE_BLOCKS
		var b := PI * float(index + 1) / STONE_BLOCKS
		var back_ring: Array[Vector2] = [_arc(a, false), _arc(b, false), _arc(b, true), _arc(a, true)]
		_panel(bay, "mortar", back_ring, -0.77, 0.46)
		var front_ring: Array[Vector2] = [
			_arc(a + 0.012, false), _arc(b - 0.012, false), _arc(b - 0.012, true), _arc(a + 0.012, true),
		]
		var front := 0.844 if index == 4 else 0.792 + 0.026 * sin(float(index) * 9.2)
		_panel(bay, "weathered" if index in [2, 6] else "cut", front_ring, 0.445, front)
	_box(bay, "rear", Vector3(0, 2.414, -0.12), Vector3(2.52, 0.122, 1.38), true)
	_block(bay, "weathered", Vector3(0, 2.465, 0.525), Vector3(2.55, 0.141, 0.54), 0.033)
	bay.solids.append(AABB(Vector3(-1.275, 2.394, 0.255), Vector3(2.55, 0.142, 0.54)))
	_box(bay, "iron", Vector3(-0.24, 0.074, 0.796), Vector3(0.49, 0.024, 0.105))
	for index in range(6):
		var slot := -0.44 + index * 0.078
		_box(bay, "soot", Vector3(slot, 0.087, 0.796), Vector3(0.031, 0.005, 0.072))
	if style == 2:
		_block(bay, "weathered", Vector3(0.435, 0.127, 0.49), Vector3(0.54, 0.254, 0.39), 0.046)


static func _arc(angle: float, outer: bool) -> Vector2:
	var radius := Vector2(1.18, 0.96) if outer else Vector2(OPENING_HALF_WIDTH, INNER_RISE)
	return Vector2(cos(angle) * radius.x, SPRING_LINE + sin(angle) * radius.y)


static func _opening_top(x: float) -> float:
	var t := clampf(x / OPENING_HALF_WIDTH, -1.0, 1.0)
	return SPRING_LINE + INNER_RISE * sqrt(1.0 - t * t)


static func _gate(bay: Bay, style: int) -> void:
	var left_turn: float = [0.0, 1.03, 0.66][style]
	_gate_leaf(bay, -1.0, left_turn, style == 2)
	_gate_leaf(bay, 1.0, -0.05 if style == 2 else 0.0, false)
	for side: float in [-1.0, 1.0]:
		var x := side * (OPENING_HALF_WIDTH + 0.029)
		for y: float in [0.41, 1.38]:
			_box(bay, "rust", Vector3(x, y, GATE_PLANE + 0.008),
				Vector3(0.053, 0.11, 0.082))
			_cylinder_piece(bay, "iron", Vector3(x, y, GATE_PLANE + 0.062), Vector3.FORWARD, 0.014, 0.014)
	if style == 0:
		_box(bay, "iron", Vector3(0.0, 0.979, GATE_PLANE + 0.041), Vector3(0.254, 0.046, 0.040))
		_lock(bay, Vector3(0.091, 0.928, GATE_PLANE + 0.070), 1.0)


static func _gate_leaf(bay: Bay, side: float, yaw: float, breached: bool) -> void:
	var origin := Vector3(side * OPENING_HALF_WIDTH, 0.115, GATE_PLANE)
	var hinge := Transform3D(Basis(Vector3.UP, yaw), origin)
	var sign_in := -side
	var length := OPENING_HALF_WIDTH - 0.025
	var edge := sign_in * length
	var top := _opening_top(0.025) - origin.y - 0.049
	_bar(bay, "iron", hinge, Vector2.ZERO, Vector2(0, SPRING_LINE - origin.y - 0.035), 0.042)
	_bar(bay, "iron", hinge, Vector2.ZERO, Vector2(edge, 0.0), 0.046)
	_bar(bay, "iron", hinge, Vector2(edge, 0), Vector2(edge, top), 0.043)
	var last := Vector2(0, SPRING_LINE - origin.y - 0.035)
	for index in range(1, 8):
		var along := sign_in * length * float(index) / 7.0
		var end := Vector2(along, _opening_top(origin.x + along) - origin.y - 0.047)
		_bar(bay, "iron", hinge, last, end, 0.042)
		last = end
	for index in range(1, 5):
		var along := sign_in * length * float(index) / 5.0
		var height := _opening_top(origin.x + along) - origin.y - 0.065
		var lower := Vector2(along, 0.018)
		if breached and index in [2, 3]:
			_bar(bay, "rust", hinge, lower, Vector2(along + sign_in * 0.038, 0.64), 0.030)
			lower = Vector2(along, 1.12)
		_bar(bay, "iron", hinge, lower, Vector2(along, height), 0.030)
	for y: float in [0.286, 0.817, 1.295]:
		_bar(bay, "rust", hinge, Vector2(0.009 * sign_in, y), Vector2(edge, y), 0.051)
		for index in [1, 3, 5]:
			var point := Vector3(edge * (float(index) - 0.58) / 5.0, y, 0.028)
			_cylinder_piece(bay, "rust", hinge * point, hinge.basis.z, 0.012, 0.018)
	if side > 0.0:
		_box(bay, "rust", hinge * Vector3(edge + side * 0.078, 0.815, 0.033),
			Vector3(0.122, 0.162, 0.021), false, hinge.basis)
	bay.solids.append(hinge * AABB(Vector3(minf(0, edge) - 0.024, -0.019, -0.055),
		Vector3(length + 0.048, top + 0.038, 0.120)))


static func _cell_interior(bay: Bay, style: int) -> void:
	var side := -1.0 if style == 1 else 1.0
	_block(bay, "rear", Vector3(0.50 * side, 0.143, -0.34), Vector3(0.61, 0.228, 0.69), 0.035)
	bay.solids.append(AABB(Vector3(0.50 * side - 0.305, 0.03, -0.685), Vector3(0.61, 0.277, 0.69)))
	for index in range(4):
		var x := 0.50 * side + (float(index) - 1.5) * 0.126
		_box(bay, "wood", Vector3(x, 0.277, -0.33), Vector3(0.109, 0.057, 0.591))
	for cuff_x: float in [-0.52, 0.42]:
		var x := cuff_x + 0.07 * side
		_box(bay, "rust", Vector3(x, 0.943, -0.702), Vector3(0.109, 0.111, 0.041))
		for index in range(5):
			var y := 0.894 - index * 0.045
			var basis := Basis(Vector3.UP, PI * 0.5 * (index % 2))
			_link(bay, Vector3(x, y, -0.66), basis, 0.029, 0.011)
		_link(bay, Vector3(x + 0.017, 0.655, -0.646), Basis(Vector3.BACK, 0.36), 0.064, 0.016)


static func _link(bay: Bay, at: Vector3, basis: Basis, radius: float, gauge: float) -> void:
	for index in range(8):
		var a := TAU * float(index) / 8.0
		var b := TAU * float(index + 1) / 8.0
		var begin := at + basis * Vector3(cos(a) * radius, sin(a) * radius * 1.13, 0)
		var finish := at + basis * Vector3(cos(b) * radius, sin(b) * radius * 1.13, 0)
		_cylinder_piece(bay, "rust", (begin + finish) * 0.5, finish - begin, gauge, begin.distance_to(finish))


static func _lock(bay: Bay, position: Vector3, scale_value: float) -> void:
	_block(bay, "iron", position, Vector3(0.120, 0.109, 0.054) * scale_value, 0.013)
	_link(bay, position + Vector3(0, 0.06, 0), Basis.IDENTITY, 0.043, 0.011)
	_box(bay, "soot", position + Vector3(0, 0, 0.029), Vector3(0.018, 0.034, 0.003))


static func _bar(bay: Bay, material: String, transform: Transform3D, first: Vector2, second: Vector2, width: float) -> void:
	var a := transform * Vector3(first.x, first.y, 0)
	var b := transform * Vector3(second.x, second.y, 0)
	var up := (b - a).normalized()
	var z := transform.basis.z
	var basis := Basis(up.cross(z).normalized(), up, z)
	_box(bay, material, (a + b) * 0.5, Vector3(width, a.distance_to(b), width * 0.94), false, basis)


static func _block(bay: Bay, material: String, center: Vector3, size: Vector3, chisel: float) -> void:
	var half := Vector2(size.x, size.y) * 0.5
	var cut := minf(chisel, minf(half.x, half.y) * 0.8)
	var profile: Array[Vector2] = [
		Vector2(-half.x + cut, -half.y), Vector2(half.x - cut, -half.y),
		Vector2(half.x, -half.y + cut), Vector2(half.x, half.y - cut),
		Vector2(half.x - cut, half.y), Vector2(-half.x + cut, half.y),
		Vector2(-half.x, half.y - cut), Vector2(-half.x, -half.y + cut),
	]
	for index in range(profile.size()):
		profile[index] += Vector2(center.x, center.y)
	_panel(bay, material, profile, center.z - size.z * 0.5, center.z + size.z * 0.5)


static func _panel(bay: Bay, material: String, profile: Array[Vector2], back: float, front: float) -> void:
	var channel := bay.surface(material)
	for index in range(1, profile.size() - 1):
		var a := profile[0]
		var b := profile[index]
		var c := profile[index + 1]
		_triangle(channel, Vector3(a.x, a.y, front), Vector3(b.x, b.y, front), Vector3(c.x, c.y, front), Vector3.BACK)
		_triangle(channel, Vector3(a.x, a.y, back), Vector3(b.x, b.y, back), Vector3(c.x, c.y, back), Vector3.FORWARD)
	var center := Vector2.ZERO
	for point in profile:
		center += point / profile.size()
	for index in profile.size():
		var p1 := profile[index]
		var p2 := profile[(index + 1) % profile.size()]
		var outward := Vector2(p2.y - p1.y, p1.x - p2.x).normalized()
		if outward.dot((p1 + p2) * 0.5 - center) < 0.0:
			outward = -outward
		var normal := Vector3(outward.x, outward.y, 0)
		var a := Vector3(p1.x, p1.y, front)
		var b := Vector3(p2.x, p2.y, front)
		var c := Vector3(p2.x, p2.y, back)
		var d := Vector3(p1.x, p1.y, back)
		_triangle(channel, a, b, c, normal)
		_triangle(channel, a, c, d, normal)


static func _triangle(channel: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	var points := [a, b, c] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b]
	for point: Vector3 in points:
		channel.set_normal(normal)
		channel.set_uv(Vector2(point.x + point.z, point.y + point.z))
		channel.add_vertex(point)


static func _box(bay: Bay, material: String, center: Vector3, size: Vector3, solid := false,
		basis := Basis.IDENTITY) -> void:
	var transform := Transform3D(basis.scaled_local(size), center)
	_primitive(bay, material, _box_mesh, transform)
	if solid:
		bay.solids.append(transform * AABB(Vector3.ONE * -0.5, Vector3.ONE))


static func _cylinder_piece(bay: Bay, material: String, center: Vector3, axis: Vector3, radius: float, height: float) -> void:
	var up := axis.normalized()
	var reference := Vector3.RIGHT if absf(up.z) > 0.9 else Vector3.BACK
	var right := up.cross(reference).normalized()
	var basis := Basis(right, up, right.cross(up)).scaled_local(Vector3(radius * 2.0, height, radius * 2.0))
	_primitive(bay, material, _cylinder, Transform3D(basis, center))


static func _primitive(bay: Bay, material: String, source: Mesh, transform: Transform3D) -> void:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normal_basis := transform.basis.inverse().transposed()
	var channel := bay.surface(material)
	for index in indices:
		var point := transform * vertices[index]
		channel.set_normal((normal_basis * normals[index]).normalized())
		channel.set_uv(uvs[index])
		channel.add_vertex(point)


static func _make_cylinder() -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = 0.5
	mesh.top_radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 7
	mesh.rings = 0
	return mesh


static func _material(key: String) -> Material:
	if key == "wood":
		return WOOD
	if _surfaces.has(key):
		return _surfaces[key]
	var material := StandardMaterial3D.new()
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.uv1_triplanar = true
	match key:
		"cut":
			material.albedo_texture = LIMESTONE
			material.albedo_color = Color("aca590")
		"weathered":
			material.albedo_texture = LIMESTONE
			material.albedo_color = Color("887e69")
		"rear":
			material.albedo_texture = MASONRY
			material.albedo_color = Color("776e5e")
			material.uv1_scale = Vector3.ONE * 0.85
		"mortar":
			material.albedo_texture = MASONRY
			material.albedo_color = Color("544d48")
		"paver":
			material.albedo_texture = PAVERS
			material.albedo_color = Color("766c57")
		"iron", "rust":
			material.albedo_texture = IRON
			material.albedo_color = Color("aaa9a0") if key == "iron" else Color("a17f61")
		_:
			material.albedo_color = Color("251d15")
	_surfaces[key] = material
	return material
