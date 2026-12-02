extends SceneTree
## Verifies equipped single-weapon clips and their enemy and solid-surface contacts.

const Game := preload("res://scenes/game/main.tscn")
const Items := preload("res://script/items/items.gd")
const AttackAnimation := preload("res://script/combat/attack_animation.gd")
const ChargeReturn := preload("res://scenes/player/charge_return.gd")
const CameraFeedback := preload("res://scenes/player/effects/camera/camera_feedback.gd")
const MeleeSweep := preload("res://scenes/player/melee_sweep.gd")
const WEAPONS := {
	"vigil_greatsword": Vector2i(3, 3), "pilgrim_cudgel": Vector2i(2, 2),
	"grave_hatchet": Vector2i(3, 3), "oath_blade": Vector2i(4, 3),
}
const SWORD_LIGHT_SEQUENCE: Array[StringName] = [&"light", &"light_2", &"light_3", &"light_4", &"light"]
const SWORD_HEAVY_SEQUENCE: Array[StringName] = [&"heavy", &"heavy_2", &"heavy_3", &"heavy"]
const SWORD_CHARGE_SEQUENCE: Array[StringName] = [&"charge", &"charge_2", &"charge_3", &"charge"]
const WALL_STAND := Vector3(0.0, 0.08, 1.0)

var _game: Node3D
var _player: CharacterBody3D
var _target: CharacterBody3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	_game.save_enabled = false
	root.add_child(_game)
	current_scene = _game
	_game.title_screen.training_requested.emit()
	await _ticks(3)
	_player = _game.player
	_game.training_roster.present()
	_game._spawn_training_enemy(0)
	_game._close_training_roster()
	for actor in _game._training_actors.get_children():
		if actor is CharacterBody3D:
			_target = actor
			_target.global_position = Vector3(0.0, 0.08, -3.0)
			_target.reset_physics_interpolation()
			_target.set_physics_process(false)
			break
	if not _check(is_instance_valid(_target), "Training target spawned"):
		_game.free()
		quit(1)
		return
	for base_id: String in WEAPONS:
		var item := Items.training_weapon_preview(base_id)
		_player.update_equipment({"main_hand": item})
		await _ticks(2)
		_check_idle(base_id)
		var stages: Vector2i = WEAPONS[base_id]
		for stage in range(1, stages.x + 1):
			_check_choreography(base_id, stage, false)
			await _strike(stage, false)
		for stage in range(1, stages.y + 1):
			_check_choreography(base_id, stage, true)
			await _strike(stage, true)
		if base_id == "oath_blade":
			await _check_sword_input()
		await _check_dual_idle(item)
	await _check_terrain()
	_game.free()
	await process_frame
	print("Weapon family animation: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _check_idle(base_id: String) -> void:
	var animator: AnimationPlayer = _player._weapon._main_animation
	var pose: Node3D = _player._weapon._main_pose
	var duration := animator.get_animation(&"idle").length
	var channels := ChargeReturn.capture_channels(animator, [&"idle"])
	var initial := _sample(animator, channels, &"idle", 0.0)
	var middle := _sample(animator, channels, &"idle", duration * 0.5)
	_check(not channels.is_empty() and _matching(initial, middle), base_id + " has a still authored ready pose")
	var ready := pose.transform
	_sample(animator, channels, &"RESET", 0.0)
	_check(pose.transform.is_equal_approx(ready), base_id + " reset shares the new ready pose")


func _check_choreography(base_id: String, stage: int, heavy: bool) -> void:
	var view: Node3D = _player._weapon
	var animator: AnimationPlayer = view._main_animation
	var clip: StringName = view.attack_clip_name(heavy, stage)
	if base_id == "oath_blade":
		var expected := SWORD_HEAVY_SEQUENCE[stage - 1] if heavy else SWORD_LIGHT_SEQUENCE[stage - 1]
		if not _check(clip == expected, "Oath Blade stage %d resolves %s" % [stage, expected]):
			return
	var label := "%s %s" % [base_id, clip]
	var animation := animator.get_animation(clip)
	var channels := ChargeReturn.capture_channels(animator, [&"idle", clip])
	if heavy:
		var charge := &"charge" if stage == 1 else StringName("charge_%d" % stage)
		if not _check(animator.has_animation(charge), label + " has its own windup"):
			return
		var windup := animator.get_animation(charge)
		channels = ChargeReturn.capture_channels(animator, [&"idle", charge, clip])
		var loaded := _sample(animator, channels, charge, windup.length)
		var release := _sample(animator, channels, clip, 0.0)
		_check(_matching(loaded, release), label + " joins the charge to the heavy across all rig channels")
	var ready := _sample(animator, channels, &"idle", 0.0)
	var markers := AttackAnimation.read(animation)
	_check(markers != null and markers.trace_start < markers.impact and markers.impact < markers.trace_end
		and markers.trace_start < markers.input_buffer, label + " has ordered strike markers")
	_check(_matching(ready, _sample(animator, channels, clip, animation.length)),
		label + " ends in the ready pose")
	if base_id == "oath_blade" and markers != null:
		_check(animation.has_marker(AttackAnimation.TERRAIN_START)
			and is_equal_approx(markers.terrain_start, markers.impact), label + " keeps the solid gate at Impact")
		_check_sword_motion(view, clip, markers)


func _check_sword_motion(view: Node3D, clip: StringName, markers: RefCounted) -> void:
	var start: PackedVector3Array = view.sample_blade(clip, markers.trace_start, Transform3D.IDENTITY)
	var finish: PackedVector3Array = view.sample_blade(clip, markers.trace_end, Transform3D.IDENTITY)
	var travel := finish[1] - start[1]
	var label := "Oath Blade %s blade travel %s" % [clip, travel]
	var impact: PackedVector3Array = view.sample_blade(clip, markers.impact, Transform3D.IDENTITY, false, false, true)
	var next: PackedVector3Array = view.sample_blade(clip, lerpf(markers.impact, markers.trace_end, 0.1),
		Transform3D.IDENTITY)
	var edge := (impact[3] - impact[2]).cross(impact[4]).normalized()
	var alignment := absf(edge.dot(impact[3].direction_to(next[1])))
	_check(alignment > 0.65, "Oath Blade %s leads with its own cutting edge at impact (%.3f)" % [clip, alignment])
	if clip == &"heavy_3":
		_check(travel.y < -0.6 and absf(travel.x) < absf(travel.y) * 0.55, label + " cuts down from overhead")
		return
	var leftward := clip in [&"light", &"light_3", &"heavy"]
	var diagonal := clip in [&"light_3", &"light_4"]
	_check(travel.x * (-1.0 if leftward else 1.0) > 0.45, label + " travels to the requested side")
	if diagonal:
		_check(travel.y < -0.28, label + " descends on the diagonal")
	else:
		_check(absf(travel.y) < absf(travel.x) * 0.55, label + " stays primarily lateral")


func _strike(stage: int, heavy: bool) -> void:
	_place_at_target()
	await _ticks(2)
	_player._next_chain_stage = stage
	_player._chain_time_left = 1.0
	var view: Node3D = _player._weapon
	var attack: StringName = view.attack_clip_name(heavy, stage)
	var hits: Array[float] = []
	var record := func(target: Node3D, _amount: float, _critical: bool) -> void:
		if target == _target and _player._strike_animation == attack:
			hits.append(_player._current_clip_time())
	_player.struck.connect(record)
	_mouse(true)
	if not heavy:
		_mouse(false)
	for tick in 130:
		await _ticks(1)
		if not hits.is_empty():
			break
	if heavy:
		_mouse(false)
	var marks := AttackAnimation.read(view.attack_animation(heavy, stage))
	_check(marks != null and hits.size() == 1 and hits[0] >= marks.trace_start - 0.001 and hits[0] <= marks.trace_end + 0.001,
		"%s %s contacts the Training target within its trace window" % [_player.weapon_type, attack])
	_player.struck.disconnect(record)


func _place_at_target() -> void:
	_target.max_health = 1000.0
	_target.health = 1000.0
	var feet := _target.global_position + Vector3(0.0, 0.06, 1.60)
	var aim: Vector3 = (_target.aim_point() - feet - Vector3.UP * 1.56).normalized()
	_player.place_at(feet, atan2(-aim.x, -aim.z), asin(aim.y))
	_player.restore_full()
	_player.stats.crit_chance = 0.0


func _check_sword_input() -> void:
	var swings: Array[StringName] = []
	var record := func(_message: String, cue: String) -> void:
		if cue == "swing":
			swings.append(_player._strike_animation)
	_player.feedback.connect(record)
	await _check_sword_light_links(swings)
	await _check_sword_expired_press(swings)
	await _check_sword_linked_charge(swings)
	await _check_sword_mixed_heavy(swings)
	await _check_sword_heavy_clock(swings)

	swings.clear()
	_place_at_target()
	await _ticks(2)
	var charges: Array[StringName] = []
	for index in SWORD_HEAVY_SEQUENCE.size():
		var ability: AbilityDefinition = _player._weapon_attack_ability(true)
		for tick in 160:
			if _player._ability_runtime.can_start(ability, _player.mana) and _player._can_buffer_attack():
				break
			await _ticks(1)
		_mouse(true)
		charges.append(await _wait_for_charge())
		var released := await _wait_for_swing(swings, index + 1)
		_mouse(false)
		await _ticks(1)
		if not released:
			break
	_check(charges == SWORD_CHARGE_SEQUENCE and swings == SWORD_HEAVY_SEQUENCE,
		"Oath Blade holds load and release left, right, down, then left")

	for commit: bool in [false, true]:
		swings.clear()
		_place_at_target()
		await _ticks(2)
		_player._next_chain_stage = 4
		_player._chain_time_left = 1.0
		_mouse(true)
		_check(await _wait_for_charge() == &"charge", "Sword light slot four loads the left heavy windup")
		if not commit:
			_mouse(false)
		var released := await _wait_for_swing(swings, 1)
		if commit:
			_mouse(false)
		var expected := &"heavy" if commit else &"light_4"
		var next_slot := 2 if commit else 1
		_check(released and swings[0] == expected and _player._next_chain_stage == next_slot,
			"Sword slot four resolves %s and advances to slot %d" % [expected, next_slot])
	_player.feedback.disconnect(record)


func _check_sword_light_links(swings: Array[StringName]) -> void:
	_place_at_target()
	await _ticks(2)
	var view: Node3D = _player._weapon
	var ready: Transform3D = view._main_pose.transform
	_mouse(true)
	_mouse(false)
	if not _check(await _wait_for_swing(swings, 1), "Oath Blade opens with a real light tap"):
		return
	for index in range(1, SWORD_LIGHT_SEQUENCE.size()):
		var outgoing: StringName = SWORD_LIGHT_SEQUENCE[index - 1]
		var incoming: StringName = SWORD_LIGHT_SEQUENCE[index]
		var timing: RefCounted = _player._strike_clip
		var gate := maxf(timing.trace_end, timing.input_buffer)
		var previous_time: float = _player._current_clip_time()
		var step: float = timing.length / (maxf(_player._clip_duration, 0.001) * Engine.physics_ticks_per_second)
		_check(previous_time < gate, "Oath Blade queues %s before the outgoing link gate" % incoming)
		_mouse(true)
		_mouse(false)
		var saw_ready := false
		for tick in 120:
			await _ticks(1)
			saw_ready = saw_ready or view._main_animation.current_animation == &"idle"
			if _player._strike_animation != outgoing:
				break
			previous_time = _player._current_clip_time()
		_check(_player._strike_animation == incoming and previous_time >= gate - step * 1.1
			and previous_time <= gate + step * 2.1,
			"Oath Blade %s starts at the %.3f s outgoing gate" % [incoming, gate])
		_check(not saw_ready and _sword_has_full_handoff(view, ready) and _player._clip_combo_entry > 0.0,
			"Oath Blade %s blends weapon, arm, and camera from follow-through" % incoming)
		if not await _wait_for_swing(swings, index + 1):
			break
	_check(swings == SWORD_LIGHT_SEQUENCE, "Oath Blade buffered taps cut left, right, left diagonal, right diagonal, then left")


func _check_sword_expired_press(swings: Array[StringName]) -> void:
	swings.clear()
	_place_at_target()
	await _ticks(2)
	var old_speed: float = _player.stats.attack_speed
	# Leave more than one buffer lifetime before the slowed clip reaches its link gate.
	_player.stats.attack_speed = -35.0
	_mouse(true)
	_mouse(false)
	await _ticks(2)
	_mouse(true)
	_mouse(false)
	var queued: Variant = _player.get("_melee_followup_time")
	_check(queued is float and is_equal_approx(queued, 0.50),
		"Oath Blade stores a fresh early tap for 0.50 s")
	await _ticks(ceili(0.50 * Engine.physics_ticks_per_second) + 2)
	_check(_player.get("_melee_followup_time") == 0.0 and swings.size() <= 1,
		"Oath Blade press retention elapses during the outgoing swing")
	await _ticks(90)
	_check(swings == [&"light"], "Oath Blade drops a tap that expires before its link gate")
	_player.stats.attack_speed = old_speed


func _check_sword_linked_charge(swings: Array[StringName]) -> void:
	swings.clear()
	_place_at_target()
	await _ticks(2)
	var view: Node3D = _player._weapon
	var ready: Transform3D = view._main_pose.transform
	_mouse(true)
	_mouse(false)
	if not await _wait_for_swing(swings, 1):
		return
	_mouse(true)
	var saw_ready := false
	for tick in 60:
		await _ticks(1)
		saw_ready = saw_ready or view._main_animation.current_animation == &"idle"
		if _player._charging_attack and view._main_animation.current_animation == &"charge_2":
			break
	_check(_player._charging_attack and not saw_ready and view._main_animation.current_animation == &"charge_2"
		and _sword_has_full_handoff(view, ready), "Oath Blade links a buffered hold into the right windup")
	_mouse(false)
	await _wait_for_swing(swings, 2)
	_check(swings == [&"light", &"light_2"], "Oath Blade converts an early linked release into the right light")


func _check_sword_mixed_heavy(swings: Array[StringName]) -> void:
	var tick_rate := float(Engine.physics_ticks_per_second)
	var heavy: AbilityDefinition = _player._weapon_attack_ability(true)
	var mana_at_heavy: Array[float] = []
	var record_commit := func(_message: String, cue: String) -> void:
		if cue == "swing" and _player._strike_animation == &"heavy_2":
			mana_at_heavy.append(_player.mana)
	_player.feedback.connect(record_commit)
	for release_kind in [&"manual", &"auto", &"guarded"]:
		swings.clear()
		mana_at_heavy.clear()
		_place_at_target()
		await _ticks(2)
		var mana_before: float = _player.mana
		_mouse(true)
		await _ticks(roundi(0.08 * tick_rate))
		_mouse(false)
		if release_kind == &"auto":
			for tick in ceili(1.0 * tick_rate):
				if _player._can_link_authored_melee():
					break
				await _ticks(1)
			_check(_player._can_link_authored_melee(), "Oath Blade opens the outgoing link for a fresh held press")
		else:
			await _ticks(roundi(0.10 * tick_rate))
			_check(_player._strike_animation == &"light" and swings.is_empty(),
				"Oath Blade receives the held press before the opener's trace")
		_mouse(true)
		var charge_tick := -1
		for tick in ceili(0.90 * tick_rate):
			await _ticks(1)
			if _player._charging_attack:
				charge_tick = tick + 1
				break
		_check(charge_tick > 0 and _player._strike_animation == &"heavy_2",
			"A light opener routes a new held press into the right heavy wind-up")
		if release_kind == &"auto":
			_check(charge_tick in [1, 2], "An open sword link accepts a fresh press within two ticks")
			await _wait_for_swing(swings, 2)
			await _ticks(ceili(1.55 * tick_rate))
			_mouse(false)
		else:
			await _ticks(roundi(0.36 * tick_rate))
			_check(_player._charging_attack and swings == [&"light"],
				"The linked right heavy winds up without an automatic release at 0.36 s")
			_mouse(false)
			if release_kind == &"guarded":
				_check(_player._charging_attack, "The physical release waits for Heavy Ready")
				_mouse(true, MOUSE_BUTTON_RIGHT)
				await _ticks(2)
				_check(_player.is_blocking() and not _player._charging_attack,
					"Guard cancels the deferred sword heavy")
				_mouse(false, MOUSE_BUTTON_RIGHT)
				await _ticks(ceili(0.80 * tick_rate))
				_check(swings == [&"light"] and mana_at_heavy.is_empty() and is_equal_approx(mana_before, _player.mana),
					"The cancelled release cannot land or spend Mana after guard drops")
				continue
			await _wait_for_swing(swings, 2)
		_check(swings == [&"light", &"heavy_2"] and mana_at_heavy.size() == 1
				and is_equal_approx(mana_before - mana_at_heavy[0], heavy.mana_cost),
			("Holding" if release_kind == &"auto" else "Releasing") + " after the light produces one Right Heavy at one Mana cost")
	_player.feedback.disconnect(record_commit)


func _sword_has_full_handoff(view: Node3D, ready: Transform3D) -> bool:
	var channels: Array = view._main_transition_channels
	var has_followthrough := channels.any(func(channel: ChargeReturn.Channel) -> bool:
		return channel.node == view._main_pose and not channel.initial.is_equal_approx(ready))
	return (has_followthrough
		and channels.any(func(channel: ChargeReturn.Channel) -> bool: return channel.bone >= 0)
		and channels.any(func(channel: ChargeReturn.Channel) -> bool: return channel.node == view._camera_motion_marker))


func _check_sword_heavy_clock(swings: Array[StringName]) -> void:
	var tick_rate := float(Engine.physics_ticks_per_second)
	for stage in [1, 2]:
		swings.clear()
		_place_at_target()
		await _ticks(2)
		_player._next_chain_stage = stage
		_player._chain_time_left = 1.0
		_mouse(true)
		var elapsed := 0.0
		while elapsed < 1.25:
			await _ticks(1)
			elapsed += 1.0 / tick_rate
			if _player._charging_attack and _player.attack_charge_fraction() >= _player._manual_charge_release_phase:
				break
		var ready := 0.55 if stage == 1 else 0.65
		_check(absf(elapsed - ready) <= 2.5 / tick_rate and swings.is_empty(),
			"Oath Blade heavy %d reaches manual readiness at %.2f s (%.3f s observed)" % [stage, ready, elapsed])
		_mouse(false)
		await _wait_for_swing(swings, 1)
		_check(swings == [SWORD_HEAVY_SEQUENCE[stage - 1]],
			"Oath Blade heavy %d releases manually before a full hold" % stage)

	swings.clear()
	_place_at_target()
	await _ticks(2)
	_mouse(true)
	var held_seconds := 0.0
	while held_seconds < 1.5:
		await _ticks(1)
		held_seconds += 1.0 / tick_rate
		if not _player._charging_attack and held_seconds > 0.5:
			break
	_check(absf(held_seconds - 1.0) <= 2.5 / tick_rate,
		"Oath Blade auto-releases a full hold at 1.00 s (%.3f s observed)" % held_seconds)
	await _ticks(185)
	_mouse(false)
	_check(swings == [&"heavy"], "Holding through the swing supplies no fresh combo press")


func _wait_for_swing(swings: Array[StringName], count: int) -> bool:
	for tick in 150:
		await _ticks(1)
		if swings.size() >= count:
			return true
	return false


func _wait_for_charge() -> StringName:
	for tick in 150:
		await _ticks(1)
		if _player.attack_charge_fraction() > 0.10:
			return _player._weapon._main_animation.current_animation
	return &""


func _check_dual_idle(item: Dictionary) -> void:
	if _player.weapon_type.ends_with("2h"):
		return
	_player.update_equipment({"main_hand": item, "off_hand": Items.training_weapon_preview("crypt_knife")})
	await _ticks(2)
	var view: Node3D = _player._weapon
	_check(view.clip_for_hand(&"idle", false) == &"dual_idle" and view.clip_for_hand(&"idle", true) == &"idle",
		"%s selects its existing paired stance alongside the dagger" % item.type)
	_player.update_equipment({"main_hand": Items.training_weapon_preview("crypt_knife"), "off_hand": item})
	await _ticks(2)
	_check(view.clip_for_hand(&"idle", false) == &"idle" and view.clip_for_hand(&"idle", true) == &"dual_idle",
		"%s selects its existing paired stance as the off-hand weapon" % item.type)


func _check_terrain() -> void:
	var arena: Node3D = _game.training_ground
	_game._set_training_melee_contact_preset(true, false)
	var wall := StaticBody3D.new()
	wall.collision_layer = MeleeSweep.WORLD_LAYER
	wall.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.4, 2.3, 0.10)
	collider.shape = shape
	wall.add_child(collider)
	arena.add_child(wall)
	wall.global_position = WALL_STAND + Vector3(0.0, 1.15, -0.94)
	var pillar: Node3D = arena.get_node("EastPillar/StaticBody3D2")
	var pillar_stand := Vector3(pillar.global_position.x, arena.spawn_position.y, pillar.global_position.z - 2.31)
	for base_id: String in WEAPONS:
		_player.update_equipment({"main_hand": Items.training_weapon_preview(base_id)})
		var stages: Vector2i = WEAPONS[base_id]
		for stage in range(1, stages.x + 1):
			await _expect_terrain_stop(WALL_STAND, 0.0, stage, false, "close wall")
		for stage in range(1, stages.y + 1):
			await _expect_terrain_stop(WALL_STAND, 0.0, stage, true, "close wall")
		await _expect_terrain_stop(pillar_stand, PI, 1, false, "East Pillar")
		await _expect_terrain_stop(pillar_stand, PI, 1, true, "East Pillar")

	var graze := await _terrain_strike(pillar_stand, PI + deg_to_rad(70.0), 1, false)
	_check(graze.finished and graze.stop < 0.0, "The Oath Blade carries through a pillar beside its cut")
	await _check_withdrawal()
	var wall_center := wall.global_position
	wall.global_position.z = WALL_STAND.z - _furthest_blade_point() - 0.20
	var distant := await _terrain_strike(WALL_STAND, 0.0, 1, false)
	_check(distant.finished and not distant.surface and distant.stop < 0.0,
		"Enemy reach assistance cannot stop the Oath Blade on an out-of-reach wall")
	wall.global_position = wall_center
	_game._set_training_melee_contact_preset(false, false)
	var carry := await _terrain_strike(WALL_STAND, 0.0, 1, false)
	_check(carry.finished and carry.surface and carry.stop < 0.0 and not carry.camera_stop,
		"Carry Through still presents the solid impact and finishes the cut without a stop")
	wall.free()


func _expect_terrain_stop(stand: Vector3, heading: float, stage: int, heavy: bool, location: String) -> void:
	var view: Node3D = _player._weapon
	var animation: Animation = view.attack_animation(heavy, stage)
	var markers := AttackAnimation.read(animation)
	var clip: StringName = view.attack_clip_name(heavy, stage)
	var label := "%s %s at the %s" % [_player.weapon_type, clip, location]
	var result := await _terrain_strike(stand, heading, stage, heavy)
	_check(result.finished and result.surface and result.stop >= markers.impact - 0.001
		and result.stop <= markers.trace_end + 0.001, "%s stops during the visible cut (%.3f, expected %.3f–%.3f)"
		% [label, result.stop, markers.impact, markers.trace_end])
	_check(result.settled, label + " returns from the contact pose to the ready stance")
	_check(result.camera_stop and result.aim_aligned, label + " kicks the view without changing aim")


func _check_withdrawal() -> void:
	_player.place_at(WALL_STAND, 0.0)
	await _ticks(4)
	var aim: Transform3D = _player.get_aim_transform()
	var behind := PackedVector3Array([aim * Vector3(0.0, 0.0, -1.02), aim * Vector3(0.0, 0.0, -1.56)])
	var in_front := PackedVector3Array([aim * Vector3(0.0, 0.0, -0.26), aim * Vector3(0.0, 0.0, -0.80)])
	behind.append_array(behind.duplicate())
	in_front.append_array(in_front.duplicate())
	var sweep := MeleeSweep.new("sword_1h", false, _player.get_rid(), aim)
	sweep.trace_contact_sweep(_player.get_world_3d().direct_space_state, aim, aim, behind, in_front,
		{"physical_terrain": true, "solid_size": Vector2(0.10, 0.07), "solid_start": 0.42})
	_check(not sweep.take_terrain_contacts().any(func(hit: Dictionary) -> bool: return hit.can_stop),
		"An already-occluded blade withdrawing through the wall does not register a new stop")


func _furthest_blade_point() -> float:
	var view: Node3D = _player._weapon
	var clip: StringName = view.attack_clip_name(false)
	var markers := AttackAnimation.read(view.attack_animation(false))
	var furthest := 0.0
	for step in range(33):
		var time := lerpf(markers.trace_start, markers.trace_end, float(step) / 32)
		var blade: PackedVector3Array = view.sample_blade(clip, time, Transform3D.IDENTITY)
		for point in blade:
			furthest = maxf(furthest, -point.z)
	return furthest


func _terrain_strike(stand: Vector3, heading: float, stage: int, heavy: bool) -> Dictionary:
	_player.place_at(stand, heading)
	_player.restore_full()
	await _ticks(4)
	_player._next_chain_stage = stage
	_player._chain_time_left = 1.0
	var view: Node3D = _player._weapon
	var clip: StringName = view.attack_clip_name(heavy, stage)
	var animation: Animation = view.attack_animation(heavy, stage)
	var aim: Basis = _player.get_aim_transform().basis
	var ready: Transform3D = view._main_pose.transform
	var result := {"stop": -1.0, "finished": false, "surface": false, "aim_aligned": true,
		"camera_stop": false, "settled": false}
	_mouse(true)
	if not heavy:
		_mouse(false)
	for tick in 160:
		await _ticks(1)
		if _player._strike_animation != clip or not _player._clip_released:
			continue
		if view._rebound != null:
			result.stop = view._display_phase * animation.length
		result.camera_stop = _player.camera._shake_priority == CameraFeedback.ShakePriority.WEAPON_STOP
		result.aim_aligned = _player.get_aim_transform().basis.is_equal_approx(aim)
		result.surface = _player._clip_outcome.get("world_contact", false)
		if not _player._strike_pending:
			result.finished = true
			break
	if heavy:
		_mouse(false)
	if result.stop >= 0.0:
		await _ticks(66)
		result.settled = view._rebound == null and view._main_pose.transform.is_equal_approx(ready)
	return result


func _sample(animator: AnimationPlayer, channels: Array, clip: StringName, time: float) -> Array[Transform3D]:
	animator.play(clip)
	animator.seek(time, true, true)
	var result: Array[Transform3D] = []
	for channel in channels:
		result.append(channel.read())
	return result


func _matching(first: Array[Transform3D], second: Array[Transform3D]) -> bool:
	for index in first.size():
		var a := first[index]
		var b := second[index]
		if a.origin.distance_to(b.origin) > 0.002:
			return false
		if a.basis.orthonormalized().get_rotation_quaternion().angle_to(
				b.basis.orthonormalized().get_rotation_quaternion()) > 0.012:
			return false
	return true


func _mouse(pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL " + description)
	return condition
