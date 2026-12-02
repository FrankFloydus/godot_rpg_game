extends SceneTree
## Exercises the authored Life Drain through the Training Ground encounter driver.

const Game := preload("res://scenes/game/main.tscn")
const Catalog := preload("res://script/catalogs/enemy_catalog.gd")
const Enemy := preload("res://shared/combat/enemies/enemy.gd")
const Items := preload("res://script/items/items.gd")
const Drain := preload("res://scenes/enemies/boneworn/magus/life_drain.tres")
const DrainBinding := preload("res://scenes/enemies/boneworn/magus/life_drain_binding.tres")
const DrainVisual := preload("res://scenes/enemies/boneworn/magus/necrotic_beam_visual.gd")
const StaminaRules := preload("res://shared/catalogs/combat/stamina_rules.tres")
const DRAIN_ID := &"boneworn_magus_life_drain"
const REGRESSION_DURATION := 6.0
const REGRESSION_INTERVAL := 1.0

var _game: Node3D
var _checks := 0
var _failures := 0
var _capture_directory := ""
var _reference_only := false


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_directory = argument.trim_prefix("--capture-dir=")
		elif argument == "--beam-reference-only":
			_reference_only = true
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	_game.save_enabled = false
	_game.save_directory = "user://test_runs/magus_drain_%d" % OS.get_process_id()
	_game.preferences_path = _game.save_directory.path_join("settings.cfg")
	root.add_child(_game)
	_game._training_rng.seed = 483
	_game.title_screen.training_requested.emit()
	await _ticks(12)
	for actor in _game._training_actors.get_children():
		if actor is Enemy:
			actor.queue_free()
	await _ticks(2)
	_check(Drain.validation_error().is_empty(), "The authored ability, delivery and beam scene pass typed validation")
	if _reference_only:
		await _check_reference_view()
	else:
		await _check_channel()
		await _check_cover_break()
		await _check_normal_rotation()
		await _check_shield_guard()
		await _check_raised_maul()
		await _check_unblockable_channel()
	_game.queue_free()
	await _ticks(2)
	print("Magus Life Drain: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _regression_drain() -> AbilityDefinition:
	var ability := Drain.duplicate() as AbilityDefinition
	ability.delivery = Drain.delivery.duplicate() as AbilityDelivery
	ability.delivery.beam_duration = REGRESSION_DURATION
	ability.delivery.beam_tick_interval = REGRESSION_INTERVAL
	return ability


func _spawn_magus(beam_only := true, beam: AbilityDefinition = null) -> Enemy:
	if beam == null:
		beam = _regression_drain()
	var player: CharacterBody3D = _game.player
	var lane_z := -2.5 if beam_only else 0.0
	# Leave room for both bolts' knockback inside Life Drain's shorter start range.
	var starting_distance := 5.2 if beam_only else 3.4
	player.place_at(Vector3(0, 0.03, lane_z + starting_distance))
	player.rotation.y = 0.0
	player.restore_full()
	var magus := Catalog.instantiate(57) as Enemy
	var drain_index := magus.ability_loadout.find(Drain)
	_check(drain_index >= 0, "Life Drain belongs to the live Magus roster")
	# Hold combat stats constant while allowing the actor's authored rarity to be tuned independently.
	var binding := DrainBinding.duplicate() as EnemyAbilityBinding
	binding.ability = beam
	binding.available_rarities = EnemyAbilityBinding.ALL_RARITIES
	var bindings: Array[EnemyAbilityBinding] = magus.ability_bindings.duplicate()
	for index in bindings.size():
		if bindings[index] == DrainBinding:
			bindings[index] = binding
	magus.ability_bindings = bindings
	if beam_only:
		magus.ability_loadout = [beam]
	elif drain_index >= 0:
		var loadout := magus.ability_loadout.duplicate()
		loadout[drain_index] = beam
		magus.ability_loadout = loadout
	var affixes: Array[String] = []
	_game._prepare_training_enemy(magus, 1, "normal", affixes, Vector3(0, 0.06, lane_z), -1)
	return magus


func _check_channel() -> void:
	var magus := _spawn_magus()
	var player: CharacterBody3D = _game.player
	var indicator := player.get_node("CameraFeedback/DamageIndicator") as DamageIndicator
	var animation := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
	var cast_events: Array[Dictionary] = []
	magus.combat_event.connect(cast_events.append)
	magus.health = maxf(1.0, magus.max_health - 20.0)
	var initial_health := magus.health
	var original_life: float = player.life
	# Ward absorbs the first pulse and is excluded from returned Life.
	player.stats.ward = 3.0
	player.stats.life_regen = 0.0
	player.stats.poison_resist = 0.0
	player.ward = 3.0
	var windup := false
	var captured_windup := false
	for tick in ceili(5.5 * Engine.physics_ticks_per_second):
		await _ticks(1)
		if is_instance_valid(magus._windup_presentation) and animation.current_animation == &"Life Drain Windup":
			windup = magus._windup_presentation.find_child("LifeDrainHandGlow", false, false) != null
			if windup and not captured_windup and animation.current_animation_position > 0.65:
				await _capture("life-drain-windup.png")
				captured_windup = true
		if is_instance_valid(magus._beam_visual):
			break
	_check(windup and cast_events.size() > 0 and cast_events[0].ability_id == DRAIN_ID,
		"The director starts a real cast and the warm-up presents the animated palm glow")
	if _check(is_instance_valid(magus._beam_visual) and animation.current_animation == &"Life Drain Channel",
			"The release creates a target beam and enters the authored channel loop"):
		var beam := magus._beam_visual
		var pulses: Array[float] = []
		beam.drain_pulsed.connect(func() -> void: pulses.append(magus._beam_elapsed))
		var drain_visual := beam as DrainVisual
		var shaft := beam.get_node("Shaft") as GPUParticles3D
		var receiver_smoke := beam.get_node("Impact/ReceiverSmoke") as GPUParticles3D
		var shaft_process := shaft.process_material as ShaderMaterial
		var launch_length := float(shaft_process.get_shader_parameter(&"segment_length"))
		_check(launch_length < 0.10 and not receiver_smoke.is_visible_in_tree(),
			"Life Drain starts at the palm and delays the receiver impact until arrival")
		await _ticks(ceili(drain_visual.extension_seconds * Engine.physics_ticks_per_second) + 1)
		var beam_length := float(shaft_process.get_shader_parameter(&"segment_length"))
		_check(beam_length > launch_length + 1.0 and receiver_smoke.is_visible_in_tree(),
			"Life Drain extends into the foreground and reveals the contact on arrival")
		_check(_uses_gpu_particle_geometry(beam), "The beam and receiver impact contain only GPU particle geometry")
		_check_visual_tuning(beam as DrainVisual)
		_check(animation.get_animation(&"Life Drain Channel").loop_mode == Animation.LOOP_LINEAR,
			"The channel animation loops independently of damage cadence")
		_check(not is_instance_valid(magus._windup_presentation), "Release retires the hand charge")
		var ability := magus._cast_definition()
		var origin := magus._target_beam_origin(ability)
		var aim: Vector3 = player.target_beam_aim_point(origin)
		var expected_total_damage := roundi(magus._attack_damage() * ability.delivery.beam_duration)
		_check(beam.global_position.distance_to(origin) < 0.05
			and _beam_endpoint(beam).distance_to(aim) < 0.05,
			"The cast follows the imported palm socket and keeps the physical player-facing contact")
		var body := player.get_node("Body") as Node3D
		var approach := (origin - body.global_position).slide(Vector3.UP).normalized()
		var front_offset := (aim - body.global_position).slide(Vector3.UP)
		_check(aim.y > player.global_position.y + 1.35 and aim.y < player.get_aim_transform().origin.y
			and front_offset.dot(approach) > 0.0,
			"The beam target sits high on the caster-facing side of the player's capsule")
		_check(front_offset.cross(approach).length() < 0.005,
			"The beam target has no sideways displacement from the caster approach")
		_check(_beam_passes_near_view_center(player.camera, beam),
			"The rendered beam crosses the receiving player's view")
		await _check_receiver_camera_switch(player, beam)
		if _can_capture():
			_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and root.get_camera_3d() == player.camera,
				"The frontal evidence uses the real first-person camera with the desktop pointer free")
			var starting_point := player.global_position
			_aim_player_at(player, starting_point, origin)
			await _ticks(4)
			await _capture_receiver_frame("life-drain-front.png", player.camera, beam)
			var close_point := starting_point.move_toward(Vector3(magus.global_position.x,
				starting_point.y, magus.global_position.z), 3.2)
			_aim_player_at(player, close_point, origin)
			await _ticks(5)
			await _capture_receiver_frame("life-drain-close.png", player.camera, beam)
			player.place_at(starting_point)
		var previous_yaw := magus.global_rotation.y
		player.place_at(player.global_position + Vector3(1.8, 0, 0))
		player.rotation.y = atan2(1.8, 5.2)
		await _ticks(25)
		_check(absf(angle_difference(previous_yaw, magus.global_rotation.y)) > 0.12
			and is_equal_approx(player.life, original_life) and is_equal_approx(player.ward, 3.0),
			"The facing and beam track a moving player before the first one-second tick")
		_check(indicator._markers.is_empty(), "The windup and beam extension do not show a damage direction")
		await _capture("life-drain-channel.png")
		await _capture("life-drain-side.png", magus)
		var ward_only_pulse := false
		var life_before: float = player.life
		var ward_before: float = player.ward
		var ticks: Array[float] = []
		var pulse_captured := false
		for tick in ceili(6.7 * Engine.physics_ticks_per_second):
			await _ticks(1)
			if player.life < life_before - 0.5 or player.ward < ward_before - 0.5:
				ticks.append(magus._beam_elapsed)
				if ticks.size() == 1:
					ward_only_pulse = (is_equal_approx(player.life, original_life)
						and is_equal_approx(magus.health, initial_health) and player.ward < 0.1)
					await _check_drain_indicator_direction(indicator, player, magus)
				elif ticks.size() == 2:
					_check(_damage_indicator_matches(indicator, magus),
						"The first Life-losing tick also marks the caster")
				life_before = player.life
				ward_before = player.ward
			if not pulse_captured and not pulses.is_empty() and magus._beam_elapsed > 1.055:
				_check(float(receiver_smoke.get_instance_shader_parameter(&"smoke_pulse")) > 0.0
					and is_equal_approx(drain_visual._carrier_visibility, 1.0),
					"A real Life Drain tick pulses contact smoke while the beam shaft stays steady")
				await _capture("life-drain-pulse-pov.png")
				pulse_captured = true
			if not is_instance_valid(magus._beam_visual):
				break
		var cadence_ok := ticks.size() == 6
		for index in ticks.size():
			cadence_ok = cadence_ok and absf(ticks[index] - float(index + 1)) < 0.04
		_check(cadence_ok, "A six-second channel delivers exactly six one-second damage ticks")
		_check(pulses == ticks, "Every actual damage tick triggers one contact pulse, including the Ward-only tick")
		_check(ward_only_pulse and original_life > player.life
			and is_equal_approx(magus.health - initial_health, original_life - player.life),
			"Only Life lost to the ticks heals the Magus")
		_check(is_equal_approx(original_life - player.life + 3.0, float(expected_total_damage)),
			"Fractional damage carries across the sequence of ticks")
		_check(cast_events.any(func(event: Dictionary) -> bool: return event.kind == &"cast_end"),
			"A full channel emits its normal end event")
		_check(is_instance_valid(beam), "The final contact and fade continue after the channel and damage have stopped")
		await _capture("life-drain-release.png", magus)
		await _ticks(14)
		_check(_is_locomotion(animation.current_animation),
			"The completed spell returns to locomotion or ready pose")
		await _ticks(Engine.physics_ticks_per_second)
		_check(not is_instance_valid(beam), "The completed beam frees itself after the fade")
	magus.queue_free()
	await _ticks(2)


func _damage_indicator_matches(indicator: DamageIndicator, caster: Node3D) -> bool:
	if indicator._markers.is_empty():
		return false
	var marker := indicator._markers.back() as DamageIndicator.Marker
	return marker.age < 0.10 and marker.source_position.distance_to(caster.global_position) < 0.05


func _check_drain_indicator_direction(indicator: DamageIndicator, player: CharacterBody3D, caster: Node3D) -> void:
	if not _check(_damage_indicator_matches(indicator, caster), "A Ward-only Life Drain tick marks the Magus's world position"):
		return
	var marker := indicator._markers.back() as DamageIndicator.Marker
	var bearing := indicator._horizontal_offset(marker.source_position).normalized()
	_check(indicator._view_forward().dot(bearing) > 0.98,
		"The damage marker points ahead when facing the Magus")
	var forward_heading := player.rotation.y
	player.rotation.y += PI
	await _ticks(2)
	_check(indicator._markers.has(marker) and indicator._view_forward().dot(bearing) < -0.98,
		"The same damage marker points back toward the Magus after turning away")
	player.rotation.y = forward_heading
	await _ticks(2)


func _check_visual_tuning(beam: DrainVisual) -> void:
	if not _check(beam != null, "The live Life Drain uses its own tunable VFX scene"):
		return
	var shaft := beam.get_node("Shaft") as GPUParticles3D
	var shaft_process := shaft.process_material as ShaderMaterial
	var width := beam.core_width
	var original_length := float(shaft_process.get_shader_parameter(&"segment_length"))
	var original_width := float(shaft.get_instance_shader_parameter(&"core_width"))
	beam.core_width = width * 0.75
	_check(is_equal_approx(float(shaft.get_instance_shader_parameter(&"core_width")), original_width * 0.75)
		and is_equal_approx(float(shaft_process.get_shader_parameter(&"segment_length")), original_length),
		"Changing Core Width applies to the live cast and keeps its length")
	beam.core_width = width
	var sparks := beam.get_node("Motes") as GPUParticles3D
	var particle_mesh := sparks.draw_pass_1 as QuadMesh
	var spark_shader := particle_mesh.material as ShaderMaterial if particle_mesh != null else null
	var intensity := beam.sparks_intensity
	beam.sparks_intensity = 0.25
	_check(spark_shader != null and spark_shader.shader.resource_path.ends_with("/necrotic_beam_mote.gdshader")
		and is_equal_approx(float(sparks.get_instance_shader_parameter(&"particle_energy")), 0.25),
		"The live spark controls reach the velocity-aligned particle shader")
	beam.sparks_intensity = intensity
	var receiver_smoke := beam.get_node("Impact/ReceiverSmoke") as GPUParticles3D
	var original_color := beam.receiver_impact_color
	var shaft_color: Color = shaft.get_instance_shader_parameter(&"energy_tint")
	var test_color := Color(0.18, 0.62, 0.36)
	beam.receiver_impact_color = test_color
	var smoke_color: Color = receiver_smoke.get_instance_shader_parameter(&"smoke_tint")
	_check(smoke_color.is_equal_approx(test_color)
		and shaft_color.is_equal_approx(shaft.get_instance_shader_parameter(&"energy_tint")),
		"Receiver Impact Color changes the live smoke independently of the shaft")
	beam.receiver_impact_color = original_color
	var impact_size := beam.receiver_impact_size
	var original_scale := receiver_smoke.scale
	beam.receiver_impact_size = impact_size * 0.75
	_check(receiver_smoke.scale.is_equal_approx(original_scale * 0.75),
		"Changing Receiver Impact Size updates the live smoke emitter")
	beam.receiver_impact_size = impact_size
	var fade_start := beam.near_fade_start
	var fade_end := beam.near_fade_end
	beam.near_fade_start = 0.05
	beam.near_fade_end = 0.35
	var clear_target_view := true
	for path: NodePath in [^"Impact/Smoke", ^"Impact/Motes"]:
		var layer := beam.get_node(path) as GeometryInstance3D
		var fade: Vector2 = layer.get_instance_shader_parameter(&"camera_fade")
		clear_target_view = clear_target_view and fade.x >= 1.19 and fade.y > fade.x
	_check(clear_target_view, "The target impact stays clear of the player camera even with short beam fade settings")
	beam.near_fade_start = fade_start
	beam.near_fade_end = fade_end


func _uses_gpu_particle_geometry(effect: Node3D) -> bool:
	var geometry := effect.find_children("*", "GeometryInstance3D", true, false)
	return not geometry.is_empty() and geometry.all(func(node: Node) -> bool:
		return node is GPUParticles3D and node.draw_pass_1 != null)


func _check_cover_break() -> void:
	var magus := _spawn_magus()
	var player: CharacterBody3D = _game.player
	var indicator := player.get_node("CameraFeedback/DamageIndicator") as DamageIndicator
	var animation := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
	var cast_events: Array[Dictionary] = []
	magus.combat_event.connect(cast_events.append)
	for tick in ceili(5.5 * Engine.physics_ticks_per_second):
		await _ticks(1)
		if is_instance_valid(magus._beam_visual):
			break
	if _check(is_instance_valid(magus._beam_visual), "The cover fixture starts with an open beam"):
		var beam := magus._beam_visual
		var impacts: Array[Vector3] = []
		var normals: Array[Vector3] = []
		beam.surface_impacted.connect(func(point: Vector3, normal: Vector3) -> void:
			impacts.append(point)
			normals.append(normal))
		var receiver_smoke := beam.get_node("Impact/ReceiverSmoke") as GPUParticles3D
		await _ticks(Engine.physics_ticks_per_second + 2)
		_check(float(receiver_smoke.get_instance_shader_parameter(&"smoke_pulse")) > 0.0,
			"The obstruction fixture interrupts an actual receiver pulse")
		var wall := StaticBody3D.new()
		wall.collision_layer = Enemy.WORLD_LAYER
		wall.collision_mask = 0
		wall.position = magus.position.lerp(player.position, 0.5) + Vector3.UP
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.4, 2.4, 0.28)
		shape.shape = box
		wall.add_child(shape)
		var mesh := MeshInstance3D.new()
		var blocker := BoxMesh.new()
		blocker.size = box.size
		mesh.mesh = blocker
		var surface := StandardMaterial3D.new()
		surface.albedo_color = Color(0.11, 0.105, 0.10)
		mesh.material_override = surface
		wall.add_child(mesh)
		magus.get_parent().add_child(wall)
		var life_at_break: float = player.life
		var ward_at_break: float = player.ward
		await _ticks(5)
		_check(not is_instance_valid(magus._beam_visual)
			and cast_events.any(func(event: Dictionary) -> bool:
				return event.kind == &"cast_cancel" and "line of sight" in event.detail),
			"World cover interrupts the active channel without waiting for the next damage tick")
		_check(_is_locomotion(animation.current_animation),
			"An interrupted channel begins its blend out of the cast pose")
		_check(impacts.size() == 1 and normals[0].dot(Vector3.FORWARD) > 0.99
			and absf(impacts[0].z - (wall.global_position.z - box.size.z * 0.5)) < 0.015,
			"Only one impact is emitted at the caster-side wall collision")
		if _check(is_instance_valid(beam) and beam.visible,
				"Cover leaves a visual-only beam long enough for a fade"):
			var shaft := beam.get_node("Shaft") as GPUParticles3D
			var visible_end: Vector3 = beam.get(&"visual_endpoint")
			var visibility := float(shaft.get_instance_shader_parameter(&"carrier_visibility"))
			_check(not impacts.is_empty() and visible_end.distance_to(impacts[0]) < 0.02
				and _beam_endpoint(beam).distance_to(impacts[0]) < 0.02
				and visibility > 0.0 and visibility < 1.0,
				"The fading beam stops at the wall and its brightness is already decreasing")
			_check(not receiver_smoke.is_visible_in_tree()
				and is_zero_approx(float(receiver_smoke.get_instance_shader_parameter(&"smoke_pulse"))),
				"The interrupted visual clears the first-person contact smoke pulse")
		var wall_effect := magus.get_parent().get_node_or_null("LifeDrainSurfaceImpact") as Node3D
		_check(wall_effect != null and not impacts.is_empty() and wall_effect.global_position.distance_to(impacts[0]) < 0.10,
			"The wall particles stay at the collision after cancelling the beam (%s, contact %s)"
			% [wall_effect.global_position if wall_effect != null else Vector3.INF, impacts])
		if wall_effect != null:
			_check(_uses_gpu_particle_geometry(wall_effect), "The wall impact contains only GPU particle geometry")
		if not impacts.is_empty():
			await _capture("life-drain-wall-impact.png", magus, impacts[0])
			if _can_capture():
				await _ticks(5)
				await _capture("life-drain-wall-fading.png", magus, impacts[0])
				await _ticks(9)
				await _capture("life-drain-wall-after-fade.png", magus, impacts[0])
		await _ticks(Engine.physics_ticks_per_second + 10)
		_check(is_equal_approx(player.life, life_at_break) and is_equal_approx(player.ward, ward_at_break)
			and indicator._markers.is_empty(), "Cover prevents further damage and the last damage marker expires")
		_check(not is_instance_valid(beam), "The interrupted beam frees itself after the fade")
		_check(not is_instance_valid(wall_effect), "The wall impact frees itself after its short tail")
		wall.queue_free()
	magus.queue_free()
	await _ticks(2)


func _is_locomotion(clip: StringName) -> bool:
	return clip == &"Idle" or String(clip).begins_with("Walk")


func _check_normal_rotation() -> void:
	var magus := _spawn_magus(false)
	var cast_ids: Array[StringName] = []
	magus.combat_event.connect(func(event: Dictionary) -> void:
		if event.kind == &"cast_start":
			cast_ids.append(event.ability_id))
	for tick in ceili(17.0 * Engine.physics_ticks_per_second):
		await _ticks(1)
		if is_instance_valid(magus._beam_visual):
			break
	_check(is_instance_valid(magus._beam_visual) and cast_ids.has(DRAIN_ID)
		and cast_ids.has(&"boneworn_magus_bolt") and cast_ids.has(&"boneworn_magus_bolt_arc"),
		"The normal Magus roster rotates both bolts and starts Life Drain (casts %s, distance %.2f m)"
		% [cast_ids, magus.global_position.distance_to(_game.player.global_position)])
	magus.queue_free()
	await _ticks(2)


func _check_shield_guard() -> void:
	var player: CharacterBody3D = _game.player
	var indicator := player.get_node("CameraFeedback/DamageIndicator") as DamageIndicator
	player.update_equipment({
		"main_hand": Items.training_weapon_preview("penitent_flail"),
		"off_hand": Items.training_weapon_preview("sealed_tower_shield"),
	})
	var magus := _spawn_magus()
	_prepare_guard_vitals(player, magus)
	var initial_life: float = player.life
	var initial_health := magus.health
	var initial_stamina: float = player.stamina
	_guard(true)
	var beam := await _wait_for_beam(magus)
	if _check(player.is_blocking() and is_instance_valid(beam), "RMB raises the equipped tower shield before beam release"):
		var pulses: Array[float] = []
		beam.drain_pulsed.connect(func() -> void: pulses.append(magus._beam_elapsed))
		var opening_aim := _beam_endpoint(beam)
		var opening_view := _beam_screen_endpoint(player.camera, beam)
		_check(_beam_on_aim(player, beam) and not _guard_flash_visible(player),
			"The held shield opens on the normal beam aim without a flash before a pulse")
		_guard(false)
		await _ticks(3)
		_check(not player.is_blocking() and _beam_on_aim(player, beam, opening_aim),
			"Lowering the shield during the beam keeps the same aim")
		_guard(true)
		await _ticks(3)
		_check(player.is_blocking() and _beam_on_aim(player, beam, opening_aim)
			and not _guard_flash_visible(player),
			"Raising the shield keeps the beam path and waits for an actual blocked tick")
		await _wait_for_beam_tick(magus, 1)
		_check(is_equal_approx(player.stamina, initial_stamina - 2.0 * StaminaRules.shield_cost_multiplier)
			and is_equal_approx(player.life, initial_life) and is_equal_approx(player.ward, 1.0)
			and is_equal_approx(magus.health, initial_health) and pulses.is_empty(),
			"A blocked Life Drain tick spends the authored shield-adjusted cost and consumes no Life or Ward")
		_check(indicator._markers.is_empty(), "The blocked tick produces no incoming damage marker")
		_check(_beam_on_aim(player, beam, opening_aim)
			and _beam_screen_endpoint(player.camera, beam).distance_to(opening_view) < 0.025,
			"A blocked shield tick keeps the physical and first-person endpoints")
		await _ticks(2)
		_check_guard_flash(player, "Tower shield")
		_check(_beam_passes_near_view_center(player.camera, beam), "The shield flash and incoming beam remain near the center of view")
		await _capture_receiver_frame("life-drain-shield-guard.png", player.camera, beam)
		await _ticks(18)
		_check(player.is_blocking() and not _guard_flash_visible(player), "The flash fades while the shield stays raised")
		player.restore_stamina(StaminaRules.minimum_to_guard)
		await _wait_for_beam_tick(magus, 2)
		_check(player.guard_is_held() and not player.is_blocking() and is_zero_approx(player.stamina)
			and is_equal_approx(player.life, initial_life) and is_equal_approx(player.ward, 1.0)
			and pulses.is_empty(),
			"The last shield block protects its tick before depleting Stamina")
		_check(_guard_flash_visible(player), "The last absorbed tick still flashes when the shield guard breaks")
		await _wait_for_beam_tick(magus, 3)
		_check(magus._beam_visual == beam and player.guard_is_held() and not player.is_blocking()
			and is_zero_approx(player.stamina) and player.life < initial_life and player.ward == 0.0
			and magus.health > initial_health and _pulsed_at(pulses, [3.0])
			and _beam_on_aim(player, beam, opening_aim) and not _guard_flash_visible(player),
			"The next tick lands on schedule during inherited guard break even with RMB still held")
	_guard(false)
	magus.queue_free()
	await _ticks(2)


func _check_raised_maul() -> void:
	var player: CharacterBody3D = _game.player
	player.update_equipment({"main_hand": Items.training_weapon_preview("quarry_maul")})
	var magus := _spawn_magus()
	_prepare_guard_vitals(player, magus)
	var initial_life: float = player.life
	var beam := await _wait_for_beam(magus)
	if _check(is_instance_valid(beam) and not player.is_blocking(), "The Quarry Maul fixture opens unguarded"):
		var pulses: Array[float] = []
		beam.drain_pulsed.connect(func() -> void: pulses.append(magus._beam_elapsed))
		var opening_aim := _beam_endpoint(beam)
		var opening_view := _beam_screen_endpoint(player.camera, beam)
		await _wait_for_beam_tick(magus, 1)
		var life_after_first: float = player.life
		var health_after_first := magus.health
		var stamina_before_guard: float = player.stamina
		_check(life_after_first < initial_life and _pulsed_at(pulses, [1.0])
			and _beam_on_aim(player, beam, opening_aim) and not _guard_flash_visible(player),
			"The first unguarded tick lands and returns Life to the Magus")
		_guard(true)
		await _ticks(5)
		_check(player.is_blocking() and _beam_on_aim(player, beam, opening_aim)
			and not _guard_flash_visible(player),
			"Raising the maul keeps the beam path and waits for an actual blocked tick")
		await _wait_for_beam_tick(magus, 2)
		_check(magus._beam_visual == beam and player.is_blocking() and _pulsed_at(pulses, [1.0])
			and is_equal_approx(player.stamina, stamina_before_guard - 2.0)
			and is_equal_approx(player.life, life_after_first) and is_equal_approx(magus.health, health_after_first),
			"Raising the Quarry Maul during the same channel blocks the next tick at the unshielded cost")
		_check(_beam_on_aim(player, beam, opening_aim)
			and _beam_screen_endpoint(player.camera, beam).distance_to(opening_view) < 0.025,
			"A blocked maul tick keeps the physical and first-person endpoints")
		await _ticks(2)
		_check_guard_flash(player, "Quarry Maul")
		await _capture("life-drain-maul-guard.png")
		_guard(false)
		await _wait_for_beam_tick(magus, 3)
		_check(magus._beam_visual == beam and player.life < life_after_first and magus.health > health_after_first
			and _pulsed_at(pulses, [1.0, 3.0]) and _beam_on_aim(player, beam, opening_aim)
			and not _guard_flash_visible(player),
			"Releasing the maul lets the original channel hit on the same aim without a new guard flash")
	_guard(false)
	magus.queue_free()
	await _ticks(2)


func _check_unblockable_channel() -> void:
	var player: CharacterBody3D = _game.player
	player.update_equipment({
		"main_hand": Items.training_weapon_preview("penitent_flail"),
		"off_hand": Items.training_weapon_preview("sealed_tower_shield"),
	})
	var unblockable := _regression_drain()
	unblockable.block_policy = AbilityDefinition.BlockPolicy.UNBLOCKABLE
	var magus := _spawn_magus(true, unblockable)
	_prepare_guard_vitals(player, magus)
	var initial_life: float = player.life
	var initial_stamina: float = player.stamina
	_guard(true)
	var beam := await _wait_for_beam(magus)
	if _check(is_instance_valid(beam) and player.is_blocking(), "An explicitly unblockable beam opens against a raised shield"):
		await _wait_for_beam_tick(magus, 1)
		_check(player.is_blocking() and is_equal_approx(player.stamina, initial_stamina)
			and player.life < initial_life and is_zero_approx(player.ward) and _beam_on_aim(player, beam)
			and not _guard_flash_visible(player),
			"UNBLOCKABLE bypasses the held shield without a Stamina spend or flash")
	_guard(false)
	magus.queue_free()
	await _ticks(2)


func _prepare_guard_vitals(player: CharacterBody3D, magus: Enemy) -> void:
	player.stats.ward = 1.0
	player.stats.life_regen = 0.0
	player.stats.poison_resist = 0.0
	player.ward = 1.0
	magus.health = maxf(1.0, magus.max_health - 20.0)


func _check_reference_view() -> void:
	var player: CharacterBody3D = _game.player
	var indicator := player.get_node("CameraFeedback/DamageIndicator") as DamageIndicator
	var magus := _spawn_magus(true, Drain)
	var beam := await _wait_for_beam(magus)
	if _check(is_instance_valid(beam), "The screenshot fixture releases a real Life Drain"):
		# Match the supplied crop with the live Training Ground and normal FOV.
		var player_feet := Vector3(-6.065, 0.03, -3.942)
		player.place_at(player_feet, 4.042, -0.204)
		magus.global_position = Vector3(-0.185, 0.06, 0.248)
		magus.velocity = Vector3.ZERO
		var toward := magus.global_position.direction_to(player_feet)
		magus.global_rotation.y = atan2(-toward.x, -toward.z)
		magus.reset_physics_interpolation()
		await _ticks(5)
		var camera: Camera3D = player.camera
		_check(camera == root.get_camera_3d() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
			"The reference shot uses the receiving player camera and leaves the desktop pointer free")
		if _check(is_instance_valid(beam) and magus._beam_visual == beam, "The matched Training Ground sightline retains the channel"):
			await _capture("life-drain-reference-launch.png")
			var pulse_frames := ceili(beam.contact_pulse_seconds * 0.46 * Engine.physics_ticks_per_second)
			await _wait_for_beam_tick(magus, 1)
			_check(_damage_indicator_matches(indicator, magus),
				"The authored Life Drain tick shows the damage indicator in the matched view")
			await _ticks(pulse_frames)
			_check(_beam_passes_near_view_center(camera, beam, 0.06),
				"The reference shot's projected beam passes close to the crosshair")
			var foreground := _beam_screen_endpoint(camera, beam)
			_check(foreground.distance_to(Vector2(0.5, 0.5)) < 0.01,
				"The reference shot's shortened beam reaches the exact center of the camera")
			await _capture_receiver_frame("life-drain-reference-full.png", camera, beam)
			_guard(true)
			await _wait_for_beam_tick(magus, 2)
			await _ticks(pulse_frames)
			if _check(is_instance_valid(beam) and player.is_blocking(), "The matched view can raise the actual tower shield during the beam"):
				_check(_receiver_is_behind_shield(camera, beam), "The receiver contact sits behind the full raised shield mesh")
				await _capture_receiver_frame("life-drain-reference-guard.png", camera, beam)
			_guard(false)
	magus.queue_free()
	await _ticks(2)


func _check_receiver_camera_switch(player: CharacterBody3D, beam: DrainVisual) -> void:
	var camera: Camera3D = player.camera
	var spectator := Camera3D.new()
	root.add_child(spectator)
	spectator.global_position = camera.global_position + Vector3.RIGHT * 3.0
	spectator.look_at((beam.global_position + _beam_endpoint(beam)) * 0.5)
	spectator.reset_physics_interpolation()
	spectator.make_current()
	await _ticks(2)
	var visual_endpoint: Vector3 = beam.get(&"visual_endpoint")
	_check(visual_endpoint.distance_to(_beam_endpoint(beam)) < 0.03 and _beam_on_aim(player, beam),
		"An external camera sees the beam finish on the physical capsule")
	_check(not beam.get_node("Impact/ReceiverSmoke").is_visible_in_tree(),
		"The external camera hides the first-person receiver smoke")
	camera.make_current()
	spectator.queue_free()
	await _ticks(2)
	_check(_beam_passes_near_view_center(camera, beam) and _beam_on_aim(player, beam),
		"Returning to the receiving view restores the foreground trace on the same live cast")


func _receiver_is_behind_shield(view: Camera3D, beam: DrainVisual) -> bool:
	var off_hand := view.get_node("WeaponView/OffHand")
	var eye := view.get_camera_transform().affine_inverse()
	var contact_depth: float = -(eye * beam.visual_endpoint).z
	var visible_meshes := 0
	for child in off_hand.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		visible_meshes += 1
		var bounds := mesh.get_aabb()
		var mesh_view := eye * mesh.global_transform
		for corner in 8:
			if -(mesh_view * bounds.get_endpoint(corner)).z >= contact_depth:
				return false
	return visible_meshes > 0


func _guard(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _wait_for_beam(magus: Enemy) -> DrainVisual:
	for tick in ceili(5.5 * Engine.physics_ticks_per_second):
		await _ticks(1)
		if is_instance_valid(magus._beam_visual):
			return magus._beam_visual as DrainVisual
	return null


func _wait_for_beam_tick(magus: Enemy, pulse: int) -> void:
	var ability := magus._cast_definition()
	var elapsed := maxf(0.10, ability.delivery.beam_tick_interval) * pulse
	var wait_seconds := maxf(elapsed - magus._beam_elapsed, 0.0)
	for tick in ceili(wait_seconds * Engine.physics_ticks_per_second) + 2:
		if magus._beam_elapsed + 0.00001 >= elapsed:
			return
		if magus._beam_next_tick <= 0.0:
			break
		await _ticks(1)
	_check(false, "Life Drain reaches tick %d at %.3f seconds" % [pulse, elapsed])


func _pulsed_at(actual: Array[float], expected: Array) -> bool:
	if actual.size() != expected.size():
		return false
	for index in actual.size():
		if absf(actual[index] - float(expected[index])) > 0.035:
			return false
	return true


func _beam_endpoint(beam: DrainVisual) -> Vector3:
	return beam.get(&"contact_point") if is_instance_valid(beam) else Vector3.INF


func _beam_on_aim(player: CharacterBody3D, beam: DrainVisual, earlier_aim := Vector3.INF) -> bool:
	if not is_instance_valid(beam):
		return false
	var point := _beam_endpoint(beam)
	var aim: Vector3 = player.target_beam_aim_point(beam.global_position)
	return point.distance_to(aim) < 0.035 and (not earlier_aim.is_finite() or point.distance_to(earlier_aim) < 0.06)


func _beam_passes_near_view_center(view: Camera3D, beam: DrainVisual, tolerance := 0.13) -> bool:
	var finish := _beam_screen_endpoint(view, beam)
	if not finish.is_finite() or view.is_position_behind(beam.global_position):
		return false
	var frame := view.get_viewport().get_visible_rect()
	var palm := view.unproject_position(beam.global_position)
	var endpoint := frame.position + finish * frame.size
	var nearest := Geometry2D.get_closest_point_to_segment(frame.get_center(), palm, endpoint)
	return nearest.distance_to(frame.get_center()) < frame.size.y * tolerance


func _beam_screen_endpoint(view: Camera3D, beam: DrainVisual) -> Vector2:
	if not is_instance_valid(beam):
		return Vector2.INF
	var point: Vector3 = beam.get(&"visual_endpoint")
	if not point.is_finite() or view.is_position_behind(point):
		return Vector2.INF
	var viewport := view.get_viewport().get_visible_rect()
	return (view.unproject_position(point) - viewport.position) / viewport.size


func _guard_flash_visible(player: CharacterBody3D) -> bool:
	var flash := player.get_node_or_null("CameraFeedback/GuardImpactFlash") as Control
	return flash != null and flash.is_visible_in_tree()


func _check_guard_flash(player: CharacterBody3D, gear: String) -> void:
	var flash := player.get_node_or_null("CameraFeedback/GuardImpactFlash") as Control
	if not _check(flash != null and flash.is_visible_in_tree(), "%s flashes on a successful block" % gear):
		return
	var bounds := flash.get_global_rect()
	var viewport := flash.get_viewport_rect()
	_check(bounds.get_center().distance_to(viewport.get_center()) < viewport.size.y * 0.12
		and bounds.size.x < viewport.size.x * 0.40 and bounds.size.y < viewport.size.y * 0.40,
		"%s shows a compact flash near the viewport center" % gear)


func _capture_receiver_frame(filename: String, view: Camera3D, beam: DrainVisual) -> void:
	if not _can_capture():
		return
	var was_paused := paused
	paused = true
	await RenderingServer.frame_post_draw
	var frame := _read_display_frame()
	var rect := root.get_visible_rect()
	var palm := (view.unproject_position(beam.global_position) - rect.position) / rect.size
	var finish := _beam_screen_endpoint(view, beam)
	frame.save_png(_capture_directory.path_join(filename))
	var visible_emitters: Array[GPUParticles3D] = []
	for child in beam.find_children("*", "GPUParticles3D", true, false):
		var emitter := child as GPUParticles3D
		if emitter.is_visible_in_tree():
			visible_emitters.append(emitter)
			emitter.hide()
	await RenderingServer.frame_post_draw
	var baseline := _read_display_frame()
	if filename == "life-drain-reference-full.png":
		baseline.save_png(_capture_directory.path_join("life-drain-reference-baseline.png"))
	for emitter in visible_emitters:
		emitter.show()
	paused = was_paused
	print("Receiver frame %s, palm %s, endpoint %s, resolution %s" % [filename, palm, finish, frame.get_size()])
	var samples := 0
	for fraction: float in [0.55, 0.67, 0.80, 0.94]:
		samples += int(_has_green_beam_delta(frame, baseline, palm.lerp(finish, fraction)))
	_check(samples >= 3, "%s contains visible Life Drain energy along the foreground approach (%d/4)" % [filename, samples])


func _has_green_beam_delta(frame: Image, baseline: Image, position: Vector2) -> bool:
	if not position.is_finite():
		return false
	var size := frame.get_size()
	var center := Vector2i(position * Vector2(size))
	var radius := maxi(roundi(size.y * 0.012), 3)
	var changed := 0
	for y in range(maxi(center.y - radius, 0), mini(center.y + radius, size.y)):
		for x in range(maxi(center.x - radius, 0), mini(center.x + radius, size.x)):
			var current := frame.get_pixel(x, y)
			var previous := baseline.get_pixel(x, y)
			if current.g - previous.g > 0.075 and current.g - minf(current.r, current.b) > 0.06:
				changed += 1
	return changed >= 3


func _capture(filename: String, actor: Node3D = null, wall_contact := Vector3.INF) -> void:
	if not _can_capture():
		return
	var original := root.get_camera_3d()
	var camera: Camera3D
	if actor != null:
		var target: Vector3 = _game.player.target_beam_aim_point(actor.global_position)
		var middle := actor.global_position.lerp(target, 0.44)
		var along := (target - actor.global_position).slide(Vector3.UP).normalized()
		camera = Camera3D.new()
		camera.fov = 52.0
		root.add_child(camera)
		camera.global_position = middle + along.cross(Vector3.UP) * 5.7 + Vector3.UP * 1.65
		camera.look_at(middle + Vector3.UP * 0.47)
		if wall_contact != Vector3.INF:
			var focus := wall_contact.lerp(actor.global_position + Vector3.UP, 0.44)
			camera.global_position = focus + along.cross(Vector3.UP) * 2.4 - along * 0.55 + Vector3.UP * 0.45
			camera.look_at(focus)
		camera.reset_physics_interpolation()
		camera.make_current()
		await process_frame
	await RenderingServer.frame_post_draw
	_read_display_frame().save_png(_capture_directory.path_join(filename))
	if camera != null:
		original.make_current()
		camera.queue_free()


func _can_capture() -> bool:
	return not _capture_directory.is_empty() and DisplayServer.get_name() != "headless"


func _read_display_frame() -> Image:
	var frame := root.get_texture().get_image()
	if root.use_hdr_2d:
		# The window display applies sRGB conversion after this linear readback.
		frame.convert(Image.FORMAT_RGBA8)
		frame.linear_to_srgb()
	return frame


func _aim_player_at(player: CharacterBody3D, position: Vector3, at: Vector3) -> void:
	var eye_height: float = player.camera.global_position.y - player.global_position.y
	var aim := position.direction_to(at - Vector3.UP * eye_height)
	player.place_at(position, atan2(-aim.x, -aim.z), asin(aim.y))


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		await process_frame


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	_failures += int(not condition)
	print(("PASS " if condition else "FAIL ") + label)
	return condition
