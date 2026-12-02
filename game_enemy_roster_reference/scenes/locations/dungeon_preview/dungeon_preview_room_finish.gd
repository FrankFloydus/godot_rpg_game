@tool
extends RefCounted
## Adds shallow architectural features to solid room boundaries after fitting the floor plan.

const Rooms := preload("res://scenes/locations/dungeon_preview/dungeon_preview_rooms.gd")
const WallFittings := preload("res://scenes/locations/dungeon_preview/dungeon_preview_wall_fittings.gd")
const WALL_STYLES := {
	"burial": ["sealed_tombs", "votive_wall", "ossuary_wall"],
	"reliquary": ["votive_wall", "vault_ribs", "sealed_tombs"],
	"ossuary": ["ossuary_wall", "sealed_tombs", "votive_wall"],
	"gaol": ["iron_restraints", "ruin_recess", "vault_ribs"],
	"collapse": ["ruin_recess", "vault_ribs", "sealed_tombs"],
	"vigil": ["vault_ribs", "votive_wall", "iron_restraints"],
}
const SINGLE_SPAN := 1.45
const JOINED_SPAN := 3.4
const FITTING_DEPTH := 0.32


static func place(room: Dictionary, doors: Dictionary, socket_seed: int, target: Node3D,
		contents: Dictionary, wall_inset := 0.0) -> Dictionary:
	var fittings: Array[Dictionary] = []
	var bounds: Array[AABB] = []
	var result := {"fittings": fittings, "bounds": bounds, "illumination_focus": Vector3.INF}
	var wall_edges: Array = room.get("wall_edges", [])
	if wall_edges.is_empty():
		return result

	var floor_y: float = room.level * Rooms.DECK_HEIGHT
	var height: float = room.ceiling_height
	var cells := {}
	for cell: Vector2i in room.cells:
		cells[cell] = true
	var arrivals := doors.duplicate()
	arrivals[room.center] = true
	var obstacles: Array[AABB] = contents.bounds.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["room architecture", socket_seed, room.id, room.level])
	var styles: Array = WALL_STYLES.get(contents.theme, WALL_STYLES.vigil)
	var style_start := rng.randi_range(0, styles.size() - 1)
	var sites := _sites(wall_edges, height, floor_y, wall_inset, cells, arrivals, contents.walkways, obstacles, rng)
	var count := 1
	if room.cells.size() >= Rooms.LARGE_ROOM_CELLS:
		count = 3 if room.cells.size() >= 26 else 2
	elif contents.bounds.is_empty() and room.cells.size() >= 10:
		count = 2
	var group: Node3D
	for index in count:
		var site := _choose_site(sites, fittings, obstacles)
		if site.is_empty():
			break
		if group == null:
			group = Node3D.new()
			group.name = "Room%02dFinish" % int(room.id)
			target.add_child(group)
			result.illumination_focus = site.center + _heading(site.inward) * 0.42 + Vector3.UP * 1.25
		var style: String = styles[(style_start + index) % styles.size()]
		var variant := rng.randi_range(0, 2)
		var installed := WallFittings.place(group, site.center, site.inward, style, site.span, height, variant)
		bounds.append_array(installed)
		obstacles.append_array(installed)
		fittings.append({"edges": site.edges, "inward": site.inward, "center": site.center, "span": site.span,
			"style": style, "seen": site.seen, "variant": variant})
	return result


static func _sites(walls: Array, height: float, floor_y: float, wall_inset: float, cells: Dictionary,
		arrivals: Dictionary, walkways: Dictionary, obstacles: Array[AABB],
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var by_edge := {}
	for edge: Vector3i in walls:
		by_edge[edge] = true
	var sites: Array[Dictionary] = []
	for edge: Vector3i in walls:
		var cell := Vector2i(edge.x, edge.y)
		var inward: Vector2i = -Rooms.CARDINAL[edge.z]
		var side := Vector2i(inward.y, -inward.x)
		var next := cell + side
		var next_edge := Vector3i(next.x, next.y, edge.z)
		var width_options := [1, 2] if by_edge.has(next_edge) else [1]
		for width: int in width_options:
			var edges: Array[Vector2i] = [cell]
			var midpoint := Vector2(cell)
			var span := SINGLE_SPAN
			if width == 2:
				edges.append(next)
				midpoint += Vector2(side) * 0.5
				span = JOINED_SPAN
			var heading := _heading(inward)
			var center := _floor_point(midpoint, floor_y) - heading * (Rooms.CELL_WIDTH * 0.5 - wall_inset)
			var shape := Vector3(span, height - 0.08, FITTING_DEPTH)
			if inward.x != 0:
				shape = Vector3(FITTING_DEPTH, shape.y, span)
			var space := AABB(center + heading * 0.17 + Vector3.UP * (shape.y * 0.5 + 0.03) - shape * 0.5, shape)
			if _overlaps(space, obstacles):
				continue
			var seen: Array[Vector2i] = []
			var arrival_count := 0
			for anchor: Vector2i in walkways:
				var eye := _floor_point(Vector2(anchor), floor_y + 1.56)
				var focus := center + heading * 0.36 + Vector3.UP * 1.40
				var gap := eye - focus
				if gap.dot(heading) >= 0.45 and gap.length_squared() < 81.0 						and _clear_view(eye, focus, cells, obstacles):
					seen.append(anchor)
					arrival_count += int(arrivals.has(anchor))
			var score := minf(float(arrival_count), 3.0) * 1.8 + minf(float(seen.size()), 7.0) * 0.44
			score += 0.75 if width == 2 else 0.0
			score += rng.randf_range(0.0, 0.40)
			sites.append({"edges": edges, "inward": inward, "center": center, "span": span,
				"seen": seen, "space": space, "score": score})
	return sites


static func _choose_site(sites: Array[Dictionary], selected: Array[Dictionary], obstacles: Array[AABB]) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -INF
	var viewed := {}
	for previous in selected:
		for observer: Vector2i in previous.seen:
			viewed[observer] = true
	for candidate in sites:
		if _overlaps(candidate.space, obstacles):
			continue
		var nearest := INF
		var different_wall := true
		for previous in selected:
			var distance: float = candidate.center.distance_squared_to(previous.center)
			nearest = minf(nearest, distance)
			different_wall = different_wall and previous.inward != candidate.inward
		if nearest < 4.0:
			continue
		var fresh_approaches := 0
		for observer: Vector2i in candidate.seen:
			fresh_approaches += int(not viewed.has(observer))
		var score: float = candidate.score + minf(float(fresh_approaches), 5.0) * 0.30
		if not selected.is_empty():
			score += minf(nearest, 36.0) * 0.16
			score += 1.1 if different_wall else 0.0
		if score > best_score:
			best = candidate
			best_score = score
	return best


static func _overlaps(bounds: AABB, obstacles: Array[AABB]) -> bool:
	for obstacle in obstacles:
		if bounds.intersects(obstacle.grow(0.025)):
			return true
	return false


static func _clear_view(eye: Vector3, focus: Vector3, cells: Dictionary, obstacles: Array[AABB]) -> bool:
	for obstacle in obstacles:
		if obstacle.intersects_segment(eye, focus) != null:
			return false
	var steps := ceili(eye.distance_to(focus) * 3.0)
	for index in range(1, steps):
		var sample := eye.lerp(focus, float(index) / float(steps))
		var cell := Vector2i(roundi(sample.x / Rooms.CELL_WIDTH), roundi(sample.z / Rooms.CELL_WIDTH))
		if not cells.has(cell):
			return false
	return true


static func _floor_point(point: Vector2, floor_y: float) -> Vector3:
	return Vector3(point.x * Rooms.CELL_WIDTH, floor_y, point.y * Rooms.CELL_WIDTH)


static func _heading(inward: Vector2i) -> Vector3:
	return Vector3(inward.x, 0.0, inward.y)
