@tool
extends RefCounted
## Places wall-backed architectural bays before smaller details and practical lights.

const Props := preload("res://scenes/locations/dungeon_preview/dungeon_preview_props.gd")
const Gaol := preload("res://scenes/locations/dungeon_preview/dungeon_preview_gaol.gd")
const Vault := preload("res://scenes/locations/dungeon_preview/dungeon_preview_vault_props.gd")
const CELL_WIDTH := 2.0
const DECK_HEIGHT := 4.8
const CARDINAL := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const VAULT_BAYS := ["burial_bay", "reliquary_bay", "ossuary_bay"]
const LARGE_ROOM_CELLS := 18
const SECONDARY_BAYS := {
	"burial": "ossuary_bay", "reliquary": "watch_bay", "ossuary": "burial_bay",
	"gaol": "collapse_bay", "collapse": "ossuary_bay", "vigil": "reliquary_bay",
}
const FLOOR_ISLANDS := {
	"burial": "stone_bier", "reliquary": "votive_dais", "ossuary": "stone_bier",
	"gaol": "fallen_foundation", "collapse": "fallen_foundation", "vigil": "votive_dais",
}
const ROLE_THEMES := {
	"entrance": ["vigil", "reliquary", "collapse"],
	"junction": ["vigil", "ossuary", "collapse", "reliquary"],
	"gallery": ["burial", "ossuary", "gaol", "vigil"],
	"chamber": ["burial", "ossuary", "gaol", "collapse", "reliquary"],
	"annex": ["gaol", "burial", "ossuary", "collapse"],
	"landmark": ["reliquary", "reliquary", "burial", "ossuary"],
}
const THEMES := {
	"burial": {"bay": "burial_bay", "title": "Built-in tomb", "fallback": "stone_coffin",
		"detail": ["bone_pile", "rubble"]},
	"reliquary": {"bay": "reliquary_bay", "title": "Shrine of the dead", "fallback": "altar",
		"detail": ["rubble"]},
	"ossuary": {"bay": "ossuary_bay", "title": "Ossuary recess", "fallback": "bone_niche",
		"detail": ["rubble", "urns"]},
	"gaol": {"bay": "gaol_bay", "title": "Stone holding cell", "fallback": "wall_shackles",
		"detail": ["rubble", "bone_pile"]},
	"collapse": {"bay": "collapse_bay", "title": "Collapsed wall bay", "fallback": "broken_column",
		"detail": ["rubble", "bone_pile"]},
	"vigil": {"bay": "watch_bay", "title": "Votive recess", "fallback": "grave_marker",
		"detail": ["rubble"]},
}
const FALLBACK_TITLES := {
	"stone_coffin": "Wall-side tomb", "altar": "Wall shrine", "bone_niche": "Bone niche",
	"wall_shackles": "Shackled wall", "broken_column": "Broken pier", "grave_marker": "Votive marker",
}
const MARK_COLORS := {"empty": Color("68b7be"), "filled": Color("e4b467"), "route": Color("646f80")}

static var _marker_mesh := BoxMesh.new()
static var _marker_materials: Dictionary = {}


static func populate(room: Dictionary, doors: Dictionary, socket_seed: int, target: Node3D,
		show_markers: bool, show_contents: bool = true) -> Dictionary:
	var cells: Array[Vector2i] = []
	cells.assign(room.cells)
	cells.sort()
	var room_cells: Dictionary[Vector2i, bool] = {}
	for cell in cells:
		room_cells[cell] = true
	var walkways := _reserve_walkways(room, room_cells, doors)
	var free: Dictionary[Vector2i, bool] = {}
	for cell in cells:
		if not walkways.has(cell):
			free[cell] = true

	var rng := RandomNumberGenerator.new()
	rng.seed = hash([socket_seed, room.id, room.level])
	var options: Array = ROLE_THEMES.get(room.get("role", ""), ROLE_THEMES.chamber)
	var theme: String = options[rng.randi_range(0, options.size() - 1)]
	var style: Dictionary = THEMES[theme]
	var floor_y: float = room.level * DECK_HEIGHT
	var feature: Dictionary = {}
	var arrangement: String = style.title
	if room.get("role") == "landmark" and room.ceiling_height >= 3.0:
		feature = _fit_pair("cenotaph", free, room_cells, walkways, floor_y, rng, Vector3.INF, false)
		if not feature.is_empty():
			arrangement = "Iron cenotaph"
	if feature.is_empty():
		feature = _fit_pair(style.bay, free, room_cells, walkways, floor_y, rng)
	if feature.is_empty():
		feature = _fit_wall_fallback(style.fallback, free, room_cells, walkways, floor_y, rng)
		arrangement = FALLBACK_TITLES[style.fallback] if not feature.is_empty() else "Clear passage"

	var occupied := {}
	var placements: Array[Dictionary] = []
	var secondary: Dictionary = {}
	var has_cenotaph: bool = feature.get("kind") == "cenotaph"
	var has_shrine: bool = feature.get("kind") == "reliquary_bay"
	if not feature.is_empty():
		placements.append(feature)
		for cell: Vector2i in feature.footprint:
			occupied[cell] = true
		if cells.size() >= LARGE_ROOM_CELLS:
			var remaining := free.duplicate()
			for cell: Vector2i in occupied:
				remaining.erase(cell)
			if not has_cenotaph:
				secondary = _fit_pair(FLOOR_ISLANDS[theme], remaining, room_cells, walkways, floor_y, rng,
					feature.position, false)
			if secondary.is_empty():
				var bay: String = style.bay if has_cenotaph else SECONDARY_BAYS[theme]
				secondary = _fit_pair(bay, remaining, room_cells, walkways, floor_y, rng,
					feature.position)
			if not secondary.is_empty():
				secondary.secondary = true
				placements.append(secondary)
				for cell: Vector2i in secondary.footprint:
					occupied[cell] = true
		_place_companions(placements, occupied, free, room_cells, style.detail, floor_y, rng)

	var bounds: Array[AABB] = []
	var light_focus := Vector3.INF
	var focus_direction := Vector3.ZERO
	if show_markers or (show_contents and not placements.is_empty()):
		var group := Node3D.new()
		group.name = "Room%02dSockets" % int(room.id)
		target.add_child(group)
		if show_contents and not feature.is_empty():
			light_focus = feature.position + _heading(feature.facing) * (0.67 if feature.footprint.size() > 1 else 0.15)
			light_focus.y += 1.04 if feature.kind == "gaol_bay" else 0.58
			if has_cenotaph:
				light_focus = feature.position + _heading(feature.facing) * 0.20 + Vector3.UP * 1.15
				focus_direction = _heading(feature.facing)
				_draw_funeral_aisle(group, feature, room_cells, occupied)
			elif has_shrine:
				light_focus = feature.position - _heading(feature.facing) * 0.16 + Vector3.UP * 1.25
				focus_direction = _heading(feature.facing)
			elif feature.footprint.size() == 1 and not secondary.is_empty():
				light_focus = secondary.position + Vector3.UP * 0.62
			for piece in placements:
				bounds.append_array(_draw_piece(group, piece))
		if show_markers:
			_draw_markers(group, cells, walkways, occupied, floor_y)
	var signature := PackedStringArray([theme])
	for piece in placements:
		signature.append("%s:%s:%s:%d" % [piece.kind, piece.position, piece.facing, piece.variant])
	return {
		"filled": occupied.size(), "total": free.size(), "signature": "|".join(signature),
		"arrangement": arrangement, "theme": theme, "blocked_cells": occupied.keys(),
		"placements": placements, "bounds": bounds, "walkways": walkways, "illumination_focus": light_focus,
		"focus_direction": focus_direction,
	}


static func _draw_funeral_aisle(group: Node3D, feature: Dictionary, cells: Dictionary, occupied: Dictionary) -> void:
	var heading: Vector2i = feature.facing
	for step: int in [1, 2]:
		for cell: Vector2i in feature.footprint:
			var next := cell + heading * step
			if not cells.has(next) or occupied.has(next):
				return
		var tile: Vector3 = feature.position + _heading(heading) * (CELL_WIDTH * float(step) + 0.06)
		Props.place(group, "funeral_aisle", tile, heading)


static func _reserve_walkways(room: Dictionary, cells: Dictionary, doors: Dictionary) -> Dictionary:
	var hub: Vector2i = room.center
	var parents := {hub: hub}
	var queue: Array[Vector2i] = [hub]
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for direction: Vector2i in CARDINAL:
			var next := cell + direction
			if cells.has(next) and not parents.has(next):
				parents[next] = cell
				queue.append(next)
	var reserved := {hub: true}
	for endpoint: Vector2i in doors:
		var cell := endpoint
		while parents.has(cell) and not reserved.has(cell):
			reserved[cell] = true
			cell = parents[cell]
	return reserved


static func _fit_pair(kind: String, free: Dictionary, cells: Dictionary, walkways: Dictionary,
		floor_y: float, rng: RandomNumberGenerator, away_from := Vector3.INF, wall_backed := true) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -INF
	for first: Vector2i in free:
		for facing: Vector2i in CARDINAL:
			var side := Vector2i(facing.y, -facing.x)
			var second := first + side
			if not free.has(second):
				continue
			var open_back := int(cells.has(first - facing)) + int(cells.has(second - facing))
			if wall_backed and open_back > 0:
				continue
			var first_front := first + facing
			var second_front := second + facing
			if not (walkways.has(first_front) or walkways.has(second_front)):
				continue
			var at := (_at(first, floor_y) + _at(second, floor_y)) * 0.5 - _heading(facing) * 0.06
			if away_from.is_finite() and at.distance_squared_to(away_from) < 16.0:
				continue
			# Putting the face toward the walked route beats a visually isolated corner.
			var score := float(int(walkways.has(first_front)) + int(walkways.has(second_front))) * 3.0
			score += float(int(cells.has(first_front)) + int(cells.has(second_front))) * 0.8
			if not wall_backed:
				score += float(open_back) * 1.15
			score += rng.randf_range(0.0, 1.6)
			if score > best_score:
				var footprint: Array[Vector2i] = [first, second]
				best = _placement(kind, footprint, facing, at, 0)
				best_score = score
	if wall_backed and not best.is_empty():
		best.variant = rng.randi_range(0, 2)
	return best


static func _fit_wall_fallback(kind: String, free: Dictionary, cells: Dictionary, walkways: Dictionary,
		floor_y: float, rng: RandomNumberGenerator) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -INF
	for cell: Vector2i in free:
		for facing: Vector2i in CARDINAL:
			if cells.has(cell - facing) or not cells.has(cell + facing):
				continue
			var score := 2.0 * float(walkways.has(cell + facing)) + rng.randf_range(0.0, 1.4)
			if score > best_score:
				var offset := 0.44
				if kind in ["bone_niche", "wall_shackles", "grave_marker"]:
					offset = 0.66 if kind == "bone_niche" else 0.80
				var orientation := Vector2i(facing.y, -facing.x) if kind == "stone_coffin" else facing
				var footprint: Array[Vector2i] = [cell]
				best = _placement(kind, footprint, orientation, _at(cell, floor_y) - _heading(facing) * offset, 0)
				best_score = score
	return best


static func _place_companions(placements: Array[Dictionary], occupied: Dictionary, free: Dictionary,
		cells: Dictionary, palette: Array, floor_y: float, rng: RandomNumberGenerator) -> void:
	var feature := placements[0]
	var candidates: Array[Dictionary] = []
	var facing: Vector2i = feature.facing
	for feature_cell: Vector2i in feature.footprint:
		for step: Vector2i in CARDINAL:
			var cell := feature_cell + step
			if not free.has(cell) or occupied.has(cell):
				continue
			var priority := (1.4 if not cells.has(cell - facing) else 0.0) + rng.randf_range(0.0, 1.1)
			candidates.append({"cell": cell, "step": step, "score": priority})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	var limit := mini(2, palette.size()) if feature.footprint.size() > 1 else 1
	var start := rng.randi_range(0, palette.size() - 1)
	var count := 0
	for neighbor in candidates:
		if count >= limit:
			break
		var cell: Vector2i = neighbor.cell
		if occupied.has(cell):
			continue
		var kind: String = palette[(start + count) % palette.size()]
		var position := _at(cell, floor_y) - _heading(neighbor.step) * 0.34
		var footprint: Array[Vector2i] = [cell]
		var piece := _placement(kind, footprint, facing, position, 0)
		piece.companion = true
		placements.append(piece)
		occupied[cell] = true
		count += 1


static func _placement(kind: String, footprint: Array[Vector2i], facing: Vector2i, position: Vector3,
		variant: int) -> Dictionary:
	return {"cell": footprint[0], "footprint": footprint, "kind": kind, "facing": facing,
		"position": position, "variant": variant}


static func _at(cell: Vector2i, floor_y: float) -> Vector3:
	return Vector3(cell.x * CELL_WIDTH, floor_y, cell.y * CELL_WIDTH)


static func _heading(facing: Vector2i) -> Vector3:
	return Vector3(facing.x, 0.0, facing.y)


static func _draw_piece(group: Node3D, piece: Dictionary) -> Array[AABB]:
	var facing: Vector2i = piece.facing
	var at: Vector3 = piece.position
	var kind: String = piece.kind
	if kind == "gaol_bay":
		return Gaol.place(group, at, facing, piece.variant)
	if kind in VAULT_BAYS:
		return Vault.place(group, at, facing, kind, piece.variant)
	if kind in ["collapse_bay", "watch_bay"]:
		var front := _heading(facing)
		var side := Vector3(front.z, 0.0, -front.x)
		if piece.variant == 1:
			side = -side
		var bounds: Array[AABB] = []
		if kind == "collapse_bay":
			bounds.append_array(Props.place(group, "broken_column", at - side * 0.53 - front * 0.41, facing))
			bounds.append_array(Props.place(group, "rubble", at + side * 0.56 - front * 0.18, facing))
			bounds.append_array(Props.place(group, "rubble", at - side * 0.43 + front * 0.28, -facing))
		else:
			bounds.append_array(Props.place(group, "grave_marker", at - front * 0.70, facing))
			bounds.append_array(Props.place(group, "urns", at + side * 0.76 - front * 0.40, facing))
			bounds.append_array(Props.place(group, "floor_votives", at - side * 0.56 - front * 0.13, facing))
		return bounds
	return Props.place(group, kind, at, facing)


static func _draw_markers(group: Node3D, cells: Array[Vector2i], walkways: Dictionary,
		occupied: Dictionary, floor_y: float) -> void:
	for cell in cells:
		var category := "filled" if occupied.has(cell) else ("route" if walkways.has(cell) else "empty")
		if not _marker_materials.has(category):
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = MARK_COLORS[category]
			_marker_materials[category] = material
		var marker := MeshInstance3D.new()
		marker.mesh = _marker_mesh
		marker.material_override = _marker_materials[category]
		marker.scale = Vector3(0.20, 0.018, 0.20)
		marker.position = _at(cell, floor_y + 0.025)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(marker)
