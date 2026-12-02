extends SceneTree
## Drives the real player in the Training Ground and captures weapon-specific hits.

const Game := preload("res://scenes/game/main.tscn")
const Items := preload("res://script/items/items.gd")
const WeaponRoles := preload("res://shared/equipment/combat/weapon_roles.gd")
const DAGGER_LIGHTS: Array[StringName] = [&"paired_dagger_light_1", &"paired_dagger_light_2",
	&"paired_dagger_light_3", &"paired_dagger_light_4"]
const DAGGER_HEAVIES: Array[StringName] = [&"paired_dagger_heavy_1", &"paired_dagger_heavy_2"]

var _player: CharacterBody3D
var _target: CharacterBody3D
var _hits: Array[Dictionary] = []
var _volumes: Array[Vector3] = []
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Node3D = Game.instantiate()
	game.save_enabled = false
	root.add_child(game)
	game.title_screen.training_requested.emit()
	await _ticks(3)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player = game.player
	game.training_roster.present()
	game._spawn_training_enemy(0)
	game._close_training_roster()
	for actor in game._training_actors.get_children():
		if actor is CharacterBody3D:
			_target = actor
			_target.global_position = Vector3(0.0, 0.08, -3.0)
			_target.reset_physics_interpolation()
			_target.set_physics_process(false)
			_target.max_health = 1000.0
			_target.health = 1000.0
			break
	if _check(is_instance_valid(_target), "Training Ground provides the target"):
		_player.struck.connect(_record_hit)
		_player.weapon_trace = _record_volume
		var knife := Items.training_weapon_preview("crypt_knife")
		var sword := Items.training_weapon_preview("oath_blade")
		var mace := Items.training_weapon_preview("pilgrim_cudgel")
		_check(knife.slot == "one_hand" and knife.type == "dagger_1h" and knife.base_stats.damage_min == 1
			and knife.base_stats.damage_max == 2 and Items.canonical_footprint(knife) == Vector2i(1, 2),
			"Crypt Knife starts at 1–2 and fits either hand")
		var knife_length := _light_length(knife)
		_check(knife_length < _light_length(sword) and knife_length < _light_length(mace),
			"Authored attack cadence makes the dagger faster than the sword and mace")
		_place({"off_hand": knife})
		_check(_player.weapon_type == "dagger_1h" and _player.stats.damage_min == 1.0
			and _player.stats.damage_max == 2.0, "An off-hand-only weapon remains usable without unarmed damage")
		await _strike(1, false, false)
		_check(_hits.size() == 1 and not _volumes.is_empty(), "A solo dagger hits through its actual marked trace")

		# Deliberately distinct fixed ranges expose accidental addition of both hands.
		knife.stats.damage_min = 2
		knife.stats.damage_max = 2
		sword.stats.damage_min = 6
		sword.stats.damage_max = 6
		mace.stats.damage_min = 8
		mace.stats.damage_max = 8
		_place({"main_hand": knife, "off_hand": sword})
		_check(_player._dual_wield and _player.stats.damage_min == 4.0,
			"Weapon pair displays its average base damage")
		await _strike(1, false, false)
		_check(_hit_matches(0, WeaponRoles.MAIN_HAND, 2.0), "Right-hand opener uses only the dagger")
		await _strike(2, false, false)
		_check(_hit_matches(0, WeaponRoles.OFF_HAND, 6.0), "Second light uses only the left-hand sword")
		await _strike(3, false, false)
		_check(_hit_matches(0, WeaponRoles.MAIN_HAND, 2.0), "Light finisher is a single forward lunge")
		await _strike(3, true, false)
		_check(_hits.size() == 2 and _hits[0].clip == &"dual_heavy_3" and _volumes_on_both_sides(),
			"Dual heavy lunge actually sweeps both blades")
		_place({"main_hand": knife, "off_hand": mace})
		await _strike(3, true, false)
		_check(_hits.size() == 2 and _hits[0].clip == &"dual_clash" and _volumes_on_both_sides(),
			"A mace pair crosses both independently traced weapons")
		await _strike(2, true, true)
		_check(_hit_matches(0, WeaponRoles.OFF_HAND, 8.0), "Releasing an off-hand wind-up early uses that hand's light")
		await _check_paired_daggers(knife)
		for base_id: String in ["riveted_buckler", "knot_talisman", "clouded_sphere"]:
			_check_support_pose(sword, base_id)
		game.free()
		await _ticks(2)
	print("godot_rpg_game dual wield: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _place(equipment: Dictionary, distance := 1.60) -> void:
	_player.update_equipment(equipment)
	var point := _target.global_position + Vector3(0.0, 0.06, distance)
	var aim: Vector3 = (_target.aim_point() - point - Vector3.UP * 1.56).normalized()
	_player.place_at(point, atan2(-aim.x, -aim.z), asin(aim.y))
	_player.restore_full()
	_player.stats.crit_chance = 0.0
	_player.stats.mana_regen = 0.0


func _check_paired_daggers(knife: Dictionary) -> void:
	var second := Items.training_weapon_item("crypt_knife", "pair_test_offhand")
	second.stats.damage_min = 6
	second.stats.damage_max = 6
	var pair := {"main_hand": knife, "off_hand": second}
	_place(pair, 1.15)
	await _ticks(5)
	var view: Node3D = _player._weapon
	if not _check(view._main_animation.current_animation == &"paired_dagger_idle"
			and view._offhand_animation.current_animation == &"paired_dagger_idle_offhand",
			"Two daggers equip their own paired idle in both hands"):
		return
	var aim: Transform3D = _player.get_aim_transform().affine_inverse()
	var right: Vector3 = aim * view._main_pose.get_node(^"RightWrist").global_position
	var left: Vector3 = aim * view._offhand_pose.get_node(^"LeftWrist").global_position
	_check(right.x > 0.05 and left.x < -0.05 and right.is_finite() and left.is_finite(),
		"The paired idle places each actual wrist on its own side of the eye")
	_player.place_at(_player.global_position, 0.0, -PI / 4.0)
	await _ticks(5)
	_check_paired_ready_grip(view._main_pose, "right")
	_check_paired_ready_grip(view._offhand_pose, "left")
	_place(pair, 1.15)
	await _ticks(2)
	var expected_hands := [WeaponRoles.MAIN_HAND, WeaponRoles.OFF_HAND, WeaponRoles.OFF_HAND, WeaponRoles.MAIN_HAND]
	for index in [0, 1, 2, 3, 0]:
		var clip := await _take_dagger_tap()
		_check(clip == DAGGER_LIGHTS[index], "Paired light chain reaches %s from regular taps" % DAGGER_LIGHTS[index])
		_check(_hit_matches(0, expected_hands[index], 2.0 if expected_hands[index] == WeaponRoles.MAIN_HAND else 6.0),
			"%s damages with its own dagger" % DAGGER_LIGHTS[index])

	# Drive the follow-up from its preceding swing instead of injecting a chain stage.
	_place(pair, 1.15)
	await _ticks(5)
	var heavy_ability: AbilityDefinition = _player._weapon_attack_ability(true)
	for index in range(DAGGER_HEAVIES.size()):
		var expected := DAGGER_HEAVIES[index]
		var mana_before: float = _player.mana
		var seen := await _hold_dagger_charge(index + 1)
		_check(seen == expected and _player._charging_attack and _hits.is_empty(),
			"A held input shows its own wind-up before %s can hit" % expected)
		if index == 1:
			for frame in 100:
				if _player.attack_charge_fraction() >= _player._manual_charge_release_phase:
					break
				await _ticks(1)
			_check(_player._charging_attack and _hits.is_empty(),
				"The double puncture arms a manual release while its charge still holds")
			_mouse(false)
		var clip := await _finish_dagger_input(&"")
		_mouse(false)
		_check(clip == expected and _player._strike_hand == WeaponRoles.BOTH_HANDS and _volumes_on_both_sides(),
			"%s traces both blades in its own release" % expected)
		_check(_hits.size() == 2 and absf(float(_hits[0].damage) - float(_hits[1].damage)) > 1.0,
			"%s delivers one real hit from each differently powered dagger" % expected)
		_check(is_equal_approx(mana_before - _player.mana, heavy_ability.mana_cost),
			"%s spends its own Mana cost once" % expected)
		var cooldown: float = _player._ability_runtime.remaining(heavy_ability)
		if index == 0:
			_check(is_zero_approx(cooldown), "The first heavy leaves the paired thrust available to link")
		else:
			_check(cooldown > heavy_ability.cooldown * 0.75, "The second heavy starts the ordinary heavy cooldown")
	_check(await _take_dagger_tap() == DAGGER_LIGHTS[0], "Double puncture resets the tap chain to its opener")

	_place(pair, 1.15)
	await _ticks(5)
	await _take_dagger_tap()
	await _take_dagger_tap()
	var seen := await _hold_dagger_charge(1)
	_mouse(false)
	var converted := await _finish_dagger_input(DAGGER_LIGHTS[1])
	_check(seen == DAGGER_HEAVIES[0] and converted == DAGGER_LIGHTS[2]
		and _hit_matches(0, WeaponRoles.OFF_HAND, 6.0),
		"An early release from the third light slot keeps the left descending light")

	_place(pair, 1.15)
	await _ticks(5)
	await _hold_dagger_charge(1)
	var opener := await _finish_dagger_input(&"")
	_mouse(false)
	seen = await _hold_dagger_charge(2)
	_mouse(false)
	converted = await _finish_dagger_input(DAGGER_HEAVIES[0])
	_check(opener == DAGGER_HEAVIES[0] and seen == DAGGER_HEAVIES[1] and converted == DAGGER_LIGHTS[0]
		and _hit_matches(0, WeaponRoles.MAIN_HAND, 2.0),
		"Releasing the puncture wind-up early plays the right-handed light opener")


func _check_paired_ready_grip(pose: Node3D, hand: String) -> void:
	var eye: Camera3D = _player.camera
	var sleeve := pose.get_node(^"ForgedModel/Sleeve Armature/Skeleton3D") as Skeleton3D
	var elbow := sleeve.find_bone("Right Elbow")
	var tip := eye.to_local((pose.get_node(^"TraceTip") as Marker3D).global_position)
	var wrist := eye.to_local((pose.get_node(^"RightWrist") as Marker3D).global_position)
	var blade := (eye.global_basis.inverse() * pose.global_basis.y).normalized()
	_check(blade.z < -0.72 and tip.y / -tip.z > wrist.y / -wrist.z + 0.20
		and absf(tip.y / -tip.z) < tan(deg_to_rad(eye.fov * 0.5)),
		"Looking down leaves the %s ready blade clearly above its grip and inside the vertical frame" % hand)
	_check(elbow >= 0 and sleeve.get_bone_pose(elbow).is_equal_approx(sleeve.get_bone_rest(elbow)),
		"The %s ready glove and sleeve keep their neutral bend at the grip" % hand)


func _take_dagger_tap() -> StringName:
	var linking: bool = _player._strike_animation in DAGGER_LIGHTS and _player._strike_clip != null
	if not linking:
		await _wait_for_dagger_input()
	_hits.clear()
	_volumes.clear()
	var previous: StringName = _player._strike_animation
	_mouse(true)
	_mouse(false)
	return await _finish_dagger_input(previous, linking)


func _hold_dagger_charge(index: int) -> StringName:
	var linking: bool = index == 2 and _player._strike_animation == DAGGER_HEAVIES[0] and _player._strike_clip != null
	if not linking:
		await _wait_for_dagger_input()
	_hits.clear()
	_volumes.clear()
	_mouse(true)
	var charge := StringName("paired_dagger_charge_%d" % index)
	var view: Node3D = _player._weapon
	var saw_ready := false
	for frame in 150:
		await _ticks(1)
		saw_ready = saw_ready or view._main_animation.current_animation == &"paired_dagger_idle"
		if _player._charging_attack and view._main_animation.current_animation == charge \
				and view._offhand_animation.current_animation == StringName(String(charge) + "_offhand"):
			if linking:
				_check(not saw_ready, "The held thrust links from the first heavy before the paired ready pose")
			return _player._strike_animation
	return &""


func _wait_for_dagger_input() -> void:
	for frame in 150:
		if not _player._strike_pending and _player._attack_timer <= 0.16 and _player._can_buffer_attack():
			return
		await _ticks(1)


func _finish_dagger_input(previous: StringName, check_link := false) -> StringName:
	var saw_ready := false
	var view: Node3D = _player._weapon
	for frame in 170:
		await _ticks(1)
		saw_ready = saw_ready or view._main_animation.current_animation == &"paired_dagger_idle"
		if _player._strike_animation != previous and _player._clip_released and not _player._strike_pending:
			if check_link:
				_check(not saw_ready, "%s links from %s before the paired ready pose" % [
					_player._strike_animation, previous])
			return _player._strike_animation
	return &""


func _light_length(item: Dictionary) -> float:
	_player.update_equipment({"main_hand": item})
	return _player._weapon.attack_animation(false).length


func _check_support_pose(sword: Dictionary, base_id: String) -> void:
	var held := Items.training_weapon_preview(base_id)
	for stage in [2, 4]:
		_place({"main_hand": sword, "off_hand": held})
		var view: Node3D = _player._weapon
		view._process(0.03)
		var idle: Vector3 = view._offhand_pose.position
		var clip: StringName = view.attack_clip_name(false, stage)
		view.start_driven_swing(clip, false, 0.42)
		view._process(0.04)
		var swing: Vector3 = view._offhand_pose.position
		_check(view._main_animation.current_animation == clip and view._offhand_animation.current_animation == &"light"
			and swing.x < idle.x - 0.08 and swing.y < idle.y - 0.06,
			"%s uses its support pose during %s (%s → %s)" % [held.name, clip, idle, swing])


func _strike(stage: int, charge: bool, release_early: bool) -> void:
	for frame in range(160):
		if _player._attack_timer <= 0.0 and _player._can_buffer_attack():
			break
		await _ticks(1)
	_target.health = 1000.0
	_hits.clear()
	_volumes.clear()
	_player._next_chain_stage = stage
	_player._chain_time_left = 1.0
	_mouse(true)
	if charge:
		for frame in range(90):
			await _ticks(1)
			if release_early and _player.attack_charge_fraction() > 0.55:
				break
			if not release_early and not _hits.is_empty():
				break
	_mouse(false)
	await _ticks(65)


func _record_hit(enemy: Node3D, amount: float, _critical: bool) -> void:
	if enemy != _target:
		return
	_hits.append({"damage": amount, "hand": _player._strike_hand, "clip": _player._strike_animation})


func _record_volume(pose: Transform3D, _size: Vector3) -> void:
	_volumes.append(_player.get_aim_transform().affine_inverse() * pose.origin)


func _volumes_on_both_sides() -> bool:
	return _volumes.any(func(center: Vector3) -> bool: return center.x < -0.12) \
		and _volumes.any(func(center: Vector3) -> bool: return center.x > 0.12)


func _hit_matches(index: int, hand: StringName, damage: float) -> bool:
	return _hits.size() == 1 and _hits[index].hand == hand and is_equal_approx(_hits[index].damage, damage)


func _mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, name: String) -> bool:
	_checks += 1
	if condition:
		print("PASS  " + name)
	else:
		_failures += 1
		push_error("FAIL  %s | hits: %s | volumes: %d" % [name, _hits, _volumes.size()])
	return condition
