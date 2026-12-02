extends SceneTree
## Exercises deterministic terrain, world-layer clearance, and the live first-person preview.

const Preview := preload("res://scenes/locations/natural_dungeon/natural_dungeon_preview.tscn")
const SEEDS := [731, 18334, -42]
const PLAYER_RADIUS := 0.30
const STANDING_HEIGHT := 1.76

var _preview: Node3D
var _errors := 0
var _checks := 0
var _capture_directory := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_directory = argument.trim_prefix("--capture-dir=")
	_run.call_deferred()


func _run() -> void:
	_preview = Preview.instantiate()
	root.add_child(_preview)
	for key in [&"cave_rock", &"cave_floor", &"canyon_rock", &"canyon_floor", &"swamp_mud", &"swamp_grass", &"swamp_bark"]:
		var material := _preview._materials.get(key) as ShaderMaterial
		_check(_has_imported_maps(material), "%s loads its albedo and normal maps" % key)
	if not _capture_directory.is_empty():
		await _capture("selector")
	var choice := _preview.get_node("%Caverns") as Button
	var seed_field := _preview.get_node("%Seed") as SpinBox
	seed_field.value = SEEDS[0]
	choice.pressed.emit()
	await _ticks(4)
	_check(_preview.active_biome == 0 and not _preview.get_node("%Selector").visible,
		"The authored selector starts the selected seed with mouse look")
	for biome in range(3):
		await _check_biome(biome)
	_preview.free()
	await _ticks(2)
	print("Godot_RPG_Game Natural Expeditions: %d checks, %d failures" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)


func _has_imported_maps(material: ShaderMaterial) -> bool:
	if material == null:
		return false
	for uniform in [&"stone_color", &"stone_normal"]:
		var map := material.get_shader_parameter(uniform) as Texture2D
		if map == null or map.get_size() != Vector2(1024, 1024):
			return false
	return true


func _check_biome(biome: int) -> void:
	var baseline: PackedVector3Array
	for seed_value: int in SEEDS:
		if not _check(_preview.start_expedition(biome, seed_value), "Biome %d builds seed %d" % [biome, seed_value]):
			return
		await _ticks(12)
		var player := _preview.explorer as CharacterBody3D
		var route: PackedVector3Array = _preview.site["route"]
		var alternate: PackedVector3Array = _preview.site.get("alternate_route", PackedVector3Array())
		_check(route.size() >= 12 and player.is_on_floor() and player.gameplay_enabled,
			"Biome %d seed %d has a grounded playable entrance" % [biome, seed_value])
		_check(_clear_route(route), "Biome %d seed %d has continuous standing clearance" % [biome, seed_value])
		if biome != 0:
			_check(alternate.size() >= 5 and _clear_route(alternate),
				"Biome %d seed %d also has a traversable side route" % [biome, seed_value])
		if biome == 1:
			var water: Node3D = _preview.site.get("water_volume")
			_check(is_instance_valid(water) and player.get("_water_volume") == water and not water.contains(route[0]),
				"Fen seed %d uses the player water volume and starts on a dry bank" % seed_value)
		if seed_value == SEEDS[0]:
			baseline = route
			await _check_walk(route)
			if _capture_directory.is_empty():
				await _walk_full_route(route)
			else:
				await _capture_sites(biome, route)
			await _check_exit(route)
		else:
			_check(route != baseline and route[-1].distance_to(baseline[-1]) > 1.0,
				"Biome %d seed %d changes the route and the exit position" % [biome, seed_value])
	_check(_preview.start_expedition(biome, SEEDS[0]) and _preview.site["route"] == baseline,
		"Biome %d reconstructs the exact route for the same seed" % biome)


func _clear_route(route: PackedVector3Array) -> bool:
	if route.size() < 2:
		return false
	var space := _preview.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	for i in range(route.size() - 1):
		var start := route[i]
		var finish := route[i + 1]
		var direction := finish - start
		direction.y = 0.0
		var side := direction.normalized().cross(Vector3.UP)
		var segments := maxi(1, ceili(direction.length() / 0.85))
		for step in range(segments + 1):
			var sample := start.lerp(finish, float(step) / float(segments))
			for offset: float in [-PLAYER_RADIUS, 0.0, PLAYER_RADIUS]:
				var base := sample + side * offset
				var down := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 0.65, base - Vector3.UP * 1.1, 1)
				var ground := space.intersect_ray(down)
				if ground.is_empty() or ground.normal.y < 0.72:
					print("No walkable floor at %s (index %d)" % [base, i])
					return false
				var bottom: Vector3 = ground.position + Vector3.UP * 0.08
				var up := PhysicsRayQueryParameters3D.create(bottom, bottom + Vector3.UP * STANDING_HEIGHT, 1)
				if not space.intersect_ray(up).is_empty():
					print("Blocked standing clearance at %s (index %d)" % [bottom, i])
					return false
	return true


func _check_walk(route: PackedVector3Array) -> void:
	var player := _preview.explorer as CharacterBody3D
	var start := player.global_position
	var desired := route[1] - route[0]
	desired.y = 0.0
	Input.action_press("forward")
	await _ticks(35)
	Input.action_release("forward")
	var moved := player.global_position - start
	_check(moved.dot(desired.normalized()) > 1.0 and player.is_on_floor(),
		"The live player can walk forward from the entrance")
	await _tap(KEY_F1)
	_check(_preview.get_node("%Selector").visible and not player.gameplay_enabled,
		"F1 opens the selector and parks the explorer")
	await _tap(KEY_F1)
	_check(not _preview.get_node("%Selector").visible and player.gameplay_enabled,
		"F1 resumes the same site")


func _walk_full_route(route: PackedVector3Array) -> void:
	var player := _preview.explorer as CharacterBody3D
	player.place_at(route[0] + Vector3.UP * 0.08)
	await _ticks(12)
	Input.action_press("forward")
	for index in range(1, route.size()):
		var waypoint := route[index]
		var reached := false
		for step in range(84):
			var offset := waypoint - player.global_position
			offset.y = 0.0
			if offset.length_squared() <= 0.30 * 0.30:
				reached = true
				break
			player.rotation.y = atan2(-offset.x, -offset.z)
			await _ticks(1)
		if not reached:
			Input.action_release("forward")
			_check(false, "The live player reached waypoint %d of %d" % [index, route.size() - 1])
			return
	Input.action_release("forward")
	_check(true, "The live player followed the entire main route with normal movement")


func _check_exit(route: PackedVector3Array) -> void:
	var exit: Vector3 = _preview.site["exit"]
	var approach := route[0]
	for i in range(route.size() - 2, -1, -1):
		var horizontal := Vector2(route[i].x - exit.x, route[i].z - exit.z).length()
		if horizontal > 1.45:
			approach = route[i]
			break
	var facing := exit - approach
	var stand := exit - Vector3(facing.x, 0.0, facing.z).limit_length(2.2)
	stand.y = approach.y
	var explorer := _preview.explorer as CharacterBody3D
	explorer.place_at(stand + Vector3.UP * 0.10, atan2(-facing.x, -facing.z))
	await _ticks(3)
	await _tap(KEY_E)
	_check(_preview.get_node("%Selector").visible and not explorer.gameplay_enabled,
		"E at the end portal returns to the selector")


func _capture_sites(biome: int, route: PackedVector3Array) -> void:
	await _capture_view(biome, "entrance", route, 0, 0.0)
	await _capture_view(biome, "middle", route, floori(route.size() * 0.43), 0.035)
	await _capture_view(biome, "far", route, floori(route.size() * 0.67), 0.055)


func _capture_view(biome: int, label: String, route: PackedVector3Array, index: int, pitch: float) -> void:
	var point := route[index]
	var ahead := route[mini(route.size() - 1, index + maxi(2, floori(float(route.size()) / 20.0)))]
	var facing := ahead - point
	var explorer := _preview.explorer as CharacterBody3D
	explorer.place_at(point + Vector3.UP * 0.08, atan2(-facing.x, -facing.z), pitch)
	_preview._set_exploration_lamp()
	await _ticks(8)
	await _capture("%d_%s" % [biome, label])


func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(frame.save_png(_capture_directory.path_join(label + ".png")) == OK, "Captured " + label)


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await _ticks(2)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await _ticks(1)


func _ticks(frames: int) -> void:
	for _i in range(frames):
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_errors += 1
	print(("PASS " if condition else "FAIL ") + message)
	return condition
