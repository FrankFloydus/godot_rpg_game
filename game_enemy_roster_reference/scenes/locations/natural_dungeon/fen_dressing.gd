extends RefCounted
## Curved, seeded vegetation and outcrop batches for the wooded fen.

const BARK_CLEARANCE := 2.45
const EDGE_MARGIN := 2.0


class Batch:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()

	func _vertex(point: Vector3, normal: Vector3, coord: Vector2) -> void:
		positions.append(point)
		normals.append(normal)
		uv.append(coord)

	func tube(path: PackedVector3Array, radii: PackedFloat32Array, sides: int, shape_phase: float) -> void:
		# Extra rings round substantial boughs and trunk bends. Thin stems retain their simple form.
		if radii[0] >= 0.095:
			var round_path := PackedVector3Array([path[0]])
			var round_radii := PackedFloat32Array([radii[0]])
			for i in range(path.size() - 1):
				var before := path[maxi(i - 1, 0)]
				var after := path[mini(i + 2, path.size() - 1)]
				round_path.append(path[i].cubic_interpolate(path[i + 1], before, after, 0.5))
				round_path.append(path[i + 1])
				round_radii.append(lerpf(radii[i], radii[i + 1], 0.5))
				round_radii.append(radii[i + 1])
			path = round_path
			radii = round_radii
		var first := positions.size()
		var length_along := 0.0
		var carried_axis := Vector3.ZERO
		for ring in path.size():
			var a := path[maxi(ring - 1, 0)]
			var b := path[mini(ring + 1, path.size() - 1)]
			var axis := (b - a).normalized()
			if ring > 0:
				length_along += path[ring].distance_to(path[ring - 1])
			if ring == 0:
				carried_axis = Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.68 else Vector3.FORWARD
			carried_axis = (carried_axis - axis * axis.dot(carried_axis)).normalized()
			var across := axis.cross(carried_axis)
			for i in sides + 1:
				var u := float(i) / sides
				var angle := u * TAU
				var radial := carried_axis * cos(angle) + across * sin(angle)
				var rib := 1.0 + 0.105 * cos(angle * 4.0 + shape_phase + ring * 0.20)
				_vertex(path[ring] + radial * radii[ring] * rib, radial, Vector2(u, length_along))
				if ring > 0 and i < sides:
					var v := first + ring * (sides + 1) + i
					var previous := v - (sides + 1)
					indices.append_array(PackedInt32Array([previous, v, previous + 1, previous + 1, v, v + 1]))

	func blade(base: Vector3, lean: Vector3, height: float, width: float, curl: float) -> void:
		var right := Vector3(-lean.z, 0.0, lean.x).normalized()
		for back_face in [false, true]:
			var first := positions.size()
			for row in 5:
				var t := float(row) / 4.0
				var edge := right * (width * (1.0 - ease(t, 1.5)) + 0.002)
				var at := base + Vector3.UP * (height * (t - t * t * curl)) + lean * t * t
				var tangent := Vector3.UP * (height * (1.0 - t * curl * 2.0)) + lean * (t * 2.0)
				var normal := right.cross(tangent).normalized()
				if back_face:
					normal = -normal
				_vertex(at - edge, normal, Vector2(0, t))
				_vertex(at + edge, normal, Vector2(1, t))
				if row > 0:
					var v := first + row * 2
					if back_face:
						indices.append_array(PackedInt32Array([v - 2, v - 1, v, v - 1, v + 1, v]))
					else:
						indices.append_array(PackedInt32Array([v - 2, v, v - 1, v - 1, v, v + 1]))

	func boulder(origin: Vector3, size: Vector3, phase: float) -> void:
		const SIDES := 16
		const RINGS := 11
		var first := positions.size()
		for ring in RINGS + 1:
			var v := float(ring) / RINGS
			var polar := lerpf(0.012, PI - 0.012, v)
			for side in SIDES + 1:
				var u := float(side) / SIDES
				var angle := u * TAU
				var radial := Vector3(sin(polar) * cos(angle), cos(polar), -sin(polar) * sin(angle))
				var grain := 1.0 + sin(angle * 3.0 + phase + v * 3.0) * 0.12 + cos(v * 12.5 + phase) * 0.09
				var point := radial * size * grain
				point.x += sin(v * 4.0 + phase) * size.x * 0.20
				_vertex(origin + point, (radial / size).normalized(), Vector2(u, v))
				if ring > 0 and side < SIDES:
					var next := first + ring * (SIDES + 1) + side
					var last := next - (SIDES + 1)
					indices.append_array(PackedInt32Array([last, last + 1, next, next, last + 1, next + 1]))

	func show(parent: Node3D, label: String, material: Material, shadows: bool) -> void:
		if indices.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var rendered := MeshInstance3D.new()
		rendered.name = label
		rendered.mesh = mesh
		rendered.material_override = material
		if not shadows:
			rendered.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rendered)


static func build(root: Node3D, basin: RefCounted, routes: Array[PackedVector2Array],
		clearings: PackedVector2Array, seed_value: int, materials: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := Batch.new()
	var grass := Batch.new()
	var stones := Batch.new()
	var collision := StaticBody3D.new()
	collision.name = "FenObstacles"
	collision.collision_layer = 1
	collision.collision_mask = 0
	root.add_child(collision)

	var trees := PackedVector2Array()
	for clearing in clearings:
		for i in rng.randi_range(16, 23):
			var angle := rng.randf_range(0.0, TAU)
			var point := clearing + Vector2.from_angle(angle) * rng.randf_range(5.5, 13.0)
			_place_tree(point, basin, routes, clearings, trees, rng, wood, grass, collision)
	for i in 1450:
		if trees.size() >= 188:
			break
		_place_tree(_random_point(basin, rng), basin, routes, clearings, trees, rng, wood, grass, collision)

	_place_reeds(basin, routes, rng, grass, wood)
	var stone_material: Material = materials.get("cave_rock", materials.get("swamp_mud"))
	for i in 196:
		var point := _random_point(basin, rng)
		var height: float = basin.floor_at(point)
		var distance := _route_distance(point, routes)
		if height < -0.5 or distance < 3.8 or distance > 14.0:
			continue
		var size := Vector3(rng.randf_range(0.45, 1.38), rng.randf_range(0.40, 0.94), rng.randf_range(0.50, 1.38))
		var at := Vector3(point.x, height - 0.02, point.y)
		stones.boulder(at, size, rng.randf_range(0.0, TAU))
		if size.x > 0.69 or size.z > 0.69:
			_add_stone_collision(collision, at, size)
	for i in range(1, clearings.size() - 1, 2):
		var island := clearings[i]
		var point := island + Vector2((-1.0 if island.x > 0 else 1.0) * 6.5, rng.randf_range(-6.0, -2.0))
		if _route_distance(point, routes) < 3.3:
			continue
		var along := Vector3(0.69, 0.0, -0.72) if rng.randf() > 0.5 else Vector3(-0.60, 0.0, -0.80)
		_fallen_trunk(wood, basin, point, along, rng)

	wood.show(root, "AldersAndDeadfall", materials.get("swamp_bark"), true)
	grass.show(root, "RushesAndSedges", materials.get("swamp_grass"), false)
	stones.show(root, "GlacialErratics", stone_material, true)


static func _random_point(basin: RefCounted, rng: RandomNumberGenerator) -> Vector2:
	return Vector2(rng.randf_range(basin.low.x + EDGE_MARGIN, -basin.low.x - EDGE_MARGIN),
		rng.randf_range(basin.far_edge + EDGE_MARGIN, basin.near_edge - EDGE_MARGIN))


static func _place_tree(point: Vector2, basin: RefCounted, routes: Array[PackedVector2Array],
		clearings: PackedVector2Array, trees: PackedVector2Array, rng: RandomNumberGenerator,
		wood: Batch, grass: Batch, collision: StaticBody3D) -> void:
	var height: float = basin.floor_at(point)
	if height < -0.79 or absf(point.x) > -basin.low.x - EDGE_MARGIN 			or point.y < basin.far_edge + EDGE_MARGIN or point.y > basin.near_edge - EDGE_MARGIN:
		return
	var route_distance := _route_distance(point, routes)
	if route_distance < BARK_CLEARANCE:
		return
	for p in clearings:
		if p.distance_squared_to(point) < 23.0:
			return
	for planted in trees:
		if planted.distance_squared_to(point) < 6.1:
			return

	trees.append(point)
	var at := Vector3(point.x, height - 0.05, point.y)
	var tall := rng.randf_range(5.4, 10.1)
	if height > 2.0:
		tall += rng.randf_range(0.9, 2.4)
	if rng.randf() < 0.12:
		tall *= 0.63
	var width := tall * rng.randf_range(0.040, 0.063)
	_tree(wood, grass, basin, at, tall, width, rng)
	if route_distance < 14.0 or height < 1.7:
		var shape := CapsuleShape3D.new()
		shape.radius = width * 0.83
		shape.height = tall * 0.62
		var obstacle := CollisionShape3D.new()
		obstacle.shape = shape
		obstacle.position = at + Vector3.UP * (shape.height * 0.5)
		collision.add_child(obstacle)


static func _tree(wood: Batch, grass: Batch, basin: RefCounted, at: Vector3, tall: float, width: float,
		rng: RandomNumberGenerator) -> void:
	var twist := rng.randf_range(0.0, TAU)
	var lean := Vector3(cos(twist), 0.0, sin(twist)) * rng.randf_range(0.36, 1.62)
	var back := Vector3(-lean.z, 0.0, lean.x)
	var bend := PackedVector3Array([
		at,
		at + Vector3.UP * (tall * 0.095) + lean * 0.1,
		at + Vector3.UP * (tall * 0.25) - back * 0.23,
		at + Vector3.UP * (tall * 0.45) + lean * 0.33 - back * 0.3,
		at + Vector3.UP * (tall * 0.68) + lean * 0.70 + back * 0.16,
		at + Vector3.UP * (tall * 0.84) + lean * 0.87 + back * 0.34,
		at + Vector3.UP * tall + lean + back * 0.20,
	])
	wood.tube(bend, PackedFloat32Array([width * 1.50, width, width * 0.80, width * 0.67,
		width * 0.49, width * 0.30, width * 0.13]), 11, twist)

	for root in rng.randi_range(3, 5):
		var angle := twist + root * 1.35 + rng.randf_range(-0.35, 0.35)
		var radial := Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(0.92, 1.85)
		var foot := at + radial
		foot.y = float(basin.floor_at(Vector2(foot.x, foot.z))) - 0.048
		var origin := at + Vector3.UP * (width * rng.randf_range(0.36, 0.67))
		var middle := origin.lerp(foot, 0.58) + Vector3.UP * width * 0.30
		wood.tube(PackedVector3Array([origin, middle, foot]),
			PackedFloat32Array([width * 0.46, width * 0.25, 0.032]), 7, angle)
	var stunted := rng.randf() < 0.19
	var branch_count := rng.randi_range(2, 4) if stunted else rng.randi_range(4, 7)
	var spread := rng.randf_range(0.79, 1.21)
	var shortest_bough := 0.15 if stunted else 0.21
	for branch in branch_count:
		var attachment := mini(2 + (branch >> 1) + rng.randi_range(-1, 1), 5)
		var at_branch := bend[attachment].lerp(bend[attachment + 1], rng.randf_range(0.11, 0.82))
		at_branch.y = maxf(at_branch.y, at.y + 2.10)
		var angle := twist + branch * 2.37 + rng.randf_range(-0.61, 0.61)
		var length := tall * rng.randf_range(shortest_bough, 0.40) * spread
		var branch_knee := _branch(wood, at_branch, angle, length, width * rng.randf_range(0.28, 0.59), rng)
		if branch <= 2 and rng.randf() < 0.17:
			_hanging_growth(grass, at_branch, branch_knee, rng)


static func _hanging_growth(grass: Batch, branch_origin: Vector3, branch_knee: Vector3,
		rng: RandomNumberGenerator) -> void:
	var along := branch_knee - branch_origin
	var sway := Vector3(-along.z, 0.0, along.x).normalized()
	for i in rng.randi_range(5, 9):
		var anchor := branch_origin.lerp(branch_knee, rng.randf_range(0.66, 0.98))
		anchor += sway * rng.randf_range(-0.075, 0.075)
		grass.blade(anchor, sway * rng.randf_range(0.10, 0.24), rng.randf_range(-0.77, -0.29),
			rng.randf_range(0.026, 0.061), 0.17)


static func _branch(wood: Batch, at: Vector3, angle: float, length: float, thickness: float,
		rng: RandomNumberGenerator) -> Vector3:
	var away := Vector3(cos(angle), 0.0, sin(angle)) * length
	var side := Vector3(-away.z, 0.0, away.x)
	var knee := at + away * 0.43 + Vector3.UP * (length * rng.randf_range(0.24, 0.43))
	var outer := at + away * 0.74 + side * 0.13 + Vector3.UP * (length * 0.48)
	var end := at + away + side * 0.19 + Vector3.UP * (length * rng.randf_range(0.46, 0.86))
	wood.tube(PackedVector3Array([at, knee, outer, end]),
		PackedFloat32Array([thickness, thickness * 0.67, thickness * 0.37, 0.015]), 7, angle)

	var twig := knee.lerp(outer, 0.48)
	var twig_end := twig + away * 0.34 - side * 0.30 + Vector3.UP * (length * 0.67)
	wood.tube(PackedVector3Array([twig, twig.lerp(twig_end, 0.45) + side * 0.05, twig_end]),
		PackedFloat32Array([thickness * 0.44, thickness * 0.23, 0.009]), 5, angle)
	return knee


static func _place_reeds(basin: RefCounted, routes: Array[PackedVector2Array], rng: RandomNumberGenerator,
		grass: Batch, wood: Batch) -> void:
	var patches := 0
	for i in 2500:
		if patches >= 280:
			break
		var point := _random_point(basin, rng)
		var y: float = basin.floor_at(point)
		var distance := _route_distance(point, routes)
		if y < -0.55 or y > 1.45 or distance < 1.8 or distance > 15.0:
			continue
		if y > 0.35 and rng.randf() < 0.62:
			continue
		patches += 1
		var height := rng.randf_range(0.70, 1.55) if y < 0.38 else rng.randf_range(0.26, 0.58)
		for j in rng.randi_range(5, 10):
			var angle := rng.randf_range(0.0, TAU)
			var lean := Vector3(cos(angle), 0.0, sin(angle))
			var around := point + Vector2(lean.x, lean.z) * rng.randf_range(0.0, 0.57)
			var at := Vector3(around.x, float(basin.floor_at(around)) - 0.018, around.y)
			grass.blade(at, lean * rng.randf_range(0.27, 0.84), height * rng.randf_range(0.62, 1.19),
				rng.randf_range(0.036, 0.081), rng.randf_range(0.23, 0.43))
			if y < 0.19 and j % 4 == 0:
				var tip := at + Vector3.UP * height * rng.randf_range(0.95, 1.38) + lean * 0.20
				wood.tube(PackedVector3Array([at, at.lerp(tip, 0.55), tip, tip + Vector3.UP * 0.15]),
					PackedFloat32Array([0.018, 0.012, 0.039, 0.029]), 5, angle)


static func _fallen_trunk(wood: Batch, basin: RefCounted, point: Vector2, direction: Vector3,
		rng: RandomNumberGenerator) -> void:
	var length := rng.randf_range(3.8, 6.5)
	var at := Vector3(point.x, maxf(0.17, basin.floor_at(point)), point.y)
	var tip := at + direction * length
	tip.y = maxf(0.05, basin.floor_at(Vector2(tip.x, tip.z))) + 0.12
	var line := PackedVector3Array([at, at.lerp(tip, 0.32) + Vector3.UP * 0.21,
		at.lerp(tip, 0.66) + Vector3.UP * 0.12, tip])
	var width := rng.randf_range(0.22, 0.41)
	wood.tube(line, PackedFloat32Array([width * 0.48, width, width * 0.68, width * 0.17]), 10, length)
	var stem := line[1].lerp(line[2], 0.40)
	_branch(wood, stem, atan2(direction.z, direction.x) + 1.5, length * 0.29, width * 0.33, rng)


static func _add_stone_collision(parent: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var obstacle := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array([Vector3.UP * size.y * 0.95])
	for i in 8:
		var angle := i * TAU / 8.0
		var radial := Vector3(cos(angle) * size.x, 0.0, sin(angle) * size.z)
		points.append(radial * 0.82)
		points.append(radial * 0.56 + Vector3.UP * size.y * 0.58)
	shape.points = points
	obstacle.shape = shape
	obstacle.position = at
	parent.add_child(obstacle)


static func _route_distance(point: Vector2, routes: Array[PackedVector2Array]) -> float:
	var nearest := INF
	for route in routes:
		for i in range(route.size() - 1):
			var toward := route[i + 1] - route[i]
			var relative := point - route[i]
			var closest := relative - toward * clampf(relative.dot(toward) / toward.length_squared(), 0.0, 1.0)
			nearest = minf(nearest, closest.length_squared())
	return sqrt(nearest)
