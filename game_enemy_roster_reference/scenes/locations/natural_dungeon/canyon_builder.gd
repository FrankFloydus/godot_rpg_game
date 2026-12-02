extends RefCounted
## Builds an open, seeded ravine from continuous floor and rock surfaces.

const FLOOR_COLUMNS := 22
const CLIFF_RINGS := 32
const ROCK_SLICES := 40
const ROCK_RINGS := 18
const FLOOR_STEP := 0.88
const WORLD_LAYER := 1


class Section:
	var distance := 0.0
	var center := 0.0
	var elevation := 0.0
	var left := 0.0
	var right := 0.0
	var left_cliff := 0.0
	var right_cliff := 0.0


class RockStack:
	var center := Vector2.ZERO
	var breadth := 0.0
	var length := 0.0
	var height := 0.0
	var tilt := Vector2.ZERO
	var phase := 0.0


class Layout:
	var stations: Array[Section] = []
	var length := 0.0
	var noise: FastNoiseLite
	var stack: RockStack
	var preferred_side := 1.0


static func build(root: Node3D, seed_value: int, materials: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var layout := _plan_layout(rng)
	var floor := _build_floor(root, layout, materials["canyon_floor"])
	_build_cliffs(root, layout, floor, materials["canyon_rock"])
	_build_rock(root, layout, layout.stack, "ErosionStack", materials["canyon_rock"])
	_build_talus(root, layout, rng, materials["canyon_rock"])

	var route := PackedVector3Array()
	var alternate_route := PackedVector3Array()
	var travel := layout.length - 12.0
	var checkpoints := ceili(travel / 2.4)
	for index in range(checkpoints + 1):
		var distance := 6.0 + travel * float(index) / checkpoints
		route.append(_path_point(layout, distance, layout.preferred_side))
		alternate_route.append(_path_point(layout, distance, -layout.preferred_side))
	var facing := (route[1] - route[0]).slide(Vector3.UP).normalized()
	return {
		"spawn": route[0],
		"facing": facing,
		"exit": route[-1],
		"route": route,
		"alternate_route": alternate_route,
		"locations": [route[0], _path_point(layout, -layout.stack.center.y, layout.preferred_side), route[-1]],
	}


static func _plan_layout(rng: RandomNumberGenerator) -> Layout:
	var layout := Layout.new()
	layout.noise = FastNoiseLite.new()
	layout.noise.seed = rng.randi()
	layout.noise.frequency = 0.13
	layout.noise.fractal_octaves = 3
	var station_count := rng.randi_range(10, 12)
	var fork_index := rng.randi_range(4, 6)
	var first_basin := rng.randi_range(1, 2)
	var final_basin := rng.randi_range(station_count - 4, station_count - 3)
	var center := 0.0
	var elevation := 0.0
	var direction := 1.0 if rng.randf() < 0.5 else -1.0
	for index in station_count:
		var station := Section.new()
		station.distance = layout.length
		station.center = center
		station.elevation = elevation
		var narrow := index in [0, first_basin + 1, station_count - 2, station_count - 1]
		var basin := index in [first_basin, fork_index, final_basin]
		var width := rng.randf_range(3.2, 5.2)
		if narrow:
			width = rng.randf_range(2.45, 3.3)
		if basin:
			width = rng.randf_range(8.7, 11.6)
		station.left = width * rng.randf_range(0.82, 1.13)
		station.right = width * rng.randf_range(0.85, 1.25)
		station.left_cliff = rng.randf_range(13.0, 27.0)
		station.right_cliff = rng.randf_range(14.0, 26.0)
		layout.stations.append(station)
		if index == station_count - 1:
			break
		layout.length += rng.randf_range(9.4, 13.0)
		if rng.randf() < 0.47 or absf(center) > 10.0:
			direction = -direction
		center += rng.randf_range(2.9, 6.3) * direction
		elevation += rng.randf_range(-0.75, 1.25)

	var fork := layout.stations[fork_index]
	var stack := RockStack.new()
	stack.center = Vector2(fork.center + rng.randf_range(-0.85, 0.85), -fork.distance)
	stack.breadth = rng.randf_range(2.1, 3.0)
	stack.length = rng.randf_range(4.0, 5.5)
	stack.height = rng.randf_range(9.0, 14.0)
	stack.tilt = Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-1.3, 1.3))
	stack.phase = rng.randf_range(0.0, TAU)
	layout.stack = stack
	layout.preferred_side = 1.0 if rng.randf() < 0.5 else -1.0
	return layout


static func _sample(layout: Layout, distance: float) -> Section:
	var index := 0
	while index + 2 < layout.stations.size() and layout.stations[index + 1].distance < distance:
		index += 1
	var low := layout.stations[index]
	var high := layout.stations[index + 1]
	var weight := smoothstep(0.0, 1.0, inverse_lerp(low.distance, high.distance, distance))
	var section := Section.new()
	section.distance = distance
	section.center = lerpf(low.center, high.center, weight)
	section.elevation = lerpf(low.elevation, high.elevation, weight)
	section.left = lerpf(low.left, high.left, weight)
	section.right = lerpf(low.right, high.right, weight)
	section.left_cliff = lerpf(low.left_cliff, high.left_cliff, weight)
	section.right_cliff = lerpf(low.right_cliff, high.right_cliff, weight)

	var stack := layout.stack
	var fork_weight := 1.0 - smoothstep(stack.length + 2.0, stack.length + 8.0, absf(distance + stack.center.y))
	var left_clearance := stack.breadth + 4.25 + maxf(0.0, section.center - stack.center.x)
	var right_clearance := stack.breadth + 4.55 + maxf(0.0, stack.center.x - section.center)
	section.left = maxf(section.left, lerpf(section.left, left_clearance, fork_weight))
	section.right = maxf(section.right, lerpf(section.right, right_clearance, fork_weight))
	return section


static func _floor_height(layout: Layout, section: Section, x: float) -> float:
	var relative := x - section.center
	var width := section.right if relative >= 0.0 else section.left
	var bank := smoothstep(0.64, 1.0, absf(relative) / width)
	var ridges := layout.noise.get_noise_2d(x * 0.69, -section.distance * 0.82)
	var gravel := layout.noise.get_noise_2d(x * 2.1 + 34.0, -section.distance * 2.1) * 0.11
	return section.elevation + ridges * 0.42 + gravel + bank * (0.66 + ridges * 0.39)


static func _path_point(layout: Layout, distance: float, side: float) -> Vector3:
	var section := _sample(layout, distance)
	var stack := layout.stack
	var split := 1.0 - smoothstep(stack.length + 0.85, stack.length + 7.0, absf(distance + stack.center.y))
	var x := lerpf(section.center, stack.center.x + side * (stack.breadth + 1.85), split)
	return Vector3(x, _floor_height(layout, section, x), -distance)


static func _build_floor(root: Node3D, layout: Layout, material: Material) -> PackedVector3Array:
	var grid := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var rows := ceili(layout.length / FLOOR_STEP)
	var stride := FLOOR_COLUMNS + 1
	for row in range(rows + 1):
		var distance := layout.length * float(row) / rows
		var section := _sample(layout, distance)
		for column in stride:
			var lateral := 2.0 * float(column) / FLOOR_COLUMNS - 1.0
			var width := section.right if lateral >= 0.0 else section.left
			var x := section.center + lateral * width
			grid.append(Vector3(x, _floor_height(layout, section, x), -distance))
			uv.append(Vector2(x, -distance) * 0.42)
			if row < rows and column < FLOOR_COLUMNS:
				var a := row * stride + column
				indices.append_array(PackedInt32Array([a, a + stride, a + 1, a + 1, a + stride, a + stride + 1]))
	_add_surface(root, "RavineFloor", grid, uv, indices, material)

	var rim := PackedVector3Array()
	for row in rows:
		rim.append(grid[row * stride])
	for column in FLOOR_COLUMNS:
		rim.append(grid[rows * stride + column])
	for row in range(rows, 0, -1):
		rim.append(grid[row * stride + FLOOR_COLUMNS])
	for column in range(FLOOR_COLUMNS, 0, -1):
		rim.append(grid[column])
	return rim


static func _build_cliffs(root: Node3D, layout: Layout, rim: PackedVector3Array, material: Material) -> void:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var columns := rim.size()
	var arc := 0.0
	var perimeter := PackedFloat32Array([0.0])
	var outward_vectors := PackedVector3Array()
	var cliff_heights := PackedFloat32Array()
	var shoulders := PackedFloat32Array()
	for index in columns:
		var base := rim[index]
		var next := rim[(index + 1) % columns]
		var section := _sample(layout, -base.z)
		var mix_sides := clampf((base.x - section.center + section.left) / (section.left + section.right), 0.0, 1.0)
		outward_vectors.append(_cliff_outward(layout.length, section.distance, mix_sides))
		var shoulder := layout.noise.get_noise_2d(base.x * 0.92 + 25.0, base.z * 0.37)
		shoulders.append(shoulder)
		cliff_heights.append(lerpf(section.left_cliff, section.right_cliff, mix_sides) + shoulder * 4.5)
		arc += base.distance_to(next)
		perimeter.append(arc)
	var stride := columns + 1
	for ring in range(CLIFF_RINGS + 3):
		var level := minf(1.0, float(ring) / CLIFF_RINGS)
		var plateau := maxf(0.0, float(ring - CLIFF_RINGS) * 0.5)
		var roughness := smoothstep(0.0, 0.2, level)
		for column in stride:
			var index := column % columns
			var base := rim[index]
			var outward := outward_vectors[index]
			var shoulder := shoulders[index]
			var height := cliff_heights[index]
			var y := level * height
			var relief := layout.noise.get_noise_3d(base.x * 0.95, y * 0.94 + 8.0, base.z * 0.76)
			var fissure := layout.noise.get_noise_2d(base.x * 2.3 + base.z * 1.27, y * 0.31)
			var bedding := sin(y * 1.18 + base.x * 0.22 + base.z * 0.10 + shoulder * 1.3)
			var layered := (relief * 2.1 + fissure * 0.95 + bedding * 0.41) * roughness
			var splay := height * (0.17 * pow(level, 0.73) + 0.14 * pow(level, 5.7))
			var offset := splay + layered + plateau * (6.2 + shoulder * 2.3)
			vertices.append(base + outward * offset + Vector3.UP * (y - plateau * (0.23 + shoulder * 0.17)))
			uv.append(Vector2(perimeter[column], base.y + y + plateau * 5.0) * 0.36)
			if column < columns and ring < CLIFF_RINGS + 2:
				var a := ring * stride + column
				indices.append_array(PackedInt32Array([a, a + stride, a + 1, a + 1, a + stride, a + stride + 1]))
	_add_surface(root, "ContinuousCliffs", vertices, uv, indices, material, stride)


static func _cliff_outward(length: float, distance: float, width_fraction: float) -> Vector3:
	# A local wall normal can reverse longitudinal ordering when the crest expands at tight bends.
	# Sweep across the valley sides and round the end caps while keeping station order.
	var cap_distance := minf(distance, length - distance)
	var cap_sign := 1.0 if distance < length * 0.5 else -1.0
	var across := width_fraction * 2.0 - 1.0
	if cap_distance < 0.002:
		return Vector3(across * across * across * 0.78, 0.0, cap_sign).normalized()
	var side := 1.0 if across > 0.0 else -1.0
	var cap_blend := 1.0 - smoothstep(0.0, 4.5, cap_distance)
	return Vector3(side, 0.0, cap_sign * cap_blend / 0.78).normalized()


static func _build_rock(root: Node3D, layout: Layout, rock: RockStack, title: String, material: Material) -> void:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var section := _sample(layout, -rock.center.y)
	var floor_y := _floor_height(layout, section, rock.center.x)
	var stride := ROCK_SLICES + 1
	for ring in range(ROCK_RINGS + 1):
		var level := float(ring) / ROCK_RINGS
		var shoulder := 1.0 - level * 0.31 - 0.17 * smoothstep(0.74, 1.0, level)
		var taper := shoulder * sqrt(maxf(0.004, 1.0 - pow(level, 7.0)))
		for column in stride:
			var angle := TAU * float(column % ROCK_SLICES) / ROCK_SLICES
			var phase := angle + rock.phase
			var erosion := sin(3.0 * phase + level * 1.6) * 0.105 + cos(5.0 * phase - 0.8) * 0.076
			var strata := sin(level * rock.height * 2.7 + sin(phase) * 0.62) * 0.046
			var radius := taper * (1.0 + erosion + strata)
			var position := rock.center + Vector2(cos(angle) * rock.breadth, sin(angle) * rock.length) * radius
			position += rock.tilt * (level * level)
			var ground_blend := smoothstep(0.0, 0.30, level)
			var rim_floor := _floor_height(layout, _sample(layout, -position.y), position.x)
			var crown := sin(phase * 2.0) * 0.28 + cos(phase) * 0.43
			var y := lerpf(rim_floor - 0.14, floor_y, ground_blend) + rock.height * level + taper * crown * ground_blend
			vertices.append(Vector3(position.x, y, position.y))
			uv.append(Vector2(TAU * rock.breadth * float(column) / ROCK_SLICES, y) * 0.37)
			if column < ROCK_SLICES and ring < ROCK_RINGS:
				var a := ring * stride + column
				indices.append_array(PackedInt32Array([a, a + 1, a + stride, a + 1, a + stride + 1, a + stride]))
	var center := vertices.size()
	vertices.append(Vector3(rock.center.x + rock.tilt.x, floor_y + rock.height, rock.center.y + rock.tilt.y))
	uv.append(Vector2.ZERO)
	for column in ROCK_SLICES:
		var edge := ROCK_RINGS * stride + column
		indices.append_array(PackedInt32Array([center, edge, edge + 1]))
	_add_surface(root, title, vertices, uv, indices, material, stride)


static func _build_talus(root: Node3D, layout: Layout, rng: RandomNumberGenerator, material: Material) -> void:
	for index in layout.stations.size():
		var section := layout.stations[index]
		if index == 0 or index == layout.stations.size() - 1 or absf(section.distance + layout.stack.center.y) < 16.0:
			continue
		for side in [-1.0, 1.0]:
			var width := section.right if side > 0.0 else section.left
			if width < 4.5 or rng.randf() < 0.27:
				continue
			var rock := RockStack.new()
			rock.center = Vector2(section.center + side * width * rng.randf_range(0.83, 0.94),
				-section.distance + rng.randf_range(-1.1, 1.1))
			rock.breadth = rng.randf_range(0.82, 1.34)
			rock.length = rng.randf_range(1.4, 2.65)
			rock.height = rng.randf_range(1.25, 2.8)
			rock.tilt = Vector2(side * rng.randf_range(0.0, 0.3), rng.randf_range(-0.45, 0.45))
			rock.phase = rng.randf_range(0.0, TAU)
			_build_rock(root, layout, rock, "Talus_%d_%s" % [index, "E" if side > 0.0 else "W"], material)


static func _add_surface(root: Node3D, title: String, vertices: PackedVector3Array, uv: PackedVector2Array,
		indices: PackedInt32Array, material: Material, closed_stride := 0) -> void:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for index in range(0, indices.size(), 3):
		var a := indices[index]
		var b := indices[index + 1]
		var c := indices[index + 2]
		var normal := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
	if closed_stride > 0:
		for index in range(0, vertices.size() - (closed_stride - 1), closed_stride):
			var seam := index + closed_stride - 1
			var combined := normals[index] + normals[seam]
			normals[index] = combined
			normals[seam] = combined
	for index in normals.size():
		normals[index] = normals[index].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material is StandardMaterial3D and not material.uv1_triplanar:
		var surface := SurfaceTool.new()
		surface.create_from(mesh, 0)
		surface.generate_tangents()
		mesh = surface.commit()
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = mesh
	visual.material_override = material
	root.add_child(visual)
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	visual.add_child(body)
