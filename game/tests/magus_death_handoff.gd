extends SceneTree
## Exercise the same articulated corpse through distinct lethal combat entry points.

const Game := preload("res://scenes/game/main.tscn")
const Magus := preload("res://scenes/enemies/boneworn/magus/boneworn_magus_enemy.gd")
const EnemyCatalog := preload("res://script/catalogs/enemy_catalog.gd")
const CardCatalog := preload("res://script/catalogs/card_catalog.gd")
const CardCast := preload("res://scenes/items/cards/effects/card_cast.gd")
const ImpactSequence := preload("res://script/combat/ability_impact_sequence.gd")
const Burning := preload("res://shared/combat/effects/burning.tres")
const Stunned := preload("res://shared/combat/effects/stunned.tres")
const FireDamage := preload("res://shared/combat/effects/fire_damage.tres")
const WeaponRoles := preload("res://shared/equipment/combat/weapon_roles.gd")
const HitStopTuning := preload("res://shared/catalogs/combat/weapon_hit_stop.tres")
const Drain := preload("res://scenes/enemies/boneworn/magus/life_drain.tres")
const DrainBinding := preload("res://scenes/enemies/boneworn/magus/life_drain_binding.tres")
const OPEN := Vector3(0, 0.08, -3.0)
const PILLAR := Vector3(-5.27, 0.06, 0.61)

var _game: Node3D
var _checks := 0
var _failures := 0
var _capture_directory := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_directory = argument.trim_prefix("--capture-dir=")
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	_game.save_enabled = false
	_game.save_directory = "user://test_runs/magus_death_%d" % OS.get_process_id()
	_game.preferences_path = _game.save_directory.path_join("settings.cfg")
	root.add_child(_game)
	_game._create_character(0, "Magus Death Fixture")
	_game._enter_training_ground()
	await _ticks(4)
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Scripted play leaves the OS mouse free")
	var tuning := HitStopTuning
	var prior_profiles: Dictionary[String, WeaponHitStopProfile] = tuning.profiles.duplicate()
	var flail_stop := WeaponHitStopProfile.new()
	flail_stop.brutal_kill_seconds = 0.15
	HitStopTuning.set_profile("flail_1h", flail_stop)
	for phase: StringName in [&"Idle", &"Stagger", &"Stunned"]:
		var magus := await _spawn(PILLAR)
		await _pose(magus, phase)
		var label := "head_burst_%s" % phase.to_lower()
		var count := _watch_death(magus)
		_head_burst(magus)
		await process_frame
		await process_frame
		_check(paused and _game._weapon_hit_stop._owns_pause, "%s starts the flail's Brutal Kill stop" % label)
		var deadline := Time.get_ticks_msec() + 2000
		while paused and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(not paused, "%s hit stop expires naturally" % label)
		if paused:
			_game._weapon_hit_stop.cancel()
		await _observe(magus, count, label, LethalHitResult.Kind.HEAD_BURST, 14)
	tuning.profiles = prior_profiles

	for region: StringName in [&"thigh_stretch.l", &"leg_stretch.r"]:
		var magus := await _spawn(PILLAR)
		var count := _watch_death(magus)
		var body_spec: EnemyRagdollBody
		var removed: Array[StringName] = []
		for body in magus.ragdoll_profile.bodies:
			if body.bone == region:
				body_spec = body
			if body.bone == region or body.parent_bone in removed:
				removed.append(body.bone)
		var point := EnemyRagdoll.authored_body_pose(_skeleton(magus), body_spec).origin
		var contact := WeaponRoles.contact("axe_1h", "grave_hatchet", false, {})
		magus.take_damage(8.0, "physical", _game.player, point, Vector3.LEFT, contact)
		await _observe(magus, count, "cut_%s" % region, LethalHitResult.Kind.SEVERANCE, 15 - removed.size())
		var gore := magus.find_child("NativeDismemberment", true, false)
		var limbs: Array = gore.get_all_dismembered_limbs() if gore != null else []
		_check(limbs.size() == 1 and not limbs[0].freeze and limbs[0].get_parent() == _game._training_actors,
			"%s stays independent of the articulated corpse" % region)

	for kind: String in ["projectile", "area_burst", "delayed_hazard", "burning",
			"cinder_circle", "hollow_thunder", "selected_card", "oathbound_three"]:
		var magus := await _spawn(OPEN)
		var count := _watch_death(magus)
		magus.health = 1.0
		_deliver_damage(magus, kind)
		await _observe(magus, count, kind, LethalHitResult.Kind.ORDINARY, 15)

	await _check_reentrant_cast_death()
	await _check_death_while_starting_stun()
	_game.free()
	await process_frame
	print("Magus death handoff: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _spawn(point: Vector3, beam_only := false) -> Magus:
	_game._reset_training_combat()
	_game._training_rng.seed = 483
	_game.player.place_at(point + Vector3.BACK * (5.2 if beam_only else 3.0))
	_game.player.restore_full()
	var magus := EnemyCatalog.instantiate(57) as Magus
	if beam_only:
		var binding := DrainBinding.duplicate() as EnemyAbilityBinding
		binding.available_rarities = EnemyAbilityBinding.ALL_RARITIES
		magus.ability_bindings = [binding]
		magus.ability_loadout = [Drain]
	var no_affixes: Array[String] = []
	_game._prepare_training_enemy(magus, 1, "normal", no_affixes, point, -1)
	magus.set_physics_process(beam_only)
	await _ticks(3)
	magus.health = 8.0
	return magus


func _pose(magus: Magus, phase: StringName) -> void:
	var player := _animation(magus)
	if phase != &"Idle":
		magus.receive_stun_impact(magus.stun_threshold + 1.0, _game.player)
		player.advance(player.get_animation(&"Stagger").length if phase == &"Stunned" else 0.32)
	await _ticks(1)
	_check(player.current_animation == phase, "Brutal kill starts in %s" % phase)


func _head_burst(magus: Magus) -> void:
	var player: CharacterBody3D = _game.player
	player.update_equipment({"main_hand": {"type": "flail_1h", "base_id": "penitent_flail", "stats": {}}})
	player.stats.merge({"damage_min": 24.0, "damage_max": 24.0, "crit_chance": 0.0}, true)
	player._strike_animation = player._weapon.attack_clip_name(false, 1)
	var ability := player._weapon_attack_ability(false).duplicate() as AbilityDefinition
	ability.lethal_impact = LethalImpactProfile.new()
	var point: Vector3 = magus.head_contact_zones()[0].center
	var contacts: Array[Dictionary] = [{"target": magus, "point": point,
		"direction": Vector3.LEFT, "head_trace": point, "head_trace_bone": &"head.x"}]
	player._resolve_attack(false, ability.combat_details(), null, contacts, {"count": 0})


func _deliver_damage(magus: Magus, kind: String) -> void:
	var player: CharacterBody3D = _game.player
	match kind:
		"projectile":
			var spell := AbilityDefinition.new()
			spell.id = &"fixture_projectile"
			spell.display_name = "Fixture Projectile"
			spell.delivery = AbilityDelivery.new()
			spell.delivery.kind = AbilityDelivery.Kind.PROJECTILE
			var effect := EffectApplication.new()
			effect.effect = FireDamage
			effect.magnitude = 20.0
			spell.effect_applications = [effect]
			var direction: Vector3 = player.get_aim_transform().origin.direction_to(magus.aim_point())
			player.place_at(player.global_position, atan2(-direction.x, -direction.z), asin(direction.y))
			player._release_authored_projectile(spell, spell.combat_details(), {"speed": 15.0, "reach": 12.0}, 1.0)
		"area_burst", "delayed_hazard":
			var spell := AbilityDefinition.new()
			spell.id = &"fixture_impact"
			spell.display_name = "Fixture Impact"
			spell.lethal_impact = LethalImpactProfile.new()
			spell.lethal_impact.launch_speed = 6.5
			var action := AbilityImpactAction.new()
			action.radius = 1.5
			action.kind = AbilityImpactAction.Kind.DELAYED_HAZARD if kind == "delayed_hazard" else AbilityImpactAction.Kind.AREA_BURST
			action.warning_seconds = 0.15
			action.hazard_duration = 0.7
			action.tick_interval = 0.15
			var actions: Array[AbilityImpactAction] = [action]
			var point := magus.global_position + Vector3(0.0, 0.55, 0.35)
			ImpactSequence.fire(actions, _game._training_actors, point, player, null, null, 20.0, "fire", spell.combat_details())
		"burning":
			magus.set_physics_process(true)
			magus.receive_combat_effect(Burning, 2.0, 40.0, player, {})
		"selected_card":
			var card := CardCatalog.record("cinder_circle").duplicate(true) as CardDefinition
			card.effect_applications[0].area = 0.0
			CardCast.play(card, player, _game._training_actors, magus)
		_:
			_game._queued_card = kind


func _check_reentrant_cast_death() -> void:
	var magus := await _spawn(OPEN, true)
	var count := _watch_death(magus)
	for tick in 330:
		if is_instance_valid(magus._beam_visual):
			break
		await _ticks(1)
	if not _check(is_instance_valid(magus._beam_visual) and _animation(magus).current_animation == &"Life Drain Channel",
			"The reentrancy fixture starts an actual Life Drain channel"):
		return
	var attempts := []
	magus.combat_event.connect(func(event: Dictionary) -> void:
		if event.kind == &"cast_cancel" and event.detail == "Defeated":
			attempts.append(magus.receive_stun_impact(magus.stun_threshold + 1.0, _game.player))
			attempts.append(magus.receive_combat_effect(Stunned, 1.0, 1.0, _game.player, {}))
			attempts.append(magus.take_damage(50.0, "fire", _game.player)))
	magus.take_damage(40.0, "fire", _game.player)
	_check(attempts == [false, false, 0.0], "Synchronous cast-cancel listeners cannot stun or defeat a dying Magus again")
	_check(not is_instance_valid(magus._beam_visual), "Death stops the active Life Drain channel")
	# Deliver the stale notification after death as though an already queued animation callback had arrived.
	magus._on_animation_finished(&"Stagger")
	await _observe(magus, count, "stun_death_callback", LethalHitResult.Kind.ORDINARY, 15)


func _check_death_while_starting_stun() -> void:
	var magus := await _spawn(OPEN)
	var count := _watch_death(magus)
	var started := []
	_animation(magus).animation_started.connect(func(clip: StringName) -> void:
		if clip == &"Stagger":
			started.append(clip)
			magus.take_damage(40.0, "fire", _game.player))
	var accepted := magus.receive_stun_impact(magus.stun_threshold + 1.0, _game.player)
	_check(started == [&"Stagger"] and not accepted and magus._stun_intro_event.is_empty(),
		"A lethal callback during Stagger startup cannot leave a pending stun")
	await _observe(magus, count, "death_in_stagger_start", LethalHitResult.Kind.ORDINARY, 15)


func _watch_death(magus: Magus) -> Array:
	var deaths := []
	magus.died.connect(func(actor: CharacterBody3D) -> void: deaths.append(actor))
	return deaths


func _observe(magus: Magus, deaths: Array, label: String, kind: LethalHitResult.Kind, body_count: int) -> void:
	for step in 300:
		if not deaths.is_empty():
			break
		await _ticks(1)
	await process_frame
	var simulation := _skeleton(magus).get_node_or_null("DeathRagdoll") as EnemyRagdoll.ProfileSimulation
	if not _check(deaths == [magus] and magus._lethal_hit != null and magus._lethal_hit.kind == kind
			and simulation != null and simulation.joints.size() == body_count - 1, "%s creates exactly one expected articulated corpse" % label):
		return
	if label in ["area_burst", "delayed_hazard"]:
		_check(simulation.root_body.linear_velocity.dot(Vector3.FORWARD) > 2.0,
			"%s carries the authored ability's lethal impulse" % label)
	var first := PackedVector3Array()
	var motion := [0.0, 0.0]
	var skeleton := _skeleton(magus)
	simulation.modification_processed.connect(func() -> void:
		var pelvis := skeleton.get_bone_global_pose(skeleton.find_bone(&"root.x"))
		for i in simulation.joints.size():
			var joint := simulation.joints[i]
			var bone := skeleton.find_bone(joint.child.get_meta(&"ragdoll_bone"))
			var local := pelvis.affine_inverse() * skeleton.get_bone_global_pose(bone).origin
			if first.size() == i:
				first.append(local)
			motion[0] = maxf(motion[0], local.distance_to(first[i]))
		motion[1] = maxf(motion[1], simulation._max_anchor_error()))
	var start := simulation.root_body.global_position
	for tick in 104:
		await _ticks(1)
		if label == "head_burst_stunned" and tick in [3, 12, 27, 103]:
			await _capture(magus, "%s_%03d" % [label, tick])
	var nodes := simulation.find_children("Joint_*", "Joint3D", false, false)
	_check(nodes.size() == body_count - 1 and simulation.active and not simulation.root_body.freeze
		and simulation.joints.all(func(joint: EnemyRagdoll.ProfileJoint) -> bool: return not joint.child.freeze)
		and motion[0] > 0.05 and motion[1] < EnemyRagdoll.MAX_ANCHOR_SEPARATION
		and simulation.root_body.global_position.distance_to(start) > 0.10,
		"%s keeps a linked, moving skeleton (limb %.3f m, anchors %.3f m)" % [label, motion[0], motion[1]])
	_check(not _animation(magus).active and not magus.is_stunned() and magus._stun_intro_event.is_empty()
		and not magus.receive_stun_impact(magus.stun_threshold + 1.0, _game.player)
		and magus.find_children("CorpseLifetime", "Timer", false, false).size() == 1,
		"%s cannot restart stun or the live pose after handoff" % label)


func _capture(magus: Magus, name: String) -> void:
	if _capture_directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	var camera := Camera3D.new()
	camera.fov = 49.0
	_game.training_ground.add_child(camera)
	var point := magus.global_position
	camera.global_position = point + Vector3(2.4, 1.35, 2.4)
	camera.look_at(point + Vector3.UP * 0.67)
	var fill := OmniLight3D.new()
	fill.omni_range = 6.0
	fill.light_energy = 5.0
	fill.position = Vector3(0, 0.55, 0)
	camera.add_child(fill)
	camera.make_current()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image != null and image.save_png(_capture_directory.path_join(name + ".png")) == OK, "Captured %s" % name)
	camera.queue_free()


func _animation(magus: Magus) -> AnimationPlayer:
	return magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer


func _skeleton(magus: Magus) -> Skeleton3D:
	return magus.find_child("Skeleton3D", true, false) as Skeleton3D


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		print("PASS ", message)
	else:
		_failures += 1
		push_error(message)
	return condition
