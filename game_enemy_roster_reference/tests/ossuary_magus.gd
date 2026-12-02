extends SceneTree
## Verifies the F1 Magus, its authored channel and independently placed meteor impacts.

const Game := preload("res://scenes/game/main.tscn")
const Enemy := preload("res://shared/combat/enemies/enemy.gd")
const Projectile := preload("res://shared/combat/effects/enemy_projectile.gd")
const ORIGINAL_MAGUS := 55
const TRIPO_MAGUS := 56
const MAGUS_NAMES := {ORIGINAL_MAGUS: "Ossuary Magus", TRIPO_MAGUS: "Ossuary Magus (Tripo)"}
const BOLT := &"ossuary_magus_bolt"
const METEOR := &"ossuary_magus_meteor"
const CENTER := Vector3(0.0, 0.08, 0.0)
const CHANNEL := &"Channel_ossuary_magus_meteor"
const CHANNEL_INTRO := &"ChannelIntro_ossuary_magus_meteor"
const TRIPO_BOLT_WINDUP_SCALE := 0.675
const TRIPO_BOLT_STRIKE_SECONDS := 0.375
const TRIPO_CHANNEL_INTRO_SECONDS := 1.0 / 3.0
const STRAFE_DISTANCE := 1.85
const LONG_MOVE := Vector3(-5.3, 0.0, 0.45)

var _game: Node3D
var _archetype := ORIGINAL_MAGUS
var _checks := 0
var _failures := 0
var _traces: Array[Dictionary] = []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--archetype="):
			var value := argument.trim_prefix("--archetype=")
			_archetype = value.to_int() if value.is_valid_int() else -1
	_run.call_deferred()


func _run() -> void:
	if not MAGUS_NAMES.has(_archetype):
		push_error("Choose Magus archetype 55 or 56.")
		quit(1)
		return
	_game = Game.instantiate()
	_game.save_enabled = false
	root.add_child(_game)
	_game.title_screen.training_requested.emit()
	await _ticks(5)
	var magus := await _spawn(BOLT)
	if magus != null:
		_check_rig(magus)
		await _check_bolt(magus)
		magus = await _spawn(METEOR)
		if magus != null:
			await _check_storm(magus)
		magus = await _spawn(METEOR)
		if magus != null:
			await _check_cancellation(magus, false)
		magus = await _spawn(METEOR)
		if magus != null:
			await _check_cancellation(magus, true)
	_game.free()
	await _ticks(2)
	print("%s: %d checks, %d failures" % [MAGUS_NAMES[_archetype], _checks, _failures])
	quit(0 if _failures == 0 else 1)


func _spawn(ability: StringName) -> Enemy:
	_game._reset_training_combat()
	_game._training_actors.rotation.y = deg_to_rad(38.0)
	_game._combat_events.clear()
	_traces.clear()
	_game.player.place_at(CENTER + Vector3.FORWARD * 7.0)
	_game.player.restore_full()
	_game.player.stats.dodge_chance = 0.0
	await _ticks(4)
	await _tap(KEY_F1)
	var card := _game.training_roster.find_child("Enemy%d" % _archetype, true, false) as Button
	if not _check(_game.training_roster.is_open() and card != null,
			"F1 lists %s at ID %d" % [MAGUS_NAMES[_archetype], _archetype]):
		return null
	card.grab_focus()
	await _tap(KEY_ENTER)
	for child in _game._training_actors.get_children():
		var actor := child as Enemy
		if actor == null or actor.archetype_id != _archetype:
			continue
		_check(actor.display_name == MAGUS_NAMES[_archetype] and actor._abilities_by_id.has(String(BOLT))
			and actor._abilities_by_id.has(String(METEOR)), "F1 spawns the Magus with both authored spells")
		actor.global_position = CENTER
		actor.reset_physics_interpolation()
		# Isolate one move while keeping native attack admission and the full cast driver.
		actor._patterns.assign([String(ability)])
		actor.set_ability_trace(_traces.append)
		actor.engage_player()
		return actor
	_check(false, "Selecting the Magus card spawns the matching actor")
	return null


func _check_rig(magus: Enemy) -> void:
	var model := magus.get_node("Model")
	var rig := model.get_node_or_null("Rig")
	var animator := model.get_node_or_null("Rig/AnimationPlayer") as AnimationPlayer
	var basename := "ossuary_magus_tripo" if _archetype == TRIPO_MAGUS else "ossuary_magus"
	var actor_path := "res://scenes/enemies/%s/%s" % [basename, basename]
	var motion := (animator.get_animation_library(&"")
		if animator != null and animator.has_animation_library(&"") else null)
	_check(magus.scene_file_path == actor_path + ".tscn"
		and magus.get_script().resource_path == actor_path + "_ai.gd"
		and rig != null and rig.scene_file_path == actor_path.get_base_dir().path_join("models").path_join(basename + ".glb")
		and motion != null and motion.resource_path == actor_path + "_motion.tres",
		"The selected Magus uses its own scene, AI, imported rig and motion library")
	if _archetype == TRIPO_MAGUS:
		_check(not bool(magus.definition().get("spawn_in_pool", true)),
			"The Tripo Magus is excluded from random recruitment")
	var names := ["Idle", "Walk", "Windup_" + BOLT, "Strike_" + BOLT, str(CHANNEL)]
	_check(animator != null and names.all(func(clip: String) -> bool:
		return animator.has_animation(clip) and animator.get_animation(clip).get_track_count() > 0),
		"The imported rig has separate idle, walk, bolt and Gravefall channel clips")
	_check(model._attack_clips.has(BOLT)
		and not model._motion.is_empty() and int(magus.get("_cast_hand")) >= 0
		and int(magus.get("_staff_head")) >= 0, "Combat binds the bolt pair and both spell sockets")
	var channel := _channel_clip(magus)
	_check(channel != null and channel.loop_mode == Animation.LOOP_LINEAR and _channel_has_motion(channel),
		"The Gravefall channel is authored as a moving loop")


func _check_bolt(magus: Enemy) -> void:
	var vitality: float = _game.player.life + _game.player.ward
	var socket := &"StaffHead" if _archetype == TRIPO_MAGUS else &"CastHand"
	var cast_ticks: Dictionary = {}
	var grip_samples: Array[Dictionary] = []
	var idle_station := INF
	if _archetype == TRIPO_MAGUS:
		magus._model.animate(0.0, 0.0, 0.0, -1.0)
		idle_station = _staff_grip_station(magus._model._skeleton)
	magus.combat_event.connect(func(event: Dictionary) -> void:
		if event.get("ability_id") != BOLT:
			return
		var kind: StringName = event.get("kind", &"")
		if kind == &"cast_start" or kind == &"cast_end":
			cast_ticks[kind] = Engine.get_physics_frames()
		if kind == &"cast_start" and _archetype == TRIPO_MAGUS:
			_capture_bolt_grip.call_deferred(magus, grip_samples))
	await _tap(KEY_F1)
	await _check_bolt_charge_socket(magus, socket)
	if not _check(await _wait_for(&"cast_end", BOLT, 175), "Necrotic Bolt releases through live AI"):
		return
	_check_bolt_windup_time(magus, cast_ticks)
	var active := 0
	for child in _game._training_actors.get_children():
		var shot := child as Projectile
		if shot != null and shot.in_flight() and shot.get_node("Bolt/Core").is_visible_in_tree():
			active += 1
	_check(active == 1, "One visible pooled bolt leaves the Magus")
	# The live driver fires from the final windup before advancing the release pose.
	magus._model.animate(0.0, 0.0, 1.0, -1.0)
	var skeleton := magus._model._skeleton as Skeleton3D
	skeleton.force_update_all_bone_transforms()
	var origin := _bone_location(skeleton, socket)
	if _archetype == TRIPO_MAGUS:
		var grip := _bone_location(skeleton, &"Staff")
		var shoulder := _bone_location(skeleton, &"upper_arm.L")
		var elbow := _bone_location(skeleton, &"forearm.L")
		var wrist := _bone_location(skeleton, &"hand.L")
		var forward := -magus.global_basis.z.normalized()
		var upper_arm := (elbow - shoulder).normalized()
		var forearm := (wrist - elbow).normalized()
		var staff := (origin - grip).normalized()
		_check(upper_arm.angle_to(forearm) <= deg_to_rad(10.0) and forearm.dot(staff) >= 0.94
			and staff.dot(forward) >= 0.88 and (wrist - shoulder).dot(forward) >= 0.39,
			"The Tripo Magus points the staff along its straight, extended arm at bolt release")
		_check_bolt_grip_roll(magus, skeleton, shoulder, wrist)
		_check_bolt_finger_wrap(skeleton, grip, origin)
	await _check_bolt_strike_time(magus, int(cast_ticks.get(&"cast_end", -1)))
	if _archetype == TRIPO_MAGUS:
		_check_bolt_grip_station(idle_station, grip_samples)
	magus.set_physics_process(false)
	await _ticks(75)
	_check(_traces.size() == 1 and _traces[0].get("shape") == "line" and _traces[0].get("hit", false)
		and _game.player.life + _game.player.ward < vitality and _saw(&"damage", BOLT),
		"The bolt collides with the player and deals damage once")
	_check(_traces.size() == 1 and origin.is_finite()
		and origin.distance_to(_traces[0].get("origin", Vector3.INF)) < 0.05,
		"The live projectile launches from the posed %s socket" % socket)


func _check_bolt_windup_time(magus: Enemy, ticks: Dictionary) -> void:
	var authored: float = magus._attack_profiles[str(BOLT)]["windup"]
	var windup := authored * magus._windup_multiplier
	if _archetype == TRIPO_MAGUS:
		windup *= TRIPO_BOLT_WINDUP_SCALE
	if magus.affixes.has("quick"):
		windup *= 0.91
	if magus._enraged():
		windup *= 0.90
	windup = maxf(minf(0.35, authored), windup) / magus._attack_speed_factor()
	var second := Engine.physics_ticks_per_second
	var elapsed := int(ticks.get(&"cast_end", -1)) - int(ticks.get(&"cast_start", -1))
	_check(ticks.size() == 2 and absi(elapsed - ceili(windup * second)) <= 2,
		"Live bolt windup takes its expected %.3f seconds (%d ticks)" % [windup, elapsed])


func _check_bolt_strike_time(magus: Enemy, release_tick: int) -> void:
	var second := Engine.physics_ticks_per_second
	var expected := TRIPO_BOLT_STRIKE_SECONDS if _archetype == TRIPO_MAGUS else Enemy.STRIKE_CLIP_SECONDS
	var sample_count := 0
	var terminal_seen := false
	for tick in ceili(second * expected) + 10:
		if magus._strike_time < 0.0:
			break
		sample_count += 1
		terminal_seen = terminal_seen or is_equal_approx(magus._strike_progress(), 1.0)
		await _ticks(1)
	var elapsed := Engine.get_physics_frames() - release_tick
	_check(release_tick >= 0 and sample_count > 0 and magus._strike_time < 0.0
		and absi(elapsed - ceili(expected * second)) <= 2 and (_archetype != TRIPO_MAGUS or terminal_seen),
		"Live bolt release takes its expected %.3f seconds (%d ticks)" % [expected, elapsed])


func _capture_bolt_grip(magus: Enemy, samples: Array[Dictionary]) -> void:
	var windup: float = magus._attack_profiles[str(BOLT)]["windup"]
	var span := windup + TRIPO_BOLT_STRIKE_SECONDS + 0.15
	for tick in ceili(Engine.physics_ticks_per_second * span):
		if not is_instance_valid(magus):
			return
		var charging := magus._attack_phase == Enemy.AttackPhase.WINDUP
		if not charging and magus._strike_time < 0.0:
			return
		samples.append({
			"charging": charging,
			"station": _staff_grip_station(magus._model._skeleton),
		})
		await _ticks(1)


func _check_bolt_grip_station(idle_station: float, samples: Array[Dictionary]) -> void:
	var largest_shift := 0.0
	var charge_samples := 0
	for sample in samples:
		if sample.charging:
			charge_samples += 1
		largest_shift = maxf(largest_shift, absf(float(sample.station) - idle_station))
	_check(is_finite(idle_station) and charge_samples > 0 and samples.size() > charge_samples
		and largest_shift <= 0.075,
		"The Tripo bolt keeps its idle grip through the live charge and release (shift %.3f m, %d poses)"
		% [largest_shift, samples.size()])


func _staff_grip_station(skeleton: Skeleton3D) -> float:
	skeleton.force_update_all_bone_transforms()
	var root := _bone_location(skeleton, &"Staff")
	var shaft := (_bone_location(skeleton, &"StaffHead") - root).normalized()
	# Average the four middle joints so wrist hinging can move individual digits.
	var center := (_bone_location(skeleton, &"index2.L") + _bone_location(skeleton, &"middle2.L")
		+ _bone_location(skeleton, &"ring2.L") + _bone_location(skeleton, &"pinky2.L")) * 0.25
	return (center - root).dot(shaft)


func _check_bolt_grip_roll(magus: Enemy, skeleton: Skeleton3D, shoulder: Vector3, wrist: Vector3) -> void:
	var palm_width := _bone_location(skeleton, &"index1.L") - _bone_location(skeleton, &"pinky1.L")
	var palm_length := _bone_location(skeleton, &"middle1.L") - wrist
	var palm_normal := palm_length.cross(palm_width).normalized()
	var across_body := magus.global_basis.x.normalized()
	var chest := _bone_location(skeleton, &"chest")
	var inward := across_body * signf((chest - shoulder).dot(across_body))
	var alignment := palm_normal.dot(inward)
	_check(alignment >= 0.75, "The Tripo staff-holding palm faces the body centerline (dot %.3f)" % alignment)


func _check_bolt_finger_wrap(skeleton: Skeleton3D, staff_root: Vector3, staff_head: Vector3) -> void:
	# The Tripo staff foot extends 1.14 m behind the bone root, and StaffHead is 0.674 m ahead.
	var staff_foot := staff_root - (staff_head - staff_root) * 1.70
	var wraps := true
	var furthest := 0.0
	for finger: String in ["index", "middle", "ring", "pinky"]:
		var base := _bone_location(skeleton, StringName(finger + "1.L"))
		var middle := _bone_location(skeleton, StringName(finger + "2.L"))
		var distal_index := skeleton.find_bone(StringName(finger + "3.L"))
		if not base.is_finite() or not middle.is_finite() or distal_index < 0:
			_check(false, "The Tripo bolt pose has live %s joints" % finger)
			return
		var distal_pose := skeleton.get_bone_global_pose(distal_index)
		var distal := skeleton.to_global(distal_pose.origin)
		# The imported skeleton omits bone tails. Estimate the final pad from the preceding segment.
		var distal_axis := (skeleton.global_basis * distal_pose.basis.y).normalized()
		var tip := distal + distal_axis * middle.distance_to(distal) * 0.75
		var contact := Geometry3D.get_closest_points_between_segments(distal, tip, staff_foot, staff_head)
		var base_radial := base - Geometry3D.get_closest_point_to_segment(base, staff_foot, staff_head)
		var distal_radial := distal - Geometry3D.get_closest_point_to_segment(distal, staff_foot, staff_head)
		furthest = maxf(furthest, contact[0].distance_to(contact[1]))
		wraps = wraps and base_radial.angle_to(distal_radial) >= deg_to_rad(45.0)
	_check(wraps and furthest <= 0.045,
		"Four fingers curl around the held shaft at bolt release (furthest distal segment %.3f m)" % furthest)


func _check_bolt_charge_socket(magus: Enemy, socket: StringName) -> void:
	for frame in 175:
		if magus._attack_phase == Enemy.AttackPhase.WINDUP and magus._windup_pose >= 0.62:
			var glow := magus.get_node("CastLight") as Node3D
			var skeleton := magus._model._skeleton as Skeleton3D
			skeleton.force_update_all_bone_transforms()
			var expected := _bone_location(skeleton, socket)
			_check(glow.is_visible_in_tree() and expected.is_finite()
				and glow.global_position.distance_to(expected) < 0.025,
				"The bolt charge follows the posed %s socket" % socket)
			return
		await _ticks(1)
	_check(false, "The bolt reaches its visible casting pose")


func _check_storm(magus: Enemy) -> void:
	var timing := _meteor_timing(magus)
	var interval: float = timing.interval
	var warning_seconds: float = timing.warning
	var count: int = timing.count
	var duration := interval * count
	var second := Engine.physics_ticks_per_second
	var start_ticks: Array[int] = []
	var end_ticks: Array[int] = []
	var marks: Array[Dictionary] = []
	var immediate: Array[bool] = []
	var intro_samples: Array[Dictionary] = []
	magus.combat_event.connect(func(event: Dictionary) -> void:
		if event.get("ability_id") != METEOR:
			return
		var tick := Engine.get_physics_frames()
		if event.get("kind") == &"cast_start":
			start_ticks.append(tick)
			_observe_channel_start.call_deferred(magus, immediate, marks, tick)
			if _archetype == TRIPO_MAGUS:
				_capture_channel_intro.call_deferred(magus, intro_samples)
		elif event.get("kind") == &"cast_end":
			end_ticks.append(tick))
	# Keep the real player alive for all ten hits without altering spell damage.
	_game.player.stats.max_health = maxf(_game.player.stats.max_health, 90.0)
	_game.player.restore_full()
	var storm := await _begin_storm(magus)
	if storm == null:
		return
	var landings: Array[Dictionary] = []
	storm.connect(&"meteor_landed", func(point: Vector3, hit: bool) -> void:
		landings.append({"point": point, "hit": hit, "tick": Engine.get_physics_frames()}))
	_check(immediate == [true] and end_ticks.is_empty(),
		"Gravefall enters its channel on the cast-start tick with zero windup")
	_check(not storm.has_node("Boundary"), "Gravefall has no purple field boundary")
	var target: Vector3 = _game.player.global_position
	var caster_position := magus.global_position
	var meteor := storm.get_node_or_null("Meteor") as Node3D
	var warning := storm.get_node_or_null("ImpactWarning") as Node3D
	if not _check(meteor != null and warning != null and marks.size() == 1
			and _distance(marks[0].point, target) < 0.15
			and await _wait_for_meteor(meteor, ceili(warning_seconds * second)),
			"The first red warning marks the current player when the channel starts"):
		return
	var ember_start := meteor.global_position
	var warning_start := warning.global_position
	var first_mark: Vector3 = marks[0].point
	var sidestep := target + Vector3.RIGHT * STRAFE_DISTANCE
	var vitality: float = _game.player.life + _game.player.ward
	var facing_before := _ground_offset(-magus.global_basis.z).normalized()
	_game.player.place_at(sidestep)
	await _ticks(clampi(floori(warning_seconds * second * 0.25), 1, 10))
	_check(meteor.is_visible_in_tree() and warning.is_visible_in_tree()
		and meteor.global_position.y < ember_start.y
		and absf(meteor.global_position.x - ember_start.x) < 0.15
		and _distance(warning.global_position, warning_start) < 0.025
		and _distance(storm.impact_origin(), first_mark) < 0.025,
		"The ember keeps descending toward the locked warning after the player moves")
	if _archetype == TRIPO_MAGUS:
		var toward_player := _ground_offset(_game.player.global_position - magus.global_position).normalized()
		var facing_after := _ground_offset(-magus.global_basis.z).normalized()
		var initial_error := facing_before.angle_to(toward_player)
		_check(initial_error > 0.15 and facing_after.angle_to(toward_player) < initial_error * 0.55
			and _distance(magus.global_position, caster_position) < 0.06
			and _distance(storm.impact_origin(), first_mark) < 0.025,
			"The planted Tripo Magus turns toward the moved player while the meteor mark stays fixed")
	# At equal warning and interval, the next mark can occur on the first landing's tick.
	var far_target := target + LONG_MOVE
	_game.player.place_at(far_target)
	for frame in ceili(warning_seconds * second) + 4:
		if not landings.is_empty():
			break
		await _ticks(1)
	_check(not landings.is_empty() and not landings[0].hit
		and _distance(landings[0].point, first_mark) < 0.025
		and _game.player.life + _game.player.ward >= vitality and not _saw(&"damage", METEOR),
		"A sideways move after the warning dodges the first impact at the original mark")
	var observe_mark := func() -> void:
		if is_instance_valid(storm) and marks.size() == landings.size():
			var point: Vector3 = storm.impact_origin()
			if point.is_finite():
				marks.append({"point": point, "tick": Engine.get_physics_frames()})
	await _check_channel_until_end(magus, caster_position, end_ticks, duration, warning_seconds, observe_mark)
	if _archetype == TRIPO_MAGUS:
		_check_channel_intro(magus, intro_samples)
	_check(marks.size() == count and landings.size() == count and _traces.size() == count,
		"Exactly %d independent marks and impacts resolve through the live combat trace" % count)
	_check(marks.size() == count and start_ticks.size() == 1 and _has_cadence(marks, start_ticks[0], interval),
		"Marks begin immediately and sample the player every %.2f seconds" % interval)
	_check(landings.size() == count and marks.size() == count
		and _check_locked_impacts(marks, landings, far_target, warning_seconds),
		"Later meteors mark the new position beyond the former field and hit there after each warning")
	_check(end_ticks.size() == 1 and start_ticks.size() == 1
		and absi(end_ticks[0] - start_ticks[0] - roundi(second * duration)) <= 1,
		"The channel lasts its authored %.2f seconds and ends after the final landing" % duration)
	await _ticks(second)
	_check(not is_instance_valid(storm) and magus._model._active_channel < 0 and _traces.size() == count,
		"The channel, warnings and ember clear after the last impact")


func _observe_channel_start(magus: Enemy, immediate: Array[bool], marks: Array[Dictionary], tick: int) -> void:
	var storm := magus.get("_storm") as Node3D
	immediate.append(storm != null and storm.is_active() and Engine.get_physics_frames() == tick
		and magus._attack_phase == Enemy.AttackPhase.CHANNEL and is_zero_approx(magus._windup_total)
		and magus._model._active_channel >= 0)
	if storm != null:
		var point: Vector3 = storm.impact_origin()
		if point.is_finite():
			marks.append({"point": point, "tick": Engine.get_physics_frames()})


func _begin_storm(magus: Enemy) -> Node3D:
	await _tap(KEY_F1)
	if not _check(await _wait_for(&"cast_start", METEOR, 175), "Gravefall starts through live AI"):
		return null
	var storm := magus.get("_storm") as Node3D
	return storm if _check(storm != null and storm.is_active(), "The cast owns one active rain") else null


func _wait_for_meteor(meteor: Node3D, timeout: int) -> bool:
	for frame in timeout:
		if meteor.is_visible_in_tree():
			return true
		await _ticks(1)
	return false


func _channel_clip(magus: Enemy) -> Animation:
	return _named_clip(magus, CHANNEL)


func _named_clip(magus: Enemy, name: StringName) -> Animation:
	var animator := magus.get_node_or_null("Model/Rig/AnimationPlayer") as AnimationPlayer
	return animator.get_animation(name) if animator != null and animator.has_animation(name) else null


func _capture_channel_intro(magus: Enemy, samples: Array[Dictionary]) -> void:
	var intro := _named_clip(magus, CHANNEL_INTRO)
	var loop := _channel_clip(magus)
	if intro == null or loop == null:
		return
	var model := magus._model
	var skeleton := model._skeleton as Skeleton3D
	var left_foot := skeleton.find_bone(&"foot.L")
	var right_foot := skeleton.find_bone(&"foot.R")
	var staff := skeleton.find_bone(&"Staff")
	var staff_head := skeleton.find_bone(&"StaffHead")
	if mini(mini(left_foot, right_foot), mini(staff, staff_head)) < 0:
		return
	var second := Engine.physics_ticks_per_second
	for tick in ceili((intro.length + 0.1) * second):
		if not is_instance_valid(magus) or model._active_channel < 0:
			return
		var elapsed := model._channel_elapsed
		var in_intro := elapsed < intro.length
		skeleton.force_update_all_bone_transforms()
		var tip := skeleton.get_bone_global_pose(staff_head).origin
		var clip := intro if in_intro else loop
		var clip_time := elapsed if in_intro else fposmod(elapsed - intro.length, loop.length)
		var clip_index := model._active_channel_intro if in_intro else model._active_channel
		var settled := model._authored_blend_elapsed + 0.0001 >= model._authored_blend_duration
		samples.append({
			"elapsed": elapsed,
			"intro": in_intro,
			"settled": settled,
			"pose_matches": (model._authored_pose_clip == clip_index
				and absf(model._authored_pose_phase - clip_time / clip.length) <= 0.001
				and (not settled or _sampled_pose_matches(skeleton, clip, clip_time))),
			"left_foot": skeleton.get_bone_global_pose(left_foot).origin,
			"right_foot": skeleton.get_bone_global_pose(right_foot).origin,
			"tip": tip,
			"shaft": (tip - skeleton.get_bone_global_pose(staff).origin).normalized(),
		})
		await _ticks(1)


func _check_channel_intro(magus: Enemy, samples: Array[Dictionary]) -> void:
	var intro := _named_clip(magus, CHANNEL_INTRO)
	var loop := _channel_clip(magus)
	if not _check(intro != null and loop != null and intro.loop_mode == Animation.LOOP_NONE
			and absf(intro.length - TRIPO_CHANNEL_INTRO_SECONDS) <= 0.02 and _channel_has_motion(intro),
			"Tripo Gravefall has a distinct one-third-second opening animation"):
		return
	var opening_samples := samples.filter(func(sample: Dictionary) -> bool: return sample.intro)
	var loop_samples := samples.filter(func(sample: Dictionary) -> bool: return not sample.intro)
	var second := Engine.physics_ticks_per_second
	if not _check(opening_samples.size() >= floori(intro.length * second) - 2
			and not loop_samples.is_empty() and float(samples[0].elapsed) <= 2.0 / second
			and absf(float(loop_samples[0].elapsed) - intro.length) <= 2.0 / second
			and opening_samples.any(func(sample: Dictionary) -> bool: return sample.settled)
			and samples.all(func(sample: Dictionary) -> bool: return sample.pose_matches),
			"The live channel samples the full opening, then switches to the authored loop"):
		return
	var first: Dictionary = opening_samples[0]
	var last: Dictionary = loop_samples[0]
	var feet_planted := opening_samples.all(func(sample: Dictionary) -> bool:
		return (sample.left_foot.distance_to(first.left_foot) <= 0.045
			and sample.right_foot.distance_to(first.right_foot) <= 0.045))
	_check(feet_planted
		and first.left_foot.distance_to(last.left_foot) <= 0.045
		and first.right_foot.distance_to(last.right_foot) <= 0.045,
		"Both feet stay planted through the Gravefall opening and join")
	_check(first.tip.distance_to(last.tip) >= 0.15 and first.shaft.angle_to(last.shaft) >= 0.12
		and _channel_clips_join(intro, loop),
		"The staff travels through the opening and meets the two-handed loop without a pose jump")


func _channel_clips_join(intro: Animation, loop: Animation) -> bool:
	var shared := 0
	for track in intro.get_track_count():
		var type := intro.track_get_type(track)
		if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
			continue
		var loop_track := loop.find_track(intro.track_get_path(track), type)
		if loop_track < 0:
			continue
		shared += 1
		if type == Animation.TYPE_ROTATION_3D:
			var last := intro.rotation_track_interpolate(track, intro.length)
			if last.angle_to(loop.rotation_track_interpolate(loop_track, 0.0)) > 0.045:
				return false
		else:
			var last := intro.position_track_interpolate(track, intro.length)
			if last.distance_to(loop.position_track_interpolate(loop_track, 0.0)) > 0.018:
				return false
	return shared > 0


func _channel_has_motion(clip: Animation) -> bool:
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var opening := clip.rotation_track_interpolate(track, 0.0)
		for key in range(1, clip.track_get_key_count(track)):
			if opening.angle_to(clip.track_get_key_value(track, key)) > deg_to_rad(2.0):
				return true
	return false


func _check_channel_until_end(magus: Enemy, caster_position: Vector3, end_ticks: Array[int],
		duration: float, warning_seconds: float, observe_mark: Callable) -> void:
	var channel := _channel_clip(magus)
	if channel == null:
		return
	var channel_matches := true
	var hand_pose_matches := true
	var planted := true
	var pose_samples := 0
	var second := Engine.physics_ticks_per_second
	var sample_stride := maxi(1, roundi(second * 0.20))
	for frame in ceili(second * duration) + 4:
		if not end_ticks.is_empty():
			break
		observe_mark.call()
		planted = planted and _distance(caster_position, magus.global_position) < 0.15
		if frame % sample_stride == 0:
			pose_samples += 1
			channel_matches = (channel_matches and magus._attack_phase == Enemy.AttackPhase.CHANNEL
				and _channel_pose_matches(magus, channel))
			hand_pose_matches = hand_pose_matches and _channel_hand_pose_matches(magus)
		await _ticks(1)
	var minimum_sampled_seconds := minf(channel.length * 2.0, (duration - warning_seconds) * 0.8)
	_check(planted and pose_samples > 0 and pose_samples * sample_stride / float(second) >= minimum_sampled_seconds
		and channel_matches, "The planted Magus keeps sampling the authored channel throughout the rain")
	if _archetype == TRIPO_MAGUS:
		_check(hand_pose_matches and pose_samples > 0,
			"The Tripo Magus raises the staff with two separate grips through the channel")
	else:
		_check(hand_pose_matches and pose_samples > 0, "The original Magus keeps both hands on the staff in its channel")


func _channel_pose_matches(magus: Enemy, channel: Animation) -> bool:
	var model := magus._model
	if model._active_channel < 0 or model._clips[model._active_channel] != channel:
		return false
	var skeleton := model._skeleton as Skeleton3D
	var intro := _named_clip(magus, CHANNEL_INTRO)
	var opening_time := intro.length if intro != null else 0.0
	var time := fposmod(model._channel_elapsed - opening_time, channel.length)
	return _sampled_pose_matches(skeleton, channel, time)


func _sampled_pose_matches(skeleton: Skeleton3D, channel: Animation, time: float) -> bool:
	for track in channel.get_track_count():
		var type := channel.track_get_type(track)
		if not channel.track_is_enabled(track) or (type != Animation.TYPE_ROTATION_3D
				and type != Animation.TYPE_POSITION_3D):
			continue
		var bone := skeleton.find_bone(channel.track_get_path(track).get_subname(0))
		if bone < 0:
			return false
		if type == Animation.TYPE_ROTATION_3D:
			if skeleton.get_bone_pose_rotation(bone).angle_to(channel.rotation_track_interpolate(track, time)) > 0.045:
				return false
		elif skeleton.get_bone_pose_position(bone).distance_to(channel.position_track_interpolate(track, time)) > 0.018:
			return false
	return true


func _channel_hand_pose_matches(magus: Enemy) -> bool:
	var skeleton := magus._model._skeleton as Skeleton3D
	skeleton.force_update_all_bone_transforms()
	var left := _bone_location(skeleton, &"hand.L")
	var right := _bone_location(skeleton, &"CastHand")
	var grip := _bone_location(skeleton, &"Staff")
	var tip := _bone_location(skeleton, &"StaffHead")
	if not left.is_finite() or not right.is_finite() or not grip.is_finite() or not tip.is_finite():
		return false
	var staff_foot := grip - (tip - grip) * 1.65
	var right_grip := Geometry3D.get_closest_point_to_segment(right, staff_foot, tip)
	if _archetype == ORIGINAL_MAGUS:
		return left.distance_to(grip) < 0.15 and right.distance_to(right_grip) < 0.17
	var left_grip := Geometry3D.get_closest_point_to_segment(left, staff_foot, tip)
	var skull := _bone_location(skeleton, &"head")
	return (left.distance_to(left_grip) < 0.15 and right.distance_to(right_grip) < 0.17
		and left_grip.distance_to(right_grip) > 0.07 and tip.y > skull.y + 0.15)


func _bone_location(skeleton: Skeleton3D, name: StringName) -> Vector3:
	var bone := skeleton.find_bone(name)
	return skeleton.to_global(skeleton.get_bone_global_pose(bone).origin) if bone >= 0 else Vector3.INF


func _check_cancellation(magus: Enemy, defeat: bool) -> void:
	var timing := _meteor_timing(magus)
	var storm := await _begin_storm(magus)
	if storm == null:
		return
	var second := Engine.physics_ticks_per_second
	for frame in ceili(second * float(timing.warning)) + 4:
		if not _traces.is_empty():
			break
		await _ticks(1)
	var contacts := _traces.size()
	if defeat:
		magus.take_damage(10000.0)
	else:
		_check(magus.receive_stun_impact(500.0, _game.player), "A live stun interrupts the channel")
	var cancelled := await _wait_for(&"cast_cancel", METEOR, 20)
	await _ticks(ceili(second * float(timing.interval)) + 5)
	_check(cancelled and contacts == 1 and _traces.size() == contacts
		and not is_instance_valid(storm) and magus._model._active_channel < 0,
		"%s clears the channel and all remaining impacts" % ("Defeat" if defeat else "Stun"))


func _distance(from: Vector3, to: Vector3) -> float:
	return _ground_offset(from - to).length()


func _ground_offset(offset: Vector3) -> Vector3:
	return Vector3(offset.x, 0.0, offset.z)


func _meteor_timing(magus: Enemy) -> Dictionary:
	var profile: Dictionary = magus._attack_profiles[str(METEOR)]
	var interval := maxf(0.10, float(profile["meteor_interval"]))
	return {"interval": interval, "warning": clampf(float(profile["impact_warning"]), 0.05, interval),
		"count": maxi(1, int(profile["meteor_count"]))}


func _has_cadence(marks: Array[Dictionary], release_tick: int, interval: float) -> bool:
	var second := Engine.physics_ticks_per_second
	for index in marks.size():
		var expected := release_tick + roundi(index * interval * second)
		if absi(int(marks[index].tick) - expected) > 2:
			return false
		if index > 0 and int(marks[index].tick) <= int(marks[index - 1].tick):
			return false
	return true


func _check_locked_impacts(marks: Array[Dictionary], landings: Array[Dictionary],
		far_target: Vector3, warning_seconds: float) -> bool:
	var warning_ticks := ceili(warning_seconds * Engine.physics_ticks_per_second)
	for index in landings.size():
		var mark := marks[index]
		var landing := landings[index]
		if (_distance(landing.point, mark.point) > 0.025
				or absi(int(landing.tick) - int(mark.tick) - warning_ticks) > 2):
			return false
		if index > 0 and (not landing.hit or _distance(mark.point, far_target) > 0.45):
			return false
	return true


func _wait_for(kind: StringName, ability: StringName, ticks: int) -> bool:
	for frame in ticks:
		if _saw(kind, ability):
			return true
		await _ticks(1)
	return _saw(kind, ability)


func _saw(kind: StringName, ability: StringName) -> bool:
	for event: Dictionary in _game._combat_events:
		if event.get("kind") == kind and event.get("ability_id") == ability:
			return true
	return false


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await _ticks(3)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await _ticks(3)


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		print("PASS  " + message)
	else:
		_failures += 1
		push_error("FAIL  " + message)
	return condition
