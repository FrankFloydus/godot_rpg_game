@tool
extends RefCounted
## Room-scale masonry and furnishings fitted together as a single two-socket vault.

const Props := preload("res://scenes/locations/dungeon_preview/dungeon_preview_props.gd")
const STONE := preload("res://shared/world/materials/masonry/crypt_wall.png")
const LIMESTONE := preload("res://scenes/locations/training_ground/architecture/ruin_pillar/training_ruin_pillar_chisel_limestone.jpg")
const CLOTH := preload("res://scenes/locations/hub/architecture/ruined_vault/hub_ruined_vault_wardens_cloth.jpg")
const IRON := preload("res://shared/world/props/lighting/sconce/crypt_forged_sconce_hammered_iron.jpg")
const BRONZE := preload("res://shared/world/props/lighting/sconce/crypt_forged_sconce_smoked_bronze.jpg")

static var _designs: Dictionary[Vector2i, Bay] = {}
static var _materials: Dictionary[String, StandardMaterial3D] = {}


class Bay:
	var channels: Dictionary[String, SurfaceTool] = {}
	var fittings: Array[Dictionary] = []
	var solids: Array[AABB] = []
	var mesh := ArrayMesh.new()

	func channel(material: String) -> SurfaceTool:
		if not channels.has(material):
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			channels[material] = surface
		return channels[material]

	func fitting(kind: String, at: Vector3, angle := 0.0, scale_value := 1.0) -> void:
		fittings.append({
			"kind": kind,
			"pose": Transform3D(Basis(Vector3.UP, angle).scaled_local(Vector3.ONE * scale_value), at),
		})

static func place(target: Node3D, center: Vector3, facing: Vector2i, kind: String,
		variant: int = 0) -> Array[AABB]:
	var kind_index := ["burial_bay", "reliquary_bay", "ossuary_bay"].find(kind)
	var bounds: Array[AABB] = []
	if kind_index < 0:
		return bounds
	var key := Vector2i(kind_index, posmod(variant, 3))
	if not _designs.has(key):
		_designs[key] = _build(key)
	var design := _designs[key]
	var group := Node3D.new()
	group.name = kind.to_pascal_case()
	group.transform = Transform3D(Basis(Vector3.UP, atan2(float(facing.x), float(facing.y))), center)
	var masonry := MeshInstance3D.new()
	masonry.mesh = design.mesh
	group.add_child(masonry)
	for bound in design.solids:
		bounds.append(group.transform * bound)
	for fitting in design.fittings:
		var mount := Node3D.new()
		mount.transform = fitting.pose
		group.add_child(mount)
		for bound in Props.place(mount, fitting.kind, Vector3.ZERO):
			bounds.append(group.transform * (mount.transform * bound))
	target.add_child(group, true)
	return bounds


static func _build(key: Vector2i) -> Bay:
	var bay := Bay.new()
	var variant := key.y
	match key.x:
		0:
			_burial(bay, variant)
			_vault_frame(bay, 1.35, 1.43, 2.29, 0.33, variant)
		1:
			_reliquary(bay, variant)
			_vault_frame(bay, 1.30, 1.39, 2.40, 0.30, variant)
		2:
			_ossuary(bay, variant)
			_vault_frame(bay, 1.40, 1.24, 2.19, 0.28, variant)
	for key_name: String in bay.channels:
		var surface := bay.channels[key_name]
		surface.set_material(_material(key_name))
		surface.index()
		surface.commit(bay.mesh)
	bay.channels.clear()
	return bay


static func _burial(bay: Bay, variant: int) -> void:
	var crypt := variant == 1
	var plinth_width := 2.59 if crypt else 2.73
	_block(bay, Vector3(0, 0.062, -0.005), Vector3(plinth_width + 0.17, 0.124, 1.63), "foundation", true)
	_block(bay, Vector3(-0.045, 0.167, -0.12), Vector3(plinth_width, 0.105, 1.29), "lip", true)
	_block(bay, Vector3(-0.53, 0.246, -0.18), Vector3(0.30, 0.07, 0.77), "ashlar")
	_block(bay, Vector3(0.48, 0.246, -0.18), Vector3(0.30, 0.07, 0.77), "ashlar")
	bay.fitting("open_coffin" if crypt else "stone_coffin", Vector3(-0.02, 0.28, -0.14), PI * 0.5, 1.14)
	_memorial(bay, -0.52 if variant == 2 else 0.0, 1.12, 0.70)
	bay.fitting("urns", Vector3(-1.08, 0.221, -0.005), PI * 0.5, 0.57)
	if variant == 2:
		bay.fitting("bone_pile", Vector3(0.40, 0.221, 0.37), -1.24, 0.60)


static func _reliquary(bay: Bay, variant: int) -> void:
	_block(bay, Vector3(0, 0.06, -0.05), Vector3(2.47, 0.12, 1.52), "foundation", true)
	_block(bay, Vector3(0, 0.18, -0.24), Vector3(2.15, 0.12, 1.15), "ashlar", true)
	_block(bay, Vector3(0, 0.285, -0.43), Vector3(1.68, 0.09, 0.79), "lip", true)
	_block(bay, Vector3(0, 0.352, -0.44), Vector3(1.14, 0.045, 0.65), "reliquary_stone")
	_effigy(bay, variant)
	var cloth_side := -1.0 if variant == 1 else 1.0
	_drape(bay, Vector3(cloth_side * 0.73, 1.83, -0.63),
		0.54 if variant == 0 else 0.43, 1.36 if variant == 2 else 1.48, variant)
	_bronze_offerings(bay, -cloth_side, variant)


static func _effigy(bay: Bay, variant: int) -> void:
	# A vertical casket, with the figure cut into the lid and held by side clamps.
	var lid := PackedVector2Array([
		Vector2(-0.35, 0.37), Vector2(0.35, 0.37), Vector2(0.38, 0.58),
		Vector2(0.48, 1.48), Vector2(0.41, 1.78), Vector2(0.23, 2.05), Vector2(0.0, 2.17),
		Vector2(-0.23, 2.05), Vector2(-0.41, 1.78), Vector2(-0.48, 1.48), Vector2(-0.38, 0.58),
	])
	_relief(bay, lid, -0.80, -0.29, "reliquary_stone")
	var recess := PackedVector2Array([
		Vector2(-0.28, 0.44), Vector2(0.27, 0.44), Vector2(0.40, 1.48),
		Vector2(0.31, 1.76), Vector2(0.0, 2.06), Vector2(-0.31, 1.76), Vector2(-0.40, 1.48),
	])
	_relief(bay, recess, -0.30, -0.276, "recess")
	bay.solids.append(AABB(Vector3(-0.48, 0.37, -0.80), Vector3(0.96, 1.80, 0.70)))

	var robe := PackedVector2Array([
		Vector2(-0.21, 0.52), Vector2(0.21, 0.51), Vector2(0.24, 0.73), Vector2(0.27, 1.05),
		Vector2(0.295, 1.37), Vector2(0.22, 1.52), Vector2(0.0, 1.56),
		Vector2(-0.23, 1.51), Vector2(-0.30, 1.36), Vector2(-0.24, 0.92),
	])
	_relief(bay, robe, -0.28, -0.185, "carving")
	var hood := PackedVector2Array([
		Vector2(-0.18, 1.45), Vector2(0.17, 1.45), Vector2(0.178, 1.70),
		Vector2(0.11, 1.85), Vector2(-0.02, 1.94), Vector2(-0.15, 1.82), Vector2(-0.19, 1.66),
	])
	_relief(bay, hood, -0.28, -0.156, "carving")
	var face := PackedVector2Array([
		Vector2(-0.062, 1.53), Vector2(0.072, 1.53), Vector2(0.112, 1.66),
		Vector2(0.068, 1.78), Vector2(-0.015, 1.83), Vector2(-0.10, 1.75), Vector2(-0.115, 1.65),
	])
	_relief(bay, face, -0.162, -0.147, "recess")
	_relief(bay, PackedVector2Array([
		Vector2(-0.044, 1.56), Vector2(0.051, 1.56), Vector2(0.082, 1.66),
		Vector2(0.055, 1.75), Vector2(-0.075, 1.72), Vector2(-0.082, 1.64),
	]), -0.151, -0.128, "reliquary_stone")
	_block(bay, Vector3(0.004, 1.673, -0.121), Vector3(0.035, 0.070, 0.018), "carving")

	# Recessed folds and folded forearms stay readable when lit from the side.
	for side: float in [-1.0, 1.0]:
		_wedge(bay, [Vector2(0.08 * side, 0.57), Vector2(0.12 * side, 0.56),
			Vector2(0.20 * side, 1.13), Vector2(0.145 * side, 1.02)], -0.186, -0.177, "reliquary_stone")
		_wedge(bay, [Vector2(0.03 * side, 1.17), Vector2(0.06 * side, 1.22),
			Vector2(0.242 * side, 1.310), Vector2(0.233 * side, 1.245)], -0.187, -0.125, "carving")
		for grade: float in [0.72, 1.45]:
			var x := side * (0.320 if grade < 1.0 else 0.392)
			_block(bay, Vector3(x, grade, -0.259), Vector3(0.137, 0.15, 0.059), "iron")
			_block(bay, Vector3(x, grade, -0.220), Vector3(0.043, 0.049, 0.029), "patina")
	if variant != 1:
		_block(bay, Vector3(0, 1.15, -0.119), Vector3(0.056, 0.17, 0.030), "patina")
		_block(bay, Vector3(0, 1.167, -0.113), Vector3(0.14, 0.043, 0.037), "patina")


static func _bronze_offerings(bay: Bay, side: float, variant: int) -> void:
	var base := Vector3(0.65 * side, 0.334, -0.34)
	_block(bay, base + Vector3.UP * 0.035, Vector3(0.26, 0.07, 0.22), "iron")
	_block(bay, base + Vector3.UP * 0.082, Vector3(0.34, 0.045, 0.30), "patina")
	for edge_side: float in [-1.0, 1.0]:
		_block(bay, base + Vector3(0.143 * edge_side, 0.114, 0), Vector3(0.040, 0.043, 0.29), "iron")
		_block(bay, base + Vector3(0, 0.113, 0.128 * edge_side), Vector3(0.26, 0.036, 0.034), "iron")
	if variant == 2:
		bay.fitting("bone_pile", base + Vector3.UP * 0.11, 0.42, 0.45)


static func _ossuary(bay: Bay, variant: int) -> void:
	_block(bay, Vector3(0, 0.095, -0.34), Vector3(2.77, 0.19, 0.99), "foundation", true)
	for shelf_index in 2:
		var y := 0.55 + shelf_index * 0.54
		var off := 0.00 if shelf_index == 0 else -0.10
		_block(bay, Vector3(off, y, -0.50), Vector3(2.55 - shelf_index * 0.19, 0.115, 0.70), "lip", true)
		var pile_y := y + 0.058
		for pile_index in 4:
			var i := (pile_index + variant + shelf_index) % 5
			# Irregular stacks leave open recesses around the individual bones.
			var x := -0.99 + i * 0.47 + 0.031 * sin(float(i + shelf_index) * 14.1)
			bay.fitting("bone_pile", Vector3(x, pile_y, -0.42 + 0.055 * sin(float(i) * 7.0)),
				float(i + shelf_index * 3) * 1.29, 0.45 + 0.08 * float(i % 3))
	_block(bay, Vector3(-0.36, 0.357, -0.56), Vector3(0.22, 0.33, 0.50), "ashlar", true)
	_block(bay, Vector3(0.79, 0.825, -0.58), Vector3(0.27, 0.44, 0.46), "ashlar", true)
	bay.fitting("bone_pile", Vector3(0.48, 0.189, -0.24), -0.6, 0.70)


static func _vault_frame(bay: Bay, half_span: float, spring: float, top: float,
		depth: float, variant: int) -> void:
	var rear := -0.89
	var face := rear + depth + 0.06
	for side: float in [-1.0, 1.0]:
		var x := side * (half_span + 0.12)
		_block(bay, Vector3(x, 0.12, face + 0.015), Vector3(0.48, 0.24, 0.51), "foundation", true)
		var course_count := 4
		var course_height := (spring - 0.28) / course_count
		for course in course_count:
			var chip := 0.055 if (course + variant + int(side + 1.0)) % 3 == 1 else 0.0
			var z := (rear + face) * 0.5 - chip * 0.32
			var y := 0.255 + (float(course) + 0.5) * course_height
			_block(bay, Vector3(x, y, z), Vector3(0.33 - chip, course_height - 0.008, depth + 0.063),
				"ashlar" if course % 2 == 0 else "dark_ashlar")
		_block(bay, Vector3(x, spring - 0.048, (rear + face) * 0.5 + 0.025),
			Vector3(0.43, 0.14, depth + 0.11), "lip")
		bay.solids.append(AABB(Vector3(x - 0.17, 0.24, rear), Vector3(0.34, spring - 0.22, face - rear)))
	# Backing stones sit behind the arch and leave the inner edge in actual relief.
	_block(bay, Vector3(0, spring * 0.5, rear + 0.029),
		Vector3(half_span * 2.12, spring, 0.053), "recess", true)
	var outer := _pointed(half_span + 0.29, spring, top)
	var inner := _pointed(half_span - 0.05, spring, top - 0.27)
	var lower := _pointed(half_span - 0.11, spring - 0.025, top - 0.35)
	var backing := _pointed(half_span + 0.02, spring, top - 0.18)
	for i in range(outer.size() - 1):
		_wedge(bay, [backing[i], backing[i + 1], Vector2(backing[i + 1].x, spring),
			Vector2(backing[i].x, spring)], rear, rear + 0.055, "recess")
		var trim := 0.020 if i % 2 == 0 else 0.013
		var a := outer[i].lerp(outer[i + 1], trim)
		var b := outer[i + 1].lerp(outer[i], trim)
		var c := inner[i + 1].lerp(inner[i], trim)
		var d := inner[i].lerp(inner[i + 1], trim)
		var height_offset := ((i + variant) % 3 - 1) * 0.009
		var front := face + height_offset
		_wedge(bay, [a, b, c, d], rear, front, "lip" if i in [4, 5] else "ashlar")
		_wedge(bay, [inner[i], inner[i + 1], lower[i + 1], lower[i]], rear + 0.031,
			front - 0.072, "dark_ashlar")
		bay.solids.append(AABB(Vector3(minf(a.x, d.x), minf(c.y, d.y), rear),
			Vector3(maxf(b.x, c.x) - minf(a.x, d.x), maxf(a.y, b.y) - minf(c.y, d.y), front - rear)))


static func _pointed(width: float, spring: float, apex: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for index in 11:
		var along := float(index) / 5.0 - 1.0
		outline.append(Vector2(along * width, spring + pow(1.0 - absf(along), 0.70) * (apex - spring)))
	return outline


static func _memorial(bay: Bay, x: float, y: float, width: float) -> void:
	var z := -0.76
	_block(bay, Vector3(x, y, z), Vector3(width + 0.13, 0.75, 0.12), "dark_ashlar")
	_block(bay, Vector3(x, y + 0.014, z + 0.061), Vector3(width, 0.67, 0.053), "lip")
	for row in 3:
		var line_y := y - 0.19 + row * 0.087
		for letter in 6 - row:
			var mark_x := x - 0.20 + letter * 0.079 + row * 0.043
			_block(bay, Vector3(mark_x, line_y, z + 0.090), Vector3(0.043, 0.017, 0.009), "iron")
	_block(bay, Vector3(x, y + 0.19, z + 0.09), Vector3(0.033, 0.20, 0.012), "iron")
	_block(bay, Vector3(x, y + 0.21, z + 0.09), Vector3(0.146, 0.033, 0.012), "iron")


static func _drape(bay: Bay, top: Vector3, width: float, height: float, variant: int) -> void:
	_block(bay, top + Vector3(0, 0.027, 0.022), Vector3(width + 0.18, 0.038, 0.045), "iron")
	var folds := 16
	for index in folds:
		var u0 := float(index) / folds
		var u1 := float(index + 1) / folds
		for row in 5:
			var v0 := float(row) / 5.0
			var v1 := float(row + 1) / 5.0
			var a := _drape_point(top, width, height, u0, v0, variant)
			var b := _drape_point(top, width, height, u1, v0, variant)
			var c := _drape_point(top, width, height, u1, v1, variant)
			var d := _drape_point(top, width, height, u0, v1, variant)
			_uv_quad(bay.channel("cloth"), [a, b, c, d],
				[Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)], Vector3.BACK)


static func _drape_point(top: Vector3, width: float, height: float, u: float, v: float,
		variant: int) -> Vector3:
	var scallop := 0.18 * pow(1.0 - absf(u * 2.0 - 1.0), 2.1)
	var torn := scallop + 0.062 * (sin(u * 57.0 + variant) + 0.5 * sin(u * 97.0))
	return top + Vector3((u - 0.5) * width * (1.0 + 0.08 * v), -v * height + torn * pow(v, 6.0),
		0.028 + (0.008 + 0.022 * v) * sin(u * 36.0) + 0.055 * v)


static func _relief(bay: Bay, outline: PackedVector2Array, rear: float, front: float, material: String) -> void:
	var center := Vector2.ZERO
	for point in outline:
		center += point
	center /= outline.size()
	var face := PackedVector2Array()
	for point in outline:
		face.append(point.lerp(center, 0.065))
	var shoulder := lerpf(rear, front, 0.80)
	for i in outline.size():
		var j := (i + 1) % outline.size()
		var normal := (outline[i] + outline[j]) * 0.5 - center
		var side := Vector3(normal.x, normal.y, 0)
		var high_left := Vector3(outline[i].x, outline[i].y, shoulder)
		var high_right := Vector3(outline[j].x, outline[j].y, shoulder)
		_quad(bay, material, Vector3(outline[i].x, outline[i].y, rear),
			Vector3(outline[j].x, outline[j].y, rear), high_right, high_left, side)
		_quad(bay, material, high_left, high_right, Vector3(face[j].x, face[j].y, front),
			Vector3(face[i].x, face[i].y, front), side + Vector3.BACK * 0.2)
	var triangles := Geometry2D.triangulate_polygon(face)
	var surface := bay.channel(material)
	for i in range(0, triangles.size(), 3):
		var a := face[triangles[i]]
		var b := face[triangles[i + 1]]
		var c := face[triangles[i + 2]]
		_tri(surface, Vector3(a.x, a.y, front), Vector3(b.x, b.y, front), Vector3(c.x, c.y, front),
			Vector3.BACK, [a, b, c])


static func _block(bay: Bay, midpoint: Vector3, size: Vector3, material: String, solid := false) -> void:
	var box := AABB(midpoint - size * 0.5, size)
	var outline := PackedVector2Array()
	var edge := minf(0.06, minf(size.x, size.z) * 0.23)
	var x := size.x * 0.5
	var z := size.z * 0.5
	for point in [Vector2(-x + edge, -z), Vector2(x - edge * 1.15, -z), Vector2(x, -z + edge),
			Vector2(x, z - edge * 0.77), Vector2(x - edge, z), Vector2(-x + edge * 1.23, z),
			Vector2(-x, z - edge), Vector2(-x, -z + edge * 0.81)]:
		outline.append(point)
	var bevel := minf(0.026, size.y * 0.24)
	var low: PackedVector3Array = []
	var high: PackedVector3Array = []
	var crown: PackedVector3Array = []
	for point in outline:
		low.append(midpoint + Vector3(point.x, -size.y * 0.5, point.y))
		high.append(midpoint + Vector3(point.x, size.y * 0.5 - bevel, point.y))
		crown.append(midpoint + Vector3(point.x * 0.955, size.y * 0.5, point.y * 0.94))
	for i in low.size():
		var j := (i + 1) % low.size()
		var facing := (low[i] + low[j]) * 0.5 - midpoint
		facing.y = 0.0
		_quad(bay, material, low[i], low[j], high[j], high[i], facing)
		_quad(bay, material, high[i], high[j], crown[j], crown[i], facing + Vector3.UP * 0.4)
		_tri(bay.channel(material), midpoint + Vector3.UP * size.y * 0.5, crown[i], crown[j],
			Vector3.UP, [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	if solid:
		bay.solids.append(box)


static func _wedge(bay: Bay, outline: Array, z0: float, z1: float, material: String) -> void:
	var back: PackedVector3Array = []
	var front: PackedVector3Array = []
	var center := Vector3.ZERO
	for point: Vector2 in outline:
		back.append(Vector3(point.x, point.y, z0))
		front.append(Vector3(point.x, point.y, z1))
		center += (front[-1] + back[-1]) * 0.125
	_quad(bay, material, front[0], front[1], front[2], front[3], Vector3.BACK)
	for i in back.size():
		var j := (i + 1) % back.size()
		var facing := (back[i] + back[j] + front[i] + front[j]) * 0.25 - center
		_quad(bay, material, back[i], back[j], front[j], front[i], facing)


static func _quad(bay: Bay, material: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		facing: Vector3) -> void:
	_uv_quad(bay.channel(material), [a, b, c, d],
		[Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], facing)


static func _uv_quad(surface: SurfaceTool, points: Array, uv: Array, facing: Vector3) -> void:
	_tri(surface, points[0], points[1], points[2], facing, [uv[0], uv[1], uv[2]])
	_tri(surface, points[0], points[2], points[3], facing, [uv[0], uv[2], uv[3]])


static func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		facing: Vector3, uv: Array) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal == Vector3.ZERO:
		return
	var points := [a, b, c]
	var flips := normal.dot(facing) < 0.0
	for index: int in ([0, 2, 1] if flips else [0, 1, 2]):
		surface.set_normal(-normal if flips else normal)
		surface.set_uv(uv[index])
		surface.add_vertex(points[index])


static func _material(kind: String) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var material := StandardMaterial3D.new()
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.uv1_triplanar = kind != "cloth"
	material.uv1_scale = Vector3.ONE * 0.89
	match kind:
		"ashlar":
			material.albedo_texture = STONE
			material.albedo_color = Color("898782")
		"lip":
			material.albedo_texture = LIMESTONE
			material.albedo_color = Color("9e9685")
		"recess":
			material.albedo_texture = STONE
			material.albedo_color = Color("515354")
		"iron":
			material.albedo_texture = IRON
			material.albedo_color = Color("69605a")
		"patina":
			material.albedo_texture = BRONZE
			material.albedo_color = Color("9c8170")
			material.metallic = 0.27
		"reliquary_stone":
			material.albedo_texture = LIMESTONE
			material.albedo_color = Color("777267")
		"carving":
			material.albedo_texture = LIMESTONE
			material.albedo_color = Color("b2a58e")
		"cloth":
			material.albedo_texture = CLOTH
			material.albedo_color = Color("765451")
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_:
			material.albedo_texture = STONE
			material.albedo_color = Color("77736c")
	_materials[kind] = material
	return material

