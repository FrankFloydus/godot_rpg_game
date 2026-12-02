@tool
extends RefCounted
## Fits masonry vaults to uninterrupted rows between opposing room walls.

const Rooms := preload("res://scenes/locations/dungeon_preview/dungeon_preview_rooms.gd")
const MASONRY := preload("res://shared/world/materials/masonry/crypt_wall.png")
const LIMESTONE := preload("res://shared/world/props/lighting/brazier/crypt_forged_brazier_chisel_limestone.jpg")
const CELL := Rooms.CELL_WIDTH
const ARCH_SEGMENTS := 16
const CLEAR_SPRING := 2.45
const RIB_OFFSETS := [-0.30, -0.235, -0.174, -0.11, 0.11, 0.174, 0.235, 0.30]
const RIB_DEPTHS := [0.014, 0.092, 0.092, 0.18, 0.18, 0.092, 0.092, 0.014]
const RIB_JOINT := 0.010

static var _roof_stone: StandardMaterial3D
static var _rib_stone: StandardMaterial3D


static func place(room: Dictionary, doors: Dictionary, target: Node3D, ceiling_height: float,
		obstacles: Array[AABB]) -> Dictionary:
	var bounds: Array[AABB] = []
	var result := {"bounds": bounds, "ribs": 0}
	if ceiling_height < 2.80:
		return result
	var bay := _fit_bay(room, ceiling_height, obstacles)
	if bay.is_empty():
		return result

	var frame := Transform3D(Basis(bay.span, Vector3.UP, bay.length), bay.origin)
	var span: float = bay.columns * CELL
	var spring := maxf(CLEAR_SPRING, ceiling_height - 1.30)
	var crown := ceiling_height - 0.05
	var outer := _arch(span * 0.5, spring, crown)
	var vault := SurfaceTool.new()
	var ribs := SurfaceTool.new()
	var piers := SurfaceTool.new()
	for stream: SurfaceTool in [vault, ribs, piers]:
		stream.begin(Mesh.PRIMITIVE_TRIANGLES)

	var head := -CELL * 0.375
	var tail: float = CELL * (bay.rows - 0.625)
	_span_surface(vault, frame, outer, head, tail)
	_end_return(vault, frame, outer, head, ceiling_height, -bay.length)
	_end_return(vault, frame, outer, tail, ceiling_height, bay.length)

	var rows: Array[int] = [0]
	if bay.rows > 1:
		rows.append(bay.rows - 1)
	if bay.rows >= 4:
		rows.insert(1, bay.rows / 2)
	for row in rows:
		var rib_frame := frame.translated(bay.length * row * CELL)
		_rib(ribs, rib_frame, outer)
		var step: Vector2i = bay.row_step * row
		var first: Vector2i = bay.first + step
		var last: Vector2i = bay.last + step
		if not doors.has(first):
			_springer(piers, rib_frame, -span * 0.5, spring, 1.0, obstacles, bounds)
		if not doors.has(last):
			_springer(piers, rib_frame, span * 0.5, spring, -1.0, obstacles, bounds)
	result.ribs = rows.size()

	if _roof_stone == null:
		_roof_stone = _stone(MASONRY, Color("a19b90"), 0.81)
		_rib_stone = _stone(LIMESTONE, Color(1.18, 1.10, 1.01), 1.05)
	var mesh := ArrayMesh.new()
	vault.set_material(_roof_stone)
	vault.commit(mesh)
	ribs.set_material(_rib_stone)
	ribs.commit(mesh)
	var roof := MeshInstance3D.new()
	roof.name = "Room%02dStoneVault" % int(room.id)
	roof.mesh = mesh
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	target.add_child(roof)
	if not bounds.is_empty():
		piers.set_material(_rib_stone)
		var support := MeshInstance3D.new()
		support.name = "WallSpringers"
		support.mesh = piers.commit()
		roof.add_child(support)
	if not Engine.is_editor_hint():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(mesh.get_faces())
		var collider := CollisionShape3D.new()
		collider.shape = shape
		var body := StaticBody3D.new()
		body.name = "VaultCollision"
		body.collision_mask = 0
		body.add_child(collider)
		roof.add_child(body)
	return result


static func _fit_bay(room: Dictionary, ceiling: float, obstacles: Array[AABB]) -> Dictionary:
	var cells := {}
	for cell: Vector2i in room.cells:
		cells[cell] = true
	var walls := {}
	for edge: Vector3i in room.get("wall_edges", []):
		walls[edge] = true
	var floor_y: float = room.level * Rooms.DECK_HEIGHT
	var best := {}
	var best_score := -INF
	for axis in [0, 1]:
		var cross: Vector2i = Rooms.CARDINAL[axis]
		var along: Vector2i = Rooms.CARDINAL[1 - axis]
		for cell: Vector2i in room.cells:
			if cells.has(cell - cross) or not walls.has(Vector3i(cell.x, cell.y, axis + 2)):
				continue
			var other := cell
			while cells.has(other + cross):
				other += cross
			var columns := other[axis] - cell[axis] + 1
			if columns < 3 or not walls.has(Vector3i(other.x, other.y, axis)):
				continue
			var rows := 1
			while _has_row(cell + rows * along, other + rows * along, cross, axis, cells, walls):
				rows += 1
			var center := Vector2(cell + other) * (CELL * 0.5)
			var world_span := Vector3(cross.x, 0.0, cross.y)
			var world_along := Vector3(along.x, 0.0, along.y)
			var origin := Vector3(center.x, floor_y, center.y)
			var roof_depth := columns * CELL
			var spring := maxf(CLEAR_SPRING, ceiling - 1.30)
			var roof_width := float(rows) * CELL
			var footprint := world_span.abs() * roof_depth + world_along.abs() * roof_width
			var roof_center := origin + world_along * (float(rows - 1) * CELL * 0.5)
			var occupancy := AABB(roof_center - footprint * 0.5 + Vector3.UP * (spring - 0.21),
				footprint + Vector3.UP * (ceiling - spring + 0.21))
			if _intersects(occupancy, obstacles):
				continue
			var distance := Vector2(cell + other + along * (rows - 1)).distance_squared_to(Vector2(room.center) * 2.0)
			var score := float(rows) * 2.40 + columns * 0.73 - distance * 0.048
			if score > best_score:
				best_score = score
				best = {"origin": origin, "span": world_span, "length": world_along, "columns": columns,
					"rows": rows, "row_step": along, "first": cell, "last": other}
	return best


static func _has_row(first: Vector2i, last: Vector2i, cross: Vector2i, axis: int, cells: Dictionary,
		walls: Dictionary) -> bool:
	if not walls.has(Vector3i(first.x, first.y, axis + 2)) or not walls.has(Vector3i(last.x, last.y, axis)):
		return false
	while first != last:
		if not cells.has(first):
			return false
		first += cross
	return true


static func _arch(half_span: float, spring: float, crown: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for station in range(ARCH_SEGMENTS + 1):
		var t := float(station) * 2.0 / ARCH_SEGMENTS - 1.0
		var u := absf(t)
		var falloff := 0.42 * u + 0.58 * u * u * u
		points.append(Vector2(t * half_span, lerpf(crown, spring, falloff)))
	return points


static func _span_surface(stream: SurfaceTool, frame: Transform3D, points: PackedVector2Array,
		first: float, last: float) -> void:
	for index in range(points.size() - 1):
		var a := points[index]
		var b := points[index + 1]
		_quad(stream, frame * Vector3(a.x, a.y, first), frame * Vector3(b.x, b.y, first),
			frame * Vector3(b.x, b.y, last), frame * Vector3(a.x, a.y, last), Vector3.DOWN)


static func _end_return(stream: SurfaceTool, frame: Transform3D, points: PackedVector2Array,
		at: float, top: float, normal: Vector3) -> void:
	for index in range(points.size() - 1):
		var a := points[index]
		var b := points[index + 1]
		_quad(stream, frame * Vector3(a.x, a.y, at), frame * Vector3(a.x, top, at),
			frame * Vector3(b.x, top, at), frame * Vector3(b.x, b.y, at), normal)


static func _rib(stream: SurfaceTool, frame: Transform3D, points: PackedVector2Array) -> void:
	for index in range(points.size() - 1):
		var a := points[index].move_toward(points[index + 1], RIB_JOINT if index > 0 else 0.0)
		var b := points[index + 1].move_toward(points[index], RIB_JOINT if index < points.size() - 2 else 0.0)
		for profile in range(RIB_OFFSETS.size() - 1):
			var first: float = RIB_OFFSETS[profile]
			var last: float = RIB_OFFSETS[profile + 1]
			var first_y: float = RIB_DEPTHS[profile]
			var last_y: float = RIB_DEPTHS[profile + 1]
			_quad(stream, frame * Vector3(a.x, a.y - first_y, first), frame * Vector3(a.x, a.y - last_y, last),
				frame * Vector3(b.x, b.y - last_y, last), frame * Vector3(b.x, b.y - first_y, first), Vector3.DOWN)


static func _springer(stream: SurfaceTool, frame: Transform3D, at: float, spring: float,
		inward: float, obstacles: Array[AABB], bounds: Array[AABB]) -> void:
	var pad := AABB(Vector3(at + minf(0.0, inward * 0.32), 0.0, -0.35),
		Vector3(0.32, spring, 0.70))
	if _intersects(frame * pad, obstacles):
		return
	_pier_course(stream, frame, at, 0.0, Vector3(0.23, 0.17, 0.62), inward, bounds)
	_pier_course(stream, frame, at, 0.17, Vector3(0.16, spring - 0.45, 0.43), inward, bounds)
	_pier_course(stream, frame, at, spring - 0.28, Vector3(0.25, 0.12, 0.55), inward, bounds)
	_pier_course(stream, frame, at, spring - 0.16, Vector3(0.31, 0.16, 0.67), inward, bounds)


static func _pier_course(stream: SurfaceTool, frame: Transform3D, at: float, y: float, size: Vector3,
		inward: float, bounds: Array[AABB]) -> void:
	var front := at + inward * size.x
	var top := y + size.y
	var half := size.z * 0.5
	var facing := frame.basis.x * inward
	var left := frame * Vector3(front, y, -half)
	var right := frame * Vector3(front, y, half)
	var rise := Vector3.UP * size.y
	_quad(stream, left, right, right + rise, left + rise, facing)
	for side in [-1.0, 1.0]:
		var z: float = half * side
		_quad(stream, frame * Vector3(at, y, z), frame * Vector3(front, y, z),
			frame * Vector3(front, top, z), frame * Vector3(at, top, z), frame.basis.z * side)
	_quad(stream, frame * Vector3(at, top, -half), frame * Vector3(front, top, -half),
		frame * Vector3(front, top, half), frame * Vector3(at, top, half), Vector3.UP)
	if y > 0.0:
		_quad(stream, frame * Vector3(at, y, -half), left, right, frame * Vector3(at, y, half), Vector3.DOWN)
	bounds.append(frame * AABB(Vector3(minf(at, front), y, -half), size))


static func _quad(stream: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		facing: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var corners := [a, b, c, a, c, d]
	if normal.dot(facing) < 0.0:
		normal = -normal
		corners = [a, c, b, a, d, c]
	for vertex: Vector3 in corners:
		stream.set_normal(normal)
		stream.add_vertex(vertex)


static func _intersects(bounds: AABB, obstacles: Array[AABB]) -> bool:
	for obstacle in obstacles:
		if bounds.intersects(obstacle.grow(0.025)):
			return true
	return false


static func _stone(texture: Texture2D, color: Color, repeat: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.albedo_color = color
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * repeat
	return material
