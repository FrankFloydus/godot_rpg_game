@tool
extends Node3D
## Seeded layout and socket study with a standalone first-person playtest.

const Layout = preload("res://scenes/locations/dungeon_preview/dungeon_preview_layout.gd")
const Rooms = preload("res://scenes/locations/dungeon_preview/dungeon_preview_rooms.gd")
const RoomFinish = preload("res://scenes/locations/dungeon_preview/dungeon_preview_room_finish.gd")
const Architecture = preload("res://scenes/locations/dungeon_preview/dungeon_preview_architecture.gd")
const Lighting = preload("res://scenes/locations/dungeon_preview/dungeon_preview_lighting.gd")
const Collision = preload("res://scenes/locations/dungeon_preview/dungeon_preview_collision.gd")
const Playtest = preload("res://shared/world/playtest/dungeon_preview_playtest.gd")
const Thresholds = preload("res://scenes/locations/dungeon_preview/dungeon_preview_thresholds.gd")
const FLOOR_STONE: Texture2D = preload("res://shared/world/materials/masonry/crypt_floor.png")
const WALL_STONE: Texture2D = preload("res://shared/world/materials/masonry/crypt_wall.png")
const DRESSED_STONE: Texture2D = preload("res://shared/world/props/lighting/brazier/crypt_forged_brazier_chisel_limestone.jpg")
const CELL := Rooms.CELL_WIDTH
const DECK := Rooms.DECK_HEIGHT
const WALL_THICKNESS := 0.18
const CUTAWAY_HEIGHT := 0.70
const DOOR_WIDTH := 1.50
const DOOR_HEIGHT := 2.30
const ARCH_WIDTH := 3.30
const ARCH_HEIGHT := 2.65
const PASSAGE_HEIGHT := 3.15
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const FACE_BATCHES := ["wall_face", "wall_return", "door_return", "wall_cap", "ceiling", "stair_wall_face", "stair_ceiling"]
const FLOOR_BATCHES := ["floor", "upper_floor", "corridor", "stair", "door_sill"]
const WALL_BATCHES := ["wall", "wall_face", "wall_return", "door_return", "ceiling", "stair_wall_face", "stair_ceiling"]
const PALETTE := {
	"floor": Color("#ccc2aa"),
	"upper_floor": Color("#d7cbb4"),
	"corridor": Color("#aeb3ab"),
	"wall": Color("#ccc6b8"),
	"wall_face": Color("#ccc6b8"),
	"wall_return": Color("#ccc6b8"),
	"wall_cap": Color("#393d3c"),
	"door_return": Color("#bdb3a2"),
	"door_sill": Color("#827969"),
	"threshold_stone": Color("#a9a393"),
	"ceiling": Color("#aca696"),
	"stair_wall_face": Color("#ccc6b8"),
	"stair_ceiling": Color("#aca696"),
	"stair": Color("#cab798"),
	"stair_edge": Color("#60665e"),
	"edge": Color("#60665e"),
	"entry": Color("#d1a368"),
}

@export_group("Randomize")
@export_tool_button("Randomize Dungeon", "Reload") var randomize_dungeon := _randomize_dungeon
@export_tool_button("Reroll Sockets", "Reload") var reroll_sockets := _reroll_sockets
@export_range(6, 24, 1) var room_count := 14:
	set(value):
		room_count = value
		_request_preview()
## Smallest width or depth of a room footprint, in meters.
@export_range(6, 14, 2, "suffix:m") var minimum_room_side := 6:
	set(value):
		minimum_room_side = _normalize_room_side(value)
		if is_node_ready() and minimum_room_side > maximum_room_side:
			maximum_room_side = minimum_room_side
		_request_preview()
## Largest width or depth of a room footprint, in meters.
@export_range(6, 14, 2, "suffix:m") var maximum_room_side := 10:
	set(value):
		maximum_room_side = _normalize_room_side(value)
		if is_node_ready() and maximum_room_side < minimum_room_side:
			minimum_room_side = maximum_room_side
		_request_preview()
@export var layout_seed := 18302:
	set(value):
		layout_seed = value
		_request_preview()
@export var socket_seed := 731:
	set(value):
		if value != socket_seed:
			_previous_socket_seed = socket_seed
		socket_seed = value
		_request_preview()

@export_group("Viewport")
@export_tool_button("Frame Preview", "Camera3D") var frame_preview := _frame_preview
@export_enum("Full Dungeon", "Room Comparison") var preview_view := 0:
	set(value):
		preview_view = value
		_request_preview()
## Zero chooses the largest shell. Other values select the numbered room.
@export_range(0, 24, 1) var comparison_room := 0:
	set(value):
		comparison_room = value
		_request_preview()
@export_enum("Cutaway", "Full Walls", "Enclosed (See-through)") var wall_view := 2:
	set(value):
		wall_view = value
		_request_preview()
@export var show_contents := true:
	set(value):
		show_contents = value
		_request_preview()
@export var show_sockets := false:
	set(value):
		show_sockets = value
		_request_preview()
@export_custom(PROPERTY_HINT_MULTILINE_TEXT, "", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var preview_details := ""

var _previous_socket_seed: int = 730
var _preview: Node3D
var _queued := false
var _plan: Dictionary
var _plan_seed: int
var _plan_room_count: int
var _plan_room_span := Vector2i.ZERO
var _batches: Dictionary = {}
var _materials: Dictionary = {}
var _view_center := Vector3.ZERO
var _view_span := 24.0
var _entry_cell := Vector3i.ZERO

@onready var _overview_camera: Camera3D = $OverviewCamera
@onready var _entrance_camera: Camera3D = $EntranceCamera
@onready var _player_spawn: Marker3D = $PlayerSpawn


func _ready() -> void:
	if Engine.is_editor_hint():
		_previous_socket_seed = socket_seed - 1
		_request_preview()
	else:
		_start_playtest.call_deferred()


func _start_playtest() -> void:
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	preview_view = 0
	wall_view = 2
	show_sockets = false
	$PreviewLight.hide()
	_rebuild_preview()
	if _plan.is_empty() or _plan.rooms.is_empty():
		return
	Collision.add_geometry(self, _batches, _plan.stairs, CELL, DECK)
	Playtest.spawn(self, _player_spawn.global_transform)


func _request_preview() -> void:
	if not Engine.is_editor_hint() or not is_node_ready() or _queued:
		return
	_queued = true
	_rebuild_preview.call_deferred()


func _randomize_dungeon() -> void:
	layout_seed = _next_seed(layout_seed)
	socket_seed = _next_seed(socket_seed)
	preview_view = 0
	notify_property_list_changed()
	_frame_preview.call_deferred()


func _reroll_sockets() -> void:
	socket_seed = _next_seed(socket_seed)
	notify_property_list_changed()


func _next_seed(previous: int) -> int:
	var value := randi_range(1, 2_147_483_647)
	return value if value != previous else 0


func _normalize_room_side(value: int) -> int:
	return clampi(snappedi(value, int(CELL)), 6, 14)


func _rebuild_preview() -> void:
	_queued = false
	if not is_inside_tree():
		return
	if is_instance_valid(_preview):
		_preview.free()
	_preview = Node3D.new()
	_preview.name = "GeneratedPreview"
	add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	var sides := Vector2i(minimum_room_side, maximum_room_side)
	if _plan.is_empty() or _plan_seed != layout_seed or _plan_room_count != room_count \
			or _plan_room_span != sides:
		var min_cells := roundi(float(sides.x) / CELL)
		var max_cells := roundi(float(sides.y) / CELL)
		_plan = Layout.build(layout_seed, room_count, min_cells, max_cells)
		_plan_seed = layout_seed
		_plan_room_count = room_count
		_plan_room_span = sides
	if _plan.is_empty() or _plan.rooms.is_empty():
		preview_details = "No layout could be generated for this seed."
		notify_property_list_changed()
		return

	var occupancy := _collect_cells(_plan)
	var entry: Dictionary = _plan.rooms[_plan.entry]
	var entry_cell: Vector2i = entry.center
	_entry_cell = Vector3i(entry_cell.x, entry.level, entry_cell.y)
	if preview_view == 1:
		_draw_room_comparison(occupancy)
	else:
		_draw_dungeon(occupancy)
	_update_cameras(occupancy)
	notify_property_list_changed()


func _collect_cells(plan: Dictionary) -> Dictionary:
	var cells := {}
	var doors := {}
	var stair_openings: Dictionary[Vector4i, bool] = {}
	var sealed_edges: Dictionary[Vector4i, bool] = {}
	var door_edges: Dictionary[Vector4i, bool] = {}
	var arch_centers: Dictionary[Vector4i, Vector3] = {}
	var open_edges: Dictionary[Vector4i, bool] = {}
	for pair: Array in plan.sealed_edges:
		sealed_edges[_edge_key(pair[0], pair[1])] = true
	for room: Dictionary in plan.rooms:
		doors[room.id] = {}
		for point: Vector2i in room.cells:
			cells[Vector3i(point.x, room.level, point.y)] = int(room.id)
	for point: Vector3i in plan.corridor_cells:
		cells[point] = -1
	for pair: Array in plan.door_edges:
		door_edges[_edge_key(pair[0], pair[1])] = true
		_reserve_opening(pair, cells, doors)
	for archway: Dictionary in plan.archways:
		var first: Array = archway.edges[0]
		var second: Array = archway.edges[1]
		arch_centers[_edge_key(first[0], first[1])] = (
			_world_point(first[0]) + _world_point(first[1]) + _world_point(second[0]) + _world_point(second[1])) * 0.25
		_reserve_opening(first, cells, doors)
		_reserve_opening(second, cells, doors)
	for pair: Array in plan.open_edges:
		open_edges[_edge_key(pair[0], pair[1])] = true
		_reserve_opening(pair, cells, doors)
	for stair: Dictionary in plan.stairs:
		var lower: Vector3i = stair.lower
		var upper: Vector3i = stair.upper
		var direction := Vector3i(signi(upper.x - lower.x), 0, signi(upper.z - lower.z))
		stair_openings[_edge_key(lower, lower + direction)] = true
		stair_openings[_edge_key(upper, upper - direction)] = true
		for point in [lower, upper]:
			var room_id := int(cells.get(point, -1))
			if room_id >= 0:
				doors[room_id][Vector2i(point.x, point.z)] = true
	# Leave the entrance inspection point free of structural placements.
	var entry: Dictionary = plan.rooms[plan.entry]
	doors[entry.id][entry.center] = true
	return {
		"cells": cells, "doors": doors, "stair_openings": stair_openings,
		"sealed_edges": sealed_edges, "door_edges": door_edges,
		"arch_centers": arch_centers, "open_edges": open_edges,
	}


func _reserve_opening(edge: Array, cells: Dictionary, doors: Dictionary) -> void:
	for point: Vector3i in edge:
		var room_id: int = cells[point]
		if room_id >= 0:
			doors[room_id][Vector2i(point.x, point.z)] = true


func _draw_dungeon(occupancy: Dictionary) -> void:
	_batches.clear()
	var cells: Dictionary = occupancy.cells
	var doors: Dictionary = occupancy.doors
	var floors := {}
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for point: Vector3i in cells:
		var id: int = cells[point]
		var height := _height_for(id)
		var center := _world_point(point)
		minimum = minimum.min(center)
		maximum = maximum.max(center)
		floors[point.y] = true
		_draw_cell(point, id, height, occupancy)
	for stair: Dictionary in _plan.stairs:
		_draw_stair(stair.lower, stair.upper)
	if show_sockets:
		_add_box("entry", _world_point(_entry_cell) + Vector3.UP * 0.018, Vector3(1.05, 0.035, 1.05))
	_emit_batches(_preview)
	var filled := 0
	var total := 0
	var wall_features := 0
	for room: Dictionary in _plan.rooms:
		var result := _furnish_room(room, doors[room.id], _preview, socket_seed)
		if not Engine.is_editor_hint():
			for obstacle: AABB in result.bounds:
				_add_box("socket_solid", obstacle.get_center(), obstacle.size)
		filled += int(result.filled)
		total += int(result.total)
		wall_features += result.fittings.size()
	_view_center = (minimum + maximum) * 0.5
	_view_span = maxf(maximum.x - minimum.x, maximum.z - minimum.z) + 5.0
	var counts: Dictionary = _plan.get("connection_counts", {})
	preview_details = "%s\nRooms %d · Levels %d · Loops %d\nDoors %d · Broad openings %d · Open joins %d · Stairs %d\n%d of %d floor sockets filled · %d wall features" % [
		_plan.pattern, _plan.rooms.size(), floors.size(), _plan.loop_count,
		counts.door, counts.arch, counts.open, _plan.stairs.size(), filled, total, wall_features,
	]


func _furnish_room(room: Dictionary, doors: Dictionary, target: Node3D, seed_value: int) -> Dictionary:
	var result := Rooms.populate(room, doors, seed_value, target, show_sockets, show_contents)
	result.fittings = []
	if wall_view != 0:
		var finish := RoomFinish.place(room, doors, seed_value, target, result)
		result.fittings = finish.fittings
		result.bounds.append_array(finish.bounds)
		if not result.illumination_focus.is_finite():
			result.illumination_focus = finish.illumination_focus
			if not result.fittings.is_empty():
				result.arrangement = String(result.fittings[0].style).replace("_", " ").capitalize()
	if wall_view == 2:
		var vault := Architecture.place(room, doors, target, _height_for(room.id), result.bounds)
		result.bounds.append_array(vault.bounds)
	var light_context := room.duplicate()
	light_context.theme = result.theme
	light_context.illumination_focus = result.illumination_focus
	light_context.focus_direction = result.focus_direction
	var mood := Lighting.add_room_lights(light_context, doors, target, _wall_base_height(_height_for(room.id)),
		result.bounds, seed_value, result.walkways)
	result.profile = mood.profile
	result.bounds.append_array(mood.get("bounds", []))
	return result


func _draw_room_comparison(occupancy: Dictionary) -> void:
	var room: Dictionary = _plan.rooms[0]
	if comparison_room > 0:
		room = _plan.rooms[mini(comparison_room, _plan.rooms.size()) - 1]
	else:
		for candidate: Dictionary in _plan.rooms:
			if candidate.cells.size() > room.cells.size():
				room = candidate
	var bounds: Rect2i = room.rect
	var center := Vector3(
		(bounds.position.x + (bounds.size.x - 1) * 0.5) * CELL,
		float(room.level) * DECK,
		(bounds.position.y + (bounds.size.y - 1) * 0.5) * CELL
	)
	var width := bounds.size.x * CELL
	var offset := width * 0.5 + 1.6
	var baseline := _draw_comparison_copy(room, occupancy, center, -offset, _previous_socket_seed, "Previous")
	var current := _draw_comparison_copy(room, occupancy, center, offset, socket_seed, "Current")
	_view_center = Vector3.ZERO
	_view_span = maxf(offset * 2.0 + width, bounds.size.y * CELL) + 5.0
	preview_details = "Room %d · %s · %s · %d × %d m\nPrevious · %s · %s · %d/%d floor · %d wall\nCurrent · %s · %s · %d/%d floor · %d wall" % [
		int(room.id) + 1, String(room.role).capitalize(), room.shape, int(bounds.size.x * CELL), int(bounds.size.y * CELL),
		baseline.arrangement, baseline.profile, baseline.filled, baseline.total, baseline.fittings.size(),
		current.arrangement, current.profile, current.filled, current.total, current.fittings.size(),
	]


func _draw_comparison_copy(room: Dictionary, occupancy: Dictionary, center: Vector3,
		offset: float, seed_value: int, caption: String) -> Dictionary:
	var copy := Node3D.new()
	copy.position = Vector3(offset, 0.0, 0.0) - center
	_preview.add_child(copy)
	_batches.clear()
	for point: Vector2i in room.cells:
		var cell := Vector3i(point.x, room.level, point.y)
		_draw_cell(cell, room.id, _height_for(room.id), occupancy, true)
	_emit_batches(copy)
	var result := _furnish_room(room, occupancy.doors[room.id], copy, seed_value)
	var label := Label3D.new()
	label.text = "%s · %d" % [caption, seed_value]
	label.position = center + Vector3(0.0, 0.65, (room.rect.size.y * 0.5 + 0.5) * CELL)
	label.font_size = 80
	label.outline_size = 10
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	copy.add_child(label)
	return result


func _draw_cell(point: Vector3i, room_id: int, ceiling: float, occupancy: Dictionary,
		single_room := false) -> void:
	var center := _world_point(point)
	var material := "corridor" if room_id < 0 else ("upper_floor" if point.y > 0 else "floor")
	_add_box(material, center - Vector3.UP * 0.12, Vector3(CELL, 0.24, CELL))
	if wall_view == 2:
		_add_face("ceiling", center + Vector3.UP * ceiling, Vector3.RIGHT * CELL, Vector3.BACK * CELL, Vector3.DOWN)
	var cells: Dictionary = occupancy.cells
	for direction in DIRECTIONS:
		var delta := _grid_direction(direction)
		var neighbor := point + delta
		var edge_key := _edge_key(point, neighbor)
		var edge_center := center + Vector3(delta) * (CELL * 0.5)
		if occupancy.stair_openings.has(edge_key):
			if wall_view == 2 and not single_room:
				var infill := absf(ceiling - PASSAGE_HEIGHT)
				if infill > 0.001:
					var base := edge_center + Vector3.UP * minf(ceiling, PASSAGE_HEIGHT)
					_draw_wall(base, delta, infill, CELL, false, false)
					var depth := Vector3(delta) * WALL_THICKNESS
					var span := Vector3.UP.cross(Vector3(delta)) * CELL
					_add_face("wall_return", base, depth, span, Vector3.DOWN)
					_draw_wall_ends(base, span, Vector3.UP * infill, depth)
			continue
		if cells.has(neighbor):
			if not single_room and (delta.x < 0 or delta.z < 0):
				continue
			var neighbor_ceiling := _height_for(cells[neighbor])
			var height := _wall_base_height(maxf(ceiling, neighbor_ceiling))
			var surround_height := _wall_base_height(minf(ceiling, neighbor_ceiling))
			if occupancy.door_edges.has(edge_key):
				_draw_doorway(edge_center, delta, height, surround_height)
			elif occupancy.arch_centers.has(edge_key):
				_draw_doorway(occupancy.arch_centers[edge_key], delta, height, surround_height,
					CELL * 2.0, ARCH_WIDTH, ARCH_HEIGHT)
			elif wall_view == 2 and occupancy.open_edges.has(edge_key):
				_draw_ceiling_join(edge_center, delta, ceiling, neighbor_ceiling)
			elif occupancy.sealed_edges.has(edge_key):
				_draw_wall(edge_center, delta, height)
			continue
		var outside := edge_center if wall_view == 2 else edge_center - Vector3(delta) * (WALL_THICKNESS * 0.5)
		_draw_wall(outside, delta, _wall_base_height(ceiling), CELL, true)


func _wall_base_height(ceiling: float) -> float:
	return CUTAWAY_HEIGHT if wall_view == 0 else ceiling


func _draw_wall(base: Vector3, direction: Vector3i, height: float, width := CELL,
		exterior := false, cap := true) -> void:
	if wall_view == 2:
		var normal := Vector3(direction)
		var span := Vector3.UP.cross(normal) * width
		var rise := Vector3.UP * height
		var half_depth := normal * (WALL_THICKNESS * 0.5)
		var center := base + rise * 0.5
		if exterior:
			_add_face("wall_face", center, span, rise, -normal)
			base += half_depth
		else:
			_add_face("wall_face", center - half_depth, span, rise, -normal)
			_add_face("wall_face", center + half_depth, span, rise, normal)
		if cap:
			_add_face("wall_cap", base + rise, span, normal * WALL_THICKNESS, Vector3.UP)
			_draw_wall_ends(base, span, rise, normal * WALL_THICKNESS)
		return
	var wall := Vector3(WALL_THICKNESS, height, width) if direction.x != 0 else Vector3(width, height, WALL_THICKNESS)
	_add_box("wall", base + Vector3.UP * (height * 0.5), wall)
	if wall_view == 0:
		_add_box("edge", base + Vector3.UP * height, Vector3(wall.x, 0.045, wall.z))


func _draw_doorway(base: Vector3, direction: Vector3i, height: float, surround_height: float, span := CELL,
		opening_width := DOOR_WIDTH, opening_height := DOOR_HEIGHT) -> void:
	var side := Vector3.UP.cross(Vector3(direction))
	var jamb_width := (span - opening_width) * 0.5
	var offset := side * ((opening_width + jamb_width) * 0.5)
	var jamb_height := minf(height, opening_height)
	_draw_wall(base + offset, direction, jamb_height, jamb_width, false, false)
	_draw_wall(base - offset, direction, jamb_height, jamb_width, false, false)
	if wall_view == 2:
		var depth := Vector3(direction) * WALL_THICKNESS
		var jamb_center := base + Vector3.UP * (jamb_height * 0.5)
		var clear_edge := side * (opening_width * 0.5)
		var rise := Vector3.UP * jamb_height
		_add_face("door_return", jamb_center + clear_edge, depth, rise, -side)
		_add_face("door_return", jamb_center - clear_edge, depth, rise, side)
		_add_face("door_return", base + rise, depth, side * opening_width, Vector3.DOWN)
		# The reveal closes the aperture sides; close only the far ends of the two jambs here.
		_draw_wall_ends(base, side * span, rise, depth)
	if height > opening_height:
		_draw_wall(base + Vector3.UP * opening_height, direction, height - opening_height, span)
	var sill_depth := WALL_THICKNESS + 0.16
	var sill := Vector3(sill_depth, 0.025, opening_width) if direction.x != 0 else Vector3(opening_width, 0.025, sill_depth)
	_add_box("door_sill", base + Vector3.UP * 0.010, sill)
	var variant := hash([layout_seed, base, opening_width])
	for stone in Thresholds.stones(base, direction, opening_width, opening_height, surround_height, variant):
		_add_transform("threshold_stone", stone)


func _draw_ceiling_join(base: Vector3, direction: Vector3i, first: float, second: float) -> void:
	var height := absf(first - second)
	if height <= 0.001:
		return
	var normal := Vector3(direction) if first > second else -Vector3(direction)
	var span := Vector3.UP.cross(normal) * CELL
	var rise := Vector3.UP * height
	# The wall lies on the shared roof edge and faces the taller room.
	_add_face("wall_face", base + Vector3.UP * minf(first, second) + rise * 0.5, span, rise, -normal)


func _draw_wall_ends(base: Vector3, span: Vector3, rise: Vector3, depth: Vector3) -> void:
	var midpoint := base + rise * 0.5
	_add_face("wall_return", midpoint + span * 0.5, depth, rise, span)
	_add_face("wall_return", midpoint - span * 0.5, depth, rise, -span)


func _draw_stair(lower: Vector3i, upper: Vector3i) -> void:
	var lower_center := _world_point(lower)
	var upper_center := _world_point(upper)
	var direction := Vector3(upper_center.x - lower_center.x, 0.0, upper_center.z - lower_center.z).normalized()
	# The endpoints are floor cells. The flight occupies only the gap between their faces.
	var start := lower_center + direction * (CELL * 0.5)
	var finish := upper_center - direction * (CELL * 0.5)
	var distance := (finish - start).dot(direction)
	var sideways := Vector3.UP.cross(direction)
	var steps := roundi(DECK / 0.20)
	var tread := distance / steps
	var size := Vector3(tread, 0.28, CELL) if direction.x != 0.0 else Vector3(CELL, 0.28, tread)
	for step in range(steps):
		var rise := DECK * float(step + 1) / steps
		var at := start + direction * ((float(step) + 0.5) * tread)
		at.y += rise - 0.14
		_add_box("stair", at, size)
	var climb := (finish - start).normalized()
	var normal := climb.cross(sideways).normalized()
	var basis := Basis(sideways, normal, climb)
	var trim_height := 0.28
	# Account for the horizontal projection of the tilted thickness at each end.
	var trim_length := (distance - absf(normal.dot(direction)) * trim_height) / climb.dot(direction)
	for side: float in [-1.0, 1.0]:
		var rail := (start + finish) * 0.5 + sideways * (side * 0.91) + Vector3.UP * 0.16
		_add_box("stair_edge", rail, Vector3(0.09, trim_height, trim_length), basis)
	if wall_view == 2:
		var slope := finish - start
		var midpoint := (start + finish) * 0.5
		var rise := Vector3.UP * PASSAGE_HEIGHT
		var side_offset := sideways * (CELL * 0.5)
		_add_face("stair_wall_face", midpoint + rise * 0.5 - side_offset, slope, rise, sideways)
		_add_face("stair_wall_face", midpoint + rise * 0.5 + side_offset, slope, rise, -sideways)
		_add_face("stair_ceiling", midpoint + rise, sideways * CELL, slope, Vector3.DOWN)


func _add_box(material: String, center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	_add_transform(material, Transform3D(basis.scaled_local(size), center))


func _add_face(material: String, center: Vector3, span: Vector3, rise: Vector3, toward: Vector3) -> void:
	var normal := span.cross(rise).normalized()
	if normal.dot(toward) < 0.0:
		span = -span
		normal = -normal
	_add_transform(material, Transform3D(Basis(span, rise, normal), center))


func _add_transform(material: String, transform_value: Transform3D) -> void:
	if not _batches.has(material):
		_batches[material] = []
	_batches[material].append(transform_value)


func _emit_batches(target: Node3D) -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for key: String in _batches:
		if not _materials.has(key):
			var material := StandardMaterial3D.new()
			material.albedo_color = PALETTE[key]
			material.roughness = 1.0
			material.metallic_specular = 0.0
			material.cull_mode = BaseMaterial3D.CULL_BACK
			if key in FLOOR_BATCHES or key in WALL_BATCHES:
				material.albedo_texture = FLOOR_STONE if key in FLOOR_BATCHES else WALL_STONE
				material.uv1_triplanar = true
				material.uv1_world_triplanar = true
				var repeat := 0.50 if key in FLOOR_BATCHES else 0.65
				material.uv1_scale = Vector3.ONE * repeat
			elif key == "threshold_stone":
				material.albedo_texture = DRESSED_STONE
				material.uv1_triplanar = true
				material.uv1_world_triplanar = true
				material.uv1_scale = Vector3.ONE * 0.72
			_materials[key] = material
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = quad if key in FACE_BATCHES else box
		var transforms: Array = _batches[key]
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = key.to_pascal_case()
		instance.multimesh = batch
		instance.material_override = _materials[key]
		if key in ["ceiling", "stair_ceiling"]:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		target.add_child(instance)


func _height_for(id: int) -> float:
	return PASSAGE_HEIGHT if id < 0 else float(_plan.rooms[id].get("ceiling_height", 3.6))


func _world_point(point: Vector3i) -> Vector3:
	return Vector3(point.x * CELL, point.y * DECK, point.z * CELL)


func _grid_direction(direction: Vector2i) -> Vector3i:
	return Vector3i(direction.x, 0, direction.y)


func _edge_key(first: Vector3i, second: Vector3i) -> Vector4i:
	return Vector4i(mini(first.x, second.x), first.y, mini(first.z, second.z), int(first.x != second.x))


func _update_cameras(occupancy: Dictionary) -> void:
	var angle := Vector3(0.33, 1.0, 0.44) if preview_view == 0 else Vector3(0.0, 0.92, 0.84)
	_overview_camera.size = _view_span * 1.20
	var center := to_global(_view_center)
	_overview_camera.look_at_from_position(center + angle.normalized() * (_view_span + 10.0), center)
	var heading := Vector3i.FORWARD
	var longest := -1
	var cells: Dictionary = occupancy.cells
	for direction in DIRECTIONS:
		var delta := _grid_direction(direction)
		var cursor := _entry_cell
		while cells.has(cursor + delta) and not occupancy.sealed_edges.has(_edge_key(cursor, cursor + delta)):
			cursor += delta
		var distance := absi(cursor.x - _entry_cell.x) + absi(cursor.z - _entry_cell.z)
		if occupancy.stair_openings.has(_edge_key(cursor, cursor + delta)):
			distance += 3
		if distance > longest:
			longest = distance
			heading = delta
	var eye := to_global(_world_point(_entry_cell) + Vector3.UP * 1.65)
	_entrance_camera.look_at_from_position(eye, eye + global_basis * Vector3(heading))
	var feet := to_global(_world_point(_entry_cell) + Vector3.UP * 0.04)
	_player_spawn.look_at_from_position(feet, feet + global_basis * Vector3(heading))


func _frame_preview() -> void:
	if not Engine.is_editor_hint() or not is_node_ready() or _plan.is_empty():
		return
	var viewport := EditorInterface.get_editor_viewport_3d()
	if not is_instance_valid(viewport):
		return
	var camera := viewport.get_camera_3d()
	if is_instance_valid(camera):
		camera.global_transform = _overview_camera.global_transform
		if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
			camera.size = _overview_camera.size
