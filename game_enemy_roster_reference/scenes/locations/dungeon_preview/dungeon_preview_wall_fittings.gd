@tool
extends RefCounted
## Shallow masonry and ironwork built into a room boundary.

const LIMESTONE := preload("res://scenes/locations/training_ground/architecture/ruin_pillar/training_ruin_pillar_chisel_limestone.jpg")
const MASONRY := preload("res://shared/world/materials/masonry/crypt_wall.png")
const IRON := preload("res://shared/world/props/lighting/sconce/crypt_forged_sconce_hammered_iron.jpg")
const BONE := preload("res://shared/world/materials/room_themes/ossuary_skull_cortex.png")
const STYLES := ["sealed_tombs", "iron_restraints", "vault_ribs", "ruin_recess", "votive_wall", "ossuary_wall"]
const BACK := 0.02
const INSET_FACE := 0.206
const STONE_FACE := 0.295

static var _materials: Dictionary[String, StandardMaterial3D] = {}


class Fitting:
	var surfaces: Dictionary[String, SurfaceTool] = {}
	var bounds: Array[AABB] = []

	func surface(material: String) -> SurfaceTool:
		if not surfaces.has(material):
			var stream := SurfaceTool.new()
			stream.begin(Mesh.PRIMITIVE_TRIANGLES)
			surfaces[material] = stream
		return surfaces[material]


static func place(target: Node3D, wall_center: Vector3, inward: Vector2i, style: String,
		span: float, height: float, variant: int) -> Array[AABB]:
	if span < 1.40 or height < 1.8 or not style in STYLES or inward.length_squared() != 1:
		return []
	var fitting := Fitting.new()
	var top := minf(height - 0.14, 2.44)
	var shape := posmod(variant, 3)
	match style:
		"sealed_tombs":
			if span >= 2.74 and shape != 0:
				var half := span * 0.46
				_tomb(fitting, -span * 0.243, half, top, shape)
				_tomb(fitting, span * 0.243, half, top - 0.10, shape + 1)
			else:
				_tomb(fitting, 0.0, span, top, shape)
		"iron_restraints":
			_restraints(fitting, span, top, shape)
		"vault_ribs":
			var rib_top := minf(height - 0.11, 3.05)
			_frame(fitting, 0.0, span, 0.05, rib_top, shape, "masonry")
			_box(fitting, Vector2(0.0, 0.10), Vector2(span - 0.12, 0.20), 0.317, "stone")
		"ruin_recess":
			_ruin(fitting, span, top, shape)
		"votive_wall", "ossuary_wall":
			_recess(fitting, span, top, shape, style == "ossuary_wall")

	var front := Vector3(inward.x, 0.0, inward.y)
	var frame := Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), wall_center)
	var mesh := ArrayMesh.new()
	for name in fitting.surfaces:
		var channel: SurfaceTool = fitting.surfaces[name]
		channel.index()
		channel.set_material(_material(name))
		channel.commit(mesh)
	var model := MeshInstance3D.new()
	model.name = style.to_pascal_case()
	model.mesh = mesh
	model.transform = frame
	target.add_child(model, true)

	var solids: Array[AABB] = []
	for bounds in fitting.bounds:
		solids.append(frame * bounds)
	return solids


static func _tomb(fitting: Fitting, center: float, width: float, top: float, variant: int) -> void:
	_frame(fitting, center, width, 0.12, top, variant, "slate")
	var plaque_width := width * 0.47
	var slab_center := Vector2(center, 0.91)
	_box(fitting, slab_center, Vector2(plaque_width, 1.24), 0.246, "ashlar")
	_box(fitting, Vector2(center, 1.13), Vector2(0.104, 0.66), 0.290, "stone", false)
	_box(fitting, Vector2(center, 1.27), Vector2(minf(0.46, plaque_width * 0.70), 0.105), 0.290, "stone", false)
	_box(fitting, Vector2(center, 0.14), Vector2(width - 0.13, 0.28), 0.318, "stone")


static func _restraints(fitting: Fitting, span: float, top: float, variant: int) -> void:
	var back_width := span - 0.15
	_frame(fitting, 0.0, span, 0.43, top - 0.14, variant, "slate")
	_box(fitting, Vector2(0.0, 0.27), Vector2(back_width, 0.27), 0.317, "stone")
	_box(fitting, Vector2(0.0, 1.48), Vector2(back_width * 0.72, 0.25), 0.257, "ashlar")
	for side: float in [-1.0, 1.0]:
		var anchor := Vector2(side * span * 0.19, 1.46)
		_box(fitting, anchor, Vector2(0.20, 0.23), 0.281, "iron")
		for link in range(4 + (variant if side > 0.0 else 1)):
			var at := anchor + Vector2(side * 0.012 * link, -0.079 * float(link + 1))
			var radius_x := 0.042 if link % 2 == 0 else 0.023
			_ring(fitting, at, Vector2(radius_x, 0.057), 0.012)
		_ring(fitting, anchor + Vector2(side * 0.05, -0.53 if side > 0 else -0.45),
			Vector2(0.084, 0.097), 0.019)


static func _ruin(fitting: Fitting, span: float, top: float, variant: int) -> void:
	_frame(fitting, 0.0, span, 0.08, top - 0.17, variant, "masonry", 1 + variant)
	var width := span - 0.12
	_box(fitting, Vector2(0.0, 0.18), Vector2(width, 0.36), 0.314, "stone")
	var fallen_side := -1.0 if variant == 1 else 1.0
	var at := Vector2(fallen_side * width * 0.24, 0.42)
	var shard := PackedVector2Array([
		at + Vector2(-0.24, -0.07), at + Vector2(0.23, -0.07),
		at + Vector2(0.17, 0.14), at + Vector2(-0.14, 0.22),
	])
	_panel(fitting, shard, 0.319, "ashlar")
	_box(fitting, Vector2(-fallen_side * width * 0.18, 0.66),
		Vector2(width * 0.29, 0.19), 0.246, "masonry")


static func _recess(fitting: Fitting, span: float, top: float, variant: int, ossuary: bool) -> void:
	_frame(fitting, 0.0, span, 0.10, top, variant, "slate")
	_box(fitting, Vector2(0.0, 0.21), Vector2(span - 0.14, 0.31), 0.314, "stone")
	var shelf_width := span * 0.70
	var shelf_elevations := [0.66, 1.17] if ossuary else [0.86]
	for elevation: float in shelf_elevations:
		_box(fitting, Vector2(0.0, elevation), Vector2(shelf_width, 0.116), 0.316, "stone")
		var count := 4 if span > 2.6 else 3
		for index in count:
			var spacing := (float(index) + 0.5) / count - 0.5
			var x := (spacing + sin(index * 3.4 + variant) * 0.095) * shelf_width
			if ossuary:
				_skull(fitting, Vector2(x, elevation + 0.14), 0.87 + 0.15 * (index % 2))
			else:
				var candle_height := 0.12 + 0.05 * posmod(index + variant, 3)
				_box(fitting, Vector2(x, elevation + 0.057 + candle_height * 0.5),
					Vector2(0.067, candle_height), 0.275, "wax", false)
	if not ossuary:
		_box(fitting, Vector2(0.0, 1.34), Vector2(0.13, 0.52), 0.249, "iron")
		_box(fitting, Vector2(0.0, 1.43), Vector2(0.41, 0.088), 0.249, "iron")


static func _skull(fitting: Fitting, at: Vector2, size: float) -> void:
	var outline := PackedVector2Array([
		Vector2(-0.061, -0.067), Vector2(0.057, -0.067), Vector2(0.067, -0.016),
		Vector2(0.099, 0.010), Vector2(0.094, 0.064), Vector2(0.052, 0.097),
		Vector2(-0.055, 0.095), Vector2(-0.092, 0.061), Vector2(-0.095, 0.005), Vector2(-0.064, -0.020),
	])
	for index in outline.size():
		outline[index] = at + outline[index] * size
	_panel(fitting, outline, 0.289, "bone", false, 0.224)
	for side: float in [-1.0, 1.0]:
		_box(fitting, at + Vector2(side * 0.041, 0.021) * size, Vector2(0.043, 0.035) * size,
			0.292, "soot", false, 0.281)
	_box(fitting, at + Vector2(0.0, -0.022) * size, Vector2(0.019, 0.031) * size,
		0.292, "soot", false, 0.281)


static func _frame(fitting: Fitting, x: float, width: float, foot: float, top: float,
		variant: int, inset_material: String, missing: int = -1) -> void:
	var trim := minf(width * 0.16, 0.23)
	var inner := width * 0.5 - trim - 0.064
	var spring := foot + (top - foot) * (0.60 + 0.026 * posmod(variant, 3))
	var arch := PackedVector2Array([Vector2(x - inner, foot)])
	var segments := 8
	for index in range(segments + 1):
		arch.append(_arch_point(x, inner, spring, top - 0.19, float(index) / segments))
	arch.append(Vector2(x + inner, foot))
	_panel(fitting, arch, INSET_FACE, inset_material)

	var courses := 4
	for side: float in [-1.0, 1.0]:
		for index in courses:
			var layer_height := (spring - foot) / courses
			var center := Vector2(x + side * (inner + trim * 0.5), foot + (index + 0.5) * layer_height)
			var depth := STONE_FACE if (index + variant) % 2 == 0 else 0.278
			_box(fitting, center, Vector2(trim, layer_height - 0.009), depth, "stone")
		_box(fitting, Vector2(x + side * (inner + trim * 0.5), spring - 0.012),
			Vector2(trim + 0.045, 0.110), 0.319, "ashlar")

	for index in segments:
		if index == missing:
			continue
		var start := (float(index) + 0.026) / segments
		var finish := (float(index + 1) - 0.026) / segments
		var wedge := PackedVector2Array([
			_arch_point(x, inner, spring, top - 0.19, start),
			_arch_point(x, inner, spring, top - 0.19, finish),
			_arch_point(x, inner + trim, spring + 0.026, top, finish),
			_arch_point(x, inner + trim, spring + 0.026, top, start),
		])
		var stone := "ashlar" if (index + variant) % 3 == 0 else "stone"
		_panel(fitting, wedge, 0.307 if index in [3, 4] else STONE_FACE, stone)


static func _arch_point(x: float, half: float, spring: float, apex: float, t: float) -> Vector2:
	var across := t * 2.0 - 1.0
	return Vector2(x + half * across, lerpf(spring, apex, pow(1.0 - absf(across), 0.64)))


static func _ring(fitting: Fitting, center: Vector2, radius: Vector2, gauge: float) -> void:
	for index in 8:
		var a := float(index) * TAU / 8.0
		var b := float(index + 1) * TAU / 8.0
		var p := center + radius * Vector2(cos(a), sin(a))
		var q := center + radius * Vector2(cos(b), sin(b))
		var side := (q - p).orthogonal().normalized() * gauge * 0.5
		_panel(fitting, PackedVector2Array([p - side, q - side, q + side, p + side]),
			0.316, "iron", false, 0.249)


static func _box(fitting: Fitting, at: Vector2, size: Vector2, front: float, material: String,
		solid := true, rear := BACK) -> void:
	var half := size * 0.5
	_panel(fitting, PackedVector2Array([
		at - half, at + Vector2(half.x, -half.y), at + half, at + Vector2(-half.x, half.y),
	]), front, material, solid, rear)


static func _panel(fitting: Fitting, boundary: PackedVector2Array, front: float, material: String,
		solid := true, rear := BACK) -> void:
	var channel := fitting.surface(material)
	var area := Rect2(boundary[0], Vector2.ZERO)
	var center := Vector2.ZERO
	for point in boundary:
		area = area.expand(point)
		center += point
	center /= boundary.size()
	for index in boundary.size():
		var first := boundary[index]
		var second := boundary[(index + 1) % boundary.size()]
		var normal_xy := (second - first).orthogonal().normalized()
		if normal_xy.dot((first + second) * 0.5 - center) < 0.0:
			normal_xy = -normal_xy
		var edge_normal := Vector3(normal_xy.x, normal_xy.y, 0.0)
		var a := Vector3(first.x, first.y, front)
		var b := Vector3(second.x, second.y, front)
		var back_a := Vector3(first.x, first.y, rear)
		var back_b := Vector3(second.x, second.y, rear)
		_triangle(channel, Vector3(center.x, center.y, front), a, b, Vector3.BACK)
		_triangle(channel, a, back_a, back_b, edge_normal)
		_triangle(channel, a, back_b, b, edge_normal)
	if solid:
		fitting.bounds.append(AABB(Vector3(area.position.x, area.position.y, rear),
			Vector3(area.size.x, area.size.y, front - rear)))


static func _triangle(channel: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var swap := b
		b = c
		c = swap
	for vertex in [a, b, c]:
		channel.set_normal(normal)
		channel.set_uv(Vector2(vertex.x, vertex.y))
		channel.add_vertex(vertex)


static func _material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.84
	match key:
		"masonry":
			material.albedo_texture = MASONRY
			material.albedo_color = Color("6b665c")
		"slate":
			material.albedo_texture = MASONRY
			material.albedo_color = Color("5e585b")
		"ashlar":
			material.albedo_texture = LIMESTONE
			material.albedo_color = Color("c8b9a0")
		"stone":
			material.albedo_texture = LIMESTONE
			material.albedo_color = Color("a59c88")
		"iron":
			material.albedo_texture = IRON
			material.albedo_color = Color("a38c74")
		"bone":
			material.albedo_texture = BONE
			material.albedo_color = Color("e0cfad")
		"wax":
			material.albedo_color = Color("b68953")
		"soot":
			material.albedo_color = Color("1d1712")
	_materials[key] = material
	return material
