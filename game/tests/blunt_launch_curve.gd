extends SceneTree
## Verifies shaped flight and linked-body stability against terrain contact.

const CombatRig := preload("res://tests/fixtures/combat_rig.gd")
const CombatActor := preload("res://tests/fixtures/combat_actor.gd")
const Game := preload("res://scenes/game/main.tscn")
const EnemyCatalog := preload("res://script/catalogs/enemy_catalog.gd")
const MagusModel := preload("res://scenes/enemies/boneworn/magus/magus.tscn")
const WeaponRoles := preload("res://shared/equipment/combat/weapon_roles.gd")
const LAUNCH := Vector3(15.0, 2.0, 0.6)
const HORIZONTAL := Vector3(15.0, 0.0, 0.6)
const ARENA_POINT := Vector3(0, 0.08, -3.0)

var _world: Node3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var profile := LethalImpactProfile.new()
	_check(EnemyRagdoll.make_launch_envelope(LAUNCH, profile) == null, "A missing curve uses the normal launch path")
	profile.launch_velocity_curve = LethalImpactProfile.default_launch_curve()
	profile.launch_full_speed_distance = 1.0
	profile.launch_decay_duration = 0.22
	_check(profile.validation_error().is_empty(), "The starter decay profile is valid")
	profile.launch_decay_duration = INF
	_check(not profile.validation_error().is_empty() and EnemyRagdoll.make_launch_envelope(LAUNCH, profile) == null,
		"Invalid decay values are rejected by authoring and ignored at runtime")
	profile.launch_decay_duration = 0.22
	_check(EnemyRagdoll.make_launch_envelope(Vector3.UP, profile) == null, "A vertical launch has no forward component to shape")

	for kind in ["authored", "generated", "rigid"]:
		await _check_flight(kind, profile)
	_check_invalid_profile()
	await _check_eligibility(profile)
	await _check_wall(profile)
	_world.free()
	await _check_linked_magus()
	print("godot_rpg_game blunt launch curve: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_flight(kind: String, profile: LethalImpactProfile) -> void:
	var shaped := _make_body(kind, Vector3(0, 4, 0), profile)
	var ordinary := _make_body(kind, Vector3(0, 4, 10), null)
	if not _check(shaped != null and ordinary != null, "%s handoff creates its expected body" % kind):
		return
	var direction := HORIZONTAL.normalized()
	var start := shaped.global_position
	_check(_velocity(shaped).length() <= EnemyRagdoll.MAX_LINEAR_SPEED + 0.01,
		"%s starts its custom launch within the speed cap" % kind)
	await _physics_ticks(5)
	var coast := (shaped.global_position - start).dot(direction)
	_check(coast > 0.25 and coast < profile.launch_full_speed_distance and _velocity(shaped).dot(direction) > 7.0,
		"%s retains high forward speed through the opening travel" % kind)
	await _physics_ticks(35)
	_check((shaped.global_position - start).dot(direction) > profile.launch_full_speed_distance
		and absf(_velocity(shaped).dot(direction)) < 0.75 and _velocity(ordinary).dot(direction) > 3.0,
		"%s decays after reaching the chosen distance while the ordinary flight keeps moving" % kind)
	_check(_velocity(shaped).y < -1.0 and absf(_velocity(shaped).y - _velocity(ordinary).y) < 0.8,
		"%s keeps gravity and vertical velocity through the decay" % kind)
	for fixture in _world.get_children():
		fixture.queue_free()
	await _physics_ticks(2)


func _check_invalid_profile() -> void:
	var corpse := Node3D.new()
	_world.add_child(corpse)
	CombatRig.attach(corpse)
	var skeleton := EnemyRagdoll.find_skeleton(corpse)
	var profile := EnemyRagdollProfile.new()
	var body := EnemyRagdollBody.new()
	body.bone = &"MissingPelvis"
	profile.bodies.append(body)
	var simulation := EnemyRagdoll.start(corpse, Vector3.ZERO, Vector3.INF, Vector3.ZERO, profile)
	_check(simulation is PhysicalBoneSimulator3D and simulation.get_parent() == skeleton
		and simulation.get_child_count() > 1, "An invalid authored profile still uses the available articulated skeleton")
	corpse.queue_free()
	var multi_root := MagusModel.instantiate() as Node3D
	_world.add_child(multi_root)
	var fallback := EnemyRagdoll.start(multi_root, Vector3.ZERO, Vector3.INF, Vector3.ZERO, profile)
	_check(fallback is RigidBody3D and multi_root.get_parent() == fallback,
		"A malformed profile cannot generate independent physical roots under the Magus skin")
	if fallback != null:
		fallback.queue_free()
	else:
		multi_root.queue_free()


func _check_eligibility(profile: LethalImpactProfile) -> void:
	var cases := [["mace_2h", 11, true], ["mace_2h", 10, false],
		["unarmed", 11, false], ["sword_2h", 11, false]]
	for index in cases.size():
		var weapon: String = cases[index][0]
		var actor := CombatActor.new_actor()
		CombatRig.attach(actor.get_node("Model"))
		var rng := RandomNumberGenerator.new()
		rng.seed = 10235
		actor.setup(null, 1, "normal", rng)
		actor.position = Vector3(0, 4, index * 6.0)
		_world.add_child(actor)
		actor.health = 10.0
		var contact := WeaponRoles.contact(weapon, "", true, {})
		contact["lethal_impact"] = profile
		actor.take_damage(cases[index][1], "physical", null, Vector3.INF, Vector3.RIGHT, contact)
		await _physics_ticks(2)
		var pelvis := actor.find_child("Body_Pelvis", true, false)
		_check(pelvis != null and (pelvis.launch != null) == cases[index][2],
			"Lethal hit selects the decay envelope for %s dealing %d to 10 Life: %s" % cases[index])
		actor.queue_free()
	await _physics_ticks(2)


func _check_wall(profile: LethalImpactProfile) -> void:
	_add_box(_world, Vector3(0.9, 0, 0), Vector3(0.20, 10.0, 8.0))
	await _physics_ticks(2)
	var body := _make_body("rigid", Vector3(0, 4, 0), profile)
	await _physics_ticks(10)
	var blocked := body.global_position.x
	await _physics_ticks(20)
	_check(blocked > 0.35 and blocked < 0.8 and body.global_position.x < 0.8
		and _velocity(body).x < 0.3, "A wall stops the opening launch without further forward drive")


func _check_linked_magus() -> void:
	var game := Game.instantiate()
	game.save_enabled = false
	game.save_directory = "user://test_runs/magus_ragdoll_%d" % OS.get_process_id()
	game.preferences_path = game.save_directory.path_join("settings.cfg")
	root.add_child(game)
	current_scene = game
	game._create_character(0, "Ragdoll Fixture")
	game._enter_training_ground()
	await _physics_ticks(3)

	var profile := LethalImpactProfile.new()
	profile.brutal_kill_enabled = false
	profile.launch_speed = 20.0
	profile.maximum_launch_bonus = 8.0
	profile.contact_kick_speed = 15.0
	var contact := WeaponRoles.contact("mace_2h", "", true, {})
	contact.lethal_impact = profile
	var cases := [
		["open", &"", Vector3.FORWARD],
		["wall", &"Stagger", Vector3.RIGHT],
		["corner", &"Stunned", Vector3(1, 0, 1)],
		["floor overlap", &"Stagger", Vector3(0.6, -0.6, 0.6)],
	]
	for test_case in cases:
		await _check_magus_death(game, contact, test_case[0], test_case[1], test_case[2])

	var ordinary := LethalImpactProfile.new()
	ordinary.brutal_kill_enabled = false
	var flail := WeaponRoles.contact("flail_1h", "", false, {})
	flail.lethal_impact = ordinary
	for phase: StringName in [&"", &"Stagger", &"Stunned"]:
		await _check_magus_death(game, flail, "arena pillar", phase, Vector3.LEFT, 15.0)

	game.free()
	await process_frame


func _check_magus_death(game: Node, contact: Dictionary, scenario: String, phase: StringName,
		direction: Vector3, lethal_damage := 30.0) -> void:
	game._reset_training_combat()
	var point := ARENA_POINT
	var near_pillar := scenario == "arena pillar"
	if near_pillar:
		point = Vector3(-5.27, 0.06, 0.61)
		game.player.place_at(point + Vector3(2.15, 0, 2.95), 0.0, 0.0)
		game.player.set_physics_process(false)
	var terrain := Node3D.new()
	game.training_ground.add_child(terrain)
	match scenario:
		"wall":
			_add_box(terrain, ARENA_POINT + Vector3(0.28, 1, 0), Vector3(0.20, 2, 4))
		"corner":
			_add_box(terrain, ARENA_POINT + Vector3(0.17, 1, 0), Vector3(0.40, 2, 4))
			_add_box(terrain, ARENA_POINT + Vector3(0, 0.7, 0.05), Vector3(4, 1.4, 0.50))
		"floor overlap":
			_add_box(terrain, ARENA_POINT + Vector3(0, 0.30, 0), Vector3(4, 0.45, 4))
	var magus := EnemyCatalog.instantiate(57)
	var affixes: Array[String] = []
	game._prepare_training_enemy(magus, 1, "normal", affixes, point, -1)
	if near_pillar:
		magus.look_at(Vector3(game.player.global_position.x, point.y, game.player.global_position.z))
	magus.set_physics_process(false)
	await _physics_ticks(2)
	if not phase.is_empty():
		var animation := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
		magus.receive_stun_impact(magus.stun_threshold + 1.0, game.player)
		animation.advance(animation.get_animation(&"Stagger").length if phase == &"Stunned" else 0.32)
		await _physics_ticks(1)
		_check(animation.current_animation == phase, "%s is killed during %s" % [scenario, phase])
	magus.health = 8.0
	magus.take_damage(lethal_damage, "physical", game.player, magus.aim_point(), direction, contact)
	await process_frame
	var simulation := magus.find_child("DeathRagdoll", true, false) as EnemyRagdoll.ProfileSimulation
	if not _check(simulation != null and simulation.joints.size() == 14,
			"%s hands all 15 Magus bodies to the authored simulation" % scenario):
		terrain.queue_free()
		return
	var pelvis := simulation.root_body
	var opening := pelvis.global_position
	var left_foot := simulation.get_node("Body_foot_l") as RigidBody3D
	var right_foot := simulation.get_node("Body_foot_r") as RigidBody3D
	var start_foot := pelvis.to_local(left_foot.global_position)
	var bodies: Array[RigidBody3D] = [pelvis]
	for joint in simulation.joints:
		bodies.append(joint.child)
	var skeleton := simulation.get_skeleton()
	var rendered := {"error": 0.0, "spread": 0.0}
	simulation.modification_processed.connect(func() -> void:
		var posed := {}
		for body in bodies:
			var index := skeleton.find_bone(body.get_meta(&"ragdoll_bone"))
			posed[body] = skeleton.global_transform * skeleton.get_bone_global_pose(index) \
				* simulation.bone_offsets[index].affine_inverse()
		for joint in simulation.joints:
			var parent: Vector3 = posed[joint.parent] * joint.parent_anchor
			var child: Vector3 = posed[joint.child] * joint.child_anchor
			rendered.error = maxf(rendered.error, parent.distance_to(child))
		for body in bodies:
			rendered.spread = maxf(rendered.spread, posed[body].origin.distance_to(posed[pelvis].origin)))
	var max_speed := 0.0
	var foot_travel := 0.0
	for tick in 180:
		await _physics_ticks(1)
		for body in bodies:
			max_speed = maxf(max_speed, body.linear_velocity.length())
		foot_travel = maxf(foot_travel, start_foot.distance_to(pelvis.to_local(left_foot.global_position)))
	_check(rendered.error < 0.28 and rendered.spread < 1.25 and max_speed <= EnemyRagdoll.MAX_LINEAR_SPEED + 0.001,
		"%s stays linked under load (anchor %.3f m, spread %.3f m, speed %.3f m/s)" %
		[scenario, rendered.error, rendered.spread, max_speed])
	if scenario == "open":
		_check((pelvis.global_position - opening).dot(direction) > 2.0 and not pelvis.freeze,
			"The normal open launch retains its fast travel and runs without recovery")
		var last_pose := bodies[-1].global_position
		bodies[-1].global_position += Vector3(3, 0, 0)
		await _physics_ticks(4)
		_check(simulation._contact_revision == 1 and not pelvis.freeze
			and bodies[-1].global_position.distance_to(last_pose) < 0.5,
			"A forced body separation restores the linked pose and restarts the articulated fall")
		bodies[-1].global_position += Vector3(3, 0, 0)
		await _physics_ticks(4)
		var before := pelvis.to_local(bodies[-1].global_position)
		bodies[-1].apply_central_impulse(Vector3.UP * bodies[-1].mass * 2.0)
		var recovered_travel := 0.0
		for i in 120:
			await _physics_ticks(1)
			recovered_travel = maxf(recovered_travel, before.distance_to(pelvis.to_local(bodies[-1].global_position)))
		_check(simulation._contact_revision >= 2 and rendered.error < 0.28
			and pelvis.global_position.y < 0.60 and recovered_travel > 0.03
			and _all_joints_active(simulation, bodies),
			"Repeated solver recovery preserves active joints and independent limb motion")
	if scenario == "corner":
		_check(_all_joints_active(simulation, bodies)
			and not simulation.pending_contacts.is_empty()
			and simulation.pending_contacts.all(func(shape: CollisionShape3D) -> bool: return shape.disabled)
			and foot_travel > 0.06 and pelvis.global_position.y < opening.y - 0.10,
			"A trapped limb keeps its contact suspended while the linked body articulates and settles")
	if scenario == "floor overlap":
		_check(simulation.pending_contacts.is_empty() and not pelvis.freeze,
			"%s clears its deferred limb contacts and continues settling" % scenario)
	if near_pillar:
		_check(foot_travel > 0.25 and _all_joints_active(simulation, bodies)
			and maxf(left_foot.global_position.y, right_foot.global_position.y) < 0.20,
			"Ordinary flail kill at the pillar from %s articulates both legs to ground" %
			("Idle" if phase.is_empty() else phase))
	terrain.queue_free()
	await _physics_ticks(2)


func _all_joints_active(simulation: EnemyRagdoll.ProfileSimulation, bodies: Array[RigidBody3D]) -> bool:
	var joints := simulation.find_children("Joint_*", "Joint3D", false, false)
	if joints.size() != bodies.size() - 1:
		return false
	for node: Joint3D in joints:
		if node.node_a.is_empty() or node.node_b.is_empty():
			return false
	return bodies.all(func(body: RigidBody3D) -> bool: return not body.freeze)


func _add_box(parent: Node3D, position: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = position
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	parent.add_child(body)


func _make_body(kind: String, position: Vector3, profile: LethalImpactProfile) -> Node3D:
	var corpse := Node3D.new()
	corpse.position = position
	_world.add_child(corpse)
	var ragdoll_profile: EnemyRagdollProfile
	if kind == "rigid":
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.45, 0.45, 0.45)
		mesh.mesh = box
		corpse.add_child(mesh)
	else:
		CombatRig.attach(corpse)
		if kind == "authored":
			ragdoll_profile = EnemyRagdollProfile.new()
			var pelvis := EnemyRagdollBody.new()
			pelvis.bone = &"Pelvis"
			ragdoll_profile.bodies.append(pelvis)
	var launch := EnemyRagdoll.make_launch_envelope(LAUNCH, profile) if profile != null else null
	var momentum := LAUNCH if launch != null else LAUNCH.limit_length(EnemyRagdoll.MAX_LINEAR_SPEED)
	var physics := EnemyRagdoll.start(corpse, momentum, Vector3.INF, Vector3.ZERO, ragdoll_profile, launch)
	if kind == "rigid":
		return physics as RigidBody3D
	if kind == "generated" and physics is PhysicalBoneSimulator3D:
		return physics.get_child(0) as PhysicalBone3D
	if kind == "authored" and physics != null and not physics is RigidBody3D:
		for child in physics.get_children():
			if child is RigidBody3D:
				return child
	return null


func _velocity(body: Node3D) -> Vector3:
	return body.linear_velocity


func _physics_ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
	return condition
