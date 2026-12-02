@tool
extends RefCounted
## Builds reusable dark-fantasy prop meshes and conservative solid footprints in socket space.

const ASH_URN := preload("res://shared/world/props/breakables/urn/ash_urn_intact.glb")
const CLAY_JAR := preload("res://shared/world/props/breakables/pottery/clay_jar_intact.glb")
const FLOOR_VOTIVES := preload("res://shared/world/props/floor_votives/floor_votives.glb")
const BURNING_VOTIVES := preload("res://shared/world/props/floor_votives/floor_votive_cluster.tscn")
const FORGED_BRAZIER := preload("res://shared/world/props/lighting/brazier/crypt_forged_brazier.glb")
const LIMESTONE := preload("res://scenes/locations/training_ground/architecture/ruin_pillar/training_ruin_pillar_chisel_limestone.jpg")
const IRON := preload("res://shared/world/props/lighting/brazier/crypt_forged_brazier_hammered_iron.jpg")
const CLOTH := preload("res://scenes/locations/hub/architecture/ruined_vault/hub_ruined_vault_wardens_cloth.jpg")
const BONE := preload("res://shared/world/materials/room_themes/ossuary_skull_cortex.png")
const WAX := preload("res://shared/world/materials/aged_wax.png")
const COFFIN_SHAPE := [
	Vector2(-0.216, -0.84), Vector2(0.216, -0.84), Vector2(0.410, -0.43), Vector2(0.301, 0.79),
	Vector2(0.199, 0.86), Vector2(-0.199, 0.86), Vector2(-0.301, 0.79), Vector2(-0.410, -0.43),
]

static var _catalog: Dictionary[String, Design] = {}
static var _materials: Dictionary[String, StandardMaterial3D] = {}
static var _cube := BoxMesh.new()
static var _cylinder := _make_cylinder()
static var _sphere := _make_sphere()


class Design:
	var surfaces: Dictionary[String, SurfaceTool] = {}
	var mesh: ArrayMesh
	var models: Array[Dictionary] = []
	var solids: Array[AABB] = []

	func surface(material: String) -> SurfaceTool:
		if not surfaces.has(material):
			var channel := SurfaceTool.new()
			channel.begin(Mesh.PRIMITIVE_TRIANGLES)
			surfaces[material] = channel
		return surfaces[material]


static func place(target: Node3D, kind: String, at: Vector3,
		facing: Vector2i = Vector2i.DOWN) -> Array[AABB]:
	if not _catalog.has(kind):
		_catalog[kind] = _build(kind)
	var design := _catalog[kind]
	var result: Array[AABB] = []
	if design.mesh == null and design.models.is_empty():
		return result
	var prop := Node3D.new()
	prop.name = kind.to_pascal_case()
	prop.transform = Transform3D(Basis(Vector3.UP, atan2(float(facing.x), float(facing.y))), at)
	if design.mesh != null:
		var visual := MeshInstance3D.new()
		visual.mesh = design.mesh
		prop.add_child(visual)
	for placement in design.models:
		var model: Node3D = placement.scene.instantiate()
		model.transform = placement.pose * model.transform
		prop.add_child(model)
	target.add_child(prop, true)
	for raw in design.solids:
		result.append(prop.transform * raw)
	return result


static func _build(kind: String) -> Design:
	var design := Design.new()
	match kind:
		"stone_coffin", "open_coffin":
			_coffin(design, kind == "open_coffin")
		"bone_niche":
			_niche(design)
		"altar":
			_altar(design)
		"broken_column", "narrow_column":
			_column(design, kind == "broken_column")
		"rubble":
			_rubble(design)
		"bone_pile":
			_bone_pile(design)
		"urns":
			_import_model(design, ASH_URN, Vector3(-0.255, 0, 0.14), 1.06, -0.28,
				AABB(Vector3(-0.172, 0.0, -0.174), Vector3(0.351, 0.560, 0.350)))
			_import_model(design, CLAY_JAR, Vector3(0.205, 0, -0.16), 0.78, 0.43,
				AABB(Vector3(-0.212, 0.0, -0.210), Vector3(0.431, 0.499, 0.429)))
			_shard(design, Vector3(0.276, 0.007, 0.221), 0.107, 1)
			_shard(design, Vector3(0.395, 0.004, 0.176), 0.064, 2)
		"iron_brazier":
			_import_model(design, FORGED_BRAZIER, Vector3.ZERO, 0.92, 0.0,
				AABB(Vector3(-0.373, 0.0, -0.352), Vector3(0.746, 1.259, 0.703)))
		"floor_votives":
			_import_model(design, FLOOR_VOTIVES, Vector3.UP * 0.02, 1.0, 0.0)
		"grave_marker":
			_grave_marker(design)
		"wall_shackles":
			_wall_shackles(design)
		"stone_bier":
			_stone_bier(design)
		"votive_dais":
			_votive_dais(design)
		"cenotaph":
			_cenotaph(design)
		"funeral_aisle":
			_funeral_aisle(design)
		"fallen_foundation":
			_fallen_foundation(design)
	if not design.surfaces.is_empty():
		design.mesh = ArrayMesh.new()
		for material in design.surfaces:
			var channel := design.surfaces[material]
			channel.index()
			channel.set_material(_material(material))
			channel.commit(design.mesh)
	design.surfaces.clear()
	return design


static func _coffin(design: Design, open: bool) -> void:
	_loft(design, "dark_stone", COFFIN_SHAPE, [Vector2(0.0, 0.88), Vector2(0.065, 1.0), Vector2(0.125, 1.0)])
	_shifted_loft(design, "stone", COFFIN_SHAPE,
		[Vector2(0.115, 0.93), Vector2(0.24, 1.0), Vector2(0.39, 0.97)], Vector3.ZERO, not open)
	if open:
		var rim := _scale_outline(COFFIN_SHAPE, 0.97, 0.39)
		var inner := _scale_outline(COFFIN_SHAPE, 0.76, 0.39)
		_bridge(design, "cut_stone", rim, inner, Vector3.UP)
		var floor_ring := _scale_outline(COFFIN_SHAPE, 0.69, 0.263)
		_bridge(design, "dark_stone", floor_ring, inner, Vector3.ZERO, true)
		_cap(design, "soot", floor_ring, Vector3.UP)
		_bone_row(design, Vector3(0.02, 0.268, 0.03))
		_skull(design, Vector3(-0.015, 0.33, -0.43), 1.0)
	else:
		_loft(design, "cut_stone", COFFIN_SHAPE, [
			Vector2(0.39, 0.99), Vector2(0.443, 1.0), Vector2(0.508, 0.83), Vector2(0.535, 0.57),
		])
		_box(design, "dark_stone", Vector3(0.0, 0.543, 0.03), Vector3(0.06, 0.02, 0.71))
		for z in [-0.49, 0.49]:
			_box(design, "iron", Vector3(0, 0.517, z), Vector3(0.441, 0.026, 0.058))
			for x in [-0.159, 0.159]:
				_box(design, "rust", Vector3(x, 0.535, z), Vector3(0.025, 0.016, 0.025))
		_diamond(design, "iron", Vector3(0.0, 0.557, -0.053), 0.148, true)
	for side in [-1.0, 1.0]:
		for z in [-0.30, 0.31]:
			var x: float = side * 0.334
			_link(design, Vector3(x, 0.268, z), 0.062, 0.029, Vector3.RIGHT, "iron")
	_solid(design, Vector3(0, 0.264 if not open else 0.195, 0.01),
		Vector3(0.82, 0.528 if not open else 0.39, 1.72))


static func _stone_bier(design: Design) -> void:
	var edge := PackedVector2Array([
		Vector2(-1.57, -0.39), Vector2(-1.28, -0.72), Vector2(1.18, -0.78),
		Vector2(1.58, -0.47), Vector2(1.58, 0.44), Vector2(1.34, 0.73),
		Vector2(-1.14, 0.77), Vector2(-1.59, 0.46),
	])
	_loft(design, "dark_stone", edge, [Vector2(0.0, 0.92), Vector2(0.038, 1.0), Vector2(0.11, 0.97)])
	for position: Vector3 in [Vector3(-0.89, 0.109, -0.01), Vector3(0.86, 0.109, 0.04)]:
		_shifted_loft(design, "stone", _beveled_rectangle(0.45, 0.58, 0.13),
			[Vector2(0.0, 1.0), Vector2(0.115, 0.89)], position)
	_loft(design, "cut_stone", edge, [Vector2(0.21, 0.82), Vector2(0.236, 0.87), Vector2(0.288, 0.84)])
	_solid(design, Vector3(0.0, 0.055, 0.0), Vector3(3.17, 0.11, 1.55))
	_solid(design, Vector3(-0.05, 0.18, 0.0), Vector3(2.75, 0.216, 1.34))
	_set_stone_feature(design, "open_coffin", Transform3D(Basis(Vector3.UP, 1.63), Vector3(-0.14, 0.286, -0.08)))
	_shard(design, Vector3(1.01, 0.284, -0.26), 0.23, 1)
	_skull(design, Vector3(0.88, 0.37, 0.17), 0.94)
	_bone_row(design, Vector3(0.96, 0.305, 0.24), 0.86)
	for at: Vector3 in [Vector3(-1.13, 0.286, 0.29), Vector3(-0.99, 0.286, 0.41), Vector3(-0.89, 0.286, 0.30)]:
		_candle(design, at, 0.11 + absf(at.x + 1.04) * 0.40)


static func _votive_dais(design: Design) -> void:
	var edge := PackedVector2Array([
		Vector2(-1.56, -0.34), Vector2(-1.19, -0.69), Vector2(1.19, -0.74),
		Vector2(1.52, -0.39), Vector2(1.59, 0.27), Vector2(1.24, 0.69),
		Vector2(0.61, 0.79), Vector2(-0.66, 0.77), Vector2(-1.33, 0.61),
	])
	_loft(design, "dark_stone", edge, [Vector2(0.0, 0.96), Vector2(0.044, 1.0), Vector2(0.088, 0.98)])
	_loft(design, "stone", edge, [Vector2(0.088, 0.90), Vector2(0.123, 0.94), Vector2(0.187, 0.92)])
	_solid(design, Vector3(0.02, 0.044, 0.02), Vector3(3.16, 0.088, 1.53))
	_solid(design, Vector3(0.02, 0.1375, 0.02), Vector3(2.98, 0.099, 1.44))
	_set_stone_feature(design, "altar", Transform3D(Basis(Vector3.UP, -0.12), Vector3(-0.03, 0.184, -0.19)))
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 0.96, 0.185, 0.07 - side * 0.14)
		_shifted_loft(design, "rust", _circle(0.24, 10),
			[Vector2(0.0, 0.84), Vector2(0.026, 1.0), Vector2(0.05, 0.98)], at)
		for index in 4:
			var offset := Vector3(-0.14 + 0.083 * index, 0.05, sin(index * 2.1 + side) * 0.115)
			_candle(design, at + offset, 0.103 + 0.036 * posmod(index + int(side), 4))
	_diamond(design, "iron", Vector3(0.01, 0.190, 0.47), 0.17, true)


static func _cenotaph(design: Design) -> void:
	var tread := _beveled_rectangle(1.67, 0.81, 0.18)
	var plinth := _beveled_rectangle(1.48, 0.66, 0.16)
	_loft(design, "dark_stone", tread, [Vector2(0, 1.0), Vector2(0.09, 1.0), Vector2(0.135, 0.97)])
	_loft(design, "stone", plinth, [Vector2(0.13, 1.0), Vector2(0.27, 0.94), Vector2(0.345, 1.0)])
	_loft(design, "cut_stone", plinth, [Vector2(0.337, 1.0), Vector2(0.372, 0.96)])
	_solid(design, Vector3(0, 0.0675, 0), Vector3(3.34, 0.135, 1.62))
	_solid(design, Vector3(0, 0.251, 0), Vector3(2.96, 0.242, 1.32))
	var casket := Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 1.26), Vector3(0.0, 0.37, -0.095))
	_set_stone_feature(design, "stone_coffin", casket)

	# A pointed iron canopy frames the casket from either entrance to the court.
	var contour := _pointed_arch(1.18, 1.41, 2.23)
	for depth: float in [-0.44, 0.36]:
		for index in range(3, contour.size() - 4):
			var begin := Vector3(contour[index].x, contour[index].y, depth)
			var end := Vector3(contour[index + 1].x, contour[index + 1].y, depth)
			_rod(design, "iron", begin, end, 0.038)
			_ellipsoid(design, "rust", begin, Vector3.ONE * 0.092)
		for side: float in [-1.0, 1.0]:
			var foot := Vector3(side * 1.18, 0.372, depth)
			var spring := Vector3(side * 1.18, 1.45, depth)
			_shifted_loft(design, "iron", _beveled_rectangle(0.102, 0.102, 0.023),
				[Vector2(0, 1.0), Vector2(0.055, 0.90), Vector2(0.14, 0.51)], foot)
			_rod(design, "iron", foot + Vector3.UP * 0.115, spring, 0.038)
			_shifted_loft(design, "rust", _circle(0.064, 8), [Vector2(0, 0.82), Vector2(0.037, 1.0),
				Vector2(0.063, 0.85)], spring - Vector3.UP * 0.09)
			_shifted_loft(design, "iron", _circle(0.10, 4), [Vector2(0, 0.63), Vector2(0.115, 0.75),
				Vector2(0.24, 0.06)], spring)
		_shifted_loft(design, "rust", _circle(0.11, 4), [Vector2(0, 0.60), Vector2(0.12, 0.72),
			Vector2(0.25, 0.06)], Vector3(0, 2.16, depth))
		_link(design, Vector3(0, 2.02, depth), 0.128, 0.016, Vector3.BACK, "rust")
		_diamond(design, "iron", Vector3(0, 2.018, depth + 0.016), 0.09)
	_rod(design, "iron", Vector3(0, 2.23, -0.44), Vector3(0, 2.23, 0.36), 0.037)
	for side: float in [-1.0, 1.0]:
		var end := Vector3(side * 1.18, 1.405, -0.44)
		_rod(design, "iron", end, end + Vector3.BACK * 0.80, 0.027)

	# Frayed cloth hangs at the back and leaves the stone lid in view.
	_cenotaph_cloth(design, -0.68, 1.80, 0.48, 0.31, -0.455)
	_cenotaph_cloth(design, 0.58, 1.88, 0.83, 0.29, -0.447)
	for x: float in [-1.12, 1.14]:
		_import_model(design, BURNING_VOTIVES, Vector3(x, 0.37, 0.53), 0.77, x * 0.55)
	for x: float in [-0.76, -0.60, 0.60, 0.76]:
		_diamond(design, "soot", Vector3(x, 0.24, 0.635), 0.043)
	_solid(design, Vector3(0, 1.405, -0.04), Vector3(2.56, 2.08, 1.01))


static func _cenotaph_cloth(design: Design, x: float, top: float, bottom: float, half_width: float, depth: float) -> void:
	_rod(design, "iron", Vector3(x - half_width, top + 0.018, depth),
		Vector3(x + half_width, top + 0.018, depth), 0.017)
	_rod(design, "iron", Vector3(x, top + 0.018, depth), Vector3(x, 1.97, -0.44), 0.014)
	var hems := [0.10, -0.02, 0.17, 0.03, 0.19, 0.02, 0.13]
	var previous_top := Vector3.ZERO
	var previous_middle := Vector3.ZERO
	var previous_hem := Vector3.ZERO
	for index in hems.size():
		var across := lerpf(-half_width, half_width, float(index) / float(hems.size() - 1))
		var fold := cos(float(index) * 2.48)
		var upper := Vector3(x + across * 0.93, top - absf(across) * 0.29, depth + fold * 0.042)
		var middle := Vector3(x + across, lerpf(bottom, top, 0.54), depth + fold * 0.066 + 0.033)
		var hem := Vector3(x + across * 0.96, bottom + float(hems[index]), depth + fold * 0.05)
		if index > 0:
			_quad(design, "mourning_cloth", previous_top, upper, middle, previous_middle, Vector3.BACK)
			_quad(design, "mourning_cloth", previous_middle, middle, hem, previous_hem, Vector3.BACK)
		previous_top = upper
		previous_middle = middle
		previous_hem = hem


static func _funeral_aisle(design: Design) -> void:
	var pavement := _beveled_rectangle(0.72, 0.994, 0.045)
	_loft(design, "dark_stone", pavement, [Vector2(0.002, 1.0), Vector2(0.014, 1.0)])
	for x: float in [-0.60, 0.60]:
		_box(design, "cut_stone", Vector3(x, 0.014, 0), Vector3(0.072, 0.010, 1.98))
	for z: float in [-0.72, -0.24, 0.25, 0.74]:
		_box(design, "stone", Vector3(0.0, 0.014, z), Vector3(1.04, 0.010, 0.452))
	_diamond(design, "soot", Vector3(0.0, 0.021, 0.25), 0.145, true)


static func _fallen_foundation(design: Design) -> void:
	for index in 5:
		var length: float = [0.57, 0.66, 0.69, 0.59, 0.54][index]
		var offset_z: float = [-0.04, 0.08, -0.17, -0.07, 0.07][index]
		var elevation: float = [0.31, 0.36, 0.51, 0.30, 0.22][index]
		var center := Vector3((index - 2) * 0.61, 0.0, offset_z)
		var edge := _beveled_rectangle(length * 0.5, 0.36 - 0.026 * index, 0.11)
		for point_index in edge.size():
			edge[point_index] = edge[point_index].rotated(float(index - 2) * 0.084)
		_shifted_loft(design, "dark_stone", edge,
			[Vector2(0.0, 1.04), Vector2(0.065, 1.0), Vector2(0.113, 0.92)], center)
		var upper := _scale_outline(edge, 0.79, elevation, center)
		for point_index in upper.size():
			upper[point_index].y += [0.01, -0.035, 0.028, -0.046, -0.015][(point_index + index) % 5]
		_bridge(design, "stone", _scale_outline(edge, 0.93, 0.11, center), upper)
		_cap(design, "cut_stone", upper, Vector3.UP)
		var bound := AABB(Vector3(center.x, 0.0, center.z), Vector3.ZERO)
		for point: Vector2 in edge:
			bound = bound.expand(center + Vector3(point.x, 0.0, point.y) * 1.04)
		for point in upper:
			bound = bound.expand(point)
		design.solids.append(bound)
	_shard(design, Vector3(-1.24, 0.005, 0.53), 0.28, 2, true)
	_shard(design, Vector3(-0.67, 0.005, 0.46), 0.31, 1, true)
	_shard(design, Vector3(0.03, 0.005, 0.49), 0.31, 0, true)
	_shard(design, Vector3(0.53, 0.004, 0.63), 0.20, 4)
	_shard(design, Vector3(1.12, 0.007, -0.44), 0.31, 2, true)
	_shard(design, Vector3(1.38, 0.006, 0.51), 0.22, 5)
	_bone_row(design, Vector3(-0.31, 0.025, -0.50), 0.9)


static func _set_stone_feature(design: Design, kind: String, pose: Transform3D) -> void:
	if not _catalog.has(kind):
		_catalog[kind] = _build(kind)
	var centerpiece := _catalog[kind]
	for surface_index in centerpiece.mesh.get_surface_count():
		var material := centerpiece.mesh.surface_get_material(surface_index)
		var key: String = _materials.find_key(material)
		_append_primitive(design, key, centerpiece.mesh, pose, surface_index)
	for bounds: AABB in centerpiece.solids:
		design.solids.append(pose * bounds)


static func _niche(design: Design) -> void:
	var contour := _pointed_arch(0.55, 1.12, 1.76)
	var inner := _pointed_arch(0.38, 1.07, 1.49)
	_panel(design, "soot", inner, -0.162)
	for index in range(contour.size() - 1):
		var contour_next: Vector2 = contour[index + 1]
		var key: Vector2 = contour[index]
		var inner_key: Vector2 = inner[index]
		var inner_next: Vector2 = inner[index + 1]
		var face := [key.lerp(contour_next, 0.017), contour_next.lerp(key, 0.017),
			inner_next.lerp(inner_key, 0.017), inner_key.lerp(inner_next, 0.017)]
		_raise_stone(design, face, -0.217, 0.222, "cut_stone" if index % 3 == 0 else "stone")
	_box(design, "dark_stone", Vector3(0, 0.088, 0), Vector3(1.13, 0.176, 0.478))
	_box(design, "cut_stone", Vector3(0, 0.41, 0.045), Vector3(0.80, 0.108, 0.403))
	_box(design, "cut_stone", Vector3(0, 0.86, 0.042), Vector3(0.79, 0.097, 0.388))
	_skull(design, Vector3(-0.15, 0.548, 0.097), 0.95)
	_skull(design, Vector3(0.14, 0.995, 0.104), 0.93)
	_bone_row(design, Vector3(0.11, 0.458, 0.102), 0.52)
	_bone_row(design, Vector3(-0.114, 0.91, 0.1), 0.5)
	_solid(design, Vector3(0, 0.862, 0), Vector3(1.13, 1.724, 0.478))


static func _altar(design: Design) -> void:
	var base := _beveled_rectangle(0.62, 0.35, 0.095)
	_loft(design, "dark_stone", base, [Vector2(0, 0.88), Vector2(0.059, 1), Vector2(0.125, 0.95)])
	for x in [-0.266, 0.266]:
		_shifted_loft(design, "stone", _beveled_rectangle(0.145, 0.22, 0.048),
			[Vector2(0.101, 1.15), Vector2(0.219, 1.01), Vector2(0.56, 0.82), Vector2(0.791, 1.20)],
			Vector3(x, 0, 0))
		_diamond(design, "iron", Vector3(x, 0.366, 0.201), 0.064)
	_loft(design, "cut_stone", _beveled_rectangle(0.671, 0.372, 0.116),
		[Vector2(0.700, 0.81), Vector2(0.765, 1.00), Vector2(0.855, 1.0), Vector2(0.891, 0.91)])
	_loft(design, "rust", _circle(0.146, 10), [Vector2(0.885, 0.66), Vector2(0.936, 1.0)])
	_skull(design, Vector3(0.014, 0.992, -0.012), 1.06)
	_candle(design, Vector3(-0.504, 0.887, -0.13), 0.14)
	_candle(design, Vector3(-0.442, 0.89, 0.082), 0.102)
	_candle(design, Vector3(0.48, 0.888, -0.055), 0.194)
	_solid(design, Vector3(0, 0.444, 0), Vector3(1.33, 0.89, 0.754))


static func _column(design: Design, broken: bool) -> void:
	var collar := _circle(0.311, 8)
	_loft(design, "dark_stone", collar, [Vector2(0, 1.0), Vector2(0.132, 1.01), Vector2(0.221, 0.81)])
	_loft(design, "cut_stone", collar, [Vector2(0.202, 0.88), Vector2(0.261, 0.92), Vector2(0.295, 0.71)])
	var shaft := _circle(0.225, 12)
	for index in range(1, shaft.size(), 2):
		shaft[index] *= 0.87
	if broken:
		var top := _scale_outline(shaft, 0.87, 0.80)
		for index in top.size():
			top[index].y += [0.106, -0.07, -0.018, 0.085, -0.092][index % 5] + top[index].x * 0.63
		_bridge(design, "stone", _scale_outline(shaft, 1.0, 0.27), top)
		_cap(design, "cut_stone", top, Vector3.UP)
		_shard(design, Vector3(0.35, 0.008, 0.23), 0.136, 0)
		_shard(design, Vector3(-0.29, 0.012, 0.31), 0.24, 1)
		_shard(design, Vector3(-0.44, 0.006, -0.20), 0.172, 2)
		_solid(design, Vector3(0, 0.48, 0), Vector3(0.54, 0.96, 0.56))
	else:
		_loft(design, "stone", shaft, [Vector2(0.27, 1.0), Vector2(1.13, 0.99), Vector2(2.12, 0.81)])
		_loft(design, "cut_stone", collar, [Vector2(2.104, 0.58), Vector2(2.174, 0.69), Vector2(2.268, 0.94),
			Vector2(2.335, 0.95), Vector2(2.383, 0.81)])
		_solid(design, Vector3(0, 1.19, 0), Vector3(0.625, 2.38, 0.626))


static func _rubble(design: Design) -> void:
	_shard(design, Vector3(-0.151, 0.014, 0.033), 0.312, 1)
	_shard(design, Vector3(0.242, 0.009, -0.069), 0.272, 2)
	_shard(design, Vector3(0.04, 0.013, 0.287), 0.193, 3)
	_shard(design, Vector3(0.389, 0.009, 0.223), 0.087, 5)
	_shard(design, Vector3(-0.401, 0.01, 0.38), 0.103, 4)
	_shard(design, Vector3(-0.397, 0.007, -0.216), 0.127, 0)


static func _bone_pile(design: Design) -> void:
	_bone_row(design, Vector3(0.08, 0.032, 0.03))
	_bone_row(design, Vector3(-0.226, 0.037, -0.091), 0.75)
	_skull(design, Vector3(-0.032, 0.098, 0.057), 1.05)
	_skull(design, Vector3(0.23, 0.106, -0.124), 0.85)
	_shard(design, Vector3(-0.248, 0.012, 0.276), 0.12, 2)


static func _grave_marker(design: Design) -> void:
	var face := _pointed_arch(0.282, 0.52, 0.814)
	_raise_stone(design, face, -0.113, 0.049, "stone")
	_loft(design, "dark_stone", _beveled_rectangle(0.39, 0.21, 0.057),
		[Vector2(0, 0.90), Vector2(0.09, 1.0), Vector2(0.142, 0.86)])
	_diamond(design, "cut_stone", Vector3(0.0, 0.59, 0.055), 0.104)
	_diamond(design, "soot", Vector3(0.0, 0.59, 0.061), 0.061)
	for y in [0.29, 0.364, 0.438]:
		_box(design, "soot", Vector3(0, y, 0.052), Vector3(0.224, 0.018, 0.012))
	_candle(design, Vector3(0.287, 0, 0.167), 0.119)
	_candle(design, Vector3(0.18, 0, 0.302), 0.182)
	_solid(design, Vector3(0, 0.073, 0), Vector3(0.78, 0.146, 0.42))
	_solid(design, Vector3(0, 0.458, -0.028), Vector3(0.558, 0.710, 0.164))


static func _skull(design: Design, at: Vector3, scale_value: float) -> void:
	_ellipsoid(design, "bone", at, Vector3(0.169, 0.153, 0.177) * scale_value)
	_ellipsoid(design, "bone", at + Vector3(0, -0.054, 0.037) * scale_value,
		Vector3(0.128, 0.080, 0.118) * scale_value)
	for x in [-0.037, 0.037]:
		_ellipsoid(design, "soot", at + Vector3(x, -0.008, 0.071) * scale_value,
			Vector3(0.056, 0.05, 0.044) * scale_value)
		_ellipsoid(design, "bone", at + Vector3(x * 1.46, -0.032, 0.061) * scale_value,
			Vector3(0.058, 0.038, 0.042) * scale_value)
	_ellipsoid(design, "soot", at + Vector3(0, -0.038, 0.088) * scale_value,
		Vector3(0.026, 0.033, 0.017) * scale_value)
	for tooth in range(-2, 3):
		_box(design, "bone", at + Vector3(tooth * 0.015, -0.068, 0.088) * scale_value,
			Vector3(0.012, 0.022, 0.010) * scale_value)


static func _bone_row(design: Design, at: Vector3, size := 1.0) -> void:
	for i in 4:
		var a := at + Vector3(-0.16 + 0.022 * i, 0.0, -0.11 + i * 0.061) * size
		var b := at + Vector3(0.11 - 0.033 * i, 0.008 + i * 0.012, 0.08 - 0.04 * i) * size
		_rod(design, "bone", a, b, 0.016 * size)
		for end in [a, b]:
			_ellipsoid(design, "bone", end, Vector3(0.054, 0.043, 0.046) * size)


static func _candle(design: Design, at: Vector3, height: float) -> void:
	var radius := 0.028
	_shifted_loft(design, "wax", _circle(radius, 7),
		[Vector2(0, 1.34), Vector2(0.031, 0.96), Vector2(height - 0.022, 0.81), Vector2(height, 0.71)], at)
	_rod(design, "soot", at + Vector3.UP * height, at + Vector3.UP * (height + 0.018), 0.005)


static func _shard(design: Design, origin: Vector3, size: float, turn: int, solid := false) -> void:
	var outline := PackedVector2Array([
		Vector2(0.88, 0.10), Vector2(0.39, 0.72), Vector2(-0.57, 0.64),
		Vector2(-0.75, -0.06), Vector2(-0.18, -0.73), Vector2(0.42, -0.56),
	])
	for i in outline.size():
		outline[i] = outline[i].rotated(float(turn) * 1.21) * size
	var foot := _scale_outline(outline, 0.89, 0.0, origin)
	var shoulder := _scale_outline(outline, 1.04, size * 0.26, origin)
	var top := _scale_outline(outline, 0.72, size * 0.67, origin)
	for i in top.size():
		top[i].y += size * [0.07, -0.16, 0.11, -0.21, 0.06, -0.02][(i + turn) % 6]
	_bridge(design, "dark_stone", foot, shoulder)
	_bridge(design, "stone", shoulder, top)
	_cap(design, "cut_stone", top, Vector3.UP)
	if solid:
		var bounds := AABB(foot[0], Vector3.ZERO)
		for ring: PackedVector3Array in [foot, shoulder, top]:
			for point in ring:
				bounds = bounds.expand(point)
		design.solids.append(bounds)


static func _pointed_arch(width: float, spring: float, apex: float) -> PackedVector2Array:
	var height := apex - spring
	return PackedVector2Array([
		Vector2(-width, 0), Vector2(-width, spring * 0.29), Vector2(-width, spring * 0.65),
		Vector2(-width, spring), Vector2(-width * 0.83, spring + height * 0.39),
		Vector2(-width * 0.43, spring + height * 0.76), Vector2(0.0, apex),
		Vector2(width * 0.43, spring + height * 0.76), Vector2(width * 0.83, spring + height * 0.39),
		Vector2(width, spring), Vector2(width, spring * 0.65), Vector2(width, spring * 0.29),
		Vector2(width, 0),
	])


static func _diamond(design: Design, material: String, at: Vector3, radius: float, face_up := false) -> void:
	var slant := Vector3.FORWARD if face_up else Vector3.UP
	var normal := Vector3.UP if face_up else Vector3.BACK
	var x := Vector3.RIGHT * radius * 0.67
	var y := slant * radius
	_triangle(design, material, at - y, at + x, at + y, normal)
	_triangle(design, material, at - y, at + y, at - x, normal)


static func _wall_shackles(design: Design) -> void:
	for slot in [-1.0, 1.0]:
		var x: float = slot * 0.34
		var height: float = 1.20 + slot * 0.09
		var plate := Vector3(x, height, -0.143)
		_box(design, "iron", plate, Vector3(0.18, 0.26, 0.105))
		for dy in [-0.084, 0.084]:
			_ellipsoid(design, "rust", plate + Vector3(0.0, dy, 0.058), Vector3(0.044, 0.044, 0.035))
		for index in 5:
			var center := Vector3(x + slot * float(index) * 0.026, height - float(index) * 0.082, -0.069)
			_link(design, center, 0.054, 0.011, Vector3.BACK if index % 2 == 0 else Vector3.RIGHT, "iron")
			if index == 4:
				_link(design, center - Vector3.UP * 0.078 + Vector3.BACK * 0.024, 0.084, 0.015, Vector3.BACK, "rust")
	# Thin wall hardware stays outside the walkable floor envelope.
	_solid(design, Vector3(0.0, 1.03, -0.105), Vector3(1.14, 0.82, 0.18))


static func _link(design: Design, center: Vector3, radius: float, gauge: float,
		normal: Vector3, material: String) -> void:
	var side := normal.cross(Vector3.UP)
	var first := center + side * radius
	var previous := first
	for index in range(1, 9):
		var angle := float(index) * TAU / 8.0
		var point := center + radius * (side * cos(angle) + Vector3.UP * sin(angle))
		if index == 8:
			point = first
		_rod(design, material, previous, point, gauge)
		previous = point


static func _panel(design: Design, material: String, outline: PackedVector2Array, depth: float) -> void:
	var face := _xy_face(outline, depth)
	_cap(design, material, face, Vector3.BACK)


static func _raise_stone(design: Design, outline: PackedVector2Array, rear: float, front: float,
		material: String) -> void:
	var back_face := _xy_face(outline, rear)
	var front_face := _xy_face(outline, front)
	var center := _average(front_face)
	for index in front_face.size():
		var next := (index + 1) % front_face.size()
		var side := (front_face[index] + front_face[next]) * 0.5 - center
		_quad(design, material, back_face[index], back_face[next], front_face[next], front_face[index], side)
	_cap(design, material, back_face, Vector3.FORWARD)
	_cap(design, material, front_face, Vector3.BACK)


static func _xy_face(outline: PackedVector2Array, depth: float) -> PackedVector3Array:
	var face := PackedVector3Array()
	for point in outline:
		face.append(Vector3(point.x, point.y, depth))
	return face


static func _loft(design: Design, material: String, outline: PackedVector2Array, profile: Array) -> void:
	_shifted_loft(design, material, outline, profile, Vector3.ZERO)


static func _shifted_loft(design: Design, material: String, outline: PackedVector2Array, profile: Array,
		offset: Vector3, cap_top := true) -> void:
	var first: Vector2 = profile[0]
	var previous := _scale_outline(outline, first.y, first.x, offset)
	_cap(design, material, previous, Vector3.DOWN)
	for level: Vector2 in profile.slice(1):
		var ring := _scale_outline(outline, level.y, level.x, offset)
		_bridge(design, material, previous, ring)
		previous = ring
	if cap_top:
		_cap(design, material, previous, Vector3.UP)


static func _scale_outline(outline: PackedVector2Array, size: float, y: float,
		offset := Vector3.ZERO) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for point in outline:
		ring.append(offset + Vector3(point.x * size, y, point.y * size))
	return ring


static func _circle(radius: float, segments: int) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for index in segments:
		var angle := float(index) * TAU / float(segments)
		outline.append(Vector2(cos(angle), sin(angle)) * radius)
	return outline


static func _beveled_rectangle(x: float, y: float, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-x + cut, -y), Vector2(x - cut, -y), Vector2(x, -y + cut), Vector2(x, y - cut),
		Vector2(x - cut, y), Vector2(-x + cut, y), Vector2(-x, y - cut), Vector2(-x, -y + cut),
	])


static func _bridge(design: Design, material: String, first: PackedVector3Array, second: PackedVector3Array,
		facing := Vector3.ZERO, inward := false) -> void:
	var center := _average(first)
	for index in first.size():
		var next := (index + 1) % first.size()
		var outside := facing
		if outside == Vector3.ZERO:
			outside = (first[index] + first[next]) * 0.5 - center
			outside.y = 0.0
			if inward:
				outside = -outside
		_quad(design, material, first[index], first[next], second[next], second[index], outside)


static func _average(points: PackedVector3Array) -> Vector3:
	var center := Vector3.ZERO
	for point in points:
		center += point
	return center / float(points.size())


static func _cap(design: Design, material: String, points: PackedVector3Array, facing: Vector3) -> void:
	var center := _average(points)
	for index in points.size():
		_triangle(design, material, center, points[index], points[(index + 1) % points.size()], facing)


static func _quad(design: Design, material: String, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3, facing: Vector3) -> void:
	_triangle(design, material, a, b, c, facing)
	_triangle(design, material, a, c, d, facing)


static func _triangle(design: Design, material: String, a: Vector3, b: Vector3, c: Vector3,
		facing: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal == Vector3.ZERO:
		return
	if normal.dot(facing) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	var channel := design.surface(material)
	for point in [a, b, c]:
		channel.set_normal(normal)
		channel.set_uv(Vector2(point.x, point.y + point.z))
		channel.add_vertex(point)


static func _box(design: Design, material: String, at: Vector3, size: Vector3) -> void:
	var pose := Transform3D(Basis.IDENTITY.scaled_local(size), at)
	_append_primitive(design, material, _cube, pose)


static func _ellipsoid(design: Design, material: String, at: Vector3, size: Vector3) -> void:
	var pose := Transform3D(Basis.IDENTITY.scaled_local(size), at)
	_append_primitive(design, material, _sphere, pose)


static func _rod(design: Design, material: String, begin: Vector3, end: Vector3, radius: float) -> void:
	var axis := end - begin
	var up := axis.normalized()
	var reference := Vector3.RIGHT if absf(up.z) > 0.9 else Vector3.BACK
	var right := up.cross(reference).normalized()
	var basis := Basis(right, up, right.cross(up)).scaled_local(Vector3(radius * 2.0, axis.length(), radius * 2.0))
	_append_primitive(design, material, _cylinder, Transform3D(basis, (begin + end) * 0.5))


static func _append_primitive(design: Design, material: String, mesh: Mesh, pose: Transform3D,
		surface_index := 0) -> void:
	# Expand the primitive's indices before mixing it with custom faces in the same surface.
	var arrays := mesh.surface_get_arrays(surface_index)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normal_basis := pose.basis.inverse().transposed()
	var channel := design.surface(material)
	for index in indices:
		channel.set_normal((normal_basis * normals[index]).normalized())
		channel.set_uv(uvs[index])
		channel.add_vertex(pose * vertices[index])


static func _solid(design: Design, center: Vector3, size: Vector3) -> void:
	design.solids.append(AABB(center - size * 0.5, size))


static func _import_model(design: Design, model: PackedScene, at: Vector3, scale_value: float,
		angle: float, bounds := AABB()) -> void:
	var pose := Transform3D(Basis(Vector3.UP, angle).scaled_local(Vector3.ONE * scale_value), at)
	design.models.append({"scene": model, "pose": pose})
	if bounds.has_volume():
		design.solids.append(pose * bounds)


static func _make_cylinder() -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 7
	mesh.rings = 1
	return mesh


static func _make_sphere() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh


static func _material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE
	match key:
		"stone":
			material.albedo_color = Color("cecdc2")
			material.albedo_texture = LIMESTONE
		"dark_stone":
			material.albedo_color = Color("999889")
			material.albedo_texture = LIMESTONE
		"cut_stone":
			material.albedo_color = Color("e3e0cc")
			material.albedo_texture = LIMESTONE
		"iron":
			material.albedo_color = Color("afafaa")
			material.albedo_texture = IRON
			material.metallic = 0.22
		"rust":
			material.albedo_color = Color("c8a78b")
			material.albedo_texture = IRON
		"mourning_cloth":
			material.albedo_color = Color("805445")
			material.albedo_texture = CLOTH
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		"bone":
			material.albedo_color = Color("f9eac9")
			material.albedo_texture = BONE
			material.uv1_scale = Vector3.ONE * 2.9
		"wax":
			material.albedo_color = Color("a08760")
			material.albedo_texture = WAX
		_:
			material.albedo_color = Color("282420")
	_materials[key] = material
	return material
