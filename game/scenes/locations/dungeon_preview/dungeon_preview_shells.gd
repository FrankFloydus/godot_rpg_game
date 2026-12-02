@tool
extends RefCounted
## Fits a room silhouette around the approaches selected by the route plan.

enum Shape { THRESHOLD, CROSSING, SIDE_GALLERY, DOGLEG, RECESSED_COURT, TWO_BAYS, WALL_RECESS, RECTANGLE }

const ROLE_SHAPES := {
	"entrance": [Shape.THRESHOLD, Shape.TWO_BAYS],
	"junction": [Shape.CROSSING, Shape.RECESSED_COURT],
	"gallery": [Shape.SIDE_GALLERY, Shape.TWO_BAYS],
	"annex": [Shape.DOGLEG, Shape.WALL_RECESS],
	"landmark": [Shape.RECESSED_COURT, Shape.CROSSING],
	"chamber": [Shape.TWO_BAYS, Shape.DOGLEG, Shape.WALL_RECESS],
}
const SHAPE_NAMES := ["Recessed threshold", "Crossing chamber", "Side gallery", "Dogleg chamber",
	"Recessed court", "Offset bays", "Recessed chamber", "Rectangular hall"]
const CEILINGS := {
	"entrance": Vector2(2.9, 3.25),
	"junction": Vector2(3.6, 3.95),
	"gallery": Vector2(3.25, 3.65),
	"annex": Vector2(2.7, 3.05),
	"landmark": Vector2(4.05, 4.4),
	"chamber": Vector2(3.15, 3.65),
}
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]


static func carve(bounds: Rect2i, required: Array[Vector2i], role: String,
		rng: RandomNumberGenerator) -> Dictionary:
	var ceiling: Vector2 = CEILINGS.get(role, CEILINGS.chamber)
	var height := rng.randf_range(ceiling.x, ceiling.y)
	var shapes: Array = ROLE_SHAPES.get(role, ROLE_SHAPES.chamber)
	var first_shape := rng.randi_range(0, shapes.size() - 1)
	var first_orientation := rng.randi_range(0, 7)
	var deep := rng.randf() < 0.64
	for index in shapes.size():
		var shape: int = shapes[(first_shape + index) % shapes.size()]
		for turn in 8:
			var orientation := (first_orientation + turn) % 8
			var cells := _make_cells(bounds, shape, orientation, deep)
			if _fits(cells, bounds, required):
				return _describe(cells, shape, height, bounds, required)
	# Dense approaches can exhaust the variants. A full bay keeps every planned opening usable.
	return _describe(_make_cells(bounds, Shape.RECTANGLE, 0, false), Shape.RECTANGLE, height, bounds, required)


static func _make_cells(bounds: Rect2i, shape: int, orientation: int, deep: bool) -> Array[Vector2i]:
	var transposed := (orientation & 1) != 0
	var size := Vector2i(bounds.size.y, bounds.size.x) if transposed else bounds.size
	var cells: Array[Vector2i] = []
	for z in bounds.size.y:
		for x in bounds.size.x:
			var point := Vector2i(z, x) if transposed else Vector2i(x, z)
			if (orientation & 2) != 0:
				point.x = size.x - 1 - point.x
			if (orientation & 4) != 0:
				point.y = size.y - 1 - point.y
			if _contains(point, size, shape, deep):
				cells.append(bounds.position + Vector2i(x, z))
	return cells


static func _contains(point: Vector2i, size: Vector2i, shape: int, deep: bool) -> bool:
	var x := point.x
	var z := point.y
	var inset_x := maxi(1, (size.x - 1) / 3)
	var inset_z := maxi(1, (size.y - 1) / 3)
	var side_distance := mini(x, size.x - 1 - x)
	var end_distance := mini(z, size.y - 1 - z)
	match shape:
		Shape.THRESHOLD:
			return side_distance >= inset_x or z >= inset_z + int(deep)
		Shape.CROSSING:
			return side_distance >= inset_x or end_distance >= inset_z
		Shape.SIDE_GALLERY:
			if z == 0:
				return x < size.x / 2 + int(not deep)
			if z == size.y - 1:
				return x >= size.x / 2
		Shape.DOGLEG:
			var cut_x := (size.x - 1) / 2 if deep else inset_x
			var cut_z := (size.y - 1) / 2 if deep else inset_z
			return x >= cut_x or z >= cut_z
		Shape.RECESSED_COURT:
			return side_distance >= inset_x or end_distance >= maxi(1, size.y / 2 - 1) or z == 0
		Shape.TWO_BAYS:
			if x < size.x / 2:
				return z >= inset_z
			return z < size.y - inset_z
		Shape.WALL_RECESS:
			return x >= inset_x or end_distance < inset_z
	return true


static func _fits(cells: Array[Vector2i], bounds: Rect2i, required: Array[Vector2i]) -> bool:
	if cells.is_empty():
		return false
	var allowed: Dictionary[Vector2i, bool] = {}
	var minimum := cells[0]
	var maximum := cells[0]
	for cell in cells:
		allowed[cell] = true
		minimum = minimum.min(cell)
		maximum = maximum.max(cell)
	if minimum != bounds.position or maximum + Vector2i.ONE != bounds.end:
		return false
	for cell in required:
		if not allowed.has(cell):
			return false
	var visited := {cells[0]: true}
	var pending: Array[Vector2i] = [cells[0]]
	var cursor := 0
	while cursor < pending.size():
		var current := pending[cursor]
		cursor += 1
		for direction in DIRECTIONS:
			var next := current + direction
			if allowed.has(next) and not visited.has(next):
				visited[next] = true
				pending.append(next)
	return pending.size() == cells.size()


static func _describe(cells: Array[Vector2i], shape: int, height: float, bounds: Rect2i,
		required: Array[Vector2i]) -> Dictionary:
	var center := Vector2(bounds.position) + (Vector2(bounds.size) - Vector2.ONE) * 0.5
	var focus := cells[0]
	var best_score := -INF
	for cell in cells:
		var clearance := 0
		for direction in DIRECTIONS:
			clearance += int(cell + direction in cells)
		var score := float(clearance) - Vector2(cell).distance_squared_to(center) * 0.5
		if cell in required:
			score -= 1.5
		if score > best_score:
			best_score = score
			focus = cell
	return {"cells": cells, "shape": SHAPE_NAMES[shape], "ceiling_height": height, "focus": focus}
