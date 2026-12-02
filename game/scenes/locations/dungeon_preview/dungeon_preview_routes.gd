@tool
extends RefCounted
## Plans linked dungeon districts before room sizes or geometry are chosen.

const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const PATTERNS: Array[String] = ["Cloister Ring", "Split Galleries", "Linked Courts"]

enum Pattern { RING, GALLERIES, COURTS }


class Network:
	var sites: Array[Vector2i] = []
	var links: Array[Vector2i] = []
	var index: Dictionary[Vector2i, int] = {}
	var neighbors: Array[Array] = []
	var depth: Array[int] = []
	var courtyard: Rect2i

	func add_site(point: Vector2i, branch_depth: int = 0) -> int:
		var id := sites.size()
		index[point] = id
		sites.append(point)
		neighbors.append([])
		depth.append(branch_depth)
		return id

	func connect_sites(first: int, second: int) -> void:
		links.append(Vector2i(mini(first, second), maxi(first, second)))
		neighbors[first].append(second)
		neighbors[second].append(first)

	func distances(origin: int) -> PackedInt32Array:
		var result := PackedInt32Array()
		result.resize(sites.size())
		result.fill(-1)
		result[origin] = 0
		var queue: Array[int] = [origin]
		var cursor := 0
		while cursor < queue.size():
			var id := queue[cursor]
			cursor += 1
			for neighbor: int in neighbors[id]:
				if result[neighbor] == -1:
					result[neighbor] = result[id] + 1
					queue.append(neighbor)
		return result


static func build(count: int, random: RandomNumberGenerator) -> Dictionary:
	var graph := Network.new()
	var pattern := random.randi_range(Pattern.RING, Pattern.COURTS)
	if count < 4:
		for column in maxi(count, 1):
			graph.add_site(Vector2i(column, 0))
			if column > 0:
				graph.connect_sites(column - 1, column)
	else:
		_seed_pattern(graph, pattern, count, random)
		var target_loops := clampi(roundi(float(count) * 0.23) + random.randi_range(0, 1), 1, 5)
		while graph.sites.size() < count:
			var loops := graph.links.size() - graph.sites.size() + 1
			_grow(graph, pattern, loops < target_loops, random)
	return _result(graph, pattern, random)


static func _seed_pattern(graph: Network, pattern: int, count: int, random: RandomNumberGenerator) -> void:
	match pattern:
		Pattern.RING:
			var width := 2
			var height := 2
			if count >= 8:
				width = random.randi_range(3, mini(5, count / 2 - 1))
				height = 3
			graph.courtyard = Rect2i(1, 1, width - 2, height - 2)
			_add_ring(graph, Rect2i(0, 0, width, height))
		Pattern.GALLERIES:
			var width := 2 if count < 6 else clampi(count / 3, 3, 4)
			_add_ring(graph, Rect2i(0, 0, width, 2))
			if width > 2:
				var rung := random.randi_range(1, width - 2)
				graph.connect_sites(graph.index[Vector2i(rung, 0)], graph.index[Vector2i(rung, 1)])
		Pattern.COURTS:
			_add_ring(graph, Rect2i(0, 0, 2, 2))
			if count >= 8:
				var offset := random.randi_range(1, 2) if count >= 9 else 1
				if offset == 2:
					var hinge := graph.add_site(Vector2i(2, 1))
					graph.connect_sites(graph.index[Vector2i(1, 1)], hinge)
				_add_ring(graph, Rect2i(2 + (offset - 1), 1, 2, 2))
				graph.connect_sites(graph.index[Vector2i(offset, 1)], graph.index[Vector2i(offset + 1, 1)])


static func _add_ring(graph: Network, bounds: Rect2i) -> void:
	var first := graph.sites.size()
	for column in range(bounds.position.x, bounds.end.x):
		graph.add_site(Vector2i(column, bounds.position.y))
	for row in range(bounds.position.y + 1, bounds.end.y):
		graph.add_site(Vector2i(bounds.end.x - 1, row))
	for column in range(bounds.end.x - 2, bounds.position.x - 1, -1):
		graph.add_site(Vector2i(column, bounds.end.y - 1))
	for row in range(bounds.end.y - 2, bounds.position.y, -1):
		graph.add_site(Vector2i(bounds.position.x, row))
	for id in range(first, graph.sites.size() - 1):
		graph.connect_sites(id, id + 1)
	graph.connect_sites(first, graph.sites.size() - 1)


static func _grow(graph: Network, pattern: int, seek_shortcut: bool, random: RandomNumberGenerator) -> void:
	var frontier: Dictionary[Vector2i, Array] = {}
	for id in graph.sites.size():
		for step in DIRECTIONS:
			var point := graph.sites[id] + step
			if graph.index.has(point) or graph.courtyard.has_point(point):
				continue
			if not frontier.has(point):
				frontier[point] = []
			frontier[point].append(id)

	var best_point := Vector2i.ZERO
	var best_score := -INF
	var best_parents: Array = []
	for point in frontier:
		var parents: Array = frontier[point]
		var main := _choose_parent(graph, parents, random)
		var route_score := _growth_score(graph, point, main, pattern)
		var closers := parents.filter(func(id: int) -> bool:
			return id != main and graph.neighbors[id].size() < 3)
		var shortcut := seek_shortcut and graph.neighbors[main].size() < 3 and not closers.is_empty()
		if shortcut:
			route_score += 2.7
		route_score += random.randf_range(0.0, 3.6)
		if route_score > best_score:
			best_score = route_score
			best_point = point
			best_parents = [main, _choose_parent(graph, closers, random)] if shortcut else [main]
	var id := graph.add_site(best_point, graph.depth[best_parents[0]] + 1)
	for parent: int in best_parents:
		graph.connect_sites(parent, id)


static func _choose_parent(graph: Network, candidates: Array, random: RandomNumberGenerator) -> int:
	var best: int = candidates[0]
	var best_score := -INF
	for id: int in candidates:
		var score := random.randf_range(0.0, 1.7)
		score -= float(graph.depth[id]) * 0.65
		score -= 3.0 if graph.neighbors[id].size() > 2 else 0.0
		if score > best_score:
			best_score = score
			best = id
	return best


static func _growth_score(graph: Network, point: Vector2i, parent: int, pattern: int) -> float:
	var degree := graph.neighbors[parent].size()
	var score := -0.65 * float(graph.depth[parent])
	if degree > 2:
		score -= 3.0
	if graph.depth[parent] > 2:
		score -= 2.0
	match pattern:
		Pattern.RING:
			score -= 0.11 * float(absi(point.x) + absi(point.y))
		Pattern.GALLERIES:
			score += 0.28 * float(absi(point.x - 1)) - 0.34 * float(absi(point.y))
		Pattern.COURTS:
			score += 0.42 if (point.x <= 1 and point.y < 0) or (point.x >= 2 and point.y > 2) else 0.0
	return score


static func _result(graph: Network, pattern: int, random: RandomNumberGenerator) -> Dictionary:
	var entry_direction := DIRECTIONS[random.randi_range(0, 3)]
	var entry := 0
	var entry_score := -INF
	for id in graph.sites.size():
		var point := graph.sites[id]
		if graph.index.has(point + entry_direction):
			continue
		var degree: int = graph.neighbors[id].size()
		var exposed := point.x * entry_direction.x + point.y * entry_direction.y
		var score := float(exposed) * 1.1 - 0.85 * float(maxi(0, degree - 2))
		score += random.randf_range(0.0, 2.5)
		if score > entry_score:
			entry_score = score
			entry = id

	var distances := graph.distances(entry)
	var landmark := entry
	var landmark_score := -INF
	for id in graph.sites.size():
		if id == entry:
			continue
		var through_room := graph.neighbors[id].size() >= 2
		var score := float(distances[id]) + (1.45 if through_room else 0.0) + random.randf_range(0.0, 0.65)
		if score > landmark_score:
			landmark_score = score
			landmark = id

	var sites: Array[Vector2i] = []
	var inverse: Dictionary[int, int] = {}
	var east := DIRECTIONS[random.randi_range(0, 3)]
	var south := Vector2i(-east.y, east.x) * (-1 if random.randf() < 0.5 else 1)
	var origin := graph.sites[entry]
	for index in graph.sites.size():
		# Reindex the entry to zero without changing the rest of the route order.
		var id := index
		if index == 0:
			id = entry
		elif index == entry:
			id = 0
		var relative := graph.sites[id] - origin
		sites.append(east * relative.x + south * relative.y)
		inverse[id] = index
	var links: Array[Vector2i] = []
	for link in graph.links:
		var first := inverse[link.x]
		var second := inverse[link.y]
		links.append(Vector2i(mini(first, second), maxi(first, second)))
	links.sort()
	return {"sites": sites, "links": links, "pattern": PATTERNS[pattern], "landmark": inverse[landmark]}
