@tool
extends RefCounted
## Fits original room shells to the route graph, then resolves their shared edges.

const Routes := preload("res://scenes/locations/dungeon_preview/dungeon_preview_routes.gd")
const Shells := preload("res://scenes/locations/dungeon_preview/dungeon_preview_shells.gd")
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const STAIR_CELLS := 4


static func build(layout_seed: int, room_count: int, minimum_side_cells: int = 3,
		maximum_side_cells: int = 5) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = layout_seed
	var count := maxi(1, room_count)
	var minimum_side := clampi(minimum_side_cells, 3, 7)
	var maximum_side := clampi(maximum_side_cells, minimum_side, 7)
	var raised_count := 0
	if count >= 8 and random.randf() < 0.74:
		raised_count = random.randi_range(2, mini(4, count / 4))

	var routes := Routes.build(count - raised_count, random)
	var sites: Array[Vector2i] = routes.sites
	var links: Array[Vector2i] = routes.links
	var rooms := _make_bays(sites, minimum_side, maximum_side, random)
	var stairs: Array[Dictionary] = []
	if raised_count > 0:
		_add_raised_wing(rooms, links, stairs, raised_count, minimum_side, maximum_side, random)
		if rooms.size() != count:
			# Keep the configured count if no complete wing fits this set of bounds.
			routes = Routes.build(count, random)
			links = routes.links
			rooms = _make_bays(routes.sites, minimum_side, maximum_side, random)
			stairs.clear()

	var degree := PackedInt32Array()
	degree.resize(count)
	for link in links:
		degree[link.x] += 1
		degree[link.y] += 1
	var landmark: int = routes.landmark
	var required: Array[Array] = []
	required.resize(count)
	for id in count:
		required[id] = [] as Array[Vector2i]
		var room := rooms[id]
		room.role = _room_role(id, degree[id], landmark, room.rect, random)

	for stair in stairs:
		var flight: Vector2i = stair.link
		var lower: Vector3i = stair.lower
		var upper: Vector3i = stair.upper
		_require_cell(required[flight.x], Vector2i(lower.x, lower.z))
		_require_cell(required[flight.y], Vector2i(upper.x, upper.z))

	var doors: Array[Array] = []
	var archways: Array[Dictionary] = []
	var open_edges: Array[Array] = []
	var opened: Dictionary[Vector4i, bool] = {}
	var flat_links: Array[Vector2i] = []
	for link in links:
		if rooms[link.x].level == rooms[link.y].level:
			flat_links.append(link)
	# Use explicit architectural joins even in small plans, with placement independent of the socket seed.
	var arch_index := random.randi_range(0, flat_links.size() - 1) if not flat_links.is_empty() else -1
	var open_index := (arch_index + random.randi_range(1, flat_links.size() - 1)) % flat_links.size() \
		if flat_links.size() > 1 else -1
	var join_count := 0
	for index in flat_links.size():
		var link := flat_links[index]
		var first := rooms[link.x]
		var second := rooms[link.y]
		var edges := _seam(first.rect, second.rect, first.level)
		assert(not edges.is_empty(), "Route has no abutting room bays")
		var chance := random.randf()
		var style := "door"
		if index == arch_index or (index != open_index and chance < 0.28 and edges.size() >= 2):
			style = "arch"
		elif index == open_index or (chance < 0.46 and (first.role == "gallery" or second.role == "gallery")):
			style = "open"
		if edges.size() < 2 and style == "arch":
			style = "door"
		var span := 2 if style == "arch" or (style == "open" and edges.size() >= 3) else 1
		var center := (edges.size() - span) / 2
		if edges.size() >= 4:
			center = clampi(center + random.randi_range(-1, 1), 0, edges.size() - span)
		var selected: Array = edges.slice(center, center + span)
		match style:
			"arch":
				archways.append({"edges": selected})
			"open":
				open_edges.append_array(selected)
				join_count += 1
			_:
				doors.append(selected[0])
		for edge: Array in selected:
			opened[_edge_key(edge[0], edge[1])] = true
			for endpoint: Vector3i in edge:
				var point := Vector2i(endpoint.x, endpoint.z)
				var owner := link.x if first.rect.has_point(point) else link.y
				_require_cell(required[owner], point)

	var floor_occupants: Dictionary[Vector3i, int] = {}
	for id in count:
		var room := rooms[id]
		var shell := Shells.carve(room.rect, required[id], room.role, random)
		room.cells = shell.cells
		room.center = shell.focus
		room.shape = shell.shape
		room.ceiling_height = shell.ceiling_height
		for cell: Vector2i in room.cells:
			floor_occupants[_cell3(cell, room.level)] = id
	var breaks_in_walls := opened.duplicate()
	for stair in stairs:
		var lower: Vector3i = stair.lower
		var upper: Vector3i = stair.upper
		var heading := Vector3i(signi(upper.x - lower.x), 0, signi(upper.z - lower.z))
		breaks_in_walls[_edge_key(lower, lower + heading)] = true
		breaks_in_walls[_edge_key(upper, upper - heading)] = true
	for room in rooms:
		room.wall_edges = _room_wall_edges(room, floor_occupants, breaks_in_walls)

	return {
		"rooms": rooms,
		"corridor_cells": [],
		"stairs": stairs,
		"links": links,
		"entry": 0,
		"landmark": landmark,
		"pattern": routes.pattern,
		"loop_count": links.size() - count + 1,
		"door_edges": doors,
		"archways": archways,
		"open_edges": open_edges,
		"sealed_edges": _sealed_edges(floor_occupants, opened),
		"connection_counts": {"direct": flat_links.size(), "door": doors.size(), "arch": archways.size(),
			"open": join_count, "passage": 0, "stair": stairs.size()},
	}


static func _make_bays(sites: Array[Vector2i], minimum_side: int, maximum_side: int,
		random: RandomNumberGenerator) -> Array[Dictionary]:
	var min_site := sites[0]
	var max_site := sites[0]
	for site in sites:
		min_site = min_site.min(site)
		max_site = max_site.max(site)
	var x_cuts := _axis_cuts(min_site.x, max_site.x, minimum_side, maximum_side, random)
	var z_cuts := _axis_cuts(min_site.y, max_site.y, minimum_side, maximum_side, random)
	var result: Array[Dictionary] = []
	for site in sites:
		var start := Vector2i(x_cuts[site.x], z_cuts[site.y])
		var end := Vector2i(x_cuts[site.x + 1], z_cuts[site.y + 1])
		result.append({"id": result.size(), "rect": Rect2i(start, end - start), "level": 0})
	return result


static func _axis_cuts(first: int, last: int, minimum_side: int, maximum_side: int,
		random: RandomNumberGenerator) -> Dictionary[int, int]:
	var cuts: Dictionary[int, int] = {}
	var position := 0
	for coord in range(first, last + 1):
		cuts[coord] = position
		position += random.randi_range(minimum_side, maximum_side)
	cuts[last + 1] = position
	return cuts


static func _add_raised_wing(rooms: Array[Dictionary], links: Array[Vector2i], stairs: Array[Dictionary],
		count: int, minimum_side: int, maximum_side: int, random: RandomNumberGenerator) -> void:
	var blocked: Array[Rect2i] = []
	for room in rooms:
		blocked.append(room.rect)
	var start_id := rooms.size()
	for index in count:
		var size := Vector2i(random.randi_range(minimum_side, maximum_side),
			random.randi_range(minimum_side, maximum_side))
		var parents := range(rooms.size()) if index == 0 else range(start_id, rooms.size())
		var offset := random.randi_range(0, parents.size() - 1)
		var placement := _wing_placement(rooms, parents, offset, size, blocked, index == 0, random)
		if placement.is_empty():
			return
		var id := rooms.size()
		var link := Vector2i(placement.parent, id)
		var bounds: Rect2i = placement.rect
		rooms.append({"id": id, "rect": bounds, "level": 1})
		blocked.append(bounds)
		links.append(link)
		if index == 0:
			var lower: Vector2i = placement.lower
			var direction: Vector2i = placement.direction
			var upper := lower + direction * (STAIR_CELLS + 1)
			stairs.append({"lower": _cell3(lower, 0), "upper": _cell3(upper, 1), "link": link})
			blocked.append(_stair_bounds(lower, direction))


static func _wing_placement(rooms: Array[Dictionary], parents: Array, offset: int, size: Vector2i,
		blocked: Array[Rect2i], first: bool, random: RandomNumberGenerator) -> Dictionary:
	var initial_direction := random.randi_range(0, DIRECTIONS.size() - 1)
	var gap := STAIR_CELLS if first else 0
	for parent_index in parents.size():
		var parent: int = parents[(offset + parent_index) % parents.size()]
		var source: Rect2i = rooms[parent].rect
		for cardinal in DIRECTIONS.size():
			var direction := DIRECTIONS[(initial_direction + cardinal) % DIRECTIONS.size()]
			var side := Vector2i(-direction.y, direction.x)
			var outward := _far_edge(source, direction)
			var middle := _dot(source.position + source.size / 2, side)
			var local := Rect2i(-size / 2, size)
			for shift: int in [0, -1, 1, -2, 2]:
				var lower := direction * outward + side * (middle + shift)
				if not source.has_point(lower):
					continue
				var start := direction * (outward + gap + 1 + _far_edge(local, -direction)) + side * (middle + shift)
				var bounds := Rect2i(local.position + start, size)
				if _overlaps(bounds, blocked):
					continue
				if first and _overlaps(_stair_bounds(lower, direction), blocked):
					continue
				if not first and _seam(source, bounds, 1).size() < 2:
					continue
				return {"parent": parent, "rect": bounds, "lower": lower, "direction": direction}
	return {}


static func _stair_bounds(lower: Vector2i, heading: Vector2i) -> Rect2i:
	var start := lower + heading
	var finish := lower + heading * STAIR_CELLS
	return Rect2i(start.min(finish), (finish - start).abs() + Vector2i.ONE)


static func _overlaps(bounds: Rect2i, others: Array[Rect2i]) -> bool:
	for other in others:
		if bounds.intersects(other):
			return true
	return false


static func _seam(first: Rect2i, second: Rect2i, level: int) -> Array[Array]:
	var edges: Array[Array] = []
	if first.end.x == second.position.x or second.end.x == first.position.x:
		var anchor := maxi(first.position.x, second.position.x)
		for z in range(maxi(first.position.y, second.position.y), mini(first.end.y, second.end.y)):
			edges.append([Vector3i(anchor - 1, level, z), Vector3i(anchor, level, z)])
	elif first.end.y == second.position.y or second.end.y == first.position.y:
		var anchor := maxi(first.position.y, second.position.y)
		for x in range(maxi(first.position.x, second.position.x), mini(first.end.x, second.end.x)):
			edges.append([Vector3i(x, level, anchor - 1), Vector3i(x, level, anchor)])
	return edges


static func _room_role(id: int, degree: int, landmark: int, bounds: Rect2i, random: RandomNumberGenerator) -> String:
	if id == 0:
		return "entrance"
	if id == landmark:
		return "landmark"
	if degree >= 3:
		return "junction"
	if degree == 1:
		return "annex"
	if absi(bounds.size.x - bounds.size.y) >= 2 or random.randf() < 0.36:
		return "gallery"
	return "chamber"


static func _require_cell(cells: Array[Vector2i], point: Vector2i) -> void:
	if point not in cells:
		cells.append(point)


static func _sealed_edges(floor_occupants: Dictionary[Vector3i, int],
		opened: Dictionary[Vector4i, bool]) -> Array[Array]:
	var sealed: Array[Array] = []
	for cell in floor_occupants:
		for step: Vector3i in [Vector3i.RIGHT, Vector3i.BACK]:
			var neighbor := cell + step
			if floor_occupants.has(neighbor) and floor_occupants[neighbor] != floor_occupants[cell] \
					and not opened.has(_edge_key(cell, neighbor)):
				sealed.append([cell, neighbor])
	return sealed


static func _room_wall_edges(room: Dictionary, floor_occupants: Dictionary[Vector3i, int],
		breaks_in_walls: Dictionary) -> Array[Vector3i]:
	var walls: Array[Vector3i] = []
	for point: Vector2i in room.cells:
		var cell := _cell3(point, room.level)
		for side in DIRECTIONS.size():
			var neighbor := cell + _cell3(DIRECTIONS[side], 0)
			if floor_occupants.get(neighbor, -1) != room.id and not breaks_in_walls.has(_edge_key(cell, neighbor)):
				walls.append(Vector3i(point.x, point.y, side))
	return walls


static func _edge_key(first: Vector3i, second: Vector3i) -> Vector4i:
	var cell := first.min(second)
	return Vector4i(cell.x, cell.y, cell.z, 0 if first.x != second.x else 1)


static func _far_edge(rect: Rect2i, direction: Vector2i) -> int:
	return maxi(_dot(rect.position, direction), _dot(rect.end - Vector2i.ONE, direction))


static func _dot(first: Vector2i, second: Vector2i) -> int:
	return first.x * second.x + first.y * second.y


static func _cell3(point: Vector2i, level: int) -> Vector3i:
	return Vector3i(point.x, level, point.y)
