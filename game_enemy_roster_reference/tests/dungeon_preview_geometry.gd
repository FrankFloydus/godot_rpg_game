extends SceneTree
## Checks generated shells, walkable routes, furnished rooms, and usable light sites.

const PreviewScene := preload("res://scenes/locations/dungeon_preview/dungeon_preview.tscn")
const Rooms := preload("res://scenes/locations/dungeon_preview/dungeon_preview_rooms.gd")
const Finish := preload("res://scenes/locations/dungeon_preview/dungeon_preview_room_finish.gd")
const Lighting := preload("res://scenes/locations/dungeon_preview/dungeon_preview_lighting.gd")
const Gaol := preload("res://scenes/locations/dungeon_preview/dungeon_preview_gaol.gd")
const CELL_SIZE := 2.0
const DECK_HEIGHT := 4.8
const DOOR_HEIGHT := 2.30
const DOOR_WIDTH := 1.50
const ARCH_HEIGHT := 2.65
const ARCH_WIDTH := 3.30
const WALL_THICKNESS := 0.18
const CORRIDOR_HEIGHT := 3.15
const EPSILON := 0.0003
const DIRECTIONS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const DRESSING_SEED := 721
const PLAYER_RADIUS := 0.31
const PLAYER_HEIGHT := 1.65
const PLAYER_EYE_HEIGHT := 1.56
const BUILT_IN_BAYS := ["gaol_bay", "burial_bay", "reliquary_bay", "ossuary_bay", "watch_bay", "collapse_bay"]

var _checks := 0
var _failures := 0
var _stair_directions: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var preview := PreviewScene.instantiate()
	root.add_child(preview)
	_check(not preview.has_node("GeneratedPreview"), "A child preview waits for an explicit runtime rebuild")
	_check(preview.get("wall_view") == 2, "Enclosed is the default editor view")
	var joined_layouts := 0
	var total_closed_edges := 0
	var total_archways := 0
	var total_open_edges := 0
	var looped_layouts := 0
	var dressing := {"rooms": 0, "lit": 0, "changed": 0, "theme_changes": 0, "light_changes": 0,
		"themes": {}, "profiles": {}, "kinds": {}, "fixture_kinds": {}, "bays": {}, "companions": 0,
		"wall_styles": {}, "wall_fittings": 0, "large_rooms": 0, "rooms_without_floor_fittings": 0,
		"secondary_features": 0}
	for index in range(16):
		var seed_value := 4293 + 17 * index
		preview.set("layout_seed", seed_value)
		preview.set("room_count", [11, 14, 20][index % 3])
		var wall_view := index % 3
		preview.set("wall_view", wall_view)
		preview.set("show_contents", false)
		# Invoke the production builder explicitly in this headless fixture.
		preview.call("_rebuild_preview")
		var plan: Dictionary = preview.get("_plan")
		var geometry := preview.get_node("GeneratedPreview")
		var batches: Dictionary = preview.get("_batches")
		var slabs := _batch_bounds(geometry, batches, "Floor") + _batch_bounds(geometry, batches, "UpperFloor") + _batch_bounds(geometry, batches, "Corridor")
		var treads := _batch_bounds(geometry, batches, "Stair")
		var trim := _batch_bounds(geometry, batches, "StairEdge")
		var walls := _batch_bounds(geometry, batches, "Wall")
		var thresholds := _batch_bounds(geometry, batches, "ThresholdStone")
		_check_threshold_clearance(plan, thresholds, wall_view, seed_value)
		var surfaces := {}
		if wall_view == 2:
			_check(walls.is_empty(), "Enclosed walls use one-sided faces")
			for batch_name in ["WallFace", "WallReturn", "DoorReturn", "Ceiling"]:
				surfaces[batch_name] = _one_sided_surfaces(geometry, batches, batch_name)
			if not plan.stairs.is_empty():
				for batch_name in ["StairCeiling", "StairWallFace"]:
					surfaces[batch_name] = _one_sided_surfaces(geometry, batches, batch_name)
		var closed_edges: Array = plan.get("sealed_edges", [])
		total_closed_edges += closed_edges.size()
		total_archways += plan.get("archways", []).size()
		total_open_edges += plan.get("open_edges", []).size()
		looped_layouts += int(plan.get("loop_count", 0) > 0)
		if _check_connections(plan, closed_edges, walls, surfaces, seed_value, wall_view):
			joined_layouts += 1
		var occupancy: Dictionary = preview.call("_collect_cells", plan)
		_check_opening_reservations(plan, occupancy, seed_value)
		_check_wall_edges(plan, occupancy.cells, seed_value)
		if index < 6:
			for room: Dictionary in plan.rooms:
				_check_dressed_room(room, occupancy.doors[room.id], seed_value, dressing)
		for stair: Dictionary in plan.stairs:
			_check_stair(stair, slabs, treads, trim, walls, surfaces, seed_value)
	_check(_stair_directions.size() == 4, "Sampled staircases rising along all four horizontal directions")
	_check(joined_layouts >= 8, "The sampled layouts commonly include direct room joins")
	_check(total_closed_edges > 0, "The sample also includes adjacent rooms separated by a wall")
	_check(total_archways > 0 and total_open_edges > 0, "The sample includes both broad arches and open room joins")
	_check(looped_layouts > 8, "Most sampled layouts include a physical route loop")
	_check(dressing.changed * 2 > dressing.rooms, "Adjacent socket seeds visibly rearrange most sampled rooms")
	_check(dressing.theme_changes > 0 and dressing.themes.size() >= 4,
		"Rerolls can change the room's composition and the sample uses distinct themes")
	_check(dressing.kinds.size() >= 7, "The sample places a varied family of dungeon objects")
	_check(dressing.bays.get("gaol_bay", 0) > 0, "The sample fits built-in prison architecture")
	_check(dressing.bays.get("burial_bay", 0) > 0, "The sample fits built-in burial architecture")
	_check(dressing.bays.size() >= 4, "The sample fits several types of built-in bays")
	_check(dressing.companions > 0, "The sample includes offset dressing alongside a built-in feature")
	_check(dressing.lit * 5 >= dressing.rooms * 4 and dressing.profiles.size() >= 4 and dressing.light_changes > 0,
		"Most rooms have a reachable light across different atmosphere profiles")
	_check(dressing.fixture_kinds.size() >= 2, "The light profiles place different kinds of practical fixtures")
	_check(dressing.wall_styles.size() >= 4 and dressing.large_rooms > 0,
		"The sample finishes large rooms and uses several styles of mounted architecture")
	_check(dressing.secondary_features > 0, "The sample includes additional floor features in large rooms")
	_check_fully_reserved_room(preview)
	_check_blocked_fixture()
	_check_gaol_reveal()
	_check_funerary_landmark(preview)
	preview.free()
	print("Dungeon dressing: %d rooms, %d rerolled, %d theme changes, %d light changes, %d lit, %d themes, %d profiles, %d prop kinds, %d fixture kinds" % [
		dressing.rooms, dressing.changed, dressing.theme_changes, dressing.light_changes, dressing.lit, dressing.themes.size(),
		dressing.profiles.size(), dressing.kinds.size(), dressing.fixture_kinds.size(),
	])
	print("Dungeon architecture: %s, %d adjacent companions" % [dressing.bays, dressing.companions])
	print("Dungeon wall finishes: %d fittings, %d styles, %d large room rolls, %d rolls without floor fittings, %d secondary features" % [
		dressing.wall_fittings, dressing.wall_styles.size(), dressing.large_rooms, dressing.rooms_without_floor_fittings,
		dressing.secondary_features,
	])
	print("Dungeon preview geometry: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_funerary_landmark(preview: Node3D) -> void:
	preview.set("layout_seed", 18302)
	preview.set("socket_seed", 731)
	preview.set("room_count", 14)
	preview.set("wall_view", 2)
	preview.set("show_contents", true)
	preview.call("_rebuild_preview")
	var plan: Dictionary = preview.get("_plan")
	var landmark_id := -1
	for room: Dictionary in plan.rooms:
		if room.role == "landmark":
			landmark_id = room.id
			break
	var generated := preview.get_node("GeneratedPreview") as Node3D
	var cenotaphs := generated.find_children("Cenotaph", "Node3D", true, false)
	if not _check(landmark_id >= 0 and cenotaphs.size() == 1,
			"The default preview builds one cenotaph in its landmark room"):
		return
	var cenotaph := cenotaphs[0] as Node3D
	_check(cenotaph.get_parent().name == "Room%02dSockets" % landmark_id,
		"The cenotaph belongs to the landmark room's sockets")
	var lamp := generated.get_node_or_null("Room%02dLighting/Sconce1Pool" % landmark_id) as SpotLight3D
	var focus := cenotaph.global_position + cenotaph.global_basis.z * 0.20 + Vector3.UP * 1.15
	_check(lamp != null and (-lamp.global_basis.z).dot(lamp.global_position.direction_to(focus)) > 0.995,
		"The landmark sconce aims at the cenotaph")
	var vault_name := "Room%02dStoneVault" % landmark_id
	var vault := generated.get_node_or_null(vault_name) as MeshInstance3D
	var floor_y: float = plan.rooms[landmark_id].level * DECK_HEIGHT
	_check(vault != null and vault.get_aabb().position.y >= floor_y + 2.26 and vault.has_node("VaultCollision"),
		"The landmark vault leaves head clearance and supplies its real collision")
	preview.set("show_contents", false)
	preview.call("_rebuild_preview")
	generated = preview.get_node("GeneratedPreview") as Node3D
	_check(generated.has_node(vault_name) and generated.find_children("Cenotaph", "Node3D", true, false).is_empty(),
		"Show Contents hides the cenotaph while the fitted vault remains")


func _check_dressed_room(room: Dictionary, doors: Dictionary, seed_value: int, totals: Dictionary) -> void:
	var label := "Seed %d room %d" % [seed_value, room.id]
	var room_tree := Node3D.new()
	root.add_child(room_tree)
	var contents := Rooms.populate(room, doors, DRESSING_SEED, room_tree, false, true)
	var finish := Finish.place(room, doors, DRESSING_SEED, room_tree, contents)
	var obstacles: Array[AABB] = contents.bounds + finish.bounds
	var lights := _dress_lights(room, doors, room_tree, DRESSING_SEED, contents, finish, obstacles)
	_check_room_contents(room, doors, contents, label, totals)
	_check_wall_finish(room, contents, finish, label, totals)
	_check_light_sites(lights, obstacles, label)
	_check_drawn_lights(room_tree, lights.fixtures, label)
	_check_clearance(lights.bounds, contents.walkways, int(room.level), label + " lighting solids")
	for placement: Dictionary in contents.placements:
		totals.kinds[placement.kind] = true
	for fixture: Dictionary in lights.fixtures:
		totals.fixture_kinds[fixture.kind] = true
	totals.rooms += 1
	totals.lit += int(not lights.fixtures.is_empty())
	totals.themes[contents.theme] = true
	totals.profiles[lights.profile] = true
	room_tree.free()

	var comparison := Node3D.new()
	comparison.position = Vector3(-53.0, -room.level * DECK_HEIGHT, 18.0)
	comparison.rotation.y = 0.6
	root.add_child(comparison)
	var repeat := Rooms.populate(room, doors, DRESSING_SEED, comparison, false, true)
	var repeat_finish := Finish.place(room, doors, DRESSING_SEED, comparison, repeat)
	var repeat_obstacles: Array[AABB] = repeat.bounds + repeat_finish.bounds
	var repeat_light := _dress_lights(room, doors, comparison, DRESSING_SEED, repeat, repeat_finish, repeat_obstacles)
	_check(repeat.signature == contents.signature and repeat.placements == contents.placements
		and repeat.bounds == contents.bounds, label + " replays props in room-local coordinates")
	_check(repeat_finish.fittings == finish.fittings and repeat_finish.bounds == finish.bounds,
		label + " replays wall finishes under a translated and rotated comparison parent")
	_check(repeat_light.profile == lights.profile and repeat_light.fixtures == lights.fixtures,
		label + " replays lights in room-local coordinates")
	comparison.free()

	var rerolled := Node3D.new()
	root.add_child(rerolled)
	var changed := Rooms.populate(room, doors, DRESSING_SEED + 1, rerolled, false, true)
	var changed_finish := Finish.place(room, doors, DRESSING_SEED + 1, rerolled, changed)
	var changed_obstacles: Array[AABB] = changed.bounds + changed_finish.bounds
	var changed_lights := _dress_lights(room, doors, rerolled, DRESSING_SEED + 1, changed, changed_finish, changed_obstacles)
	_check_room_contents(room, doors, changed, label + " rerolled", totals)
	_check_wall_finish(room, changed, changed_finish, label + " rerolled", totals)
	_check_light_sites(changed_lights, changed_obstacles, label + " rerolled")
	_check_clearance(changed_lights.bounds, changed.walkways, int(room.level), label + " rerolled lighting solids")
	_check(changed.walkways == contents.walkways, label + " keeps its layout and approaches across socket rolls")
	totals.changed += int(changed.signature != contents.signature)
	totals.theme_changes += int(changed.theme != contents.theme)
	totals.light_changes += int(changed_lights.profile != lights.profile or changed_lights.fixtures != lights.fixtures)
	rerolled.free()


func _dress_lights(room: Dictionary, doors: Dictionary, target: Node3D, seed_value: int,
		contents: Dictionary, finish: Dictionary, obstacles: Array[AABB]) -> Dictionary:
	var themed := room.duplicate()
	themed.theme = contents.theme
	themed.illumination_focus = contents.illumination_focus if contents.illumination_focus.is_finite() else finish.illumination_focus
	return Lighting.add_room_lights(themed, doors, target, float(room.ceiling_height),
		obstacles, seed_value, contents.walkways)


func _check_wall_finish(room: Dictionary, contents: Dictionary, finish: Dictionary, label: String,
		totals: Dictionary) -> void:
	var large: bool = room.cells.size() >= 18
	var fittings: Array = finish.fittings
	var needed := 2 if large else 1
	_check(fittings.size() >= needed, label + " has %d distinct architectural wall treatments" % needed)
	_check(not finish.bounds.is_empty(), label + " wall treatments include physical surfaces")
	_check_clearance(finish.bounds, contents.walkways, int(room.level), label + " wall finishes")
	totals.large_rooms += int(large)
	totals.rooms_without_floor_fittings += int(contents.placements.is_empty())
	if contents.placements.is_empty():
		_check(finish.illumination_focus.is_finite(), label + " has a lighting focus without floor furnishings")
	var centers: Array[Vector3] = []
	for fitting: Dictionary in fittings:
		var center: Vector3 = fitting.center
		var inward: Vector2i = fitting.inward
		var edges: Array = fitting.edges
		var direction := Rooms.CARDINAL.find(-inward)
		_check(center.is_finite() and absf(center.y - float(room.level) * DECK_HEIGHT) < EPSILON,
			label + " mounts the finish on its own floor")
		if _check(direction >= 0 and not edges.is_empty(), label + " has an oriented wall backing"):
			var midpoint := Vector2.ZERO
			for cell: Vector2i in edges:
				var wall := Vector3i(cell.x, cell.y, direction)
				_check(wall in room.wall_edges, label + " mounts only on a solid wall edge")
				midpoint += Vector2(cell)
			midpoint = midpoint * CELL_SIZE / float(edges.size()) - Vector2(inward) * CELL_SIZE * 0.5
			_check(Vector2(center.x, center.z).distance_to(midpoint) <= WALL_THICKNESS + EPSILON,
				label + " preserves the center of its mounted wall run")
			_check(fitting.span >= 1.4 and fitting.span < float(edges.size()) * CELL_SIZE,
				label + " fills a substantial span of its wall backing")
		for observer: Vector2i in fitting.seen:
			_check(observer in room.cells, label + " can be seen from a position inside the room")
		centers.append(center)
		totals.wall_styles[fitting.style] = true
		totals.wall_fittings += 1
	if large and centers.size() >= 2:
		var separated := false
		for first in centers.size():
			for second in range(first + 1, centers.size()):
				separated = separated or centers[first].distance_to(centers[second]) >= CELL_SIZE - EPSILON
		_check(separated, label + " spreads its architectural treatments across separate wall sites")


func _check_fully_reserved_room(preview: Node) -> void:
	preview.set("layout_seed", 18334)
	preview.set("socket_seed", 731)
	preview.set("room_count", 14)
	preview.set("wall_view", 2)
	for show_contents: bool in [true, false]:
		preview.set("show_contents", show_contents)
		preview.call("_rebuild_preview")
		var plan: Dictionary = preview.get("_plan")
		var room: Dictionary = plan.rooms[plan.entry]
		var occupancy: Dictionary = preview.call("_collect_cells", plan)
		var scratch := Node3D.new()
		root.add_child(scratch)
		var floor := Rooms.populate(room, occupancy.doors[room.id], 731, scratch, false, show_contents)
		_check(floor.placements.is_empty() and floor.walkways.size() == room.cells.size(),
			"Seed 18334 room 1 reproduces an entirely reserved floor without furnishings")
		var finish := Finish.place(room, occupancy.doors[room.id], 731, scratch, floor)
		_check(not finish.fittings.is_empty() and finish.illumination_focus.is_finite(),
			"Seed 18334 room 1 has an architectural feature and light focus with Show Contents %s" % show_contents)
		var generated := preview.get_node("GeneratedPreview")
		var mount := generated.get_node_or_null("Room%02dFinish" % int(room.id))
		if _check(mount != null, "Seed 18334 full preview instantiates wall architecture"):
			_check(not mount.find_children("*", "MeshInstance3D", true, false).is_empty(),
				"Seed 18334 full preview renders masonry when the entire floor is reserved")
		var batches: Dictionary = preview.get("_batches")
		var submitted: Array[AABB] = []
		var unit_box := AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
		for placement: Transform3D in batches.get("socket_solid", []):
			submitted.append(placement * unit_box)
		for solid: AABB in finish.bounds:
			_check(submitted.any(func(box: AABB) -> bool: return solid.is_equal_approx(box)),
				"Seed 18334 preview submits the mounted masonry to dungeon collision")
		scratch.free()


func _check_room_contents(room: Dictionary, doors: Dictionary, contents: Dictionary, label: String,
		totals: Dictionary) -> void:
	var walkways: Dictionary = contents.walkways
	var claimed: Dictionary = {}
	var main_footprint := {}
	var companions: Array[Dictionary] = []
	var primary := Vector3.INF
	for door: Vector2i in doors:
		_check(walkways.has(door), label + " keeps the reserved doorway or stair cell")
	for placement: Dictionary in contents.placements:
		var cell: Vector2i = placement.cell
		var kind: String = placement.kind
		var footprint: Array = placement.get("footprint", [])
		var facing: Vector2i = placement.facing
		var position: Vector3 = placement.get("position", Vector3.INF)
		var is_companion: bool = placement.get("companion", false)
		var name := "%s %s" % [label, kind]
		_check(kind not in ["iron_grate", "iron_cage"], name + " uses architecture for prison dressing")
		_check(facing.length_squared() == 1 and int(placement.get("variant", -1)) >= 0,
			name + " has an oriented deterministic variant")
		if not _check(cell in footprint, name + " keeps its primary cell in its declared footprint"):
			continue
		var origin_in_footprint := false
		for socket: Vector2i in footprint:
			_check(socket in room.cells and not claimed.has(socket) and not walkways.has(socket),
				name + " claims each unused socket outside the reserved route")
			claimed[socket] = true
			if not is_companion:
				main_footprint[socket] = true
			var offset := Vector2(position.x, position.z) - Vector2(socket) * CELL_SIZE
			origin_in_footprint = origin_in_footprint or maxf(absf(offset.x), absf(offset.y)) <= CELL_SIZE * 0.5 + EPSILON
		_check(position.is_finite() and absf(position.y - float(room.level) * DECK_HEIGHT) < EPSILON
			and origin_in_footprint, name + " uses a floor origin within its claimed footprint")
		if kind in BUILT_IN_BAYS:
			totals.bays[kind] = int(totals.bays.get(kind, 0)) + 1
			_check_bay_backing(room, footprint, facing, name)
		elif kind == "wall_shackles":
			_check(cell - facing not in room.cells, name + " mount on the inside face of a solid wall")
		if is_companion:
			companions.append(placement)
		elif placement.get("secondary", false):
			totals.secondary_features += 1
			_check(room.cells.size() >= 18 and primary.is_finite() and position.distance_to(primary) >= CELL_SIZE,
				name + " provides separated floor architecture in a large room")
		else:
			primary = position
	for companion in companions:
		totals.companions += 1
		var cell: Vector2i = companion.cell
		var offset := Vector2(companion.position.x, companion.position.z) - Vector2(cell) * CELL_SIZE
		var close := false
		for direction: Vector2i in Rooms.CARDINAL:
			if main_footprint.has(cell + direction) and offset.dot(Vector2(direction)) > 0.10:
				close = true
				break
		_check(close, label + " companion offsets toward the neighboring feature")
	_check_clearance(contents.bounds, walkways, int(room.level), label + " prop solids")


func _check_bay_backing(room: Dictionary, footprint: Array, facing: Vector2i, name: String) -> void:
	if not _check(footprint.size() == 2, name + " claims two adjoining sockets"):
		return
	var side: Vector2i = footprint[1] - footprint[0]
	_check(side.length_squared() == 1 and side.x * facing.x + side.y * facing.y == 0,
		name + " shares one backing edge across both sockets")
	_check(footprint.all(func(socket: Vector2i) -> bool: return socket - facing not in room.cells),
		name + " is backed by masonry across its full width")
	_check(footprint.any(func(socket: Vector2i) -> bool: return socket + facing in room.cells),
		name + " faces accessible room floor")


func _check_clearance(solids: Array[AABB], walkways: Dictionary, level: int, label: String) -> void:
	var route := _walkway_boxes(walkways, level)
	for solid: AABB in solids:
		_check(not route.any(func(sweep: AABB) -> bool: return solid.intersects(sweep)),
			label + " leave capsule clearance along the route")


func _walkway_boxes(walkways: Dictionary, level: int) -> Array[AABB]:
	var route: Array[AABB] = []
	for cell: Vector2i in walkways:
		var center := _center(Vector3i(cell.x, level, cell.y))
		var footprint := Vector3(PLAYER_RADIUS, 0.0, PLAYER_RADIUS)
		var capsule := AABB(center - footprint, footprint * 2.0 + Vector3.UP * PLAYER_HEIGHT)
		route.append(capsule)
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if walkways.has(cell + direction):
				route.append(capsule.merge(AABB(capsule.position + Vector3(direction.x, 0, direction.y) * CELL_SIZE, capsule.size)))
	return route


func _check_light_sites(lights: Dictionary, obstacles: Array[AABB], label: String) -> void:
	for fixture: Dictionary in lights.fixtures:
		var bounds: AABB = fixture.bounds
		var observer: Vector3 = fixture.observer
		var emitter: Vector3 = fixture.emitter
		_check(fixture.approach_cells > 0 and observer.distance_squared_to(emitter) > 0.1,
			label + " has a reachable eye point for its %s" % fixture.kind)
		var body := AABB(observer - Vector3(PLAYER_RADIUS, PLAYER_EYE_HEIGHT, PLAYER_RADIUS),
			Vector3(PLAYER_RADIUS * 2.0, PLAYER_HEIGHT, PLAYER_RADIUS * 2.0))
		_check(not obstacles.any(func(solid: AABB) -> bool: return solid.intersects(body)),
			label + " keeps a playable viewing position for its %s" % fixture.kind)
		_check(not obstacles.any(func(solid: AABB) -> bool: return solid.intersects(bounds)),
			label + " mounts its %s outside the prop solids" % fixture.kind)
		_check(not obstacles.any(func(solid: AABB) -> bool: return solid.intersects_segment(observer, emitter) != null),
			label + " leaves a clear sightline to its %s" % fixture.kind)


func _check_drawn_lights(target: Node3D, fixtures: Array[Dictionary], label: String) -> void:
	var actual := target.find_children("*", "Light3D", true, false)
	for fixture in fixtures:
		var matched := false
		for node in actual:
			var light := node as Light3D
			if target.to_local(light.global_position).distance_to(fixture.emitter) < EPSILON:
				matched = light.light_energy > 0.0 and light.visible
				if matched:
					break
		_check(matched, label + " draws a live emitter at the chosen %s" % fixture.kind)


func _check_blocked_fixture() -> void:
	var cells: Array[Vector2i] = []
	for x in range(4):
		for z in range(4):
			cells.append(Vector2i(x, z))
	var room := {"id": 1, "rect": Rect2i(0, 0, 4, 4), "level": 0, "role": "entrance", "theme": "vigil",
		"cells": cells, "center": Vector2i(1, 1), "ceiling_height": 3.2}
	var doors := {Vector2i(0, 1): true}
	var walkways := {Vector2i(0, 1): true, Vector2i(1, 1): true, Vector2i(2, 1): true}
	var room_tree := Node3D.new()
	root.add_child(room_tree)
	var hidden := Rooms.populate(room, doors, DRESSING_SEED, room_tree, false, false)
	_check(hidden.bounds.is_empty() and room_tree.get_child_count() == 0,
		"Hidden contents create no visual props or phantom blockers for lights and movement")
	var clear := Lighting.add_room_lights(room, doors, room_tree, 3.2, [], DRESSING_SEED, walkways)
	if _check(not clear.fixtures.is_empty(), "Light-obstruction regression fixture has an initial fixture"):
		var fixture: Dictionary = clear.fixtures[0]
		var placement_bounds: AABB = fixture.bounds
		var pillar := AABB(Vector3(placement_bounds.get_center().x - 0.35, 0.0, placement_bounds.get_center().z - 0.35),
			Vector3(0.70, 2.8, 0.70))
		var obstacles: Array[AABB] = [pillar]
		var blocked := Lighting.add_room_lights(room, doors, room_tree, 3.2, obstacles, DRESSING_SEED, walkways)
		_check(not blocked.fixtures.is_empty(), "A pillar at the previous fixture leaves valid alternative light sites")
		_check_light_sites(blocked, obstacles, "Blocking pillar regression")
	room_tree.free()


func _check_gaol_reveal() -> void:
	for variant in range(3):
		for facing: Vector2i in Rooms.CARDINAL:
			var target := Node3D.new()
			root.add_child(target)
			var origin := Vector3(-4.0, DECK_HEIGHT, 6.0)
			var pose := Transform3D(Basis(Vector3.UP, atan2(float(facing.x), float(facing.y))), origin)
			var solids := Gaol.place(target, origin, facing, variant)
			var visual_faces := PackedVector3Array()
			for instance in target.find_children("*", "MeshInstance3D", true, false):
				var mesh := instance as MeshInstance3D
				var local := target.global_transform.affine_inverse() * mesh.global_transform
				for vertex in mesh.mesh.get_faces():
					visual_faces.append(local * vertex)
			var gate_start := pose * Vector3(0.183, 0.79, 0.95)
			var gate_back := pose * Vector3(0.183, 0.79, 0.40)
			var cave_start := pose * Vector3(0.23, 1.18, 0.48)
			var cave_end := pose * Vector3(0.23, 1.18, -0.84)
			var gate_hit := _nearest_visual_hit(visual_faces, gate_start, gate_back)
			var cave_hit := _nearest_visual_hit(visual_faces, cave_start, cave_end)
			var label := "Holding bay variant %d facing %s" % [variant, facing]
			_check(gate_hit.is_finite() and (pose.affine_inverse() * gate_hit).z > 0.52,
				label + " contains a rendered bar near the front of the stone reveal")
			_check(cave_hit.is_finite() and (pose.affine_inverse() * cave_hit).z < -0.65,
				label + " has a deep visible cavity behind the grille")
			var cavity_clearance := pose * Vector3(0.23, 1.18, -0.58)
			_check(not solids.any(func(solid: AABB) -> bool:
				return solid.intersects_segment(cave_start, cavity_clearance) != null
			), label + " collision leaves space behind the gate")
			target.free()


func _nearest_visual_hit(faces: PackedVector3Array, start: Vector3, end: Vector3) -> Vector3:
	var nearest := Vector3.INF
	var min_distance := INF
	for index in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(start, end, faces[index],
			faces[index + 1], faces[index + 2])
		if hit is Vector3:
			var distance := start.distance_squared_to(hit)
			if distance < min_distance:
				min_distance = distance
				nearest = hit
	return nearest


func _check_connections(plan: Dictionary, closed_edges: Array, walls: Array[AABB], surfaces: Dictionary,
		seed_value: int, wall_view: int) -> bool:
	var cells: Dictionary = {}
	for room: Dictionary in plan.rooms:
		for cell: Vector2i in room.cells:
			var point := Vector3i(cell.x, room.level, cell.y)
			_check(not cells.has(point), "Seed %d each floor cell has one room owner" % seed_value)
			cells[point] = room.id
	for cell: Vector3i in plan.corridor_cells:
		cells[cell] = -1

	var door_edges: Array = plan.get("door_edges", [])
	var archways: Array = plan.get("archways", [])
	var open_edges: Array = plan.get("open_edges", [])
	var closed := _edge_lookup(closed_edges)
	var doors := _edge_lookup(door_edges)
	var open_joins := _edge_lookup(open_edges)
	var arch_edges: Array = []
	var arch_pairs: Dictionary = {}
	for archway: Dictionary in archways:
		var edges: Array = archway.edges
		var label := "Seed %d archway %s" % [seed_value, edges]
		if not _check(edges.size() == 2 and _contiguous_edges(edges[0], edges[1]), label + " spans consecutive edges"):
			continue
		var pair := _room_pair(cells, edges[0][0], edges[0][1])
		_check(pair.x >= 0 and pair.x != pair.y and pair == _room_pair(cells, edges[1][0], edges[1][1]),
			label + " connects the same two rooms across both edges")
		_check(not arch_pairs.has(pair), label + " is the only arch for its room pair")
		arch_pairs[pair] = true
		arch_edges.append_array(edges)
		var first: Vector3i = edges[0][0]
		var second: Vector3i = edges[0][1]
		var origin := (_center(first) + _center(second) + _center(edges[1][0]) + _center(edges[1][1])) * 0.25
		_check_portal(walls, surfaces, origin, Vector3(second - first), ARCH_WIDTH, ARCH_HEIGHT, wall_view, label)
	var arches := _edge_lookup(arch_edges)
	var stairs: Dictionary = {}
	var stair_pairs: Dictionary = {}
	for stair: Dictionary in plan.stairs:
		if not stairs.has(stair.lower):
			stairs[stair.lower] = []
		if not stairs.has(stair.upper):
			stairs[stair.upper] = []
		stairs[stair.lower].append(stair.upper)
		stairs[stair.upper].append(stair.lower)
		stair_pairs[_room_pair(cells, stair.lower, stair.upper)] = true

	if wall_view == 2:
		_check_enclosed_shell(plan, cells, surfaces, seed_value)
		_check_corner_seams(cells, surfaces, door_edges + closed_edges + arch_edges, seed_value)
	var direct_pairs: Dictionary = {}
	var open_pairs: Dictionary = {}
	var visited_doors := 0
	var visited_walls := 0
	var visited_arch_edges := 0
	var visited_open_edges := 0
	for cell: Vector3i in cells:
		for step: Vector3i in [Vector3i.RIGHT, Vector3i.BACK]:
			var neighbor := cell + step
			if not cells.has(neighbor) or cells[cell] == cells[neighbor]:
				continue
			var sealed := closed.has([cell, neighbor])
			var door := doors.has([cell, neighbor])
			var arch := arches.has([cell, neighbor])
			var open := open_joins.has([cell, neighbor])
			var label := "Seed %d boundary %s to %s" % [seed_value, cell, neighbor]
			var center := (_center(cell) + _center(neighbor)) * 0.5
			_check(int(sealed) + int(door) + int(arch) + int(open) == 1,
				label + " selects exactly one wall or opening type")
			if sealed:
				visited_walls += 1
				for covers in _partition_sides(walls, surfaces, Vector3(step)):
					_check(covers.call(center + Vector3.UP * 0.3), label + " emits its solid wall")
			elif arch:
				visited_arch_edges += 1
			elif open:
				visited_open_edges += 1
				var pair := _room_pair(cells, cell, neighbor)
				var edges: Array = open_pairs.get(pair, [])
				edges.append([cell, neighbor])
				open_pairs[pair] = edges
				var first_height: float = plan.rooms[cells[cell]].ceiling_height
				var second_height: float = plan.rooms[cells[neighbor]].ceiling_height
				_check_open_join(walls, surfaces, center, Vector3(step), first_height, second_height, label)
			elif door:
				visited_doors += 1
				_check_portal(walls, surfaces, center, Vector3(step), DOOR_WIDTH, DOOR_HEIGHT, wall_view, label)
				var pair := _room_pair(cells, cell, neighbor)
				if pair.x >= 0:
					_check(not direct_pairs.has(pair), label + " is the only direct doorway for this room pair")
					direct_pairs[pair] = true
	_check(visited_doors == door_edges.size(), "Seed %d uses every doorway declaration once" % seed_value)
	_check(visited_walls == closed_edges.size(), "Seed %d uses every wall declaration once" % seed_value)
	_check(visited_arch_edges == arch_edges.size(), "Seed %d uses every arch edge exactly once" % seed_value)
	_check(visited_open_edges == open_edges.size(), "Seed %d uses every open edge declaration once" % seed_value)
	for pair: Vector2i in open_pairs:
		var edges: Array = open_pairs[pair]
		_check(pair.x >= 0 and (edges.size() == 1 or (edges.size() == 2 and _contiguous_edges(edges[0], edges[1]))),
			"Seed %d rooms %s have a single contiguous open join" % [seed_value, pair])
		_check(not direct_pairs.has(pair) and not arch_pairs.has(pair), "Seed %d open join owns its pair" % seed_value)
	for pair: Vector2i in arch_pairs:
		_check(not direct_pairs.has(pair), "Seed %d archway owns its pair" % seed_value)
	if plan.corridor_cells.is_empty():
		var physical: Dictionary = direct_pairs.duplicate()
		physical.merge(arch_pairs)
		physical.merge(open_pairs)
		physical.merge(stair_pairs)
		_check_room_graph(plan, physical, seed_value)

	var first: Vector3i = cells.keys().front()
	var visited := {first: true}
	var queue: Array[Vector3i] = [first]
	var cursor := 0
	while cursor < queue.size():
		var point := queue[cursor]
		var neighbors: Array[Vector3i] = []
		for step: Vector3i in DIRECTIONS:
			var target := point + step
			var edge := [point, target]
			if cells.has(target) and (cells[point] == cells[target] or doors.has(edge) or arches.has(edge) or open_joins.has(edge)):
				neighbors.append(target)
		if stairs.has(point):
			neighbors.append_array(stairs[point])
		for target: Vector3i in neighbors:
			if not visited.has(target):
				visited[target] = true
				queue.append(target)
		cursor += 1
	_check(visited.size() == cells.size(), "Seed %d has traversable connections between all floor cells" % seed_value)
	return not direct_pairs.is_empty() or not arch_pairs.is_empty() or not open_pairs.is_empty()


func _check_room_graph(plan: Dictionary, physical: Dictionary, seed_value: int) -> void:
	var count: int = plan.rooms.size()
	var expected: Dictionary = {}
	for link: Vector2i in plan.links:
		var pair := Vector2i(mini(link.x, link.y), maxi(link.x, link.y))
		_check(pair.x >= 0 and pair.x < pair.y and pair.y < count and not expected.has(pair),
			"Seed %d has a unique graph link between distinct rooms %s" % [seed_value, pair])
		expected[pair] = true
		_check(physical.has(pair), "Seed %d graph link %s has a matching physical opening" % [seed_value, pair])
	_check(physical.size() == expected.size(), "Seed %d physical graph matches the declared room graph" % seed_value)
	_check(plan.get("loop_count", -1) == expected.size() - count + 1,
		"Seed %d reports the physical graph's independent loop count" % seed_value)
	var landmark: int = plan.get("landmark", -1)
	_check(landmark >= 0 and landmark < count and landmark != plan.entry,
		"Seed %d has a landmark distinct from the entrance" % seed_value)


func _check_opening_reservations(plan: Dictionary, occupancy: Dictionary, seed_value: int) -> void:
	var connections: Array = plan.get("open_edges", []).duplicate()
	connections.append_array(plan.door_edges)
	for arch: Dictionary in plan.get("archways", []):
		connections.append_array(arch.edges)
	for stair: Dictionary in plan.stairs:
		connections.append([stair.lower, stair.upper])
	for pair: Array in connections:
		for point: Vector3i in pair:
			var room: int = occupancy.cells.get(point, -1)
			if room >= 0:
				_check(occupancy.doors[room].has(Vector2i(point.x, point.z)),
					"Seed %d opening at %s is reserved for traversal by the socket pass" % [seed_value, point])


func _check_wall_edges(plan: Dictionary, ownership: Dictionary, seed_value: int) -> void:
	var openings: Array = plan.door_edges.duplicate()
	openings.append_array(plan.open_edges)
	for arch: Dictionary in plan.archways:
		openings.append_array(arch.edges)
	for stair: Dictionary in plan.stairs:
		var lower: Vector3i = stair.lower
		var upper: Vector3i = stair.upper
		var direction := Vector3i(signi(upper.x - lower.x), 0, signi(upper.z - lower.z))
		openings.append([lower, lower + direction])
		openings.append([upper, upper - direction])
	var apertures := _edge_lookup(openings)
	for room: Dictionary in plan.rooms:
		var declared := {}
		var label := "Seed %d room %d wall backing" % [seed_value, room.id]
		for wall: Vector3i in room.wall_edges:
			if not _check(wall.z >= 0 and wall.z < Rooms.CARDINAL.size() and not declared.has(wall),
					label + " uses unique, cardinal wall faces"):
				continue
			declared[wall] = true
			var cell := Vector3i(wall.x, room.level, wall.y)
			var normal: Vector2i = Rooms.CARDINAL[wall.z]
			var neighbor := cell + Vector3i(normal.x, 0, normal.y)
			_check(ownership.get(cell, -1) == room.id and ownership.get(neighbor, -1) != room.id,
				label + " lies on the physical edge of its room")
			_check(not apertures.has([cell, neighbor]), label + " preserves doors, joins, and stair openings")
		_check(not declared.is_empty(), label + " has usable wall faces")


func _check_threshold_clearance(plan: Dictionary, stones: Array[AABB], wall_view: int, seed_value: int) -> void:
	if wall_view == 0:
		_check(stones.is_empty(), "Seed %d cutaway omits full-height threshold stonework" % seed_value)
		return
	for edge: Array in plan.door_edges:
		_check_trimmed_portal(_center(edge[0]).lerp(_center(edge[1]), 0.5),
			Vector3(edge[1] - edge[0]), DOOR_WIDTH, DOOR_HEIGHT, stones, seed_value)
	for archway: Dictionary in plan.get("archways", []):
		var first: Array = archway.edges[0]
		var second: Array = archway.edges[1]
		var center := (_center(first[0]) + _center(first[1]) + _center(second[0]) + _center(second[1])) * 0.25
		_check_trimmed_portal(center, Vector3(first[1] - first[0]), ARCH_WIDTH, ARCH_HEIGHT, stones, seed_value)


func _check_trimmed_portal(center: Vector3, normal: Vector3, width: float, height: float,
		stones: Array[AABB], seed_value: int) -> void:
	var side := normal.cross(Vector3.UP).abs()
	var depth := normal.abs() * WALL_THICKNESS * 2.0
	var portal_half := side * (width * 0.5 + 0.26) + depth
	var portal := AABB(center - portal_half, portal_half * 2.0 + Vector3.UP * (height + 0.20))
	var route_half := side * PLAYER_RADIUS + depth
	var route := AABB(center - route_half + Vector3.UP * 0.04,
		route_half * 2.0 + Vector3.UP * PLAYER_HEIGHT)
	var label := "Seed %d threshold at %s" % [seed_value, center]
	_check(stones.any(func(stone: AABB) -> bool: return portal.intersects(stone)),
		label + " is framed by integrated stonework")
	_check(not stones.any(func(stone: AABB) -> bool: return route.intersects(stone)),
		label + " keeps the capsule path clear through its frame")


func _edge_lookup(edges: Array) -> Dictionary:
	var lookup: Dictionary = {}
	for edge: Array in edges:
		lookup[[edge[0], edge[1]]] = true
		lookup[[edge[1], edge[0]]] = true
	return lookup


func _room_pair(cells: Dictionary, first: Vector3i, second: Vector3i) -> Vector2i:
	var a := int(cells.get(first, -1))
	var b := int(cells.get(second, -1))
	return Vector2i(mini(a, b), maxi(a, b))


func _contiguous_edges(first: Array, second: Array) -> bool:
	var normal: Vector3i = first[1] - first[0]
	var offset: Vector3i = second[0] - first[0]
	return normal.length_squared() == 1 and normal.y == 0 and offset.length_squared() == 1 \
		and offset.y == 0 and normal.x * offset.x + normal.z * offset.z == 0 and second[1] == first[1] + offset


func _partition_sides(walls: Array[AABB], surfaces: Dictionary, direction: Vector3) -> Array[Callable]:
	if surfaces.is_empty():
		return [_has_wall_at.bind(walls)]
	return [
		_has_quad_at.bind(surfaces["WallFace"], -direction, WALL_THICKNESS * 0.5),
		_has_quad_at.bind(surfaces["WallFace"], direction, WALL_THICKNESS * 0.5),
	]


func _check_open_join(walls: Array[AABB], surfaces: Dictionary, center: Vector3, direction: Vector3,
		first_height: float, second_height: float, label: String) -> void:
	var clearance := minf(first_height, second_height)
	var side := Vector3.UP.cross(direction) * (CELL_SIZE * 0.5 - WALL_THICKNESS - 0.02)
	for covers in _partition_sides(walls, surfaces, direction):
		for height: float in [0.3, clearance - 0.02]:
			var sample := center + Vector3.UP * height
			_check(not covers.call(sample)
				and not covers.call(sample - side)
				and not covers.call(sample + side),
				label + " is open across the cell up to the lower ceiling")
	if not surfaces.is_empty() and absf(first_height - second_height) > 0.001:
		var above_opening := center + Vector3.UP * (first_height + second_height) * 0.5
		var taller_side := -direction if first_height > second_height else direction
		var faces: Array[Transform3D] = surfaces["WallFace"]
		_check(_has_quad_at(above_opening - side, faces, taller_side, 0.0)
			and _has_quad_at(above_opening + side, faces, taller_side, 0.0),
			label + " closes the ceiling step above the opening from inside the taller room")


func _check_portal(walls: Array[AABB], surfaces: Dictionary, center: Vector3, direction: Vector3,
		width: float, height: float, wall_view: int, label: String) -> void:
	var opening := center + Vector3.UP * 0.3
	var side := Vector3.UP.cross(direction)
	var lintel := center + Vector3.UP * height
	var inside := side * (width * 0.5 - 0.02)
	var outside := side * (width * 0.5 + 0.10)
	for covers in _partition_sides(walls, surfaces, direction):
		_check(not covers.call(opening) and not covers.call(opening - inside) and not covers.call(opening + inside),
			label + " leaves a %.2f m opening" % width)
		_check(covers.call(opening - outside) and covers.call(opening + outside),
			label + " has one jamb on either side")
		_check(not covers.call(lintel - Vector3.UP * 0.02), label + " has %.2f m of overhead clearance" % height)
		_check(covers.call(lintel + Vector3.UP * 0.02) == (wall_view != 0),
			label + " emits a lintel in full-height views")
	if not surfaces.is_empty():
		var returns: Array[Transform3D] = surfaces["DoorReturn"]
		var frame := center + Vector3.UP
		_check(_has_quad_at(frame + side * (width * 0.5), returns, -side, 0.0)
			and _has_quad_at(frame - side * (width * 0.5), returns, side, 0.0),
			label + " has inward-facing jamb returns around the full opening")
		_check(_has_quad_at(lintel, returns, Vector3.DOWN, 0.0), label + " closes the underside of its lintel")


func _has_wall_at(point: Vector3, walls: Array[AABB]) -> bool:
	return walls.any(func(wall: AABB) -> bool: return wall.has_point(point))


func _check_stair(stair: Dictionary, slabs: Array[AABB], treads: Array[AABB], trim: Array[AABB],
		walls: Array[AABB], surfaces: Dictionary, seed_value: int) -> void:
	var lower := _center(stair.lower)
	var upper := _center(stair.upper)
	var direction := (Vector3(upper.x, lower.y, upper.z) - lower).normalized()
	var side := Vector3.UP.cross(direction)
	var lower_face := direction.dot(lower) + CELL_SIZE * 0.5
	var upper_face := direction.dot(upper) - CELL_SIZE * 0.5
	_stair_directions[direction] = true
	var lower_approach := lower + direction * (CELL_SIZE * 0.5 - 0.03) + Vector3.UP * 0.3
	var upper_approach := upper - direction * (CELL_SIZE * 0.5 - 0.03) + Vector3.UP * 0.3
	_check(not walls.any(func(wall: AABB) -> bool:
		return wall.has_point(lower_approach) or wall.has_point(upper_approach)
	), "Seed %d renders both unobstructed stair openings" % seed_value)
	if not surfaces.is_empty():
		_check_enclosed_stair(surfaces, lower, upper, direction, seed_value)
	var endpoint_slabs := [lower, upper]
	for endpoint: Vector3 in endpoint_slabs:
		_check(slabs.any(func(box: AABB) -> bool:
			var center := box.get_center()
			return (Vector2(center.x, center.z).distance_to(Vector2(endpoint.x, endpoint.z)) < EPSILON
				and absf(box.end.y - endpoint.y) < EPSILON)
		), "Seed %d has a rendered floor slab at stair landing %s" % [seed_value, endpoint])

	var steps: Array[Vector3] = []
	for box: AABB in treads:
		var center := box.get_center()
		var along := direction.dot(center)
		if absf(side.dot(center - lower)) > EPSILON or along <= direction.dot(lower) or along >= direction.dot(upper):
			continue
		if box.end.y <= lower.y or box.end.y > upper.y + EPSILON:
			continue
		var span := _span(box, direction)
		if not surfaces.is_empty():
			var width := _span(box, side)
			_check(absf(width.x - (side.dot(lower) - CELL_SIZE * 0.5)) < EPSILON
				and absf(width.y - (side.dot(lower) + CELL_SIZE * 0.5)) < EPSILON,
				"Seed %d encloses the full width of a stair tread without a side slit" % seed_value)
		steps.append(Vector3(span.x, span.y, box.end.y))
	steps.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	var label := "Seed %d stair from %s to %s" % [seed_value, lower, upper]
	if not _check(steps.size() == roundi(DECK_HEIGHT / 0.2), label + " has the full tread count"):
		return
	var seam := lower_face
	var rise := DECK_HEIGHT / steps.size()
	for index in steps.size():
		var step := steps[index]
		_check(absf(step.x - seam) < EPSILON and absf(step.z - (lower.y + (index + 1) * rise)) < EPSILON,
			label + " step joins the preceding surface and rises correctly")
		seam = step.y
	_check(absf(seam - upper_face) < EPSILON, label + " meets the upper slab exactly at its face")

	var edge_count := 0
	for box: AABB in trim:
		var center := box.get_center()
		var along := direction.dot(center)
		if absf(side.dot(center - lower)) > CELL_SIZE * 0.5 or along <= lower_face or along >= upper_face:
			continue
		if center.y <= lower.y or center.y >= upper.y:
			continue
		var span := _span(box, direction)
		_check(span.x >= lower_face - EPSILON and span.y <= upper_face + EPSILON,
			label + " trim stays inside the gap between landings")
		edge_count += 1
	_check(edge_count == 2, label + " has two edge trims")


func _check_enclosed_stair(surfaces: Dictionary, lower: Vector3, upper: Vector3, direction: Vector3, seed_value: int) -> void:
	var wall_faces: Array[Transform3D] = surfaces["WallFace"]
	var lower_seam := lower + direction * (CELL_SIZE * 0.5)
	var upper_seam := upper - direction * (CELL_SIZE * 0.5)
	for height: float in [0.3, DOOR_HEIGHT - 0.02]:
		_check(not _has_quad_at(lower_seam + Vector3.UP * height, wall_faces, -direction, 0.0)
			and not _has_quad_at(upper_seam + Vector3.UP * height, wall_faces, direction, 0.0),
			"Seed %d leaves enclosed stair approaches unobstructed" % seed_value)

	var middle := (lower_seam + upper_seam) * 0.5
	var expected_roof := middle + Vector3.UP * CORRIDOR_HEIGHT
	var side := Vector3.UP.cross(direction)
	var roofs: Array[Transform3D] = surfaces["StairCeiling"]
	_check(roofs.any(func(face: Transform3D) -> bool:
		var width := absf(face.basis.x.dot(side)) + absf(face.basis.y.dot(side))
		return face.origin.distance_to(expected_roof) < 0.03 and absf(width - CELL_SIZE) < EPSILON 			and face.basis.z.normalized().dot(Vector3.DOWN) > 0.5
	), "Seed %d caps the stair flight with a sloped, downward-facing roof" % seed_value)

	var sides: Array[Transform3D] = surfaces["StairWallFace"]
	var matches := 0
	for sign_value: float in [-1.0, 1.0]:
		var inward := -side * sign_value
		var expected_edge := middle + side * (sign_value * CELL_SIZE * 0.5)
		if sides.any(func(face: Transform3D) -> bool:
			var offset := face.origin - expected_edge
			return face.basis.z.normalized().dot(inward) > 1.0 - EPSILON 				and absf(offset.dot(direction)) < 0.03 and absf(offset.dot(side)) < 0.03
		):
			matches += 1
	_check(matches == 2, "Seed %d encloses both sides of a stair flight with inward faces" % seed_value)

	var cover: Array[Transform3D] = []
	for key in ["Ceiling", "StairCeiling", "WallFace", "WallReturn", "StairWallFace"]:
		cover.append_array(surfaces[key])
	_check_stair_ceiling_seam(surfaces["Ceiling"], cover, lower, direction, seed_value)
	_check_stair_ceiling_seam(surfaces["Ceiling"], cover, upper, -direction, seed_value)


func _center(cell: Vector3i) -> Vector3:
	return Vector3(cell.x * CELL_SIZE, cell.y * DECK_HEIGHT, cell.z * CELL_SIZE)


func _span(bounds: AABB, axis: Vector3) -> Vector2:
	var center := bounds.get_center().dot(axis)
	var half_width := bounds.size.dot(axis.abs()) * 0.5
	return Vector2(center - half_width, center + half_width)


func _batch_bounds(geometry: Node, batches: Dictionary, batch_name: String) -> Array[AABB]:
	var output: Array[AABB] = []
	var unit_box := AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	for transform in _batch_transforms(geometry, batches, batch_name):
		output.append(transform * unit_box)
	return output


func _one_sided_surfaces(geometry: Node, batches: Dictionary, batch_name: String) -> Array[Transform3D]:
	var batch := geometry.get_node_or_null(NodePath(batch_name)) as MultiMeshInstance3D
	if _check(batch != null, "Enclosed emits a %s surface batch" % batch_name):
		var material := batch.material_override as BaseMaterial3D
		var mesh := batch.multimesh.mesh as QuadMesh
		_check(mesh != null and mesh.size == Vector2.ONE and not mesh.flip_faces,
			"%s uses consistently oriented unit quads" % batch_name)
		_check(material != null and material.cull_mode == BaseMaterial3D.CULL_BACK,
			"%s hides exterior backfaces" % batch_name)
		if batch_name in ["Ceiling", "StairCeiling"]:
			_check(batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"%s avoids casting shadows from a hidden exterior" % batch_name)
	var transforms := _batch_transforms(geometry, batches, batch_name)
	_check(transforms.all(func(face: Transform3D) -> bool: return face.basis.determinant() > 0.0),
		"%s instance transforms preserve front face winding" % batch_name)
	return transforms


func _batch_transforms(geometry: Node, batches: Dictionary, batch_name: String) -> Array[Transform3D]:
	var output: Array[Transform3D] = []
	var submitted: Array = batches.get(batch_name.to_snake_case(), [])
	var batch := geometry.get_node_or_null(NodePath(batch_name)) as MultiMeshInstance3D
	if batch == null:
		_check(submitted.is_empty(), "%s has no missing geometry batch" % batch_name)
		return output
	_check(batch.multimesh.instance_count == submitted.size(), "%s emits all submitted instances" % batch_name)
	for index in submitted.size():
		# The headless renderer's MultiMesh getter cannot read instance transforms.
		var transform: Transform3D = submitted[index]
		if DisplayServer.get_name() != "headless":
			transform = batch.multimesh.get_instance_transform(index)
		output.append(transform)
	return output


func _check_enclosed_shell(plan: Dictionary, cells: Dictionary, surfaces: Dictionary, seed_value: int) -> void:
	var ceilings: Array[Transform3D] = surfaces["Ceiling"]
	var wall_faces: Array[Transform3D] = surfaces["WallFace"]
	var tiles_with_ceiling: Dictionary = {}
	for face in ceilings:
		var cell := Vector3i(roundi(face.origin.x / CELL_SIZE), floori(face.origin.y / DECK_HEIGHT),
			roundi(face.origin.z / CELL_SIZE))
		_check(cells.has(cell) and not tiles_with_ceiling.has(cell),
			"Seed %d has exactly one ceiling above occupied cell %s" % [seed_value, cell])
		_check(face.basis.z.normalized().dot(Vector3.DOWN) > 1.0 - EPSILON,
			"Seed %d ceiling faces toward cell %s" % [seed_value, cell])
		tiles_with_ceiling[cell] = face

	var stair_openings: Dictionary = {}
	for stair: Dictionary in plan.stairs:
		var lower: Vector3i = stair.lower
		var upper: Vector3i = stair.upper
		var heading := Vector3i(signi(upper.x - lower.x), 0, signi(upper.z - lower.z))
		stair_openings[[lower, lower + heading]] = true
		stair_openings[[upper, upper - heading]] = true
	for cell: Vector3i in cells:
		var owner: int = cells[cell]
		var height := CORRIDOR_HEIGHT if owner < 0 else float(plan.rooms[owner].get("ceiling_height", 3.6))
		var expected := _center(cell) + Vector3.UP * height
		if _check(tiles_with_ceiling.has(cell), "Seed %d closes the top of occupied cell %s" % [seed_value, cell]):
			var face: Transform3D = tiles_with_ceiling[cell]
			_check(face.origin.distance_to(expected) < EPSILON and absf(face.basis.x.length() - CELL_SIZE) < EPSILON
				and absf(face.basis.y.length() - CELL_SIZE) < EPSILON,
				"Seed %d ceiling matches the full footprint and height of cell %s" % [seed_value, cell])
		for step: Vector3i in DIRECTIONS:
			var neighbor := cell + step
			if cells.has(neighbor) or stair_openings.has([cell, neighbor]):
				continue
			var outside := _center(cell) + Vector3(step) * (CELL_SIZE * 0.5)
			_check(_has_quad_at(outside + Vector3.UP * 0.3, wall_faces, -Vector3(step), 0.0)
				and _has_quad_at(outside + Vector3.UP * (height - 0.02), wall_faces, -Vector3(step), 0.0),
				"Seed %d has a continuous inward-facing exterior wall at %s toward %s" % [seed_value, cell, step])


func _check_corner_seams(cells: Dictionary, surfaces: Dictionary, solid_edges: Array, seed_value: int) -> void:
	var walls: Array[Transform3D] = []
	for key in ["WallFace", "WallReturn", "DoorReturn"]:
		walls.append_array(surfaces[key])
	for edge: Array in solid_edges:
		var first: Vector3i = edge[0]
		var second: Vector3i = edge[1]
		var normal := second - first
		var side := Vector3i(Vector3.UP.cross(Vector3(normal)))
		for turn: Vector3i in [side, -side]:
			if not cells.has(first + turn) and cells.get(second + turn, -2) == cells[second]:
				_check_corner_ray(walls, first, second, turn, seed_value)
			elif not cells.has(second + turn) and cells.get(first + turn, -2) == cells[first]:
				_check_corner_ray(walls, second, first, turn, seed_value)


func _check_corner_ray(walls: Array[Transform3D], shorter: Vector3i, longer: Vector3i,
		turn: Vector3i, seed_value: int) -> void:
	var normal := Vector3(longer - shorter)
	var along := Vector3(turn)
	var corner := (_center(shorter) + _center(longer)) * 0.5 + along * (CELL_SIZE * 0.5) + Vector3.UP * 1.35
	var origin := corner + normal * 0.15 + along * 0.20
	var target := corner - normal * 0.15 - along * 0.30
	_check(_hits_front_faces(walls, origin, target),
		"Seed %d corner at %s toward %s blocks the oblique seam ray" % [seed_value, corner, turn])


func _check_stair_ceiling_seam(ceilings: Array[Transform3D], cover: Array[Transform3D],
		landing: Vector3, toward_flight: Vector3, seed_value: int) -> void:
	for roof in ceilings:
		var offset := roof.origin - landing
		if absf(offset.x) > EPSILON or absf(offset.z) > EPSILON or offset.y <= 0.0 or offset.y >= DECK_HEIGHT:
			continue
		if absf(offset.y - CORRIDOR_HEIGHT) >= 0.12:
			# This ray crosses the higher side first and reaches the low roof line within the wall depth.
			var toward_high := toward_flight if CORRIDOR_HEIGHT > offset.y else -toward_flight
			var seam := landing + toward_flight * (CELL_SIZE * 0.5) + Vector3.UP * minf(offset.y, CORRIDOR_HEIGHT)
			var origin := seam + toward_high * 0.20 - Vector3.UP * 0.12
			var target := seam - toward_high * 0.25 + Vector3.UP * 0.30
			_check(_hits_front_faces(cover, origin, target),
				"Seed %d closes the change in ceiling height at stair landing %s" % [seed_value, landing])
		return


func _hits_front_faces(faces: Array[Transform3D], origin: Vector3, target: Vector3) -> bool:
	var ray := target - origin
	for face in faces:
		var facing := face.basis.z.dot(ray)
		if facing >= -EPSILON:
			continue
		var along := face.basis.z.dot(face.origin - origin) / facing
		if along < 0.0 or along > 1.0:
			continue
		var local := face.affine_inverse() * (origin + ray * along)
		if maxf(absf(local.x), absf(local.y)) <= 0.5 + EPSILON:
			return true
	return false


func _has_quad_at(point: Vector3, faces: Array[Transform3D], front: Vector3, setback: float) -> bool:
	for face in faces:
		if face.basis.z.normalized().dot(front) < 1.0 - EPSILON:
			continue
		var relative := point - face.origin
		var plane_distance := -relative.dot(front)
		if absf(plane_distance - setback) > EPSILON:
			continue
		if (absf(relative.dot(face.basis.x.normalized())) <= face.basis.x.length() * 0.5 + EPSILON
				and absf(relative.dot(face.basis.y.normalized())) <= face.basis.y.length() * 0.5 + EPSILON):
			return true
	return false


func _check(valid: bool, description: String) -> bool:
	_checks += 1
	if not valid:
		_failures += 1
		push_error(description)
	return valid
