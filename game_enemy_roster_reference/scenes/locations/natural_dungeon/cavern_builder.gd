extends RefCounted
## Builds walkable caves as one continuous implicit shell around a seeded route.

const VOTIVES := preload("res://shared/world/props/floor_votives/floor_votive_cluster.tscn")
const GRID_STEP := 0.61
const TUNNEL_SAMPLE_SPACING := 1.65
const ROCK_TEXTURE_REPEAT := 3.4
const CUBE_TETRAHEDRA := [
	Vector4i(0, 1, 3, 7), Vector4i(0, 3, 2, 7), Vector4i(0, 2, 6, 7),
	Vector4i(0, 6, 4, 7), Vector4i(0, 4, 5, 7), Vector4i(0, 5, 1, 7),
]


class Passage:
	var points := PackedVector2Array()
	var stations: Array[Vector4] = []
	var rooms: Array[Vector4] = []
	var turns := PackedVector2Array()
	var side_routes: Array[PackedVector2Array] = []
	var side_room: Vector2
	var side_connects := false


class CavernField:
	var origin: Vector3
	var count: Vector3i
	var layer: int
	var wall := PackedFloat32Array()
	var crown := PackedFloat32Array()
	var value := PackedFloat32Array()
	var noise := FastNoiseLite.new()
	var phase := 0.0

	func floor_at(point: Vector2) -> float:
		return noise.get_noise_2d(point.x * 0.46, point.y * 0.46) * 0.80 \
			+ sin(point.y * 0.108 + phase) * 0.34 + sin(point.x * 0.21 + phase * 0.7) * 0.18

	func index_to_point(index: int) -> Vector3:
		var column := index % layer
		@warning_ignore("integer_division")
		var lattice := Vector3(column % count.x, index / layer, column / count.x)
		return origin + lattice * GRID_STEP

	func inward_normal(index: int) -> Vector3:
		return Vector3(value[index - 1] - value[index + 1],
			value[index - layer] - value[index + layer],
			value[index - count.x] - value[index + count.x])


class CavernSurface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var colors := PackedColorArray()
	var rock_faces := PackedInt32Array()
	var floor_faces := PackedInt32Array()
	var _edges: Dictionary[int, int] = {}

	func vertex_at(field: CavernField, a: int, b: int) -> int:
		var key := (mini(a, b) << 32) | maxi(a, b)
		if _edges.has(key):
			return _edges[key]
		var weight := field.value[a] / (field.value[a] - field.value[b])
		var point := field.index_to_point(a).lerp(field.index_to_point(b), weight)
		var normal := field.inward_normal(a).lerp(field.inward_normal(b), weight).normalized()
		var index := vertices.size()
		vertices.append(point)
		normals.append(normal)
		var horizontal := Vector2(point.x, point.z)
		uv.append(horizontal / ROCK_TEXTURE_REPEAT)
		var bed := point.y - field.floor_at(horizontal)
		var sediment := smoothstep(0.32, 0.90, normal.y) * (1.0 - smoothstep(0.15, 0.85, bed))
		colors.append(Color(sediment, 0.0, 0.0))
		_edges[key] = index
		return index

	func add_face(a: int, b: int, c: int, air_point: Vector3) -> void:
		var inward := (normals[a] + normals[b] + normals[c]) / 3.0
		var face := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		if face.length_squared() <= 0.00000000001:
			return
		# The sampled air side determines clockwise winding. Smoothed gradients shade the whole surface.
		if face.dot(air_point - vertices[a]) > 0.0:
			var old_b := b
			b = c
			c = old_b
		if inward.y > 0.72:
			floor_faces.append(a)
			floor_faces.append(b)
			floor_faces.append(c)
		else:
			rock_faces.append(a)
			rock_faces.append(b)
			rock_faces.append(c)

	func commit(materials: Dictionary) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		var blended: Material = materials.get("cave_shell")
		if blended != null:
			var shell_faces := rock_faces.duplicate()
			shell_faces.append_array(floor_faces)
			_append_surface(mesh, shell_faces, blended)
		else:
			_append_surface(mesh, rock_faces, materials.get("cave_rock"))
			_append_surface(mesh, floor_faces, materials.get("cave_floor", materials.get("cave_rock")))
		return mesh

	func _append_surface(mesh: ArrayMesh, indices: PackedInt32Array, material: Material) -> void:
		if indices.is_empty():
			return
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = uv
		data[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


static func build(root: Node3D, seed_value: int, materials: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var passage := _plan_passage(rng)
	var field := _build_field(passage, seed_value, rng)
	var surface := _build_surface(field)
	var shell := MeshInstance3D.new()
	shell.name = "LimestoneShell"
	shell.mesh = surface.commit(materials)
	root.add_child(shell)
	var terrain := StaticBody3D.new()
	terrain.name = "CavernCollision"
	terrain.collision_layer = 1
	terrain.collision_mask = 0
	root.add_child(terrain)
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	var shape := shell.mesh.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = true
	collider.shape = shape
	terrain.add_child(collider)
	_place_lights(root, passage, field)

	var route := PackedVector3Array()
	for point: Vector2 in passage.points:
		route.append(Vector3(point.x, field.floor_at(point), point.y))
	var locations := PackedVector3Array()
	for point: Vector2 in passage.turns:
		locations.append(Vector3(point.x, field.floor_at(point), point.y))
	locations.append(Vector3(passage.side_room.x, field.floor_at(passage.side_room), passage.side_room.y))
	var forward := route[1] - route[0]
	forward.y = 0.0
	return {"spawn": route[0], "facing": forward.normalized(), "exit": route[-1],
		"route": route, "locations": locations, "side_connector": passage.side_connects}


static func _plan_passage(rng: RandomNumberGenerator) -> Passage:
	var result := Passage.new()
	var chamber_count := rng.randi_range(4, 5)
	result.turns.append(Vector2.ZERO)
	var turn_x := rng.randf_range(-6.0, 6.0)
	var turn_z := 0.0
	for room in chamber_count:
		turn_x = clampf(turn_x + rng.randf_range(-11.0, 11.0), -19.0, 19.0)
		turn_z += rng.randf_range(12.5, 16.8)
		var point := Vector2(turn_x, turn_z)
		result.turns.append(point)
		var wide := room == 2 or room == chamber_count - 1
		var radius_x := rng.randf_range(6.7, 9.0) if wide else rng.randf_range(4.5, 6.3)
		var radius_z := rng.randf_range(6.1, 8.3) if wide else rng.randf_range(4.4, 6.3)
		result.rooms.append(Vector4(point.x, point.y, radius_x, radius_z))
		# A second smaller lobe gives each chamber an asymmetric wall and roof.
		var satellite := point + Vector2(rng.randf_range(-3.9, 3.9), rng.randf_range(-3.4, 3.4))
		result.rooms.append(Vector4(satellite.x, satellite.y, radius_x * 0.72, radius_z * 0.74))
	result.rooms.append(Vector4(-0.2, 0.3, 4.1, 4.6))
	for leg in result.turns.size() - 1:
		var section := _connect(result.turns[leg], result.turns[leg + 1], rng, 0.0)
		_append_passage(result, section, rng, 2.60, 3.35)
		if leg == 0:
			result.points.append(section[0])
		for index in range(1, section.size()):
			result.points.append(section[index])

	var attach_index := rng.randi_range(1, chamber_count - 2)
	var attach := result.turns[attach_index]
	var onward := result.turns[attach_index + 1]
	var lateral := -1.0 if attach.x < onward.x else 1.0
	if rng.randf() < 0.33:
		lateral *= -1.0
	var perch := attach.lerp(onward, rng.randf_range(0.35, 0.65))
	result.side_room = perch + Vector2(lateral * rng.randf_range(12.0, 18.0), rng.randf_range(-2.2, 2.2))
	result.rooms.append(Vector4(result.side_room.x, result.side_room.y,
		rng.randf_range(3.9, 5.3), rng.randf_range(4.5, 6.3)))
	var entrance := _connect(attach, result.side_room, rng, 0.6)
	result.side_routes.append(entrance)
	_append_passage(result, entrance, rng, 2.2, 2.8)
	result.side_connects = rng.randf() < 0.65
	if result.side_connects:
		var connector := _connect(result.side_room, onward, rng, -0.5)
		_append_passage(result, connector, rng, 2.2, 2.9)
		result.side_routes.append(connector)
	return result


static func _connect(start: Vector2, finish: Vector2, rng: RandomNumberGenerator, offset: float) -> PackedVector2Array:
	var lateral := (finish - start).orthogonal().normalized()
	var span := start.distance_to(finish)
	var left := start.lerp(finish, 0.28) + lateral * (rng.randf_range(-0.29, 0.29) * span + offset)
	var right := start.lerp(finish, 0.67) + lateral * (rng.randf_range(-0.31, 0.31) * span + offset)
	var samples := maxi(2, ceili(span / TUNNEL_SAMPLE_SPACING))
	var points := PackedVector2Array()
	for index in samples + 1:
		var t := float(index) / float(samples)
		points.append(start.bezier_interpolate(left, right, finish, t))
	return points


static func _append_passage(result: Passage, section: PackedVector2Array, rng: RandomNumberGenerator,
		min_radius: float, max_radius: float) -> void:
	var phase := rng.randf_range(0.0, TAU)
	for index in section.size():
		var center := section[index]
		var radius := lerpf(min_radius, max_radius, 0.5 + 0.5 * sin(float(index) * 0.52 + phase))
		result.stations.append(Vector4(center.x, center.y, radius, radius * 1.13))


static func _build_field(passage: Passage, seed_value: int, rng: RandomNumberGenerator) -> CavernField:
	var field := CavernField.new()
	var footprint := Rect2(passage.points[0], Vector2.ZERO)
	for areas: Array in [passage.stations, passage.rooms]:
		for ellipse: Vector4 in areas:
			var center := Vector2(ellipse.x, ellipse.y)
			var size := Vector2(ellipse.z, ellipse.w)
			footprint = footprint.expand(center - size).expand(center + size)
	footprint = footprint.grow(3.4)
	field.origin = Vector3(footprint.position.x, -2.44, footprint.position.y)
	field.count = Vector3i(ceili(footprint.size.x / GRID_STEP) + 1, 23,
		ceili(footprint.size.y / GRID_STEP) + 1)
	field.layer = field.count.x * field.count.z
	field.wall.resize(field.layer)
	field.wall.fill(6.0)
	field.crown.resize(field.layer)
	field.crown.fill(3.1)
	field.noise.seed = seed_value & 0x7fffffff
	field.noise.frequency = 0.16
	field.noise.fractal_octaves = 3
	field.phase = rng.randf_range(0.0, TAU)
	for ellipse: Vector4 in passage.stations:
		_stamp_ellipse(field, ellipse, 0.80 + ellipse.z * 0.14)
	for ellipse: Vector4 in passage.rooms:
		_stamp_ellipse(field, ellipse, rng.randf_range(2.6, 3.6) + ellipse.z * 0.15)
	_sample_density(field)
	_stamp_formations(field, passage, rng)
	return field


static func _stamp_ellipse(field: CavernField, ellipse: Vector4, crown: float) -> void:
	var center := Vector2(ellipse.x, ellipse.y)
	var radius := Vector2(ellipse.z, ellipse.w)
	var local := center - Vector2(field.origin.x, field.origin.z)
	var minimum := Vector2i(((local - radius - Vector2.ONE * 2.0) / GRID_STEP).floor()).max(Vector2i.ZERO)
	var maximum := Vector2i(((local + radius + Vector2.ONE * 2.0) / GRID_STEP).ceil()).min(
		Vector2i(field.count.x - 1, field.count.z - 1))
	var scale := minf(radius.x, radius.y)
	for row in range(minimum.y, maximum.y + 1):
		for column in range(minimum.x, maximum.x + 1):
			var normalized_distance := ((Vector2(column, row) * GRID_STEP - local) / radius).length()
			var index := column + row * field.count.x
			field.wall[index] = minf(field.wall[index], (normalized_distance - 1.0) * scale)
			if normalized_distance < 1.05:
				var loft := smoothstep(0.0, 1.0, clampf(1.05 - normalized_distance * 0.88, 0.0, 1.0))
				field.crown[index] = maxf(field.crown[index], 3.0 + crown * loft)


static func _sample_density(field: CavernField) -> void:
	field.value.resize(field.layer * field.count.y)
	field.value.fill(4.0)
	for row in field.count.z:
		var z := field.origin.z + row * GRID_STEP
		for column in field.count.x:
			var index := column + row * field.count.x
			if field.wall[index] > 2.35:
				continue
			var x := field.origin.x + column * GRID_STEP
			var floor := field.floor_at(Vector2(x, z))
			var roof := floor + field.crown[index] + field.noise.get_noise_2d(x * 1.2 + 53.0, z * 1.4) * 0.76
			var side := field.wall[index] + field.noise.get_noise_2d(x * 1.65, z * 1.65 + 29.0) * 0.74
			for level in field.count.y:
				var y := field.origin.y + level * GRID_STEP
				var profile := (y - floor) / (roof - floor) * 2.0 - 1.0
				var flank := side + 0.70 * pow(absf(profile), 2.1)
				var ridge := field.noise.get_noise_3d(x * 1.19, y * 1.6, z * 1.19) * 0.50
				var vertical := maxf(floor - y, y - roof + ridge * 0.52)
				field.value[index + level * field.layer] = _smooth_max(vertical, flank + ridge, 1.05)


static func _stamp_formations(field: CavernField, passage: Passage, rng: RandomNumberGenerator) -> void:
	for room in range(1, passage.turns.size()):
		var center := passage.turns[room]
		for index in 12:
			var angle := rng.randf_range(0.0, TAU)
			var spire := center + Vector2.from_angle(angle) * rng.randf_range(2.25, 4.95)
			var separated := _clear_from_routes(passage, spire, 2.9)
			if separated and _outline_at(field, spire) < -1.05:
				var variation := rng.randi_range(0, 2)
				var radius := rng.randf_range(1.0, 1.55)
				# Flowstone joins the floor and ceiling in the largest chamber.
				_add_formation(field, spire, radius, 0 if room == 3 else variation, angle)
				break
		var offset := Vector2.from_angle(rng.randf_range(0.0, TAU)) * rng.randf_range(0.8, 2.1)
		if _outline_at(field, center + offset) < -1.15:
			_add_formation(field, center + offset, rng.randf_range(0.8, 1.48), 2, rng.randf_range(0.0, TAU))
		var fringe := center + offset.rotated(1.9) * 1.7
		if _outline_at(field, fringe) < -1.15:
			_add_formation(field, fringe, rng.randf_range(0.7, 1.0), 2, rng.randf_range(0.0, TAU))


static func _clear_from_routes(passage: Passage, point: Vector2, clearance: float) -> bool:
	for route: PackedVector2Array in [passage.points] + passage.side_routes:
		for index in route.size() - 1:
			var nearest := Geometry2D.get_closest_point_to_segment(point, route[index], route[index + 1])
			if point.distance_squared_to(nearest) < clearance * clearance:
				return false
	return true


static func _outline_at(field: CavernField, point: Vector2) -> float:
	return field.wall[_field_column(field, point)]


static func _field_column(field: CavernField, point: Vector2) -> int:
	var cell := Vector2i(((point - Vector2(field.origin.x, field.origin.z)) / GRID_STEP).round())
	return clampi(cell.x, 0, field.count.x - 1) + clampi(cell.y, 0, field.count.z - 1) * field.count.x


static func _add_formation(field: CavernField, center: Vector2, radius: float, kind: int, angle: float) -> void:
	var floor := field.floor_at(center)
	var roof := floor + field.crown[_field_column(field, center)]
	var bottom := roof - minf(1.8 + radius * 0.52, roof - floor - 2.65) if kind == 2 else floor - 0.5
	var top := floor + radius * 1.83 if kind == 1 else roof + 0.7
	var local := center - Vector2(field.origin.x, field.origin.z)
	var margin := Vector2.ONE * (radius + 1.9)
	var minimum := Vector2i(((local - margin) / GRID_STEP).floor()).max(Vector2i.ZERO)
	var maximum := Vector2i(((local + margin) / GRID_STEP).ceil()).min(
		Vector2i(field.count.x - 1, field.count.z - 1))
	var lean := Vector2.from_angle(angle) * (0.28 if kind == 0 else 0.42)
	for level in field.count.y:
		var y := field.origin.y + level * GRID_STEP
		if y < bottom - 0.75 or y > top + 0.75:
			continue
		var t := clampf((y - bottom) / (top - bottom), 0.0, 1.0)
		var taper := 1.0 - pow(sin(t * PI), 0.62) * 0.54
		match kind:
			1: taper = pow(1.0 - t, 1.34)
			2: taper = pow(t, 1.45)
		var ledge := radius * taper + sin((y - floor) * 3.3 + angle) * 0.071
		var shift := lean * sin(t * PI * 0.86)
		for row in range(minimum.y, maximum.y + 1):
			for column in range(minimum.x, maximum.x + 1):
				var point := (Vector2(column, row) * GRID_STEP - local - shift).rotated(-angle)
				var r := Vector2(point.x * 0.81, point.y * 1.18).length()
				var solid := minf(minf(y - bottom, top - y), ledge - r)
				var index := column + row * field.count.x + level * field.layer
				field.value[index] = _smooth_max(field.value[index], solid, 0.36)


static func _smooth_max(a: float, b: float, radius: float) -> float:
	var blend := maxf(radius - absf(a - b), 0.0) / radius
	return maxf(a, b) + blend * blend * radius * 0.25


static func _build_surface(field: CavernField) -> CavernSurface:
	var result := CavernSurface.new()
	var cube := PackedInt32Array()
	cube.resize(8)
	var row_stride := field.count.x
	var layer := field.layer
	for level in field.count.y - 1:
		for row in field.count.z - 1:
			var base := level * layer + row * row_stride
			for column in field.count.x - 1:
				var index := base + column
				var solid := field.value[index] >= 0.0
				if (field.value[index + 1] >= 0.0) == solid and (field.value[index + row_stride] >= 0.0) == solid \
						and (field.value[index + row_stride + 1] >= 0.0) == solid \
						and (field.value[index + layer] >= 0.0) == solid \
						and (field.value[index + layer + 1] >= 0.0) == solid \
						and (field.value[index + layer + row_stride] >= 0.0) == solid \
						and (field.value[index + layer + row_stride + 1] >= 0.0) == solid:
					continue
				cube[0] = index
				cube[1] = index + 1
				cube[2] = index + row_stride
				cube[3] = index + row_stride + 1
				cube[4] = index + layer
				cube[5] = index + layer + 1
				cube[6] = index + layer + row_stride
				cube[7] = index + layer + row_stride + 1
				for tetrahedron: Vector4i in CUBE_TETRAHEDRA:
					_add_tetrahedron(field, result, Vector4i(cube[tetrahedron.x], cube[tetrahedron.y],
						cube[tetrahedron.z], cube[tetrahedron.w]))
	return result


static func _add_tetrahedron(field: CavernField, surface: CavernSurface, tetrahedron: Vector4i) -> void:
	var air := Vector4i.ZERO
	var stone := Vector4i.ZERO
	var air_count := 0
	var stone_count := 0
	for corner in 4:
		var index := tetrahedron[corner]
		if field.value[index] < 0.0:
			air[air_count] = index
			air_count += 1
		else:
			stone[stone_count] = index
			stone_count += 1
	if air_count == 0 or stone_count == 0:
		return
	var air_point := field.index_to_point(air.x)
	if air_count == 2:
		var a := surface.vertex_at(field, air.x, stone.x)
		var b := surface.vertex_at(field, air.x, stone.y)
		var c := surface.vertex_at(field, air.y, stone.y)
		var d := surface.vertex_at(field, air.y, stone.x)
		surface.add_face(a, b, c, air_point)
		surface.add_face(a, c, d, air_point)
	else:
		var singleton := air.x if air_count == 1 else stone.x
		var other := stone if air_count == 1 else air
		surface.add_face(surface.vertex_at(field, singleton, other.x),
			surface.vertex_at(field, singleton, other.y), surface.vertex_at(field, singleton, other.z), air_point)


static func _place_lights(root: Node3D, passage: Passage, field: CavernField) -> void:
	var light_root := Node3D.new()
	light_root.name = "CaveLights"
	root.add_child(light_root)
	for index in passage.turns.size():
		var center := passage.turns[index]
		var next := passage.turns[mini(index + 1, passage.turns.size() - 1)]
		var direction := next - center if next != center else center - passage.turns[index - 1]
		var side := direction.orthogonal().normalized() * (1.0 if index % 2 == 0 else -1.0)
		var placement := center + side * (1.2 if index == 0 else 2.45)
		# Practical warm pools give the passages a readable route and leave the high crevices dark.
		var pot := VOTIVES.instantiate() as Node3D
		pot.position = Vector3(placement.x, field.floor_at(placement) + 0.05, placement.y)
		light_root.add_child(pot)
		var candle := pot.get_node("Candlelight") as OmniLight3D
		candle.position.y += 1.30
		candle.omni_range = 10.1 if index > 0 else 8.0
		candle.omni_attenuation = 0.88
		candle.light_energy = 1.76 if index > 0 else 1.45
		candle.light_color = Color(1.0, 0.73, 0.52)
		var fill := OmniLight3D.new()
		fill.position = Vector3(center.x - side.x * 2.3, field.floor_at(center) + 2.9, center.y - side.y * 2.3)
		fill.omni_range = 14.0
		fill.omni_attenuation = 1.0
		fill.light_color = Color(0.68, 0.77, 0.86)
		fill.light_energy = 1.32 if index == 3 else 0.94
		light_root.add_child(fill)
	var side_fill := OmniLight3D.new()
	var branch := passage.side_room
	side_fill.position = Vector3(branch.x, field.floor_at(branch) + 2.45, branch.y)
	side_fill.omni_range = 9.0
	side_fill.light_color = Color(0.70, 0.75, 0.63)
	side_fill.light_energy = 1.0
	light_root.add_child(side_fill)
