extends RefCounted
## Generates the wooded fen from connected banks and irregular, open basin islands.

const Dressing := preload("res://scenes/locations/natural_dungeon/fen_dressing.gd")
const BasinWater := preload("res://shared/world/water/basin_water.tscn")
const GRID_STEP := 0.82
const HALF_WIDTH := 43.0


class Bank:
	var start: Vector2
	var span: Vector2
	var span_squared: float
	var radius: float
	var center: Vector2
	var half_bounds: Vector2

	func _init(a: Vector2, b: Vector2, width: float) -> void:
		start = a
		span = b - a
		span_squared = span.length_squared()
		radius = width
		center = (a + b) * 0.5
		half_bounds = span.abs() * 0.5 + Vector2.ONE * (width * 1.42 + 0.5)

	func distance_to(point: Vector2) -> float:
		var offset := point - start
		return (offset - span * clampf(offset.dot(span) / span_squared, 0.0, 1.0)).length()


class Island:
	var center: Vector2
	var radii: Vector2
	var tilt: float
	var height: float

	func _init(point: Vector2, size: Vector2, angle: float, lift: float) -> void:
		center = point
		radii = size
		tilt = angle
		height = lift


class Basin:
	var surface_noise: FastNoiseLite
	var shore_noise: FastNoiseLite
	var banks: Array[Bank] = []
	var islands: Array[Island] = []
	var near_edge := 23.0
	var far_edge := -107.0
	var columns := 0
	var rows := 0
	var step := Vector2.ZERO
	var low := Vector2.ZERO
	var heights := PackedFloat32Array()

	func _init(seed_value: int) -> void:
		surface_noise = FastNoiseLite.new()
		surface_noise.seed = seed_value
		surface_noise.frequency = 0.19
		surface_noise.fractal_octaves = 3
		shore_noise = FastNoiseLite.new()
		shore_noise.seed = seed_value ^ 79213
		shore_noise.frequency = 0.062
		shore_noise.fractal_octaves = 3

	func sample(point: Vector2) -> Vector2:
		var wave := surface_noise.get_noise_2dv(point)
		var coast := shore_noise.get_noise_2dv(point)
		var offset := Vector2(coast, shore_noise.get_noise_2d(point.x + 98.0, point.y - 42.0))
		var distorted := point + offset * 1.75
		var strength := 0.0
		var track := 1.7
		for bank: Bank in banks:
			var delta := (distorted - bank.center).abs()
			if delta.x > bank.half_bounds.x or delta.y > bank.half_bounds.y:
				continue
			var fraction := bank.distance_to(distorted) / bank.radius
			track = minf(track, fraction)
			strength = maxf(strength, 1.0 - smoothstep(0.53, 1.43, fraction))
		for island: Island in islands:
			var local := distorted - island.center
			if local.length_squared() > pow(maxf(island.radii.x, island.radii.y) * 1.6, 2):
				continue
			var radial := (local.rotated(island.tilt) / island.radii).length()
			var fill := 1.0 - smoothstep(0.42, 1.33, radial)
			strength = maxf(strength, fill * island.height)
		var border := minf(HALF_WIDTH - absf(point.x), minf(point.y - far_edge, near_edge - point.y))
		var rim := (1.0 - smoothstep(1.0, 7.8 + coast * 2.5, border)) * (5.8 + coast * 2.15)
		var height := -1.10 + strength * 1.74 + wave * 0.20 + coast * 0.12 + rim
		var moss := smoothstep(-0.02, 0.65, height + wave * 0.18)
		moss *= lerpf(0.26, 1.0, smoothstep(0.35, 0.98, track + wave * 0.17))
		return Vector2(height, moss)

	func floor_at(point: Vector2) -> float:
		var grid := (point - low) / step
		var x := clampi(floori(grid.x), 0, columns - 2)
		var z := clampi(floori(grid.y), 0, rows - 2)
		var local := (grid - Vector2(x, z)).clamp(Vector2.ZERO, Vector2.ONE)
		var a := heights[z * columns + x]
		var b := heights[z * columns + x + 1]
		var c := heights[(z + 1) * columns + x]
		var d := heights[(z + 1) * columns + x + 1]
		# Use the same triangle diagonal as the render and collision mesh.
		if local.x + local.y <= 1.0:
			return a + (b - a) * local.x + (c - a) * local.y
		return d + (c - d) * (1.0 - local.x) + (b - d) * (1.0 - local.y)


static func build(root: Node3D, seed_value: int, materials: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var basin := Basin.new(seed_value)
	var centers := _island_centers(rng)
	var start := centers[0]
	var finish := centers[-1]
	basin.far_edge = finish.y - 17.0
	var main_route := _curve(centers)
	_add_banks(basin, main_route, rng, 2.95, 3.75)
	for i in centers.size():
		var extent := Vector2(rng.randf_range(5.25, 8.8), rng.randf_range(4.5, 7.2))
		if i == 0 or i == centers.size() - 1:
			extent = Vector2(5.1, 4.5)
		basin.islands.append(Island.new(centers[i], extent, rng.randf_range(-1.1, 1.1), rng.randf_range(1.06, 1.25)))

	var fork := _fork_route(centers, rng)
	var fork_curve := _curve(fork)
	_add_banks(basin, fork_curve, rng, 2.85, 3.45)
	basin.islands.append(Island.new(fork[1], Vector2(7.5, 6.7), rng.randf_range(-1.0, 1.0), 1.17))
	_add_spur(basin, centers, rng)
	_build_terrain(root, basin, materials.get("swamp_ground", materials.get("swamp_mud")))
	var water := _add_water(root, basin, materials.get("swamp_water"))
	var routes: Array[PackedVector2Array] = [main_route, fork_curve]
	Dressing.build(root, basin, routes, centers, seed_value ^ 91821, materials)

	var route := _to_floor(main_route, basin)
	var facing := (route[2] - route[0]).slide(Vector3.UP).normalized()
	return {
		"spawn": route[0],
		"facing": facing,
		"exit": route[-1],
		"route": route,
		"alternate_route": _to_floor(fork_curve, basin),
		"locations": _to_floor(centers, basin),
		"water_volume": water,
	}


static func _island_centers(rng: RandomNumberGenerator) -> PackedVector2Array:
	var centers := PackedVector2Array([Vector2(0.0, 8.0)])
	var point := centers[0]
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	for i in range(1, rng.randi_range(7, 8)):
		var swing := rng.randf_range(5.9, 14.0) * side
		point.x = clampf(point.x + swing + rng.randf_range(-3.1, 3.1), -22.0, 22.0)
		point.y -= rng.randf_range(13.0, 19.0)
		centers.append(point)
		if rng.randf() < 0.79 or absf(point.x) > 17.0:
			side *= -1.0
	return centers


static func _curve(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array([points[0]])
	for i in range(points.size() - 1):
		var start := points[i]
		var finish := points[i + 1]
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 2, points.size() - 1)]
		var count := maxi(2, ceili(start.distance_to(finish) / 2.0))
		for sample in range(1, count + 1):
			result.append(start.cubic_interpolate(finish, before, after, float(sample) / count))
	return result


static func _add_banks(basin: Basin, route: PackedVector2Array, rng: RandomNumberGenerator,
		narrowest: float, widest: float) -> void:
	var width := rng.randf_range(narrowest, widest)
	for i in range(route.size() - 1):
		if i % 4 == 0:
			width = rng.randf_range(narrowest, widest)
		basin.banks.append(Bank.new(route[i], route[i + 1], width))


static func _fork_route(centers: PackedVector2Array, rng: RandomNumberGenerator) -> PackedVector2Array:
	var at := rng.randi_range(1, centers.size() - 4)
	var start := centers[at]
	var finish := centers[at + 2]
	var mid := centers[at + 1]
	var side := -1.0 if mid.x - start.lerp(finish, 0.5).x > 0 else 1.0
	if absf(mid.x) > 12.0:
		side = -signf(mid.x)
	var first := start.lerp(finish, 0.32)
	var second := start.lerp(finish, 0.67)
	first.x = clampf(first.x + side * rng.randf_range(15.0, 21.0), -32.0, 32.0)
	second.x = clampf(second.x + side * rng.randf_range(11.0, 18.0), -32.0, 32.0)
	return PackedVector2Array([start, first, second, finish])


static func _add_spur(basin: Basin, centers: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var at := rng.randi_range(2, centers.size() - 2)
	var start := centers[at]
	var side := -1.0 if start.x > 0 else 1.0
	var end := start + Vector2(side * rng.randf_range(9.0, 13.0), rng.randf_range(-7.0, -3.0))
	var spur := _curve(PackedVector2Array([start, start.lerp(end, 0.48) + Vector2(0.0, 2.8), end]))
	_add_banks(basin, spur, rng, 2.05, 2.4)
	basin.islands.append(Island.new(end, Vector2(4.6, 4.0), rng.randf_range(-0.8, 0.8), 1.04))


static func _build_terrain(root: Node3D, basin: Basin, material: Material) -> void:
	basin.low = Vector2(-HALF_WIDTH, basin.far_edge)
	var size := Vector2(HALF_WIDTH * 2.0, basin.near_edge - basin.far_edge)
	basin.columns = ceili(size.x / GRID_STEP) + 1
	basin.rows = ceili(size.y / GRID_STEP) + 1
	basin.step = size / Vector2(basin.columns - 1, basin.rows - 1)
	var total := basin.columns * basin.rows
	basin.heights.resize(total)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var colors := PackedColorArray()
	positions.resize(total)
	normals.resize(total)
	uv.resize(total)
	colors.resize(total)
	for z in basin.rows:
		for x in basin.columns:
			var index := z * basin.columns + x
			var point := basin.low + Vector2(x, z) * basin.step
			var field := basin.sample(point)
			basin.heights[index] = field.x
			positions[index] = Vector3(point.x, field.x, point.y)
			uv[index] = point * 0.28
			colors[index] = Color(field.y, 0.0, 0.0, 1.0)

	var indices := PackedInt32Array()
	indices.resize((basin.columns - 1) * (basin.rows - 1) * 6)
	var triangle := 0
	for z in basin.rows:
		for x in basin.columns:
			var index := z * basin.columns + x
			var left := basin.heights[index - mini(1, x)]
			var right := basin.heights[index + mini(1, basin.columns - 1 - x)]
			var back := basin.heights[index - mini(1, z) * basin.columns]
			var front := basin.heights[index + mini(1, basin.rows - 1 - z) * basin.columns]
			normals[index] = Vector3((left - right) / (basin.step.x * 2.0),
				1.0, (back - front) / (basin.step.y * 2.0)).normalized()
			if x < basin.columns - 1 and z < basin.rows - 1:
				indices[triangle] = index
				indices[triangle + 1] = index + 1
				indices[triangle + 2] = index + basin.columns
				indices[triangle + 3] = index + 1
				indices[triangle + 4] = index + basin.columns + 1
				indices[triangle + 5] = index + basin.columns
				triangle += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "FenBasin"
	floor_mesh.mesh = surface
	floor_mesh.material_override = material
	root.add_child(floor_mesh)
	var floor_body := StaticBody3D.new()
	floor_body.name = "FenTerrain"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	root.add_child(floor_body)
	var collision := CollisionShape3D.new()
	collision.shape = surface.create_trimesh_shape()
	floor_body.add_child(collision)


static func _add_water(root: Node3D, basin: Basin, material: Material) -> Node3D:
	var water := BasinWater.instantiate() as Node3D
	water.name = "StillWater"
	var size := Vector2(HALF_WIDTH * 2.0 - 4.0, basin.near_edge - basin.far_edge - 4.0)
	water.set("extent", Vector3(size.x, 1.65, size.y))
	water.position = Vector3(0, 0, (basin.far_edge + basin.near_edge) * 0.5)
	var surface := water.get_node("Surface") as MeshInstance3D
	if material != null:
		surface.material_override = material
	(water.get_node("BasinBounce") as OmniLight3D).hide()
	var plane := surface.mesh.duplicate() as PlaneMesh
	plane.subdivide_width = ceili(size.x)
	plane.subdivide_depth = ceili(size.y)
	surface.mesh = plane
	root.add_child(water)
	return water

static func _to_floor(points: PackedVector2Array, basin: Basin) -> PackedVector3Array:
	var world := PackedVector3Array()
	for point in points:
		world.append(Vector3(point.x, basin.floor_at(point), point.y))
	return world
