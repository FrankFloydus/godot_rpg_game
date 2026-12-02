extends SceneTree
## Exercises the camera and native impact effects in the playable Training Ground.

const Game := preload("res://scenes/game/main.tscn")
const CombatActor := preload("res://tests/fixtures/combat_actor.gd")
const CombatRig := preload("res://tests/fixtures/combat_rig.gd")
const Items := preload("res://script/items/items.gd")
const Impact := preload("res://shared/combat/effects/combat_impact.gd")
const Dismemberment := preload("res://shared/combat/effects/impact_dismemberment.gd")
const EnemyRagdoll := preload("res://shared/combat/enemies/enemy_ragdoll.gd")
const WeaponRoles := preload("res://shared/equipment/combat/weapon_roles.gd")
const ImpactTuning := preload("res://shared/catalogs/combat/impact_feedback.tres")
const HitStopTuning := preload("res://shared/catalogs/combat/weapon_hit_stop.tres")
const CardCatalog := preload("res://script/catalogs/card_catalog.gd")
const EnemyCatalog := preload("res://script/catalogs/enemy_catalog.gd")
const CombatFloaters := preload("res://shared/combat/effects/combat_floaters.gd")
const Bleed := preload("res://shared/combat/effects/bleed.tres")
const MeleeSweep := preload("res://scenes/player/melee_sweep.gd")
const IMPACT_FIXTURE_POINT := Vector3(0.0, 0.08, -3.0)

var _game: Node3D
var _checks := 0
var _failures := 0
var _capture_directory := ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_directory = argument.trim_prefix("--capture-dir=")
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	_game.save_enabled = false
	_game.save_directory = "user://test_runs/combat_impact_%d" % OS.get_process_id()
	_game.preferences_path = _game.save_directory.path_join("settings.cfg")
	root.add_child(_game)
	current_scene = _game
	_game._create_character(0, "Impact Fixture")
	_game._enter_training_ground()
	await _physics_ticks(3)
	_check(ClassDB.class_exists(&"BloodDecalLibrary")
		and ClassDB.class_has_method(&"GoreComponent", &"spawn_blood_droplets"),
		"Engore registers the textured decals and native droplet solver")
	await _test_camera()
	await _test_impacts()
	await _test_weapon_deaths()
	await _test_overkill_feedback()
	await _test_authored_lethal_impact()
	await _test_brutal_kills()
	await _test_brutal_kill_hit_stop()
	await _test_magus_stun_ragdoll()
	await _test_magus_head_handoff()
	await _test_magus_severance_regions()
	await _test_magus_contact_without_anatomy()
	await _test_floaters()
	var ground := _game.training_ground as Node3D
	_game._leave_training_ground()
	await _physics_ticks(2)
	_check(not is_instance_valid(ground) and _game.find_children("*", "DismemberedLimb", true, false).is_empty(),
		"Leaving the arena removes its blood, impact effects and detached limbs")
	var departed := Node3D.new()
	_game.add_child(departed)
	Impact.contact(departed, Vector3.ZERO, Vector3.UP, &"stone")
	departed.free()
	await _physics_ticks(1)
	_check(_game.find_children("StoneImpact*", "Node3D", true, false).is_empty(),
		"A deferred strike cannot leave a transient effect after its world has been released")
	_game.free()
	await process_frame
	print("Godot_RPG_Game combat impact: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_camera() -> void:
	var player := _game.player as CharacterBody3D
	var effects := player.get_node("CameraFeedback")
	var marker := effects.get_node("DamageIndicator") as DamageIndicator
	var lens := effects.get_node("LensBlood")
	var vignette := effects.get_node("DamageVignette")
	var source := _make_target(player.global_position + Vector3(3.3, 0.0, -2.4))
	player.stats["dodge_chance"] = 0.0
	player.stats["armor"] = 0.0
	player.ward = 0.0
	var hit: bool = player.receive_enemy_hit(player.life * 0.8, "physical", "", source)
	_check(hit and marker._markers.size() == 1 and not lens._marks.is_empty(),
		"A real physical hit displays directional feedback and blood on the lens")
	_check(vignette.is_processing() and vignette._health_fraction < 0.25,
		"Low life enables the Crimson Carnage warning")
	await _physics_ticks(19)
	await _capture("camera_hit_low_life")
	player.restore_full()
	_check(marker._markers.is_empty() and lens._marks.is_empty() and not vignette.is_processing(),
		"Full recovery clears the warning, indicator and lens blood")
	await _test_damage_markers(player, marker)
	var forward := -player.global_basis.z
	var distant := _make_target(player.global_position + forward * 3.40)
	distant.died.connect(_game._training_enemy_died)
	distant.take_damage(distant.max_health + 5.0)
	_check(lens._marks.is_empty(), "An enemy death outside three meters leaves the lens clear")
	var nearby := _make_target(player.global_position + forward * 2.15)
	nearby.died.connect(_game._training_enemy_died)
	nearby.take_damage(1.0)
	_check(lens._marks.is_empty(), "A nonlethal enemy hit does not trigger death splatter")
	nearby.take_damage(nearby.max_health + 5.0)
	_check(lens._marks.size() == 9 and marker._markers.is_empty() and not vignette.is_processing(),
		"A close flesh death plays Crimson's first drop batch without an incoming damage prompt")
	await _physics_ticks(16)
	_check(lens._marks.size() == 21, "The 0.05 s and 0.15 s Crimson drop bursts follow a close death")
	await _capture("camera_close_flesh_death")
	player.restore_full()
	distant.queue_free()
	nearby.queue_free()
	source.queue_free()
	await _physics_ticks(2)


func _test_damage_markers(player: CharacterBody3D, marker: DamageIndicator) -> void:
	var forward: Vector3 = -player.global_basis.z
	var front := _make_target(player.global_position + forward * 3.0)
	var rear := _make_target(player.global_position - forward * 3.0)
	player.receive_enemy_hit(1.0, "fire", "", front)
	player.receive_enemy_hit(1.0, "fire", "", front)
	player.receive_enemy_hit(1.0, "fire", "", rear)
	_check(marker._markers.size() == 3 and marker._markers[0].source_position == front.global_position
		and marker._markers[2].source_position == rear.global_position,
		"Frontal, repeated and rear hits each register at their source")
	await _capture("camera_damage_directions")
	player._apply_damage(1.0)
	_check(marker._markers.size() == 3, "Damage without a directional source adds no marker")
	player.restore_full()
	player.ward = 15.0
	for _hit in range(10):
		player.receive_enemy_hit(1.0, "fire", "", front)
	player.receive_enemy_hit(1.0, "fire", "", rear)
	_check(marker._markers.size() == 10 and marker._markers[0].source_position == rear.global_position,
		"The directional indicator recycles a slot at its ten-hit limit")
	await create_timer(marker.fade_time + 0.05).timeout
	await process_frame
	_check(marker._markers.is_empty(), "Directional hits expire after the authored fade")
	player.restore_full()
	front.queue_free()
	rear.queue_free()


func _test_impacts() -> void:
	var player := _game.player as CharacterBody3D
	var arena := _game.training_ground as Node3D
	var actors := _game._training_actors as Node3D
	var start := IMPACT_FIXTURE_POINT
	var thrall := _make_target(start)
	var skin := thrall.find_child("EnemySkin", true, false) as MeshInstance3D
	var skeleton := skin.get_node_or_null(skin.skeleton) as Skeleton3D if skin != null else null
	var original_mesh := skin.mesh if skin != null else null
	var head := thrall.get_node_or_null("Model/Rig/Head") as Node3D
	var joint := skeleton.find_bone(&"Head") if skeleton != null else -1
	if not _check(joint >= 0 or (head != null and head.is_visible_in_tree()),
			"The weighted test rig has a hittable head"):
		return
	var aim := skeleton.to_global(skeleton.get_bone_global_pose(joint).origin) if joint >= 0 else head.global_position
	if skeleton != null:
		_test_bend_target(skin, skeleton)
	var offset := Vector3(0.8, 0.0, 2.7)
	var toward := -offset.normalized()
	player.place_at(start + offset, atan2(-toward.x, -toward.z), 0.10)
	var travel: Vector3 = (aim - player.camera.global_position).normalized()
	thrall.take_damage(1.0, "physical", player, aim, travel)
	await _physics_ticks(34)
	var gore := actors.get_node_or_null("ContactGore")
	var library: Array = gore.blood_decal_libraries if gore != null else []
	_check(not library.is_empty() and library[0].resource_path.ends_with("/blood_deposits/deposits.tres")
		and is_equal_approx(gore.blood_pool_scale, 1.0),
		"Ordinary flesh hits use the realistic demo decal library at its authored scale")
	var floor := arena.get_node("Courtyard/StaticBody3D1")
	var pool := _floor_decal(floor)
	_check(pool != null and is_equal_approx(pool.max_lifetime, 60.0),
		"The native droplet solver attaches a realistic deposit to the arena floor")
	if DisplayServer.get_name() != "headless":
		var receiver := arena.get_node("Courtyard/BloodProjection")
		_check(receiver._has_bound_material() and not receiver._projections.is_empty(),
			"Forward+ draws wet blood through the demo's Surface Finish receiver")
	var attached: bool = skin.mesh == original_mesh if joint >= 0 else head.is_visible_in_tree()
	_check(attached and actors.find_children("*", "DismemberedLimb", true, false).is_empty(),
		"An ordinary nonlethal blade hit leaves the limb attached")
	var blade := WeaponRoles.contact("sword_1h", "oath_blade", true, {"direction": travel})
	thrall.take_damage(0.1, "physical", player, aim, travel, blade)
	thrall.take_damage(thrall.max_health, "cold", player, aim, travel, blade)
	var cut_flash := skin.material_overlay if skin != null else null
	await _physics_ticks(2)
	var limbs := actors.find_children("*", "DismemberedLimb", true, false)
	var has_geometry: bool = not limbs.is_empty() and not limbs[0].get_meshes().is_empty()
	attached = skin.mesh == original_mesh if joint >= 0 else head.is_visible_in_tree()
	_check(has_geometry and not attached,
		"A blade's lethal typed damage severs even after a same-frame primary hit")
	if not has_geometry:
		return
	var limb := limbs[0] as RigidBody3D
	var detached_flash := false
	for piece: MeshInstance3D in limb.get_meshes():
		detached_flash = detached_flash or (cut_flash != null and piece.material_overlay == cut_flash)
	_check(cut_flash != null and not detached_flash,
		"The native cut keeps the detached mesh's authored material without copying its temporary hit flash")
	var cut_position := limb.global_position
	_check(limb.get_parent() == actors and not limb.freeze
		and not limb.find_children("*", "CollisionShape3D", true, false).is_empty(),
		"Detached head is a world-owned, unfrozen rigid body with its own collider")
	await _physics_ticks(8)
	await _capture("engore_fatal_hit")
	thrall.global_position += Vector3.RIGHT * 35.0
	await _physics_ticks(32)
	_check(is_instance_valid(limb) and limb.global_position.distance_to(cut_position) > 0.14
		and limb.global_position.distance_to(cut_position) < 8.0 and limb.global_position.y > start.y - 0.15,
		"Detached limb continues moving independently after the parent moves away and expires")
	if is_instance_valid(limb):
		var settled := limb.global_position
		player.place_at(Vector3(settled.x, start.y, settled.z + 1.8), 0.0, -0.72)
	await _capture("engore_detached_limb_landed")

	var point := start + Vector3(0.0, 0.0, 1.1)
	player.place_at(point + Vector3(0.0, 0.0, 2.3), 0.0, -0.6)
	Impact.world(player, point, Vector3.UP)
	await _physics_ticks(5)
	var stone := arena.get_node_or_null("StoneImpact")
	_check(stone != null and stone.get_node_or_null("Chips") is GPUParticles3D
		and stone.get_node_or_null("Dust") is GPUParticles3D
		and stone.global_position.is_equal_approx(point + Vector3.UP * 0.025),
		"World impacts emit GPU chips and dust at the supplied contact")
	await _capture("stone_contact")
	await _physics_ticks(49)
	_check(not is_instance_valid(stone), "A one-shot world impact cleans itself up")


func _test_weapon_deaths() -> void:
	var player := _game.player as CharacterBody3D
	var actors := _game._training_actors as Node3D
	var start := IMPACT_FIXTURE_POINT
	var one_handed := _make_target(start + Vector3.BACK * 2.0)
	var two_handed := _make_target(start + Vector3.FORWARD * 2.0)
	var thrust_target := _make_target(start + Vector3.LEFT * 2.0)
	var ordinary_target := _make_target(start)
	var travel := Vector3.RIGHT
	var thrust := WeaponRoles.contact("sword_1h", "funeral_rapier", false,
		{"direction": travel, "blade_axis": travel})
	var rapier_cut := WeaponRoles.contact("sword_1h", "funeral_rapier", false,
		{"direction": travel, "blade_axis": Vector3.FORWARD})
	_check(not WeaponRoles.can_sever(thrust) and WeaponRoles.can_sever(rapier_cut),
		"An axial rapier thrust and a lateral cut have distinct contact profiles")

	var previous_limbs := actors.find_children("*", "DismemberedLimb", true, false).size()
	var victims: Dictionary[CharacterBody3D, Dictionary] = {
		one_handed: WeaponRoles.contact("mace_1h", "pilgrim_cudgel", false, {}),
		two_handed: WeaponRoles.contact("mace_2h", "quarry_maul", false, {}),
		thrust_target: thrust,
		ordinary_target: {},
	}
	for victim: CharacterBody3D in victims:
		var point: Vector3 = victim.aim_point()
		var skin := victim.find_child("EnemySkin", true, false) as MeshInstance3D
		var skeleton := skin.get_node_or_null(skin.skeleton) as Skeleton3D if skin != null else null
		var hit_bone := &"Spine" if WeaponRoles.is_blunt_contact(victims[victim]) else &"Head"
		var bone := skeleton.find_bone(hit_bone) if skeleton != null else -1
		if bone >= 0:
			point = skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
		victim.take_damage(victim.max_health * 2.0, "physical", player, point, travel, victims[victim])
	await _physics_ticks(2)
	var one_body := one_handed.find_child("Body_Pelvis", true, false) as PhysicalBone3D
	var two_body := two_handed.find_child("Body_Pelvis", true, false) as PhysicalBone3D
	if _check(one_body != null and two_body != null, "Both blunt kills start articulated ragdolls"):
		var one_speed := one_body.linear_velocity.dot(travel)
		var two_speed := two_body.linear_velocity.dot(travel)
		_check(one_speed > 1.3 and two_speed > one_speed * 1.25,
			"Blunt fatal impacts direct the corpse along the strike, with greater two-handed momentum")
	_check(actors.find_children("*", "DismemberedLimb", true, false).size() == previous_limbs,
		"Blunt, thrust, and non-weapon kills leave body parts attached")


func _test_overkill_feedback() -> void:
	var player := _game.player as CharacterBody3D
	var origin := IMPACT_FIXTURE_POINT + Vector3(-2.5, 0.0, 5.0)
	var axe := WeaponRoles.contact("axe_1h", "grave_hatchet", false, {"direction": Vector3.RIGHT})
	var cuts: Array[int] = []
	for index in range(3):
		var enemy := _make_target(origin + Vector3.RIGHT * index * 2.5)
		enemy.set_physics_process(false)
		var model := enemy.get_node("Model") as Node3D
		if index == 2:
			_enlarge_body(enemy, model)
		var skeleton := enemy.find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton == null:
			_check(false, "The overkill fixture uses a skinned native rig")
			return
		var left := -1
		var right := -1
		for bone in skeleton.get_bone_count():
			var label := String(skeleton.get_bone_name(bone)).to_lower()
			if not label.contains("arm") or not label.ends_with("bend"):
				continue
			var parent := skeleton.get_bone_parent(bone)
			if label.contains("left"):
				left = parent
			elif label.contains("right"):
				right = parent
		if not _check(left >= 0 and right >= 0, "An edged cut has two separate shoulder branches"):
			return
		var first := skeleton.to_global(skeleton.get_bone_global_pose(left).origin)
		var second := skeleton.to_global(skeleton.get_bone_global_pose(right).origin)
		var travel := first.direction_to(second)
		var point := first if index == 0 else first.lerp(second, 0.5)
		if index == 1 and not _capture_directory.is_empty():
			player.place_at(enemy.global_position + Vector3.BACK * 3.7, 0.0, -0.19)
			var capture_light := OmniLight3D.new()
			capture_light.light_color = Color(0.90, 0.79, 0.65)
			capture_light.light_energy = 1.2
			capture_light.omni_range = 6.0
			enemy.get_parent().add_child(capture_light)
			capture_light.global_position = enemy.global_position + Vector3(-0.7, 2.0, 2.0)
		enemy.health = 8.0
		enemy.take_damage(8.0 if index == 0 else 32.0, "physical", player, point, travel, axe)
		await _physics_ticks(2)
		var component := model.get_node_or_null("NativeDismemberment")
		var bones: Array = model.get_meta(&"engore_severed_bones", [])
		var detached: Array = component.get_all_dismembered_limbs() if component != null else []
		cuts.append(bones.size())
		var tracked := not detached.is_empty()
		for limb in detached:
			tracked = tracked and limb.get_parent() == _game._training_actors \
				and not limb.freeze and not limb.get_meshes().is_empty()
		_check(tracked and detached.size() == bones.size(), "A lethal staged batch launches each selected limb")
		for bone: StringName in bones:
			_check(enemy.find_child("Body_" + String(bone), true, false) == null,
				"The source ragdoll excludes detached " + String(bone))
		if index == 1 and not _capture_directory.is_empty():
			await _physics_ticks(4)
			await _capture("engore_overkill_impact")
			await _physics_ticks(60)
			await _capture("engore_overkill_settled")
	_check(cuts[0] == 1 and cuts[1] > 1 and cuts[2] < cuts[1],
		"An exact kill cuts one limb, overkill cuts several, and a larger body resists the extra cuts")

	var blunt := WeaponRoles.contact("mace_1h", "pilgrim_cudgel", false, {})
	var speeds: Array[float] = []
	for index in range(3):
		var enemy := _make_target(origin + Vector3.FORWARD * 3.0 + Vector3.RIGHT * index * 2.5)
		enemy.set_physics_process(false)
		if index == 2:
			_enlarge_body(enemy, enemy.get_node("Model"))
		enemy.health = 8.0
		enemy.take_damage(8.0 if index == 0 else 32.0, "physical", player, enemy.aim_point(), Vector3.RIGHT, blunt)
		await _physics_ticks(2)
		var pelvis := enemy.find_child("Body_Pelvis", true, false) as PhysicalBone3D
		speeds.append(pelvis.linear_velocity.dot(Vector3.RIGHT) if pelvis != null else 0.0)
	_check(speeds[0] > 0.0 and speeds[1] > speeds[0] * 1.35 and speeds[2] < speeds[1] * 0.8,
		"Excess resolved damage launches a small corpse faster and body volume reduces that push")
	var charged := WeaponRoles.contact("mace_1h", "pilgrim_cudgel", true, {})
	_check(WeaponRoles.blunt_death_momentum(blunt, Vector3.RIGHT, 15.0)
		.is_equal_approx(WeaponRoles.blunt_death_momentum(charged, Vector3.RIGHT, 15.0)),
		"The same resolved overkill launches equally for light and charged attacks of one weapon")


func _test_authored_lethal_impact() -> void:
	_game._reset_training_combat()
	var player := _game.player as CharacterBody3D
	var previous_equipment: Dictionary = player._equipment
	player.place_at(Vector3(0, 0.08, 5))
	player.update_equipment({"main_hand": {"type": "mace_1h", "base_id": "pilgrim_cudgel", "stats": {}}})
	player.stats.merge({"damage_min": 4.0, "damage_max": 4.0, "crit_chance": 0.0}, true)
	var first_motion: StringName = player._weapon.attack_clip_name(false, 1)
	var second_motion: StringName = player._weapon.attack_clip_name(false, 2)
	var previous_weight := ImpactTuning.weapon_override("mace_1h", false)
	var previous_motion := ImpactTuning.weapon_override("mace_1h", false, second_motion)
	var light := LethalImpactProfile.new()
	light.launch_speed = 2.0
	light.contact_kick_speed = 0.0
	var swing := light.duplicate() as LethalImpactProfile
	swing.launch_speed = 5.0
	ImpactTuning.set_weapon_override("mace_1h", false, &"", light)
	ImpactTuning.set_weapon_override("mace_1h", false, second_motion, swing)
	var skill: AbilityDefinition = player._weapon_attack_ability(false).duplicate()
	skill.lethal_impact = light.duplicate() as LethalImpactProfile
	skill.lethal_impact.launch_speed = 8.0
	var speeds: Array[float] = []
	for index in 3:
		var target := _make_target(Vector3(1.7 * (index - 1), 0.08, 2.0))
		target.health = 1.0
		player._strike_animation = first_motion if index == 0 else second_motion
		var contacts: Array[Dictionary] = [{"target": target, "point": target.aim_point(),
			"direction": Vector3.FORWARD}]
		player._resolve_attack(false, skill.combat_details() if index == 2 else {}, null, contacts, {"count": 0})
		await _physics_ticks(2)
		var pelvis := target.find_child("Body_Pelvis", true, false) as PhysicalBone3D
		speeds.append(pelvis.linear_velocity.dot(Vector3.FORWARD) if pelvis != null else 0.0)
	ImpactTuning.set_weapon_override("mace_1h", false, &"", previous_weight)
	ImpactTuning.set_weapon_override("mace_1h", false, second_motion, previous_motion)
	_check(first_motion != second_motion and speeds[0] > 1.0 and speeds[1] > speeds[0] + 2.0,
		"Player weapon kills resolve their exact animation before the light default")
	_check(speeds[2] > speeds[1] + 2.0, "An authored skill profile takes priority over the weapon swing")

	_game._reset_training_combat()
	await _physics_ticks(2)
	var victim := _make_target(Vector3(-2.2, 0.08, 3.2))
	var survivor := _make_target(Vector3(2.2, 0.08, 3.2))
	victim.health = 1.0
	survivor.health = 100.0
	var profile := CardCatalog.record("cinder_circle").effect_applications[0].lethal_impact
	var authored_speed := profile.launch_speed
	profile.launch_speed = 5.5
	var outward := Vector3(victim.position.x - player.position.x, 0.0,
		victim.position.z - player.position.z).normalized()
	_game._queued_card = "cinder_circle"
	await _physics_ticks(3)
	profile.launch_speed = authored_speed
	var body := victim.find_child("Body_Pelvis", true, false) as PhysicalBone3D
	_check(body != null and body.linear_velocity.dot(outward) > 4.4,
		"A queued Cinder Circle kill uses its own authored radial launch speed")
	_check(survivor.health < 100.0 and survivor.health > 0.0
		and survivor.find_child("Body_Pelvis", true, false) == null,
		"The card damages a surviving target without applying its corpse launch")
	player.update_equipment(previous_equipment)


func _test_brutal_kills() -> void:
	_game._reset_training_combat()
	var player := _game.player as CharacterBody3D
	player.place_at(Vector3(0, 0.08, 5))
	var blunt := WeaponRoles.contact("mace_1h", "pilgrim_cudgel", false, {})
	var swing := blunt.merged({"motion": &"light"})
	var unarmed := WeaponRoles.contact("unarmed", "", false, {})
	var edged := WeaponRoles.contact("axe_1h", "grave_hatchet", false, {"direction": Vector3.RIGHT})
	var high_minimum := ImpactTuning.lethal_profile(blunt).duplicate() as LethalImpactProfile
	high_minimum.head_burst_minimum_overkill = 9.0
	var narrow_cut := ImpactTuning.lethal_profile(edged).duplicate() as LethalImpactProfile
	narrow_cut.base_cut_radius = 0.05
	var no_burst := ImpactTuning.lethal_profile(blunt).duplicate() as LethalImpactProfile
	no_burst.brutal_kill_enabled = false
	var no_cut := ImpactTuning.lethal_profile(edged).duplicate() as LethalImpactProfile
	no_cut.brutal_kill_enabled = false
	var cases := [
		{"amount": 12.0, "bone": &"Head", "contact": blunt, "reason": &"head_burst", "prior_amount": 2.0, "pending": true},
		{"amount": 8.0, "bone": &"Head", "contact": blunt, "reason": &""},
		{"amount": 12.0, "bone": &"Spine", "contact": blunt, "reason": &""},
		{"amount": 12.0, "bone": &"Head", "contact": blunt.merged({"lethal_impact": high_minimum}), "reason": &""},
		{"amount": 4.0, "bone": &"Head", "contact": blunt, "reason": &""},
		{"amount": 8.0, "bone": &"Head", "contact": edged, "reason": &"severance", "pending": true},
		{"amount": 8.0, "bone": &"Spine", "contact": edged.merged({"lethal_impact": narrow_cut}), "reason": &"", "pending": true},
		{"amount": 12.0, "bone": &"Head", "contact": swing, "reason": &""},
		{"amount": 12.0, "bone": &"Spine", "contact": swing, "confirm_head": true, "reason": &"head_burst", "pending": true},
		{"amount": 12.0, "bone": &"Head", "contact": unarmed, "reason": &""},
		{"amount": 12.0, "bone": &"Head", "contact": blunt.merged({"lethal_impact": no_burst}), "reason": &""},
		{"amount": 12.0, "bone": &"Head", "contact": edged.merged({"lethal_impact": no_cut}), "reason": &""},
	]
	var observed_speeds: Array[float] = []
	for index in cases.size():
		var sample: Dictionary = cases[index]
		var offset := Vector3((index % 4 - 1.5) * 2.2, 0.08, 1.5 + 2.2 * floorf(index / 4.0))
		if index == 0:
			offset.x = 0.0
		var target := _make_target(offset)
		target.health = 8.0
		var notices: Array[Dictionary] = []
		var defeats: Array[Node] = []
		var confirmations: Array[LethalHitResult] = []
		target.brutal_kill_confirmed.connect(func(result: LethalHitResult) -> void: confirmations.append(result))
		target.combat_event.connect(func(event: Dictionary) -> void:
			if event.kind == &"brutal_kill":
				notices.append(event)
				_game._record_combat_event(event))
		target.died.connect(func(enemy: Node) -> void: defeats.append(enemy))
		var skeleton := target.find_child("Skeleton3D", true, false) as Skeleton3D
		var bone := skeleton.find_bone(sample.bone)
		var point := skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
		var contact: Dictionary = sample.contact
		if sample.get("confirm_head", false):
			var head := skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin
			contact = contact.merged({"head_trace": skeleton.to_global(head)})
		var ability := {"name": "Fixture swing", "description": ""}
		var prior_label: Label3D
		if sample.has("prior_amount"):
			var body := skeleton.get_bone_global_pose(skeleton.find_bone(&"Spine")).origin
			var prior_point := skeleton.to_global(body)
			var prior: Dictionary = target.take_hit({"physical": sample.prior_amount}, player, prior_point,
				Vector3.FORWARD, contact)
			player.report_enemy_hit(target, prior_point, prior, ability)
			var labels := get_nodes_in_group(CombatFloaters.FLOAT_GROUP)
			if _check(labels.size() == 1, "A hit before the Brutal Kill has its own damage number"):
				prior_label = labels[0]
		var previous_labels := get_nodes_in_group(CombatFloaters.FLOAT_GROUP)
		var hit: Dictionary = target.take_hit({"physical": sample.amount}, player, point, Vector3.FORWARD, contact)
		var lethal := hit.get("lethal_hit") as LethalHitResult
		player.report_enemy_hit(target, point, hit, ability)
		if sample.get("pending", false):
			_check(lethal != null and lethal.kind == LethalHitResult.Kind.PENDING
				and get_nodes_in_group(CombatFloaters.FLOAT_GROUP) == previous_labels,
				"Lethal candidate %d waits for confirmation before displaying its label" % (index + 1))
		await _physics_ticks(2)
		var reason: StringName = sample.reason
		var announced: bool = notices.size() == 1 and notices[0].reason == reason and notices[0].side == &"player"
		_check((notices.is_empty() if reason.is_empty() else announced)
			and defeats.size() == int(float(sample.amount) >= 8.0),
			"Brutal Kill case %d checks the confirmed reason and original defeat count" % (index + 1))
		var expected := LethalHitResult.Kind.ORDINARY
		if reason == &"head_burst":
			expected = LethalHitResult.Kind.HEAD_BURST
		elif reason == &"severance":
			expected = LethalHitResult.Kind.SEVERANCE
		var valid_result := lethal == null if sample.amount < 8.0 else lethal != null and lethal.kind == expected
		var valid_signal := confirmations.is_empty() if reason.is_empty() else confirmations == [lethal]
		_check(valid_result and valid_signal, "Brutal Kill case %d checks the typed outcome and signal" % (index + 1))
		if index in [0, 1, 5, 6]:
			var new_labels := get_nodes_in_group(CombatFloaters.FLOAT_GROUP).filter(
				func(label: Node) -> bool: return label not in previous_labels)
			if _check(new_labels.size() == 1, "Brutal Kill case %d shows one lethal label" % (index + 1)):
				var label := new_labels[0] as Label3D
				if reason.is_empty():
					_check(label.text == str(hit.amount), "An ordinary or failed cut shows the original full number")
				else:
					_check(label.text == "BRUTAL KILL" and label.modulate.r > label.modulate.g and label.font_size > 32,
						"A confirmed Brutal Kill shows the larger red label in place of its number")
		if prior_label != null:
			_check(is_instance_valid(prior_label) and prior_label.text == "2",
				"The earlier damage number remains visible next to the Brutal Kill message")
			await _capture("brutal_kill_floater")
		var pelvis := target.find_child("Body_Pelvis", true, false) as PhysicalBone3D
		if reason == &"head_burst":
			_check(pelvis != null, "The head burst keeps the surviving corpse's articulated ragdoll")
		observed_speeds.append(pelvis.linear_velocity.dot(Vector3.FORWARD) if pelvis != null else 0.0)
	_check(absf(observed_speeds[0]) < 0.6 and observed_speeds[1] > 1.0 and observed_speeds[2] > 1.0,
		"A confirmed blunt head burst suppresses added corpse motion while other blunt kills keep it")
	var log: Control = _game.combat_log
	log.present(_game._combat_events)
	var table := log.find_child("EventTable", true, false) as Tree
	var item := table.get_root().get_first_child()
	var details := PackedStringArray()
	while item != null:
		if item.get_text(1) == "Brutal Kill":
			details.append(item.get_text(5))
		item = item.get_next()
	_check(details == PackedStringArray(["Head burst", "Severance", "Head burst"]),
		"Combat Log shows one Brutal Kill row for each confirmed result")
	log.close()


func _test_magus_stun_ragdoll() -> void:
	var profile := LethalImpactProfile.new()
	profile.brutal_kill_enabled = false
	profile.launch_speed = 9.0
	var contact := WeaponRoles.contact("mace_2h", "", true, {})
	contact.lethal_impact = profile
	for phase: StringName in [&"Stagger", &"Stunned"]:
		_game._reset_training_combat()
		var magus := EnemyCatalog.instantiate(57)
		var affixes: Array[String] = []
		_game._prepare_training_enemy(magus, 1, "normal", affixes, IMPACT_FIXTURE_POINT, -1)
		await _physics_ticks(1)
		var animation := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
		var skeleton := magus.find_child("Skeleton3D", true, false) as Skeleton3D
		var reaction := skeleton.get_node("HitReaction") as SkeletonModifier3D
		var hips := skeleton.find_bone(&"root.x")
		var foot := skeleton.find_bone(&"foot.r")
		var started: bool = magus.receive_stun_impact(magus.stun_threshold + 1.0, _game.player)
		animation.advance(animation.get_animation(&"Stagger").length if phase == &"Stunned" else 0.32)
		await _physics_ticks(1)
		var old_stun_time: float = magus._stun.remaining
		if not _check(started and animation.current_animation == phase and old_stun_time > 0.3,
				"%s has an active stun clock before the lethal hit" % phase):
			continue
		var hit_point: Vector3 = magus.aim_point()
		magus.health = 8.0
		magus.take_damage(1.0, "physical", _game.player, hit_point, Vector3.FORWARD)
		_check(reaction.active, "%s still permits an upper-body hit reaction during life" % phase)
		magus.take_damage(28.0, "physical", _game.player, hit_point, Vector3.FORWARD, contact)
		_check(not magus.is_stunned() and not animation.active and not reaction.active,
			"A lethal hit during %s relinquishes both live pose writers immediately" % phase)
		await _physics_ticks(2)
		var simulation := skeleton.get_node_or_null("DeathRagdoll") as SkeletonModifier3D
		if not _check(simulation != null and simulation.active,
				"%s hands the corpse to its authored ragdoll on death" % phase):
			continue
		var world_hips: Array[Vector3] = []
		var foot_offset: Array[Vector3] = []
		simulation.modification_processed.connect(func() -> void:
			var hip_pose := skeleton.get_bone_global_pose(hips)
			world_hips.append(skeleton.global_transform * hip_pose.origin)
			foot_offset.append(hip_pose.affine_inverse() * skeleton.get_bone_global_pose(foot).origin))
		await _physics_ticks(12)
		_check(world_hips.size() > 1 and (world_hips[-1] - world_hips[0]).dot(Vector3.FORWARD) > 0.5
			and foot_offset[-1].distance_to(foot_offset[0]) > 0.02,
			"A launched corpse translates and articulates during the former %s time window" % phase)


func _test_magus_head_handoff() -> void:
	_game._reset_training_combat()
	var magus := EnemyCatalog.instantiate(57)
	var affixes: Array[String] = []
	_game._prepare_training_enemy(magus, 1, "normal", affixes, IMPACT_FIXTURE_POINT, -1)
	magus.set_physics_process(false)
	await _physics_ticks(2)
	var skeleton := magus.find_child("Skeleton3D", true, false) as Skeleton3D
	var head := skeleton.find_bone(&"head.x")
	var zones: Array[Dictionary] = magus.head_contact_zones()
	if not _check(zones.size() == 1 and zones[0].bone == head
			and skeleton.get_bone_parent(head) < 0 and zones[0].anchor >= 0,
			"The Magus's authored ragdoll anchors the imported independent head root"):
		return
	magus.health = 8.0
	var contact := WeaponRoles.contact("mace_2h", "", true, {})
	contact.lethal_impact = LethalImpactProfile.new()
	magus.take_damage(20.0, "physical", _game.player, zones[0].center, Vector3.FORWARD, contact)
	await _physics_ticks(2)
	var neck := skeleton.get_node_or_null("BrutalKillNeck/Wound") as Marker3D
	var hidden := skeleton.get_node_or_null("BrutalKillHiddenHead") as SkeletonModifier3D
	if not _check(neck != null and hidden != null and magus.find_child("BrutalKillBlood", true, false) != null,
			"The head burst attaches the blood source to the moving neck"):
		return
	var origin := neck.global_position
	var sample := {"collapsed": false}
	hidden.modification_processed.connect(func() -> void:
		if skeleton.get_bone_pose_scale(head).is_zero_approx():
			sample.collapsed = true)
	await _physics_ticks(36)
	_check(sample.collapsed and neck.global_position.distance_to(origin) > 0.30,
		"The head stays collapsed as the neck attachment follows the falling ragdoll")


func _test_magus_severance_regions() -> void:
	var regions: Array[StringName] = [&"head.x", &"arm_stretch.l", &"forearm_stretch.l", &"hand.l",
		&"thigh_stretch.l", &"leg_stretch.l", &"foot.l", &"arm_stretch.r", &"forearm_stretch.r",
		&"hand.r", &"thigh_stretch.r", &"leg_stretch.r", &"foot.r"]
	var contact := WeaponRoles.contact("axe_1h", "grave_hatchet", false, {})
	for region in regions:
		_game._reset_training_combat()
		var magus := EnemyCatalog.instantiate(57)
		var affixes: Array[String] = []
		_game._prepare_training_enemy(magus, 1, "normal", affixes, IMPACT_FIXTURE_POINT, -1)
		magus.set_physics_process(false)
		await _physics_ticks(2)
		var model := magus.get_node("Model") as Node3D
		var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
		var profile: EnemyRagdollProfile = magus.ragdoll_profile
		var specification: EnemyRagdollBody
		var removed_bodies: Array[StringName] = []
		for body in profile.bodies:
			if body.bone == region:
				specification = body
				removed_bodies.append(body.bone)
			elif removed_bodies.has(body.parent_bone):
				removed_bodies.append(body.bone)
		if not _check(specification != null and skeleton != null and skeleton.find_bone(region) >= 0,
				"The Magus has an authored dismemberment target for %s" % region):
			continue
		var point := EnemyRagdoll.authored_body_pose(skeleton, specification).origin
		magus.health = 8.0
		magus.take_damage(8.0, "physical", _game.player, point, Vector3.FORWARD, contact)
		await _physics_ticks(2)
		var component := model.get_node_or_null("NativeDismemberment")
		var detached: Array = component.get_all_dismembered_limbs() if component != null else []
		var severed: Array = model.get_meta(&"engore_severed_bones", [])
		_check(severed.size() == 1 and severed[0] == region and detached.size() == 1
			and detached[0].get_bone_name() == region and detached[0].get_parent() == _game._training_actors
			and not detached[0].freeze and not detached[0].get_meshes().is_empty(),
			"An exact edged kill releases only Magus region %s through Engore (released %s)" % [region, severed])
		var remaining_bodies: Array[StringName] = []
		for body in model.find_children("Body_*", "RigidBody3D", true, false):
			remaining_bodies.append(body.get_meta(&"ragdoll_bone", &""))
		var expected_bodies: Array[StringName] = []
		var matches_branch := detached.size() == 1
		for body in profile.bodies:
			var removed := removed_bodies.has(body.bone)
			if not removed:
				expected_bodies.append(body.bone)
			if matches_branch:
				var native_limb: Node = component.get_dismembered_limb_by_name(body.bone)
				matches_branch = native_limb == (detached[0] if removed else null)
		_check(matches_branch, "The detached %s owns exactly its authored limb branch in Engore" % region)
		remaining_bodies.sort()
		expected_bodies.sort()
		_check(remaining_bodies == expected_bodies,
			"After severing %s, the corpse keeps exactly the unaffected ragdoll bodies" % region)


func _test_magus_contact_without_anatomy() -> void:
	_game._reset_training_combat()
	var magus := EnemyCatalog.instantiate(57)
	var affixes: Array[String] = []
	_game._prepare_training_enemy(magus, 1, "normal", affixes, IMPACT_FIXTURE_POINT, -1)
	magus.set_physics_process(false)
	await _physics_ticks(2)
	var model := magus.get_node("Model") as Node3D
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var forearm: EnemyRagdollBody
	for body: EnemyRagdollBody in magus.ragdoll_profile.bodies:
		if body.bone == &"forearm_stretch.l":
			forearm = body
			break
	if not _check(forearm != null and skeleton != null, "The Magus provides an anatomical forearm cut target"):
		return
	var point := EnemyRagdoll.authored_body_pose(skeleton, forearm).origin
	var queries: Array[bool] = []
	var contact := WeaponRoles.contact("axe_1h", "grave_hatchet", false, {})
	contact.player_melee_contact = true
	contact.anatomy_query = func(_sampler: RefCounted) -> Dictionary:
		queries.append(true)
		return {}
	magus.health = 8.0
	var hit: Dictionary = magus.take_hit({"physical": 8.0}, _game.player, point, Vector3.FORWARD, contact)
	var lethal := hit.get("lethal_hit") as LethalHitResult
	_check(queries.size() == 1 and hit.dealt == 8.0 and magus.health == 0.0
		and lethal != null and lethal.kind == LethalHitResult.Kind.ORDINARY,
		"A lethal capsule hit without a swept anatomical witness keeps the damage and resolves an ordinary kill")
	await _physics_ticks(2)
	_check(not model.has_meta(&"engore_severed_bones") and model.get_node_or_null("NativeDismemberment") == null
		and _game._training_actors.get_node_or_null("ContactGore") != null,
		"With no swept witness, the coarse forearm contact still produces blood and no native cut")
	_check(not contact.has("anatomy_missed") and not contact.has("hit_bone"),
		"Anatomy results never modify the caller's contact data")


func _enlarge_body(enemy: CharacterBody3D, model: Node3D) -> void:
	var shape := enemy.get_node("BodyCollision").shape as CapsuleShape3D
	shape.radius *= 1.7
	shape.height *= 1.7
	model.scale *= 1.7


func _floor_decal(floor: Node3D) -> Node:
	for pool in floor.find_children("*", "BloodPool", true, false):
		if pool.global_basis.y.y > 0.9 and pool.decal_size.x > 0.0:
			return pool
	return null


func _test_bend_target(mesh: MeshInstance3D, skeleton: Skeleton3D) -> void:
	for forearm: StringName in [&"ArmLeftBend", &"ArmRightBend"]:
		var joint := skeleton.find_bone(forearm)
		if not _check(joint >= 0, "The legacy rig has a weighted %s forearm" % forearm):
			continue
		var upper_arm := skeleton.get_bone_parent(joint)
		var position := skeleton.to_global(skeleton.get_bone_global_pose(joint).origin)
		var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(upper_arm).origin)
		var contact := position + shoulder.direction_to(position) * 0.04
		_check(Dismemberment._closest_weighted_limb(mesh, skeleton, contact) == forearm,
			"A hit distal to the bend selects the %s forearm" % forearm)


func _test_brutal_kill_hit_stop() -> void:
	_game._reset_training_combat()
	var player: CharacterBody3D = _game.player
	player.place_at(Vector3(0, 0.08, 5))
	var previous_equipment: Dictionary = player._equipment
	var tuning := HitStopTuning
	var previous_profiles: Dictionary[String, WeaponHitStopProfile] = tuning.profiles.duplicate()
	var mace := WeaponHitStopProfile.new()
	mace.light_hit_seconds = 0.22
	mace.light_kill_seconds = 0.32
	mace.charged_kill_seconds = 0.35
	mace.brutal_kill_seconds = 0.16
	var axe := mace.duplicate() as WeaponHitStopProfile
	axe.light_kill_seconds = 0.29
	axe.brutal_kill_seconds = 0.20
	HitStopTuning.set_profile("mace_1h", mace)
	HitStopTuning.set_profile("axe_1h", axe)
	var stops: Array[float] = []
	var record_stop := func(seconds: float) -> void: stops.append(seconds)
	player.weapon_hit_stop_requested.connect(record_stop)
	var expected := LethalHitResult.Kind
	var cases := [
		["mace_1h", false, &"Spine", 100.0, -1, 0.22],
		["mace_1h", false, &"Spine", 1.0, expected.ORDINARY, 0.32],
		["mace_1h", false, &"Head", 1.0, expected.HEAD_BURST, 0.16],
		["mace_1h", true, &"Head", 1.0, expected.HEAD_BURST, 0.16],
		["axe_1h", false, &"Head", 1.0, expected.SEVERANCE, 0.20],
		["axe_1h", false, &"Spine", 1.0, expected.ORDINARY, 0.29],
	]
	for index in cases.size():
		var sample: Array = cases[index]
		var victim := _make_target(Vector3(1.7 * (index - 2), 0.08, 2.0))
		victim.health = sample[3]
		stops.clear()
		_hit_stop_test_contact(player, victim, sample[0], sample[1], sample[2])
		var lethal := victim._lethal_hit as LethalHitResult
		var pending: bool = (sample[0] == "axe_1h" or sample[2] == &"Head") and lethal != null
		var correct_before := stops.is_empty() and (not pending or lethal.kind == LethalHitResult.Kind.PENDING)
		await process_frame
		await process_frame
		var resolved_kind := int(lethal.kind) if lethal != null else -1
		_check(correct_before and resolved_kind == sample[4] and stops == [float(sample[5])]
			and _game._weapon_hit_stop._owns_pause,
			"Weapon Hit stop case %d requests its single duration and pauses on the resolved outcome (%s, kind %s)"
			% [index + 1, stops, resolved_kind])
		_game._weapon_hit_stop.cancel()
		await _physics_ticks(1)
	var survivor := _make_target(Vector3(-2, 0.08, 3.4))
	var brutal := _make_target(Vector3(2, 0.08, 3.4))
	survivor.health = 100.0
	brutal.health = 1.0
	stops.clear()
	_hit_stop_test_contact(player, survivor, "mace_1h", false, &"Spine")
	_hit_stop_test_contact(player, brutal, "mace_1h", false, &"Head")
	await process_frame
	await process_frame
	_check(brutal._lethal_hit != null and brutal._lethal_hit.is_brutal() and stops == [0.22],
		"A mixed contact frame waits for the Brutal Kill and emits only the longest selected duration")
	_game._weapon_hit_stop.cancel()
	stops.clear()
	mace.brutal_kill_seconds = 0.0
	var silent := _make_target(Vector3(0, 0.08, 3.4))
	silent.health = 1.0
	_hit_stop_test_contact(player, silent, "mace_1h", false, &"Head")
	await process_frame
	await process_frame
	_check(silent._lethal_hit != null and silent._lethal_hit.is_brutal() and stops.is_empty() and not paused,
		"Zero disables a confirmed Brutal Kill stop even when an ordinary kill would pause")
	_game._weapon_hit_stop.cancel()
	player.weapon_hit_stop_requested.disconnect(record_stop)
	tuning.profiles = previous_profiles
	player.update_equipment(previous_equipment)


func _hit_stop_test_contact(player: CharacterBody3D, victim: CharacterBody3D, family: String,
		heavy: bool, hit_bone: StringName) -> void:
	var edged := family == "axe_1h"
	player.update_equipment({"main_hand": {"type": family,
		"base_id": "grave_hatchet" if edged else "pilgrim_cudgel", "stats": {}}})
	player.stats.merge({"damage_min": 24.0, "damage_max": 24.0, "crit_chance": 0.0}, true)
	player._strike_animation = player._weapon.attack_clip_name(heavy, 1)
	var ability := player._weapon_attack_ability(heavy).duplicate() as AbilityDefinition
	var impact := LethalImpactProfile.new()
	impact.severance_enabled = edged
	ability.lethal_impact = impact
	var skeleton := victim.find_child("Skeleton3D", true, false) as Skeleton3D
	var point := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(hit_bone)).origin)
	var contacts: Array[Dictionary] = [{"target": victim, "point": point, "direction": Vector3.RIGHT}]
	if edged:
		contacts[0].anatomy_query = func(_anatomy: RefCounted) -> Dictionary:
			return {"bone": hit_bone, "point": point}
	elif hit_bone == &"Head":
		contacts[0].head_trace = point
	player._resolve_attack(heavy, ability.combat_details(), null, contacts, {"count": 0})


func _test_floaters() -> void:
	_game._reset_training_combat()
	var player: CharacterBody3D = _game.player
	player.place_at(Vector3(0, 0.08, 5))
	player.restore_full()
	player.update_equipment({"main_hand": {"type": "mace_1h", "base_id": "pilgrim_cudgel", "stats": {}}})
	player.stats.merge({"damage_min": 2.0, "damage_max": 2.0, "fire_damage": 1.0,
		"crit_chance": 0.0, "dodge_chance": 0.0}, true)
	var normal_target := _make_target(Vector3(-0.76, 0.08, 2.1))
	var crit_target := _make_target(Vector3(0.80, 0.08, 2.08))
	normal_target.max_health = 50.0
	normal_target.health = 50.0
	await _physics_ticks(2)
	var normal_point: Vector3 = normal_target.aim_point() + Vector3.UP * 0.18
	var normal_contacts: Array[Dictionary] = [{"target": normal_target, "point": normal_point,
		"direction": Vector3.FORWARD}]
	player._resolve_attack(false, {}, null, normal_contacts, {"count": 0})
	var labels := get_nodes_in_group(CombatFloaters.FLOAT_GROUP)
	if not _check(labels.size() == 1, "Mixed physical and fire damage show as one floating number"):
		return
	var normal := labels[0] as Label3D
	_check(normal.text == "3" and normal.modulate == Color.WHITE
		and normal.global_position.distance_to(normal_point) < 0.36,
		"The white number starts at the actual world impact")
	var rng := RandomNumberGenerator.new()
	var critical_seed := 0
	for trial_seed in range(100):
		rng.seed = trial_seed
		if rng.randf() < 0.75:
			critical_seed = trial_seed
			break
	player._rng.seed = critical_seed
	player.stats.crit_chance = 75.0
	crit_target.health = 1.0
	var critical_contacts: Array[Dictionary] = [{"target": crit_target,
		"point": crit_target.aim_point() + Vector3.UP * 0.18, "direction": Vector3.FORWARD}]
	player._resolve_attack(false, {}, null, critical_contacts, {"count": 0})
	labels = get_nodes_in_group(CombatFloaters.FLOAT_GROUP)
	if not _check(labels.size() == 2, "A critical hit adds one separate floater"):
		return
	var critical := labels[1] as Label3D
	_check(crit_target.health == 0.0 and critical.text == "6" and critical.font_size == normal.font_size
		and critical.modulate.b < normal.modulate.b,
		"A lethal mixed crit shows its full damage, even when the target only had one Life")
	var critical_event: Dictionary = _game._combat_events.back()
	_check(is_equal_approx(float(critical_event.amount), 6.0)
		and String(critical_event.detail).contains("1 Life lost"),
		"The log reports the full mitigated hit and records the smaller Life loss")
	var starting_critical_position := critical.global_position
	normal_target.receive_combat_effect(Bleed, 5.0, 1.0, player, {})
	normal_target._update_statuses(0.2)
	normal_target._update_statuses(0.2)
	_check(get_nodes_in_group(CombatFloaters.FLOAT_GROUP).size() == 3,
		"Sub-point ticks accumulate without showing fractional damage")
	_check(normal_target.health == 47.0, "Sub-point ticks carry forward before changing enemy Life")
	normal_target._update_statuses(0.2)
	labels = get_nodes_in_group(CombatFloaters.FLOAT_GROUP)
	_check(labels.size() == 4 and labels[2].text == "Bleeding" and labels[3].text == "1"
		and labels[3].font_size < normal.font_size and normal_target.health == 46.0,
		"The first whole Bleed tick applies one damage and floats in smaller text")
	player.receive_enemy_hit(1.0, "physical", "", normal_target)
	_check(get_nodes_in_group(CombatFloaters.FLOAT_GROUP).size() == labels.size(),
		"Enemy hits never produce damage numbers")
	player._present_melee_terrain(false, MeleeSweep.new("sword_1h", false, player.get_rid(),
		player.get_aim_transform()), Vector3.INF)
	_check(get_nodes_in_group(CombatFloaters.FLOAT_GROUP).size() == labels.size(),
		"An empty melee swing creates no combat text")
	_check(critical.scale == Vector3.ONE * 3.0 and critical.modulate.a == 1.0,
		"The critical number appears instantly at three times regular size and full opacity")
	await _capture("crit_impact")
	await _physics_ticks(7)
	_check(is_instance_valid(critical) and critical.scale.x > 1.15 and critical.scale.x < 2.9
		and is_equal_approx(critical.scale.x, critical.scale.y) and critical.modulate.a == 1.0
		and critical.global_position.is_equal_approx(starting_critical_position),
		"The critical number shrinks immediately after the impact snap while staying anchored")
	await _physics_ticks(22)
	_check(critical.global_position.is_equal_approx(starting_critical_position) and critical.modulate.a == 1.0
		and is_equal_approx(critical.scale.x, 1.0), "The critical number settles and stays readable at impact")
	await _capture("crit_hold")
	await _physics_ticks(27)
	_check(is_instance_valid(critical) and critical.global_position.is_equal_approx(starting_critical_position)
		and is_equal_approx(critical.scale.x, 1.0) and critical.modulate.a > 0.0 and critical.modulate.a < 0.8,
		"The critical number fades at the same position and size after its hold")
	await _capture("crit_release")
	await _physics_ticks(25)
	_check(get_nodes_in_group(CombatFloaters.FLOAT_GROUP).is_empty(),
		"Numbers and combat outcomes disappear after their animation")
	player.stats.merge({"damage_min": 1.0, "damage_max": 1.0, "fire_damage": 0.0}, true)
	player._rng.seed = critical_seed
	var before_low_crit: float = normal_target.health
	player._resolve_attack(false, {}, null, normal_contacts, {"count": 0})
	labels = get_nodes_in_group(CombatFloaters.FLOAT_GROUP)
	_check(labels.size() == 1 and labels[0].text == "2" and before_low_crit - normal_target.health == 2.0,
		"A one-damage roll crits for two against an unarmoured peer")
	var before_glancing: float = normal_target.health
	var glancing: Dictionary = normal_target.take_hit({"physical": 0.04}, player)
	player.report_enemy_hit(normal_target, normal_point, glancing, {"name": "Test hit", "description": ""})
	labels = get_nodes_in_group(CombatFloaters.FLOAT_GROUP)
	_check(labels.size() == 2 and labels[1].text == "Glancing" and normal_target.health == before_glancing,
		"Actual enemy contact below the rounding threshold shows Glancing and deals zero damage")
	var mixed: Dictionary = normal_target.take_hit({"physical": 0.4, "fire": 0.4}, player)
	_check(mixed.amount == 1 and mixed.dealt == 1.0 and normal_target.health == before_glancing - 1.0,
		"Two damage types are summed before rounding once and deducting Life")
	var equipped := {"main_hand": {"type": "sword_1h", "stats": {"crit_multiplier": 20.0}}}
	var totals := Items.player_stats(equipped)
	player.stats.merge({"damage_min": 3.0, "damage_max": 3.0, "crit_multiplier": totals.crit_multiplier}, true)
	player._rng.seed = critical_seed
	var before_bonus_crit: float = normal_target.health
	player._resolve_attack(false, {}, null, normal_contacts, {"count": 0})
	_check(totals.crit_multiplier == 220.0 and before_bonus_crit - normal_target.health == 7.0,
		"A +20% Critical Damage affix adds 20 points to the multiplier and rounds 6.6 damage to seven")


func _make_target(point: Vector3) -> CharacterBody3D:
	var thrall := CombatActor.new_actor()
	CombatRig.attach(thrall.get_node("Model"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 10235
	thrall.setup(_game.player, 1, "normal", rng)
	thrall.position = point
	_game._training_actors.add_child(thrall)
	thrall.set_physics_process(false)
	return thrall


func _physics_ticks(ticks: int) -> void:
	for _tick in ticks:
		await physics_frame


func _capture(filename: String) -> void:
	if _capture_directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := _capture_directory.path_join(filename + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, "Captured " + filename)


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", description)
	return condition
