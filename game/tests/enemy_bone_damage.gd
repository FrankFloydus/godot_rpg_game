extends SceneTree
## Exercises the active Magus rig and ordinary player attack input with fixed damage.

const Game := preload("res://scenes/game/main.tscn")
const Enemies := preload("res://script/catalogs/enemy_catalog.gd")
const Ragdoll := preload("res://shared/combat/enemies/enemy_ragdoll.gd")
const Profile := preload("res://data/combat/enemy_bone_damage_profile.gd")
const BoneDamage := preload("res://shared/combat/enemies/enemy_bone_damage.gd")
const ORIGIN := Vector3(0, 0.08, -3)
const MAGUS_REGIONS := {
	&"head.x": &"head",
	&"spine_01.x": &"spine", &"spine_02.x": &"spine",
	&"forearm_stretch.l": &"forearm", &"forearm_stretch.r": &"forearm",
	&"hand.l": &"hand", &"hand.r": &"hand",
	&"thigh_stretch.l": &"thigh", &"thigh_stretch.r": &"thigh",
	&"leg_stretch.l": &"calf", &"leg_stretch.r": &"calf",
	&"foot.l": &"foot", &"foot.r": &"foot",
}

var _game: Node
var _player: CharacterBody3D
var _profile := Profile.new()
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_magus_regions()
	_profile.set_multiplier(&"head.x", false, 4.0)
	_profile.set_multiplier(&"head.x", true, 0.0)
	_game = Game.instantiate()
	_game.save_enabled = false
	_game.save_directory = "user://test_runs/enemy_bone_damage"
	_game.preferences_path = _game.save_directory.path_join("settings.cfg")
	root.add_child(_game)
	current_scene = _game
	_game._create_character(0, "Bone Damage")
	_game._enter_training_ground()
	await _ticks(3)
	_player = _game.player
	_player.update_equipment({"main_hand": {"type": "axe_1h", "base_id": "grave_hatchet", "stats": {}}})
	_player.stats.merge({"damage_min": 4.0, "damage_max": 4.0, "crit_chance": 0.0}, true)

	var light_head := float(await _actual_hit(&"head.x", false, null))
	var scaled_head := float(await _actual_hit(&"head.x", false, _profile))
	var light_foot := float(await _actual_hit(&"foot.r", false, null))
	var scaled_foot := float(await _actual_hit(&"foot.r", false, _profile))
	var heavy_head := float(await _actual_hit(&"head.x", true, null))
	var negated_head := float(await _actual_hit(&"head.x", true, _profile))
	_check(light_head > 0.0 and scaled_head == 4.0 * light_head and light_foot > 0.0 and scaled_foot == light_foot,
		"A real aimed Light cut quadruples head damage and leaves the foot at normal damage")
	_check(heavy_head > 0.0 and negated_head == 0.0,
		"A real aimed Heavy cut follows its independent zero multiplier")
	var actor := await _spawn(_profile)
	var unmarked: Dictionary = actor.take_hit({"physical": 4.0}, _player, _body_center(actor, &"head.x"), Vector3.FORWARD)
	_check(float(unmarked.dealt) == 4.0 and actor.get("_bone_damage") == null,
		"A damage source without melee contact stays neutral and skips geometry")
	await _check_legacy_profile()

	_game.free()
	print("Enemy bone damage: %d failures" % _failures)
	quit(int(_failures > 0))


func _check_magus_regions() -> void:
	var actor := Enemies.instantiate(57)
	var skeleton := BoneDamage.main_skeleton(actor.get_node("Model") as Node3D)
	var regions := {}
	for index in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(index)
		var region := Profile.bone_region(bone)
		if not region.is_empty():
			regions[bone] = region
	_check(regions == MAGUS_REGIONS,
		"The main Magus rig exposes exactly 13 named head, spine and limb bones: %s" % regions)
	actor.free()


func _check_legacy_profile() -> void:
	var legacy := Profile.new()
	legacy.light = {&"pinky1.l": 0.0, &"toes_01.r": 4.0, &"forearm_twist.l": 5.0, &"arm_stretch.r": 5.0}
	legacy.heavy = {&"pinky1.l": 7.0, &"toes_01.r": 0.0, &"neck.x": 5.0, &"staff_carry": 5.0}
	legacy.set_multiplier(&"pinky1.l", false, 2.0)
	_check(legacy.light[&"pinky1.l"] == 0.0,
		"The profile setter refuses new edits to retired entries")
	var directory := "user://test_runs/enemy_bone_damage_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("legacy_bone_damage.tres")
	_check(ResourceSaver.save(legacy, path) == OK, "An old profile persists alongside the runnable fixture")
	var before := FileAccess.get_sha256(path)
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Profile
	if loaded == null:
		_check(false, "The fixture reloads its old profile")
		return
	_check(not loaded.has_overrides(false) and not loaded.has_overrides(true),
		"Retired entries alone do not enable bone-specific hit processing")
	var actor := await _spawn(loaded)
	var finger_light := _named_contact(actor, &"pinky1.l", false)
	var toe_heavy := _named_contact(actor, &"toes_01.r", true)
	_check(finger_light == 4.0 and toe_heavy == 4.0 and actor.get("_bone_damage") == null,
		"Retired-only profiles apply ordinary damage and skip weighted geometry")

	loaded.set_multiplier(&"head.x", false, 2.0)
	loaded.set_multiplier(&"head.x", true, 0.5)
	for heavy in [false, true]:
		finger_light = _named_contact(actor, &"pinky1.l", heavy)
		toe_heavy = _named_contact(actor, &"toes_01.r", heavy)
		var expected_head := 2.0 if heavy else 8.0
		_check(finger_light == 4.0 and toe_heavy == 4.0 and _named_contact(actor, &"head.x", heavy) == expected_head,
			"A mixed profile uses the named %s head value and leaves fingers and toes neutral"
				% ("Heavy" if heavy else "Light"))
	_check(loaded.light[&"pinky1.l"] == 0.0 and loaded.heavy[&"toes_01.r"] == 0.0
			and before == FileAccess.get_sha256(path),
		"Ignoring retired overrides leaves their stored values and the saved file intact")


func _named_contact(actor: Node, bone: StringName, heavy: bool) -> float:
	var point := _body_center(actor, &"head.x")
	var query := func(_anatomy: BoneDamage) -> Dictionary: return {"point": point, "bone": bone}
	var result: Dictionary = actor.take_hit({"physical": 4.0}, _player, point, Vector3.FORWARD,
		{"player_melee_contact": true, "heavy": heavy, "anatomy_query": query})
	return result.dealt


func _spawn(profile: Profile) -> Node:
	_game._reset_training_combat()
	var actor := Enemies.instantiate(57)
	var affixes: Array[String] = []
	_game._prepare_training_enemy(actor, 1, "normal", affixes, ORIGIN, -1)
	actor.set("_bone_damage_profile", profile)
	actor.set_physics_process(false)
	await _ticks(2)
	return actor


func _body_center(actor: Node, name: StringName) -> Vector3:
	var skeleton := actor.find_child("Skeleton3D", true, false) as Skeleton3D
	for body: EnemyRagdollBody in actor.ragdoll_profile.bodies:
		if body.bone == name:
			return Ragdoll.authored_body_pose(skeleton, body).origin
	return Vector3.INF


func _actual_hit(name: StringName, heavy: bool, profile: Profile) -> float:
	var actor := await _spawn(profile)
	# The charged axe sweeps from farther away and higher on the skull.
	var point := _body_center(actor, name) + Vector3.UP * (0.075 if heavy else 0.0)
	var stand := ORIGIN + Vector3.BACK * (1.65 if heavy else 1.35)
	_player.place_at(stand)
	var direction: Vector3 = _player.camera.global_position.direction_to(point)
	_player.place_at(stand, atan2(-direction.x, -direction.z), asin(direction.y))
	actor.health = 40.0
	await _ticks(2)
	_click(true)
	if heavy:
		await _ticks(85)
	_click(false)
	await _ticks(75)
	if profile == null:
		_check(actor.get("_bone_damage") == null, "A neutral ordinary melee hit skips weighted geometry")
	return 40.0 - actor.health


func _click(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for index in count:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> void:
	print(("PASS   " if condition else "FAIL   ") + message)
	_failures += int(not condition)
